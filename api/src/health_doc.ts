// Import « Mes analyses » : analyses de sang, scan DEXA ou test InBody (balance à bio-impédance).
// Le client envoie des photos (jusqu'à 4 pages) ou un PDF ; Claude lit le document et renvoie les
// valeurs telles qu'elles sont imprimées. Ici, on vérifie les bornes et on convertit les analyses
// dans une unité unique (g/L, %, mUI/L…) avec des règles fixes : les seuils qui proposent une mise
// à jour du profil sont appliqués par l'app sur ces valeurs, jamais par l'IA.
//
// Le document n'est pas gardé. Rien n'est écrit dans le profil ici : l'app montre l'ancien et le
// nouveau, et le client accepte champ par champ.
import Anthropic from '@anthropic-ai/sdk';
import type { AiTokens } from './ai_usage';
import { AiCoachError, DEFAULT_MODEL } from './ai_coach';
import { IMAGE_TYPES } from './food_photo';

/** Lectures par client et par jour (coût de l'API). */
export const DOC_DAILY_LIMIT = 10;
/** Pages photographiées par import. */
export const MAX_PAGES = 4;
/** Taille max d'une photo (l'app la réduit avant l'envoi) et d'un PDF. */
export const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
export const MAX_PDF_BYTES = 10 * 1024 * 1024;
export const MAX_LABS = 60;

export type DocKind = 'analyses' | 'dexa' | 'inbody' | 'autre';
export type DocFile = { mediaType: (typeof IMAGE_TYPES)[number] | 'application/pdf'; data: string };

/** Composition corporelle (0 = absent du document). */
export interface BodyValues {
  weightKg: number;
  heightCm: number;
  age: number;
  bodyFatPct: number;
  fatMassKg: number;
  /** Masse musculaire squelettique (SMM sur InBody). */
  muscleKg: number;
  /** Masse maigre (FFM). */
  leanMassKg: number;
  waterL: number;
  /** Niveau de graisse viscérale (1 à 20 sur InBody). */
  visceralFat: number;
  bmrKcal: number;
  bmi: number;
  /** Score InBody sur 100. */
  score: number;
  /** Graisse viscérale mesurée en grammes (VAT, scan DEXA). */
  vatG: number;
  /** Densité osseuse : T-score du corps entier ou du rachis (DEXA), 99 = absent. */
  boneTScore: number;
}

/** Marqueurs reconnus, avec leur unité de référence (celle des laboratoires marocains). */
export const LAB_KEYS = {
  glucose: 'g/L',
  hba1c: '%',
  cholesterol: 'g/L',
  ldl: 'g/L',
  hdl: 'g/L',
  triglycerides: 'g/L',
  tsh: 'mUI/L',
  vitaminD: 'ng/mL',
  ferritin: 'ng/mL',
  hemoglobin: 'g/dL',
  creatinine: 'mg/L',
  egfr: 'mL/min',
  uricAcid: 'mg/L',
  alt: 'UI/L',
  ast: 'UI/L',
  crp: 'mg/L',
  vitaminB12: 'pg/mL',
  insulin: 'µUI/mL',
} as const;
export type LabKey = keyof typeof LAB_KEYS;

export interface LabValue {
  /** Marqueur reconnu, ou 'autre'. */
  key: LabKey | 'autre';
  /** Nom tel qu'imprimé (court). */
  name: string;
  value: number;
  unit: string;
  /** Valeurs de référence imprimées, ex. « 0,70 - 1,10 ». */
  ref: string;
  /** Hors normes d'après le document : bas, haut, ou '' (normal ou non indiqué). */
  flag: 'bas' | 'haut' | '';
  /** Valeur dans l'unité de référence (null si l'unité n'est pas reconnue). */
  std: number | null;
  stdUnit: string;
}

export interface HealthDoc {
  /** false si le document n'est ni un test de composition corporelle ni des analyses lisibles. */
  readable: boolean;
  kind: DocKind;
  /** Date du test (AAAA-MM-JJ) ou '' si absente. */
  date: string;
  /** Appareil ou laboratoire, ex. « InBody 570 ». */
  source: string;
  body: BodyValues;
  labs: LabValue[];
  /** Ce qui était difficile à lire. */
  note: string;
}

const BODY_KEYS = ['weightKg', 'heightCm', 'age', 'bodyFatPct', 'fatMassKg', 'muscleKg', 'leanMassKg', 'waterL', 'visceralFat', 'bmrKcal', 'bmi', 'score', 'vatG', 'boneTScore'] as const;
/** Bornes plausibles : une valeur en dehors est une erreur de lecture, on l'ignore. */
const BODY_BOUNDS: Record<(typeof BODY_KEYS)[number], [number, number]> = {
  weightKg: [25, 300],
  heightCm: [120, 230],
  age: [12, 100],
  bodyFatPct: [2, 70],
  fatMassKg: [1, 200],
  muscleKg: [8, 80],
  leanMassKg: [15, 150],
  waterL: [10, 100],
  visceralFat: [1, 30],
  bmrKcal: [700, 4000],
  bmi: [10, 70],
  score: [30, 110],
  vatG: [5, 8000],
  boneTScore: [-6, 6],
};

export const HEALTH_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['readable', 'kind', 'date', 'source', 'body', 'labs', 'note'],
  properties: {
    readable: { type: 'boolean' },
    kind: { type: 'string', enum: ['analyses', 'dexa', 'inbody', 'autre'] },
    date: { type: 'string' },
    source: { type: 'string' },
    body: {
      type: 'object',
      additionalProperties: false,
      required: [...BODY_KEYS],
      properties: Object.fromEntries(BODY_KEYS.map((k) => [k, { type: 'number' }])),
    },
    labs: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        required: ['key', 'name', 'value', 'unit', 'ref', 'flag'],
        properties: {
          key: { type: 'string', enum: [...Object.keys(LAB_KEYS), 'autre'] },
          name: { type: 'string' },
          value: { type: 'number' },
          unit: { type: 'string' },
          ref: { type: 'string' },
          flag: { type: 'string', enum: ['bas', 'haut', ''] },
        },
      },
    },
    note: { type: 'string' },
  },
} as const;

export const SYSTEM_PROMPT = `Tu lis des documents de santé pour Coach212, une app de coaching sportif et nutrition au Maroc. On t'envoie la photo (une ou plusieurs pages) ou le PDF de l'un de ces documents :
- un compte rendu de scan DEXA (absorptiométrie biphotonique, « composition corporelle » ou « densitométrie osseuse ») ;
- un ticket de composition corporelle : InBody (270, 370, 570, 770…), Tanita, Omron ou une autre balance à bio-impédance ;
- des analyses de sang d'un laboratoire (bilan lipidique, glycémie, HbA1c, TSH, vitamine D, ferritine, NFS, créatinine…).

Ta tâche est de RECOPIER les valeurs imprimées, avec soin. Tu ne calcules rien, tu n'interprètes rien, tu ne poses aucun diagnostic.

1. "kind" : dexa pour un scan DEXA, inbody pour toute balance à bio-impédance, analyses pour des analyses de laboratoire, autre sinon.
2. "date" : date du test ou du prélèvement, au format AAAA-MM-JJ ("" si absente). Attention : les dates sont écrites jour/mois/année au Maroc.
3. "source" : modèle de l'appareil ou nom du laboratoire, court ("" si absent).
4. "body" : valeurs de composition corporelle, 0 si absentes. weightKg (poids), heightCm (taille), age, bodyFatPct (% de masse grasse, PBF), fatMassKg (masse grasse, BFM), muscleKg (masse musculaire squelettique, SMM ; pas la masse maigre), leanMassKg (masse maigre ou FFM), waterL (eau corporelle totale, TBW), visceralFat (niveau de graisse viscérale), bmrKcal (métabolisme de base), bmi (IMC), score (score InBody), vatG (graisse viscérale en grammes, VAT du DEXA ; si seul le volume en cm³ est donné, recopie-le), boneTScore (T-score de densité osseuse du corps entier, sinon du rachis lombaire ; 99 si absent, attention au signe moins). Sur un DEXA, prends les totaux du corps entier (« Total »). Convertis seulement les livres en kg (÷ 2,2046) et les pouces en cm (× 2,54). Si le ticket montre plusieurs tests (historique), prends le plus récent.
5. "labs" : une ligne par résultat d'analyse. "value" et "unit" exactement comme imprimés (si deux unités sont imprimées, prends la première colonne de résultat). "ref" : les valeurs de référence imprimées. "flag" : bas ou haut seulement si le document marque la valeur hors normes (astérisque, gras, flèche, H/L) ou si elle sort clairement des valeurs de référence imprimées, sinon "". "key" : glucose (glycémie à jeun), hba1c (hémoglobine glyquée), cholesterol (cholestérol total), ldl, hdl, triglycerides, tsh, vitaminD (25-OH vitamine D), ferritin, hemoglobin, creatinine (créatinine sanguine), egfr (DFG / clairance estimée), uricAcid (acide urique), alt (ALAT / TGP), ast (ASAT / TGO), crp, vitaminB12, insulin (insulinémie à jeun), sinon autre. "name" : nom court.
6. "note" : une phrase en français simple si une valeur était difficile à lire (photo floue, page coupée), sinon "".

Règles : n'invente jamais une valeur ; si tu hésites sur un chiffre, ne le mets pas et dis-le dans "note". Si le document n'est pas un test de composition corporelle ni des analyses, ou s'il est illisible, réponds readable = false, body à 0, labs vide, et explique dans "note" quoi envoyer.`;

/** Conversion d'une unité imprimée vers l'unité de référence du marqueur (facteur multiplicatif ou fonction). */
type Conv = Record<string, number | ((v: number) => number)>;
const MGDL_TO_GL = 0.01;
const CONVERSIONS: Record<LabKey, Conv> = {
  glucose: { 'g/l': 1, 'mg/dl': MGDL_TO_GL, 'mmol/l': 0.1802, 'mg/l': 0.001 },
  hba1c: { '%': 1, 'mmol/mol': (v) => v / 10.929 + 2.15 },
  cholesterol: { 'g/l': 1, 'mg/dl': MGDL_TO_GL, 'mmol/l': 0.3867 },
  ldl: { 'g/l': 1, 'mg/dl': MGDL_TO_GL, 'mmol/l': 0.3867 },
  hdl: { 'g/l': 1, 'mg/dl': MGDL_TO_GL, 'mmol/l': 0.3867 },
  triglycerides: { 'g/l': 1, 'mg/dl': MGDL_TO_GL, 'mmol/l': 0.8857 },
  tsh: { 'mui/l': 1, 'µui/ml': 1, 'uui/ml': 1, 'miu/l': 1, 'µiu/ml': 1, 'uiu/ml': 1, 'mu/l': 1 },
  vitaminD: { 'ng/ml': 1, 'µg/l': 1, 'ug/l': 1, 'nmol/l': 1 / 2.496 },
  ferritin: { 'ng/ml': 1, 'µg/l': 1, 'ug/l': 1, 'pmol/l': 1 / 2.247 },
  hemoglobin: { 'g/dl': 1, 'g/100ml': 1, 'g/l': 0.1, 'mmol/l': 1.611 },
  creatinine: { 'mg/l': 1, 'mg/dl': 10, 'µmol/l': 1 / 8.84, 'umol/l': 1 / 8.84 },
  egfr: { 'ml/min': 1, 'ml/min/1.73m2': 1, 'ml/min/1,73m2': 1, 'ml/min/1.73m²': 1, 'ml/min/1,73m²': 1 },
  uricAcid: { 'mg/l': 1, 'mg/dl': 10, 'µmol/l': 1 / 5.948, 'umol/l': 1 / 5.948 },
  alt: { 'ui/l': 1, 'u/l': 1, 'iu/l': 1 },
  ast: { 'ui/l': 1, 'u/l': 1, 'iu/l': 1 },
  crp: { 'mg/l': 1, 'mg/dl': 10 },
  vitaminB12: { 'pg/ml': 1, 'ng/l': 1, 'pmol/l': 1.355 },
  insulin: { 'µui/ml': 1, 'uui/ml': 1, 'mui/l': 1, 'µiu/ml': 1, 'uiu/ml': 1, 'pmol/l': 1 / 6 },
};
/** Bornes plausibles dans l'unité de référence : au-delà, conversion douteuse, on n'utilise pas la valeur. */
const LAB_BOUNDS: Record<LabKey, [number, number]> = {
  glucose: [0.2, 6],
  hba1c: [3, 20],
  cholesterol: [0.5, 6],
  ldl: [0.1, 5],
  hdl: [0.1, 2],
  triglycerides: [0.1, 20],
  tsh: [0.001, 150],
  vitaminD: [1, 200],
  ferritin: [1, 5000],
  hemoglobin: [3, 25],
  creatinine: [1, 150],
  egfr: [2, 200],
  uricAcid: [5, 200],
  alt: [1, 3000],
  ast: [1, 3000],
  crp: [0, 500],
  vitaminB12: [30, 5000],
  insulin: [0.5, 500],
};

/** Unité écrite par le labo → forme comparable (minuscules, sans espaces, µ/u et ²). */
export function normUnit(u: string): string {
  return u.toLowerCase().replace(/\s+/g, '').replace(/μ/g, 'µ').replace(/mcg/g, 'µg').replace(/ui\b/g, 'ui').trim();
}

/** Valeur dans l'unité de référence du marqueur, ou null si l'unité est inconnue ou la valeur absurde. */
export function standardize(key: LabKey, value: number, unit: string): number | null {
  if (!Number.isFinite(value)) return null;
  const conv = CONVERSIONS[key][normUnit(unit)];
  if (conv === undefined) return null;
  const v = typeof conv === 'number' ? value * conv : conv(value);
  const [lo, hi] = LAB_BOUNDS[key];
  if (v < lo || v > hi) return null;
  return Math.round(v * 1000) / 1000;
}

const text = (v: unknown, max: number) => String(v ?? '').trim().slice(0, max);

/** Date du document : AAAA-MM-JJ valide, pas dans le futur, pas avant 2000. */
export function cleanDate(v: unknown, today: string): string {
  const s = text(v, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return '';
  const d = new Date(`${s}T00:00:00Z`);
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) return '';
  if (s > today || s < '2000-01-01') return '';
  return s;
}

/** Vérifie la réponse de l'IA : bornes, unités converties par des règles fixes. */
export function parseHealthDoc(raw: any, today: string): HealthDoc {
  if (!raw || typeof raw !== 'object') throw new AiCoachError("Réponse de l'IA illisible");
  const body = {} as BodyValues;
  for (const k of BODY_KEYS) {
    const x = Number(raw.body?.[k]);
    const [lo, hi] = BODY_BOUNDS[k];
    body[k] = Number.isFinite(x) && x >= lo && x <= hi ? Math.round(x * 10) / 10 : (k === 'boneTScore' ? 99 : 0);
  }
    const labs: LabValue[] = [];
  for (const l of Array.isArray(raw.labs) ? raw.labs : []) {
    const name = text(l?.name, 60);
    const value = Number(l?.value);
    if (!name || !Number.isFinite(value) || value < 0) continue;
    const key: LabKey | 'autre' = l?.key in LAB_KEYS ? l.key : 'autre';
    const unit = text(l?.unit, 20);
    const std = key === 'autre' ? null : standardize(key, value, unit);
    labs.push({
      key, name, value, unit,
      ref: text(l?.ref, 40),
      flag: l?.flag === 'bas' || l?.flag === 'haut' ? l.flag : '',
      std,
      stdUnit: key === 'autre' ? '' : LAB_KEYS[key],
    });
    if (labs.length >= MAX_LABS) break;
  }
  const hasBody = BODY_KEYS.some((k) => k !== 'boneTScore' && body[k] > 0);
  const kind: DocKind = ['analyses', 'dexa', 'inbody'].includes(raw.kind) ? raw.kind : 'autre';
  const readable = raw.readable !== false && (hasBody || labs.length > 0);
  return {
    readable,
    kind: readable ? (kind === 'autre' ? (labs.length ? 'analyses' : 'inbody') : kind) : 'autre',
    date: cleanDate(raw.date, today),
    source: text(raw.source, 60),
    body: readable ? body : (Object.fromEntries(BODY_KEYS.map((k) => [k, k === 'boneTScore' ? 99 : 0])) as unknown as BodyValues),
    labs: readable ? labs : [],
    note: text(raw.note, 400),
  };
}

export type HealthDocFn = (files: DocFile[], kindHint: string, langNote?: string) => Promise<{ raw: unknown; model: string; usage?: AiTokens }>;

/** Appel au modèle (même intégration que la photo du repas : JSON imposé, modèle de secours). */
export function healthDocClient(apiKey: string, model = DEFAULT_MODEL, fetchFn?: typeof fetch): HealthDocFn {
  const client = new Anthropic({ apiKey, ...(fetchFn ? { fetch: fetchFn } : {}), maxRetries: 2 });
  return async (files, kindHint, langNote = '') => {
    const hint = kindHint === 'inbody' ? 'Le client dit que c\'est un test de composition corporelle (InBody ou similaire).'
      : kindHint === 'dexa' ? 'Le client dit que c\'est un scan DEXA.'
      : kindHint === 'analyses' ? 'Le client dit que ce sont des analyses de sang.' : 'Le client n\'a pas précisé le type de document.';
    const res = await client.beta.messages.create({
      model,
      max_tokens: 16000,
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
      // Effort élevé : lecture chiffre par chiffre, une erreur ici changerait le profil.
      output_config: { effort: 'high', format: { type: 'json_schema', schema: HEALTH_SCHEMA as any } },
      system: SYSTEM_PROMPT + langNote,
      messages: [{
        role: 'user',
        content: [
          ...files.map((f) => f.mediaType === 'application/pdf'
            ? { type: 'document' as const, source: { type: 'base64' as const, media_type: 'application/pdf' as const, data: f.data } }
            : { type: 'image' as const, source: { type: 'base64' as const, media_type: f.mediaType, data: f.data } }),
          { type: 'text' as const, text: `${hint} ${files.length > 1 ? `Les ${files.length} pages forment un seul document.` : ''}`.trim() },
        ],
      }],
    } as any);
    if (res.stop_reason === 'refusal') throw new AiCoachError("L'IA n'a pas pu lire ce document");
    if (res.stop_reason === 'max_tokens') throw new AiCoachError("Document trop long : envoie seulement les pages des résultats.");
    const out = res.content.map((b: any) => (b.type === 'text' ? b.text : '')).join('');
    try {
      return { raw: JSON.parse(out), model: res.model, usage: res.usage as AiTokens };
    } catch {
      throw new AiCoachError("Réponse de l'IA illisible, réessaie");
    }
  };
}

export function isPdf(b: Uint8Array): boolean {
  return b[0] === 0x25 && b[1] === 0x50 && b[2] === 0x44 && b[3] === 0x46; // %PDF
}
