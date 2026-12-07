// Coach IA côté base de données : lecture des données du client, appel à l'IA, écriture du plan
// et de l'historique. Les règles (garde-fous, résumé) sont dans ai_coach.ts.
import { modelFor, recordAiUsage } from './ai_usage';
import { readSettings } from './platform';
import { aiAccess } from './ai_plan';
import { adminEmails } from './owner';
import { langInstruction, parseLang } from './lang';
import {
  AiCoachError,
  applyGuardrails,
  applyAdditionGuardrails,
  applyLoadGuardrails,
  buildClientSummary,
  claudeClient,
  effectiveTargets,
  recentIllness,
  sameTargets,
  storedAdditions,
  SYSTEM_PROMPT,
  WEEK_DAYS,
  weeklyChangePct,
  weightSeries,
  type AiImage,
  type ClaudeFn,
  type ClientRecords,
  type MacroTargets,
  type StoredLoad,
} from './ai_coach';
import { isClientSuspended } from './billing';

type Db = D1Database;
export interface AiEnv {
  DB: Db;
  /** Photos (facultatif : sans R2, elles sont dans la table photo_blobs). */
  PHOTOS?: R2Bucket;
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
  assessment?: string | null;
  loads_before?: string | null;
  loads_after?: string | null;
}

export function adjustmentJson(r: AdjustmentRow) {
  const parse = (s: string | null) => (s ? JSON.parse(s) : null);
  return {
    id: r.id, createdAt: r.created_at, trigger: r.trigger, status: r.status,
    before: parse(r.before_targets), after: parse(r.after_targets),
    reason: r.reason, message: r.message, guards: parse(r.guards) ?? [], model: r.model,
    assessment: parse(r.assessment ?? null), loadsBefore: parse(r.loads_before ?? null), loadsAfter: parse(r.loads_after ?? null),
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
  // Une analyse « en cours » depuis plus de 10 minutes a échoué (Worker arrêté, délai dépassé…).
  await db.prepare(`UPDATE ai_adjustments SET status='error', reason='Analyse interrompue, réessaie plus tard.'
    WHERE user_id=? AND status='pending' AND created_at < strftime('%Y-%m-%dT%H:%M:%fZ','now','-10 minutes')`).bind(uid).run();
  const { results } = await db.prepare('SELECT * FROM ai_adjustments WHERE user_id=? ORDER BY id DESC LIMIT ?').bind(uid, limit).all<AdjustmentRow>();
  return results;
}

export async function records(db: Db, uid: string, kind: string, from: string) {
  const { results } = await db.prepare('SELECT date,data FROM records WHERE user_id=? AND kind=? AND date>=? ORDER BY date, id LIMIT 2000').bind(uid, kind, from).all<any>();
  return results.map((r) => ({ date: r.date as string, data: JSON.parse(r.data) }));
}

type NewAdjustment = Omit<AdjustmentRow, 'id' | 'created_at'>;

/** Écrit une ligne d'historique, ou complète la ligne « en cours » `pendingId`. */
async function saveAdjustment(db: Db, a: NewAdjustment, pendingId?: number): Promise<AdjustmentRow> {
  const vals = [a.status, a.before_targets, a.after_targets, a.reason, a.message, a.guards, a.model, a.assessment ?? null, a.loads_before ?? null, a.loads_after ?? null];
  if (pendingId != null) {
    await db.prepare(`UPDATE ai_adjustments SET status=?,before_targets=?,after_targets=?,reason=?,message=?,guards=?,model=?,assessment=?,loads_before=?,loads_after=? WHERE id=? AND user_id=?`)
      .bind(...vals, pendingId, a.user_id).run();
    return (await db.prepare('SELECT * FROM ai_adjustments WHERE id=?').bind(pendingId).first<AdjustmentRow>())!;
  }
  await db.prepare(`INSERT INTO ai_adjustments (user_id,trigger,status,before_targets,after_targets,reason,message,guards,model,assessment,loads_before,loads_after) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)`)
    .bind(a.user_id, a.trigger, ...vals).run();
  return (await db.prepare('SELECT * FROM ai_adjustments WHERE user_id=? ORDER BY id DESC LIMIT 1').bind(a.user_id).first<AdjustmentRow>())!;
}

/** Crée la ligne « en cours » d'une analyse lancée en arrière-plan. */
export function startPending(db: Db, uid: string, trigger: Trigger) {
  return saveAdjustment(db, {
    user_id: uid, trigger, status: 'pending', before_targets: null, after_targets: null,
    reason: 'Analyse en cours…', message: null, guards: null, model: null,
  });
}

/** Marque une analyse en arrière-plan comme échouée. */
export async function failPending(db: Db, uid: string, id: number, e: unknown) {
  await db.prepare("UPDATE ai_adjustments SET status='error', reason=? WHERE id=? AND user_id=? AND status='pending'")
    .bind(e instanceof AiCoachError ? e.message : "L'analyse n'a pas pu se faire, réessaie plus tard.", id, uid).run();
}

/** Charges prescrites par l'IA (plan « loads » : { exerciseId: StoredLoad }). */
async function readLoads(db: Db, uid: string): Promise<Record<string, StoredLoad>> {
  const row = await db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='loads'").bind(uid).first<any>();
  return row ? JSON.parse(row.data) ?? {} : {};
}

async function writeLoads(db: Db, uid: string, loads: Record<string, StoredLoad>) {
  await db.prepare(`INSERT INTO plans (user_id,kind,data,updated_at) VALUES (?,'loads',?,datetime('now'))
    ON CONFLICT(user_id,kind) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(uid, JSON.stringify(loads)).run();
}

const sameLoad = (a?: StoredLoad, b?: StoredLoad) => !!a && !!b && a.weightKg === b.weightKg && a.reps === b.reps && a.sets === b.sets;

// ---------- Photos du bilan (seulement avec le consentement du client) ----------

const POSES = ['face', 'dos', 'droite', 'gauche', 'profil'];
const POSE_LABEL: Record<string, string> = { face: 'face', dos: 'dos', droite: 'profil droit', gauche: 'profil gauche', profil: 'profil' };
const MEDIA_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
/** Taille max d'une photo envoyée à l'IA (8 photos au plus par analyse). */
const MAX_PHOTO_BYTES = 2.5 * 1024 * 1024;

export function toBase64(bytes: Uint8Array) {
  let bin = '';
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

async function photoBytes(env: AiEnv, key: string): Promise<{ type: string; bytes: Uint8Array } | null> {
  if (env.PHOTOS) {
    const obj = await env.PHOTOS.get(key);
    if (obj) return { type: obj.httpMetadata?.contentType || 'image/jpeg', bytes: new Uint8Array(await obj.arrayBuffer()) };
  }
  const row = await env.DB.prepare('SELECT content_type, data FROM photo_blobs WHERE key=?').bind(key).first<any>();
  return row ? { type: row.content_type || 'image/jpeg', bytes: new Uint8Array(row.data as ArrayBuffer | number[]) } : null;
}

/**
 * Photos de la semaine (7 derniers jours) et de la semaine d'avant (8 à 21 jours) : la plus récente de chaque pose.
 * Renvoie les images pour l'IA et leur description (date, pose) pour le résumé.
 */
export async function bilanPhotos(env: AiEnv, uid: string, today: string) {
  const { results } = await env.DB.prepare("SELECT date,data FROM records WHERE user_id=? AND kind='photo' AND date>=? AND date<=? ORDER BY date DESC, id DESC")
    .bind(uid, daysAgo(today, 21), today).all<any>();
  const weekStart = daysAgo(today, 6);
  const pick = (current: boolean) => {
    const byPose = new Map<string, { date: string; key: string }>();
    for (const r of results) {
      if ((r.date >= weekStart) !== current) continue;
      const d = JSON.parse(r.data);
      const pose = POSES.includes(d.pose) ? d.pose : 'face';
      if (!byPose.has(pose) && d.key) byPose.set(pose, { date: r.date, key: d.key });
    }
    return POSES.filter((p) => byPose.has(p)).map((p) => ({ pose: p, ...byPose.get(p)! }));
  };
  const images: AiImage[] = [];
  const sets: { week: string; date: string; pose: string }[] = [];
  for (const [week, list] of [['actuelle', pick(true)], ['precedente', pick(false)]] as const) {
    for (const p of list) {
      const file = await photoBytes(env, p.key).catch(() => null);
      if (!file || file.bytes.length > MAX_PHOTO_BYTES || !MEDIA_TYPES.includes(file.type)) continue;
      const label = `Photo semaine ${week === 'actuelle' ? 'actuelle' : 'précédente'} (${p.date}) – ${POSE_LABEL[p.pose]}`;
      images.push({ label, mediaType: file.type as AiImage['mediaType'], data: toBase64(file.bytes) });
      sets.push({ week, date: p.date, pose: POSE_LABEL[p.pose] });
    }
  }
  return { images, sets };
}

/** Écrit les cibles dans le plan « targets » (les autres réglages du coach sont gardés). */
export async function writeTargets(db: Db, uid: string, t: MacroTargets, adjustmentId: number | null) {
  const row = await db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='targets'").bind(uid).first<any>();
  const plan = row ? JSON.parse(row.data) : {};
  const prev = plan.overrides || {};
  // Qui a fixé le nombre de repas : le coach IA s'il vient de le changer, sinon l'auteur précédent.
  const mealStructureBy = !t.mealStructure ? null
    : t.mealStructure !== (prev.mealStructure ?? null) ? (adjustmentId != null ? 'ai' : null)
    : prev.mealStructureBy ?? (plan.ai ? 'ai' : 'coach');
  plan.overrides = { ...prev, kcal: t.kcal, proteinG: t.proteinG, fatG: t.fatG, carbsG: t.carbsG, mealStructure: t.mealStructure, mealStructureBy };
  // Ajouts du coach IA au plan de repas (l'app les place dans les repas).
  plan.aiAdditions = t.additions ?? [];
  plan.ai = adjustmentId == null ? null : { adjustmentId, updatedAt: new Date().toISOString() };
  await db.prepare(`INSERT INTO plans (user_id,kind,data,updated_at) VALUES (?,'targets',?,datetime('now'))
    ON CONFLICT(user_id,kind) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at`).bind(uid, JSON.stringify(plan)).run();
}

/**
 * Analyse la semaine du client (bilan, photos si consentement, séances) et applique directement
 * l'ajustement : cibles nutrition et charges d'entraînement.
 * Renvoie la ligne d'historique, ou lance AiCoachError si l'IA n'est pas configurée.
 * Avec `pendingId`, complète la ligne « en cours » créée par startPending.
 */
export async function runAiCoach(env: AiEnv, uid: string, trigger: Trigger, opts: { claude?: ClaudeFn; today?: string; pendingId?: number } = {}): Promise<AdjustmentRow> {
  const db = env.DB;
  const today = opts.today ?? todayUtc();
  const claude = opts.claude ?? (env.ANTHROPIC_API_KEY ? claudeClient(env.ANTHROPIC_API_KEY, modelFor(await readSettings(db), 'coach', env.AI_MODEL)) : null);
  if (!claude) throw new AiCoachError("Le coach IA n'est pas encore branché (clé ANTHROPIC_API_KEY manquante)");
  const save = (a: NewAdjustment) => saveAdjustment(db, a, opts.pendingId);

  const profRow = await db.prepare('SELECT data FROM profiles WHERE user_id=?').bind(uid).first<any>();
  const base = { user_id: uid, trigger, before_targets: null, after_targets: null, message: null, guards: null, model: null };
  if (!profRow) return save({ ...base, status: 'skipped', reason: "Profil pas encore rempli : l'analyse commencera après le formulaire d'accueil." });
  const profile = JSON.parse(profRow.data);
  const planRow = await db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='targets'").bind(uid).first<any>();
  const planData = planRow ? JSON.parse(planRow.data) : null;
  const before = { ...effectiveTargets(profile, planData?.overrides), additions: storedAdditions(planData?.aiAdditions) };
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
    return save({ ...base, before_targets: beforeJson, status: 'skipped', reason: "Tu as signalé un souci de santé cette semaine : on ne touche ni au plan ni aux charges. Repose-toi et consulte un médecin si ça ne passe pas." });
  }
  const weights = weightSeries(measurements);
  const recent = weights.filter((w) => w.date > daysAgo(today, 14));
  if (recent.length < 2) {
    return save({ ...base, before_targets: beforeJson, status: 'skipped', reason: "Pas assez de pesées ces 14 derniers jours (au moins 2) : le plan est gardé. Pèse-toi le matin à jeun 2 à 3 fois par semaine." });
  }

  const [history, programRow, loadsBefore, user] = await Promise.all([
    aiHistory(db, uid, 4),
    db.prepare("SELECT data FROM plans WHERE user_id=? AND kind='training'").bind(uid).first<any>(),
    readLoads(db, uid),
    db.prepare('SELECT ai_photo_consent, lang FROM users WHERE id=?').bind(uid).first<any>(),
  ]);
  // Les photos ne partent vers l'IA qu'avec l'accord explicite du client.
  const consent = user?.ai_photo_consent === 1;
  const { images, sets } = consent ? await bilanPhotos(env, uid, today) : { images: [], sets: [] };
  const data: ClientRecords = {
    profile, measurements, daylogs, foods, checkins, sessions, photos: Number(photos),
    history: history.filter((h) => h.id !== opts.pendingId),
    program: programRow ? JSON.parse(programRow.data) : null,
    loads: loadsBefore,
    photoSets: consent ? sets : undefined,
  };
  const summary = buildClientSummary(data, before, today);
  const note = consent ? '' : "\n(Le client n'a pas autorisé l'analyse de ses photos : pas d'estimation de masse grasse, bodyFatPct = 0.)";
  const { proposal, model, usage } = await claude(SYSTEM_PROMPT + langInstruction(parseLang(user?.lang)), `Données du client (JSON) :\n${JSON.stringify(summary)}${note}`, images);
  await recordAiUsage(db, uid, 'coach', model, usage);

  const lastKg = weights[weights.length - 1].kg;
  const g = applyGuardrails(proposal, { profile, before, weightKg: lastKg, weeklyChangePct: weeklyChangePct(weights, today) });
  const add = applyAdditionGuardrails(proposal.additions, profile);
  const after = { ...g.after, additions: add.additions };
  const guards = [...g.guards, ...add.guards];
  const load = applyLoadGuardrails(proposal.loads, sessions, profile, today);
  const loadsAfter = { ...loadsBefore, ...load.loads };
  const loadsChanged = Object.entries(load.loads).some(([id, l]) => !sameLoad(loadsBefore[id], l));
  const changed = !sameTargets(before, after) || loadsChanged;
  const hasBodyFat = images.length > 0 && proposal.bodyFatPct > 0;
  const assessment = {
    bodyFatPct: hasBodyFat ? proposal.bodyFatPct : null,
    bodyFatLow: hasBodyFat ? proposal.bodyFatLow : null,
    bodyFatHigh: hasBodyFat ? proposal.bodyFatHigh : null,
    photoComparison: images.length ? proposal.photoComparison : '',
    trainingSummary: proposal.trainingSummary,
    photosAnalysed: images.length,
  };
  const row = await save({
    ...base,
    status: changed ? 'applied' : 'kept',
    before_targets: beforeJson,
    after_targets: JSON.stringify(after),
    reason: proposal.reason,
    message: proposal.message || null,
    guards: JSON.stringify([...guards, ...load.guards]),
    model,
    assessment: JSON.stringify(assessment),
    loads_before: loadsChanged ? JSON.stringify(loadsBefore) : null,
    loads_after: loadsChanged ? JSON.stringify(load.loads) : null,
  });
  if (!sameTargets(before, after)) await writeTargets(db, uid, after, row.id);
  if (loadsChanged) await writeLoads(db, uid, loadsAfter);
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
  // Charges : on remet celles d'avant pour les exercices que l'IA avait changés.
  if (row.loads_before && row.loads_after) {
    const prev: Record<string, StoredLoad> = JSON.parse(row.loads_before);
    const loads = await readLoads(db, uid);
    for (const id of Object.keys(JSON.parse(row.loads_after))) {
      if (prev[id]) loads[id] = prev[id];
      else delete loads[id];
    }
    await writeLoads(db, uid, loads);
  }
  await db.prepare("UPDATE ai_adjustments SET status='reverted' WHERE id=?").bind(id).run();
  return (await db.prepare('SELECT * FROM ai_adjustments WHERE id=?').bind(id).first<AdjustmentRow>())!;
}

/**
 * Rattrapage (le dimanche, voir scheduled) : analyse les clients suivis par l'IA qui n'ont pas eu
 * d'analyse depuis 6 jours (bilan du vendredi pas envoyé), inscrits depuis au moins 7 jours. 3 à la fois.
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
        // Essai fini sans abonnement : pas d'analyse (le client la retrouve dès qu'il s'abonne).
        if (!(await aiAccess(env.DB, u.id, () => isOwnerAccount(env, u.id)))) continue;
        await runAiCoach(env, u.id, 'cron', opts);
        done++;
      } catch (e) {
        errors++;
        console.error('Coach IA', u.id, e);
        await saveAdjustment(env.DB, {
          user_id: u.id, trigger: 'cron', status: 'error', before_targets: null, after_targets: null,
          reason: e instanceof AiCoachError ? e.message : "Analyse impossible pour l'instant, nouvel essai demain.", message: null, guards: null, model: null,
        }).catch(() => {});
      }
    }
  };
  await Promise.all([worker(), worker(), worker()]);
  return { done, errors };
}

/** Propriétaire de Coach212 (is_admin ou ADMIN_EMAILS) : jamais concerné par la fin d'essai. */
async function isOwnerAccount(env: any, uid: string) {
  const u = await env.DB.prepare('SELECT email,is_admin FROM users WHERE id=?').bind(uid).first();
  if (!u) return false;
  return !!u.is_admin || adminEmails(env).includes(String(u.email).toLowerCase());
}
