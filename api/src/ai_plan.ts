// Abonnement Coach IA des clients : 7 jours d'essai gratuit (plus les jours offerts par le parrainage),
// puis paiement par carte (CMI de la plateforme ou Stripe) d'un mois ou d'un an.
// Les commandes réutilisent coach_plan_orders avec plan='ia' (coach_id = le client qui paie) :
// même page CMI, même callback et même webhook Stripe que l'abonnement des coachs.
import { formatMoney, frDay } from './billing';

type Db = D1Database;

export const AI_TRIAL_DAYS = 7;
/** Prix par défaut en dirhams (le propriétaire peut les changer : platform_settings price_ia / price_ia_year). */
export const AI_PRICE_MONTH = 79;
export const AI_PRICE_YEAR = 699;
export const AI_MONTHS = [1, 12] as const;

const day = (d: Date) => d.toISOString().slice(0, 10);
export function addDaysIso(iso: string, n: number) {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return day(d);
}
function addMonthsIso(iso: string, n: number) {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCMonth(d.getUTCMonth() + n);
  return day(d);
}

export function aiPrices(settings: Record<string, string>) {
  const n = (k: string, def: number) => {
    const v = Number(settings[k]);
    return Number.isFinite(v) && v > 0 ? v : def;
  };
  return { month: n('price_ia', AI_PRICE_MONTH), year: n('price_ia_year', AI_PRICE_YEAR) };
}

export function aiAmountCents(settings: Record<string, string>, months: number) {
  const p = aiPrices(settings);
  return Math.round((months === 12 ? p.year : p.month * months) * 100);
}

export interface AiPlanRow {
  created_at?: string | null;
  ai_trial_start?: string | null;
  ai_paid_until?: string | null;
  bonus_days?: number | null;
  coach_id?: string | null;
}

/** État de l'accès au Coach IA à la date `today` (AAAA-MM-JJ). */
export function aiPlanState(u: AiPlanRow, today: string) {
  const start = (u.ai_trial_start || u.created_at || today).slice(0, 10);
  // Dernier jour d'essai inclus : 7 jours = du jour 1 au jour 7.
  const trialUntil = addDaysIso(start, AI_TRIAL_DAYS - 1 + Math.max(0, Number(u.bonus_days ?? 0)));
  const paidUntil = u.ai_paid_until || null;
  const accessUntil = paidUntil && paidUntil > trialUntil ? paidUntil : trialUntil;
  const daysLeft = Math.max(0, Math.round((Date.parse(accessUntil) - Date.parse(today)) / 86400000) + 1);
  // Client suivi par un coach humain (ancien modèle) : pas concerné.
  const coached = !!u.coach_id;
  return {
    trialUntil,
    paidUntil,
    accessUntil,
    active: coached || accessUntil >= today,
    paid: !!paidUntil && paidUntil >= today,
    daysLeft: coached ? null : daysLeft,
  };
}

/** État affiché au propriétaire de Coach212 : accès illimité, jamais d'essai ni de bandeau « S'abonner ». */
export function ownerAiPlan(today: string) {
  return { trialUntil: today, paidUntil: null, accessUntil: today, active: true, paid: true, daysLeft: null, owner: true };
}

/** `isOwner` : le compte est-il le propriétaire de Coach212 (is_admin ou ADMIN_EMAILS) ? Il n'a jamais d'essai. */
export async function aiPlanFor(db: Db, userId: string, isOwner?: () => Promise<boolean>, today = day(new Date())) {
  const u = await db.prepare('SELECT created_at, ai_trial_start, ai_paid_until, bonus_days, coach_id, role FROM users WHERE id=?').bind(userId).first<any>();
  if (!u || u.role !== 'client') return null;
  if (isOwner && (await isOwner())) return ownerAiPlan(today);
  return aiPlanState(u, today);
}

/** Le client peut-il utiliser le Coach IA (chat, analyse des photos, analyse de la semaine) ? Le propriétaire : toujours. */
export async function aiAccess(db: Db, userId: string, isOwner?: () => Promise<boolean>) {
  const s = await aiPlanFor(db, userId);
  if (s == null || s.active) return true;
  return !!isOwner && (await isOwner());
}

/** Nouvelle échéance après un paiement de `months` mois : à la suite de l'accès en cours, sinon à partir d'aujourd'hui. */
export function extendAiPlan(u: AiPlanRow, months: number, today: string) {
  const s = aiPlanState(u, today);
  const from = s.accessUntil >= today ? addDaysIso(s.accessUntil, 1) : today;
  return addDaysIso(addMonthsIso(from, months), -1);
}

/** Paiement confirmé d'une commande plan='ia' (une seule fois). */
export async function settleAiPlan(db: Db, o: any, ref: string | null) {
  const u = await db.prepare('SELECT created_at, ai_trial_start, ai_paid_until, bonus_days, coach_id FROM users WHERE id=?').bind(o.coach_id).first<any>();
  if (!u) return 'unknown';
  const until = extendAiPlan({ ...u, coach_id: null }, o.months, day(new Date()));
  const res = await db.prepare("UPDATE coach_plan_orders SET status='paid', provider_ref=?, paid_until=?, store_key_enc=NULL, completed_at=datetime('now') WHERE id=? AND status<>'paid'")
    .bind(ref, until, o.id).run();
  if (!res.meta.changes) return 'already';
  await db.batch([
    db.prepare('UPDATE users SET ai_paid_until=? WHERE id=?').bind(until, o.coach_id),
    db.prepare("INSERT INTO notices (user_id, kind, body) VALUES (?, 'ai_plan_payment', ?)").bind(o.coach_id,
      `✅ Paiement reçu (${formatMoney(o.amount_cents, o.currency)}). Ton Coach IA est actif jusqu'au ${frDay(until)}. Merci !`),
  ]);
  return 'paid';
}
