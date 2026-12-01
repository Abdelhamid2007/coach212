// Coût de l'IA par client : chaque appel au modèle est noté (jetons et coût estimé), et un
// plafond mensuel par client protège la marge de l'abonnement (79 DH / mois par défaut).

export type AiKind = 'chat' | 'photo' | 'coach';
/** Jetons d'un appel, tels que renvoyés par l'API (champ `usage`). */
export type AiTokens = { input_tokens?: number | null; output_tokens?: number | null; cache_read_input_tokens?: number | null; cache_creation_input_tokens?: number | null };

/** Prix publics en dollars par million de jetons : entrée, sortie, lecture du cache. */
export const MODEL_PRICES: Record<string, { in: number; out: number; cacheRead: number }> = {
  'claude-opus-5-5': { in: 4, out: 20, cacheRead: 0.2 },
  'claude-opus-5': { in: 5, out: 25, cacheRead: 0.5 },
  'claude-opus-4-8': { in: 5, out: 25, cacheRead: 0.5 },
  'claude-sonnet-5-5': { in: 2, out: 10, cacheRead: 0.1 },
  'claude-sonnet-5': { in: 2, out: 10, cacheRead: 0.2 },
  'claude-haiku-5-5': { in: 0.1, out: 0.5, cacheRead: 0.01 },
};
/** Modèle inconnu : on compte au prix le plus haut de la liste (prudence). */
const FALLBACK_PRICE = { in: 5, out: 25, cacheRead: 0.5 };

/** Plafond mensuel par défaut (DH de coût IA par client) et taux de change USD → MAD. */
export const DEFAULT_MONTHLY_CAP_DH = 25;
export const DEFAULT_USD_MAD = 10;

export function priceFor(model: string) {
  const id = String(model || '').replace(/-\d{8}$/, '');
  return MODEL_PRICES[id] ?? Object.entries(MODEL_PRICES).find(([k]) => id.startsWith(k))?.[1] ?? FALLBACK_PRICE;
}

/** Coût d'un appel en micro-dollars (entier, pour additionner sans erreurs d'arrondi). */
export function costMicros(model: string, t: AiTokens | undefined | null): number {
  if (!t) return 0;
  const p = priceFor(model);
  const n = (v: number | null | undefined) => Math.max(0, Number(v) || 0);
  // Écriture du cache : 1,25 × le prix d'entrée.
  return Math.round(n(t.input_tokens) * p.in + n(t.output_tokens) * p.out + n(t.cache_read_input_tokens) * p.cacheRead + n(t.cache_creation_input_tokens) * p.in * 1.25);
}

export const monthOf = (d = new Date()) => d.toISOString().slice(0, 7);

export async function recordAiUsage(db: D1Database, uid: string, kind: AiKind, model: string, t: AiTokens | undefined | null) {
  if (!t) return;
  try {
    await db.prepare(`INSERT INTO ai_usage (user_id, kind, model, input_tokens, output_tokens, cost_micros, day, created_at)
      VALUES (?,?,?,?,?,?,?,datetime('now'))`)
      .bind(uid, kind, model || '', Number(t.input_tokens) || 0, Number(t.output_tokens) || 0, costMicros(model, t), new Date().toISOString().slice(0, 10)).run();
  } catch (e) {
    // Le suivi ne doit jamais faire échouer la réponse au client.
    console.error('ai_usage', e);
  }
}

/** Coût IA du client sur le mois en cours, en micro-dollars. */
export async function monthCostMicros(db: D1Database, uid: string, month = monthOf()): Promise<number> {
  const r = await db.prepare("SELECT COALESCE(SUM(cost_micros),0) AS s FROM ai_usage WHERE user_id=? AND substr(day,1,7)=?").bind(uid, month).first<any>();
  return Number(r?.s) || 0;
}

export type AiBudget = { capDh: number; usdMad: number };

export function budgetFrom(settings: Record<string, string>): AiBudget {
  const cap = Number(settings.ai_monthly_cap_dh);
  const fx = Number(settings.usd_mad);
  return { capDh: Number.isFinite(cap) && cap > 0 ? cap : DEFAULT_MONTHLY_CAP_DH, usdMad: Number.isFinite(fx) && fx > 0 ? fx : DEFAULT_USD_MAD };
}

export const microsToDh = (micros: number, b: AiBudget) => (micros / 1e6) * b.usdMad;

/** Le client a-t-il atteint son plafond IA du mois ? (le bilan hebdomadaire n'est jamais bloqué) */
export async function overAiBudget(db: D1Database, uid: string, b: AiBudget): Promise<boolean> {
  return microsToDh(await monthCostMicros(db, uid), b) >= b.capDh;
}

export const BUDGET_MESSAGE =
  "Tu as beaucoup utilisé le Coach IA ce mois-ci : le chat et l'analyse de photo reprennent le 1er du mois. Ton plan, tes séances et ton bilan de la semaine continuent normalement.";

/** Modèles proposés au propriétaire, du plus puissant au plus léger. */
export const AI_MODEL_CHOICES = ['claude-opus-5-5', 'claude-sonnet-5-5', 'claude-haiku-5-5'] as const;
/** Modèle par défaut de chaque fonction : intermédiaire pour le chat et les photos (rapide, deux fois moins cher), le plus puissant pour le bilan hebdo. */
export const DEFAULT_KIND_MODELS: Record<AiKind, string> = { chat: 'claude-sonnet-5-5', photo: 'claude-sonnet-5-5', coach: 'claude-opus-5-5' };

/** Modèle à utiliser pour une fonction : réglage du propriétaire, sinon AI_MODEL de l'environnement pour le bilan, sinon le défaut. */
export function modelFor(settings: Record<string, string>, kind: AiKind, envModel?: string): string {
  const v = settings[`ai_model_${kind}`];
  if (v && (AI_MODEL_CHOICES as readonly string[]).includes(v)) return v;
  if (kind === 'coach' && envModel) return envModel;
  return DEFAULT_KIND_MODELS[kind];
}
