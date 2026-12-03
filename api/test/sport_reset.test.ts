import { beforeEach, describe, expect, it } from 'vitest';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { testD1 } from './d1';

const SECRET = 'secret-de-test';
let db: ReturnType<typeof testD1>;

const env = () => ({ DB: db, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'x' }) as any;
async function reset(sub: string, role: 'coach' | 'client', body: unknown = { confirm: true }) {
  const res = await app.fetch(
    new Request('https://api.test/me/sport-data/reset', {
      method: 'POST',
      headers: { Authorization: `Bearer ${await signJwt({ sub, role, coach: null }, SECRET)}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }),
    env(),
  );
  return { status: res.status, json: (await res.json().catch(() => null)) as any };
}
const run = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).run(...(args as any[]));
const kinds = (uid: string) => (db.raw.prepare('SELECT kind FROM records WHERE user_id=? ORDER BY kind').all(uid) as any[]).map((r) => r.kind);
const data = (uid: string, kind: string) => JSON.parse((db.raw.prepare('SELECT data FROM records WHERE user_id=? AND kind=?').get(uid, kind) as any).data);
const rec = (uid: string, kind: string, id: string, d: unknown) =>
  run('INSERT INTO records (user_id,kind,id,date,data) VALUES (?,?,?,?,?)', uid, kind, id, '2026-11-20', JSON.stringify(d));

beforeEach(() => {
  db = testD1();
  for (const id of ['sara', 'yassine']) {
    run("INSERT INTO users (id,email,name,pass_hash,role) VALUES (?,?,?,'x','client')", id, `${id}@test.ma`, id);
    run('INSERT INTO profiles (user_id,data) VALUES (?,?)', id, '{"weightKg":80}');
    rec(id, 'food', 'f1', { name: 'Msemen', kcal: 300 });
    rec(id, 'session', 's1', { workout: 'Jambes', exercises: [] });
    rec(id, 'measurement', '2026-11-20', { weight: 79.5, waist: 90 });
    rec(id, 'daylog', '2026-11-20', { mealsEaten: ['breakfast'], workoutDone: true, workout: 'Poussée', swaps: { a: 'b' }, waterMl: 1500, steps: 8000, context: { mode: 'bureau' } });
    rec(id, 'checkin', '2026-11-20', { energy: 4, weight: 79.5, notes: 'ok' });
    rec(id, 'photo', 'ph1', { key: `${id}/face` });
    rec(id, 'swap', 'exercices', { swaps: { x: 'y' } });
    run("INSERT INTO plans (user_id,kind,data) VALUES (?,'training','{}'), (?,'loads','{}'), (?,'targets','{}')", id, id, id);
  }
  run("INSERT INTO users (id,email,name,pass_hash,role) VALUES ('coach','coach@test.ma','Coach','x','coach')");
});

describe('Recommencer à zéro', () => {
  it('efface repas, séances, poids et mensurations, garde le reste', async () => {
    const r = await reset('sara', 'client');
    expect(r.status).toBe(200);
    expect(r.json).toMatchObject({ ok: true, records: 3, days: 1 });
    expect(kinds('sara')).toEqual(['checkin', 'daylog', 'photo', 'swap']);
    expect(data('sara', 'daylog')).toEqual({ waterMl: 1500, steps: 8000, context: { mode: 'bureau' } });
    expect(data('sara', 'checkin')).toEqual({ energy: 4, notes: 'ok' });
    const plans = (db.raw.prepare('SELECT kind FROM plans WHERE user_id=? ORDER BY kind').all('sara') as any[]).map((p) => p.kind);
    expect(plans).toEqual(['targets', 'training']);
    expect((db.raw.prepare('SELECT data FROM profiles WHERE user_id=?').get('sara') as any).data).toBe('{"weightKg":80}');
  });

  it("ne touche pas aux données d'un autre client", async () => {
    await reset('sara', 'client');
    expect(kinds('yassine')).toEqual(['checkin', 'daylog', 'food', 'measurement', 'photo', 'session', 'swap']);
    expect(data('yassine', 'daylog').mealsEaten).toEqual(['breakfast']);
  });

  it('refuse sans confirmation ou pour un coach', async () => {
    expect((await reset('sara', 'client', {})).status).toBe(400);
    expect((await reset('coach', 'coach')).status).toBe(403);
    expect(kinds('sara')).toContain('session');
  });

  it('peut être relancé sans erreur', async () => {
    await reset('sara', 'client');
    const r = await reset('sara', 'client');
    expect(r.json).toMatchObject({ ok: true, records: 0, days: 0 });
  });
});
