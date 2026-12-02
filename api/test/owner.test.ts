/// <reference types="node" />
import { afterEach, describe, expect, it, vi } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { hashPassword, signJwt } from '../src/crypto';
import { costMicros, DEFAULT_MONTHLY_CAP_DH, priceFor } from '../src/ai_usage';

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

const SECRET = 's';
const today = new Date().toISOString().slice(0, 10);

async function setup() {
  const DB = fakeD1();
  const raw = (DB as any).raw as DatabaseSync;
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,is_admin) VALUES ('own','o@t.ma','Owner','x','coach',1)`);
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,ai_trial_start,ai_paid_until) VALUES
    ('c1','a@t.ma','Amine','x','client','ia','${today}',NULL),
    ('c2','b@t.ma','Salma','x','client','ia','2026-01-01','2099-01-01'),
    ('c3','c@t.ma','Youssef','x','client','ia','2020-01-01',NULL)`);
  raw.exec(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents,status,completed_at) VALUES
    ('o1','cmi','c2','ia',1,7900,'paid',datetime('now')),
    ('cs_test_1','stripe','c3','ia',1,7900,'paid',datetime('now'))`);
  raw.exec(`INSERT INTO records (user_id,kind,id,date,data) VALUES ('c1','food','f1','${today}','{}'), ('c2','session','s1','${today}','{}')`);
  raw.exec(`INSERT INTO ai_usage (user_id,kind,model,input_tokens,output_tokens,cost_micros,day,created_at) VALUES
    ('c2','chat','claude-opus-5-5',1000,500,14000,'${today}',datetime('now')),
    ('c2','photo','claude-opus-5-5',3000,800,28000,'${today}',datetime('now'))`);
  const env = { DB, JWT_SECRET: SECRET, ANTHROPIC_API_KEY: 'k' } as any;
  const as = async (sub: string, role: 'client' | 'coach' = 'client') => {
    const token = await signJwt({ sub, role, coach: null }, SECRET);
    return (method: string, path: string, body?: object) =>
      app.request(`https://api.test${path}`, { method, headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' }, ...(body ? { body: JSON.stringify(body) } : {}) }, env);
  };
  return { raw, env, owner: await as('own', 'coach'), client: await as('c1') };
}

afterEach(() => vi.restoreAllMocks());

describe('coût de l\'IA', () => {
  it('prix par modèle et coût en micro-dollars', () => {
    expect(priceFor('claude-opus-5-5').in).toBe(4);
    expect(priceFor('modele-inconnu').out).toBe(25);
    // 1 000 jetons en entrée à 4 $/M + 500 en sortie à 20 $/M = 0,004 + 0,01 $.
    expect(costMicros('claude-opus-5-5', { input_tokens: 1000, output_tokens: 500 })).toBe(14000);
  });

  it('plafond mensuel atteint : chat et photo refusés avec un message clair', async () => {
    const { raw, client } = await setup();
    raw.exec(`INSERT INTO ai_usage (user_id,kind,model,cost_micros,day,created_at) VALUES ('c1','chat','claude-opus-5-5',${(DEFAULT_MONTHLY_CAP_DH / 10) * 1e6},'${today}',datetime('now'))`);
    const r = await client('POST', '/me/ai-chat', { text: 'Salut' });
    expect(r.status).toBe(429);
    expect(((await r.json()) as any).code).toBe('ai_budget');
  });

  it('chaque message au Coach IA est noté avec son coût', async () => {
    const { raw, client } = await setup();
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () => new Response(JSON.stringify({
      id: 'm', type: 'message', role: 'assistant', model: 'claude-opus-5-5', stop_reason: 'end_turn', stop_sequence: null,
      content: [{ type: 'text', text: 'Salam !' }], usage: { input_tokens: 2000, output_tokens: 100 },
    }), { headers: { 'content-type': 'application/json' } }));
    expect((await client('POST', '/me/ai-chat', { text: 'Salut' })).status).toBe(200);
    const row = raw.prepare(`SELECT * FROM ai_usage WHERE user_id='c1'`).get() as any;
    expect(row).toMatchObject({ kind: 'chat', input_tokens: 2000, output_tokens: 100, cost_micros: 10000 });
  });
});

describe('tableau de bord du propriétaire', () => {
  it('réservé au propriétaire', async () => {
    const { client } = await setup();
    expect((await client('GET', '/admin/owner/summary')).status).toBe(403);
    expect((await client('POST', '/admin/owner/users/c2/block')).status).toBe(403);
  });

  it('indicateurs : clients, statuts, revenu hors tests, coût IA', async () => {
    const { owner } = await setup();
    const s = (await (await owner('GET', '/admin/owner/summary?days=30')).json()) as any;
    expect(s.kpis).toMatchObject({ clients: 3, trial: 1, paid: 1, expired: 1, blocked: 0, dau: 2, mrrDh: 79, revenueTotalDh: 79 });
    expect(s.kpis.aiCostMonthDh).toBeCloseTo(0.42, 2);
    expect(s.aiByKind.photo.calls).toBe(1);
    expect(s.series).toHaveLength(30);
    expect(s.series.at(-1)).toMatchObject({ day: today, revenueDh: 79 });
    expect(s.topAiUsers[0]).toMatchObject({ id: 'c2', name: 'Salma' });
  });

  it('liste, recherche et fiche utilisateur', async () => {
    const { owner } = await setup();
    const l = (await (await owner('GET', '/admin/owner/users?q=salma')).json()) as any;
    expect(l.users).toHaveLength(1);
    expect(l.users[0]).toMatchObject({ id: 'c2', status: 'paid' });
    const exp = (await (await owner('GET', '/admin/owner/users?status=expired')).json()) as any;
    expect(exp.users.map((u: any) => u.id)).toEqual(['c3']);
    const d = (await (await owner('GET', '/admin/owner/users/c2')).json()) as any;
    expect(d.ai.series).toHaveLength(30);
    expect(d.orders[0]).toMatchObject({ id: 'o1', amountDh: 79, test: false });
  });

  it('bloquer puis débloquer un compte', async () => {
    const { owner, client, raw, env } = await setup();
    expect((await owner('POST', '/admin/owner/users/own/block')).status).toBe(400);
    expect((await owner('POST', '/admin/owner/users/c1/block', { reason: 'Abus' })).status).toBe(200);
    const r = await client('GET', '/me/ai-chat');
    expect(r.status).toBe(403);
    expect(((await r.json()) as any).code).toBe('account_blocked');
    raw.prepare(`UPDATE users SET pass_hash=? WHERE id='c1'`).run(await hashPassword('motdepasse1'));
    const login = await app.request('https://api.test/auth/login', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email: 'a@t.ma', password: 'motdepasse1' }) }, env);
    expect(login.status).toBe(403);
    expect(((await login.json()) as any).code).toBe('account_blocked');
    expect((await owner('POST', '/admin/owner/users/c1/unblock')).status).toBe(200);
    expect((await client('GET', '/me/ai-chat')).status).toBe(200);
  });

  it('réglage du plafond IA', async () => {
    const { owner } = await setup();
    expect((await owner('PUT', '/admin/owner/ai-budget', { capDh: 0, usdMad: 10 })).status).toBe(400);
    expect((await owner('PUT', '/admin/owner/ai-budget', { capDh: 30, usdMad: 10.1 })).status).toBe(200);
    const s = (await (await owner('GET', '/admin/owner/summary')).json()) as any;
    expect(s.budget).toMatchObject({ capDh: 30, usdMad: 10.1 });
  });
});

describe('modèle IA par fonction', () => {
  it('défaut : intermédiaire pour chat et photos, puissant pour le bilan ; réglable par le propriétaire', async () => {
    const { owner, client } = await setup();
    const s = (await (await owner('GET', '/admin/owner/summary')).json()) as any;
    expect(s.models).toMatchObject({ chat: 'claude-sonnet-5-5', photo: 'claude-sonnet-5-5', coach: 'claude-opus-5-5' });
    expect((await owner('PUT', '/admin/owner/ai-models', { chat: 'gpt-x' })).status).toBe(400);
    expect((await client('PUT', '/admin/owner/ai-models', { chat: 'claude-opus-5-5' })).status).toBe(403);
    const r = (await (await owner('PUT', '/admin/owner/ai-models', { chat: 'claude-opus-5-5' })).json()) as any;
    expect(r).toMatchObject({ chat: 'claude-opus-5-5', photo: 'claude-sonnet-5-5' });
    // Le chat utilise bien le modèle choisi.
    let sent = '';
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (_u: any, init: any) => {
      sent = JSON.parse(String(init.body)).model;
      return new Response(JSON.stringify({ id: 'm', type: 'message', role: 'assistant', model: sent, stop_reason: 'end_turn', stop_sequence: null, content: [{ type: 'text', text: 'ok' }], usage: { input_tokens: 1, output_tokens: 1 } }), { headers: { 'content-type': 'application/json' } });
    });
    expect((await client('POST', '/me/ai-chat', { text: 'Salut' })).status).toBe(200);
    expect(sent).toBe('claude-opus-5-5');
  });
});

describe('accès au tableau de bord', () => {
  it('un compte client propriétaire (ADMIN_EMAILS) est reconnu comme admin', async () => {
    const { client, raw } = await setup();
    expect(((await (await client('GET', '/me')).json()) as any).isAdmin).toBe(false);
    raw.exec(`UPDATE users SET is_admin=1 WHERE id='c1'`);
    expect(((await (await client('GET', '/me')).json()) as any).isAdmin).toBe(true);
    expect((await client('GET', '/admin/owner/summary')).status).toBe(200);
  });
});

describe('tableau de bord isolé (/admin)', () => {
  const post = (env: any, path: string, body: object) =>
    app.request(`https://api.test${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }, env);

  it('connexion réservée aux emails ADMIN_EMAILS, qui reçoivent is_admin', async () => {
    const { raw, env } = await setup();
    raw.exec(`UPDATE users SET pass_hash='${await hashPassword('motdepasse1')}' WHERE id IN ('c1','c2')`);
    env.ADMIN_EMAILS = 'A@t.ma';
    expect((await post(env, '/admin/auth/login', { email: 'b@t.ma', password: 'motdepasse1' })).status).toBe(403);
    expect((await post(env, '/admin/auth/login', { email: 'a@t.ma', password: 'mauvais' })).status).toBe(401);
    const r = await post(env, '/admin/auth/login', { email: 'a@t.ma', password: 'motdepasse1' });
    expect(r.status).toBe(200);
    expect(((await r.json()) as any).token).toBeTruthy();
    expect((raw.prepare(`SELECT is_admin FROM users WHERE id='c1'`).get() as any).is_admin).toBe(1);
  });

  it('création du compte admin seulement pour un email de la liste, sans doublon', async () => {
    const { raw, env } = await setup();
    env.ADMIN_EMAILS = 'boss@t.ma, a@t.ma';
    expect((await post(env, '/admin/auth/register', { email: 'x@t.ma', name: 'X', password: 'motdepasse1' })).status).toBe(403);
    expect((await post(env, '/admin/auth/register', { email: 'a@t.ma', name: 'A', password: 'motdepasse1' })).status).toBe(409);
    const r = await post(env, '/admin/auth/register', { email: 'Boss@t.ma', name: 'Boss', password: 'motdepasse1' });
    expect(r.status).toBe(200);
    expect(raw.prepare(`SELECT role,is_admin FROM users WHERE email='boss@t.ma'`).get()).toMatchObject({ role: 'client', is_admin: 1 });
    // Le compte admin ne compte pas parmi les clients.
    const token = ((await r.json()) as any).token;
    const s = (await (await app.request('https://api.test/admin/owner/summary', { headers: { Authorization: `Bearer ${token}` } }, env)).json()) as any;
    expect(s.kpis.clients).toBe(3);
  });

  it('liste des comptes propriétaires et suppression confirmée par l\'email', async () => {
    const { raw, env, owner } = await setup();
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,is_admin) VALUES ('old','old@t.ma','Ancien','x','coach',1)`);
    raw.exec(`INSERT INTO coaches (user_id,plan,status) VALUES ('old','fondateur','actif')`);
    const list = ((await (await owner('GET', '/admin/owner/admins')).json()) as any).accounts;
    expect(list.map((a: any) => a.email).sort()).toEqual(['o@t.ma', 'old@t.ma']);
    expect(list.find((a: any) => a.id === 'old')).toMatchObject({ founderPlan: true, isMe: false });
    expect((await owner('DELETE', '/admin/owner/users/own', { confirmEmail: 'o@t.ma' })).status).toBe(400);
    expect((await owner('DELETE', '/admin/owner/users/old', { confirmEmail: 'faux@t.ma' })).status).toBe(400);
    const r = await owner('DELETE', '/admin/owner/users/old', { confirmEmail: 'OLD@t.ma' });
    expect(r.status).toBe(200);
    expect((raw.prepare(`SELECT deleted_at, is_admin FROM users WHERE id='old'`).get() as any)).toMatchObject({ is_admin: 0 });
    expect((raw.prepare(`SELECT deleted_at FROM users WHERE id='old'`).get() as any).deleted_at).toBeTruthy();
    void env;
  });
});
