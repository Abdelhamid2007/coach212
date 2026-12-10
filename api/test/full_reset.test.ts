import { beforeEach, describe, expect, it } from 'vitest';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { testD1 } from './d1';

const SECRET = 'secret-de-test';
let db: ReturnType<typeof testD1>;
let deleted: string[];

const env = () =>
  ({ DB: db, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'x', PHOTOS: { delete: async (k: string[]) => void deleted.push(...k) } }) as any;
async function reset(sub: string, role: 'coach' | 'client', body: unknown = { confirm: 'TOUT' }) {
  const res = await app.fetch(
    new Request('https://api.test/me/reset', {
      method: 'POST',
      headers: { Authorization: `Bearer ${await signJwt({ sub, role, coach: null }, SECRET)}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }),
    env(),
  );
  return { status: res.status, json: (await res.json().catch(() => null)) as any };
}
const run = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).run(...(args as any[]));
const count = (table: string, col: string, uid: string) => (db.raw.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE ${col}=?`).get(uid) as any).n;
const rec = (uid: string, kind: string, id: string, d: unknown) =>
  run('INSERT INTO records (user_id,kind,id,date,data) VALUES (?,?,?,?,?)', uid, kind, id, '2026-11-20', JSON.stringify(d));

beforeEach(() => {
  db = testD1();
  deleted = [];
  run("INSERT INTO users (id,email,name,pass_hash,role) VALUES ('coach','coach@test.ma','Coach','x','coach')");
  for (const id of ['sara', 'yassine']) {
    run("INSERT INTO users (id,email,name,pass_hash,role,coach_id) VALUES (?,?,?,'x','client','coach')", id, `${id}@test.ma`, id);
    run('INSERT INTO profiles (user_id,data) VALUES (?,?)', id, '{"weightKg":80}');
    for (const k of ['food', 'session', 'measurement', 'daylog', 'checkin', 'healthdoc', 'swap']) rec(id, k, `${k}1`, { a: 1 });
    rec(id, 'photo', 'ph1', { key: `${id}/face-1` });
    run('INSERT INTO photo_blobs (key,content_type,data) VALUES (?,?,?)', `${id}/face-1`, 'image/jpeg', 'x');
    run("INSERT INTO plans (user_id,kind,data) VALUES (?,'training','{}'), (?,'loads','{}'), (?,'targets','{}')", id, id, id);
    run("INSERT INTO ai_chat (user_id,role,text) VALUES (?,'user','salut')", id);
    run("INSERT INTO messages (from_id,to_id,body) VALUES (?,'coach','bonjour')", id);
  }
});

describe('Recommencer à zéro (tout effacer)', () => {
  it('efface profil, journal, séances, photos, plans et Coach IA, garde le compte et les messages', async () => {
    const r = await reset('sara', 'client');
    expect(r.status).toBe(200);
    expect(r.json).toMatchObject({ ok: true, records: 8, plans: 3, files: 1 });
    expect(count('profiles', 'user_id', 'sara')).toBe(0);
    expect(count('records', 'user_id', 'sara')).toBe(0);
    expect(count('plans', 'user_id', 'sara')).toBe(0);
    expect(count('ai_chat', 'user_id', 'sara')).toBe(0);
    expect(count('photo_blobs', 'key', 'sara/face-1')).toBe(0);
    expect(deleted).toEqual(['sara/face-1']);
    expect(count('users', 'id', 'sara')).toBe(1);
    expect((db.raw.prepare("SELECT coach_id FROM users WHERE id='sara'").get() as any).coach_id).toBe('coach');
    expect(count('messages', 'from_id', 'sara')).toBe(1);
  });

  it("ne touche pas aux données d'un autre client", async () => {
    await reset('sara', 'client');
    expect(count('profiles', 'user_id', 'yassine')).toBe(1);
    expect(count('records', 'user_id', 'yassine')).toBe(8);
    expect(count('photo_blobs', 'key', 'yassine/face-1')).toBe(1);
  });

  it('refuse sans la confirmation exacte ou pour un coach', async () => {
    expect((await reset('sara', 'client', { confirm: true })).status).toBe(400);
    expect((await reset('coach', 'coach')).status).toBe(403);
    expect(count('profiles', 'user_id', 'sara')).toBe(1);
  });

  it('peut être relancé sans erreur', async () => {
    await reset('sara', 'client');
    expect((await reset('sara', 'client')).json).toMatchObject({ ok: true, records: 0, plans: 0, files: 0 });
  });
});
