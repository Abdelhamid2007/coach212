// API Coach212 : Cloudflare Worker + D1 + R2.
import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { hashPassword, verifyPassword, signJwt, verifyJwt, randomCode, hmac, type Claims } from './crypto';
import { searchImages } from './images';
import { googleGymDetails, searchGyms } from './gyms';
import { allowedWhileSuspended, billingRoutes, isClientSuspended, sendReminders } from './billing';
import { VOICE_MAX_BYTES, VOICE_MAX_MS, VOICE_TYPES, voiceLabel } from './voice';
import { cleanPage, parseLead, renderNotice, renderPage, slugify, validSlug, type PageData } from './vitrine';
import { parseSplit, storedSplit } from './training';
import { access, addDays, canGrow, cleanBrandName, monthlyRevenue, normalizeColor, PLANS, STATUSES, subscriptionJson, TRIAL_DAYS, type CoachRow } from './coaches';
import { cleanListing, cleanReview, COMMENT_MAX, followedDays, followedLabel, LANGUAGES, listingMissing, matches, NEW_COACH_REVIEWS, parseListing, priceFrom, REVIEW_PROMPT_DAYS, reviewEligibility, reviewerName, roundRating, sortDirectory, SPECIALTIES, type DirectoryEntry, type Link } from './marketplace';
import { AiCoachError, checkClaude, CLIENT_RUN_DAYS, DEFAULT_MODEL } from './ai_coach';
import { adjustmentJson, aiActive, aiHistory, failPending, revertAdjustment, runAiCoach, runWeeklyAiCoach, startPending, toBase64 } from './ai_coach_db';
import { langInstruction, parseLang } from './lang';
import { BUDGET_MESSAGE, budgetFrom, modelFor, overAiBudget, recordAiUsage } from './ai_usage';
import { adminEmails, ownerPublicRoutes, ownerRoutes, BLOCKED_MESSAGE } from './owner';
import { CHAT_DAILY_LIMIT, CHAT_MAX_CHARS, chatClient, chatJson, sendChat, sentToday } from './ai_chat';
import { applyReferral, referralInfo } from './referral';
import { aiAccess } from './ai_plan';
import { allowedEndpoint, sendDuePushes, sendPush, vapidKeys } from './webpush';
import { DOC_DAILY_LIMIT, healthDocClient, isPdf, MAX_IMAGE_BYTES, MAX_PAGES, MAX_PDF_BYTES, parseHealthDoc, type DocFile } from './health_doc';
import { DAILY_LIMIT, foodPhotoClient, friendlyError, giveBackSlot, MAX_BYTES, sniffImageType, takeDailySlot } from './food_photo';
import { acceptsCards, MAX_FEE_PERCENT, parseFeePercent, platformFeePercent, setPlatformFeePercent, stripeConfigured, stripePublicRoutes, stripeRoutes } from './stripe';
import { cardProvider, cmiPublicRoutes, cmiRoutes } from './cmi';
import { planPrices, platformPublicRoutes, platformRoutes, readSettings } from './platform';
import { deleteAccount } from './account';
import { resetSportData } from './sport_reset';
import { resetAllData } from './full_reset';
import { credentialPublicRoutes, credentialRoutes, validEmail, validPassword } from './credentials';
import { appUpdateRoutes, type UpdateEnv } from './app_update';
import { LimpideError, MAX_BATCH, productAlert, profileToLimpide, scanBatch, scanOne, summarizeBasket } from './limpide';
import {
  generateAuthenticationOptions,
  generateRegistrationOptions,
  verifyAuthenticationResponse,
  verifyRegistrationResponse,
} from '@simplewebauthn/server';

export interface Env extends UpdateEnv {
  DB: D1Database;
  /** Facultatif : sans R2, les photos sont stockées dans D1. */
  PHOTOS?: R2Bucket;
  JWT_SECRET: string;
  COACH_SIGNUP_CODE: string;
  PEXELS_KEY?: string;
  /** Google Maps Places API (New) : horaires des salles de sport (« Ma salle »). Sans clé : OpenStreetMap. */
  GOOGLE_PLACES_KEY?: string;
  /** Clé de l'API Limpide (analyse de produits par code-barres). */
  LIMPIDE_API_KEY?: string;
  LIMPIDE_URL?: string;
  LIMPIDE?: { fetch: (input: string, init?: RequestInit) => Promise<Response> };
  ALLOWED_ORIGIN?: string;
  /** Domaine du site pour les passkeys (ex. coach212.pages.dev). */
  RP_ID?: string;
  /** Emails des super-admins Coach212, séparés par des virgules (en plus de users.is_admin). */
  ADMIN_EMAILS?: string;
  /** Clé de l'API Anthropic pour le coach IA (secret, jamais dans le dépôt). */
  ANTHROPIC_API_KEY?: string;
  /** Modèle Claude du coach IA (claude-opus-5-5 par défaut). */
  AI_MODEL?: string;
  /** Clé secrète Stripe de la plateforme Coach212 (sk_live_… ou sk_test_…). Sans elle, pas de paiement par carte. */
  STRIPE_SECRET_KEY?: string;
  /** Secret du webhook Connect Stripe (whsec_…). */
  STRIPE_WEBHOOK_SECRET?: string;
  /** Commission Coach212 sur les paiements par carte, en % (0 par défaut). */
  PLATFORM_FEE_PERCENT?: string;
  /** Adresse du site Coach212, affichée après un paiement Stripe. */
  APP_URL?: string;
  /** Secret qui chiffre les clés de hachage CMI des coachs (chaîne aléatoire longue). Sans lui, pas de CMI. */
  CMI_ENCRYPTION_KEY?: string;
}

type Vars = { user: Claims };
const app = new Hono<{ Bindings: Env; Variables: Vars }>();

// swap : exercices remplacés par le client pour ses prochaines séances (appareil absent dans sa salle).
// healthdoc : valeurs d'analyses, de scan DEXA ou de test InBody validées par le client (le document n'est pas gardé).
const RECORD_KINDS = new Set(['measurement', 'daylog', 'food', 'checkin', 'session', 'photo', 'basket', 'swap', 'healthdoc']);
const PLAN_KINDS = new Set(['nutrition', 'training', 'targets', 'challenges', 'loads']);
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


type UserRow = { id: string; role: 'coach' | 'client'; coach_id: string | null; name: string; email: string; avatar_key?: string | null; session_version?: number | null };

async function avatarUrl(c: { env: Env; req: { url: string } }, key: string | null | undefined) {
  // Lien long (30 j) : la photo s'affiche aussi sur l'écran « Bon retour », avant la connexion.
  return key ? await signedPhotoUrl(c, key, 30 * 24 * 3600) : null;
}

async function issue(c: { env: Env; req: { url: string } }, u: UserRow) {
  // sv : version de session, augmentée quand le mot de passe change (les anciens jetons sont refusés).
  const token = await signJwt({ sub: u.id, role: u.role, coach: u.coach_id, sv: u.session_version ?? 0 }, c.env.JWT_SECRET);
  return { token, user: { id: u.id, role: u.role, coachId: u.coach_id, name: u.name, email: u.email, avatarUrl: await avatarUrl(c, u.avatar_key) } };
}

// ---------- Authentification ----------
app.post('/auth/register-coach', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  // Inscription ouverte à tous les coachs : essai gratuit de 14 jours.
  // Avec le code COACH_SIGNUP_CODE (ancien parcours), le compte est actif tout de suite.
  if (!validEmail(b.email) || !validPassword(b.password) || !b.name) return bad('Email, nom ou mot de passe (8 caractères min.) invalide');
  const withCode = !!c.env.COACH_SIGNUP_CODE && b.signupCode === c.env.COACH_SIGNUP_CODE;
  const id = crypto.randomUUID();
  const email = b.email.toLowerCase().trim();
  try {
    await c.env.DB.batch([
      c.env.DB.prepare('INSERT INTO users (id,email,name,pass_hash,role) VALUES (?,?,?,?,?)')
        .bind(id, email, String(b.name).slice(0, 100), await hashPassword(b.password), 'coach'),
      c.env.DB.prepare('INSERT INTO coaches (user_id,brand_name,plan,status,trial_ends_at) VALUES (?,?,?,?,?)')
        .bind(id, cleanBrandName(b.brandName), withCode ? 'fondateur' : 'essai', withCode ? 'actif' : 'essai', withCode ? null : addDays(today(), TRIAL_DAYS)),
    ]);
  } catch {
    return c.json({ error: 'Cet email est déjà utilisé' }, 409);
  }
  return c.json(await issue(c, { id, role: 'coach', coach_id: null, name: b.name, email }));
});

app.post('/auth/register-client', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  if (!validEmail(b.email) || !validPassword(b.password) || !b.name) return bad('Email, nom ou mot de passe (8 caractères min.) invalide');
  if (b.healthConsent !== true) return bad('Le consentement au traitement des données de santé est requis');
  // Coach IA seul : le client est suivi par le Coach IA dès l'inscription (plus de code coach).
  const id = crypto.randomUUID();
  const email = b.email.toLowerCase().trim();
  try {
    await c.env.DB.prepare("INSERT INTO users (id,email,name,pass_hash,role,coach_id,coach_mode,health_consent,ai_trial_start) VALUES (?,?,?,?,?,NULL,'ia',1,date('now'))")
      .bind(id, email, String(b.name).slice(0, 100), await hashPassword(b.password), 'client').run();
  } catch {
    return c.json({ error: 'Cet email est déjà utilisé' }, 409);
  }
  // Parrainage : code facultatif d'un ami (jours de Coach IA offerts aux deux).
  if (b.ref) await applyReferral(c.env.DB, id, b.ref).catch(() => false);
  return c.json(await issue(c, { id, role: 'client', coach_id: null, name: b.name, email }));
});

app.post('/auth/login', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE email=?').bind(String(b.email || '').toLowerCase().trim()).first<any>();
  if (!u || !(await verifyPassword(String(b.password || ''), u.pass_hash))) return c.json({ error: 'Email ou mot de passe incorrect' }, 401);
  if (u.blocked_at) return c.json({ error: BLOCKED_MESSAGE, code: 'account_blocked' }, 403);
  return c.json(await issue(c, u));
});

// Mot de passe oublié (demande au coach ou au propriétaire, code à usage unique) et nouveau mot de passe.
app.route('/', credentialPublicRoutes(issue));
// Tableau de bord isolé du propriétaire (page /admin du site) : connexion et création du compte admin.
app.route('/', ownerPublicRoutes(issue));

// ---------- Passkeys : connexion par empreinte / visage (WebAuthn) ----------
/** Domaine (rpID) et origine attendus, d'après l'en-tête Origin du navigateur. */
function relyingParty(c: any): { rpID: string; origin: string } | null {
  const origin = c.req.header('Origin') || '';
  let host = '';
  try {
    host = new URL(origin).hostname;
  } catch {
    return null;
  }
  if (host === 'localhost') return { rpID: 'localhost', origin };
  const rp = c.env.RP_ID;
  if (rp && (host === rp || host.endsWith('.' + rp))) return { rpID: rp, origin };
  return null;
}

async function saveChallenge(c: any, challenge: string, userId: string | null) {
  const id = crypto.randomUUID();
  await c.env.DB.prepare('DELETE FROM webauthn_challenges WHERE expires_at < ?').bind(Date.now()).run();
  await c.env.DB.prepare('INSERT INTO webauthn_challenges (id,user_id,challenge,expires_at) VALUES (?,?,?,?)')
    .bind(id, userId, challenge, Date.now() + 5 * 60 * 1000).run();
  return id;
}

async function takeChallenge(c: any, id: string) {
  const row = await c.env.DB.prepare('SELECT * FROM webauthn_challenges WHERE id=?').bind(String(id || '')).first();
  if (!row) return null;
  await c.env.DB.prepare('DELETE FROM webauthn_challenges WHERE id=?').bind(row.id).run();
  return row.expires_at < Date.now() ? null : row;
}

app.post('/auth/passkey/login-options', async (c) => {
  const rp = relyingParty(c);
  if (!rp) return bad('Connexion par empreinte non disponible sur ce site');
  const options = await generateAuthenticationOptions({ rpID: rp.rpID, userVerification: 'required' });
  const challengeId = await saveChallenge(c, options.challenge, null);
  return c.json({ challengeId, options });
});

app.post('/auth/passkey/login', async (c) => {
  const rp = relyingParty(c);
  if (!rp) return bad('Connexion par empreinte non disponible sur ce site');
  const b = await c.req.json<any>().catch(() => ({}));
  const ch = await takeChallenge(c, b.challengeId);
  if (!ch || !b.credential?.id) return c.json({ error: 'Demande expirée, réessaie' }, 401);
  const pk = await c.env.DB.prepare('SELECT * FROM passkeys WHERE id=?').bind(String(b.credential.id)).first<any>();
  if (!pk) return c.json({ error: 'Empreinte inconnue : connecte-toi avec ton mot de passe puis réactive-la' }, 401);
  let ok = false;
  let newCounter = pk.counter;
  try {
    const v = await verifyAuthenticationResponse({
      response: b.credential,
      expectedChallenge: ch.challenge,
      expectedOrigin: rp.origin,
      expectedRPID: rp.rpID,
      requireUserVerification: true,
      credential: {
        id: pk.id,
        publicKey: new Uint8Array(pk.public_key as ArrayBuffer | number[]),
        counter: pk.counter,
        transports: pk.transports ? JSON.parse(pk.transports) : undefined,
      },
    });
    ok = v.verified;
    newCounter = v.authenticationInfo.newCounter;
  } catch {
    ok = false;
  }
  if (!ok) return c.json({ error: 'Vérification refusée' }, 401);
  await c.env.DB.prepare("UPDATE passkeys SET counter=?, last_used_at=datetime('now') WHERE id=?").bind(newCounter, pk.id).run();
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE id=?').bind(pk.user_id).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  return c.json(await issue(c, u));
});

// Photos : lecture via URL signée (les balises <img> ne peuvent pas envoyer d'en-tête)
app.get('/photos/:key{.+}', async (c) => {
  const key = c.req.param('key');
  const exp = Number(c.req.query('exp'));
  const sig = c.req.query('sig') || '';
  if (!exp || exp < Date.now() / 1000 || sig !== (await hmac(c.env.JWT_SECRET, `${key}:${exp}`))) return c.text('Lien expiré', 403);
  const headers = (type: string) => ({ 'Content-Type': type, 'Cache-Control': 'private, max-age=3600', 'Accept-Ranges': 'bytes' });
  if (c.env.PHOTOS) {
    const obj = await c.env.PHOTOS.get(key);
    if (obj) return new Response(obj.body, { headers: headers(obj.httpMetadata?.contentType || 'image/jpeg') });
  }
  const row = await c.env.DB.prepare('SELECT content_type, data FROM photo_blobs WHERE key=?').bind(key).first<any>();
  if (!row) return c.text('Introuvable', 404);
  const bytes = new Uint8Array(row.data as ArrayBuffer | number[]);
  // Lecture partielle (Range) : Safari et les lecteurs audio la demandent pour les messages vocaux.
  const range = /^bytes=(\d*)-(\d*)$/.exec(c.req.header('Range') || '');
  if (range && (range[1] || range[2])) {
    const size = bytes.length;
    let start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
    let end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1;
    if (start >= size || start > end) {
      return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } });
    }
    return new Response(bytes.slice(start, end + 1), {
      status: 206,
      headers: { ...headers(row.content_type), 'Content-Range': `bytes ${start}-${end}/${size}` },
    });
  }
  return new Response(bytes, { headers: headers(row.content_type) });
});

async function signedPhotoUrl(c: { env: Env; req: { url: string } }, key: string, ttlSeconds = 6 * 3600) {
  const exp = Math.floor(Date.now() / 1000) + ttlSeconds;
  const sig = await hmac(c.env.JWT_SECRET, `${key}:${exp}`);
  const base = new URL(c.req.url).origin;
  return `${base}/photos/${key}?exp=${exp}&sig=${sig}`;
}

// ---------- Page de vente publique du coach + questionnaire d'entrée (sans connexion) ----------
const html = (body: string, status = 200) =>
  new Response(body, { status, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'X-Frame-Options': 'DENY' } });

function pageUrl(c: { req: { url: string } }, slug: string) {
  return `${new URL(c.req.url).origin}/p/${slug}`;
}
const previewSig = (c: { env: Env }, coachId: string) => hmac(c.env.JWT_SECRET, `apercu:${coachId}`);

async function publicPage(c: any, slug: string) {
  const row = await c.env.DB.prepare(`SELECT p.coach_id, p.slug, p.data, p.published, u.name, u.avatar_key
    FROM coach_pages p JOIN users u ON u.id=p.coach_id AND u.role='coach' WHERE p.slug=?`).bind(String(slug).toLowerCase()).first();
  if (!row) return null;
  return { ...row, page: cleanPage(JSON.parse(row.data)) as PageData };
}

// Page publique pour Google Play (« URL de suppression du compte ») : comment supprimer son compte.
app.get('/suppression-compte', (c) =>
  html(renderNotice('Supprimer ton compte Coach212',
    `Dans l'app Android ou sur le site (${c.env.APP_URL || 'https://coach212.pages.dev'}) :
1. Connecte-toi.
2. Touche ta photo en haut à droite pour ouvrir « Mon compte ».
3. Tout en bas, choisis « Supprimer mon compte », puis confirme avec ton mot de passe.

Sont effacés tout de suite et définitivement : ton profil et tes informations de santé, ton journal, tes mesures, tes photos, tes séances, tes messages et messages vocaux, et pour un coach sa page, ses plats, ses modèles et ses formules.
Sont gardés sans ton nom ni ton email : les paiements déjà encaissés (obligation comptable du coach) et la note des avis que tu as laissés.

Tu n'as plus accès à l'app ? Écris à ton coach ou au propriétaire de Coach212 depuis l'adresse email du compte pour demander la suppression.`)));

app.get('/p/:slug', async (c) => {
  const p = await publicPage(c, c.req.param('slug'));
  const preview = !!p && c.req.query('apercu') === (await previewSig(c, p.coach_id));
  if (!p || (!p.published && !preview)) return html(renderNotice('Page introuvable', "Cette page de coach n'existe pas ou n'est pas encore publiée."), 404);
  return html(renderPage({
    coachName: p.name, avatarUrl: await avatarUrl(c, p.avatar_key), slug: p.slug, page: p.page,
    pageUrl: pageUrl(c, p.slug), actionUrl: `/p/${p.slug}/demande`, preview,
  }));
});

app.post('/p/:slug/demande', async (c) => {
  const p = await publicPage(c, c.req.param('slug'));
  if (!p || !p.published) return html(renderNotice('Page introuvable', "Cette page de coach n'existe pas ou n'est plus publiée."), 404);
  const back = `/p/${p.slug}#inscription`;
  const form = await c.req.parseBody().catch(() => ({}));
  const f: Record<string, string> = {};
  for (const [k, v] of Object.entries(form)) if (typeof v === 'string') f[k] = v;
  const thanks = () => html(renderNotice('Merci, ta demande est envoyée !', `${p.name} va la lire et te répondre sur WhatsApp avec ton code d'accès à l'app Coach212.`));
  if (f.website) return thanks(); // robot : champ caché rempli
  const lead = parseLead(f, p.page);
  if (typeof lead === 'string') return html(renderNotice('Il manque une information', `${lead}\nTes réponses sont gardées : reviens en arrière pour corriger.`, back), 400);
  const recent = await c.env.DB.prepare("SELECT COUNT(*) AS n FROM leads WHERE coach_id=? AND created_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-1 hour')")
    .bind(p.coach_id).first<any>();
  if ((recent?.n ?? 0) >= 30) return html(renderNotice('Trop de demandes', 'Le coach a reçu beaucoup de demandes. Réessaie dans une heure.', back), 429);
  const data = JSON.stringify(lead.data);
  // Une seule demande en attente par numéro : une nouvelle demande remplace la précédente.
  const pending = await c.env.DB.prepare("SELECT id FROM leads WHERE coach_id=? AND phone=? AND status='new'").bind(p.coach_id, lead.phone).first<any>();
  if (pending) {
    await c.env.DB.prepare("UPDATE leads SET name=?, email=?, data=?, created_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?")
      .bind(lead.name, lead.email || null, data, pending.id).run();
  } else {
    await c.env.DB.prepare('INSERT INTO leads (id,coach_id,name,phone,email,data) VALUES (?,?,?,?,?,?)')
      .bind(crypto.randomUUID(), p.coach_id, lead.name, lead.phone, lead.email || null, data).run();
  }
  return thanks();
});

// ---------- Stripe : webhook et page de retour (publics, le webhook est signé) ----------
app.route('/', stripePublicRoutes());
// ---------- CMI : page de paiement, callback (vérifié par le hash) et retour ----------
app.route('/', cmiPublicRoutes());
// ---------- Abonnement Coach212 des coachs payé par carte : page CMI et callback de la plateforme ----------
app.route('/', platformPublicRoutes());
// ---------- Mise à jour de l'app Android hors Play Store (temporaire, voir app_update.ts) ----------
app.route('/', appUpdateRoutes());

// ---------- Tout ce qui suit demande un jeton ----------
app.use('*', async (c, next) => {
  const h = c.req.header('Authorization') || '';
  const claims = h.startsWith('Bearer ') ? await verifyJwt(h.slice(7), c.env.JWT_SECRET) : null;
  if (!claims) return c.json({ error: 'Non connecté' }, 401);
  // Compte supprimé : son ancien jeton ne sert plus à rien.
  const alive = await c.env.DB.prepare('SELECT deleted_at, session_version, blocked_at FROM users WHERE id=?').bind(claims.sub).first<any>();
  if (!alive || alive.deleted_at) return c.json({ error: 'Ce compte a été supprimé', code: 'account_deleted' }, 401);
  // Compte bloqué par le propriétaire : plus aucun accès tant qu'il n'est pas débloqué.
  if (alive.blocked_at) return c.json({ error: BLOCKED_MESSAGE, code: 'account_blocked' }, 403);
  // Mot de passe changé depuis un autre appareil : ce jeton ne sert plus.
  if ((claims.sv ?? 0) !== (alive.session_version ?? 0)) return c.json({ error: 'Mot de passe changé : reconnecte-toi', code: 'session_expired' }, 401);
  c.set('user', claims);
  // Abonnement impayé : le client garde son compte et la messagerie, le reste est bloqué.
  if (claims.role === 'client' && claims.coach && !allowedWhileSuspended(c.req.method, c.req.path) && (await isClientSuspended(c.env.DB, claims.sub))) {
    return c.json({ error: 'Accès suspendu : abonnement à régler', code: 'subscription_suspended' }, 402);
  }
  await next();
});

// ---------- Abonnements et paiements des clients ----------
app.route('/', billingRoutes(avatarUrl));
// Paiement par carte : CMI (Maroc, identifiants marchand du coach) puis Stripe Connect.
// Le CMI passe en premier sur /me/subscription/checkout et laisse la main à Stripe sinon.
app.route('/', cmiRoutes());
app.route('/', stripeRoutes());
// Réglages de la plateforme (propriétaire) et paiement par carte de l'abonnement Coach212 (coach).
app.route('/', platformRoutes(isAdmin));
// Identifiants (nom, email, mot de passe, code de secours) et codes « mot de passe oublié » envoyés par le coach.
app.route('/', credentialRoutes(issue, isAdmin));
// Tableau de bord du propriétaire : utilisateurs, usage, coût de l'IA, paiements, blocage.
app.route('/', ownerRoutes(isAdmin));

/** Le demandeur peut-il lire/écrire les données de `uid` ? (lui-même, ou son coach) */
async function canAccess(c: any, uid: string): Promise<boolean> {
  const me: Claims = c.get('user');
  if (me.sub === uid) return true;
  if (me.role !== 'coach') return false;
  const row = await c.env.DB.prepare('SELECT 1 FROM users WHERE id=? AND coach_id=?').bind(uid, me.sub).first();
  return !!row;
}

const today = () => new Date().toISOString().slice(0, 10);

/** Fiche coach (marque + abonnement). Créée au besoin pour un coach qui n'en a pas encore. */
async function coachRow(c: any, coachId: string): Promise<CoachRow> {
  let row = await c.env.DB.prepare('SELECT * FROM coaches WHERE user_id=?').bind(coachId).first();
  if (!row) {
    await c.env.DB.prepare('INSERT OR IGNORE INTO coaches (user_id,plan,status,trial_ends_at) VALUES (?,?,?,?)')
      .bind(coachId, 'essai', 'essai', addDays(today(), TRIAL_DAYS)).run();
    row = await c.env.DB.prepare('SELECT * FROM coaches WHERE user_id=?').bind(coachId).first();
  }
  return row as CoachRow;
}

/** Marque affichée aux clients : nom de l'activité, logo et couleur d'accent. */
async function brandJson(c: any, row: CoachRow, coachName: string) {
  return { name: row.brand_name || coachName, color: row.accent_color, logoUrl: await avatarUrl(c, row.logo_key) };
}

async function isAdmin(c: any, uid: string): Promise<boolean> {
  const u = await c.env.DB.prepare('SELECT email,is_admin FROM users WHERE id=?').bind(uid).first();
  if (!u) return false;
  if (u.is_admin) return true;
  return adminEmails(c.env).includes(String(u.email).toLowerCase());
}

app.get('/me', async (c) => {
  const me = c.get('user');
  const u = await c.env.DB.prepare('SELECT id,email,name,role,coach_id,coach_mode,avatar_key,lang,recovery_hash IS NOT NULL AS has_recovery FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  let coach = null;
  if (u.coach_id) {
    const co = await c.env.DB.prepare('SELECT id,name,avatar_key FROM users WHERE id=?').bind(u.coach_id).first<any>();
    if (co) coach = { id: co.id, name: co.name, avatarUrl: await avatarUrl(c, co.avatar_key), brand: await brandJson(c, await coachRow(c, co.id), co.name) };
  }
  const { results: keys } = await c.env.DB.prepare('SELECT COUNT(*) AS n FROM passkeys WHERE user_id=?').bind(u.id).all<any>();
  const own = u.role === 'coach' ? await coachRow(c, u.id) : null;
  const { results: notices } = await c.env.DB.prepare('SELECT id, kind, body, created_at FROM notices WHERE user_id=? ORDER BY id DESC LIMIT 20').bind(u.id).all<any>();
  return c.json({
    id: u.id, email: u.email, name: u.name, role: u.role, coachId: u.coach_id, coach, lang: parseLang(u.lang),
    ...(u.role === 'client' ? { coachMode: u.coach_id ? 'humain' : u.coach_mode === 'ia' ? 'ia' : null, coachRequest: await pendingRequest(c, u.id), reviewPrompt: await reviewPrompt(c, u) } : {}),
    avatarUrl: await avatarUrl(c, u.avatar_key), passkeys: keys[0]?.n ?? 0, hasRecoveryCode: !!u.has_recovery,
    notices: notices.map((n) => ({ id: n.id, kind: n.kind, body: n.body, createdAt: n.created_at })),
    // Propriétaire de Coach212 (is_admin ou ADMIN_EMAILS) : quel que soit le type de compte, il voit son tableau de bord.
    isAdmin: await isAdmin(c, u.id),
    ...(own ? { brand: await brandJson(c, own, u.name), subscription: subscriptionJson(own, today()) } : {}),
  });
});

// Langue de l'app : gardée sur le compte pour que le Coach IA et l'analyse des photos répondent dans cette langue.
app.put('/me/lang', async (c) => {
  const b = await c.req.json<any>().catch(() => null);
  if (parseLang(b?.lang) !== b?.lang) return bad('Langue inconnue');
  await c.env.DB.prepare('UPDATE users SET lang=? WHERE id=?').bind(b.lang, c.get('user').sub).run();
  return c.json({ ok: true, lang: b.lang });
});

// Avis lu (« Ton coach a fermé son compte »…) : il disparaît.
app.delete('/me/notices/:id', async (c) => {
  await c.env.DB.prepare('DELETE FROM notices WHERE id=? AND user_id=?').bind(Number(c.req.param('id')), c.get('user').sub).run();
  return c.json({ ok: true });
});

// Suppression du compte par l'utilisateur, confirmée par son mot de passe (voir src/account.ts).
app.post('/me/account/delete', async (c) => {
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  const u = await c.env.DB.prepare('SELECT pass_hash FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  if (!(await verifyPassword(String(b.password || ''), u.pass_hash))) return c.json({ error: 'Mot de passe incorrect' }, 401);
  if (await isAdmin(c, me.sub)) return c.json({ error: 'Le compte propriétaire de Coach212 ne peut pas être supprimé depuis l\'app.' }, 403);
  const done = await deleteAccount(c.env, me.sub);
  if (!done) return c.json({ error: 'Compte introuvable' }, 404);
  return c.json({ ok: true, ...done });
});

// « Recommencer à zéro » : le client efface ses repas, séances, poids et mensurations (voir src/sport_reset.ts).
// `confirm: true` obligatoire pour qu'un appel par erreur n'efface rien.
app.post('/me/sport-data/reset', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  if (b?.confirm !== true) return bad('Confirmation manquante');
  return c.json({ ok: true, ...(await resetSportData(c.env.DB, me.sub)) });
});

// « Recommencer à zéro » complet : le client efface tout (profil compris) et refait le questionnaire
// d'accueil (voir src/full_reset.ts). `confirm: 'TOUT'` obligatoire. L'ancienne route ci-dessus
// reste pour les anciennes versions de l'app.
app.post('/me/reset', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  if (b?.confirm !== 'TOUT') return bad('Confirmation manquante');
  return c.json({ ok: true, ...(await resetAllData(c.env, me.sub)) });
});

// Renouvelle le jeton (30 jours) : l'app l'appelle à l'ouverture pour rester connectée.
app.post('/auth/refresh', async (c) => {
  const me = c.get('user');
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  return c.json(await issue(c, u));
});

// ---------- Photo de profil (visage) ----------
app.post('/users/:uid/avatar', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const form = await c.req.formData();
  const file = form.get('file') as unknown as File | null;
  if (!file || typeof file === 'string') return bad('Photo manquante');
  if (file.size > 600 * 1024) return bad('Photo trop lourde (600 Ko max.)');
  const type = file.type && file.type.startsWith('image/') ? file.type : 'image/jpeg';
  const key = `${uid}/avatar-${crypto.randomUUID()}`;
  await c.env.DB.prepare('INSERT INTO photo_blobs (key, content_type, data) VALUES (?,?,?)').bind(key, type, await file.arrayBuffer()).run();
  const old = await c.env.DB.prepare('SELECT avatar_key FROM users WHERE id=?').bind(uid).first<any>();
  await c.env.DB.prepare('UPDATE users SET avatar_key=? WHERE id=?').bind(key, uid).run();
  if (old?.avatar_key) await c.env.DB.prepare('DELETE FROM photo_blobs WHERE key=?').bind(old.avatar_key).run();
  return c.json({ avatarUrl: await avatarUrl(c, key) });
});

app.delete('/users/:uid/avatar', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const old = await c.env.DB.prepare('SELECT avatar_key FROM users WHERE id=?').bind(uid).first<any>();
  await c.env.DB.prepare('UPDATE users SET avatar_key=NULL WHERE id=?').bind(uid).run();
  if (old?.avatar_key) await c.env.DB.prepare('DELETE FROM photo_blobs WHERE key=?').bind(old.avatar_key).run();
  return c.json({ ok: true });
});

// ---------- Passkeys du compte connecté ----------
app.post('/passkeys/register-options', async (c) => {
  const rp = relyingParty(c);
  if (!rp) return bad('Empreinte non disponible sur ce site');
  const me = c.get('user');
  const u = await c.env.DB.prepare('SELECT id,email,name FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  const { results: existing } = await c.env.DB.prepare('SELECT id,transports FROM passkeys WHERE user_id=?').bind(u.id).all<any>();
  const options = await generateRegistrationOptions({
    rpName: 'Coach212',
    rpID: rp.rpID,
    userName: u.email,
    userDisplayName: u.name,
    userID: new TextEncoder().encode(u.id) as Uint8Array<ArrayBuffer>,
    attestationType: 'none',
    excludeCredentials: existing.map((k) => ({ id: k.id, transports: k.transports ? JSON.parse(k.transports) : undefined })),
    authenticatorSelection: { residentKey: 'required', userVerification: 'required' },
  });
  const challengeId = await saveChallenge(c, options.challenge, u.id);
  return c.json({ challengeId, options });
});

app.post('/passkeys/register', async (c) => {
  const rp = relyingParty(c);
  if (!rp) return bad('Empreinte non disponible sur ce site');
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  const ch = await takeChallenge(c, b.challengeId);
  if (!ch || ch.user_id !== me.sub) return c.json({ error: 'Demande expirée, réessaie' }, 400);
  let v;
  try {
    v = await verifyRegistrationResponse({
      response: b.credential,
      expectedChallenge: ch.challenge,
      expectedOrigin: rp.origin,
      expectedRPID: rp.rpID,
      requireUserVerification: true,
    });
  } catch {
    return bad('Enregistrement refusé');
  }
  if (!v.verified || !v.registrationInfo) return bad('Enregistrement refusé');
  const cred = v.registrationInfo.credential;
  await c.env.DB.prepare('INSERT OR REPLACE INTO passkeys (id,user_id,public_key,counter,transports,device) VALUES (?,?,?,?,?,?)')
    .bind(cred.id, me.sub, cred.publicKey, cred.counter, JSON.stringify(cred.transports ?? []), String(b.device || '').slice(0, 80)).run();
  return c.json({ ok: true });
});

app.get('/passkeys', async (c) => {
  const me = c.get('user');
  const { results } = await c.env.DB.prepare('SELECT id,device,created_at,last_used_at FROM passkeys WHERE user_id=? ORDER BY created_at').bind(me.sub).all<any>();
  return c.json(results.map((r) => ({ id: r.id, device: r.device, createdAt: r.created_at, lastUsedAt: r.last_used_at })));
});

app.delete('/passkeys/:id', async (c) => {
  const me = c.get('user');
  await c.env.DB.prepare('DELETE FROM passkeys WHERE id=? AND user_id=?').bind(c.req.param('id'), me.sub).run();
  return c.json({ ok: true });
});

// ---------- Coach ----------
/** Essai terminé, abonnement expiré ou compte suspendu : plus de nouveaux clients (invitation ou demande acceptée). */
async function inviteBlocked(c: any, coachId: string): Promise<Response | null> {
  const sub = subscriptionJson(await coachRow(c, coachId), today());
  if (sub.canInvite || (await isAdmin(c, coachId))) return null;
  const why = sub.access === 'suspendu' ? 'Ton compte coach est suspendu' : sub.access === 'essai_termine' ? 'Ton essai gratuit est terminé' : 'Ton abonnement Coach212 a expiré';
  return c.json({ error: `${why} : tes clients actuels gardent l'accès, mais tu ne peux plus inviter de nouveaux clients.`, code: 'subscription' }, 402);
}

app.post('/coach/invites', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const blocked = await inviteBlocked(c, me.sub);
  if (blocked) return blocked;
  const b = await c.req.json<any>().catch(() => ({}));
  const code = randomCode();
  const name = b.name ? String(b.name).slice(0, 100) : null;
  const phone = b.phone ? String(b.phone).replace(/[^\d+]/g, '').slice(0, 20) : null;
  await c.env.DB.prepare('INSERT INTO invites (code,coach_id,client_name,phone) VALUES (?,?,?,?)').bind(code, me.sub, name, phone).run();
  return c.json({ code, name, phone });
});

// Activation de l'espace client : le code du coach, saisi une seule fois.
app.post('/auth/activate', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  if (u.coach_id) return c.json({ error: 'Ton espace est déjà activé' }, 409);
  const b = await c.req.json<any>().catch(() => ({}));
  const code = String(b.code || '').toUpperCase().trim();
  const inv = await c.env.DB.prepare('SELECT coach_id FROM invites WHERE code=? AND used_by IS NULL').bind(code).first<{ coach_id: string }>();
  if (!inv) return c.json({ error: "Code d'activation invalide ou déjà utilisé" }, 403);
  const res = await c.env.DB.prepare('UPDATE invites SET used_by=? WHERE code=? AND used_by IS NULL').bind(u.id, code).run();
  if (!res.meta.changes) return c.json({ error: "Code d'activation invalide ou déjà utilisé" }, 403);
  await c.env.DB.batch(linkStatements(c, u.id, inv.coach_id, 'invitation'));
  return c.json(await issue(c, { ...u, coach_id: inv.coach_id }));
});

app.get('/coach/clients', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`
    SELECT u.id, u.name, u.email, u.created_at, u.avatar_key, u.training_split,
      (SELECT data FROM profiles p WHERE p.user_id=u.id) AS profile,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='daylog') AS last_log,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='checkin') AS last_checkin,
      (SELECT data FROM records r WHERE r.user_id=u.id AND r.kind='measurement' ORDER BY date DESC LIMIT 1) AS last_measurement,
      (SELECT COUNT(*) FROM messages m WHERE m.from_id=u.id AND m.to_id=? AND m.read_at IS NULL) AS unread,
      (SELECT json_object('id', a.id, 'date', a.date, 'data', json(a.data)) FROM alerts a WHERE a.client_id=u.id AND a.handled_at IS NULL AND a.date>=date('now','-7 days') ORDER BY a.updated_at DESC LIMIT 1) AS alert
    FROM users u WHERE u.coach_id=? ORDER BY u.name`).bind(me.sub, me.sub).all<any>();
  return c.json(await Promise.all(results.map(async (r) => ({
    id: r.id, name: r.name, email: r.email, createdAt: r.created_at, avatarUrl: await avatarUrl(c, r.avatar_key),
    profile: r.profile ? JSON.parse(r.profile) : null,
    lastLog: r.last_log, lastCheckin: r.last_checkin,
    lastMeasurement: r.last_measurement ? JSON.parse(r.last_measurement) : null,
    unread: r.unread, trainingSplit: storedSplit(r.training_split),
    alert: r.alert ? (({ id, date, data }) => ({ id, date, ...data }))(JSON.parse(r.alert)) : null,
  }))));
});

// ---------- Page de vente du coach et demandes reçues ----------
app.get('/coach/page', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const row = await c.env.DB.prepare('SELECT slug, data, published FROM coach_pages WHERE coach_id=?').bind(me.sub).first<any>();
  const u = await c.env.DB.prepare('SELECT name FROM users WHERE id=?').bind(me.sub).first<any>();
  const slug = row?.slug ?? slugify(u?.name || 'coach');
  const sig = await previewSig(c, me.sub);
  return c.json({
    saved: !!row, slug, published: !!row?.published, data: cleanPage(row ? JSON.parse(row.data) : {}),
    url: pageUrl(c, slug), previewUrl: `${pageUrl(c, slug)}?apercu=${sig}`,
  });
});

app.put('/coach/page', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const b = await c.req.json<any>().catch(() => null);
  if (!b) return bad('Données invalides');
  const slug = String(b.slug || '').toLowerCase().trim();
  if (!validSlug(slug)) return bad("Adresse invalide : 3 à 40 lettres minuscules, chiffres ou tirets (ex. coach-yassine)");
  const data = JSON.stringify(cleanPage(b.data));
  if (data.length > MAX_JSON) return bad('Page trop volumineuse');
  const taken = await c.env.DB.prepare('SELECT coach_id FROM coach_pages WHERE slug=?').bind(slug).first<any>();
  if (taken && taken.coach_id !== me.sub) return c.json({ error: 'Cette adresse est déjà prise, choisis-en une autre' }, 409);
  await c.env.DB.prepare(`INSERT INTO coach_pages (coach_id,slug,data,published,updated_at) VALUES (?,?,?,?,datetime('now'))
    ON CONFLICT(coach_id) DO UPDATE SET slug=excluded.slug, data=excluded.data, published=excluded.published, updated_at=excluded.updated_at`)
    .bind(me.sub, slug, data, b.published === true ? 1 : 0).run();
  const sig = await previewSig(c, me.sub);
  return c.json({ ok: true, slug, url: pageUrl(c, slug), previewUrl: `${pageUrl(c, slug)}?apercu=${sig}` });
});

app.get('/coach/leads', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`SELECT id,name,phone,email,data,status,invite_code,created_at,handled_at,client_id,source FROM leads
    WHERE coach_id=? ORDER BY CASE status WHEN 'new' THEN 0 ELSE 1 END, created_at DESC LIMIT 200`).bind(me.sub).all<any>();
  return c.json(results.map((r) => ({
    id: r.id, name: r.name, phone: r.phone, email: r.email, status: r.status, inviteCode: r.invite_code,
    source: r.source, clientId: r.client_id,
    createdAt: r.created_at, handledAt: r.handled_at, ...JSON.parse(r.data),
  })));
});

// Accepter une demande : un code d'activation est créé pour ce client (même invitation WhatsApp que d'habitude).
app.post('/coach/leads/:id/accept', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const lead = await c.env.DB.prepare('SELECT * FROM leads WHERE id=? AND coach_id=?').bind(c.req.param('id'), me.sub).first<any>();
  if (!lead) return c.json({ error: 'Demande introuvable' }, 404);
  if (lead.status === 'accepted' && lead.invite_code) return c.json({ code: lead.invite_code, name: lead.name, phone: lead.phone });
  if (lead.status === 'accepted') return c.json({ attached: true, clientId: lead.client_id, name: lead.name, phone: lead.phone });
  const blocked = await inviteBlocked(c, me.sub);
  if (blocked) return blocked;
  // Demande venue de l'annuaire : le client a déjà un compte, il est rattaché tout de suite (pas de code).
  if (lead.client_id) {
    if (lead.status !== 'new') return c.json({ error: 'Demande déjà traitée' }, 409);
    const client = await c.env.DB.prepare("SELECT id FROM users WHERE id=? AND role='client'").bind(lead.client_id).first();
    if (!client) return c.json({ error: "Ce client a supprimé son compte" }, 404);
    const offer = String(JSON.parse(lead.data).offer || '');
    const plan = offer
      ? await c.env.DB.prepare('SELECT * FROM billing_plans WHERE coach_id=? AND active=1 AND lower(name)=lower(?)').bind(me.sub, offer).first<any>()
      : null;
    const start = today();
    const u = await c.env.DB.prepare('SELECT name FROM users WHERE id=?').bind(me.sub).first<any>();
    await c.env.DB.batch([
      ...linkStatements(c, lead.client_id, me.sub, 'annuaire'),
      c.env.DB.prepare("UPDATE leads SET status='accepted', handled_at=datetime('now') WHERE id=?").bind(lead.id),
      // Formule choisie et connue dans « Paiements » : l'abonnement est créé, première période à régler.
      ...(plan ? [c.env.DB.prepare(`INSERT INTO subscriptions (client_id,coach_id,plan_id,plan_name,price_cents,months,status,start_date,paid_until)
        VALUES (?,?,?,?,?,?,'active',?,?) ON CONFLICT(client_id) DO UPDATE SET coach_id=excluded.coach_id, plan_id=excluded.plan_id,
        plan_name=excluded.plan_name, price_cents=excluded.price_cents, months=excluded.months, status='active', start_date=excluded.start_date,
        paid_until=excluded.paid_until, reminder_key=NULL, updated_at=datetime('now')`)
        .bind(lead.client_id, me.sub, plan.id, plan.name, plan.price_cents, plan.months, start, addDays(start, -1))] : []),
      c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)')
        .bind(me.sub, lead.client_id, `Bienvenue ${lead.name.split(' ')[0]} ! J'ai accepté ta demande, je suis maintenant ton coach. ${u?.name ?? ''}`.trim()
          + (plan ? `\n\nTa formule « ${plan.name} » est prête : règle-la dans Mon compte > Mon abonnement${cardProvider(c.env, (await coachRow(c, me.sub)) as any) ? ' (paiement par carte possible)' : ''}.` : '')),
    ]);
    return c.json({ attached: true, clientId: lead.client_id, name: lead.name, phone: lead.phone, subscription: plan ? plan.name : null });
  }
  const code = randomCode();
  await c.env.DB.batch([
    c.env.DB.prepare('INSERT INTO invites (code,coach_id,client_name,phone) VALUES (?,?,?,?)').bind(code, me.sub, lead.name, lead.phone),
    c.env.DB.prepare("UPDATE leads SET status='accepted', invite_code=?, handled_at=datetime('now') WHERE id=?").bind(code, lead.id),
  ]);
  return c.json({ code, name: lead.name, phone: lead.phone });
});

app.post('/coach/leads/:id/decline', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const res = await c.env.DB.prepare("UPDATE leads SET status='declined', handled_at=datetime('now') WHERE id=? AND coach_id=? AND status='new'")
    .bind(c.req.param('id'), me.sub).run();
  if (!res.meta.changes) return c.json({ error: 'Demande introuvable ou déjà traitée' }, 404);
  return c.json({ ok: true });
});

// ---------- Marque du coach (affichée à ses clients) ----------
app.put('/coach/brand', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  if (b.color != null && b.color !== '' && !normalizeColor(b.color)) return bad('Couleur invalide (format #RRGGBB)');
  await coachRow(c, me.sub);
  await c.env.DB.prepare("UPDATE coaches SET brand_name=?, accent_color=?, updated_at=datetime('now') WHERE user_id=?")
    .bind(cleanBrandName(b.name), normalizeColor(b.color), me.sub).run();
  const u = await c.env.DB.prepare('SELECT name FROM users WHERE id=?').bind(me.sub).first<any>();
  return c.json(await brandJson(c, await coachRow(c, me.sub), u?.name ?? ''));
});

app.post('/coach/brand/logo', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const form = await c.req.formData();
  const file = form.get('file') as unknown as File | null;
  if (!file || typeof file === 'string') return bad('Logo manquant');
  if (file.size > 600 * 1024) return bad('Logo trop lourd (600 Ko max.)');
  const type = file.type && file.type.startsWith('image/') ? file.type : 'image/png';
  const key = `${me.sub}/logo-${crypto.randomUUID()}`;
  const old = await coachRow(c, me.sub);
  await c.env.DB.prepare('INSERT INTO photo_blobs (key, content_type, data) VALUES (?,?,?)').bind(key, type, await file.arrayBuffer()).run();
  await c.env.DB.prepare("UPDATE coaches SET logo_key=?, updated_at=datetime('now') WHERE user_id=?").bind(key, me.sub).run();
  if (old.logo_key) await c.env.DB.prepare('DELETE FROM photo_blobs WHERE key=?').bind(old.logo_key).run();
  return c.json({ logoUrl: await avatarUrl(c, key) });
});

app.delete('/coach/brand/logo', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const old = await coachRow(c, me.sub);
  await c.env.DB.prepare("UPDATE coaches SET logo_key=NULL, updated_at=datetime('now') WHERE user_id=?").bind(me.sub).run();
  if (old.logo_key) await c.env.DB.prepare('DELETE FROM photo_blobs WHERE key=?').bind(old.logo_key).run();
  return c.json({ ok: true });
});

// ---------- Marketplace : annuaire des coachs, choix du coach (IA ou humain), avis vérifiés ----------

/** Rattache un client à un coach : ferme le suivi précédent et ouvre le nouveau (historique pour les avis). */
function linkStatements(c: any, clientId: string, coachId: string | null, source: string) {
  const db = c.env.DB;
  return [
    db.prepare("UPDATE coach_links SET ended_at=datetime('now') WHERE client_id=? AND ended_at IS NULL AND coach_id IS NOT ?").bind(clientId, coachId),
    db.prepare("UPDATE users SET coach_id=?, coach_mode=CASE WHEN ? IS NULL THEN 'ia' ELSE NULL END WHERE id=?").bind(coachId, coachId, clientId),
    ...(coachId
      ? [db.prepare(`INSERT INTO coach_links (id,client_id,coach_id,source) SELECT ?,?,?,?
          WHERE NOT EXISTS (SELECT 1 FROM coach_links WHERE client_id=? AND coach_id=? AND ended_at IS NULL)`)
          .bind(crypto.randomUUID(), clientId, coachId, source, clientId, coachId)]
      : []),
  ];
}

type RatingRow = { rating: number | null; reviews: number };
async function ratingOf(c: any, coachId: string): Promise<RatingRow> {
  const r = await c.env.DB.prepare('SELECT AVG(rating) AS rating, COUNT(*) AS reviews FROM reviews WHERE coach_id=? AND hidden=0').bind(coachId).first();
  return { rating: roundRating(r?.rating ?? null), reviews: r?.reviews ?? 0 };
}

/** Coachs visibles dans l'annuaire (avec leur page, leur note et leur photo). */
async function directoryRows(c: any, coachId?: string) {
  const { results } = await c.env.DB.prepare(`
    SELECT u.id, u.name, u.avatar_key, u.created_at, co.*, p.slug, p.data AS page_data, p.published,
      (SELECT AVG(rating) FROM reviews r WHERE r.coach_id=u.id AND r.hidden=0) AS rating,
      (SELECT COUNT(*) FROM reviews r WHERE r.coach_id=u.id AND r.hidden=0) AS review_count
    FROM users u JOIN coaches co ON co.user_id=u.id JOIN coach_pages p ON p.coach_id=u.id
    WHERE u.role='coach' AND co.listed=1 AND co.hidden_by_admin=0 AND p.published=1 ${coachId ? 'AND u.id=?' : ''}`)
    .bind(...(coachId ? [coachId] : [])).all();
  const d = today();
  return results
    .map((r: any) => ({ r, page: cleanPage(JSON.parse(r.page_data)) as PageData }))
    .filter(({ r, page }: any) => canGrow(access(r, d)) && (r.avatar_key || r.logo_key) && priceFrom(page) != null);
}

async function directoryJson(c: any, r: any, page: PageData) {
  const brand = await brandJson(c, r, r.name);
  return {
    id: r.id, name: brand.name, coachName: r.name, avatarUrl: (await avatarUrl(c, r.avatar_key)) ?? brand.logoUrl,
    brand, city: page.city, headline: page.headline, listing: parseListing(r.listing), priceFrom: priceFrom(page),
    rating: roundRating(r.rating), reviews: r.review_count, isNew: r.review_count < NEW_COACH_REVIEWS, createdAt: r.created_at,
    onlinePayment: !!cardProvider(c.env, r),
  };
}

app.get('/marketplace/coaches', async (c) => {
  const q = c.req.query();
  const rows = await directoryRows(c);
  const all = await Promise.all(rows.map(({ r, page }: any) => directoryJson(c, r, page)));
  const maxPrice = q.maxPrice ? Number(q.maxPrice) : null;
  const list = all.filter((e) => matches(e as DirectoryEntry, { q: q.q, specialty: q.specialty, city: q.city, mode: q.mode, maxPrice: Number.isFinite(maxPrice) ? maxPrice : null }));
  const sorted = sortDirectory(list as DirectoryEntry[], today() + c.get('user').sub, q.sort === 'price' ? 'price' : 'score');
  return c.json({ coaches: sorted, specialties: SPECIALTIES, languages: LANGUAGES, cities: [...new Set(all.map((e) => e.city).filter(Boolean))].sort() });
});

async function reviewsJson(c: any, coachId: string, limit = 50) {
  const { results } = await c.env.DB.prepare(`SELECT r.*, u.name FROM reviews r JOIN users u ON u.id=r.client_id
    WHERE r.coach_id=? AND r.hidden=0 ORDER BY r.updated_at DESC LIMIT ?`).bind(coachId, limit).all();
  return results.map((r: any) => ({
    id: r.id, rating: r.rating, comment: r.comment, author: reviewerName(r.name), followed: followedLabel(r.followed_days),
    reply: r.reply, replyAt: r.reply_at, createdAt: r.created_at, updatedAt: r.updated_at,
  }));
}

async function eligibility(c: any, clientId: string, coachId: string) {
  const { results } = await c.env.DB.prepare('SELECT started_at, ended_at FROM coach_links WHERE client_id=? AND coach_id=?').bind(clientId, coachId).all();
  const paid = await c.env.DB.prepare("SELECT 1 FROM payments WHERE client_id=? AND coach_id=? AND status='paid' LIMIT 1").bind(clientId, coachId).first();
  return reviewEligibility(results as Link[], !!paid, today());
}

// Fiche d'un coach : page de vente, avis, et pour le client sa demande et son avis.
app.get('/marketplace/coaches/:id', async (c) => {
  const me = c.get('user');
  const id = c.req.param('id');
  const [hit] = await directoryRows(c, id);
  // Le coach actuel du client reste consultable même s'il n'est plus dans l'annuaire.
  const mine = me.role === 'client' && (await c.env.DB.prepare('SELECT 1 FROM coach_links WHERE client_id=? AND coach_id=?').bind(me.sub, id).first());
  let entry = hit;
  if (!entry && (mine || id === me.sub)) {
    const r = await c.env.DB.prepare(`SELECT u.id, u.name, u.avatar_key, u.created_at, co.*, p.data AS page_data
      FROM users u JOIN coaches co ON co.user_id=u.id LEFT JOIN coach_pages p ON p.coach_id=u.id WHERE u.id=? AND u.role='coach'`).bind(id).first();
    if (r) {
      const rt = await ratingOf(c, id);
      entry = { r: { ...r, rating: rt.rating, review_count: rt.reviews }, page: cleanPage(r.page_data ? JSON.parse(String(r.page_data)) : {}) };
    }
  }
  if (!entry) return c.json({ error: 'Coach introuvable' }, 404);
  const { r, page } = entry;
  const base = await directoryJson(c, r, page);
  let request = null, myReview = null, canReview = null;
  if (me.role === 'client') {
    const l = await c.env.DB.prepare("SELECT id,status,data,created_at,handled_at FROM leads WHERE client_id=? AND coach_id=? ORDER BY created_at DESC LIMIT 1").bind(me.sub, id).first();
    if (l) request = { id: l.id, status: l.status, offer: JSON.parse(String(l.data)).offer ?? '', createdAt: l.created_at, handledAt: l.handled_at };
    const rv = await c.env.DB.prepare('SELECT id,rating,comment,reply,hidden,updated_at FROM reviews WHERE client_id=? AND coach_id=?').bind(me.sub, id).first();
    if (rv) myReview = { id: rv.id, rating: rv.rating, comment: rv.comment, reply: rv.reply, hidden: !!rv.hidden, updatedAt: rv.updated_at };
    canReview = await eligibility(c, me.sub, id);
  }
  return c.json({
    ...base, listed: !!hit,
    page: { headline: page.headline, subtitle: page.subtitle, bio: page.bio, city: page.city, instagram: page.instagram, offers: page.offers, testimonials: page.testimonials, questions: page.questions },
    pageUrl: r.slug ? pageUrl(c, r.slug) : null,
    reviewList: await reviewsJson(c, id),
    request, myReview, canReview,
  });
});

/** Le client choisit le Coach IA (ou y revient en quittant son coach humain). */
app.post('/me/coach/ia', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  await c.env.DB.batch(linkStatements(c, u.id, null, 'ia'));
  return c.json(await issue(c, { ...u, coach_id: null }));
});

/** Demande à un coach de l'annuaire : elle arrive dans « Ma page » ; en attendant, le Coach IA suit le client. */
app.post('/marketplace/coaches/:id/request', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const id = c.req.param('id');
  const [hit] = await directoryRows(c, id);
  if (!hit) return c.json({ error: "Ce coach n'accepte pas de nouveaux clients pour le moment" }, 404);
  const u = await c.env.DB.prepare('SELECT * FROM users WHERE id=?').bind(me.sub).first<any>();
  if (!u) return c.json({ error: 'Compte introuvable' }, 404);
  if (u.coach_id === id) return c.json({ error: 'Ce coach te suit déjà' }, 409);
  const b = await c.req.json<any>().catch(() => ({}));
  const f: Record<string, string> = { name: u.name, email: u.email, consent: 'oui' };
  for (const [k, v] of Object.entries(b ?? {})) if (typeof v === 'string' || typeof v === 'number') f[k] = String(v);
  if (Array.isArray(b?.answers)) b.answers.forEach((a: unknown, i: number) => { if (typeof a === 'string') f[`q${i}`] = a; });
  f.name = u.name; f.email = u.email; f.consent = 'oui';
  const lead = parseLead(f, hit.page);
  if (typeof lead === 'string') return bad(lead);
  const recent = await c.env.DB.prepare("SELECT COUNT(*) AS n FROM leads WHERE client_id=? AND created_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-1 day')").bind(me.sub).first<any>();
  if ((recent?.n ?? 0) >= 10) return c.json({ error: 'Trop de demandes aujourd\'hui. Réessaie demain.' }, 429);
  const leadId = crypto.randomUUID();
  await c.env.DB.batch([
    // Une seule demande en attente à la fois : la nouvelle remplace la précédente (chez ce coach ou un autre).
    c.env.DB.prepare("DELETE FROM leads WHERE client_id=? AND status='new'").bind(me.sub),
    c.env.DB.prepare("INSERT INTO leads (id,coach_id,name,phone,email,data,client_id,source) VALUES (?,?,?,?,?,?,?,'annuaire')")
      .bind(leadId, id, lead.name, lead.phone, lead.email || null, JSON.stringify(lead.data), me.sub),
    // Pas encore de coach : le Coach IA prend le relais en attendant la réponse.
    c.env.DB.prepare("UPDATE users SET coach_mode='ia' WHERE id=? AND coach_id IS NULL").bind(me.sub),
  ]);
  return c.json({ id: leadId, status: 'new' });
});

app.delete('/me/coach-request', async (c) => {
  const me = c.get('user');
  await c.env.DB.prepare("DELETE FROM leads WHERE client_id=? AND status='new'").bind(me.sub).run();
  return c.json({ ok: true });
});

/** Dernière demande du client (en attente, ou refusée récemment) : affichée dans l'app. */
async function pendingRequest(c: any, clientId: string) {
  const l = await c.env.DB.prepare(`SELECT l.id, l.status, l.coach_id, l.created_at, l.handled_at, u.name, co.brand_name FROM leads l
    JOIN users u ON u.id=l.coach_id LEFT JOIN coaches co ON co.user_id=l.coach_id
    WHERE l.client_id=? AND (l.status='new' OR (l.status='declined' AND l.handled_at >= datetime('now','-14 days')))
    ORDER BY l.created_at DESC LIMIT 1`).bind(clientId).first();
  return l ? { id: l.id, status: l.status, coachId: l.coach_id, coachName: l.brand_name || l.name, createdAt: l.created_at, handledAt: l.handled_at } : null;
}

/** Invitation à noter son coach : une fois, après 30 jours de suivi, tant qu'aucun avis n'est laissé. */
async function reviewPrompt(c: any, u: any) {
  if (!u.coach_id) return false;
  const done = await c.env.DB.prepare('SELECT 1 FROM reviews WHERE client_id=? AND coach_id=?').bind(u.id, u.coach_id).first();
  if (done) return false;
  const { results } = await c.env.DB.prepare('SELECT started_at, ended_at FROM coach_links WHERE client_id=? AND coach_id=?').bind(u.id, u.coach_id).all();
  return followedDays(results as Link[], today()) >= REVIEW_PROMPT_DAYS;
}

/** Avis du client sur un coach qui le suit ou l'a suivi. */
app.put('/marketplace/coaches/:id/review', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const id = c.req.param('id');
  const el = await eligibility(c, me.sub, id);
  if (!el.ok) return c.json({ error: el.reason }, 403);
  const b = cleanReview(await c.req.json<any>().catch(() => ({})));
  if (typeof b === 'string') return bad(b);
  await c.env.DB.prepare(`INSERT INTO reviews (id,coach_id,client_id,rating,comment,followed_days) VALUES (?,?,?,?,?,?)
    ON CONFLICT(coach_id,client_id) DO UPDATE SET rating=excluded.rating, comment=excluded.comment, followed_days=excluded.followed_days,
    updated_at=datetime('now')`).bind(crypto.randomUUID(), id, me.sub, b.rating, b.comment, el.days).run();
  const rv = await c.env.DB.prepare('SELECT id,rating,comment,reply,hidden,updated_at FROM reviews WHERE client_id=? AND coach_id=?').bind(me.sub, id).first<any>();
  return c.json({ id: rv.id, rating: rv.rating, comment: rv.comment, reply: rv.reply, hidden: !!rv.hidden, updatedAt: rv.updated_at, average: (await ratingOf(c, id)).rating, reviews: (await ratingOf(c, id)).reviews });
});

// Signaler un avis : le coach concerné ou n'importe quel client. Seul le propriétaire de Coach212 le masque.
app.post('/reviews/:id/report', async (c) => {
  const b = await c.req.json<any>().catch(() => ({}));
  const reason = typeof b.reason === 'string' ? b.reason.trim().slice(0, 300) : '';
  const res = await c.env.DB.prepare("UPDATE reviews SET reported_at=datetime('now'), report_reason=? WHERE id=? AND client_id<>?")
    .bind(reason, c.req.param('id'), c.get('user').sub).run();
  if (!res.meta.changes) return c.json({ error: 'Avis introuvable' }, 404);
  return c.json({ ok: true });
});

// ----- Côté coach : profil annuaire et avis reçus -----
async function listingState(c: any, coachId: string) {
  const row: any = await coachRow(c, coachId);
  const u: any = await c.env.DB.prepare('SELECT avatar_key FROM users WHERE id=?').bind(coachId).first();
  const p: any = await c.env.DB.prepare('SELECT data, published FROM coach_pages WHERE coach_id=?').bind(coachId).first();
  const page = cleanPage(p ? JSON.parse(p.data) : {});
  const missing = listingMissing({
    wantsListed: !!row.listed, published: !!p?.published, hasPhoto: !!(u?.avatar_key || row.logo_key),
    priceFrom: priceFrom(page), canGrow: canGrow(access(row, today())), hiddenByAdmin: !!row.hidden_by_admin,
  });
  return { listed: !!row.listed, visible: missing.length === 0, missing, ...parseListing(row.listing), city: page.city, priceFrom: priceFrom(page), ...(await ratingOf(c, coachId)) };
}

app.get('/coach/listing', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  return c.json({ ...(await listingState(c, me.sub)), options: { specialties: SPECIALTIES, languages: LANGUAGES } });
});

app.put('/coach/listing', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  await coachRow(c, me.sub);
  await c.env.DB.prepare("UPDATE coaches SET listed=?, listing=?, updated_at=datetime('now') WHERE user_id=?")
    .bind(b.listed === true ? 1 : 0, JSON.stringify(cleanListing(b)), me.sub).run();
  return c.json(await listingState(c, me.sub));
});

app.get('/coach/reviews', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`SELECT r.*, u.name FROM reviews r JOIN users u ON u.id=r.client_id
    WHERE r.coach_id=? ORDER BY r.updated_at DESC LIMIT 200`).bind(me.sub).all<any>();
  const rt = await ratingOf(c, me.sub);
  return c.json({
    rating: rt.rating, count: rt.reviews,
    reviews: results.map((r) => ({
      id: r.id, rating: r.rating, comment: r.comment, author: reviewerName(r.name), followed: followedLabel(r.followed_days),
      reply: r.reply, replyAt: r.reply_at, reported: !!r.reported_at, hidden: !!r.hidden, createdAt: r.created_at, updatedAt: r.updated_at,
    })),
  });
});

// Réponse publique du coach, une seule fois par avis.
app.put('/coach/reviews/:id/reply', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  const reply = typeof b.reply === 'string' ? b.reply.trim().slice(0, COMMENT_MAX) : '';
  if (!reply) return bad('Réponse vide');
  const res = await c.env.DB.prepare("UPDATE reviews SET reply=?, reply_at=datetime('now') WHERE id=? AND coach_id=? AND reply IS NULL")
    .bind(reply, c.req.param('id'), me.sub).run();
  if (!res.meta.changes) return c.json({ error: 'Avis introuvable ou déjà répondu' }, 409);
  return c.json({ ok: true, reply });
});

// ----- Propriétaire : modération des avis et de l'annuaire -----
app.get('/admin/reviews', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  const reported = c.req.query('reported') === '1';
  const { results } = await c.env.DB.prepare(`SELECT r.*, cl.name AS client_name, co.name AS coach_name FROM reviews r
    JOIN users cl ON cl.id=r.client_id JOIN users co ON co.id=r.coach_id
    ${reported ? 'WHERE r.reported_at IS NOT NULL' : ''} ORDER BY COALESCE(r.reported_at, r.updated_at) DESC LIMIT 200`).all<any>();
  return c.json(results.map((r) => ({
    id: r.id, coachId: r.coach_id, coachName: r.coach_name, author: reviewerName(r.client_name), rating: r.rating, comment: r.comment,
    reply: r.reply, reportedAt: r.reported_at, reportReason: r.report_reason, hidden: !!r.hidden, updatedAt: r.updated_at,
  })));
});

app.put('/admin/reviews/:id', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  // Masquer ou rétablir ; dans les deux cas le signalement est traité.
  const res = await c.env.DB.prepare('UPDATE reviews SET hidden=?, reported_at=NULL, report_reason=NULL WHERE id=?')
    .bind(b.hidden === true ? 1 : 0, c.req.param('id')).run();
  if (!res.meta.changes) return c.json({ error: 'Avis introuvable' }, 404);
  return c.json({ ok: true });
});

app.put('/admin/coaches/:id/listing', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  await coachRow(c, c.req.param('id'));
  await c.env.DB.prepare("UPDATE coaches SET hidden_by_admin=?, updated_at=datetime('now') WHERE user_id=?").bind(b.hidden === true ? 1 : 0, c.req.param('id')).run();
  return c.json(await listingState(c, c.req.param('id')));
});

// ---------- Propriétaire Coach212 (super-admin) : tous les coachs et leurs abonnements ----------
// Le super-admin voit des chiffres par coach, jamais les données de santé des clients.
app.get('/admin/overview', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  // Coachs inscrits avant la fiche « coaches » : on la crée.
  await c.env.DB.prepare(`INSERT OR IGNORE INTO coaches (user_id,plan,status,trial_ends_at)
    SELECT id,'essai','essai',? FROM users WHERE role='coach' AND deleted_at IS NULL`).bind(addDays(today(), TRIAL_DAYS)).run();
  const { results } = await c.env.DB.prepare(`
    SELECT u.id, u.name, u.email, u.created_at, u.avatar_key, u.is_admin, co.*,
      (SELECT COUNT(*) FROM users cl WHERE cl.coach_id=u.id) AS clients,
      (SELECT COUNT(DISTINCT r.user_id) FROM records r JOIN users cl ON cl.id=r.user_id
        WHERE cl.coach_id=u.id AND r.kind='daylog' AND r.date>=date('now','-7 days')) AS active_clients,
      (SELECT COUNT(*) FROM invites i WHERE i.coach_id=u.id AND i.used_by IS NULL) AS pending_invites,
      (SELECT COUNT(*) FROM messages m WHERE m.from_id=u.id AND m.created_at>=date('now','-7 days')) AS messages_week,
      (SELECT MAX(m.created_at) FROM messages m WHERE m.from_id=u.id) AS last_message
    FROM users u JOIN coaches co ON co.user_id=u.id
    WHERE u.role='coach' AND u.deleted_at IS NULL ORDER BY u.created_at`).all<any>();
  const d = today();
  const coaches = await Promise.all(results.map(async (r) => ({
    id: r.id, name: r.name, email: r.email, createdAt: r.created_at, isAdmin: !!r.is_admin,
    avatarUrl: await avatarUrl(c, r.avatar_key),
    brand: await brandJson(c, r, r.name),
    subscription: subscriptionJson(r, d),
    clients: r.clients, activeClients: r.active_clients, pendingInvites: r.pending_invites,
    messagesWeek: r.messages_week, lastMessage: r.last_message,
    listed: !!r.listed, hiddenFromDirectory: !!r.hidden_by_admin,
  })));
  const count = (a: string) => coaches.filter((x) => x.subscription.access === a).length;
  return c.json({
    totals: {
      coaches: coaches.length,
      actifs: count('actif'), essais: count('essai'), essaisTermines: count('essai_termine'), expires: count('expire'), suspendus: count('suspendu'),
      clients: coaches.reduce((s, x) => s + x.clients, 0),
      activeClients: coaches.reduce((s, x) => s + x.activeClients, 0),
      monthlyRevenue: monthlyRevenue(results, d, planPrices(await readSettings(c.env.DB))),
      currency: 'MAD',
    },
    // Paiement par carte : plateforme Stripe configurée, commission Coach212, coachs qui encaissent par carte.
    stripe: {
      configured: stripeConfigured(c.env),
      webhookConfigured: !!c.env.STRIPE_WEBHOOK_SECRET?.trim(),
      feePercent: await platformFeePercent(c.env),
      maxFeePercent: MAX_FEE_PERCENT,
      coachesReady: results.filter((r) => acceptsCards(c.env, r)).length,
    },
    coaches,
  });
});

// Commission de Coach212 sur les paiements par carte (prélevée par Stripe et versée sur le compte plateforme).
app.put('/admin/settings', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  const b = await c.req.json<any>().catch(() => ({}));
  const fee = parseFeePercent(b.feePercent);
  if (fee == null || Number(String(b.feePercent).replace(',', '.')) > MAX_FEE_PERCENT) return bad(`Commission entre 0 et ${MAX_FEE_PERCENT} %`);
  await setPlatformFeePercent(c.env.DB, fee);
  return c.json({ feePercent: fee });
});

app.put('/admin/coaches/:id/subscription', async (c) => {
  if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
  const id = c.req.param('id');
  const u = await c.env.DB.prepare("SELECT id FROM users WHERE id=? AND role='coach' AND deleted_at IS NULL").bind(id).first();
  if (!u) return c.json({ error: 'Coach introuvable' }, 404);
  const row = await coachRow(c, id);
  const b = await c.req.json<any>().catch(() => ({}));
  const date = (v: unknown, cur: string | null) => (v === undefined ? cur : v === null || v === '' ? null : DATE_RE.test(String(v)) ? String(v) : undefined);
  const plan = b.plan === undefined ? row.plan : String(b.plan);
  const status = b.status === undefined ? row.status : String(b.status);
  const trial = date(b.trialEndsAt, row.trial_ends_at);
  const paid = date(b.paidUntil, row.paid_until);
  if (!PLANS.has(plan) || !STATUSES.has(status) || trial === undefined || paid === undefined) return bad('Formule, statut ou date invalide');
  await c.env.DB.prepare("UPDATE coaches SET plan=?, status=?, trial_ends_at=?, paid_until=?, updated_at=datetime('now') WHERE user_id=?")
    .bind(plan, status, trial, paid, id).run();
  return c.json(subscriptionJson(await coachRow(c, id), today()));
});

// Signaux de décrochage par client (le score est calculé dans l'app, lib/core/risk.dart).
app.get('/coach/risk', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`
    SELECT u.id, u.created_at,
      (SELECT COUNT(DISTINCT date) FROM records r WHERE r.user_id=u.id AND r.kind='daylog' AND r.date>=date('now','-6 days')) AS log_days_7,
      (SELECT COUNT(*) FROM records r WHERE r.user_id=u.id AND r.kind='session' AND r.date>=date('now','-13 days')) AS sessions_14,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='session') AS last_session,
      (SELECT json_group_array(json_object('date', r.date, 'weight', json_extract(r.data,'$.weight'))) FROM records r
        WHERE r.user_id=u.id AND r.kind='measurement' AND r.date>=date('now','-35 days') AND json_extract(r.data,'$.weight') IS NOT NULL) AS weights,
      (SELECT MAX(date) FROM records r WHERE r.user_id=u.id AND r.kind='measurement' AND json_extract(r.data,'$.weight') IS NOT NULL) AS last_weigh_in
    FROM users u WHERE u.coach_id=?`).bind(me.sub).all<any>();
  return c.json(results.map((r) => ({
    id: r.id, createdAt: r.created_at,
    logDays7: r.log_days_7, sessions14: r.sessions_14, lastSession: r.last_session, lastWeighIn: r.last_weigh_in,
    weights: (JSON.parse(r.weights || '[]') as { date: string; weight: unknown }[])
      .map((w) => ({ date: w.date, weight: Number(w.weight) }))
      .filter((w) => Number.isFinite(w.weight) && w.weight > 0)
      .sort((a, b) => a.date.localeCompare(b.date)),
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

// Envoi d'une photo de progression (corps entier : face / dos / côté gauche / côté droit)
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
  const data = { key, pose: ['face', 'dos', 'gauche', 'droite', 'profil'].includes(pose) ? pose : 'face' };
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

// ---------- Système d'entraînement du client (choisi par son coach) ----------
app.get('/users/:uid/training-split', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const row = await c.env.DB.prepare('SELECT training_split FROM users WHERE id=?').bind(uid).first<any>();
  return c.json({ split: storedSplit(row?.training_split) });
});

app.put('/users/:uid/training-split', async (c) => {
  const uid = c.req.param('uid');
  const me = c.get('user');
  // Seul le coach du client choisit (canAccess vérifie que le client est bien rattaché à ce coach).
  if (me.role !== 'coach' || me.sub === uid || !(await canAccess(c, uid))) return c.json({ error: 'Réservé au coach du client' }, 403);
  const body = await c.req.json<any>().catch(() => null);
  const split = parseSplit(body?.split);
  if (!split) return bad("Système d'entraînement inconnu");
  await c.env.DB.prepare('UPDATE users SET training_split=? WHERE id=?').bind(split, uid).run();
  return c.json({ ok: true, split });
});

// ---------- Coach IA : ajustement hebdomadaire du plan nutrition ----------
app.get('/users/:uid/ai-coach', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const u = await c.env.DB.prepare('SELECT coach_id, ai_coach, ai_photo_consent FROM users WHERE id=?').bind(uid).first<any>();
  const history = await aiHistory(c.env.DB, uid);
  const last = history.find((h) => h.status !== 'error' && h.status !== 'pending');
  return c.json({
    mode: u?.ai_coach === 'auto' ? 'auto' : 'off',
    hasHumanCoach: !!u?.coach_id,
    active: aiActive(u),
    configured: !!c.env.ANTHROPIC_API_KEY,
    // null : jamais demandé ; true/false : réponse du client.
    photoConsent: u?.ai_photo_consent == null ? null : u.ai_photo_consent === 1,
    lastRunAt: last?.created_at ?? null,
    history: history.map(adjustmentJson),
  });
});

app.put('/users/:uid/ai-coach', async (c) => {
  const uid = c.req.param('uid');
  const me = c.get('user');
  if (me.role !== 'coach' || me.sub === uid || !(await canAccess(c, uid))) return c.json({ error: 'Réservé au coach du client' }, 403);
  const b = await c.req.json<any>().catch(() => null);
  if (b?.mode !== 'auto' && b?.mode !== 'off') return bad('Mode inconnu');
  await c.env.DB.prepare('UPDATE users SET ai_coach=? WHERE id=?').bind(b.mode, uid).run();
  return c.json({ ok: true, mode: b.mode });
});

// Le client accepte (ou refuse) que l'IA analyse ses photos de bilan. Lui seul peut répondre.
app.put('/users/:uid/ai-coach/photo-consent', async (c) => {
  const uid = c.req.param('uid');
  if (c.get('user').sub !== uid) return c.json({ error: 'Seul le client peut répondre' }, 403);
  const b = await c.req.json<any>().catch(() => null);
  if (typeof b?.consent !== 'boolean') return bad('Réponse attendue : oui ou non');
  await c.env.DB.prepare('UPDATE users SET ai_photo_consent=? WHERE id=?').bind(b.consent ? 1 : 0, uid).run();
  return c.json({ ok: true, photoConsent: b.consent });
});

app.post('/users/:uid/ai-coach/run', async (c) => {
  const uid = c.req.param('uid');
  const me = c.get('user');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const u = await c.env.DB.prepare('SELECT role, coach_id, ai_coach FROM users WHERE id=?').bind(uid).first<any>();
  if (u?.role !== 'client') return bad('Réservé aux clients');
  if (!aiActive(u)) return c.json({ error: "Le coach IA n'est pas activé pour ce client" }, 403);
  if (!(await aiAccess(c.env.DB, uid, () => isAdmin(c, uid)))) return aiExpired(c);
  // Un client sans coach peut relancer l'analyse une fois par semaine ; le coach, quand il veut (10 min d'écart).
  const wait = me.role === 'coach' ? "-10 minutes" : `-${CLIENT_RUN_DAYS} days`;
  const recent = await c.env.DB.prepare(`SELECT 1 FROM ai_adjustments WHERE user_id=? AND status<>'error' AND created_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now',?)`).bind(uid, wait).first();
  if (recent) return c.json({ error: me.role === 'coach' ? 'Analyse déjà faite il y a quelques minutes' : "Analyse déjà faite cette semaine : la prochaine se fera au bilan de vendredi" }, 429);
  if (!c.env.ANTHROPIC_API_KEY) return c.json({ error: "Le coach IA n'est pas encore branché (clé ANTHROPIC_API_KEY manquante)" }, 503);
  // L'analyse (photos comprises) peut prendre une à deux minutes : elle tourne en arrière-plan,
  // l'app recharge l'historique jusqu'à ce que la ligne « en cours » soit complétée.
  const pending = await startPending(c.env.DB, uid, 'manual');
  const work = runAiCoach(c.env, uid, 'manual', { pendingId: pending.id }).then(() => {}, async (e) => {
    console.error('Coach IA', uid, e);
    await failPending(c.env.DB, uid, pending.id, e);
  });
  let ctx: ExecutionContext | null = null;
  try {
    ctx = c.executionCtx as ExecutionContext;
  } catch {
    // Pas de contexte d'exécution (tests) : on attend la fin.
  }
  if (ctx) ctx.waitUntil(work);
  else await work;
  return c.json(adjustmentJson(pending), 202);
});

// Le coach vérifie que la clé Anthropic fonctionne (petit appel, sans données de client).
app.post('/coach/ai-check', async (c) => {
  if (c.get('user').role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  if (!c.env.ANTHROPIC_API_KEY) return c.json({ ok: false, error: 'Aucune clé ANTHROPIC_API_KEY sur le Worker coach212-api.' });
  return c.json(await checkClaude(c.env.ANTHROPIC_API_KEY, c.env.AI_MODEL || DEFAULT_MODEL));
});

app.post('/users/:uid/ai-coach/:id/revert', async (c) => {
  const uid = c.req.param('uid');
  const me = c.get('user');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  // Le coach du client, ou le client lui-même s'il n'a pas de coach humain.
  if (me.role !== 'coach') {
    const u = await c.env.DB.prepare('SELECT coach_id FROM users WHERE id=?').bind(uid).first<any>();
    if (u?.coach_id) return c.json({ error: 'Demande à ton coach' }, 403);
  }
  const r = await revertAdjustment(c.env.DB, uid, Number(c.req.param('id')));
  if (typeof r === 'string') return bad(r);
  return c.json(adjustmentJson(r));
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

// ---------- Modèles du coach (programmes et plans repas) ----------
const TEMPLATE_KINDS = new Set(['training', 'nutrition']);

app.get('/templates', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare('SELECT id,kind,data,updated_at FROM templates WHERE coach_id=? ORDER BY updated_at DESC').bind(me.sub).all<any>();
  return c.json(results.map((r) => ({ ...JSON.parse(r.data), id: r.id, kind: r.kind, updatedAt: r.updated_at })));
});

app.put('/templates/:id', async (c) => {
  const me = c.get('user');
  const id = c.req.param('id');
  if (me.role !== 'coach' || !ID_RE.test(id)) return c.json({ error: 'Réservé au coach' }, 403);
  const text = await c.req.text();
  if (text.length > MAX_JSON * 4) return bad('Modèle trop volumineux');
  const body = JSON.parse(text);
  if (!body || typeof body !== 'object' || !TEMPLATE_KINDS.has(body.kind)) return bad('Type de modèle inconnu');
  const existing = await c.env.DB.prepare('SELECT coach_id FROM templates WHERE id=?').bind(id).first<any>();
  if (existing && existing.coach_id !== me.sub) return c.json({ error: 'Accès refusé' }, 403);
  await c.env.DB.prepare(`INSERT INTO templates (id,coach_id,kind,data,updated_at) VALUES (?,?,?,?,datetime('now'))
    ON CONFLICT(id) DO UPDATE SET kind=excluded.kind, data=excluded.data, updated_at=excluded.updated_at`).bind(id, me.sub, body.kind, text).run();
  return c.json({ ok: true });
});

app.delete('/templates/:id', async (c) => {
  const me = c.get('user');
  await c.env.DB.prepare('DELETE FROM templates WHERE id=? AND coach_id=?').bind(c.req.param('id'), me.sub).run();
  return c.json({ ok: true });
});

// ---------- Messagerie ----------
async function canMessage(c: any, other: string) {
  const me: Claims = c.get('user');
  if (me.role === 'client') {
    // Le coach peut changer (annuaire) : on lit le coach actuel en base plutôt que dans le jeton.
    const u = await c.env.DB.prepare('SELECT coach_id FROM users WHERE id=?').bind(me.sub).first();
    return !!u?.coach_id && other === u.coach_id;
  }
  return canAccess(c, other);
}

app.get('/messages/:other', async (c) => {
  const me = c.get('user');
  const other = c.req.param('other');
  if (!(await canMessage(c, other))) return c.json({ error: 'Accès refusé' }, 403);
  const after = Number(c.req.query('after') || 0);
  const { results } = await c.env.DB.prepare(`SELECT id,from_id,to_id,body,created_at,read_at,media_key,media_type,duration_ms FROM messages
    WHERE id>? AND ((from_id=? AND to_id=?) OR (from_id=? AND to_id=?)) ORDER BY id LIMIT 500`)
    .bind(after, me.sub, other, other, me.sub).all<any>();
  await c.env.DB.prepare("UPDATE messages SET read_at=datetime('now') WHERE from_id=? AND to_id=? AND read_at IS NULL").bind(other, me.sub).run();
  return c.json(await Promise.all(results.map((m) => messageJson(c, m))));
});

async function messageJson(c: any, m: any) {
  return {
    id: m.id, from: m.from_id, to: m.to_id, body: m.body, createdAt: m.created_at, read: !!m.read_at,
    ...(m.media_key ? { kind: 'voice', mediaUrl: await signedPhotoUrl(c, m.media_key), mediaType: m.media_type, durationMs: m.duration_ms } : {}),
  };
}

// ---------- Messages vocaux (gardés dans D1, comme les photos) ----------
app.post('/messages/:other/voice', async (c) => {
  const me = c.get('user');
  const other = c.req.param('other');
  if (!(await canMessage(c, other))) return c.json({ error: 'Accès refusé' }, 403);
  const form = await c.req.formData().catch(() => null);
  const file = form?.get('file') as unknown as File | null;
  if (!file || typeof file === 'string' || !file.size) return bad('Message vocal manquant');
  if (file.size > VOICE_MAX_BYTES) return bad('Message vocal trop long (1 Mo max., environ 3 minutes)');
  const durationMs = Math.round(Number(form!.get('durationMs') || 0));
  if (!(durationMs > 0) || durationMs > VOICE_MAX_MS + 2000) return bad('Durée invalide (3 minutes max.)');
  // Type du fichier, ou celui annoncé par l'app (le fichier arrive parfois en application/octet-stream).
  const clean = (t: unknown) => String(t || '').split(';')[0].trim().toLowerCase();
  const type = [clean(file.type), clean(form!.get('mimeType'))].find((t) => VOICE_TYPES.has(t)) || 'audio/mp4';
  const key = `voice/${me.sub}/${crypto.randomUUID()}`;
  const body = voiceLabel(durationMs);
  await c.env.DB.prepare('INSERT INTO photo_blobs (key, content_type, data) VALUES (?,?,?)').bind(key, type, await file.arrayBuffer()).run();
  const r = await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body,media_key,media_type,duration_ms) VALUES (?,?,?,?,?,?) RETURNING id, created_at')
    .bind(me.sub, other, body, key, type, durationMs).first<any>();
  return c.json(await messageJson(c, { id: r.id, from_id: me.sub, to_id: other, body, created_at: r.created_at, media_key: key, media_type: type, duration_ms: durationMs }));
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

// ---------- État de forme : alertes santé pour le coach ----------
const SYMPTOMS = new Set(['fievre', 'fatigue', 'rhume', 'mauxTete', 'digestif', 'courbatures', 'douleur', 'malDormi', 'stress', 'regles', 'fringales']);

app.post('/me/wellbeing', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  const b = await c.req.json<any>().catch(() => null);
  if (!b || !DATE_RE.test(b.date) || !Array.isArray(b.symptoms)) return bad('Données invalides');
  const symptoms: string[] = b.symptoms.filter((x: unknown) => typeof x === 'string' && SYMPTOMS.has(x));
  const intensity = b.intensity === 'forte' ? 'forte' : 'legere';
  const note = String(b.note || '').slice(0, 1000).trim();
  const summary = String(b.summary || '').slice(0, 300).trim();
  const urgent = !!b.urgent;
  const u = await c.env.DB.prepare('SELECT coach_id FROM users WHERE id=?').bind(me.sub).first<any>();
  const coach = u?.coach_id as string | null;
  if (!coach) return c.json({ ok: true, notified: false });
  const existing = await c.env.DB.prepare('SELECT id,data,handled_at FROM alerts WHERE client_id=? AND date=?').bind(me.sub, b.date).first<any>();
  if (symptoms.length === 0) {
    // Le client va bien : l'alerte du jour est close.
    if (existing && !existing.handled_at) await c.env.DB.prepare("UPDATE alerts SET handled_at=datetime('now') WHERE id=?").bind(existing.id).run();
    return c.json({ ok: true, notified: false });
  }
  const data = JSON.stringify({ symptoms, intensity, note, summary, urgent });
  if (existing && existing.data === data) return c.json({ ok: true, notified: false });
  await c.env.DB.prepare(`INSERT INTO alerts (client_id,coach_id,date,data) VALUES (?,?,?,?)
    ON CONFLICT(client_id,date) DO UPDATE SET data=excluded.data, coach_id=excluded.coach_id, updated_at=datetime('now'), handled_at=NULL`)
    .bind(me.sub, coach, b.date, data).run();
  // Message automatique dans la conversation : le coach peut répondre directement.
  const body = `${urgent ? '🚨' : '🩺'} Mon état aujourd'hui : ${summary || symptoms.join(', ')}${note ? `\n« ${note} »` : ''}\n(message automatique)`;
  await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(me.sub, coach, body).run();
  return c.json({ ok: true, notified: true });
});

app.get('/coach/alerts', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const { results } = await c.env.DB.prepare(`SELECT a.id, a.client_id, a.date, a.data, a.updated_at, u.name, u.avatar_key
    FROM alerts a JOIN users u ON u.id=a.client_id
    WHERE a.coach_id=? AND a.handled_at IS NULL AND u.coach_id=? AND a.date>=date('now','-7 days')
    ORDER BY a.updated_at DESC LIMIT 100`).bind(me.sub, me.sub).all<any>();
  return c.json(await Promise.all(results.map(async (r) => ({
    id: r.id, clientId: r.client_id, clientName: r.name, avatarUrl: await avatarUrl(c, r.avatar_key),
    date: r.date, updatedAt: r.updated_at, ...JSON.parse(r.data),
  }))));
});

app.post('/coach/alerts/:id/handled', async (c) => {
  const me = c.get('user');
  if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
  const id = Number(c.req.param('id'));
  const row = await c.env.DB.prepare('SELECT client_id FROM alerts WHERE id=? AND coach_id=?').bind(id, me.sub).first<any>();
  if (!row) return c.json({ error: 'Alerte introuvable' }, 404);
  await c.env.DB.prepare("UPDATE alerts SET handled_at=datetime('now') WHERE id=?").bind(id).run();
  const b = await c.req.json<any>().catch(() => ({}));
  const reply = String(b?.reply || '').trim().slice(0, 4000);
  if (reply) await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(me.sub, row.client_id, reply).run();
  return c.json({ ok: true });
});

// ---------- Produits scannés (API Limpide, clé gardée ici) ----------
async function scanProfile(c: any, uid: string) {
  const row = await c.env.DB.prepare('SELECT data FROM profiles WHERE user_id=?').bind(uid).first();
  return profileToLimpide(row ? JSON.parse(row.data) : null, c.req.query('lang'));
}

function scanError(c: any, e: unknown) {
  if (e instanceof LimpideError) {
    if (e.status === 429) c.header('Retry-After', '60');
    return c.json({ error: e.message, code: e.code }, e.status as any);
  }
  throw e;
}

app.get('/users/:uid/scan/:code', async (c) => {
  const { uid, code } = c.req.param();
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const profile = await scanProfile(c, uid);
  try {
    const product = await scanOne(c.env, c.get('user').sub, code, profile, undefined, Date.now(), c.req.query('refresh') === '1');
    return c.json({ product, alert: productAlert(product), approximations: profile.approximations });
  } catch (e) {
    return scanError(c, e);
  }
});

// Discussion avec le Coach IA : réservée au client lui-même.
/** Essai gratuit fini et pas d'abonnement : le Coach IA (appels à Claude) est en pause. */
const aiExpired = (c: any) => c.json({ error: "Ton essai gratuit est terminé : abonne-toi pour continuer avec ton Coach IA.", code: 'ai_plan_expired' }, 402);

// ---------- Rappels sur le site et l'iPhone (web push) ----------
const pushSubject = (env: Env) => env.APP_URL || 'https://coach212.pages.dev';

app.get('/me/push/key', async (c) => c.json({ publicKey: (await vapidKeys(c.env.DB)).publicKey }));

app.post('/me/push/subscribe', async (c) => {
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  const endpoint = String(b?.endpoint ?? '');
  const p256dh = String(b?.keys?.p256dh ?? '');
  const auth = String(b?.keys?.auth ?? '');
  if (!allowedEndpoint(endpoint) || !/^[A-Za-z0-9_-]{80,100}$/.test(p256dh) || !/^[A-Za-z0-9_-]{16,32}$/.test(auth)) return bad('Abonnement invalide');
  await c.env.DB.prepare('INSERT INTO push_subs (endpoint, user_id, p256dh, auth) VALUES (?,?,?,?) ON CONFLICT(endpoint) DO UPDATE SET user_id=excluded.user_id, p256dh=excluded.p256dh, auth=excluded.auth')
    .bind(endpoint, me.sub, p256dh, auth).run();
  return c.json({ ok: true });
});

app.post('/me/push/unsubscribe', async (c) => {
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  await c.env.DB.prepare('DELETE FROM push_subs WHERE endpoint=? AND user_id=?').bind(String(b?.endpoint ?? ''), me.sub).run();
  return c.json({ ok: true });
});

/** Remplace les rappels à venir (l'app les calcule, 7 jours d'avance). */
app.put('/me/push/reminders', async (c) => {
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  const list = Array.isArray(b?.reminders) ? b.reminders.slice(0, 200) : [];
  const now = Date.now();
  const rows = list
    .map((r: any) => ({ at: new Date(String(r?.at ?? '')), title: String(r?.title ?? '').slice(0, 120), body: String(r?.body ?? '').slice(0, 300), kind: String(r?.kind ?? '').slice(0, 20) }))
    .filter((r: any) => !isNaN(r.at.getTime()) && r.at.getTime() > now && r.at.getTime() < now + 8 * 86400000 && r.title);
  const db = c.env.DB;
  await db.batch([
    db.prepare('DELETE FROM push_queue WHERE user_id=? AND sent=0').bind(me.sub),
    ...rows.map((r: any) => db.prepare('INSERT INTO push_queue (user_id, at, title, body, kind) VALUES (?,?,?,?,?)').bind(me.sub, r.at.toISOString(), r.title, r.body, r.kind)),
  ]);
  return c.json({ ok: true, count: rows.length });
});

/** Notification d'essai, tout de suite, sur tous les appareils abonnés du client. */
app.post('/me/push/test', async (c) => {
  const me = c.get('user');
  const b = await c.req.json<any>().catch(() => ({}));
  const { results } = await c.env.DB.prepare('SELECT endpoint, p256dh, auth FROM push_subs WHERE user_id=?').bind(me.sub).all<any>();
  if (!results.length) return bad('Aucun appareil abonné');
  const keys = await vapidKeys(c.env.DB);
  let ok = 0;
  for (const s of results) {
    const status = await sendPush(s, { title: String(b?.title || 'Coach212'), body: String(b?.body || 'Les rappels sont activés.'), tag: 'test' }, keys, pushSubject(c.env)).catch(() => 0);
    if (status === 404 || status === 410) await c.env.DB.prepare('DELETE FROM push_subs WHERE endpoint=?').bind(s.endpoint).run();
    if (status >= 200 && status < 300) ok++;
  }
  return c.json({ ok: ok > 0, sent: ok });
});

app.get('/me/referral', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  return c.json(await referralInfo(c.env.DB, me.sub));
});

app.get('/me/ai-chat', async (c) => {
  const me = c.get('user');
  const { results } = await c.env.DB.prepare('SELECT * FROM ai_chat WHERE user_id=? ORDER BY id DESC LIMIT 100').bind(me.sub).all<any>();
  return c.json({ messages: results.reverse().map(chatJson), configured: !!c.env.ANTHROPIC_API_KEY, left: Math.max(0, CHAT_DAILY_LIMIT - (await sentToday(c.env.DB, me.sub))) });
});

app.post('/me/ai-chat', async (c) => {
  const me = c.get('user');
  if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
  if (!c.env.ANTHROPIC_API_KEY) return c.json({ error: "Le Coach IA n'est pas encore branché." }, 503);
  if (!(await aiAccess(c.env.DB, me.sub, () => isAdmin(c, me.sub)))) return aiExpired(c);
  const b = await c.req.json<any>().catch(() => ({}));
  const text = String(b?.text ?? '').trim();
  if (!text) return bad('Message vide');
  if (text.length > CHAT_MAX_CHARS) return bad(`Message trop long (${CHAT_MAX_CHARS} caractères max.)`);
  if ((await sentToday(c.env.DB, me.sub)) >= CHAT_DAILY_LIMIT) {
    return c.json({ error: `Tu as envoyé ${CHAT_DAILY_LIMIT} messages au Coach IA aujourd'hui : on reprend demain !` }, 429);
  }
  const settings = await readSettings(c.env.DB);
  if (await overAiBudget(c.env.DB, me.sub, budgetFrom(settings))) return c.json({ error: BUDGET_MESSAGE, code: 'ai_budget' }, 429);
  try {
    const { reply } = await sendChat(c.env.DB, me.sub, text, chatClient(c.env.ANTHROPIC_API_KEY, modelFor(settings, 'chat')), typeof b?.lang === 'string' ? b.lang : undefined);
    return c.json({ reply });
  } catch (e) {
    console.error('ai-chat', e);
    return c.json({ error: friendlyError(e).replace("L'analyse de la photo n'a pas abouti", "Le Coach IA n'a pas pu répondre").replace("L'analyse de photo est indisponible", 'Le Coach IA est indisponible') }, 502);
  }
});

// Calories d'après une photo de repas, d'aliment ou de boisson (Claude, même clé que le Coach IA).
// Réservé au client lui-même ; la photo n'est pas gardée. Le client corrige puis ajoute au journal.
app.post('/users/:uid/food-photo', async (c) => {
  const uid = c.req.param('uid');
  if (c.get('user').sub !== uid) return c.json({ error: 'Accès refusé' }, 403);
  if (!c.env.ANTHROPIC_API_KEY) return c.json({ error: "L'analyse de photo n'est pas encore activée." }, 503);
  if (!(await aiAccess(c.env.DB, uid, () => isAdmin(c, uid)))) return aiExpired(c);
  const form = await c.req.formData().catch(() => null);
  const file = form?.get('file') as unknown as File | null;
  if (!file || typeof file === 'string') return bad('Photo manquante');
  if (file.size > MAX_BYTES) return bad('Photo trop lourde (5 Mo max.)');
  const bytes = new Uint8Array(await file.arrayBuffer());
  const type = sniffImageType(bytes);
  if (!type) return bad('Format de photo non pris en charge : prends la photo en JPEG ou PNG.');
  const hint = String(form?.get('hint') ?? '').trim().slice(0, 300);
  const day = today();
  const settings = await readSettings(c.env.DB);
  if (await overAiBudget(c.env.DB, uid, budgetFrom(settings))) return c.json({ error: BUDGET_MESSAGE, code: 'ai_budget' }, 429);
  if (!(await takeDailySlot(c.env.DB, uid, day))) {
    return c.json({ error: `Tu as fait ${DAILY_LIMIT} analyses de photo aujourd'hui : réessaie demain ou ajoute l'aliment à la main.` }, 429);
  }
  try {
    const analyse = foodPhotoClient(c.env.ANTHROPIC_API_KEY, modelFor(settings, 'photo'));
    // Langue envoyée par l'app (sinon celle du compte) : noms des aliments et note dans cette langue.
    const row = await c.env.DB.prepare('SELECT lang FROM users WHERE id=?').bind(uid).first<any>();
    const lang = parseLang(form?.get('lang') ?? row?.lang);
    const { analysis, model, usage } = await analyse({ label: 'Photo du repas', mediaType: type, data: toBase64(bytes) }, hint, langInstruction(lang));
    await recordAiUsage(c.env.DB, uid, 'photo', model, usage);
    return c.json({ ...analysis, model });
  } catch (e) {
    await giveBackSlot(c.env.DB, uid, day);
    console.error('food-photo', e);
    return c.json({ error: friendlyError(e) }, 502);
  }
});

// « Mes analyses » : analyses de sang, scan DEXA ou test InBody en photos (4 pages max.) ou en PDF.
// Réservé au client lui-même. Le document n'est pas gardé ; rien n'est écrit dans le profil ici :
// l'app montre ancien et nouveau, et le client accepte champ par champ.
app.post('/users/:uid/health-doc', async (c) => {
  const uid = c.req.param('uid');
  if (c.get('user').sub !== uid) return c.json({ error: 'Accès refusé' }, 403);
  if (!c.env.ANTHROPIC_API_KEY) return c.json({ error: "La lecture des documents n'est pas encore activée." }, 503);
  if (!(await aiAccess(c.env.DB, uid, () => isAdmin(c, uid)))) return aiExpired(c);
  const form = await c.req.formData().catch(() => null);
  const raw = (form?.getAll('file') ?? []).filter((f) => typeof f !== 'string') as unknown as File[];
  if (!raw.length) return bad('Document manquant');
  if (raw.length > MAX_PAGES) return bad(`${MAX_PAGES} pages au plus : envoie seulement les pages des résultats.`);
  const files: DocFile[] = [];
  for (const f of raw) {
    const bytes = new Uint8Array(await f.arrayBuffer());
    if (isPdf(bytes)) {
      if (raw.length > 1) return bad('Envoie le PDF seul, sans photos.');
      if (bytes.length > MAX_PDF_BYTES) return bad('PDF trop lourd (10 Mo max.)');
      files.push({ mediaType: 'application/pdf', data: toBase64(bytes) });
      continue;
    }
    if (bytes.length > MAX_IMAGE_BYTES) return bad('Photo trop lourde (5 Mo max. par page)');
    const type = sniffImageType(bytes);
    if (!type) return bad('Format non pris en charge : envoie des photos (JPEG, PNG) ou un PDF.');
    files.push({ mediaType: type, data: toBase64(bytes) });
  }
  const kind = String(form?.get('kind') ?? '');
  const day = today();
  const settings = await readSettings(c.env.DB);
  if (await overAiBudget(c.env.DB, uid, budgetFrom(settings))) return c.json({ error: BUDGET_MESSAGE, code: 'ai_budget' }, 429);
  if (!(await takeDailySlot(c.env.DB, uid, day, DOC_DAILY_LIMIT, 'health_doc_usage'))) {
    return c.json({ error: `Tu as importé ${DOC_DAILY_LIMIT} documents aujourd'hui : réessaie demain.` }, 429);
  }
  try {
    const read = healthDocClient(c.env.ANTHROPIC_API_KEY, modelFor(settings, 'photo'));
    const row = await c.env.DB.prepare('SELECT lang FROM users WHERE id=?').bind(uid).first<any>();
    const lang = parseLang(form?.get('lang') ?? row?.lang);
    const { raw: out, model, usage } = await read(files, kind, langInstruction(lang));
    await recordAiUsage(c.env.DB, uid, 'photo', model, usage);
    return c.json({ ...parseHealthDoc(out, day), model });
  } catch (e) {
    await giveBackSlot(c.env.DB, uid, day, 'health_doc_usage');
    console.error('health-doc', e);
    return c.json({ error: friendlyError(e).replace('de la photo', 'du document').replace('de photo', 'de document') }, 502);
  }
});

app.post('/users/:uid/scan/batch', async (c) => {
  const uid = c.req.param('uid');
  if (!(await canAccess(c, uid))) return c.json({ error: 'Accès refusé' }, 403);
  const b = await c.req.json<any>().catch(() => null);
  const codes = Array.isArray(b?.barcodes) ? b.barcodes.map((x: unknown) => String(x).trim()) : null;
  if (!codes || !codes.length || codes.length > MAX_BATCH) return bad(`Entre 1 et ${MAX_BATCH} codes-barres`);
  const profile = await scanProfile(c, uid);
  try {
    const products = await scanBatch(c.env, c.get('user').sub, codes, profile);
    return c.json({
      products: products.map((p) => ({ product: p, alert: productAlert(p) })),
      summary: summarizeBasket(products),
      approximations: profile.approximations,
    });
  } catch (e) {
    return scanError(c, e);
  }
});

// ---------- Recherche de photos de plats ----------
app.get('/images/search', async (c) => {
  const q = (c.req.query('q') || '').trim();
  if (!q) return c.json([]);
  return c.json(await searchImages(q, c.env.PEXELS_KEY));
});

// ---------- Ma salle de sport : recherche par nom et ville (Google Maps, sinon OpenStreetMap) ----------
app.get('/places/gyms', async (c) => {
  const q = (c.req.query('q') || '').trim();
  const city = (c.req.query('city') || '').trim();
  if (q.length < 2) return c.json([]);
  // Cache d'un jour par recherche (Nominatim limite à 1 requête par seconde).
  const cache = typeof caches !== 'undefined' ? (caches as any).default as Cache | undefined : undefined;
  const key = new Request(`https://cache.coach212/places/gyms?q=${encodeURIComponent(q.toLowerCase())}&city=${encodeURIComponent(city.toLowerCase())}`);
  const hit = await cache?.match(key).catch(() => undefined);
  if (hit) return c.json(await hit.json());
  try {
    const results = await searchGyms(q, city, fetch, c.env.GOOGLE_PLACES_KEY);
    await cache?.put(key, new Response(JSON.stringify(results), { headers: { 'Cache-Control': 'max-age=86400', 'Content-Type': 'application/json' } })).catch(() => {});
    return c.json(results);
  } catch {
    return c.json({ error: 'Recherche indisponible pour le moment : saisis les horaires à la main.' }, 502);
  }
});

// Horaires à jour d'une salle Google déjà choisie (l'app les relit une fois par semaine).
app.get('/places/gyms/:id', async (c) => {
  if (!c.env.GOOGLE_PLACES_KEY) return c.json({ error: 'Horaires Google indisponibles' }, 404);
  try {
    const gym = await googleGymDetails(c.req.param('id'), c.env.GOOGLE_PLACES_KEY);
    return gym ? c.json(gym) : c.json({ error: 'Salle introuvable' }, 404);
  } catch {
    return c.json({ error: 'Horaires indisponibles pour le moment' }, 502);
  }
});

export default {
  fetch: app.fetch,
  // Tâches planifiées (wrangler.toml, [triggers]) : rappels push toutes les 15 min ; chaque jour, relances de paiement et coach IA.
  async scheduled(event: ScheduledController, env: Env, ctx: ExecutionContext) {
    // Toutes les 15 min : rappels web push (site et iPhone).
    if (event.cron === '*/15 * * * *') {
      ctx.waitUntil(sendDuePushes(env.DB, pushSubject(env)).then((n) => n && console.log(`Rappels push : ${n}`)));
      return;
    }
    ctx.waitUntil(sendReminders(env.DB).then((n) => console.log(`Relances envoyées : ${n}`)));
    // Suivi du coût de l'IA : gardé 12 mois au plus (politique de confidentialité).
    ctx.waitUntil(env.DB.prepare("DELETE FROM ai_usage WHERE day < date('now','-12 months')").run().then(() => undefined));
    // Coach IA : le bilan du vendredi lance l'analyse ; le dimanche, rattrapage pour ceux qui ne l'ont pas envoyé.
    if (new Date().getUTCDay() === 0) ctx.waitUntil(runWeeklyAiCoach(env).then((r) => console.log(`Coach IA : ${r.done} analyses, ${r.errors} erreurs`)));
  },
};
export { app };
