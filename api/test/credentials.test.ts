import { beforeEach, describe, expect, it } from 'vitest';
import { app } from '../src/index';
import { hashPassword, signJwt, verifyPassword } from '../src/crypto';
import { normalizeCode, recoveryCode } from '../src/credentials';
import { testD1 } from './d1';

const SECRET = 'secret-de-test';
let db: ReturnType<typeof testD1>;
let hash: string;

const env = (extra: Record<string, string> = {}) => ({ DB: db, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'x', ...extra }) as any;
async function call(path: string, init: { sub?: string; role?: 'coach' | 'client'; token?: string; method?: string; body?: unknown; env?: Record<string, string> } = {}) {
  const token = init.token ?? (init.sub ? await signJwt({ sub: init.sub, role: init.role ?? 'client', coach: null }, SECRET) : null);
  const res = await app.fetch(
    new Request(`https://api.test${path}`, {
      method: init.method ?? (init.body === undefined ? 'GET' : 'POST'),
      headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), 'Content-Type': 'application/json' },
      body: init.body === undefined ? undefined : JSON.stringify(init.body),
    }),
    env(init.env),
  );
  return { status: res.status, json: (await res.json().catch(() => null)) as any };
}
const run = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).run(...(args as any[]));
const row = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).get(...(args as any[])) as any;

beforeEach(async () => {
  db = testD1();
  hash ??= await hashPassword('motdepasse1');
  const user = (id: string, role: string, name: string, coach: string | null = null, admin = 0) =>
    run('INSERT INTO users (id,email,name,pass_hash,role,coach_id,is_admin) VALUES (?,?,?,?,?,?,?)', id, `${id}@test.ma`, name, hash, role, coach, admin);
  user('owner', 'coach', 'Propriétaire', null, 1);
  user('coach', 'coach', 'Karim Coach');
  user('autre', 'coach', 'Autre Coach');
  user('sara', 'client', 'Sara Alami', 'coach');
  user('ia', 'client', 'Client IA');
  run("INSERT INTO invites (code,coach_id,used_by,phone) VALUES ('INV1','coach','sara','0612345678')");
});

describe('Mon compte : nom, email, mot de passe', () => {
  it('change le nom', async () => {
    const r = await call('/me/name', { sub: 'sara', method: 'PUT', body: { name: '  Sara   B. ' } });
    expect(r.json).toEqual({ name: 'Sara B.' });
    expect(row("SELECT name FROM users WHERE id='sara'").name).toBe('Sara B.');
    expect((await call('/me/name', { sub: 'sara', method: 'PUT', body: { name: 'a' } })).status).toBe(400);
  });

  it('change l\'email avec le mot de passe actuel, refuse un email pris', async () => {
    expect((await call('/me/email', { sub: 'sara', method: 'PUT', body: { email: 'new@test.ma', password: 'mauvais' } })).status).toBe(401);
    expect((await call('/me/email', { sub: 'sara', method: 'PUT', body: { email: 'coach@test.ma', password: 'motdepasse1' } })).status).toBe(409);
    const r = await call('/me/email', { sub: 'sara', method: 'PUT', body: { email: ' New@Test.ma ', password: 'motdepasse1' } });
    expect(r.json).toEqual({ email: 'new@test.ma', ownerKept: false });
    expect((await call('/auth/login', { body: { email: 'new@test.ma', password: 'motdepasse1' } })).status).toBe(200);
  });

  it('le propriétaire reconnu par ADMIN_EMAILS garde ses droits avec son nouvel email', async () => {
    const e = { ADMIN_EMAILS: 'autre@test.ma' };
    const r = await call('/me/email', { sub: 'autre', role: 'coach', method: 'PUT', body: { email: 'patron@test.ma', password: 'motdepasse1' }, env: e });
    expect(r.json.ownerKept).toBe(true);
    expect((await call('/me', { sub: 'autre', role: 'coach', env: e })).json.isAdmin).toBe(true);
  });

  it('change le mot de passe et déconnecte les autres appareils', async () => {
    const old = (await call('/auth/login', { body: { email: 'sara@test.ma', password: 'motdepasse1' } })).json.token;
    expect((await call('/me/password', { token: old, method: 'PUT', body: { password: 'faux', newPassword: 'nouveau123' } })).status).toBe(401);
    expect((await call('/me/password', { token: old, method: 'PUT', body: { password: 'motdepasse1', newPassword: 'court' } })).status).toBe(400);
    const r = await call('/me/password', { token: old, method: 'PUT', body: { password: 'motdepasse1', newPassword: 'nouveau123' } });
    expect(r.status).toBe(200);
    // Ancien jeton refusé, nouveau jeton accepté.
    const stale = await call('/me', { token: old });
    expect(stale.status).toBe(401);
    expect(stale.json.code).toBe('session_expired');
    expect((await call('/me', { token: r.json.token })).status).toBe(200);
    expect((await call('/auth/login', { body: { email: 'sara@test.ma', password: 'nouveau123' } })).status).toBe(200);
  });
});

describe('Mot de passe oublié', () => {
  it('même réponse que le compte existe ou non, demande visible par le coach seulement', async () => {
    expect((await call('/auth/forgot', { body: { email: 'personne@test.ma' } })).json).toEqual({ ok: true });
    expect((await call('/auth/forgot', { body: { email: 'SARA@test.ma' } })).json).toEqual({ ok: true });
    const list = (await call('/password-requests', { sub: 'coach', role: 'coach' })).json;
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({ userId: 'sara', name: 'Sara Alami', phone: '0612345678' });
    expect((await call('/password-requests', { sub: 'autre', role: 'coach' })).json).toEqual([]);
    expect((await call('/password-requests', { sub: 'sara' })).json).toEqual([]);
  });

  it('le propriétaire voit les coachs et les clients du Coach IA', async () => {
    for (const e of ['coach@test.ma', 'ia@test.ma', 'sara@test.ma']) await call('/auth/forgot', { body: { email: e } });
    const ids = (await call('/password-requests', { sub: 'owner', role: 'coach' })).json.map((x: any) => x.userId).sort();
    expect(ids).toEqual(['coach', 'ia']);
  });

  it('le coach envoie un code, le client choisit un nouveau mot de passe', async () => {
    await call('/auth/forgot', { body: { email: 'sara@test.ma' } });
    const old = await signJwt({ sub: 'sara', role: 'client', coach: 'coach' }, SECRET);
    expect((await call('/users/sara/reset-code', { sub: 'autre', role: 'coach', body: {} })).status).toBe(403);
    expect((await call('/users/coach/reset-code', { sub: 'sara', body: {} })).status).toBe(403);
    const r = await call('/users/sara/reset-code', { sub: 'coach', role: 'coach', body: {} });
    expect(r.json.code).toMatch(/^[A-Z0-9]{8}$/);
    expect(r.json.phone).toBe('0612345678');
    // La demande est traitée.
    expect((await call('/password-requests', { sub: 'coach', role: 'coach' })).json).toEqual([]);

    expect((await call('/auth/reset', { body: { email: 'sara@test.ma', code: 'ZZZZZZZZ', password: 'nouveau123' } })).status).toBe(401);
    const ok = await call('/auth/reset', { body: { email: 'sara@test.ma', code: ` ${r.json.code.toLowerCase().slice(0, 4)}-${r.json.code.slice(4)} `, password: 'nouveau123' } });
    expect(ok.status).toBe(200);
    expect(ok.json.token).toBeTruthy();
    expect(ok.json.usedRecovery).toBe(false);
    expect((await call('/me', { token: old })).status).toBe(401);
    expect((await call('/auth/login', { body: { email: 'sara@test.ma', password: 'nouveau123' } })).status).toBe(200);
    // Code à usage unique.
    expect((await call('/auth/reset', { body: { email: 'sara@test.ma', code: r.json.code, password: 'encore1234' } })).status).toBe(401);
  });

  it('le code est annulé après 5 essais et expire au bout de 24 h', async () => {
    const r = await call('/users/sara/reset-code', { sub: 'coach', role: 'coach', body: {} });
    for (let i = 0; i < 5; i++) await call('/auth/reset', { body: { email: 'sara@test.ma', code: 'AAAAAAAA', password: 'nouveau123' } });
    expect((await call('/auth/reset', { body: { email: 'sara@test.ma', code: r.json.code, password: 'nouveau123' } })).status).toBe(401);

    const r2 = await call('/users/sara/reset-code', { sub: 'coach', role: 'coach', body: {} });
    run("UPDATE password_resets SET expires_at=? WHERE user_id='sara'", Date.now() - 1);
    expect((await call('/auth/reset', { body: { email: 'sara@test.ma', code: r2.json.code, password: 'nouveau123' } })).status).toBe(401);
  });

  it('le propriétaire envoie un code à un coach', async () => {
    const r = await call('/users/coach/reset-code', { sub: 'owner', role: 'coach', body: {} });
    expect(r.status).toBe(200);
    expect((await call('/auth/reset', { body: { email: 'coach@test.ma', code: r.json.code, password: 'nouveau123' } })).status).toBe(200);
  });

  it('code de secours personnel, à usage unique', async () => {
    expect((await call('/me/recovery-code', { sub: 'owner', role: 'coach', body: { password: 'faux' } })).status).toBe(401);
    const { code } = (await call('/me/recovery-code', { sub: 'owner', role: 'coach', body: { password: 'motdepasse1' } })).json;
    expect(code).toMatch(/^[A-Z0-9]{4}(-[A-Z0-9]{4}){3}$/);
    expect((await call('/me', { sub: 'owner', role: 'coach' })).json.hasRecoveryCode).toBe(true);
    const ok = await call('/auth/reset', { body: { email: 'owner@test.ma', code: code.replace(/-/g, ' '), password: 'nouveau123' } });
    expect(ok.json.usedRecovery).toBe(true);
    expect((await call('/me', { token: ok.json.token })).json.hasRecoveryCode).toBe(false);
    expect((await call('/auth/reset', { body: { email: 'owner@test.ma', code, password: 'encore1234' } })).status).toBe(401);
  });

  it('ignorer une demande', async () => {
    await call('/auth/forgot', { body: { email: 'sara@test.ma' } });
    expect((await call('/password-requests/sara', { sub: 'coach', role: 'coach', method: 'DELETE' })).status).toBe(200);
    expect((await call('/password-requests', { sub: 'coach', role: 'coach' })).json).toEqual([]);
  });
});

describe('codes', () => {
  it('normalise et génère', async () => {
    expect(normalizeCode(' ab-cd 12 ')).toBe('ABCD12');
    const c = recoveryCode();
    expect(c).toHaveLength(19);
    expect(await verifyPassword(normalizeCode(c), await hashPassword(normalizeCode(c)))).toBe(true);
  });
});
