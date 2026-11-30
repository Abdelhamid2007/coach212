// Coach IA côté base de données : lecture des données du client, appel à l'IA, écriture du plan
// et de l'historique. Les règles (garde-fous, résumé) sont dans ai_coach.ts.
import {
  AiCoachError,
  applyGuardrails,
  buildClientSummary,
  claudeClient,
  DEFAULT_MODEL,
  effectiveTargets,
  recentIllness,
  sameTargets,
  SYSTEM_PROMPT,
  WEEK_DAYS,
  weeklyChangePct,
  weightSeries,
  type ClaudeFn,
  type ClientRecords,
  type MacroTargets,
} from './ai_coach';
import { isClientSuspended } from './billing';

type Db = D1Database;
export interface AiEnv {
  DB: Db;
  /** Clé de l'API Anthropic (secret du Worker). Sans elle, le coach IA reste en attente. */
  ANTHROPIC_API_KEY?: string;
  /** Modèle Claude utilisé (claude-opus-5-5 par défaut). */
  AI_MODEL?: string;
}

export type Trigger = 'cron' | 'manual';
export interface AdjustmentRow {
  id: number;
  user_id: string;
  created_at: string;
  trigger: string;
  status: string;
  before_targets: string | null;
  after_targets: string | null;
  reason: string;
  message: string | null;
  guards: string | null;
  model: string | null;
}

export function adjustmentJson(r: AdjustmentRow) {
  const parse = (s: string | null) => (s ? JSON.parse(s) : null);
  return {
    id: r.id, createdAt: r.created_at, trigger: r.trigger, status: r.status,
    before: parse(r.before_targets), after: parse(r.after_targets),
    reason: r.reason, message: r.message, guards: parse(r.guards) ?? [], model: r.model,
  };
}

export const todayUtc = () => new Date().toISOString().slice(0, 10);
const daysAgo = (today: string, n: number) => {
  const d = new Date(`${today}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - n);
  return d.toISOString().slice(0, 10);
};

/** Le client est-il suivi par le coach IA ? (pas de coach humain, ou coach humain qui l'a activé) */
export function aiActive(row: { coach_id: string | null; ai_coach?: string | null } | null) {
  return !!row && (!row.coach_id || row.ai_coach === 'auto');
}

export async function aiHistory(db: Db, uid: string, limit = 20) {
  const { results } = await db.prepare('SELECT * FROM ai_adjustments WHERE user_id=? ORDER BY id DESC LIMIT ?').bind(uid, limit).all<AdjustmentRow>();
  return results;
}

async function records(db: Db, uid: string, kind: string, from: string) {
  const { results } = await db.prepare('SELECT date,data FROM records WHERE user_id=? AND kind=? AND date>=? ORDER BY date, id LIMIT 2000').bind(uid, kind, from).all<any>();
  return results.map((r) => ({ date: r.date as string, data: JSON.parse(r.data) }));
}

async function insertAdjustment(db: Db, a: Omit<AdjustmentRow, 'id' | 'created_at'>): Promise<AdjustmentRow> {
  await db.prepare(`INSERT INTO ai_adjustments (user_id,trigger,status,before_targets,after_targets,reason,message,guards,model) VALUES (?,?,?,?,?,?,?,?,?)`)
    .bind(a.user_id, a.trigger, a.status, a.before_targets, a.after_targets, a.reason, a.message, a.guards, a.model).run();
  return (await db.prepare('SELECT * FROM ai_adjustments WHERE user_id=? ORDER BY id DESC LIMIT 1').bind(a.user_id).first<AdjustmentRow>())!;
}

/** Écrit les cibles dans le plan « targets » (les autres réglages du coach sont gardés). */
export async function writeTargets(db: Db, uid: string, t: MacroTargets, adjustmentId: number | null) {
  const row = await db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='targets'").bind(uid).first<any>();
  const plan = row ? JSON.parse(row.data) : {};
  plan.overrides = { ...(plan.overrides || {}), kcal: t.kcal, proteinG: t.proteinG, fatG: t.fatG, carbsG: t.carbsG, mealStructure: t.mealStructure };
  plan.ai = adjustmentId == null ? null : { adjustmentId, updatedAt: new Date().toISOString() };
  await db.prepare(`INSERT INTO plans (user_id,kind,data,updated_at) VALUES (?,'targets',?,datetime('now'))
    ON CONFLICT(user_id,kind) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(uid, JSON.stringify(plan)).run();
}

/**
 * Analyse la semaine du client et applique directement l'ajustement.
 * Renvoie la ligne d'historique créée, ou lance AiCoachError si l'IA n'est pas configurée.
 */
export async function runAiCoach(env: AiEnv, uid: string, trigger: Trigger, opts: { claude?: ClaudeFn; today?: string } = {}): Promise<AdjustmentRow> {
  const db = env.DB;
  const today = opts.today ?? todayUtc();
  const claude = opts.claude ?? (env.ANTHROPIC_API_KEY ? claudeClient(env.ANTHROPIC_API_KEY, env.AI_MODEL || DEFAULT_MODEL) : null);
  if (!claude) throw new AiCoachError("Le coach IA n'est pas encore branché (clé ANTHROPIC_API_KEY manquante)");

  const profRow = await db.prepare('SELECT data FROM profiles WHERE user_id=?').bind(uid).first<any>();
  const base = { user_id: uid, trigger, before_targets: null, after_targets: null, message: null, guards: null, model: null };
  if (!profRow) return insertAdjustment(db, { ...base, status: 'skipped', reason: "Profil pas encore rempli : l'analyse commencera après le formulaire d'accueil." });
  const profile = JSON.parse(profRow.data);
  const planRow = await db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='targets'").bind(uid).first<any>();
  const before = effectiveTargets(profile, planRow ? JSON.parse(planRow.data).overrides : null);
  const beforeJson = JSON.stringify(before);

  const [measurements, daylogs, foods, checkins, sessions] = await Promise.all([
    records(db, uid, 'measurement', daysAgo(today, 90)),
    records(db, uid, 'daylog', daysAgo(today, 14)),
    records(db, uid, 'food', daysAgo(today, 14)),
    records(db, uid, 'checkin', daysAgo(today, 60)),
    records(db, uid, 'session', daysAgo(today, 28)),
  ]);
  const photos = (await db.prepare("SELECT COUNT(*) AS n FROM records WHERE user_id=? AND kind='photo'").bind(uid).first<any>())?.n ?? 0;

  // Garde-fous avant même d'appeler l'IA : santé et données minimales.
  if (recentIllness(daylogs, today)) {
    return insertAdjustment(db, { ...base, before_targets: beforeJson, status: 'skipped', reason: "Tu as signalé un souci de santé cette semaine : on ne touche pas au plan. Repose-toi et consulte un médecin si ça ne passe pas." });
  }
  const weights = weightSeries(measurements);
  const recent = weights.filter((w) => w.date > daysAgo(today, 14));
  if (recent.length < 2) {
    return insertAdjustment(db, { ...base, before_targets: beforeJson, status: 'skipped', reason: "Pas assez de pesées ces 14 derniers jours (au moins 2) : le plan est gardé. Pèse-toi le matin à jeun 2 à 3 fois par semaine." });
  }

  const history = await aiHistory(db, uid, 4);
  const data: ClientRecords = { profile, measurements, daylogs, foods, checkins, sessions, photos: Number(photos), history };
  const summary = buildClientSummary(data, before, today);
  const { proposal, model } = await claude(SYSTEM_PROMPT, `Données du client (JSON) :\n${JSON.stringify(summary)}`);

  const lastKg = weights[weights.length - 1].kg;
  const { after, guards } = applyGuardrails(proposal, { profile, before, weightKg: lastKg, weeklyChangePct: weeklyChangePct(weights, today) });
  const changed = !sameTargets(before, after);
  const row = await insertAdjustment(db, {
    ...base,
    status: changed ? 'applied' : 'kept',
    before_targets: beforeJson,
    after_targets: JSON.stringify(after),
    reason: proposal.reason,
    message: proposal.message || null,
    guards: JSON.stringify(guards),
    model,
  });
  if (changed) await writeTargets(db, uid, after, row.id);
  return row;
}

/** Annule un ajustement appliqué (seulement le dernier) : les cibles d'avant sont remises. */
export async function revertAdjustment(db: Db, uid: string, id: number): Promise<AdjustmentRow | string> {
  const row = await db.prepare('SELECT * FROM ai_adjustments WHERE id=? AND user_id=?').bind(id, uid).first<AdjustmentRow>();
  if (!row) return 'Ajustement introuvable';
  if (row.status !== 'applied' || !row.before_targets) return 'Seul un ajustement appliqué peut être annulé';
  const later = await db.prepare("SELECT 1 FROM ai_adjustments WHERE user_id=? AND id>? AND status='applied'").bind(uid, id).first();
  if (later) return 'Seul le dernier ajustement peut être annulé';
  await writeTargets(db, uid, JSON.parse(row.before_targets), null);
  await db.prepare("UPDATE ai_adjustments SET status='reverted' WHERE id=?").bind(id).run();
  return (await db.prepare('SELECT * FROM ai_adjustments WHERE id=?').bind(id).first<AdjustmentRow>())!;
}

/**
 * Tâche quotidienne : analyse les clients suivis par l'IA dont la dernière analyse date d'au moins 7 jours
 * (et inscrits depuis au moins 7 jours). Quelques clients par jour, 3 à la fois.
 */
export async function runWeeklyAiCoach(env: AiEnv, opts: { claude?: ClaudeFn; today?: string; limit?: number } = {}) {
  if (!env.ANTHROPIC_API_KEY && !opts.claude) return { done: 0, errors: 0 };
  const today = opts.today ?? todayUtc();
  const cutoff = daysAgo(today, WEEK_DAYS - 1);
  const { results } = await env.DB.prepare(`SELECT u.id FROM users u
    WHERE u.role='client' AND u.deleted_at IS NULL AND (u.coach_id IS NULL OR u.ai_coach='auto') AND substr(u.created_at,1,10) < ?
      AND NOT EXISTS (SELECT 1 FROM ai_adjustments a WHERE a.user_id=u.id AND a.status<>'error' AND substr(a.created_at,1,10) >= ?)
    ORDER BY u.id LIMIT ?`).bind(cutoff, cutoff, opts.limit ?? 30).all<{ id: string }>();
  let done = 0, errors = 0;
  const queue = [...results];
  const worker = async () => {
    for (let u = queue.shift(); u; u = queue.shift()) {
      try {
        if (await isClientSuspended(env.DB, u.id)) continue;
        await runAiCoach(env, u.id, 'cron', opts);
        done++;
      } catch (e) {
        errors++;
        console.error('Coach IA', u.id, e);
        await insertAdjustment(env.DB, {
          user_id: u.id, trigger: 'cron', status: 'error', before_targets: null, after_targets: null,
          reason: e instanceof AiCoachError ? e.message : "Analyse impossible pour l'instant, nouvel essai demain.", message: null, guards: null, model: null,
        }).catch(() => {});
      }
    }
  };
  await Promise.all([worker(), worker(), worker()]);
  return { done, errors };
}
