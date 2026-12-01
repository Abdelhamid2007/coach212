// Abonnement Coach212 des coachs payé par carte : enregistrement d'un paiement confirmé.
// Utilisé par le webhook Stripe (compte plateforme) et par le callback CMI de la plateforme.
import { extendPaidUntil, type CoachRow } from './coaches';
import { formatMoney, frDay } from './billing';
import { settleAiPlan } from './ai_plan';

type Db = D1Database;

const today = () => new Date().toISOString().slice(0, 10);

/**
 * Paiement accepté : le coach passe sur la formule payée, actif jusqu'à la nouvelle échéance.
 * Une seule fois par commande, même si Stripe ou le CMI rappelle.
 */
export async function settleCoachPlan(db: Db, orderId: string, ref: string | null, check?: { amountCents?: number | null }) {
  const o = await db.prepare('SELECT * FROM coach_plan_orders WHERE id=?').bind(orderId).first<any>();
  if (!o) return 'unknown';
  if (o.status === 'paid') return 'already';
  if (check?.amountCents != null && Number(check.amountCents) !== o.amount_cents) {
    console.error('Abonnement coach : montant inattendu', orderId, check.amountCents, o.amount_cents);
    return 'amount_mismatch';
  }
  // Abonnement Coach IA d'un client (même table de commandes).
  if (o.plan === 'ia') return settleAiPlan(db, o, ref);
  const row = await db.prepare('SELECT * FROM coaches WHERE user_id=?').bind(o.coach_id).first<CoachRow>();
  if (!row) return 'unknown';
  const until = extendPaidUntil(row, o.months, today());
  const res = await db.prepare("UPDATE coach_plan_orders SET status='paid', provider_ref=?, paid_until=?, store_key_enc=NULL, completed_at=datetime('now') WHERE id=? AND status<>'paid'")
    .bind(ref, until, orderId).run();
  if (!res.meta.changes) return 'already';
  await db.batch([
    db.prepare("UPDATE coaches SET plan=?, status='actif', paid_until=?, updated_at=datetime('now') WHERE user_id=?").bind(o.plan, until, o.coach_id),
    db.prepare("INSERT INTO notices (user_id, kind, body) VALUES (?, 'plan_payment', ?)").bind(o.coach_id,
      `✅ Paiement de ton abonnement Coach212 reçu (${formatMoney(o.amount_cents, o.currency)}). Formule ${o.plan === 'pro' ? 'Pro' : 'Solo'} active jusqu'au ${frDay(until)}. Merci !`),
  ]);
  return 'paid';
}

export async function closeCoachPlan(db: Db, orderId: string, status: 'failed' | 'expired', error?: string | null) {
  await db.prepare("UPDATE coach_plan_orders SET status=?, error=?, store_key_enc=NULL, completed_at=datetime('now') WHERE id=? AND status='open'")
    .bind(status, error ?? null, orderId).run();
}
