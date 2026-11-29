// API Coach212 : Cloudflare Worker + D1 + R2.
import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { hashPassword, verifyPassword, signJwt, verifyJwt, randomCode, hmac, type Claims } from './crypto';
import { searchImages } from './images';

export interface Env {
  DB: D1Database;
  /** Facultatif : sans R2, les photos sont stockées dans D1. */
  PHOTOS?: R2Bucket;
  JWT_SECRET: string;
  COACH_SIGNUP_CODE: string;
  PEXELS_KEY?: string;
  ALLOWED_ORIGIN?: string;
}

type Vars = { user: Claims };
const app = new Hono<{ Bindings: Env; Variables: Vars }>();

const RECORD_KINDS = new Set(['measurement', 'daylog', 'food', 'checkin', 'session', 'photo']);
const PLAN_KINDS = new Set(['nutrition', 'training', 'targets']);
const ID_RE = /^[A-Za-z0-9_\-:.]{1,80}$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_JSON = 64 * 1024;

app.use('*', async (c, next) => {
  const origin = c.env.ALLOWED_ORIGIN || '*';
  return cors({ origin, allowHeaders: ['Authorization', 'Content-Type'], allowMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'] })(c, next);
});

app.onError((err, c) => {
  console.error(err);
  return c.json({ error: 'Erreur serveur' }, 500);
});

const bad = (msg: string) => new Response(JSON.stringify({ error: msg }), { status: 400, headers: { 'Content-Type': 'application/json' } });

function validEmail(e: unknown): e is string {
  return typeof e === 'string' && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e) && e.length < 200;
}
function validPassword(p: unknown): p is string {
  return typeof p === 'string' && p.length >= 8 && p.length < 200;
}

async function issue(c: { env: Env }, u: { id: string; role: 'coach' | 'client'; coach_id: string | null; name: string; email: string }) {
  const token = await signJwt({ sub: u.id, role: u.role, coach: u.coach_id }, c.env.JWT_SECRET);
  return { token, user: { id: u.id, role: u.role, coachId: u.coach_id, name: u.name, email: u.email } };
}

// ---------- Authentification ----------
app.post('/auth/register-coach', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  if (!c.env.COACH_SIGNUP_CODE || b.signupCode !== c.env.COACH_SIGNUP_CODE) return c.json({ error: 'Code coach invalide' }, 403);
  if (!validEmail(b.email) || !validPassword(b.password) || !b.name) return bad('Email, nom ou mot de passe (8 caractères min.) invalide');
  const id = crypto.randomUUID();
  const email = b.email.toLowerCase().trim();
  try {
    await c.env.DB.prepare('INSERT INTO users (id,email,name,pass_hash,role) VALUES (?,?,?,?,?)')
      .bind(id, email, String(b.name).slice(0, 100), await hashPassword(b.password), 'coach').run();
  } catch {
    return c.json({ error: 'Cet email est déjà utilisé' }, 409);
  }
  return c.json(await issue(c, { id, role: 'coach', coach_id: null, name: b.name, email }));
});

app.post('/auth/register-client', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  if (!validEmail(b.email) || !validPassword(b.password) || !b.name) return bad('Email, nom ou mot de passe (8 caractères min.) invalide');
  if (b.healthConsent !== true) return bad('Le consentement au traitement des données de santé est requis');
  const code = String(b.invite || '').toUpperCase().trim();
  const inv = await c.env.DB.prepare('SELECT coach_id FROM invites WHERE code=? AND used_by IS NULL').bind(code).first<{ coach_id: string }>();
  if (!inv) return c.json({ error: "Code d'invitation invalide ou déjà utilisé" }, 403);
  const id = crypto.randomUUID();
  const email = b.email.toLowerCase().trim();
  try {
    await c.env.DB.batch([
      c.env.DB.prepare('INSERT INTO users (id,email,name,pass_hash,role,coach_id,health_consent) VALUES (?,?,?,?,?,?,1)')
        .bind(id, email, String(b.name).slice(0, 100), await hashPassword(b.password), 'client', inv.coach_id),
      c.env.DB.prepare('UPDATE invites SET used_by=? WHERE code=? AND used_by IS NULL').bind(id, code),
    ]);
  } catch {
    return c.json({ error: 'Cet email est déjà utilisé' }, 409);
  }
  return c.json(await issue(c, { id, role: 'client', coach_id: inv.coach_id, name: b.name, email }));
});

app.post('/auth/login', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE email=?').bind(String(b.email || '').toLowerCase().trim()).first<any>();
  if (!u || !(await verifyPassword(String(b.password || ''), u.pass_hash))) return c.json({ error: 'Email ou mot de passe incorrect' }, 401);
  return c.json(await issue(c, u));
});

// Photos : lecture via URL signée (les balises <img> ne peuvent pas envoyer d'en-tête)
app.get('/photos/:key{.+}', async (c) => {
  const key = c.req.param('key');
  const exp = Number(c.req.query('exp'));
  const sig = c.req.query('sig') || '';
  if (!exp || exp < Date.now() / 1000 || sig !== (await hmac(c.env.JWT_SECRET, `${key}:${exp}`))) return c.text('Lien expiré', 403);
  const headers = (type: string) => ({ 'Content-Type': type, 'Cache-Control': 'private, max-age=3600' });
  if (c.env.PHOTOS) {
    const obj = await c.env.PHOTOS.get(key);
    if (obj) return new Response(obj.body, { headers: headers(obj.httpMetadata?.contentType || 'image/jpeg') });
  }
  const row = await c.env.DB.prepare('SELECT content_type, data FROM photo_blobs WHERE key=?').bind(key).first<any>();
  if (!row) return c.text('Introuvable', 404);
  return new Response(new Uint8Array(row.data as ArrayBuffer | number[]), { headers: headers(row.content_type) });
});

async function signedPhotoUrl(c: { env: Env; req: { url: string } }, key: string) {
  const exp = Math.floor(Date.now() / 1000) + 6 * 3600;
  const sig = await hmac(c.env.JWT_SECRET, `${key}:${exp}`);
  const base = new URL(c.req.url).origin;
  return `${base}/photos/${key}?exp=${exp}&sig=${sig}`;
}

// ---------- Tout ce qui suit demande un jeton ----------
app.use('*', async (c, next) => {
  const h = c.req.header('Authorization') || '';
  const claims = h.startsWith('Bearer ') ? await verifyJwt(h.slice(7), c.env.JWT_SECRET) : null;
  if (!claims) return c.json({ error: 'Non connecté' }, 401);
  c.set('user', claims);
  await next();
});

/** Le demandeur peut-il lire/écrire les données de `uid` ? (lui-même, ou son coach) */
async function canAccess(c: any, uid: string): Promise<boolean> {
  const me: Claims = c.get('user');
  if (me.sub === uid) return true;
  if (me.role !== 'coach') return false;
  const row = await c.env.DB.prepare('SELECT 1 FROM users WHERE id=? AND coach_id=?').bind(uid, me.sub).first();
  return !!row;
}

app.get('/me', async (c) => {
  const me = c.get('user');
  const u = await c.env.DB.prepare('SELECT id,email,name,role,coach_id FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  let coach = null;
  if (u.coach_id) coach = await c.env.DB.prepare('SELECT id,name FROM users WHERE id=?').bind(u.coach_id).first();
  return c.json({ id: u.id, email: u.email, name: u.name, role: u.role, coachId: u.coach_id, coach });
});

// ---------- Coach ----------
app.post('/coach/invites', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const code = randomCode();
  await c.env.DB.prepare('INSERT INTO invites (code,coach_id) VALUES (?,?)').bind(code, me.sub).run();
  return c.json({ code });
});

app.get('/coach/clients', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`
    SELECT u.id, u.name, u.email, u.created_at,
      (SELECT data FROM profiles p WHERE p.user_id=u.id) AS profile,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='daylog') AS last_log,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='checkin') AS last_checkin,
      (SELECT data FROM records r WHERE r.user_id=u.id AND r.kind='measurement' ORDER BY date DESC LIMIT 1) AS last_measurement,
      (SELECT COUNT(*) FROM messages m WHERE m.from_id=u.id AND m.to_id=? AND m.read_at IS NULL) AS unread
    FROM users u WHERE u.coach_id=? ORDER BY u.name`).bind(me.sub, me.sub).all<any>();
  return c.json(results.map((r) => ({
    id: r.id, name: r.name, email: r.email, createdAt: r.created_at,
    profile: r.profile ? JSON.parse(r.profile) : null,
    lastLog: r.last_log, lastCheckin: r.last_checkin,
    lastMeasurement: r.last_measurement ? JSON.parse(r.last_measurement) : null,
    unread: r.unread,
  })));
});

// ---------- Profil ----------
app.get('/users/:uid/profile', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const row = await c.env.DB.prepare('SELECT data, updated_at FROM profiles WHERE user_id=?').bind(uid).first<any>();
  return c.json(row ? { data: JSON.parse(row.data), updatedAt: row.updated_at } : { data: null });
});

app.put('/users/:uid/profile', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const text = await c.req.text();
  if (text.length > MAX_JSON) return bad('Profil trop volumineux');
  JSON.parse(text);
  await c.env.DB.prepare(`INSERT INTO profiles (user_id,data,updated_at) VALUES (?,?,datetime('now'))
    ON CONFLICT(user_id) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(uid, text).run();
  return c.json({ ok: true });
});

// ---------- Enregistrements (mesures, journal, bilans, séances, photos) ----------
app.get('/users/:uid/records/:kind', async (c) => {
  const { uid, kind } = c.req.param();
  if (!RECORD_KINDS.has(kind)) return bad('Type inconnu');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const from = c.req.query('from') || '0000-00-00';
  const to = c.req.query('to') || '9999-99-99';
  const { results } = await c.env.DB.prepare('SELECT id,date,data,updated_at FROM records WHERE user_id=? AND kind=? AND date>=? AND date<=? ORDER BY date, id LIMIT 2000')
    .bind(uid, kind, from, to).all<any>();
  const out = [];
  for (const r of results) {
    const data = JSON.parse(r.data);
    if (kind === 'photo' && data.key) data.url = await signedPhotoUrl(c, data.key);
    out.push({ id: r.id, date: r.date, data, updatedAt: r.updated_at });
  }
  return c.json(out);
});

app.put('/users/:uid/records/:kind/:id', async (c) => {
  const { uid, kind, id } = c.req.param();
  if (!RECORD_KINDS.has(kind) || kind === 'photo' || !ID_RE.test(id)) return bad('Requête invalide');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const body = await c.req.json<any>().catch(() => null);
  if (!body || !DATE_RE.test(body.date) || typeof body.data !== 'object') return bad('Date ou données invalides');
  const text = JSON.stringify(body.data);
  if (text.length > MAX_JSON) return bad('Données trop volumineuses');
  await c.env.DB.prepare(`INSERT INTO records (user_id,kind,id,date,data,updated_at) VALUES (?,?,?,?,?,datetime('now'))
    ON CONFLICT(user_id,kind,id) DO UPDATE SET date=excluded.date, data=excluded.data, updated_at=excluded.updated_at`)
    .bind(uid, kind, id, body.date, text).run();
  return c.json({ ok: true });
});

app.delete('/users/:uid/records/:kind/:id', async (c) => {
  const { uid, kind, id } = c.req.param();
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  if (kind === 'photo') {
    const row = await c.env.DB.prepare('SELECT data FROM records WHERE user_id=? AND kind=? AND id=?').bind(uid, kind, id).first<any>();
    if (row) {
      const key = JSON.parse(row.data).key;
      if (c.env.PHOTOS) await c.env.PHOTOS.delete(key);
      await c.env.DB.prepare('DELETE FROM photo_blobs WHERE key=?').bind(key).run();
    }
  }
  await c.env.DB.prepare('DELETE FROM records WHERE user_id=? AND kind=? AND id=?').bind(uid, kind, id).run();
  return c.json({ ok: true });
});

// Envoi d'une photo de progression (corps entier : face / profil / dos)
app.post('/users/:uid/photos', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const form = await c.req.formData();
  const file = form.get('file') as unknown as File | null;
  const date = String(form.get('date') || '');
  const pose = String(form.get('pose') || 'face');
  if (!file || typeof file === 'string' || !DATE_RE.test(date)) return bad('Photo ou date manquante');
  const maxSize = c.env.PHOTOS ? 8 * 1024 * 1024 : 1536 * 1024;
  if (file.size > maxSize) return bad(`Photo trop lourde (${Math.round(maxSize / 1024 / 1024 * 10) / 10} Mo max.)`);
  const type = file.type && file.type.startsWith('image/') ? file.type : 'image/jpeg';
  const id = crypto.randomUUID();
  const key = `${uid}/${date}-${pose}-${id}`;
  const bytes = await file.arrayBuffer();
  if (c.env.PHOTOS) {
    await c.env.PHOTOS.put(key, bytes, { httpMetadata: { contentType: type } });
  } else {
    // Sans R2 : la photo est gardée dans la base D1.
    await c.env.DB.prepare('INSERT INTO photo_blobs (key, content_type, data) VALUES (?,?,?)').bind(key, type, bytes).run();
  }
  const data = { key, pose: ['face', 'profil', 'dos'].includes(pose) ? pose : 'face' };
  await c.env.DB.prepare("INSERT INTO records (user_id,kind,id,date,data) VALUES (?, 'photo', ?, ?, ?)").bind(uid, id, date, JSON.stringify(data)).run();
  return c.json({ id, date, data: { ...data, url: await signedPhotoUrl(c, key) } });
});

// ---------- Plans assignés ----------
app.get('/users/:uid/plans/:kind', async (c) => {
  const { uid, kind } = c.req.param();
  if (!PLAN_KINDS.has(kind)) return bad('Type inconnu');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const row = await c.env.DB.prepare('SELECT data,updated_at FROM plans WHERE user_id=? AND kind=?').bind(uid, kind).first<any>();
  return c.json(row ? { data: JSON.parse(row.data), updatedAt: row.updated_at } : { data: null });
});

app.put('/users/:uid/plans/:kind', async (c) => {
  const { uid, kind } = c.req.param();
  const me = c.get('user');
  if (!PLAN_KINDS.has(kind)) return bad('Type inconnu');
  if (me.role !== 'coach' || !(await canAccess(c, uid))) return c.json({ error: 'Réservé au coach du client' }, 403);
  const text = await c.req.text();
  if (text.length > MAX_JSON * 4) return bad('Plan trop volumineux');
  JSON.parse(text);
  await c.env.DB.prepare(`INSERT INTO plans (user_id,kind,data,updated_at) VALUES (?,?,?,datetime('now'))
    ON CONFLICT(user_id,kind) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(uid, kind, text).run();
  return c.json({ ok: true });
});

// ---------- Plats du coach ----------
function coachIdOf(me: Claims) {
  return me.role === 'coach' ? me.sub : me.coach || '';
}

app.get('/dishes', async (c) => {
  const { results } = await c.env.DB.prepare('SELECT id,data FROM dishes WHERE coach_id=?').bind(coachIdOf(c.get('user'))).all<any>();
  return c.json(results.map((r) => ({ ...JSON.parse(r.data), id: r.id })));
});

app.put('/dishes/:id', async (c) => {
  const me = c.get('user');
  const id = c.req.param('id');
  if (me.role !== 'coach' || !ID_RE.test(id)) return c.json({ error: 'Réservé au coach' }, 403);
  const text = await c.req.text();
  if (text.length > MAX_JSON) return bad('Plat trop volumineux');
  JSON.parse(text);
  const existing = await c.env.DB.prepare('SELECT coach_id FROM dishes WHERE id=?').bind(id).first<any>();
  if (existing && existing.coach_id !== me.sub) return c.json({ error: 'Accès refusé' }, 403);
  await c.env.DB.prepare(`INSERT INTO dishes (id,coach_id,data,updated_at) VALUES (?,?,?,datetime('now'))
    ON CONFLICT(id) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(id, me.sub, text).run();
  return c.json({ ok: true });
});

app.delete('/dishes/:id', async (c) => {
  const me = c.get('user');
  await c.env.DB.prepare('DELETE FROM dishes WHERE id=? AND coach_id=?').bind(c.req.param('id'), me.sub).run();
  return c.json({ ok: true });
});

// ---------- Messagerie ----------
async function canMessage(c: any, other: string) {
  const me: Claims = c.get('user');
  if (me.role === 'client') return other === me.coach;
  return canAccess(c, other);
}

app.get('/messages/:other', async (c) => {
  const me = c.get('user');
  const other = c.req.param('other');
  if (!(await canMessage(c, other))) return c.json({ error: 'Accès refusé' }, 403);
  const after = Number(c.req.query('after') || 0);
  const { results } = await c.env.DB.prepare(`SELECT id,from_id,to_id,body,created_at,read_at FROM messages
    WHERE id>? AND ((from_id=? AND to_id=?) OR (from_id=? AND to_id=?)) ORDER BY id LIMIT 500`)
    .bind(after, me.sub, other, other, me.sub).all<any>();
  await c.env.DB.prepare("UPDATE messages SET read_at=datetime('now') WHERE from_id=? AND to_id=? AND read_at IS NULL").bind(other, me.sub).run();
  return c.json(results.map((m) => ({ id: m.id, from: m.from_id, to: m.to_id, body: m.body, createdAt: m.created_at, read: !!m.read_at })));
});

app.post('/messages/:other', async (c) => {
  const me = c.get('user');
  const other = c.req.param('other');
  if (!(await canMessage(c, other))) return c.json({ error: 'Accès refusé' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  const body = String(b.body || '').trim();
  if (!body || body.length > 4000) return bad('Message vide ou trop long');
  const r = await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?) RETURNING id, created_at').bind(me.sub, other, body).first<any>();
  return c.json({ id: r.id, from: me.sub, to: other, body, createdAt: r.created_at, read: false });
});

app.get('/messages-unread', async (c) => {
  const me = c.get('user');
  const r = await c.env.DB.prepare('SELECT COUNT(*) AS n FROM messages WHERE to_id=? AND read_at IS NULL').bind(me.sub).first<any>();
  return c.json({ unread: r?.n ?? 0 });
});

// ---------- Recherche de photos de plats ----------
app.get('/images/search', async (c) => {
  const q = (c.req.query('q') || '').trim();
  if (!q) return c.json([]);
  return c.json(await searchImages(q, c.env.PEXELS_KEY));
});

export default app;
