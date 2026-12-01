// Paiement en ligne des clients par Stripe Connect (« destination charges »).
//
// - Coach212 a un compte Stripe « plateforme » avec Connect activé (clé STRIPE_SECRET_KEY).
// - Chaque coach relie son compte Stripe Express depuis l'onglet Paiements : Stripe vérifie son
//   identité et son compte bancaire, puis active les virements (charges_enabled).
// - Le client paie sa formule par Stripe Checkout, sur le compte de Coach212. Stripe garde la
//   commission de Coach212 (application_fee_amount) et reverse le reste au coach (transfer_data),
//   qui reçoit ensuite ses virements sur son compte bancaire.
// - Le webhook (STRIPE_WEBHOOK_SECRET) confirme le paiement et appelle `applyPayment`, comme une
//   saisie du coach : l'abonnement est prolongé et le client retrouve son accès.
// - Commission Coach212 : réglée par le propriétaire dans l'app (tableau de bord propriétaire),
//   sinon PLATFORM_FEE_PERCENT, sinon 0.
//
// Aucune clé dans le code : tout passe par les secrets du Worker. Sans STRIPE_SECRET_KEY,
// le paiement par carte n'est pas proposé et les moyens manuels restent seuls.
import { Hono } from 'hono';
import type { Claims } from './crypto';
import { applyPayment, formatMoney, frDay } from './billing';
import { renderNotice } from './vitrine';
import { closeCoachPlan, settleCoachPlan } from './plan_orders';

type Db = D1Database;
export type StripeEnv = {
  DB: Db;
  STRIPE_SECRET_KEY?: string;
  STRIPE_WEBHOOK_SECRET?: string;
  PLATFORM_FEE_PERCENT?: string;
  /** Adresse du site Coach212 (ex. https://coach212.pages.dev) : lien « Revenir à l'app » après un paiement. */
  APP_URL?: string;
};

const API = 'https://api.stripe.com/v1';

/**
 * Pays proposés au coach pour son compte Stripe (pays où Stripe ouvre des comptes d'entreprise).
 * Le Maroc n'y est pas : Stripe n'ouvre pas de compte pour une activité basée au Maroc.
 */
export const STRIPE_COUNTRIES: Record<string, string> = {
  FR: 'France',
  BE: 'Belgique',
  ES: 'Espagne',
  PT: 'Portugal',
  IT: 'Italie',
  DE: 'Allemagne',
  NL: 'Pays-Bas',
  LU: 'Luxembourg',
  CH: 'Suisse',
  GB: 'Royaume-Uni',
  IE: 'Irlande',
  CA: 'Canada',
  US: 'États-Unis',
  AE: 'Émirats arabes unis',
};

export function stripeConfigured(env: Pick<StripeEnv, 'STRIPE_SECRET_KEY'>) {
  return !!env.STRIPE_SECRET_KEY?.trim();
}

/** Commission Coach212 en % (0 par défaut, 30 % au maximum). */
export function feePercent(env: Pick<StripeEnv, 'PLATFORM_FEE_PERCENT'>) {
  const n = Number(String(env.PLATFORM_FEE_PERCENT ?? '').replace(',', '.'));
  return Number.isFinite(n) && n > 0 ? Math.min(MAX_FEE_PERCENT, n) : 0;
}

/** Plafond de la commission Coach212. */
export const MAX_FEE_PERCENT = 30;

/** Commission réglée par le propriétaire dans l'app (table platform_settings), sinon PLATFORM_FEE_PERCENT, sinon 0. */
export function parseFeePercent(v: unknown): number | null {
  const n = Number(String(v ?? '').trim().replace(',', '.'));
  if (String(v ?? '').trim() === '' || !Number.isFinite(n) || n < 0) return null;
  return Math.min(MAX_FEE_PERCENT, Math.round(n * 100) / 100);
}

export async function platformFeePercent(env: Pick<StripeEnv, 'DB' | 'PLATFORM_FEE_PERCENT'>) {
  const row = await env.DB.prepare("SELECT value FROM platform_settings WHERE key='fee_percent'").first<any>().catch(() => null);
  return parseFeePercent(row?.value) ?? feePercent(env);
}

export async function setPlatformFeePercent(db: Db, percent: number) {
  await db.prepare(`INSERT INTO platform_settings (key,value,updated_at) VALUES ('fee_percent',?,datetime('now'))
    ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at`).bind(String(percent)).run();
}

/** Mode de la clé Stripe : test (sk_test_…, rk_test_…) ou production. */
export function stripeMode(env: Pick<StripeEnv, 'STRIPE_SECRET_KEY'>) {
  const k = env.STRIPE_SECRET_KEY?.trim();
  if (!k) return null;
  return /^(sk|rk)_test_/.test(k) ? ('test' as const) : ('live' as const);
}

export function feeCents(amountCents: number, percent: number) {
  return percent > 0 ? Math.round((amountCents * percent) / 100) : 0;
}

/** Corps de requête Stripe (application/x-www-form-urlencoded, objets et listes imbriqués). */
export function formEncode(params: Record<string, unknown>, prefix = ''): string {
  const out: string[] = [];
  for (const [k, v] of Object.entries(params)) {
    if (v === undefined || v === null) continue;
    const key = prefix ? `${prefix}[${k}]` : k;
    if (Array.isArray(v)) {
      v.forEach((item, i) => {
        if (item !== null && typeof item === 'object') out.push(formEncode(item as Record<string, unknown>, `${key}[${i}]`));
        else out.push(`${encodeURIComponent(`${key}[${i}]`)}=${encodeURIComponent(String(item))}`);
      });
    } else if (typeof v === 'object') {
      const inner = formEncode(v as Record<string, unknown>, key);
      if (inner) out.push(inner);
    } else {
      out.push(`${encodeURIComponent(key)}=${encodeURIComponent(String(v))}`);
    }
  }
  return out.filter(Boolean).join('&');
}

const enc = new TextEncoder();
function hex(buf: ArrayBuffer) {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}
function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

export async function signPayload(payload: string, secret: string, timestamp: number) {
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return hex(await crypto.subtle.sign('HMAC', key, enc.encode(`${timestamp}.${payload}`)));
}

/**
 * Vérifie l'en-tête `Stripe-Signature` (t=…,v1=…) d'un webhook : signature HMAC-SHA256 du corps brut
 * avec le secret du webhook, et horodatage de moins de 5 minutes (contre le rejeu).
 */
export async function verifyStripeSignature(payload: string, header: string | null | undefined, secret: string, nowSec = Math.floor(Date.now() / 1000), tolerance = 300) {
  if (!header || !secret) return false;
  const parts = header.split(',').map((p) => p.trim().split('='));
  const t = Number(parts.find(([k]) => k === 't')?.[1]);
  const sigs = parts.filter(([k]) => k === 'v1').map(([, v]) => v ?? '');
  if (!Number.isFinite(t) || !sigs.length || Math.abs(nowSec - t) > tolerance) return false;
  const expected = await signPayload(payload, secret, t);
  return sigs.some((s) => safeEqual(s, expected));
}

/** État du compte Stripe du coach vu par l'app. */
export function onlineStatus(row: { stripe_account_id?: string | null; stripe_charges_enabled?: number | null; stripe_details_submitted?: number | null } | null | undefined) {
  if (!row?.stripe_account_id) return 'none' as const;
  if (row.stripe_charges_enabled) return 'ready' as const;
  return row.stripe_details_submitted ? ('review' as const) : ('incomplete' as const);
}

/** Le coach peut-il encaisser par carte ? (plateforme configurée + compte validé par Stripe) */
export function acceptsCards(env: Pick<StripeEnv, 'STRIPE_SECRET_KEY'>, row: Parameters<typeof onlineStatus>[0]) {
  return stripeConfigured(env) && onlineStatus(row) === 'ready';
}

/** Paramètres de la session Stripe Checkout (paiement unique d'une ou plusieurs périodes). */
export function checkoutParams(x: {
  clientId: string;
  coachId: string;
  email?: string | null;
  planName: string;
  months: number;
  amountCents: number;
  currency: string;
  feeCents: number;
  coachName: string;
  returnBase: string;
  /** Compte Stripe du coach (acct_…) : il reçoit le montant moins la commission. */
  destination: string;
}) {
  const metadata = { coach212_client: x.clientId, coach212_coach: x.coachId, coach212_months: String(x.months) };
  const period = x.months === 1 ? '1 mois' : `${x.months} mois`;
  return {
    mode: 'payment',
    locale: 'fr',
    client_reference_id: x.clientId,
    customer_email: x.email || undefined,
    success_url: `${x.returnBase}/stripe/retour?pour=client&etat=ok`,
    cancel_url: `${x.returnBase}/stripe/retour?pour=client&etat=annule`,
    line_items: [{
      quantity: 1,
      price_data: {
        currency: x.currency.toLowerCase(),
        unit_amount: x.amountCents,
        product_data: { name: `${x.planName} (${period})`, description: `Coaching avec ${x.coachName} sur Coach212` },
      },
    }],
    metadata,
    payment_intent_data: {
      description: `Coach212 · ${x.planName} · ${period}`,
      metadata,
      transfer_data: { destination: x.destination },
      ...(x.feeCents > 0 ? { application_fee_amount: x.feeCents } : {}),
    },
  };
}

/** Ce que le webhook doit faire d'un événement Stripe. */
export function eventAction(event: { type?: string; data?: { object?: any } }) {
  const o = event.data?.object ?? {};
  switch (event.type) {
    case 'checkout.session.completed':
      return o.payment_status === 'paid' || o.payment_status === 'no_payment_required' ? 'settle' : 'wait';
    case 'checkout.session.async_payment_succeeded':
      return 'settle';
    case 'checkout.session.async_payment_failed':
      return 'failed';
    case 'checkout.session.expired':
      return 'expired';
    case 'account.updated':
      return 'account';
    default:
      return 'ignore';
  }
}

export class StripeError extends Error {
  constructor(message: string, public status = 502) {
    super(message);
  }
}

export async function stripeApi(env: StripeEnv, method: 'GET' | 'POST' | 'DELETE', path: string, params?: Record<string, unknown>, account?: string) {
  if (!stripeConfigured(env)) throw new StripeError("Le paiement par carte n'est pas encore activé sur Coach212.", 503);
  const headers: Record<string, string> = { Authorization: `Bearer ${env.STRIPE_SECRET_KEY!.trim()}` };
  if (account) headers['Stripe-Account'] = account;
  let url = `${API}${path}`;
  let body: string | undefined;
  if (params && method === 'POST') {
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    body = formEncode(params);
  } else if (params) {
    url += `?${formEncode(params)}`;
  }
  let res: Response;
  try {
    res = await fetch(url, { method, headers, body });
  } catch (e) {
    console.error('Stripe injoignable', path, (e as Error).message);
    throw new StripeError('Stripe ne répond pas, réessaie dans un instant.', 502);
  }
  const json = (await res.json().catch(() => ({}))) as any;
  if (!res.ok) {
    console.error('Stripe', path, res.status, json?.error?.message);
    throw new StripeError(json?.error?.message ? `Stripe : ${json.error.message}` : 'Stripe ne répond pas, réessaie dans un instant.', res.status >= 500 ? 502 : 400);
  }
  return json;
}

/** Ferme une session Stripe Checkout encore ouverte (compte supprimé) : le lien de paiement ne marche plus. */
export async function expireCheckout(env: StripeEnv, sessionId: string, _account?: string) {
  // Les sessions sont créées sur le compte plateforme (destination charges) : pas d'en-tête Stripe-Account.
  await stripeApi(env, 'POST', `/checkout/sessions/${encodeURIComponent(sessionId)}/expire`, {});
}

async function saveAccount(db: Db, acct: any) {
  await db.prepare(`UPDATE coaches SET stripe_charges_enabled=?, stripe_details_submitted=?, stripe_country=?, stripe_updated_at=datetime('now')
    WHERE stripe_account_id=?`).bind(acct.charges_enabled ? 1 : 0, acct.details_submitted ? 1 : 0, acct.country ?? null, acct.id).run();
}

/** Paiement confirmé par Stripe : prolonge l'abonnement (une seule fois par session). */
export async function settleCheckout(db: Db, session: any, account: string | undefined) {
  const row = await db.prepare('SELECT * FROM stripe_checkouts WHERE id=?').bind(String(session?.id ?? '')).first<any>();
  if (!row) return 'unknown';
  if (row.status === 'paid') return 'already';
  if (account && account !== row.account_id) return 'wrong_account';
  if (session.amount_total != null && Number(session.amount_total) !== row.amount_cents) {
    console.error('Stripe : montant inattendu', session.id, session.amount_total, row.amount_cents);
    return 'amount_mismatch';
  }
  let out;
  try {
    out = await applyPayment(db, {
      clientId: row.client_id, coachId: row.coach_id, amountCents: row.amount_cents, months: row.months,
      method: 'stripe', provider: 'stripe', providerRef: row.id, createdBy: 'gateway', note: 'Paiement par carte (Stripe)',
    });
  } catch (e) {
    // Déjà enregistré par une autre livraison du même événement (index unique provider/provider_ref).
    const done = await db.prepare("SELECT id FROM payments WHERE provider='stripe' AND provider_ref=?").bind(row.id).first<any>();
    if (done) {
      await db.prepare("UPDATE stripe_checkouts SET status='paid', payment_id=?, completed_at=COALESCE(completed_at, datetime('now')) WHERE id=?").bind(done.id, row.id).run();
      return 'already';
    }
    // Le client a changé de coach entre-temps : le coach est prévenu pour le rembourser ou le reprendre.
    console.error('Stripe : paiement sans abonnement', row.id, (e as Error).message);
    // Client qui a supprimé son compte juste après avoir payé : le coach le voit dans un avis (plus de conversation).
    const gone = await db.prepare('SELECT deleted_at FROM users WHERE id=?').bind(row.client_id).first<any>();
    await db.batch([
      db.prepare("UPDATE stripe_checkouts SET status='paid', completed_at=datetime('now') WHERE id=?").bind(row.id),
      gone?.deleted_at
        ? db.prepare("INSERT INTO notices (user_id, kind, body) VALUES (?, 'orphan_payment', ?)").bind(row.coach_id,
          `💳 Paiement par carte de ${formatMoney(row.amount_cents, row.currency)} reçu d'un client qui a supprimé son compte. Coach212 va le rembourser (contacte-nous si besoin).`)
        : db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(row.client_id, row.coach_id,
          `💳 Paiement par carte de ${formatMoney(row.amount_cents, row.currency)} reçu, mais je n'ai plus d'abonnement chez toi. Recrée mon abonnement, ou demande à Coach212 de me rembourser.\n(message automatique)`),
    ]);
    return 'orphan';
  }
  await db.batch([
    db.prepare("UPDATE stripe_checkouts SET status='paid', payment_id=?, completed_at=datetime('now') WHERE id=?").bind(out.id, row.id),
    db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(row.coach_id, row.client_id,
      `✅ Paiement par carte reçu (${formatMoney(row.amount_cents, row.currency)}), merci ! Ton abonnement est prolongé jusqu'au ${frDay(out.periodEnd)}.\n(message automatique)`),
    db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(row.client_id, row.coach_id,
      `💳 J'ai payé ${formatMoney(row.amount_cents, row.currency)} par carte (Stripe). Abonnement prolongé jusqu'au ${frDay(out.periodEnd)}.\n(message automatique)`),
  ]);
  return 'paid';
}

const origin = (c: any) => new URL(c.req.url).origin;

/** Routes publiques : webhook Stripe et page de retour après Stripe (sans jeton). */
export function stripePublicRoutes() {
  const r = new Hono<{ Bindings: StripeEnv }>();

  r.post('/stripe/webhook', async (c) => {
    const payload = await c.req.text();
    // Deux destinations possibles chez Stripe (événements du compte plateforme et des comptes connectés) :
    // leurs secrets sont séparés par une virgule.
    const secrets = String(c.env.STRIPE_WEBHOOK_SECRET ?? '').split(',').map((x) => x.trim()).filter(Boolean);
    if (!secrets.length) return c.json({ error: 'Webhook non configuré' }, 503);
    const header = c.req.header('Stripe-Signature');
    let ok = false;
    for (const secret of secrets) if (!ok && (await verifyStripeSignature(payload, header, secret))) ok = true;
    if (!ok) return c.json({ error: 'Signature invalide' }, 400);
    const event = JSON.parse(payload);
    const o = event.data?.object ?? {};
    const db = c.env.DB;
    // Abonnement Coach212 payé par un coach, sur le compte plateforme (aucun compte connecté).
    if (!event.account && o.metadata?.coach212_purpose === 'coach_plan') {
      const action = eventAction(event);
      if (action === 'settle') {
        const ref = typeof o.payment_intent === 'string' ? o.payment_intent : null;
        return c.json({ received: true, result: await settleCoachPlan(db, String(o.id ?? ''), ref, { amountCents: o.amount_total }) });
      }
      if (action === 'failed' || action === 'expired') await closeCoachPlan(db, String(o.id ?? ''), action);
      return c.json({ received: true });
    }
    switch (eventAction(event)) {
      case 'settle':
        return c.json({ received: true, result: await settleCheckout(db, o, event.account) });
      case 'failed':
      case 'expired':
        await db.prepare("UPDATE stripe_checkouts SET status=?, completed_at=datetime('now') WHERE id=? AND status='open'")
          .bind(eventAction(event) === 'failed' ? 'failed' : 'expired', String(o.id ?? '')).run();
        break;
      case 'account':
        if (o.id) await saveAccount(db, o);
        break;
    }
    return c.json({ received: true });
  });

  r.get('/stripe/retour', (c) => {
    const forClient = c.req.query('pour') === 'client';
    const state = c.req.query('etat');
    const back = c.env.APP_URL ? `\n\nRetourne dans Coach212 : ${c.env.APP_URL}` : '\n\nTu peux fermer cette page et revenir dans l\'app Coach212.';
    const html = (title: string, text: string) => c.html(renderNotice(title, text + back));
    if (forClient && state === 'ok') return html('Merci, ton paiement est reçu !', 'Ton abonnement est prolongé dans quelques secondes. Ton coach est prévenu.');
    if (forClient) return html('Paiement annulé', "Aucun montant n'a été prélevé. Tu peux réessayer depuis « Mon abonnement ».");
    if (c.req.query('pour') === 'ia') {
      return state === 'ok'
        ? html('Merci, ton paiement est reçu !', 'Ton Coach IA est activé dans quelques secondes. Reviens dans l\'app et touche « J\'ai payé, actualiser ».')
        : html('Paiement annulé', "Aucun montant n'a été prélevé. Tu peux réessayer depuis l'app.");
    }
    if (c.req.query('pour') === 'abonnement') {
      return state === 'ok'
        ? html('Merci, ton paiement est reçu !', 'Ton abonnement Coach212 est activé dans quelques secondes. Dans l\'app, ouvre « Mon compte » pour le voir.')
        : html('Paiement annulé', "Aucun montant n'a été prélevé. Tu peux réessayer depuis « Mon compte » > « Mon abonnement Coach212 ».");
    }
    if (state === 'ok') return html('Compte Stripe relié', 'Dans l\'onglet Paiements, touche « Vérifier » : dès que Stripe a validé ton compte, tes clients peuvent payer par carte.');
    return html('Lien expiré', 'Le lien Stripe a expiré. Dans l\'onglet Paiements, touche à nouveau « Relier mon compte Stripe ».');
  });

  return r;
}

/** Routes connectées : compte Stripe du coach, paiement par carte du client. */
export function stripeRoutes() {
  const r = new Hono<{ Bindings: StripeEnv; Variables: { user: Claims } }>();
  const fail = (c: any, e: unknown) => {
    if (e instanceof StripeError) return c.json({ error: e.message }, e.status);
    throw e;
  };
  const coachOnly = async (c: any, next: () => Promise<void>) => {
    if (c.get('user').role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
    await next();
  };
  r.use('/coach/stripe', coachOnly);
  r.use('/coach/stripe/*', coachOnly);

  const coach = (c: any) => c.env.DB.prepare('SELECT * FROM coaches WHERE user_id=?').bind(c.get('user').sub).first();
  const statusJson = async (c: any, row: any) => ({
    available: stripeConfigured(c.env),
    status: onlineStatus(row),
    acceptsCards: acceptsCards(c.env, row),
    country: row?.stripe_country ?? null,
    feePercent: await platformFeePercent(c.env),
    countries: Object.entries(STRIPE_COUNTRIES).map(([code, name]) => ({ code, name })),
  });

  r.get('/coach/stripe', async (c) => c.json(await statusJson(c, await coach(c))));

  // Relier son compte Stripe : création du compte (une fois) puis lien d'inscription Stripe.
  r.post('/coach/stripe/connect', async (c) => {
    const me = c.get('user').sub;
    const db = c.env.DB;
    try {
      let row = await coach(c);
      if (!row) return c.json({ error: 'Profil coach introuvable' }, 404);
      if (!row.stripe_account_id) {
        const b = await c.req.json<any>().catch(() => ({}));
        const country = String(b.country ?? '').toUpperCase();
        if (country === 'MA') return c.json({ error: "Stripe n'ouvre pas de compte pour une activité basée au Maroc. Il faut une société dans un pays pris en charge (France, Espagne, Émirats…)." }, 400);
        if (!STRIPE_COUNTRIES[country]) return c.json({ error: 'Choisis le pays de ton entreprise' }, 400);
        const u = await db.prepare('SELECT name,email FROM users WHERE id=?').bind(me).first<any>();
        // Compte Express : Stripe gère l'inscription et les virements, Coach212 encaisse puis reverse.
        const acct = await stripeApi(c.env, 'POST', '/accounts', {
          type: 'express', country, email: u?.email,
          capabilities: { card_payments: { requested: true }, transfers: { requested: true } },
          business_profile: { name: row.brand_name || u?.name },
          metadata: { coach212_coach: me },
        });
        await db.prepare("UPDATE coaches SET stripe_account_id=?, stripe_country=?, stripe_charges_enabled=0, stripe_details_submitted=0, stripe_updated_at=datetime('now') WHERE user_id=?")
          .bind(acct.id, country, me).run();
        row = await coach(c);
      }
      const link = await stripeApi(c.env, 'POST', '/account_links', {
        account: row.stripe_account_id, type: 'account_onboarding',
        refresh_url: `${origin(c)}/stripe/retour?pour=coach&etat=expire`,
        return_url: `${origin(c)}/stripe/retour?pour=coach&etat=ok`,
      });
      return c.json({ url: link.url });
    } catch (e) {
      return fail(c, e);
    }
  });

  // Relit le compte chez Stripe (le webhook account.updated le fait aussi tout seul).
  r.post('/coach/stripe/refresh', async (c) => {
    const row = await coach(c);
    if (!row?.stripe_account_id) return c.json(await statusJson(c, row));
    try {
      await saveAccount(c.env.DB, await stripeApi(c.env, 'GET', `/accounts/${row.stripe_account_id}`));
      return c.json(await statusJson(c, await coach(c)));
    } catch (e) {
      return fail(c, e);
    }
  });

  // Tableau de bord Express du coach (virements reçus, compte bancaire) : lien de connexion à usage unique.
  r.post('/coach/stripe/dashboard', async (c) => {
    const row = await coach(c);
    if (!row?.stripe_account_id) return c.json({ error: 'Aucun compte Stripe relié' }, 404);
    try {
      const link = await stripeApi(c.env, 'POST', `/accounts/${row.stripe_account_id}/login_links`, {});
      return c.json({ url: link.url });
    } catch (e) {
      return fail(c, e);
    }
  });

  // Délier : le compte Stripe reste au coach, Coach212 ne propose plus la carte à ses clients.
  r.delete('/coach/stripe', async (c) => {
    await c.env.DB.prepare("UPDATE coaches SET stripe_account_id=NULL, stripe_charges_enabled=0, stripe_details_submitted=0, stripe_country=NULL, stripe_updated_at=datetime('now') WHERE user_id=?")
      .bind(c.get('user').sub).run();
    return c.json(await statusJson(c, null));
  });

  // Le client paie sa formule par carte : session Stripe Checkout sur le compte Coach212, reversée au coach moins la commission.
  r.post('/me/subscription/checkout', async (c) => {
    const me = c.get('user');
    if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
    const db = c.env.DB;
    const s = await db.prepare(`SELECT s.*, u.email, u.name AS client_name FROM subscriptions s JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id WHERE s.client_id=?`)
      .bind(me.sub).first<any>();
    if (!s) return c.json({ error: 'Aucun abonnement à payer' }, 400);
    const row = await db.prepare('SELECT co.*, u.name FROM coaches co JOIN users u ON u.id=co.user_id WHERE co.user_id=?').bind(s.coach_id).first<any>();
    if (!acceptsCards(c.env, row)) return c.json({ error: "Ton coach n'accepte pas encore le paiement par carte. Utilise les autres moyens de paiement." }, 409);
    const b = await c.req.json<any>().catch(() => ({}));
    const months = Math.max(1, Math.min(24, Math.round(Number(b.months ?? s.months)) || s.months));
    const amount = Math.round((s.price_cents * months) / s.months);
    if (amount < 500) return c.json({ error: 'Montant trop faible pour un paiement par carte' }, 400);
    const fee = feeCents(amount, await platformFeePercent(c.env));
    try {
      const session = await stripeApi(c.env, 'POST', '/checkout/sessions', checkoutParams({
        clientId: me.sub, coachId: s.coach_id, email: s.email, planName: s.plan_name, months, amountCents: amount,
        currency: s.currency, feeCents: fee, coachName: row.brand_name || row.name, returnBase: origin(c),
        destination: row.stripe_account_id,
      }));
      await db.prepare(`INSERT INTO stripe_checkouts (id,client_id,coach_id,account_id,amount_cents,currency,months,fee_cents) VALUES (?,?,?,?,?,?,?,?)`)
        .bind(session.id, me.sub, s.coach_id, row.stripe_account_id, amount, s.currency, months, fee).run();
      return c.json({ url: session.url, id: session.id, amount: amount / 100, months });
    } catch (e) {
      return fail(c, e);
    }
  });

  return r;
}
