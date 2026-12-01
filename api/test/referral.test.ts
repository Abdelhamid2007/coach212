/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { REFERRAL_DAYS } from '../src/referral';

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

const env = () => ({ DB: fakeD1(), JWT_SECRET: 'secret-de-test' }) as any;
const json = { 'content-type': 'application/json' };

async function register(e: any, email: string, ref?: string) {
  const r = await app.request('https://api.test/auth/register-client', {
    method: 'POST', headers: json,
    body: JSON.stringify({ email, password: 'motdepasse', name: 'Ami', healthConsent: true, ...(ref ? { ref } : {}) }),
  }, e);
  expect(r.status).toBe(200);
  return ((await r.json()) as any).token as string;
}

const referral = async (e: any, token: string) =>
  (await (await app.request('https://api.test/me/referral', { headers: { Authorization: `Bearer ${token}` } }, e)).json()) as any;

describe('parrainage', () => {
  it('un ami inscrit avec le code donne des jours offerts aux deux', async () => {
    const e = env();
    const sponsor = await register(e, 'parrain@t.ma');
    const info = await referral(e, sponsor);
    expect(info.code).toMatch(/^[A-Z0-9]{6}$/);
    expect(info).toMatchObject({ invited: 0, bonusDays: 0 });
    // Le code est stable.
    expect((await referral(e, sponsor)).code).toBe(info.code);

    const friend = await register(e, 'ami@t.ma', info.code.toLowerCase());
    expect(await referral(e, sponsor)).toMatchObject({ invited: 1, bonusDays: REFERRAL_DAYS });
    expect((await referral(e, friend)).bonusDays).toBe(REFERRAL_DAYS);
  });

  it('un code inconnu n\'empêche pas l\'inscription', async () => {
    const e = env();
    const t = await register(e, 'seul@t.ma', 'XXXXXX');
    expect((await referral(e, t)).bonusDays).toBe(0);
  });
});
