import { beforeEach, describe, expect, it } from 'vitest';
import { app } from '../src/index';
import { hashPassword, signJwt } from '../src/crypto';
import { clientLeftNotice, coachLeftNotice, firstName } from '../src/account';
import { settleCheckout } from '../src/stripe';
import { testD1 } from './d1';

const SECRET = 'secret-de-test';
let db: ReturnType<typeof testD1>;
let hash: string;

const env = () => ({ DB: db, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'x' }) as any;
const token = (sub: string, role: 'coach' | 'client', coach: string | null = null) => signJwt({ sub, role, coach }, SECRET);
async function call(path: string, sub: string, role: 'coach' | 'client', init: { method?: string; body?: unknown } = {}) {
  const res = await app.fetch(
    new Request(`https://api.test${path}`, {
      method: init.method ?? 'GET',
      headers: { Authorization: `Bearer ${await token(sub, role)}`, 'Content-Type': 'application/json' },
      body: init.body === undefined ? undefined : JSON.stringify(init.body),
    }),
    env(),
  );
  return { status: res.status, json: (await res.json().catch(() => null)) as any };
}
const run = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).run(...(args as any[]));
const count = (sql: string, ...args: unknown[]) => Number((db.raw.prepare(sql).get(...(args as any[])) as any).n);
const blob = new Uint8Array([1, 2, 3]);

beforeEach(async () => {
  db = testD1();
  hash ??= await hashPassword('motdepasse1');
  const user = (id: string, role: string, name: string, coach: string | null = null, admin = 0) =>
    run('INSERT INTO users (id,email,name,pass_hash,role,coach_id,is_admin,avatar_key) VALUES (?,?,?,?,?,?,?,?)', id, `${id}@test.ma`, name, hash, role, coach, admin, `${id}/avatar-1`);
  user('owner', 'coach', 'Propriétaire', null, 1);
  user('coach', 'coach', 'Karim Coach');
  user('sara', 'client', 'Sara Alami', 'coach');
  user('yassine', 'client', 'Yassine B', 'coach');
  run("INSERT INTO coaches (user_id,plan,status,logo_key,listed,stripe_account_id) VALUES ('coach','essai','actif','coach/logo-1',1,'acct_1')");
  run("INSERT INTO coach_pages (coach_id,slug,data,published) VALUES ('coach','karim','{}',1)");
  run("INSERT INTO dishes (id,coach_id,data) VALUES ('d1','coach','{}')");
  run("INSERT INTO templates (id,coach_id,kind,data) VALUES ('t1','coach','training','{}')");
  run("INSERT INTO billing_settings (coach_id) VALUES ('coach')");
  run("INSERT INTO billing_plans (id,coach_id,name,price_cents) VALUES ('p1','coach','Mensuel',40000)");
  for (const c of ['sara', 'yassine']) {
    run("INSERT INTO coach_links (id,client_id,coach_id) VALUES (?,?, 'coach')", `l-${c}`, c);
    run("INSERT INTO subscriptions (client_id,coach_id,plan_id,plan_name,price_cents,start_date,paid_until) VALUES (?, 'coach','p1','Mensuel',40000,'2026-11-01','2026-11-30')", c);
    run('INSERT INTO profiles (user_id,data) VALUES (?,?)', c, '{"poids":70}');
    run("INSERT INTO records (user_id,kind,id,date,data) VALUES (?,'photo','ph1','2026-11-01',?)", c, JSON.stringify({ key: `${c}/2026-11-01-face-1` }));
    run("INSERT INTO records (user_id,kind,id,date,data) VALUES (?,'daylog','2026-11-01','2026-11-01','{}')", c);
    run("INSERT INTO plans (user_id,kind,data) VALUES (?,'training','{}')", c);
    run('INSERT INTO photo_blobs (key,content_type,data) VALUES (?,?,?)', `${c}/2026-11-01-face-1`, 'image/jpeg', blob);
    run('INSERT INTO photo_blobs (key,content_type,data) VALUES (?,?,?)', `${c}/avatar-1`, 'image/jpeg', blob);
  }
  run("INSERT INTO photo_blobs (key,content_type,data) VALUES ('coach/logo-1','image/png',?)", blob);
  run("INSERT INTO photo_blobs (key,content_type,data) VALUES ('coach/avatar-1','image/png',?)", blob);
  run("INSERT INTO photo_blobs (key,content_type,data) VALUES ('voice/coach/v1','audio/mp4',?)", blob);
  run("INSERT INTO photo_blobs (key,content_type,data) VALUES ('voice/sara/v2','audio/mp4',?)", blob);
  run("INSERT INTO messages (from_id,to_id,body,media_key) VALUES ('coach','sara','🎤 0:05','voice/coach/v1')");
  run("INSERT INTO messages (from_id,to_id,body,media_key) VALUES ('sara','coach','🎤 0:03','voice/sara/v2')");
  run("INSERT INTO messages (from_id,to_id,body) VALUES ('coach','yassine','Salut')");
  run("INSERT INTO alerts (client_id,coach_id,date,data) VALUES ('sara','coach','2026-11-29','{}')");
  run("INSERT INTO invites (code,coach_id,used_by,client_name,phone) VALUES ('ABC','coach','sara','Sara','0600000000')");
  run("INSERT INTO leads (id,coach_id,name,phone,data,status,invite_code) VALUES ('lead1','coach','Sara','0600000000','{}','accepted','ABC')");
  run("INSERT INTO reviews (id,coach_id,client_id,rating,comment) VALUES ('r1','coach','sara',5,'Top coach')");
  run("INSERT INTO payments (id,client_id,coach_id,amount_cents,method,status,created_by,paid_at) VALUES ('pay1','sara','coach',40000,'virement','paid','coach','2026-11-01')");
  run("INSERT INTO payments (id,client_id,coach_id,amount_cents,method,status,created_by) VALUES ('pay2','sara','coach',40000,'virement','pending','client')");
  run("INSERT INTO stripe_checkouts (id,client_id,coach_id,account_id,amount_cents) VALUES ('cs_1','sara','coach','acct_1',40000)");
  run("INSERT INTO passkeys (id,user_id,public_key) VALUES ('pk1','sara',?)", blob);
  run("INSERT INTO ai_adjustments (user_id,trigger,status,reason) VALUES ('sara','cron','applied','ok')");
});

describe('suppression de compte', () => {
  it('prénom seul dans les avis laissés', () => {
    expect(firstName('  Sara Alami ')).toBe('Sara');
    expect(clientLeftNotice('')).toMatch(/^Un client a supprimé/);
    expect(coachLeftNotice('Karim Coach')).toMatch(/^Karim a fermé son compte/);
  });

  it('refuse sans le bon mot de passe', async () => {
    const r = await call('/me/account/delete', 'sara', 'client', { method: 'POST', body: { password: 'faux' } });
    expect(r.status).toBe(401);
    expect(count("SELECT COUNT(*) n FROM users WHERE id='sara' AND deleted_at IS NULL")).toBe(1);
  });

  it('refuse le compte propriétaire', async () => {
    const r = await call('/me/account/delete', 'owner', 'coach', { method: 'POST', body: { password: 'motdepasse1' } });
    expect(r.status).toBe(403);
  });

  it('client : efface ses données, prévient le coach, garde paiement encaissé et avis sans nom', async () => {
    const r = await call('/me/account/delete', 'sara', 'client', { method: 'POST', body: { password: 'motdepasse1' } });
    expect(r.status).toBe(200);
    expect(r.json).toMatchObject({ ok: true, role: 'client', coachNotified: true });

    const u = db.raw.prepare("SELECT * FROM users WHERE id='sara'").get() as any;
    expect(u).toMatchObject({ name: '', email: 'supprime-sara@supprime.invalid', pass_hash: '!', coach_id: null, avatar_key: null, health_consent: 0 });
    expect(u.deleted_at).toBeTruthy();
    for (const t of ['profiles', 'records', 'plans', 'passkeys', 'ai_adjustments']) expect(count(`SELECT COUNT(*) n FROM ${t} WHERE user_id='sara'`)).toBe(0);
    expect(count("SELECT COUNT(*) n FROM photo_blobs WHERE key LIKE 'sara/%' OR key LIKE 'voice/sara/%' OR key='voice/coach/v1'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM messages WHERE from_id='sara' OR to_id='sara'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM alerts WHERE client_id='sara'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM subscriptions WHERE client_id='sara'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM invites WHERE used_by='sara'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM leads WHERE id='lead1'")).toBe(0);
    // Comptabilité du coach : le paiement encaissé reste, celui en attente est annulé, le paiement par carte fermé.
    expect((db.raw.prepare("SELECT status FROM payments WHERE id='pay1'").get() as any).status).toBe('paid');
    expect((db.raw.prepare("SELECT status FROM payments WHERE id='pay2'").get() as any).status).toBe('cancelled');
    expect((db.raw.prepare("SELECT status FROM stripe_checkouts WHERE id='cs_1'").get() as any).status).toBe('expired');
    // Le reste du coach et de l'autre client est intact.
    expect(count("SELECT COUNT(*) n FROM photo_blobs WHERE key LIKE 'yassine/%'")).toBe(2);
    expect(count("SELECT COUNT(*) n FROM messages WHERE to_id='yassine'")).toBe(1);

    // Le coach : avis affiché, client absent de sa liste, avis public signé « Client ».
    const me = await call('/me', 'coach', 'coach');
    expect(me.json.notices).toHaveLength(1);
    expect(me.json.notices[0].body).toMatch(/^Sara a supprimé son compte/);
    const clients = await call('/coach/clients', 'coach', 'coach');
    expect(clients.json.map((c: any) => c.id)).toEqual(['yassine']);
    const reviews = await call('/coach/reviews', 'coach', 'coach');
    expect(reviews.json.reviews[0]).toMatchObject({ author: 'Client', rating: 5 });
    const del = await call(`/me/notices/${me.json.notices[0].id}`, 'coach', 'coach', { method: 'DELETE' });
    expect(del.status).toBe(200);
    expect((await call('/me', 'coach', 'coach')).json.notices).toHaveLength(0);

    // Payé par carte juste avant de supprimer : le coach est prévenu pour rembourser.
    expect(await settleCheckout(db, { id: 'cs_1', amount_total: 40000 }, 'acct_1')).toBe('orphan');
    expect((await call('/me', 'coach', 'coach')).json.notices[0].body).toMatch(/client qui a supprimé son compte/);
    expect(count("SELECT COUNT(*) n FROM messages WHERE from_id='sara'")).toBe(0);

    // L'ancien jeton ne marche plus et l'email peut resservir.
    expect((await call('/me', 'sara', 'client')).status).toBe(401);
    run("INSERT INTO users (id,email,name,pass_hash,role) VALUES ('sara2','sara@test.ma','Sara',?, 'client')", hash);
  });

  it('coach : ses clients passent au Coach IA avec leurs données, tout le côté coach est effacé', async () => {
    const r = await call('/me/account/delete', 'coach', 'coach', { method: 'POST', body: { password: 'motdepasse1' } });
    expect(r.status).toBe(200);
    expect(r.json).toMatchObject({ role: 'coach', clientsMoved: 2 });

    for (const c of ['sara', 'yassine']) {
      const u = db.raw.prepare('SELECT coach_id, coach_mode FROM users WHERE id=?').get(c) as any;
      expect(u).toEqual({ coach_id: null, coach_mode: 'ia' });
      expect(count('SELECT COUNT(*) n FROM profiles WHERE user_id=?', c)).toBe(1);
      expect(count('SELECT COUNT(*) n FROM plans WHERE user_id=?', c)).toBe(1);
      expect(count('SELECT COUNT(*) n FROM subscriptions WHERE client_id=?', c)).toBe(0);
      const me = await call('/me', c, 'client');
      expect(me.json.coachMode).toBe('ia');
      expect(me.json.notices[0].body).toMatch(/^Karim a fermé son compte/);
    }
    for (const t of ['dishes', 'templates', 'coach_pages', 'billing_plans', 'billing_settings', 'leads', 'invites', 'reviews', 'coach_links']) {
      expect(count(`SELECT COUNT(*) n FROM ${t} WHERE coach_id='coach'`)).toBe(0);
    }
    expect(count("SELECT COUNT(*) n FROM coaches WHERE user_id='coach'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM photo_blobs WHERE key LIKE 'coach/%' OR key LIKE 'voice/%'")).toBe(0);
    expect(count("SELECT COUNT(*) n FROM messages WHERE from_id='coach' OR to_id='coach'")).toBe(0);
    expect((db.raw.prepare("SELECT status FROM payments WHERE id='pay1'").get() as any).status).toBe('paid');

    // Le propriétaire ne le voit plus dans son tableau de bord.
    const admin = await call('/admin/overview', 'owner', 'coach');
    expect(admin.json.coaches.map((c: any) => c.id)).toEqual(['owner']);
  });
});
