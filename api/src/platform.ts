// Réglages de la plateforme Coach212 (propriétaire) et abonnement Coach212 payé par carte par les coachs.
//
// - Le propriétaire voit l'état des paiements (Stripe, webhook, CMI, coachs branchés), règle les prix
//   des formules Solo et Pro, et renseigne le contrat CMI de la plateforme. La commission est réglée
//   par /admin/settings (stripe.ts). Les clés secrètes (Stripe, chiffrement CMI) restent dans Cloudflare.
// - Le coach paie sa formule Coach212 par carte :
//   · Stripe : session Checkout sur le compte plateforme de Coach212 (l'argent arrive chez Coach212),
//     confirmée par le webhook (stripe.ts, metadata coach212_purpose=coach_plan) ;
//   · CMI : contrat marchand de la plateforme, page 3D Secure du CMI, callback signé (hash ver3).
//   Une fois le paiement confirmé, l'abonnement du coach passe « actif » jusqu'à la nouvelle échéance.
// - Avec une clé Stripe de test ou un CMI en mode test, seul le propriétaire peut payer (essai) :
//   aucun coach ne peut s'activer avec une carte de test.
import { Hono } from 'hono';
import { hmac, type Claims } from './crypto';
import { PAID_PLANS, PLAN_PRICES } from './coaches';
import { formatMoney } from './billing';
import { renderNotice } from './vitrine';
import { acceptsCards, platformFeePercent, stripeApi, stripeConfigured, StripeError, stripeMode, type StripeEnv } from './stripe';
import {
  CMI_GATEWAYS, cmiApproved, cmiConfigured, cmiFields, cmiHash, cmiStatus, decryptSecret, encryptSecret, formParams,
  MAD_CODE, renderCmiRedirect, verifyCmiHash, type CmiEnv, type CmiMode,
} from './cmi';
import { closeCoachPlan, settleCoachPlan } from './plan_orders';
import { AI_MONTHS, aiAmountCents, aiPlanFor, aiPrices } from './ai_plan';

type Db = D1Database;
type Env = StripeEnv & CmiEnv & { DB: Db };

/** Données associées au chiffrement de la clé CMI de la plateforme (les clés des coachs utilisent leur id). */
const PLATFORM_AAD = 'coach212-plateforme';
const ORDER_TTL_MS = 2 * 3600 * 1000;
const REAL_PAID = "status='paid' AND COALESCE(mode,'')<>'test' AND id NOT LIKE 'cs\\_test\\_%' ESCAPE '\\'";
export const PLAN_MONTHS = [1, 12] as const;

// ---------- Réglages ----------

export async function readSettings(db: Db): Promise<Record<string, string>> {
  const { results } = await db.prepare('SELECT key, value FROM platform_settings').all<any>();
  return Object.fromEntries(results.map((r) => [r.key, r.value]));
}

async function writeSettings(db: Db, values: Record<string, string | null>) {
  await db.batch(Object.entries(values).map(([k, v]) => v == null
    ? db.prepare('DELETE FROM platform_settings WHERE key=?').bind(k)
    : db.prepare(`INSERT INTO platform_settings (key,value,updated_at) VALUES (?,?,datetime('now'))
        ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at`).bind(k, v)));
}

/** Prix mensuel en dirhams d'une formule (réglé par le propriétaire, sinon le prix par défaut). */
export function priceOf(settings: Record<string, string>, plan: string) {
  const n = Number(settings[`price_${plan}`]);
  return Number.isFinite(n) && n > 0 ? n : PLAN_PRICES[plan] ?? 0;
}

export function planPrices(settings: Record<string, string>) {
  return { ...PLAN_PRICES, solo: priceOf(settings, 'solo'), pro: priceOf(settings, 'pro') };
}

/** Prix valide : entier ou décimal entre 10 et 100 000 MAD. */
export function parsePrice(v: unknown): number | null {
  const n = Number(String(v ?? '').trim().replace(',', '.'));
  return Number.isFinite(n) && n >= 10 && n <= 100000 ? Math.round(n * 100) / 100 : null;
}

/** Contrat CMI de la plateforme, vu comme une ligne « coach » pour réutiliser cmiStatus. */
export function platformCmi(settings: Record<string, string>) {
  return { cmi_client_id: settings.cmi_client_id ?? null, cmi_store_key_enc: settings.cmi_store_key_enc ?? null, cmi_mode: settings.cmi_mode ?? null };
}

/** Moyens de paiement par carte proposés au coach pour son abonnement Coach212. */
export function planProviders(env: Pick<Env, 'STRIPE_SECRET_KEY' | 'CMI_ENCRYPTION_KEY'>, settings: Record<string, string>, isOwner: boolean) {
  const cmi = cmiConfigured(env) ? cmiStatus(platformCmi(settings)) : 'none';
  const stripe = stripeConfigured(env) ? stripeMode(env) : null;
  return {
    cmi: cmi === 'live' || (cmi === 'test' && isOwner),
    stripe: stripe === 'live' || (stripe === 'test' && isOwner),
    testOnly: (cmi === 'test' || stripe === 'test') && isOwner,
  };
}

const origin = (c: any) => new URL(c.req.url).origin;
const payToken = (env: Pick<Env, 'JWT_SECRET'>, oid: string) => hmac(env.JWT_SECRET, `cmi-plateforme:${oid}`);
const newOid = () => `C212P${crypto.randomUUID().replace(/-/g, '').slice(0, 19).toUpperCase()}`;

// ---------- Callback CMI de la plateforme ----------

export async function handlePlatformCmiCallback(env: Env, p: Record<string, string>) {
  const db = env.DB;
  const o = await db.prepare("SELECT * FROM coach_plan_orders WHERE id=? AND provider='cmi'").bind(String(p.oid ?? '')).first<any>();
  if (!o || !cmiConfigured(env)) return { reply: 'FAILURE', result: 'unknown' };
  const keyEnc = o.store_key_enc ?? ((await readSettings(db)).cmi_client_id === o.merchant_id ? (await readSettings(db)).cmi_store_key_enc : null);
  if (!keyEnc) return { reply: 'FAILURE', result: 'no_key' };
  let storeKey: string;
  try {
    storeKey = await decryptSecret(keyEnc, env.CMI_ENCRYPTION_KEY!, PLATFORM_AAD);
  } catch {
    return { reply: 'FAILURE', result: 'no_key' };
  }
  if (!(await verifyCmiHash(p, storeKey))) return { reply: 'FAILURE', result: 'bad_hash' };
  if (p.clientid !== o.merchant_id || (p.currency && p.currency !== MAD_CODE) || Number(p.amount) !== o.amount_cents / 100) {
    console.error('CMI plateforme : commande inattendue', o.id, p.clientid, p.amount, p.currency);
    return { reply: 'FAILURE', result: 'mismatch' };
  }
  if (!cmiApproved(p)) {
    await closeCoachPlan(db, o.id, 'failed', String(p.ErrMsg ?? p.mdErrorMsg ?? '').slice(0, 200) || null);
    return { reply: 'APPROVED', result: 'declined' };
  }
  const result = await settleCoachPlan(db, o.id, p.TransId || null);
  return { reply: result === 'paid' || result === 'already' ? 'ACTION=POSTAUTH' : 'APPROVED', result };
}

/** Routes publiques : page de paiement CMI et callback du CMI pour l'abonnement des coachs. */
export function platformPublicRoutes() {
  const r = new Hono<{ Bindings: Env }>();

  r.get('/cmi/plateforme/payer/:oid', async (c) => {
    const oid = c.req.param('oid');
    const notice = (t: string, x: string) => c.html(renderNotice(t, x), 400);
    if (!cmiConfigured(c.env)) return notice('Paiement indisponible', "Le paiement par carte CMI n'est pas activé sur Coach212.");
    if (c.req.query('t') !== (await payToken(c.env, oid))) return notice('Lien invalide', "Recommence le paiement depuis l'app Coach212.");
    const db = c.env.DB;
    const o = await db.prepare(`SELECT o.*, u.name, u.email FROM coach_plan_orders o JOIN users u ON u.id=o.coach_id WHERE o.id=? AND o.provider='cmi'`).bind(oid).first<any>();
    if (!o || o.status !== 'open' || !o.store_key_enc) return notice('Lien expiré', "Ce paiement est déjà terminé. Recommence depuis l'app si besoin.");
    if (Date.now() - Date.parse(`${o.created_at.replace(' ', 'T')}Z`) > ORDER_TTL_MS) {
      await closeCoachPlan(db, oid, 'expired');
      return notice('Lien expiré', "Ce lien de paiement a expiré. Recommence depuis l'app Coach212.");
    }
    let storeKey: string;
    try {
      storeKey = await decryptSecret(o.store_key_enc, c.env.CMI_ENCRYPTION_KEY!, PLATFORM_AAD);
    } catch {
      return notice('Paiement indisponible', 'Le contrat CMI de Coach212 est à renseigner à nouveau.');
    }
    const planName = o.plan === 'ia' ? 'Coach IA' : `Coach212 ${o.plan === 'pro' ? 'Pro' : 'Solo'}`;
    const what = `Abonnement ${planName} · ${o.months === 1 ? '1 mois' : `${o.months} mois`}${o.mode === 'test' ? ' (test, aucun débit réel)' : ''}`;
    const base = origin(c);
    const fields = cmiFields({
      merchantId: o.merchant_id, oid, amountCents: o.amount_cents, base, shopUrl: c.env.APP_URL || base,
      name: o.name, email: o.email, rnd: crypto.randomUUID().replace(/-/g, '').slice(0, 20), description: `Coach212 · ${what}`,
    });
    fields.okUrl = `${base}/cmi/retour?etat=ok&pour=${o.plan === 'ia' ? 'ia' : 'abonnement'}`;
    fields.failUrl = `${base}/cmi/retour?etat=echec&pour=${o.plan === 'ia' ? 'ia' : 'abonnement'}`;
    fields.callbackUrl = `${base}/cmi/plateforme/callback`;
    fields.HASH = await cmiHash(fields, storeKey);
    c.header('Cache-Control', 'no-store');
    return c.html(renderCmiRedirect(CMI_GATEWAYS[o.mode as CmiMode] ?? CMI_GATEWAYS.test, fields, `${what} · ${formatMoney(o.amount_cents, o.currency)}`));
  });

  r.post('/cmi/plateforme/callback', async (c) => {
    const { reply, result } = await handlePlatformCmiCallback(c.env, await formParams(c));
    if (result !== 'paid' && result !== 'already') console.log('CMI plateforme callback', result);
    return c.text(reply);
  });

  return r;
}

// ---------- Routes connectées ----------

export function platformRoutes(isAdmin: (c: any, uid: string) => Promise<boolean>) {
  const r = new Hono<{ Bindings: Env; Variables: { user: Claims } }>();
  const fail = (c: any, e: unknown) => {
    if (e instanceof StripeError) return c.json({ error: e.message }, e.status);
    throw e;
  };
  const adminOnly = async (c: any, next: () => Promise<void>) => {
    if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
    await next();
  };
  r.use('/admin/platform', adminOnly);
  r.use('/admin/platform/*', adminOnly);

  // ----- Client : abonnement Coach IA (essai gratuit puis carte) -----
  r.get('/me/ai-plan', async (c) => {
    const me = c.get('user');
    const state = await aiPlanFor(c.env.DB, me.sub, () => isAdmin(c, me.sub));
    if (!state) return c.json({ error: 'Réservé aux clients' }, 403);
    const settings = await readSettings(c.env.DB);
    const providers = planProviders(c.env, settings, await isAdmin(c, me.sub));
    return c.json({ ...state, prices: aiPrices(settings), currency: 'MAD', months: AI_MONTHS, cmi: providers.cmi, stripe: providers.stripe });
  });

  r.post('/me/ai-plan/checkout', async (c) => {
    const me = c.get('user');
    if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
    const db = c.env.DB;
    const b = await c.req.json<any>().catch(() => ({}));
    const months = Number(b.months ?? 1);
    if (!(AI_MONTHS as readonly number[]).includes(months)) return c.json({ error: 'Durée invalide' }, 400);
    const settings = await readSettings(db);
    const providers = planProviders(c.env, settings, await isAdmin(c, me.sub));
    const provider = b.provider === 'stripe' ? 'stripe' : b.provider === 'cmi' ? 'cmi' : providers.cmi ? 'cmi' : 'stripe';
    if (!providers[provider]) return c.json({ error: "Le paiement par carte arrive bientôt. Écris-nous sur WhatsApp pour t'abonner." }, 409);
    const amountCents = aiAmountCents(settings, months);
    const label = `Abonnement Coach IA · ${months === 1 ? '1 mois' : `${months} mois`}`;
    if (provider === 'cmi') {
      const cmi = platformCmi(settings);
      const oid = newOid();
      await db.prepare(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents,mode,merchant_id,store_key_enc) VALUES (?,'cmi',?,'ia',?,?,?,?,?)`)
        .bind(oid, me.sub, months, amountCents, cmiStatus(cmi) === 'live' ? 'live' : 'test', cmi.cmi_client_id, cmi.cmi_store_key_enc).run();
      return c.json({ provider, id: oid, amount: amountCents / 100, url: `${origin(c)}/cmi/plateforme/payer/${oid}?t=${await payToken(c.env, oid)}` });
    }
    const u = await db.prepare('SELECT email FROM users WHERE id=?').bind(me.sub).first<any>();
    const metadata = { coach212_purpose: 'coach_plan', coach212_coach: me.sub, coach212_plan: 'ia', coach212_months: String(months) };
    try {
      const session = await stripeApi(c.env, 'POST', '/checkout/sessions', {
        mode: 'payment',
        locale: 'fr',
        client_reference_id: me.sub,
        customer_email: u?.email || undefined,
        success_url: `${origin(c)}/stripe/retour?pour=ia&etat=ok`,
        cancel_url: `${origin(c)}/stripe/retour?pour=ia&etat=annule`,
        line_items: [{ quantity: 1, price_data: { currency: 'mad', unit_amount: amountCents, product_data: { name: label } } }],
        metadata,
        payment_intent_data: { description: label, metadata },
      });
      await db.prepare(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents) VALUES (?,'stripe',?,'ia',?,?)`)
        .bind(session.id, me.sub, months, amountCents).run();
      return c.json({ provider, id: session.id, amount: amountCents / 100, url: session.url });
    } catch (e) {
      return fail(c, e);
    }
  });

  // ----- Coach : payer son abonnement Coach212 par carte -----
  r.get('/coach/plan/pay', async (c) => {
    const me = c.get('user');
    if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
    const settings = await readSettings(c.env.DB);
    const providers = planProviders(c.env, settings, await isAdmin(c, me.sub));
    const { results } = await c.env.DB.prepare("SELECT id, provider, plan, months, amount_cents, currency, paid_until, completed_at FROM coach_plan_orders WHERE coach_id=? AND status='paid' ORDER BY completed_at DESC LIMIT 10")
      .bind(me.sub).all<any>();
    return c.json({
      ...providers,
      plans: PAID_PLANS.map((id) => ({ id, price: priceOf(settings, id) })),
      months: PLAN_MONTHS,
      currency: 'MAD',
      history: results.map((o) => ({ id: o.id, provider: o.provider, plan: o.plan, months: o.months, amount: o.amount_cents / 100, currency: o.currency, paidUntil: o.paid_until, paidAt: o.completed_at })),
    });
  });

  r.post('/coach/plan/checkout', async (c) => {
    const me = c.get('user');
    if (me.role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
    const db = c.env.DB;
    const b = await c.req.json<any>().catch(() => ({}));
    const plan = String(b.plan ?? '');
    const months = Number(b.months ?? 1);
    if (!(PAID_PLANS as readonly string[]).includes(plan) || !(PLAN_MONTHS as readonly number[]).includes(months)) return c.json({ error: 'Formule ou durée invalide' }, 400);
    const settings = await readSettings(db);
    const providers = planProviders(c.env, settings, await isAdmin(c, me.sub));
    const provider = b.provider === 'stripe' ? 'stripe' : b.provider === 'cmi' ? 'cmi' : providers.cmi ? 'cmi' : 'stripe';
    if (!providers[provider]) return c.json({ error: "Le paiement par carte de l'abonnement n'est pas encore ouvert. Contacte Coach212." }, 409);
    const amountCents = Math.round(priceOf(settings, plan) * months * 100);
    const label = `Abonnement Coach212 ${plan === 'pro' ? 'Pro' : 'Solo'} · ${months === 1 ? '1 mois' : `${months} mois`}`;
    if (provider === 'cmi') {
      const cmi = platformCmi(settings);
      const oid = newOid();
      await db.prepare(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents,mode,merchant_id,store_key_enc) VALUES (?,'cmi',?,?,?,?,?,?,?)`)
        .bind(oid, me.sub, plan, months, amountCents, cmiStatus(cmi) === 'live' ? 'live' : 'test', cmi.cmi_client_id, cmi.cmi_store_key_enc).run();
      return c.json({ provider, id: oid, amount: amountCents / 100, url: `${origin(c)}/cmi/plateforme/payer/${oid}?t=${await payToken(c.env, oid)}` });
    }
    const u = await db.prepare('SELECT email FROM users WHERE id=?').bind(me.sub).first<any>();
    const metadata = { coach212_purpose: 'coach_plan', coach212_coach: me.sub, coach212_plan: plan, coach212_months: String(months) };
    try {
      const session = await stripeApi(c.env, 'POST', '/checkout/sessions', {
        mode: 'payment',
        locale: 'fr',
        client_reference_id: me.sub,
        customer_email: u?.email || undefined,
        success_url: `${origin(c)}/stripe/retour?pour=abonnement&etat=ok`,
        cancel_url: `${origin(c)}/stripe/retour?pour=abonnement&etat=annule`,
        line_items: [{ quantity: 1, price_data: { currency: 'mad', unit_amount: amountCents, product_data: { name: label } } }],
        metadata,
        payment_intent_data: { description: label, metadata },
      });
      await db.prepare(`INSERT INTO coach_plan_orders (id,provider,coach_id,plan,months,amount_cents) VALUES (?,'stripe',?,?,?,?)`)
        .bind(session.id, me.sub, plan, months, amountCents).run();
      return c.json({ provider, id: session.id, amount: amountCents / 100, url: session.url });
    } catch (e) {
      return fail(c, e);
    }
  });

  // ----- Propriétaire : réglages de la plateforme -----
  const overview = async (c: any) => {
    const db: Db = c.env.DB;
    const settings = await readSettings(db);
    const cmi = platformCmi(settings);
    const { results: coaches } = await db.prepare("SELECT co.* FROM coaches co JOIN users u ON u.id=co.user_id WHERE u.role='coach' AND u.deleted_at IS NULL").all<any>();
    const month = new Date().toISOString().slice(0, 7);
    const sum = async (sql: string, ...args: unknown[]) => Number((await db.prepare(sql).bind(...args).first<any>())?.n ?? 0);
    const { results: recent } = await db.prepare(`SELECT o.*, u.name, co.brand_name FROM coach_plan_orders o JOIN users u ON u.id=o.coach_id LEFT JOIN coaches co ON co.user_id=o.coach_id
      WHERE o.status='paid' ORDER BY o.completed_at DESC LIMIT 20`).all<any>();
    const base = origin(c);
    return {
      feePercent: await platformFeePercent(c.env),
      prices: { solo: priceOf(settings, 'solo'), pro: priceOf(settings, 'pro') },
      currency: 'MAD',
      appUrl: c.env.APP_URL ?? null,
      stripe: {
        configured: stripeConfigured(c.env),
        mode: stripeMode(c.env),
        webhookConfigured: !!c.env.STRIPE_WEBHOOK_SECRET?.trim(),
        webhookSecrets: String(c.env.STRIPE_WEBHOOK_SECRET ?? '').split(',').filter((x) => x.trim()).length,
        webhookUrl: `${base}/stripe/webhook`,
        coachesReady: coaches.filter((r) => acceptsCards(c.env, r)).length,
        coachesLinked: coaches.filter((r) => r.stripe_account_id).length,
      },
      cmi: {
        configured: cmiConfigured(c.env),
        status: cmiStatus(cmi),
        clientId: cmi.cmi_client_id,
        callbackUrl: `${base}/cmi/plateforme/callback`,
        coachesLive: coaches.filter((r) => cmiStatus(r) === 'live').length,
        coachesTest: coaches.filter((r) => cmiStatus(r) === 'test').length,
      },
      payments: {
        // Paiements de test (CMI en mode test, clé Stripe de test) exclus des totaux.
        monthCents: await sum(`SELECT COALESCE(SUM(amount_cents),0) AS n FROM coach_plan_orders WHERE ${REAL_PAID} AND substr(completed_at,1,7)=?`, month),
        totalCents: await sum(`SELECT COALESCE(SUM(amount_cents),0) AS n FROM coach_plan_orders WHERE ${REAL_PAID}`),
        commissionMonthCents: await sum("SELECT COALESCE(SUM(fee_cents),0) AS n FROM stripe_checkouts WHERE status='paid' AND substr(completed_at,1,7)=?", month),
        commissionTotalCents: await sum("SELECT COALESCE(SUM(fee_cents),0) AS n FROM stripe_checkouts WHERE status='paid'"),
        recent: recent.map((o) => ({
          id: o.id, coachId: o.coach_id, coachName: o.brand_name || o.name, provider: o.provider, plan: o.plan, months: o.months,
          amount: o.amount_cents / 100, currency: o.currency, paidAt: o.completed_at, paidUntil: o.paid_until, test: o.mode === 'test' || o.id.startsWith('cs_test_'),
        })),
      },
    };
  };

  r.get('/admin/platform', async (c) => c.json(await overview(c)));

  // Prix des formules Solo et Pro (MAD par mois).
  r.put('/admin/platform', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const values: Record<string, string> = {};
    for (const plan of PAID_PLANS) {
      if (b.prices?.[plan] === undefined) continue;
      const p = parsePrice(b.prices[plan]);
      if (p == null) return c.json({ error: 'Prix entre 10 et 100 000 MAD par mois' }, 400);
      values[`price_${plan}`] = String(p);
    }
    if (Object.keys(values).length) await writeSettings(c.env.DB, values);
    return c.json(await overview(c));
  });

  // Contrat CMI de la plateforme (encaisse l'abonnement des coachs). Clé chiffrée, jamais renvoyée.
  r.put('/admin/platform/cmi', async (c) => {
    if (!cmiConfigured(c.env)) return c.json({ error: "Ajoute d'abord le secret CMI_ENCRYPTION_KEY dans Cloudflare." }, 503);
    const settings = await readSettings(c.env.DB);
    const b = await c.req.json<any>().catch(() => ({}));
    const clientId = String(b.clientId ?? '').replace(/\s/g, '');
    const storeKey = String(b.storeKey ?? '').trim();
    const mode = b.mode === 'live' ? 'live' : 'test';
    if (!/^[A-Za-z0-9]{4,32}$/.test(clientId)) return c.json({ error: 'Identifiant marchand (Client ID) invalide : chiffres et lettres, tel que donné par le CMI.' }, 400);
    if (storeKey && (storeKey.length < 6 || storeKey.length > 128 || /[\s|\\]/.test(storeKey))) return c.json({ error: 'Clé de hachage invalide : recopie-la exactement, sans espace.' }, 400);
    const same = settings.cmi_client_id === clientId && !!settings.cmi_store_key_enc;
    if (!storeKey && !same) return c.json({ error: 'Renseigne la clé de hachage (store key) donnée par le CMI.' }, 400);
    await writeSettings(c.env.DB, {
      cmi_client_id: clientId,
      cmi_store_key_enc: storeKey ? await encryptSecret(storeKey, c.env.CMI_ENCRYPTION_KEY!, PLATFORM_AAD) : settings.cmi_store_key_enc,
      cmi_mode: mode,
    });
    return c.json(await overview(c));
  });

  r.delete('/admin/platform/cmi', async (c) => {
    await writeSettings(c.env.DB, { cmi_client_id: null, cmi_store_key_enc: null, cmi_mode: null });
    await c.env.DB.prepare("UPDATE coach_plan_orders SET status='expired', store_key_enc=NULL, completed_at=datetime('now') WHERE provider='cmi' AND status='open'").run();
    return c.json(await overview(c));
  });

  // Vérifie la clé Stripe : compte plateforme, pays, paiements et virements actifs.
  r.post('/admin/platform/stripe/check', async (c) => {
    try {
      const a = await stripeApi(c.env, 'GET', '/account');
      const bank = a.external_accounts?.data?.find((x: any) => x.object === 'bank_account');
      return c.json({
        id: a.id, country: a.country, name: a.business_profile?.name || a.settings?.dashboard?.display_name || a.email || null,
        chargesEnabled: !!a.charges_enabled, payoutsEnabled: !!a.payouts_enabled, defaultCurrency: a.default_currency ?? null,
        bank: bank ? { bankName: bank.bank_name ?? null, last4: bank.last4 ?? null, currency: bank.currency ?? null } : null,
      });
    } catch (e) {
      return fail(c, e);
    }
  });

  return r;
}
