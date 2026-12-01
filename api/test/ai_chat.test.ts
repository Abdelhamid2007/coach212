/// <reference types="node" />
import { describe, expect, it, vi } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { CHAT_DAILY_LIMIT } from '../src/ai_chat';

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

const SECRET = 'secret-de-test';
const reply = (text: string) => ({
  id: 'm', type: 'message', role: 'assistant', model: 'claude-opus-5-5', stop_reason: 'end_turn', stop_sequence: null,
  content: [{ type: 'text', text }], usage: { input_tokens: 1, output_tokens: 1 },
});

async function setup(withKey = true) {
  const DB = fakeD1();
  const raw = (DB as any).raw as DatabaseSync;
  const env = { DB, JWT_SECRET: SECRET, ...(withKey ? { ANTHROPIC_API_KEY: 'k' } : {}) } as any;
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,created_at,ai_paid_until) VALUES ('cli1','a@t.ma','Amine','x','client','ia','2026-01-01 00:00:00','2099-12-31')`);
  raw.exec(`INSERT INTO profiles (user_id,data) VALUES ('cli1','${JSON.stringify({ sex: 'homme', age: 30, heightCm: 178, weightKg: 82, goal: 'perteGras', allergies: ['arachide'] })}')`);
  const token = await signJwt({ sub: 'cli1', role: 'client', coach: null }, SECRET);
  const req = (method: string, body?: object) =>
    app.request('https://api.test/me/ai-chat', { method, headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' }, ...(body ? { body: JSON.stringify(body) } : {}) }, env);
  return { raw, req };
}

describe('discussion avec le Coach IA', () => {
  it('répond avec le profil du client et garde la conversation', async () => {
    const { req } = await setup();
    const sent: any[] = [];
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async (_u: any, init: any) => {
      sent.push(JSON.parse(init.body));
      return new Response(JSON.stringify(reply('Profite du mariage : vise les grillades et 1 morceau de pain.')), { status: 200, headers: { 'content-type': 'application/json' } });
    });
    const r = await req('POST', { text: 'Je suis invité à un mariage ce soir' });
    expect(r.status).toBe(200);
    expect(((await r.json()) as any).reply).toMatchObject({ role: 'assistant', text: expect.stringContaining('mariage') });
    expect(sent[0].system).toContain('halal');
    expect(sent[0].system).toContain('arachide');
    await req('POST', { text: 'Et demain ?' });
    // Le deuxième appel reprend la conversation, en tours alternés qui commencent par le client.
    expect(sent[1].messages.map((m: any) => m.role)).toEqual(['user', 'assistant', 'user']);
    const list = (await (await req('GET')).json()) as any;
    expect(list.messages).toHaveLength(4);
    expect(list.left).toBe(CHAT_DAILY_LIMIT - 2);
    spy.mockRestore();
  });

  it('refuse un message vide, sans clé, ou au-delà de la limite du jour', async () => {
    const { req, raw } = await setup();
    expect((await req('POST', { text: '  ' })).status).toBe(400);
    const today = new Date().toISOString().slice(0, 10);
    for (let i = 0; i < CHAT_DAILY_LIMIT; i++) raw.exec(`INSERT INTO ai_chat (user_id, role, text, created_at) VALUES ('cli1','user','x','${today}T08:00:00Z')`);
    expect((await req('POST', { text: 'Salut' })).status).toBe(429);
    const sansCle = await setup(false);
    expect((await sansCle.req('POST', { text: 'Salut' })).status).toBe(503);
  });
});
