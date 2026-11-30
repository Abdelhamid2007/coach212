// Identifiants : nom, email et mot de passe modifiables dans « Mon compte », et mot de passe oublié.
//
// Mot de passe oublié, sans service d'email à configurer :
// - « Mot de passe oublié » sur l'écran de connexion crée une demande. Le coach du client la voit dans son
//   espace (le propriétaire de Coach212 pour un coach ou un client du Coach IA) et envoie en un geste,
//   par WhatsApp, un code à usage unique valable 24 h.
// - Chacun peut aussi créer dans « Mon compte » un code de secours personnel, à usage unique, qui remplace
//   le mot de passe oublié sans l'aide de personne (seul moyen pour le propriétaire s'il est le seul admin).
// Changer de mot de passe déconnecte les autres appareils (users.session_version, vérifié à chaque requête).
import { Hono } from 'hono';
import { hashPassword, randomCode, verifyPassword, type Claims } from './crypto';
import type { Env } from './index';

export const RESET_TTL_MS = 24 * 3600 * 1000;
export const RESET_MAX_ATTEMPTS = 5;
/** Délai minimal entre deux demandes « mot de passe oublié » pour un même compte. */
export const FORGOT_COOLDOWN_MIN = 10;

export function validEmail(e: unknown): e is string {
  return typeof e === 'string' && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e) && e.length < 200;
}
export function validPassword(p: unknown): p is string {
  return typeof p === 'string' && p.length >= 8 && p.length < 200;
}
export const cleanEmail = (e: unknown) => String(e ?? '').toLowerCase().trim();
export const cleanName = (n: unknown) => String(n ?? '').replace(/\s+/g, ' ').trim().slice(0, 100);

/** Code tapé par l'utilisateur : majuscules, sans espaces ni tirets. */
export const normalizeCode = (c: unknown) => String(c ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');

/** Code de secours lisible : 16 caractères en 4 groupes (ABCD-EFGH-…). */
export function recoveryCode(): string {
  return (randomCode(16).match(/.{4}/g) as string[]).join('-');
}

type Issue = (c: any, u: any) => Promise<{ token: string; user: unknown }>;
type IsAdmin = (c: any, uid: string) => Promise<boolean>;

const NOT_FOUND_MSG = 'Code incorrect ou expiré';

/** Routes publiques : demande « mot de passe oublié » et nouveau mot de passe avec un code. */
export function credentialPublicRoutes(issue: Issue) {
  const r = new Hono<{ Bindings: Env }>();

  r.post('/auth/forgot', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const email = cleanEmail(b.email);
    if (!validEmail(email)) return c.json({ error: 'Email invalide' }, 400);
    const u = await c.env.DB.prepare('SELECT id FROM users WHERE email=? AND deleted_at IS NULL').bind(email).first<any>();
    if (u) {
      await c.env.DB.prepare(`INSERT INTO password_resets (user_id, requested_at) VALUES (?, datetime('now'))
        ON CONFLICT(user_id) DO UPDATE SET requested_at=datetime('now')
        WHERE password_resets.requested_at IS NULL OR password_resets.requested_at < datetime('now', ?)`)
        .bind(u.id, `-${FORGOT_COOLDOWN_MIN} minutes`).run();
    }
    // Même réponse que le compte existe ou non : on ne révèle pas qui est inscrit.
    return c.json({ ok: true });
  });

  r.post('/auth/reset', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const email = cleanEmail(b.email);
    const code = normalizeCode(b.code);
    if (!validPassword(b.password)) return c.json({ error: 'Nouveau mot de passe : 8 caractères minimum' }, 400);
    if (!email || code.length < 6) return c.json({ error: NOT_FOUND_MSG }, 401);
    const u = await c.env.DB.prepare('SELECT * FROM users WHERE email=? AND deleted_at IS NULL').bind(email).first<any>();
    if (!u) return c.json({ error: NOT_FOUND_MSG }, 401);

    // 1) Code de secours personnel.
    let usedRecovery = false;
    if (u.recovery_hash && code.length === 16 && (await verifyPassword(code, u.recovery_hash))) usedRecovery = true;

    // 2) Code envoyé par le coach ou le propriétaire.
    if (!usedRecovery) {
      const row = await c.env.DB.prepare('SELECT * FROM password_resets WHERE user_id=?').bind(u.id).first<any>();
      const live = row?.code_hash && Number(row.expires_at) > Date.now() && Number(row.attempts) < RESET_MAX_ATTEMPTS;
      if (!live) return c.json({ error: NOT_FOUND_MSG }, 401);
      if (!(await verifyPassword(code, row.code_hash))) {
        await c.env.DB.prepare('UPDATE password_resets SET attempts=attempts+1 WHERE user_id=?').bind(u.id).run();
        const left = RESET_MAX_ATTEMPTS - Number(row.attempts) - 1;
        return c.json({ error: left > 0 ? `${NOT_FOUND_MSG} (encore ${left} essai${left > 1 ? 's' : ''})` : 'Code annulé après trop d\'essais : demande un nouveau code.' }, 401);
      }
    }

    const sv = Number(u.session_version ?? 0) + 1;
    await c.env.DB.batch([
      c.env.DB.prepare(`UPDATE users SET pass_hash=?, session_version=?${usedRecovery ? ', recovery_hash=NULL' : ''} WHERE id=?`)
        .bind(await hashPassword(b.password), sv, u.id),
      c.env.DB.prepare('DELETE FROM password_resets WHERE user_id=?').bind(u.id),
    ]);
    return c.json({ ...(await issue(c, { ...u, session_version: sv })), usedRecovery });
  });

  return r;
}

/** Routes connectées : modifier ses identifiants, code de secours, codes envoyés par le coach / le propriétaire. */
export function credentialRoutes(issue: Issue, isAdmin: IsAdmin) {
  const r = new Hono<{ Bindings: Env; Variables: { user: Claims } }>();

  const me = async (c: any) => c.env.DB.prepare('SELECT * FROM users WHERE id=? AND deleted_at IS NULL').bind(c.get('user').sub).first();
  const checkPassword = async (u: any, p: unknown) => !!u && (await verifyPassword(String(p ?? ''), u.pass_hash));

  r.put('/me/name', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const name = cleanName(b.name);
    if (name.length < 2) return c.json({ error: 'Nom trop court' }, 400);
    await c.env.DB.prepare('UPDATE users SET name=? WHERE id=? AND deleted_at IS NULL').bind(name, c.get('user').sub).run();
    return c.json({ name });
  });

  r.put('/me/email', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const u: any = await me(c);
    if (!u) return c.json({ error: 'Compte introuvable' }, 404);
    if (!(await checkPassword(u, b.password))) return c.json({ error: 'Mot de passe incorrect' }, 401);
    const email = cleanEmail(b.email);
    if (!validEmail(email)) return c.json({ error: 'Email invalide' }, 400);
    if (email === u.email) return c.json({ email, ownerKept: false });
    const taken = await c.env.DB.prepare('SELECT 1 FROM users WHERE email=? AND id<>?').bind(email, u.id).first();
    if (taken) return c.json({ error: 'Cet email est déjà utilisé' }, 409);
    // Propriétaire reconnu par ADMIN_EMAILS : il le reste avec son nouvel email (droits gardés sur le compte).
    const ownerKept = !u.is_admin && (await isAdmin(c, u.id));
    await c.env.DB.prepare(`UPDATE users SET email=?${ownerKept ? ', is_admin=1' : ''} WHERE id=?`).bind(email, u.id).run();
    return c.json({ email, ownerKept });
  });

  r.put('/me/password', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const u: any = await me(c);
    if (!u) return c.json({ error: 'Compte introuvable' }, 404);
    if (!(await checkPassword(u, b.password))) return c.json({ error: 'Mot de passe actuel incorrect' }, 401);
    if (!validPassword(b.newPassword)) return c.json({ error: 'Nouveau mot de passe : 8 caractères minimum' }, 400);
    const sv = Number(u.session_version ?? 0) + 1;
    await c.env.DB.batch([
      c.env.DB.prepare('UPDATE users SET pass_hash=?, session_version=? WHERE id=?').bind(await hashPassword(b.newPassword), sv, u.id),
      c.env.DB.prepare('DELETE FROM password_resets WHERE user_id=?').bind(u.id),
    ]);
    // Nouveau jeton pour cet appareil ; les autres appareils sont déconnectés.
    return c.json(await issue(c, { ...u, session_version: sv }));
  });

  // Code de secours : montré une seule fois, l'ancien ne marche plus.
  r.post('/me/recovery-code', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const u: any = await me(c);
    if (!(await checkPassword(u, b.password))) return c.json({ error: 'Mot de passe incorrect' }, 401);
    const code = recoveryCode();
    await c.env.DB.prepare('UPDATE users SET recovery_hash=? WHERE id=?').bind(await hashPassword(normalizeCode(code)), u.id).run();
    return c.json({ code });
  });

  /** Qui peut envoyer un code à `uid` : son coach, ou le propriétaire de Coach212. */
  async function helper(c: any, uid: string): Promise<any | null> {
    const myId = c.get('user').sub;
    if (uid === myId) return null;
    const t = await c.env.DB.prepare('SELECT id, name, email, role, coach_id FROM users WHERE id=? AND deleted_at IS NULL').bind(uid).first();
    if (!t) return null;
    if (t.role === 'client' && t.coach_id === myId) return t;
    return (await isAdmin(c, myId)) ? t : null;
  }

  /** Téléphone connu du client (code d'invitation ou demande de coaching), pour WhatsApp. */
  const phoneOf = async (c: any, uid: string): Promise<string | null> => {
    const r = await c.env.DB.prepare(`SELECT phone FROM invites WHERE used_by=? AND phone IS NOT NULL AND phone<>''
      UNION ALL SELECT phone FROM leads WHERE client_id=? AND phone IS NOT NULL AND phone<>'' LIMIT 1`).bind(uid, uid).first();
    return r?.phone ?? null;
  };

  // Demandes « mot de passe oublié » que je peux traiter.
  r.get('/password-requests', async (c) => {
    const myId = c.get('user').sub;
    const admin = await isAdmin(c, myId);
    if (c.get('user').role !== 'coach' && !admin) return c.json([]);
    // Coach : ses clients. Propriétaire : en plus, les coachs et les clients sans coach humain.
    const { results } = await c.env.DB.prepare(`SELECT u.id, u.name, u.email, u.role, r.requested_at FROM password_resets r
      JOIN users u ON u.id=r.user_id
      WHERE r.requested_at IS NOT NULL AND r.requested_at >= datetime('now','-7 days') AND u.deleted_at IS NULL AND u.id<>?
        AND (u.coach_id=? ${admin ? "OR u.role='coach' OR u.coach_id IS NULL" : ''})
      ORDER BY r.requested_at DESC LIMIT 50`).bind(myId, myId).all<any>();
    return c.json(await Promise.all(results.map(async (x) => ({
      userId: x.id, name: x.name, email: x.email, role: x.role, requestedAt: x.requested_at, phone: await phoneOf(c, x.id),
    }))));
  });

  // Le coach (ou le propriétaire) crée un code à usage unique, valable 24 h, à envoyer par WhatsApp.
  r.post('/users/:uid/reset-code', async (c) => {
    const t = await helper(c, c.req.param('uid'));
    if (!t) return c.json({ error: 'Accès refusé' }, 403);
    const code = randomCode(8);
    const expiresAt = Date.now() + RESET_TTL_MS;
    await c.env.DB.prepare(`INSERT INTO password_resets (user_id, requested_at, code_hash, issued_by, expires_at, attempts) VALUES (?, NULL, ?, ?, ?, 0)
      ON CONFLICT(user_id) DO UPDATE SET requested_at=NULL, code_hash=excluded.code_hash, issued_by=excluded.issued_by, expires_at=excluded.expires_at, attempts=0`)
      .bind(t.id, await hashPassword(code), c.get('user').sub, expiresAt).run();
    return c.json({ code, expiresAt, name: t.name, email: t.email, phone: await phoneOf(c, t.id) });
  });

  // Demande ignorée (fausse demande, ou déjà réglée de vive voix).
  r.delete('/password-requests/:uid', async (c) => {
    const t = await helper(c, c.req.param('uid'));
    if (!t) return c.json({ error: 'Accès refusé' }, 403);
    await c.env.DB.prepare('UPDATE password_resets SET requested_at=NULL WHERE user_id=?').bind(t.id).run();
    return c.json({ ok: true });
  });

  return r;
}
