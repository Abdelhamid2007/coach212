// Multi-coachs : marque (nom, logo, couleur) et abonnement Coach212 de chaque coach.
// Fonctions pures, testées sans base de données.

export const TRIAL_DAYS = 14;
export const PLANS = new Set(['essai', 'fondateur', 'solo', 'pro']);
export const STATUSES = new Set(['essai', 'actif', 'suspendu']);

export type CoachRow = {
  user_id: string;
  brand_name: string | null;
  accent_color: string | null;
  logo_key: string | null;
  plan: string;
  status: 'essai' | 'actif' | 'suspendu';
  trial_ends_at: string | null;
  paid_until: string | null;
};

/** État réel de l'abonnement à une date donnée (YYYY-MM-DD). */
export type Access = 'essai' | 'actif' | 'essai_termine' | 'expire' | 'suspendu';

export function access(row: Pick<CoachRow, 'status' | 'trial_ends_at' | 'paid_until'>, today: string): Access {
  if (row.status === 'suspendu') return 'suspendu';
  if (row.status === 'essai') return row.trial_ends_at && row.trial_ends_at < today ? 'essai_termine' : 'essai';
  return row.paid_until && row.paid_until < today ? 'expire' : 'actif';
}

/** Le coach peut-il accueillir de nouveaux clients ? (les clients actuels gardent toujours l'accès) */
export function canGrow(a: Access) {
  return a === 'essai' || a === 'actif';
}

export function addDays(date: string, days: number) {
  const d = new Date(date + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

export function daysBetween(from: string, to: string) {
  return Math.round((Date.parse(to + 'T00:00:00Z') - Date.parse(from + 'T00:00:00Z')) / 86400000);
}

/** Couleur « #RRGGBB » en majuscules, ou null si invalide. */
export function normalizeColor(v: unknown): string | null {
  if (typeof v !== 'string') return null;
  const m = v.trim().match(/^#?([0-9a-fA-F]{6})$/);
  return m ? '#' + m[1].toUpperCase() : null;
}

export function cleanBrandName(v: unknown): string | null {
  if (typeof v !== 'string') return null;
  const s = v.replace(/\s+/g, ' ').trim().slice(0, 60);
  return s || null;
}

export function subscriptionJson(row: CoachRow, today: string) {
  const a = access(row, today);
  const end = row.status === 'essai' ? row.trial_ends_at : row.paid_until;
  return {
    plan: row.plan,
    status: row.status,
    access: a,
    canInvite: canGrow(a),
    trialEndsAt: row.trial_ends_at,
    paidUntil: row.paid_until,
    daysLeft: end ? Math.max(0, daysBetween(today, end)) : null,
  };
}

/** Prix mensuels indicatifs en dirhams (à ajuster ; aucun paiement réel pour l'instant). */
export const PLAN_PRICES: Record<string, number> = { essai: 0, fondateur: 0, solo: 299, pro: 599 };

/** Revenu mensuel estimé : abonnements actifs et non expirés uniquement. */
export function monthlyRevenue(rows: Pick<CoachRow, 'plan' | 'status' | 'trial_ends_at' | 'paid_until'>[], today: string) {
  return rows.reduce((sum, r) => sum + (access(r, today) === 'actif' ? PLAN_PRICES[r.plan] ?? 0 : 0), 0);
}
