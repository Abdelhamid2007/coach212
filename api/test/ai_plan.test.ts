/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { aiPlanState, extendAiPlan } from '../src/ai_plan';
import { settleCoachPlan } from '../src/plan_orders';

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

describe('abonnement Coach IA', () => {
  it('7 jours d\'essai, jours offerts du parrainage en plus, puis expiré', () => {
    const s = aiPlanState({ ai_trial_start: '2026-12-01', bonus_days: 0 }, '2026-12-07');
    expect(s).toMatchObject({ trialUntil: '2026-12-07', active: true, daysLeft: 1, paid: false });
    expect(aiPlanState({ ai_trial_start: '2026-12-01' }, '2026-12-08').active).toBe(false);
    expect(aiPlanState({ ai_trial_start: '2026-12-01', bonus_days: 7 }, '2026-12-14').active).toBe(true);
    // Client d'un coach humain : jamais bloqué.
    expect(aiPlanState({ ai_trial_start: '2020-01-01', coach_id: 'c1' }, '2026-12-08').active).toBe(true);
  });

  it('un paiement prolonge à la suite de l\'essai, ou à partir d\'aujourd\'hui s\'il est fini', () => {
    expect(extendAiPlan({ ai_trial_start: '2026-12-01' }, 1, '2026-12-03')).toBe('2027-01-07');
    expect(extendAiPlan({ ai_trial_start: '2026-10-01' }, 1, '2026-12-03')).toBe('2027-01-02');
    expect(extendAiPlan({ ai_trial_start: '2026-10-01', ai_paid_until: '2026-12-10' }, 12, '2026-12-03')).toBe('2027-12-10');
  });

  it('le propriétaire de Coach212 n\'a jamais d\'essai ni de blocage', async () => {
    const DB = fakeD1();
    const raw = (DB as any).raw as DatabaseSync;
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,ai_trial_start) VALUES ('own1','Patron@t.ma','Patron','x','client','ia','2026-01-01')`);
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,ai_trial_start,is_admin) VALUES ('own2','b@t.ma','Admin','x','client','ia','2026-01-01',1)`);
    const env = { DB, JWT_SECRET: 's', ANTHROPIC_API_KEY: 'k', ADMIN_EMAILS: 'patron@t.ma' } as any;
    for (const id of ['own1', 'own2']) {
      const token = await signJwt({ sub: id, role: 'client', coach: null }, 's');
      const res = await app.request('https://api.test/me/ai-plan', { headers: { Authorization: `Bearer ${token}` } }, env);
      expect((await res.json()) as any).toMatchObject({ active: true, paid: true, daysLeft: null, owner: true });
      const chat = await app.request('https://api.test/me/ai-chat', { method: 'POST', headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: JSON.stringify({ text: 'Salut' }) }, env);
      expect(chat.status).not.toBe(402);
    }
  });

  it('essai fini : le chat est bloqué (402), puis débloqué par le paiement', async () => {
    const DB = fakeD1();
    const raw = (DB as any).raw as DatabaseSync;
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,ai_trial_start) VALUES ('cli1','a@t.ma','Amine','x','client','ia','2026-01-01')`);
    const env = { DB, JWT_SECRET: 's', ANTHROPIC_API_KEY: 'k' } as any;
    const token = await signJwt({ sub: 'cli1', role: 'client', coach: null }, 's');
    const call = (method: string, path: string, body?: object) =>
      app.request(`https://api.test${path}`, { method, headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' }, ...(body ? { body: JSON.stringify(body) } : {}) }, env);

    const plan = (await (await call('GET', '/me/ai-plan')).json()) as any;
    expect(plan).toMatchObject({ active: false, prices: { month: 79, year: 699 }, cmi: false, stripe: false });
    const chat = await call('POST', '/me/ai-chat', { text: 'Salut' });
    expect(chat.status).toBe(402);
    expect(((await chat.json()) as any).code).toBe('ai_plan_expired');
    // Pas de moyen de paiement branché : message clair.
    expect((await call('POST', '/me/ai-plan/checkout', { months: 1 })).status).toBe(409);

    // Paiement confirmé (comme le webhook Stripe ou le callback CMI).
    raw.exec(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents) VALUES ('cs_1','stripe','cli1','ia',1,7900)`);
    expect(await settleCoachPlan(DB, 'cs_1', 'pi_1', { amountCents: 7900 })).toBe('paid');
    expect(await settleCoachPlan(DB, 'cs_1', 'pi_1', { amountCents: 7900 })).toBe('already');
    const after = (await (await call('GET', '/me/ai-plan')).json()) as any;
    expect(after).toMatchObject({ active: true, paid: true });
    expect(raw.prepare("SELECT body FROM notices WHERE user_id='cli1'").get()).toMatchObject({ body: expect.stringContaining('Coach IA est actif') });
  });

  it('nouvel inscrit : essai qui commence aujourd\'hui', async () => {
    const env = { DB: fakeD1(), JWT_SECRET: 's' } as any;
    const r = await app.request('https://api.test/auth/register-client', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email: 'n@t.ma', password: 'motdepasse', name: 'Nora', healthConsent: true }),
    }, env);
    const { token } = (await r.json()) as any;
    const plan = (await (await app.request('https://api.test/me/ai-plan', { headers: { Authorization: `Bearer ${token}` } }, env)).json()) as any;
    expect(plan).toMatchObject({ active: true, daysLeft: 7 });
  });
});
