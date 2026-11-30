/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import {
  applyGuardrails,
  baselineTargets,
  buildClientSummary,
  checkClaude,
  claudeClient,
  effectiveTargets,
  parseProposal,
  recentIllness,
  weeklyChangePct,
  type ClaudeFn,
  type MacroTargets,
  type Proposal,
} from '../src/ai_coach';
import { runAiCoach, runWeeklyAiCoach } from '../src/ai_coach_db';

function fakeD1(): D1Database {
  const db = new DatabaseSync(':memory:');
  const dir = new URL('../migrations/', import.meta.url);
  for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) db.exec(readFileSync(new URL(f, dir), 'utf8'));
  const stmt = (sql: string, args: any[] = []): any => ({
    bind: (...a: any[]) => stmt(sql, a),
    first: async () => db.prepare(sql).get(...args) ?? null,
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    run: async () => ({ meta: { changes: Number(db.prepare(sql).run(...args).changes) } }),
  });
  return { prepare: (sql: string) => stmt(sql), batch: async (s: any[]) => { for (const x of s) await x.run(); }, raw: db } as any;
}

const homme = { sex: 'homme', age: 30, heightCm: 178, weightKg: 85, goal: 'perteGras', activity: 'modere', conditions: [], allergies: [] };
const TODAY = '2026-11-30';
const day = (n: number) => {
  const d = new Date(`${TODAY}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - n);
  return d.toISOString().slice(0, 10);
};
const before: MacroTargets = { kcal: 2300, proteinG: 170, fatG: 70, carbsG: 245, mealStructure: null };
const prop = (o: Partial<Proposal> = {}): Proposal => ({
  decision: 'adjust', kcal: 2150, proteinG: 175, fatG: 65, carbsG: 210, mealStructure: 'unchanged', reason: 'Stagnation', message: 'Salut', ...o,
});

describe('cibles de base', () => {
  it('reprend les formules de l\'app (Mifflin-St Jeor, règles de l\'objectif)', () => {
    const t = baselineTargets(homme);
    // BMR = 850 + 1112,5 - 150 + 5 = 1817,5 ; TDEE = 2817 ; -20 % = 2254
    expect(t.kcal).toBe(2254);
    expect(t.proteinG).toBe(170);
    expect(t.fatG).toBe(68);
  });
  it('utilise les cibles imposées et recalcule les glucides si seules les calories le sont', () => {
    const t = effectiveTargets(homme, { kcal: 2000 });
    expect(t.kcal).toBe(2000);
    expect(t.carbsG).toBe(Math.round((2000 - 170 * 4 - 68 * 9) / 4));
    expect(effectiveTargets(homme, { mealStructure: 'cinqPetits' }).mealStructure).toBe('cinqPetits');
  });
});

describe('garde-fous', () => {
  const ctx = { profile: homme, before, weightKg: 85, weeklyChangePct: 0 };

  it('garde le plan quand l\'IA décide de ne rien changer', () => {
    expect(applyGuardrails(prop({ decision: 'keep' }), ctx)).toEqual({ after: before, guards: [] });
  });

  it('applique une baisse raisonnable et recalcule les glucides', () => {
    const { after, guards } = applyGuardrails(prop(), ctx);
    expect(guards).toEqual([]);
    expect(after.kcal).toBe(2150);
    expect(after.carbsG).toBe(Math.round((2150 - 175 * 4 - 65 * 9) / 4));
  });

  it('limite le changement à 250 kcal par semaine', () => {
    expect(applyGuardrails(prop({ kcal: 1700 }), ctx).after.kcal).toBe(2050);
    expect(applyGuardrails(prop({ kcal: 3000 }), ctx).after.kcal).toBe(2550);
  });

  it('refuse une baisse quand la perte est déjà rapide', () => {
    const r = applyGuardrails(prop(), { ...ctx, weeklyChangePct: -1.8 });
    expect(r.after.kcal).toBe(2300);
    expect(r.guards.join()).toContain('rapide');
  });

  it('ne descend jamais sous le plancher de sécurité', () => {
    const femme = { ...homme, sex: 'femme', heightCm: 158, weightKg: 52, activity: 'sedentaire' };
    const r = applyGuardrails(prop({ kcal: 1100, proteinG: 100, fatG: 40 }), { ...ctx, profile: femme, before: { ...before, kcal: 1250 }, weightKg: 52 });
    expect(r.after.kcal).toBeGreaterThanOrEqual(1200);
    expect(r.guards.join()).toContain('minimum de sécurité');
  });

  it('pas de déficit pendant la grossesse, protéines non augmentées en cas de maladie rénale', () => {
    const enceinte = { ...homme, sex: 'femme', heightCm: 165, weightKg: 65, conditions: ['grossesse'] };
    const g = applyGuardrails(prop({ kcal: 1900 }), { ...ctx, profile: enceinte, before: { ...before, kcal: 2100 }, weightKg: 65 });
    expect(g.after.kcal).toBeGreaterThanOrEqual(2100);
    expect(g.guards.join()).toContain('Grossesse');
    const renal = applyGuardrails(prop({ proteinG: 200 }), { ...ctx, profile: { ...homme, conditions: ['renal'] } });
    expect(renal.after.proteinG).toBe(170);
  });

  it('borne protéines et lipides, et garde 50 g de glucides minimum', () => {
    const r = applyGuardrails(prop({ proteinG: 400, fatG: 10 }), ctx);
    expect(r.after.proteinG).toBe(Math.round(85 * 2.5));
    expect(r.after.fatG).toBeGreaterThanOrEqual(Math.round(2150 * 0.2 / 9));
    // Près du plancher, avec protéines et lipides au maximum : il ne resterait que 33 g de glucides.
    const low = applyGuardrails(prop({ kcal: 1650, proteinG: 212, fatG: 73 }), { ...ctx, before: { ...before, kcal: 1800 } });
    expect(low.after.carbsG).toBeGreaterThanOrEqual(50);
    expect(low.after.kcal).toBe(low.after.proteinG * 4 + low.after.carbsG * 4 + low.after.fatG * 9);
  });

  it('limite les glucides à 40 % en cas de diabète', () => {
    const r = applyGuardrails(prop({ fatG: 60 }), { ...ctx, profile: { ...homme, conditions: ['diabete'] } });
    expect(r.after.carbsG * 4).toBeLessThanOrEqual(Math.round(r.after.kcal * 0.4) + 1);
  });

  it('refuse une structure de repas incompatible avec le reflux', () => {
    const r = applyGuardrails(prop({ mealStructure: 'deux' }), { ...ctx, profile: { ...homme, conditions: ['reflux'] } });
    expect(r.after.mealStructure).toBeNull();
    expect(applyGuardrails(prop({ mealStructure: 'cinqPetits' }), { ...ctx, profile: { ...homme, conditions: ['reflux'] } }).after.mealStructure).toBe('cinqPetits');
  });
});

describe('résumé et contrôles', () => {
  it('calcule la tendance du poids et repère la maladie', () => {
    const w = [{ date: day(10), kg: 86 }, { date: day(8), kg: 86 }, { date: day(3), kg: 85 }, { date: day(1), kg: 85 }];
    expect(weeklyChangePct(w, TODAY)).toBe(-1.2);
    expect(recentIllness([{ date: day(2), data: { wellbeing: { symptoms: ['fievre'], intensity: 'legere' } } }], TODAY)).toBe(true);
    expect(recentIllness([{ date: day(2), data: { wellbeing: { symptoms: ['courbatures'], intensity: 'legere' } } }], TODAY)).toBe(false);
  });

  it('n\'envoie ni nom ni email à l\'IA', () => {
    const s = buildClientSummary({ profile: homme, measurements: [], daylogs: [], foods: [], checkins: [], sessions: [], photos: 2, history: [] }, before, TODAY);
    expect(JSON.stringify(s)).not.toMatch(/email|@/);
    expect(s.journal14j).toHaveLength(14);
  });

  it('vérifie la réponse de l\'IA', () => {
    expect(() => parseProposal({ decision: 'oui' })).toThrow();
    expect(() => parseProposal({ ...prop(), kcal: -5 })).toThrow();
    expect(parseProposal({ ...prop(), mealStructure: 'n_importe' }).mealStructure).toBe('unchanged');
  });
});

describe('appel à l\'API Claude', () => {
  it('envoie le schéma, le modèle et le secours, puis lit la réponse JSON', async () => {
    let sent: any = null;
    let headers: Headers | null = null;
    const fakeFetch = (async (_url: any, init: any) => {
      sent = JSON.parse(init.body);
      headers = new Headers(init.headers);
      return new Response(JSON.stringify({
        id: 'msg_1', type: 'message', role: 'assistant', model: 'claude-opus-5-5', stop_reason: 'end_turn', stop_sequence: null,
        content: [{ type: 'text', text: JSON.stringify(prop()) }], usage: { input_tokens: 10, output_tokens: 10 },
      }), { status: 200, headers: { 'content-type': 'application/json' } });
    }) as any;
    const r = await claudeClient('cle-de-test', undefined, fakeFetch)('système', 'données');
    expect(r.proposal.kcal).toBe(2150);
    expect(sent.model).toBe('claude-opus-5-5');
    expect(sent.fallbacks).toBe('default');
    expect(sent.output_config.format.type).toBe('json_schema');
    expect(headers!.get('anthropic-beta')).toContain('server-side-fallback-2026-07-01');
    expect(headers!.get('authorization')).toBe('Bearer cle-de-test');
  });
});

describe('test de la clé', () => {
  const answer = (status: number, body: object) => (async () => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })) as any;
  it('dit si la clé marche ou pourquoi elle ne marche pas', async () => {
    const ok = await checkClaude('k', undefined, answer(200, {
      id: 'm', type: 'message', role: 'assistant', model: 'claude-opus-5-5', stop_reason: 'end_turn', stop_sequence: null,
      content: [{ type: 'text', text: 'OK' }], usage: { input_tokens: 1, output_tokens: 1 },
    }));
    expect(ok).toEqual({ ok: true, model: 'claude-opus-5-5' });
    const bad = await checkClaude('k', undefined, answer(401, { type: 'error', error: { type: 'authentication_error', message: 'invalid x-api-key' } }));
    expect(bad.ok).toBe(false);
    expect((bad as any).error).toContain('Clé refusée');
    const credit = await checkClaude('k', undefined, answer(400, { type: 'error', error: { type: 'invalid_request_error', message: 'Your credit balance is too low' } }));
    expect((credit as any).error).toContain('Crédit insuffisant');
  });
});

const SECRET = 'secret-de-test';
async function setup(withKey = false) {
  const DB = fakeD1();
  const raw = (DB as any).raw as DatabaseSync;
  const env = { DB, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'X', ...(withKey ? { ANTHROPIC_API_KEY: 'k' } : {}) } as any;
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,created_at) VALUES ('coach1','c@t.ma','Coach','x','coach','2026-01-01 00:00:00')`);
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_id,created_at) VALUES
    ('cli1','a@t.ma','Amine','x','client','coach1','2026-01-01 00:00:00'),
    ('solo','s@t.ma','Sara','x','client',NULL,'2026-01-01 00:00:00')`);
  for (const uid of ['cli1', 'solo']) {
    raw.prepare('INSERT INTO profiles (user_id,data) VALUES (?,?)').run(uid, JSON.stringify(homme));
    for (const [n, kg] of [[12, 86], [9, 86], [5, 86], [2, 86]] as const) {
      raw.prepare("INSERT INTO records (user_id,kind,id,date,data) VALUES (?,'measurement',?,?,?)").run(uid, day(n), day(n), JSON.stringify({ weight: kg, waist: 92 }));
    }
    for (let n = 0; n < 7; n++) raw.prepare("INSERT INTO records (user_id,kind,id,date,data) VALUES (?,'food',?,?,?)").run(uid, `f${n}`, day(n), JSON.stringify({ kcal: 2250, protein: 165, carbs: 230, fat: 70 }));
  }
  const coach = await signJwt({ sub: 'coach1', role: 'coach', coach: null }, SECRET);
  const client = await signJwt({ sub: 'cli1', role: 'client', coach: 'coach1' }, SECRET);
  const solo = await signJwt({ sub: 'solo', role: 'client', coach: null }, SECRET);
  const call = (path: string, init: RequestInit = {}, t = coach) =>
    app.request(`https://api.test${path}`, { ...init, headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json' } }, env);
  return { DB, raw, env, call, coach, client, solo };
}

const fakeClaude = (p: Partial<Proposal> = {}): ClaudeFn & { calls: string[] } => {
  const calls: string[] = [];
  const fn = (async (_s: string, user: string) => {
    calls.push(user);
    return { proposal: prop(p), model: 'claude-opus-5-5' };
  }) as any;
  fn.calls = calls;
  return fn;
};

describe('coach IA de bout en bout', () => {
  it('applique directement l\'ajustement et garde un historique', async () => {
    const { env, raw } = await setup();
    const claude = fakeClaude();
    const row = await runAiCoach(env, 'solo', 'manual', { claude, today: TODAY });
    expect(row.status).toBe('applied');
    expect(JSON.parse(row.after_targets!).kcal).toBe(2150);
    const plan = JSON.parse((raw.prepare("SELECT data FROM plans WHERE user_id='solo' AND kind='targets'").get() as any).data);
    expect(plan.overrides.kcal).toBe(2150);
    expect(plan.ai.adjustmentId).toBe(row.id);
    expect(claude.calls[0]).toContain('"pesees28j"');
    expect(claude.calls[0]).not.toContain('Sara');
  });

  it('n\'appelle pas l\'IA sans pesées ou en cas de maladie', async () => {
    const { env, raw } = await setup();
    raw.exec("DELETE FROM records WHERE user_id='solo' AND kind='measurement'");
    const claude = fakeClaude();
    expect((await runAiCoach(env, 'solo', 'cron', { claude, today: TODAY })).status).toBe('skipped');
    raw.prepare("INSERT INTO records (user_id,kind,id,date,data) VALUES ('cli1','daylog',?,?,?)").run(day(1), day(1), JSON.stringify({ wellbeing: { symptoms: ['fievre'], intensity: 'forte' } }));
    expect((await runAiCoach(env, 'cli1', 'cron', { claude, today: TODAY })).status).toBe('skipped');
    expect(claude.calls).toHaveLength(0);
  });

  it('tâche hebdomadaire : clients sans coach ou activés, une fois par semaine', async () => {
    const { env, raw } = await setup();
    const claude = fakeClaude();
    expect((await runWeeklyAiCoach(env, { claude, today: TODAY })).done).toBe(1); // seulement « solo »
    raw.exec("UPDATE users SET ai_coach='auto' WHERE id='cli1'");
    expect((await runWeeklyAiCoach(env, { claude, today: TODAY })).done).toBe(1); // « cli1 », « solo » déjà fait
    expect((await runWeeklyAiCoach(env, { claude, today: TODAY })).done).toBe(0);
    expect((await runWeeklyAiCoach({ DB: env.DB }, { today: TODAY })).done).toBe(0); // sans clé : rien
  });

  it('routes : mode choisi par le coach, analyse, annulation', async () => {
    const { call, client, solo, raw } = await setup();
    let r = await call('/users/cli1/ai-coach');
    expect(await r.json()).toMatchObject({ mode: 'off', active: false, hasHumanCoach: true, configured: false });
    expect((await call('/users/cli1/ai-coach', { method: 'PUT', body: JSON.stringify({ mode: 'auto' }) }, client)).status).toBe(403);
    expect((await call('/users/cli1/ai-coach', { method: 'PUT', body: JSON.stringify({ mode: 'auto' }) })).status).toBe(200);
    expect((await (await call('/users/cli1/ai-coach')).json() as any).active).toBe(true);
    // Sans clé Anthropic : message clair.
    r = await call('/users/cli1/ai-coach/run', { method: 'POST' });
    expect(r.status).toBe(503);
    expect(((await r.json()) as any).error).toContain('ANTHROPIC_API_KEY');
    expect(await (await call('/coach/ai-check', { method: 'POST' })).json()).toMatchObject({ ok: false });
    expect((await call('/coach/ai-check', { method: 'POST' }, client)).status).toBe(403);
    // Annulation : le client sans coach peut annuler le dernier ajustement.
    raw.prepare(`INSERT INTO ai_adjustments (user_id,trigger,status,before_targets,after_targets,reason) VALUES ('solo','cron','applied',?,?,'x')`)
      .run(JSON.stringify(before), JSON.stringify({ ...before, kcal: 2100 }));
    expect((await call('/users/solo/ai-coach', {}, solo)).status).toBe(200);
    r = await call('/users/solo/ai-coach/1/revert', { method: 'POST' }, solo);
    expect(r.status).toBe(200);
    const plan = JSON.parse((raw.prepare("SELECT data FROM plans WHERE user_id='solo' AND kind='targets'").get() as any).data);
    expect(plan.overrides.kcal).toBe(2300);
    expect((await call('/users/solo/ai-coach/1/revert', { method: 'POST' }, solo)).status).toBe(400);
    // Un client avec coach ne peut pas annuler lui-même, ni lire un autre client.
    expect((await call('/users/solo/ai-coach', {}, client)).status).toBe(403);
  });

  it('un client sans coach ne peut relancer qu\'une fois par semaine', async () => {
    const { call, solo, raw } = await setup(true);
    raw.exec(`INSERT INTO ai_adjustments (user_id,trigger,status,reason) VALUES ('solo','manual','kept','ok')`);
    expect((await call('/users/solo/ai-coach/run', { method: 'POST' }, solo)).status).toBe(429);
  });
});
