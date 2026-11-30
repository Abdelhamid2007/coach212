// Abonnements des clients : formules du coach, échéances, paiements, relances et accès suspendu.
//
// Le coach marque lui-même les paiements reçus (virement, espèces…), le client peut déclarer
// « j'ai payé » pour que le coach confirme, ou payer par carte si son coach a relié Stripe
// (stripe.ts). Tout paiement passe par `applyPayment`, que le webhook Stripe appelle aussi
// (provider 'stripe', provider_ref = session Checkout), comme le callback CMI (provider 'cmi', provider_ref = oid).
import { Hono } from 'hono';
import type { Claims } from './crypto';
import { cardProvider } from './cmi';

type Db = D1Database;
type BillingEnv = { DB: Db; JWT_SECRET: string; STRIPE_SECRET_KEY?: string; CMI_ENCRYPTION_KEY?: string };
type AvatarFn = (c: any, key: string | null | undefined) => Promise<string | null>;

// ---------- Règles (fonctions pures, testées) ----------

export type SubState = 'none' | 'active' | 'due_soon' | 'grace' | 'overdue' | 'suspended';

export interface SubLike {
  status: 'active' | 'suspended';
  paid_until: string;
}

export interface BillingRules {
  graceDays: number;
  autoSuspend: boolean;
  remindersEnabled: boolean;
}

export const DEFAULT_RULES: BillingRules = { graceDays: 3, autoSuspend: true, remindersEnabled: true };
/** Nombre de jours avant l'échéance où le client est prévenu. */
export const DUE_SOON_DAYS = 3;
export const METHODS = ['virement', 'especes', 'cmi', 'stripe', 'cheque', 'autre'] as const;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function toDate(iso: string) {
  return new Date(`${iso}T00:00:00Z`);
}
export function isoDay(d: Date) {
  return d.toISOString().slice(0, 10);
}
export function addDays(iso: string, n: number) {
  const d = toDate(iso);
  d.setUTCDate(d.getUTCDate() + n);
  return isoDay(d);
}
/** Ajoute des mois en restant sur le dernier jour du mois si besoin (31 janv. + 1 mois = 28 févr.). */
export function addMonths(iso: string, n: number) {
  const d = toDate(iso);
  const day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + n);
  const last = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
  d.setUTCDate(Math.min(day, last));
  return isoDay(d);
}
export function daysBetween(from: string, to: string) {
  return Math.round((toDate(to).getTime() - toDate(from).getTime()) / 86400000);
}
/** Date du jour au Maroc (UTC+1). */
export function todayMorocco(now = Date.now()) {
  return isoDay(new Date(now + 3600 * 1000));
}

/** État de l'abonnement d'un client à une date donnée. */
export function subscriptionState(sub: SubLike | null | undefined, today: string, rules: BillingRules = DEFAULT_RULES) {
  if (!sub) return { state: 'none' as SubState, daysLeft: null as number | null, suspended: false };
  const daysLeft = daysBetween(today, sub.paid_until); // 0 = dernier jour payé, -1 = 1er jour impayé
  let state: SubState;
  if (sub.status === 'suspended') state = 'suspended';
  else if (daysLeft > DUE_SOON_DAYS) state = 'active';
  else if (daysLeft >= 0) state = 'due_soon';
  else if (-daysLeft <= rules.graceDays) state = 'grace';
  else state = 'overdue';
  const suspended = state === 'suspended' || (state === 'overdue' && rules.autoSuspend);
  return { state, daysLeft, suspended };
}

/**
 * Période couverte par un nouveau paiement : elle suit la précédente sans trou,
 * sauf si l'accès était coupé (le client ne paie pas les jours sans accès).
 */
export function nextPeriod(sub: SubLike, months: number, today: string, rules: BillingRules = DEFAULT_RULES) {
  const { suspended } = subscriptionState(sub, today, rules);
  const start = suspended ? today : addDays(sub.paid_until, 1);
  const end = addDays(addMonths(start, months), -1);
  return { start, end };
}

/** Relance à envoyer (une seule par échéance et par étape), ou null. */
export function reminderFor(sub: SubLike & { reminder_key?: string | null }, today: string, rules: BillingRules = DEFAULT_RULES) {
  if (!rules.remindersEnabled || sub.status !== 'active') return null;
  const { state } = subscriptionState(sub, today, rules);
  const stage = state === 'due_soon' ? 'soon' : state === 'grace' ? 'due' : state === 'overdue' ? (rules.autoSuspend ? 'cut' : 'late') : null;
  if (!stage) return null;
  const key = `${sub.paid_until}:${stage}`;
  return sub.reminder_key === key ? null : { stage, key };
}

export function formatMoney(cents: number, currency = 'MAD') {
  const v = cents / 100;
  const s = Number.isInteger(v) ? String(v) : v.toFixed(2).replace('.', ',');
  return `${s.replace(/\B(?=(\d{3})+(?!\d))/g, ' ')} ${currency === 'MAD' ? 'DH' : currency}`;
}

export function frDay(iso: string) {
  const months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  const d = toDate(iso);
  return `${d.getUTCDate()} ${months[d.getUTCMonth()]}`;
}

/** Texte de la relance envoyée au client dans la messagerie, au nom du coach. */
export function reminderMessage(stage: string, sub: { plan_name: string; price_cents: number; currency: string; paid_until: string }, instructions: string, graceDays: number) {
  const amount = formatMoney(sub.price_cents, sub.currency);
  const end = frDay(sub.paid_until);
  const cutDay = frDay(addDays(sub.paid_until, graceDays + 1));
  const how = instructions.trim() ? `\n\nPour payer :\n${instructions.trim()}` : '';
  const after = '\n\nUne fois payé, touche « J\'ai payé » dans l\'app (Mon abonnement).';
  switch (stage) {
    case 'soon':
      return `💳 Petit rappel : ton abonnement « ${sub.plan_name} » (${amount}) se termine le ${end}.${how}${after}\n(message automatique)`;
    case 'due':
      return `💳 Ton abonnement « ${sub.plan_name} » est arrivé à échéance le ${end}. Merci de régler ${amount} avant le ${cutDay} pour garder ton accès.${how}${after}\n(message automatique)`;
    case 'cut':
      return `⛔ Ton accès est suspendu : le paiement de ${amount} pour « ${sub.plan_name} » n'a pas été reçu. Ton accès revient dès que ton paiement est confirmé.${how}${after}\n(message automatique)`;
    default:
      return `💳 Ton paiement de ${amount} pour « ${sub.plan_name} » est en retard (échéance le ${end}).${how}${after}\n(message automatique)`;
  }
}

// ---------- Accès à la base ----------

async function rulesOf(db: Db, coachId: string): Promise<BillingRules & { instructions: string }> {
  const r = await db.prepare('SELECT * FROM billing_settings WHERE coach_id=?').bind(coachId).first<any>();
  if (!r) return { ...DEFAULT_RULES, instructions: '' };
  return { graceDays: r.grace_days, autoSuspend: !!r.auto_suspend, remindersEnabled: !!r.reminders, instructions: r.instructions };
}

/** L'accès du client est-il coupé pour impayé ? (une requête, appelée à chaque appel d'un client) */
export async function isClientSuspended(db: Db, clientId: string, today = todayMorocco()) {
  const r = await db.prepare(`SELECT s.status, s.paid_until, b.grace_days, b.auto_suspend FROM subscriptions s
    JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id
    LEFT JOIN billing_settings b ON b.coach_id=s.coach_id WHERE s.client_id=?`).bind(clientId).first<any>();
  if (!r) return false;
  const rules = { ...DEFAULT_RULES, graceDays: r.grace_days ?? DEFAULT_RULES.graceDays, autoSuspend: r.auto_suspend == null ? true : !!r.auto_suspend };
  return subscriptionState(r, today, rules).suspended;
}

export interface PaymentInput {
  clientId: string;
  coachId: string;
  amountCents?: number;
  months?: number;
  method: string;
  provider?: string;
  providerRef?: string | null;
  note?: string;
  createdBy: 'coach' | 'client' | 'gateway';
  /** Paiement déclaré à confirmer : il prend cette ligne au lieu d'en créer une. */
  pendingId?: string;
  today?: string;
}

/**
 * Enregistre un paiement reçu et prolonge l'abonnement. Seul point d'entrée pour un paiement
 * confirmé : saisie du coach, confirmation d'une déclaration, ou webhook d'une passerelle.
 */
export async function applyPayment(db: Db, p: PaymentInput) {
  const sub = await db.prepare('SELECT * FROM subscriptions WHERE client_id=? AND coach_id=?').bind(p.clientId, p.coachId).first<any>();
  if (!sub) throw new Error('Aucun abonnement pour ce client');
  const today = p.today ?? todayMorocco();
  const rules = await rulesOf(db, p.coachId);
  const months = Math.max(1, Math.min(24, Math.round(p.months ?? sub.months)));
  const amount = p.amountCents ?? Math.round((sub.price_cents * months) / sub.months);
  const { start, end } = nextPeriod(sub, months, today, rules);
  const id = p.pendingId ?? crypto.randomUUID();
  const write = p.pendingId
    ? db.prepare(`UPDATE payments SET status='paid', amount_cents=?, months=?, period_start=?, period_end=?, prev_paid_until=?, method=?,
        note=CASE WHEN ?='' THEN note ELSE ? END, paid_at=datetime('now') WHERE id=? AND status='pending'`)
        .bind(amount, months, start, end, sub.paid_until, p.method, p.note ?? '', p.note ?? '', id)
    : db.prepare(`INSERT INTO payments (id,client_id,coach_id,amount_cents,currency,method,status,provider,provider_ref,months,period_start,period_end,prev_paid_until,note,created_by,paid_at)
        VALUES (?,?,?,?,?,?,'paid',?,?,?,?,?,?,?,?,datetime('now'))`)
        .bind(id, p.clientId, p.coachId, amount, sub.currency, p.method, p.provider ?? 'manual', p.providerRef ?? null, months, start, end, sub.paid_until, p.note ?? '', p.createdBy);
  await db.batch([
    write,
    db.prepare("UPDATE subscriptions SET paid_until=?, status='active', reminder_key=NULL, updated_at=datetime('now') WHERE client_id=?").bind(end, p.clientId),
  ]);
  return { id, amountCents: amount, months, periodStart: start, periodEnd: end };
}

/** Relances automatiques (tâche planifiée quotidienne) : un message dans la conversation coach-client. */
export async function sendReminders(db: Db, today = todayMorocco()) {
  const { results } = await db.prepare(`SELECT s.*, b.grace_days, b.auto_suspend, b.reminders, b.instructions FROM subscriptions s
    JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id
    LEFT JOIN billing_settings b ON b.coach_id=s.coach_id WHERE s.status='active' AND s.paid_until < ?`)
    .bind(addDays(today, DUE_SOON_DAYS + 1)).all<any>();
  let sent = 0;
  for (const s of results) {
    const rules: BillingRules = {
      graceDays: s.grace_days ?? DEFAULT_RULES.graceDays,
      autoSuspend: s.auto_suspend == null ? true : !!s.auto_suspend,
      remindersEnabled: s.reminders == null ? true : !!s.reminders,
    };
    const r = reminderFor(s, today, rules);
    if (!r) continue;
    // Pas de relance si le client a déjà déclaré un paiement en attente de confirmation.
    const pending = await db.prepare("SELECT 1 FROM payments WHERE client_id=? AND status='pending'").bind(s.client_id).first();
    if (pending) continue;
    await db.batch([
      db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(s.coach_id, s.client_id, reminderMessage(r.stage, s, s.instructions ?? '', rules.graceDays)),
      db.prepare('UPDATE subscriptions SET reminder_key=? WHERE client_id=?').bind(r.key, s.client_id),
    ]);
    sent++;
  }
  return sent;
}

// ---------- Routes ----------

const bad = (c: any, msg: string) => c.json({ error: msg }, 400);
const cents = (v: unknown) => {
  const n = Number(v);
  return Number.isFinite(n) && n >= 0 && n <= 1_000_000 ? Math.round(n * 100) : null;
};
const clampMonths = (v: unknown) => {
  const n = Math.round(Number(v));
  return Number.isFinite(n) && n >= 1 && n <= 24 ? n : null;
};

function planOut(r: any) {
  return { id: r.id, name: r.name, description: r.description, price: r.price_cents / 100, currency: r.currency, months: r.months, active: !!r.active };
}

function subOut(s: any, today: string, rules: BillingRules) {
  if (!s) return null;
  return {
    planId: s.plan_id, planName: s.plan_name, price: s.price_cents / 100, currency: s.currency, months: s.months,
    status: s.status, startDate: s.start_date, paidUntil: s.paid_until, ...subscriptionState(s, today, rules),
  };
}

function paymentOut(p: any) {
  return {
    id: p.id, amount: p.amount_cents / 100, currency: p.currency, method: p.method, status: p.status, provider: p.provider,
    reference: p.provider_ref, months: p.months, periodStart: p.period_start, periodEnd: p.period_end, note: p.note,
    createdBy: p.created_by, paidAt: p.paid_at, createdAt: p.created_at,
  };
}

export function billingRoutes(avatarUrl: AvatarFn) {
  const r = new Hono<{ Bindings: BillingEnv; Variables: { user: Claims } }>();

  const coachOnly = async (c: any, next: () => Promise<void>) => {
    if (c.get('user').role !== 'coach') return c.json({ error: 'Réservé au coach' }, 403);
    await next();
  };
  r.use('/coach/billing/*', coachOnly);
  r.use('/coach/billing', coachOnly);

  const ownClient = (c: any, cid: string) =>
    c.env.DB.prepare('SELECT id,name FROM users WHERE id=? AND coach_id=?').bind(cid, c.get('user').sub).first();

  // Vue d'ensemble : réglages, formules, clients avec leur état, paiements à confirmer, totaux.
  r.get('/coach/billing', async (c) => {
    const me = c.get('user').sub;
    const db = c.env.DB;
    const today = todayMorocco();
    const rules = await rulesOf(db, me);
    const [plans, clients, pending, month] = await Promise.all([
      db.prepare('SELECT * FROM billing_plans WHERE coach_id=? AND active=1 ORDER BY price_cents').bind(me).all<any>(),
      db.prepare(`SELECT u.id, u.name, u.avatar_key, s.*,
          (SELECT phone FROM invites i WHERE i.used_by=u.id LIMIT 1) AS phone
        FROM users u LEFT JOIN subscriptions s ON s.client_id=u.id AND s.coach_id=u.coach_id
        WHERE u.coach_id=? ORDER BY u.name`).bind(me).all<any>(),
      db.prepare("SELECT * FROM payments WHERE coach_id=? AND status='pending' ORDER BY created_at").bind(me).all<any>(),
      db.prepare("SELECT COALESCE(SUM(amount_cents),0) AS n FROM payments WHERE coach_id=? AND status='paid' AND paid_at >= ?").bind(me, today.slice(0, 8) + '01').first<any>(),
    ]);
    const pendingBy = new Map<string, any[]>();
    for (const p of pending.results) pendingBy.set(p.client_id, [...(pendingBy.get(p.client_id) ?? []), paymentOut(p)]);
    const list = await Promise.all(clients.results.map(async (u) => ({
      id: u.id, name: u.name, avatarUrl: await avatarUrl(c, u.avatar_key), phone: u.phone ?? null,
      subscription: u.client_id ? subOut(u, today, rules) : null,
      pending: pendingBy.get(u.id) ?? [],
    })));
    const subs = list.map((x) => x.subscription).filter((s) => s && s.status === 'active');
    return c.json({
      today,
      settings: { instructions: rules.instructions, graceDays: rules.graceDays, remindersEnabled: rules.remindersEnabled, autoSuspend: rules.autoSuspend },
      plans: plans.results.map(planOut),
      clients: list,
      totals: {
        monthlyRevenue: Math.round(subs.reduce((n, s) => n + (s!.price / s!.months), 0) * 100) / 100,
        collectedThisMonth: (month?.n ?? 0) / 100,
        late: list.filter((x) => x.subscription && ['grace', 'overdue'].includes(x.subscription.state)).length,
        suspended: list.filter((x) => x.subscription?.suspended).length,
        pending: pending.results.length,
      },
    });
  });

  r.put('/coach/billing/settings', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const grace = Math.round(Number(b.graceDays ?? 3));
    if (!Number.isFinite(grace) || grace < 0 || grace > 30) return bad(c, 'Tolérance entre 0 et 30 jours');
    await c.env.DB.prepare(`INSERT INTO billing_settings (coach_id,instructions,grace_days,reminders,auto_suspend,updated_at) VALUES (?,?,?,?,?,datetime('now'))
      ON CONFLICT(coach_id) DO UPDATE SET instructions=excluded.instructions, grace_days=excluded.grace_days, reminders=excluded.reminders,
      auto_suspend=excluded.auto_suspend, updated_at=excluded.updated_at`)
      .bind(c.get('user').sub, String(b.instructions ?? '').slice(0, 1000), grace, b.remindersEnabled === false ? 0 : 1, b.autoSuspend === false ? 0 : 1).run();
    return c.json({ ok: true });
  });

  // Formules
  const readPlan = async (c: any) => {
    const b = await c.req.json().catch(() => ({}));
    const name = String(b.name ?? '').trim().slice(0, 80);
    const price = cents(b.price);
    const months = clampMonths(b.months ?? 1);
    if (!name || price == null || !months) return null;
    return { name, price, months, description: String(b.description ?? '').trim().slice(0, 500) };
  };

  r.post('/coach/billing/plans', async (c) => {
    const p = await readPlan(c);
    if (!p) return bad(c, 'Nom, prix ou durée invalide');
    const id = crypto.randomUUID();
    await c.env.DB.prepare('INSERT INTO billing_plans (id,coach_id,name,description,price_cents,months) VALUES (?,?,?,?,?,?)')
      .bind(id, c.get('user').sub, p.name, p.description, p.price, p.months).run();
    return c.json({ id, name: p.name, description: p.description, price: p.price / 100, currency: 'MAD', months: p.months, active: true });
  });

  r.put('/coach/billing/plans/:id', async (c) => {
    const p = await readPlan(c);
    if (!p) return bad(c, 'Nom, prix ou durée invalide');
    // Les abonnements en cours gardent leur prix : le nouveau prix vaut pour les prochains clients.
    const res = await c.env.DB.prepare('UPDATE billing_plans SET name=?, description=?, price_cents=?, months=? WHERE id=? AND coach_id=?')
      .bind(p.name, p.description, p.price, p.months, c.req.param('id'), c.get('user').sub).run();
    if (!res.meta.changes) return c.json({ error: 'Formule introuvable' }, 404);
    return c.json({ ok: true });
  });

  r.delete('/coach/billing/plans/:id', async (c) => {
    await c.env.DB.prepare('UPDATE billing_plans SET active=0 WHERE id=? AND coach_id=?').bind(c.req.param('id'), c.get('user').sub).run();
    return c.json({ ok: true });
  });

  // Abonnement d'un client : choisir la formule, ajuster l'échéance, suspendre ou réactiver.
  r.put('/coach/billing/clients/:cid', async (c) => {
    const me = c.get('user').sub;
    const cid = c.req.param('cid');
    if (!(await ownClient(c, cid))) return c.json({ error: 'Client introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    const db = c.env.DB;
    const existing = await db.prepare('SELECT * FROM subscriptions WHERE client_id=?').bind(cid).first<any>();
    let planName = existing?.plan_name, price = existing?.price_cents, months = existing?.months, planId = existing?.plan_id ?? null;
    if (b.planId) {
      const plan = await db.prepare('SELECT * FROM billing_plans WHERE id=? AND coach_id=?').bind(String(b.planId), me).first<any>();
      if (!plan) return bad(c, 'Formule introuvable');
      planId = plan.id; planName = plan.name; price = plan.price_cents; months = plan.months;
    }
    if (b.price != null) price = cents(b.price) ?? price; // prix personnalisé pour ce client
    if (!planName || price == null) return bad(c, 'Choisis une formule');
    const today = todayMorocco();
    const start = DATE_RE.test(b.startDate ?? '') ? b.startDate : existing?.start_date ?? today;
    // Nouveau client : la première période commence à la date de début, non payée tant que le coach ne l'a pas marquée.
    const paidUntil = DATE_RE.test(b.paidUntil ?? '') ? b.paidUntil : existing?.paid_until ?? addDays(start, -1);
    const status = b.status === 'suspended' ? 'suspended' : b.status === 'active' ? 'active' : existing?.status ?? 'active';
    await db.prepare(`INSERT INTO subscriptions (client_id,coach_id,plan_id,plan_name,price_cents,months,status,start_date,paid_until)
      VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(client_id) DO UPDATE SET coach_id=excluded.coach_id, plan_id=excluded.plan_id, plan_name=excluded.plan_name,
      price_cents=excluded.price_cents, months=excluded.months, status=excluded.status, start_date=excluded.start_date,
      paid_until=excluded.paid_until, reminder_key=CASE WHEN subscriptions.paid_until=excluded.paid_until THEN subscriptions.reminder_key END,
      updated_at=datetime('now')`)
      .bind(cid, me, planId, planName, price, months, status, start, paidUntil).run();
    const rules = await rulesOf(db, me);
    const s = await db.prepare('SELECT * FROM subscriptions WHERE client_id=?').bind(cid).first<any>();
    return c.json(subOut(s, today, rules));
  });

  // Sans abonnement, le client garde un accès libre (client offert, ami, test…).
  r.delete('/coach/billing/clients/:cid', async (c) => {
    await c.env.DB.prepare('DELETE FROM subscriptions WHERE client_id=? AND coach_id=?').bind(c.req.param('cid'), c.get('user').sub).run();
    return c.json({ ok: true });
  });

  r.get('/coach/billing/clients/:cid/payments', async (c) => {
    const { results } = await c.env.DB.prepare('SELECT * FROM payments WHERE client_id=? AND coach_id=? ORDER BY created_at DESC LIMIT 100')
      .bind(c.req.param('cid'), c.get('user').sub).all<any>();
    return c.json(results.map(paymentOut));
  });

  // Le coach marque un paiement reçu (virement, espèces…) : l'abonnement est prolongé.
  r.post('/coach/billing/clients/:cid/payments', async (c) => {
    const cid = c.req.param('cid');
    if (!(await ownClient(c, cid))) return c.json({ error: 'Client introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    const method = METHODS.includes(b.method) ? b.method : 'autre';
    const months = b.months == null ? undefined : clampMonths(b.months);
    if (months === null) return bad(c, 'Durée invalide');
    const amount = b.amount == null ? undefined : cents(b.amount);
    if (amount === null) return bad(c, 'Montant invalide');
    try {
      const p = await applyPayment(c.env.DB, {
        clientId: cid, coachId: c.get('user').sub, method, months, amountCents: amount,
        providerRef: b.reference ? String(b.reference).slice(0, 120) : null, note: String(b.note ?? '').slice(0, 500), createdBy: 'coach',
      });
      return c.json(p);
    } catch (e) {
      return bad(c, (e as Error).message);
    }
  });

  r.post('/coach/billing/payments/:id/confirm', async (c) => {
    const me = c.get('user').sub;
    const p = await c.env.DB.prepare("SELECT * FROM payments WHERE id=? AND coach_id=? AND status='pending'").bind(c.req.param('id'), me).first<any>();
    if (!p) return c.json({ error: 'Paiement introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    try {
      const out = await applyPayment(c.env.DB, {
        clientId: p.client_id, coachId: me, method: p.method, pendingId: p.id, createdBy: 'coach',
        months: b.months == null ? p.months : clampMonths(b.months) ?? p.months,
        amountCents: b.amount == null ? p.amount_cents : cents(b.amount) ?? p.amount_cents,
      });
      await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)')
        .bind(me, p.client_id, `✅ Paiement reçu, merci ! Ton abonnement est prolongé jusqu'au ${frDay(out.periodEnd)}.`).run();
      return c.json(out);
    } catch (e) {
      return bad(c, (e as Error).message);
    }
  });

  r.post('/coach/billing/payments/:id/reject', async (c) => {
    const me = c.get('user').sub;
    const p = await c.env.DB.prepare("SELECT * FROM payments WHERE id=? AND coach_id=? AND status='pending'").bind(c.req.param('id'), me).first<any>();
    if (!p) return c.json({ error: 'Paiement introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    const reason = String(b.reason ?? '').trim().slice(0, 500);
    await c.env.DB.batch([
      c.env.DB.prepare("UPDATE payments SET status='rejected', note=? WHERE id=?").bind(reason || p.note, p.id),
      c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)')
        .bind(me, p.client_id, `Je n'ai pas encore reçu ton paiement de ${formatMoney(p.amount_cents, p.currency)}.${reason ? ` ${reason}` : ''} Écris-moi si besoin.`),
    ]);
    return c.json({ ok: true });
  });

  // Annuler un paiement saisi par erreur (le dernier seulement) : l'échéance revient en arrière.
  r.post('/coach/billing/payments/:id/cancel', async (c) => {
    const me = c.get('user').sub;
    const db = c.env.DB;
    const p = await db.prepare("SELECT * FROM payments WHERE id=? AND coach_id=? AND status='paid'").bind(c.req.param('id'), me).first<any>();
    if (!p) return c.json({ error: 'Paiement introuvable' }, 404);
    const sub = await db.prepare('SELECT paid_until FROM subscriptions WHERE client_id=? AND coach_id=?').bind(p.client_id, me).first<any>();
    if (!sub || sub.paid_until !== p.period_end || !p.prev_paid_until) return bad(c, 'Seul le dernier paiement peut être annulé');
    await db.batch([
      db.prepare("UPDATE payments SET status='cancelled' WHERE id=?").bind(p.id),
      db.prepare("UPDATE subscriptions SET paid_until=?, reminder_key=NULL, updated_at=datetime('now') WHERE client_id=?").bind(p.prev_paid_until, p.client_id),
    ]);
    return c.json({ ok: true, paidUntil: p.prev_paid_until });
  });

  // Relance à la main, dans la conversation (le coach peut aussi l'envoyer sur WhatsApp depuis l'app).
  r.post('/coach/billing/clients/:cid/remind', async (c) => {
    const me = c.get('user').sub;
    const cid = c.req.param('cid');
    const s = await c.env.DB.prepare('SELECT * FROM subscriptions WHERE client_id=? AND coach_id=?').bind(cid, me).first<any>();
    if (!s || !(await ownClient(c, cid))) return c.json({ error: 'Aucun abonnement pour ce client' }, 404);
    const rules = await rulesOf(c.env.DB, me);
    const { state } = subscriptionState(s, todayMorocco(), rules);
    const stage = state === 'overdue' ? (rules.autoSuspend ? 'cut' : 'late') : state === 'grace' ? 'due' : 'soon';
    const body = reminderMessage(stage, s, rules.instructions, rules.graceDays).replace('\n(message automatique)', '');
    await c.env.DB.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(me, cid, body).run();
    return c.json({ ok: true, message: body });
  });

  // ----- Côté client -----
  r.get('/me/subscription', async (c) => {
    const me = c.get('user');
    if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
    const db = c.env.DB;
    const s = await db.prepare(`SELECT s.* FROM subscriptions s JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id WHERE s.client_id=?`).bind(me.sub).first<any>();
    if (!s) return c.json({ subscription: null });
    const rules = await rulesOf(db, s.coach_id);
    const pending = await db.prepare("SELECT * FROM payments WHERE client_id=? AND status='pending' ORDER BY created_at DESC LIMIT 1").bind(me.sub).first<any>();
    const { results: history } = await db.prepare("SELECT * FROM payments WHERE client_id=? AND status='paid' ORDER BY paid_at DESC LIMIT 12").bind(me.sub).all<any>();
    // Paiement par carte : CMI en production (cmi.ts) ou compte Stripe du coach validé (stripe.ts).
    const co = await db.prepare('SELECT stripe_account_id, stripe_charges_enabled, cmi_client_id, cmi_store_key_enc, cmi_mode FROM coaches WHERE user_id=?').bind(s.coach_id).first<any>();
    const onlineProvider = cardProvider(c.env, co, s.currency);
    const onlinePayment = !!onlineProvider;
    return c.json({
      subscription: subOut(s, todayMorocco(), rules),
      graceDays: rules.graceDays,
      instructions: rules.instructions,
      // Le lien de paiement est créé à la demande (POST /me/subscription/checkout) quand onlinePayment est vrai.
      checkoutUrl: null,
      onlinePayment,
      onlineProvider,
      pending: pending ? paymentOut(pending) : null,
      history: history.map(paymentOut),
    });
  });

  // Le client déclare avoir payé (virement, espèces) : le coach confirme ensuite.
  r.post('/me/subscription/declare', async (c) => {
    const me = c.get('user');
    if (me.role !== 'client') return c.json({ error: 'Réservé aux clients' }, 403);
    const db = c.env.DB;
    const s = await db.prepare(`SELECT s.* FROM subscriptions s JOIN users u ON u.id=s.client_id AND u.coach_id=s.coach_id WHERE s.client_id=?`).bind(me.sub).first<any>();
    if (!s) return bad(c, 'Aucun abonnement');
    const already = await db.prepare("SELECT 1 FROM payments WHERE client_id=? AND status='pending'").bind(me.sub).first();
    if (already) return c.json({ error: 'Ton paiement est déjà en attente de confirmation' }, 409);
    const b = await c.req.json<any>().catch(() => ({}));
    const method = ['virement', 'especes', 'cheque', 'autre'].includes(b.method) ? b.method : 'virement';
    const ref = String(b.reference ?? '').trim().slice(0, 120);
    const note = String(b.note ?? '').trim().slice(0, 500);
    const id = crypto.randomUUID();
    const labels: Record<string, string> = { virement: 'virement', especes: 'espèces', cheque: 'chèque', autre: 'autre moyen' };
    const body = `💳 J'ai payé ${formatMoney(s.price_cents, s.currency)} (${labels[method]})${ref ? `, référence ${ref}` : ''}.${note ? `\n« ${note} »` : ''}\nÀ confirmer dans Abonnements.\n(message automatique)`;
    await db.batch([
      db.prepare(`INSERT INTO payments (id,client_id,coach_id,amount_cents,currency,method,status,provider_ref,months,note,created_by)
        VALUES (?,?,?,?,?,?,'pending',?,?,?,'client')`).bind(id, me.sub, s.coach_id, s.price_cents, s.currency, method, ref || null, s.months, note),
      db.prepare('INSERT INTO messages (from_id,to_id,body) VALUES (?,?,?)').bind(me.sub, s.coach_id, body),
    ]);
    return c.json({ ok: true, id });
  });

  return r;
}

/** Routes qu'un client à l'accès suspendu peut encore appeler : compte, abonnement, messagerie. */
export function allowedWhileSuspended(method: string, path: string) {
  if (path === '/me' || path === '/auth/refresh' || path.startsWith('/me/subscription')) return true;
  if (path.startsWith('/messages')) return true;
  if (path.startsWith('/passkeys')) return true;
  return false;
}
