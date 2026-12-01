// Paiement par carte des clients par le CMI (Centre Monétique Interbancaire, Maroc).
//
// Stripe n'ouvre pas de compte pour une activité basée au Maroc. Le CMI est la passerelle des
// banques marocaines : le coach signe un contrat « paiement en ligne » avec sa banque, qui lui
// donne un identifiant marchand (clientid) et une clé de hachage (store key).
//
// - Le coach renseigne ces deux identifiants dans l'onglet Paiements, en mode « test » (plateforme
//   de test du CMI, aucun vrai débit) puis « production ». La clé de hachage est chiffrée en
//   AES-GCM avec le secret CMI_ENCRYPTION_KEY du Worker : jamais en clair en base, jamais renvoyée.
// - En mode test, seul le coach peut faire un paiement d'essai ; ses clients ne voient la carte
//   qu'en production.
// - Le client paie sa formule (en dirhams) : l'API crée une commande et renvoie un lien vers
//   /cmi/payer/…, une page qui envoie le formulaire signé au CMI (modèle « 3D Pay Hosting »).
// - Le CMI appelle /cmi/callback de serveur à serveur. Le hash (SHA-512, version « ver3 ») est
//   vérifié avec la clé du coach, puis `applyPayment` prolonge l'abonnement, comme pour Stripe.
//   Réponse « ACTION=POSTAUTH » : le CMI encaisse la pré-autorisation. Sinon rien n'est encaissé.
//
// Sans CMI_ENCRYPTION_KEY, le CMI est simplement caché.
import { Hono } from 'hono';
import { hmac, type Claims } from './crypto';
import { applyPayment, formatMoney, frDay } from './billing';
import { renderNotice } from './vitrine';
import { acceptsCards, type StripeEnv } from './stripe';

type Db = D1Database;
export type CmiEnv = {
  DB: Db;
  JWT_SECRET: string;
  /** Secret servant à chiffrer les clés de hachage CMI des coachs (chaîne aléatoire longue). */
  CMI_ENCRYPTION_KEY?: string;
  APP_URL?: string;
};

export const CMI_GATEWAYS = {
  test: 'https://testpayment.cmi.co.ma/fim/est3Dgate',
  live: 'https://payment.cmi.co.ma/fim/est3Dgate',
} as const;
export type CmiMode = keyof typeof CMI_GATEWAYS;

/** Code ISO 4217 du dirham, la seule devise acceptée ici. */
export const MAD_CODE = '504';
/** Montant du paiement d'essai du coach en mode test (aucun vrai débit). */
export const TEST_AMOUNT_CENTS = 1000;
/** Une page de paiement non utilisée expire après 2 heures. */
const ORDER_TTL_MS = 2 * 3600 * 1000;

export function cmiConfigured(env: Pick<CmiEnv, 'CMI_ENCRYPTION_KEY'>) {
  return (env.CMI_ENCRYPTION_KEY?.trim().length ?? 0) >= 16;
}

type CmiRow = { cmi_client_id?: string | null; cmi_store_key_enc?: string | null; cmi_mode?: string | null } | null | undefined;

/** État du CMI du coach : rien, configuré en test, ou en production. */
export function cmiStatus(row: CmiRow) {
  if (!row?.cmi_client_id || !row.cmi_store_key_enc) return 'none' as const;
  return row.cmi_mode === 'live' ? ('live' as const) : ('test' as const);
}

/** Les clients du coach peuvent-ils payer par carte via le CMI ? (production seulement) */
export function cmiAccepts(env: Pick<CmiEnv, 'CMI_ENCRYPTION_KEY'>, row: CmiRow) {
  return cmiConfigured(env) && cmiStatus(row) === 'live';
}

/** Paiement par carte possible, par Stripe ou par le CMI. */
export function cardProvider(env: Pick<CmiEnv, 'CMI_ENCRYPTION_KEY'> & Pick<StripeEnv, 'STRIPE_SECRET_KEY'>, row: any, currency = 'MAD') {
  if (cmiAccepts(env, row) && currency.toUpperCase() === 'MAD') return 'cmi' as const;
  if (acceptsCards(env, row)) return 'stripe' as const;
  return null;
}

// ---------- Chiffrement de la clé de hachage ----------

const enc = new TextEncoder();
const dec = new TextDecoder();

function b64(bytes: Uint8Array) {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s);
}
function unb64(s: string) {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function aesKey(secret: string) {
  const raw = await crypto.subtle.digest('SHA-256', enc.encode(`coach212-cmi:${secret.trim()}`));
  return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt']);
}

/** Chiffre un secret (AES-256-GCM) lié au coach (données associées) : « v1.<iv>.<chiffré> ». */
export async function encryptSecret(plain: string, secret: string, coachId: string) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: enc.encode(coachId) }, await aesKey(secret), enc.encode(plain));
  return `v1.${b64(iv)}.${b64(new Uint8Array(ct))}`;
}

export async function decryptSecret(stored: string, secret: string, coachId: string) {
  const [v, iv, ct] = stored.split('.');
  if (v !== 'v1' || !iv || !ct) throw new Error('Format de clé inconnu');
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(iv), additionalData: enc.encode(coachId) }, await aesKey(secret), unb64(ct));
  return dec.decode(plain);
}

// ---------- Hash CMI (hashAlgorithm=ver3) ----------

/** Ordre « naturel » insensible à la casse des noms de champs (natcasesort de PHP, utilisé par le kit CMI). */
export function natCaseCompare(a: string, b: string) {
  const re = /(\d+|\D+)/g;
  const xa = a.toLowerCase().match(re) ?? [];
  const xb = b.toLowerCase().match(re) ?? [];
  for (let i = 0; i < Math.min(xa.length, xb.length); i++) {
    const p = xa[i], q = xb[i];
    if (p === q) continue;
    const np = /^\d/.test(p), nq = /^\d/.test(q);
    if (np && nq) return Number(p) - Number(q) || p.localeCompare(q);
    return p < q ? -1 : 1;
  }
  return xa.length - xb.length;
}

const escHash = (v: string) => v.replace(/\\/g, '\\\\').replace(/\|/g, '\\|');

/**
 * Hash CMI « ver3 » : valeurs de tous les champs (sauf hash et encoding) triées par nom,
 * échappées (\ et |), jointes par « | », suivies de la clé de hachage ; SHA-512 puis base64.
 */
export async function cmiHash(params: Record<string, string>, storeKey: string) {
  const keys = Object.keys(params).filter((k) => !['hash', 'encoding'].includes(k.toLowerCase())).sort(natCaseCompare);
  const plain = keys.map((k) => escHash(String(params[k] ?? '').trim())).join('|') + '|' + escHash(storeKey.trim());
  return b64(new Uint8Array(await crypto.subtle.digest('SHA-512', enc.encode(plain))));
}

function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

/** Vérifie le champ HASH d'un retour du CMI. */
export async function verifyCmiHash(params: Record<string, string>, storeKey: string) {
  const key = Object.keys(params).find((k) => k.toLowerCase() === 'hash');
  const got = key ? params[key] : '';
  if (!got || !storeKey) return false;
  return safeEqual(got, await cmiHash(params, storeKey));
}

/** Montant au format attendu par le CMI : « 1200.00 ». */
export const cmiAmount = (cents: number) => (cents / 100).toFixed(2);

/** Le CMI a-t-il accepté le paiement ? */
export function cmiApproved(p: Record<string, string>) {
  return p.ProcReturnCode === '00' && String(p.Response ?? '').toLowerCase() === 'approved';
}

/** Champs du formulaire envoyé au CMI (sans le HASH). */
export function cmiFields(x: {
  merchantId: string;
  oid: string;
  amountCents: number;
  base: string;
  shopUrl: string;
  name?: string | null;
  email?: string | null;
  rnd: string;
  description: string;
}) {
  return {
    clientid: x.merchantId,
    storetype: '3D_PAY_HOSTING',
    TranType: 'PreAuth',
    amount: cmiAmount(x.amountCents),
    currency: MAD_CODE,
    oid: x.oid,
    okUrl: `${x.base}/cmi/retour?etat=ok`,
    failUrl: `${x.base}/cmi/retour?etat=echec`,
    callbackUrl: `${x.base}/cmi/callback`,
    shopurl: x.shopUrl,
    lang: 'fr',
    rnd: x.rnd,
    hashAlgorithm: 'ver3',
    encoding: 'UTF-8',
    CallbackResponse: 'true',
    AutoRedirect: 'true',
    BillToName: (x.name ?? '').replace(/[|\\<>"]/g, ' ').slice(0, 60),
    email: x.email ?? '',
    description: x.description.replace(/[|\\<>"]/g, ' ').slice(0, 120),
  } as Record<string, string>;
}

const escHtml = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

/** Page qui envoie automatiquement le formulaire signé vers la page de paiement du CMI. */
export function renderCmiRedirect(gateway: string, fields: Record<string, string>, label: string) {
  const inputs = Object.entries(fields).map(([k, v]) => `<input type="hidden" name="${escHtml(k)}" value="${escHtml(v)}">`).join('');
  return `<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Paiement sécurisé CMI</title><style>body{font-family:system-ui,sans-serif;background:#0f1222;color:#fff;display:grid;place-items:center;min-height:100vh;margin:0;text-align:center;padding:16px}
button{font:inherit;font-weight:700;background:#7c5cff;color:#fff;border:0;border-radius:12px;padding:14px 22px;margin-top:16px}p{opacity:.8}</style></head>
<body><form id="f" method="post" action="${escHtml(gateway)}">${inputs}<div><h1>Paiement sécurisé</h1><p>${escHtml(label)}</p>
<p>Ouverture de la page de paiement du CMI…</p><button type="submit">Continuer vers le paiement</button></div></form>
<script>document.getElementById('f').submit()</script></body></html>`;
}

// ---------- Commandes ----------

const newOid = () => `C212${crypto.randomUUID().replace(/-/g, '').slice(0, 20).toUpperCase()}`;
export const payToken = (env: CmiEnv, oid: string) => hmac(env.JWT_SECRET, `cmi-pay:${oid}`);
const origin = (c: any) => new URL(c.req.url).origin;

async function createOrder(c: any, o: { purpose: 'subscription' | 'test'; clientId: string | null; coachId: string; row: any; amountCents: number; months: number }) {
  const oid = newOid();
  await c.env.DB.prepare(`INSERT INTO cmi_orders (id,purpose,client_id,coach_id,merchant_id,mode,store_key_enc,amount_cents,currency,months) VALUES (?,?,?,?,?,?,?,?,'MAD',?)`)
    .bind(oid, o.purpose, o.clientId, o.coachId, o.row.cmi_client_id, cmiStatus(o.row) === 'live' ? 'live' : 'test', o.row.cmi_store_key_enc, o.amountCents, o.months).run();
  return { oid, url: `${origin(c)}/cmi/payer/${oid}?t=${await payToken(c.env, oid)}` };
}

/** Paiement accepté par le CMI : prolonge l'abonnement (une seule fois par commande). */
export async function settleCmiOrder(db: Db, order: any, transId: string | null) {
  if (order.status === 'paid') return 'already';
  if (order.purpose === 'test') {
    await db.batch([
      db.prepare("UPDATE cmi_orders SET status='paid', trans_id=?, proc_code='00', store_key_enc=NULL, completed_at=datetime('now') WHERE id=?").bind(transId, order.id),
      db.prepare("UPDATE coaches SET cmi_tested_at=datetime('now') WHERE user_id=? AND cmi_client_id=?").bind(order.coach_id, order.merchant_id),
    ]);
    return 'test';
  }
  let out;
  try {
    out = await applyPayment(db, {
      clientId: order.client_id, coachId: order.coach_id, amountCents: order.amount_cents, months: order.months,
      method: 'cmi', provider: 'cmi', providerRef: order.id, createdBy: 'gateway', note: `Paiement par carte (CMI${transId ? `, transaction ${transId}` : ''})`,
    });
  } catch (e) {
    const done = await db.prepare("SELECT id FROM payments WHERE provider='cmi' AND provider_ref=?").bind(order.id).first<any>();
    if (done) {
      await db.prepare("UPDATE cmi_orders SET status='paid', payment_id=?, store_key_enc=NULL, completed_at=COALESCE(completed_at, datetime('now')) WHERE id=?").bind(done.id, order.id).run();
      return 'already';
    }
    // Plus d'abonnement chez ce coach (client parti ou compte supprimé) : on n'encaisse pas.
    console.error('CMI : paiement sans abonnement', order.id, (e as Error).message);
    await db.batch([
      db.prepare("UPDATE cmi_orders SET status='failed', trans_id=?, error='Aucun abonnement', store_key_enc=NULL, completed_at=datetime('now') WHERE id=?").bind(transId, order.id),
      db.prepare("INSERT INTO notices (user_id, kind, body) VALUES (?, 'orphan_payment', ?)").bind(order.coach_id,
        `💳 Un paiement par carte CMI de ${formatMoney(order.amount_cents, order.currency)} a été refusé par Coach212 car ce client n'a plus d'abonnement chez toi. Rien n'a été encaissé.`),
    ]);
    return 'orphan';
  }
  await db.batch([
    db.prepare("UPDATE cmi_orders SET status='paid', trans_id=?, proc_code='00', payment_id=?, store_key_enc=NULL, completed_at=datetime('now') WHERE id=?").bind(transId, out.id, order.id),
    db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(order.coach_id, order.client_id,
      `✅ Paiement par carte reçu (${formatMoney(order.amount_cents, order.currency)}), merci ! Ton abonnement est prolongé jusqu'au ${frDay(out.periodEnd)}.\n(message automatique)`),
    db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(order.client_id, order.coach_id,
      `💳 J'ai payé ${formatMoney(order.amount_cents, order.currency)} par carte (CMI). Abonnement prolongé jusqu'au ${frDay(out.periodEnd)}.\n(message automatique)`),
  ]);
  return 'paid';
}

/**
 * Traite un appel du CMI (callback serveur). Renvoie le texte attendu par le CMI :
 * « ACTION=POSTAUTH » pour encaisser, « APPROVED » pour accuser réception sans encaisser,
 * « FAILURE » si le hash ou la commande ne correspondent pas.
 */
export async function handleCmiCallback(env: CmiEnv, p: Record<string, string>) {
  const db = env.DB;
  const order = await db.prepare('SELECT * FROM cmi_orders WHERE id=?').bind(String(p.oid ?? '')).first<any>();
  if (!order || !cmiConfigured(env)) return { reply: 'FAILURE', result: 'unknown' };
  const keyEnc = order.store_key_enc
    ?? (await db.prepare('SELECT cmi_store_key_enc FROM coaches WHERE user_id=? AND cmi_client_id=?').bind(order.coach_id, order.merchant_id).first<any>())?.cmi_store_key_enc;
  if (!keyEnc) return { reply: 'FAILURE', result: 'no_key' };
  let storeKey: string;
  try {
    storeKey = await decryptSecret(keyEnc, env.CMI_ENCRYPTION_KEY!, order.coach_id);
  } catch {
    return { reply: 'FAILURE', result: 'no_key' };
  }
  if (!(await verifyCmiHash(p, storeKey))) return { reply: 'FAILURE', result: 'bad_hash' };
  if (p.clientid !== order.merchant_id || (p.currency && p.currency !== MAD_CODE) || Number(p.amount) !== order.amount_cents / 100) {
    console.error('CMI : commande inattendue', order.id, p.clientid, p.amount, p.currency);
    return { reply: 'FAILURE', result: 'mismatch' };
  }
  const transId = p.TransId || null;
  if (!cmiApproved(p)) {
    await db.prepare("UPDATE cmi_orders SET status='failed', trans_id=?, proc_code=?, error=?, completed_at=datetime('now') WHERE id=? AND status='open'")
      .bind(transId, p.ProcReturnCode ?? null, String(p.ErrMsg ?? p.mdErrorMsg ?? '').slice(0, 200) || null, order.id).run();
    return { reply: 'APPROVED', result: 'declined' };
  }
  const result = await settleCmiOrder(db, order, transId);
  return { reply: result === 'orphan' ? 'APPROVED' : 'ACTION=POSTAUTH', result };
}

/** Lit un corps application/x-www-form-urlencoded sans rien perdre (champs en double : le premier). */
export async function formParams(c: any) {
  const out: Record<string, string> = {};
  const text = await c.req.text();
  for (const [k, v] of new URLSearchParams(text)) if (!(k in out)) out[k] = v;
  return out;
}

/** Routes publiques : page de redirection vers le CMI, callback serveur, page de retour. */
export function cmiPublicRoutes() {
  const r = new Hono<{ Bindings: CmiEnv }>();

  r.get('/cmi/payer/:oid', async (c) => {
    const oid = c.req.param('oid');
    const notice = (t: string, x: string) => c.html(renderNotice(t, x), 400);
    if (!cmiConfigured(c.env)) return notice('Paiement indisponible', "Le paiement par carte CMI n'est pas activé sur Coach212.");
    if (c.req.query('t') !== (await payToken(c.env, oid))) return notice('Lien invalide', 'Recommence le paiement depuis l\'app Coach212.');
    const db = c.env.DB;
    const o = await db.prepare(`SELECT o.*, u.name AS client_name, u.email AS client_email, k.name AS coach_name, co.brand_name
      FROM cmi_orders o JOIN users k ON k.id=o.coach_id LEFT JOIN coaches co ON co.user_id=o.coach_id LEFT JOIN users u ON u.id=o.client_id WHERE o.id=?`).bind(oid).first<any>();
    if (!o || o.status !== 'open' || !o.store_key_enc) return notice('Lien expiré', 'Ce paiement est déjà terminé. Recommence depuis l\'app si besoin.');
    if (Date.now() - Date.parse(`${o.created_at.replace(' ', 'T')}Z`) > ORDER_TTL_MS) {
      await db.prepare("UPDATE cmi_orders SET status='expired', store_key_enc=NULL, completed_at=datetime('now') WHERE id=? AND status='open'").bind(oid).run();
      return notice('Lien expiré', 'Ce lien de paiement a expiré. Recommence depuis l\'app Coach212.');
    }
    let storeKey: string;
    try {
      storeKey = await decryptSecret(o.store_key_enc, c.env.CMI_ENCRYPTION_KEY!, o.coach_id);
    } catch {
      return notice('Paiement indisponible', 'Les identifiants CMI du coach sont à renseigner à nouveau.');
    }
    const coachName = o.brand_name || o.coach_name;
    const what = o.purpose === 'test' ? 'Paiement de test (aucun débit réel)' : `Coaching avec ${coachName} · ${o.months === 1 ? '1 mois' : `${o.months} mois`}`;
    const fields = cmiFields({
      merchantId: o.merchant_id, oid, amountCents: o.amount_cents, base: origin(c), shopUrl: c.env.APP_URL || origin(c),
      name: o.client_name ?? coachName, email: o.client_email, rnd: crypto.randomUUID().replace(/-/g, '').slice(0, 20), description: `Coach212 · ${what}`,
    });
    fields.HASH = await cmiHash(fields, storeKey);
    const gateway = CMI_GATEWAYS[o.mode as CmiMode] ?? CMI_GATEWAYS.test;
    c.header('Cache-Control', 'no-store');
    return c.html(renderCmiRedirect(gateway, fields, `${what} · ${formatMoney(o.amount_cents, o.currency)}`));
  });

  // Appel du CMI, de serveur à serveur : seul ce retour, vérifié par le hash, valide le paiement.
  r.post('/cmi/callback', async (c) => {
    const { reply, result } = await handleCmiCallback(c.env, await formParams(c));
    if (result !== 'paid' && result !== 'already' && result !== 'test') console.log('CMI callback', result);
    return c.text(reply);
  });

  // Retour du navigateur après la page CMI (le CMI y fait un POST) : simple message.
  r.on(['GET', 'POST'], '/cmi/retour', (c) => {
    const ok = c.req.query('etat') === 'ok';
    const back = c.env.APP_URL ? `\n\nRetourne dans Coach212 : ${c.env.APP_URL}` : '\n\nTu peux fermer cette page et revenir dans l\'app Coach212.';
    if (c.req.query('pour') === 'ia') {
      return ok
        ? c.html(renderNotice('Merci, ton paiement est reçu !', `Ton Coach IA est activé dans quelques secondes. Reviens dans l'app et touche « J'ai payé, actualiser ».${back}`))
        : c.html(renderNotice('Paiement non abouti', `Le paiement a été refusé ou annulé : aucun montant n'a été prélevé. Tu peux réessayer depuis l'app.${back}`));
    }
    if (c.req.query('pour') === 'abonnement') {
      return ok
        ? c.html(renderNotice('Merci, ton paiement est reçu !', `Ton abonnement Coach212 est activé dans quelques secondes. Dans l'app, ouvre « Mon compte » pour le voir.${back}`))
        : c.html(renderNotice('Paiement non abouti', `Le paiement a été refusé ou annulé : aucun montant n'a été prélevé. Tu peux réessayer depuis « Mon compte ».${back}`));
    }
    if (ok) return c.html(renderNotice('Merci, ton paiement est reçu !', `Ton abonnement est prolongé dans quelques secondes. Ton coach est prévenu.${back}`));
    return c.html(renderNotice('Paiement non abouti', `Le paiement a été refusé ou annulé : aucun montant n'a été prélevé. Tu peux réessayer depuis « Mon abonnement ».${back}`));
  });

  return r;
}

/** Routes connectées : identifiants CMI du coach, paiement d'essai, paiement du client. */
export function cmiRoutes() {
  const r = new Hono<{ Bindings: CmiEnv & StripeEnv; Variables: { user: Claims } }>();
  const coachOnly = async (c: any, next: () => Promise<void>) => {
    if (c.get('user').role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
    await next();
  };
  r.use('/coach/cmi', coachOnly);
  r.use('/coach/cmi/*', coachOnly);

  const coach = (c: any) => c.env.DB.prepare('SELECT * FROM coaches WHERE user_id=?').bind(c.get('user').sub).first();
  const statusJson = async (c: any, row: any) => {
    const last = row ? await c.env.DB.prepare("SELECT status, proc_code, error, created_at FROM cmi_orders WHERE coach_id=? AND purpose='test' ORDER BY created_at DESC, rowid DESC LIMIT 1").bind(c.get('user').sub).first() : null;
    return {
      available: cmiConfigured(c.env),
      status: cmiStatus(row),
      acceptsCards: cmiAccepts(c.env, row),
      clientId: row?.cmi_client_id ?? null,
      hasStoreKey: !!row?.cmi_store_key_enc,
      testedAt: row?.cmi_tested_at ?? null,
      lastTest: last ? { status: last.status, code: last.proc_code, error: last.error, at: last.created_at } : null,
      callbackUrl: `${origin(c)}/cmi/callback`,
    };
  };

  r.get('/coach/cmi', async (c) => c.json(await statusJson(c, await coach(c))));

  // Enregistre les identifiants marchand. La clé n'est demandée qu'à la première saisie
  // ou quand l'identifiant change (sinon on garde la clé déjà chiffrée).
  r.put('/coach/cmi', async (c) => {
    if (!cmiConfigured(c.env)) return c.json({ error: "Le paiement CMI n'est pas encore activé sur Coach212." }, 503);
    const me = c.get('user').sub;
    const row = await coach(c);
    if (!row) return c.json({ error: 'Profil coach introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    const clientId = String(b.clientId ?? '').replace(/\s/g, '');
    const storeKey = String(b.storeKey ?? '').trim();
    const mode = b.mode === 'live' ? 'live' : 'test';
    if (!/^[A-Za-z0-9]{4,32}$/.test(clientId)) return c.json({ error: "Identifiant marchand (Client ID) invalide : chiffres et lettres, tel que donné par le CMI." }, 400);
    if (storeKey && (storeKey.length < 6 || storeKey.length > 128 || /[\s|\\]/.test(storeKey))) return c.json({ error: 'Clé de hachage invalide : recopie-la exactement, sans espace.' }, 400);
    const sameMerchant = row.cmi_client_id === clientId && !!row.cmi_store_key_enc;
    if (!storeKey && !sameMerchant) return c.json({ error: 'Renseigne la clé de hachage (store key) donnée par le CMI.' }, 400);
    const keyEnc = storeKey ? await encryptSecret(storeKey, c.env.CMI_ENCRYPTION_KEY!, me) : row.cmi_store_key_enc;
    const changed = !sameMerchant || !!storeKey;
    await c.env.DB.prepare(`UPDATE coaches SET cmi_client_id=?, cmi_store_key_enc=?, cmi_mode=?, cmi_tested_at=CASE WHEN ? THEN NULL ELSE cmi_tested_at END, cmi_updated_at=datetime('now') WHERE user_id=?`)
      .bind(clientId, keyEnc, mode, changed ? 1 : 0, me).run();
    return c.json(await statusJson(c, await coach(c)));
  });

  // Retirer le CMI : les clients ne voient plus la carte, les identifiants sont effacés.
  r.delete('/coach/cmi', async (c) => {
    const me = c.get('user').sub;
    await c.env.DB.batch([
      c.env.DB.prepare("UPDATE coaches SET cmi_client_id=NULL, cmi_store_key_enc=NULL, cmi_mode=NULL, cmi_tested_at=NULL, cmi_updated_at=datetime('now') WHERE user_id=?").bind(me),
      c.env.DB.prepare("UPDATE cmi_orders SET status='expired', store_key_enc=NULL, completed_at=datetime('now') WHERE coach_id=? AND status='open'").bind(me),
    ]);
    return c.json(await statusJson(c, null));
  });

  // Paiement d'essai du coach sur la plateforme de test du CMI (mode test uniquement).
  r.post('/coach/cmi/test', async (c) => {
    if (!cmiConfigured(c.env)) return c.json({ error: "Le paiement CMI n'est pas encore activé sur Coach212." }, 503);
    const row = await coach(c);
    if (cmiStatus(row) !== 'test') return c.json({ error: 'Le paiement d\'essai se fait en mode test. Repasse en mode test pour essayer.' }, 409);
    const o = await createOrder(c, { purpose: 'test', clientId: null, coachId: c.get('user').sub, row, amountCents: TEST_AMOUNT_CENTS, months: 1 });
    return c.json({ url: o.url, id: o.oid, amount: TEST_AMOUNT_CENTS / 100 });
  });

  // Le client paie sa formule par carte. Si son coach n'a pas le CMI en production,
  // la demande passe à Stripe (stripe.ts).
  r.post('/me/subscription/checkout', async (c, next) => {
    const me = c.get('user');
    if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
    const db = c.env.DB;
    const s = await db.prepare(`SELECT s.* FROM subscriptions s JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id WHERE s.client_id=?`).bind(me.sub).first<any>();
    const row = s ? await db.prepare('SELECT * FROM coaches WHERE user_id=?').bind(s.coach_id).first<any>() : null;
    if (!s || cardProvider(c.env, row, s.currency) !== 'cmi') return next();
    const b = await c.req.json<any>().catch(() => ({}));
    const months = Math.max(1, Math.min(24, Math.round(Number(b.months ?? s.months)) || s.months));
    const amount = Math.round((s.price_cents * months) / s.months);
    if (amount < 1000) return c.json({ error: 'Montant trop faible pour un paiement par carte' }, 400);
    const o = await createOrder(c, { purpose: 'subscription', clientId: me.sub, coachId: s.coach_id, row, amountCents: amount, months });
    return c.json({ url: o.url, id: o.oid, amount: amount / 100, months, provider: 'cmi' });
  });

  return r;
}
