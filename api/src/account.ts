// Suppression du compte par l'utilisateur lui-même (« Mon compte » > « Supprimer mon compte »).
//
// Obligatoire pour Google Play, et droit à l'effacement (loi 09-08 au Maroc, RGPD en Europe) :
// les données sont vraiment effacées, pas masquées.
//
// - Effacé : profil, santé, journal, mesures, photos (D1 et R2), séances, plans, messages et
//   vocaux (dans les deux sens), passkeys, alertes, analyses du coach IA, demandes et codes
//   d'invitation. Pour un coach en plus : page de vente, plats, modèles, formules, réglages
//   de paiement, fiche annuaire, logo, avis reçus, Stripe délié.
// - Gardé sans rien de personnel : la ligne `users` (email remplacé, nom vide, mot de passe
//   impossible, `deleted_at`), pour que les paiements déjà encaissés (comptabilité du coach) et
//   les avis laissés (note et commentaire, signés « Client ») restent cohérents.
// - Client avec un coach : le coach reçoit un avis « X a supprimé son compte ». L'abonnement
//   est retiré, un paiement déclaré en attente est annulé, un paiement par carte ouvert est fermé.
// - Coach avec des clients : chaque client passe au Coach IA (il garde toutes ses données et son
//   programme) et reçoit un avis ; il peut choisir un autre coach dans l'annuaire.
import { expireCheckout, stripeConfigured, type StripeEnv } from './stripe';

type Db = D1Database;
export type AccountEnv = StripeEnv & { DB: Db; PHOTOS?: R2Bucket };

export type DeletedAccount = { role: 'coach' | 'client'; clientsMoved: number; coachNotified: boolean };

/** Prénom seul, pour l'avis laissé à l'autre partie. */
export function firstName(full: string | null | undefined) {
  return String(full ?? '').trim().split(/\s+/)[0] || '';
}

export function clientLeftNotice(name: string) {
  const who = firstName(name) || 'Un client';
  return `${who} a supprimé son compte Coach212. Ses données ont été effacées et il n'apparaît plus dans ta liste.`;
}

export function coachLeftNotice(coachName: string) {
  const who = firstName(coachName) || 'Ton coach';
  return `${who} a fermé son compte Coach212. Le Coach IA te suit maintenant et toutes tes données sont gardées. Tu peux choisir un nouveau coach dans « Mon compte ».`;
}

/** Clés des fichiers (photos, logo, vocaux) liés au compte. */
async function fileKeys(db: Db, uid: string): Promise<string[]> {
  const keys = new Set<string>();
  const u = await db.prepare('SELECT avatar_key FROM users WHERE id=?').bind(uid).first<any>();
  if (u?.avatar_key) keys.add(u.avatar_key);
  const co = await db.prepare('SELECT logo_key FROM coaches WHERE user_id=?').bind(uid).first<any>();
  if (co?.logo_key) keys.add(co.logo_key);
  const { results: photos } = await db.prepare("SELECT data FROM records WHERE user_id=? AND kind='photo'").bind(uid).all<any>();
  for (const p of photos) {
    try {
      const k = JSON.parse(p.data)?.key;
      if (typeof k === 'string' && k) keys.add(k);
    } catch {}
  }
  // Vocaux envoyés et reçus : la conversation disparaît des deux côtés.
  const { results: voices } = await db.prepare('SELECT media_key FROM messages WHERE (from_id=? OR to_id=?) AND media_key IS NOT NULL').bind(uid, uid).all<any>();
  for (const v of voices) keys.add(v.media_key);
  return [...keys];
}

/** Photos dans R2 (si le bucket est branché) : clés connues + tout ce qui commence par « <uid>/ ». */
async function deleteR2(bucket: R2Bucket, uid: string, keys: string[]) {
  const all = new Set(keys);
  let cursor: string | undefined;
  do {
    const page = await bucket.list({ prefix: `${uid}/`, cursor });
    for (const o of page.objects) all.add(o.key);
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  const list = [...all];
  for (let i = 0; i < list.length; i += 1000) await bucket.delete(list.slice(i, i + 1000));
}

/** Paiements par carte encore ouverts : fermés chez Stripe (au mieux) puis marqués expirés. */
async function closeCheckouts(env: AccountEnv, uid: string) {
  const { results } = await env.DB.prepare("SELECT id, account_id FROM stripe_checkouts WHERE (client_id=? OR coach_id=?) AND status='open'").bind(uid, uid).all<any>();
  if (!results.length || !stripeConfigured(env)) return;
  await Promise.all(results.map((r: any) => expireCheckout(env, r.id, r.account_id).catch((e) => console.error('Stripe expire', r.id, (e as Error).message))));
}

/**
 * Efface le compte `uid`. Tout se fait dans un seul lot D1 (tout ou rien), sauf les fichiers R2 et
 * Stripe, traités avant (sans effet sur les données si la suite échoue : on peut relancer).
 */
export async function deleteAccount(env: AccountEnv, uid: string): Promise<DeletedAccount | null> {
  const db = env.DB;
  const u = await db.prepare('SELECT id, role, name, coach_id FROM users WHERE id=? AND deleted_at IS NULL').bind(uid).first<any>();
  if (!u) return null;
  const isCoach = u.role === 'coach';
  const keys = await fileKeys(db, uid);
  await closeCheckouts(env, uid);
  if (env.PHOTOS) await deleteR2(env.PHOTOS, uid, keys);

  let clientsMoved = 0;
  const s: D1PreparedStatement[] = [];
  const q = (sql: string, ...args: unknown[]) => s.push(db.prepare(sql).bind(...args));

  // Fichiers gardés dans D1 : clés connues + préfixes du compte (photos, logo, vocaux envoyés).
  for (const k of keys) q('DELETE FROM photo_blobs WHERE key=?', k);
  q("DELETE FROM photo_blobs WHERE substr(key,1,length(?)+1)=?||'/' OR substr(key,1,length(?)+7)='voice/'||?||'/'", uid, uid, uid, uid);

  // Données personnelles, communes aux clients et aux coachs.
  for (const t of ['profiles', 'records', 'plans', 'passkeys', 'webauthn_challenges', 'limpide_usage', 'food_photo_usage', 'health_doc_usage', 'ai_adjustments', 'ai_chat', 'ai_usage', 'push_subs', 'push_queue', 'notices', 'password_resets']) {
    q(`DELETE FROM ${t} WHERE user_id=?`, uid);
  }
  q('DELETE FROM messages WHERE from_id=? OR to_id=?', uid, uid);
  q('DELETE FROM alerts WHERE client_id=? OR coach_id=?', uid, uid);
  // Paiements : ceux déjà encaissés restent (comptabilité), ceux en attente sont annulés.
  q("UPDATE payments SET status='cancelled' WHERE (client_id=? OR coach_id=?) AND status='pending'", uid, uid);
  q("UPDATE stripe_checkouts SET status='expired', completed_at=datetime('now') WHERE (client_id=? OR coach_id=?) AND status='open'", uid, uid);
  q("UPDATE cmi_orders SET status='expired', store_key_enc=NULL, completed_at=datetime('now') WHERE (client_id=? OR coach_id=?) AND status='open'", uid, uid);

  let coachNotified = false;
  if (isCoach) {
    const n = await db.prepare('SELECT COUNT(*) AS n FROM users WHERE coach_id=? AND deleted_at IS NULL').bind(uid).first<any>();
    clientsMoved = n?.n ?? 0;
    // Ses clients passent au Coach IA et sont prévenus ; leurs données restent les leurs.
    q("INSERT INTO notices (user_id, kind, body) SELECT id, 'coach_deleted', ? FROM users WHERE coach_id=? AND deleted_at IS NULL", coachLeftNotice(u.name), uid);
    q("UPDATE users SET coach_id=NULL, coach_mode='ia' WHERE coach_id=?", uid);
    // Demandes en attente venues de l'annuaire : le client reste suivi par le Coach IA.
    q("UPDATE users SET coach_mode='ia' WHERE coach_id IS NULL AND id IN (SELECT client_id FROM leads WHERE coach_id=? AND client_id IS NOT NULL)", uid);
    q('DELETE FROM subscriptions WHERE coach_id=?', uid);
    q('DELETE FROM coach_links WHERE coach_id=?', uid);
    q('DELETE FROM leads WHERE coach_id=?', uid);
    q('DELETE FROM invites WHERE coach_id=?', uid);
    q('DELETE FROM reviews WHERE coach_id=?', uid);
    for (const t of ['dishes', 'templates', 'coach_pages', 'billing_plans', 'billing_settings']) q(`DELETE FROM ${t} WHERE coach_id=?`, uid);
    q('DELETE FROM coaches WHERE user_id=?', uid);
  } else {
    if (u.coach_id) {
      coachNotified = true;
      q("INSERT INTO notices (user_id, kind, body) VALUES (?, 'client_deleted', ?)", u.coach_id, clientLeftNotice(u.name));
    }
    q('DELETE FROM subscriptions WHERE client_id=?', uid);
    q('DELETE FROM coach_links WHERE client_id=?', uid);
    // Demandes envoyées (annuaire ou page de vente avec son code) et codes d'invitation (nom, téléphone).
    q('DELETE FROM leads WHERE client_id=? OR invite_code IN (SELECT code FROM invites WHERE used_by=?)', uid, uid);
    q('DELETE FROM invites WHERE used_by=?', uid);
    // Avis laissés : gardés sans nom (affichés « Client »), le signalement éventuel reste traitable.
  }

  // Le compte lui-même : plus aucune donnée personnelle, connexion impossible, email libéré.
  q(`UPDATE users SET email='supprime-'||id||'@supprime.invalid', name='', pass_hash='!', coach_id=NULL, coach_mode=NULL,
      avatar_key=NULL, recovery_hash=NULL, health_consent=0, is_admin=0, ai_coach='off', training_split='auto', deleted_at=datetime('now') WHERE id=?`, uid);

  await db.batch(s);
  return { role: u.role, clientsMoved, coachNotified };
}
