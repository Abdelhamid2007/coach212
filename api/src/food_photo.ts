// Calories d'après une photo : le client photographie un plat, un aliment seul, une assiette variée
// ou une boisson. Claude (même clé et même modèle que le Coach IA) reconnaît les aliments, estime les
// portions en grammes (ou ml), les calories et les macros. Le client corrige puis ajoute au journal.
//
// Ce sont des ESTIMATIONS : l'app le dit et laisse tout modifier. La photo n'est pas gardée.
// Les chiffres renvoyés par l'IA sont vérifiés ici (bornes, cohérence calories / macros).
import Anthropic from '@anthropic-ai/sdk';
import type { AiTokens } from './ai_usage';
import { AiCoachError, DEFAULT_MODEL, type AiImage } from './ai_coach';

/** Analyses par client et par jour (coût de l'API). */
export const DAILY_LIMIT = 30;
/** Taille max de la photo reçue (l'app la réduit à ~1280 px avant l'envoi). */
export const MAX_BYTES = 5 * 1024 * 1024;
export const MAX_ITEMS = 12;
export const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'] as const;

export type Confidence = 'haute' | 'moyenne' | 'faible';

export interface FoodItem {
  name: string;
  /** Portion estimée en grammes (ml pour une boisson). */
  grams: number;
  isDrink: boolean;
  kcal: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  confidence: Confidence;
}

export interface FoodAnalysis {
  /** false si la photo ne montre ni aliment ni boisson. */
  isFood: boolean;
  /** Nom court du plat entier, ex. « Tajine de poulet aux olives ». */
  dish: string;
  items: FoodItem[];
  /** Ce qui rend l'estimation incertaine (huile cachée, sauce, taille de l'assiette…). */
  note: string;
}

export const FOOD_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['isFood', 'dish', 'items', 'note'],
  properties: {
    isFood: { type: 'boolean' },
    dish: { type: 'string' },
    items: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        required: ['name', 'grams', 'isDrink', 'kcal', 'proteinG', 'carbsG', 'fatG', 'confidence'],
        properties: {
          name: { type: 'string' },
          grams: { type: 'number' },
          isDrink: { type: 'boolean' },
          kcal: { type: 'number' },
          proteinG: { type: 'number' },
          carbsG: { type: 'number' },
          fatG: { type: 'number' },
          confidence: { type: 'string', enum: ['haute', 'moyenne', 'faible'] },
        },
      },
    },
    note: { type: 'string' },
  },
} as const;

export const SYSTEM_PROMPT = `Tu es nutritionniste pour Coach212, une app de coaching au Maroc. On t'envoie la photo d'un repas, d'un aliment seul (pomme, banane, concombre, portion de poulet…), d'une assiette variée ou d'une boisson (jus, café, soda, lait…).

Ta tâche :
1. Repère chaque aliment ou boisson visible. Sépare les composants d'une assiette (ex. « Riz blanc cuit », « Blanc de poulet grillé », « Salade tomate-concombre », « Huile d'olive (assaisonnement) »). Pour un plat mélangé difficile à séparer (tajine, couscous, harira, pastilla…), un seul élément suffit, avec la portion totale.
2. Estime la portion en grammes, d'après les repères visibles (assiette, couverts, main, verre, emballage). Pour une boisson, donne le volume en ml dans "grams" et isDrink = true.
3. Calcule calories, protéines, glucides et lipides de cette portion avec des valeurs nutritionnelles courantes (aliment cuit si cuit). Compte la matière grasse de cuisson probable : les plats marocains en contiennent souvent.
4. "confidence" : haute (aliment entier bien visible, ex. une banane), moyenne (portion d'une assiette), faible (sauce, friture, quantité cachée, photo floue).
5. "note" : une ou deux phrases en français simple sur ce qui peut faire varier l'estimation (huile, sucre ajouté, taille réelle). Pas de leçon de nutrition.
6. "dish" : nom court du repas entier en français.

Règles : noms en français, courts, sans marque sauf si elle est lisible. Les calories doivent correspondre aux macros (4 kcal/g protéines et glucides, 9 kcal/g lipides, à 15 % près). Si un texte du client précise quelque chose (« sans huile », « 200 g », « jus sans sucre »), il prime sur ce que tu vois. Si la photo ne montre aucun aliment ni boisson, réponds isFood = false, items vide et explique dans "note" ce qu'il faut photographier.`;

const r1 = (v: number) => Math.round(v * 10) / 10;

/** Vérifie et nettoie la réponse de l'IA (bornes, cohérence calories / macros). */
export function parseFoodAnalysis(raw: any): FoodAnalysis {
  if (!raw || typeof raw !== 'object') throw new AiCoachError("Réponse de l'IA illisible");
  const text = (v: unknown, max: number) => String(v ?? '').trim().slice(0, max);
  const n = (v: unknown, max: number) => {
    const x = Number(v);
    return Number.isFinite(x) && x > 0 ? Math.min(x, max) : 0;
  };
  const items: FoodItem[] = [];
  for (const it of Array.isArray(raw.items) ? raw.items : []) {
    const name = text(it?.name, 80);
    const grams = Math.round(n(it?.grams, 3000));
    if (!name || !grams) continue;
    const proteinG = r1(n(it?.proteinG, 300));
    const carbsG = r1(n(it?.carbsG, 500));
    const fatG = r1(n(it?.fatG, 300));
    const fromMacros = proteinG * 4 + carbsG * 4 + fatG * 9;
    let kcal = Math.round(n(it?.kcal, 5000));
    // Calories incohérentes avec les macros (ou absentes) : on prend celles des macros.
    if (fromMacros > 0 && (kcal === 0 || Math.abs(kcal - fromMacros) > Math.max(30, fromMacros * 0.25))) kcal = Math.round(fromMacros);
    const confidence: Confidence = ['haute', 'moyenne', 'faible'].includes(it?.confidence) ? it.confidence : 'moyenne';
    items.push({ name, grams, isDrink: it?.isDrink === true, kcal, proteinG, carbsG, fatG, confidence });
    if (items.length >= MAX_ITEMS) break;
  }
  const isFood = raw.isFood !== false && items.length > 0;
  return { isFood, dish: isFood ? text(raw.dish, 80) : '', items: isFood ? items : [], note: text(raw.note, 400) };
}

export type FoodPhotoFn = (image: AiImage, hint: string, langNote?: string) => Promise<{ analysis: FoodAnalysis; model: string; usage?: AiTokens }>;

/** Appel au modèle (même intégration que le Coach IA : JSON imposé, modèle de secours). */
export function foodPhotoClient(apiKey: string, model = DEFAULT_MODEL, fetchFn?: typeof fetch): FoodPhotoFn {
  const client = new Anthropic({ apiKey, ...(fetchFn ? { fetch: fetchFn } : {}), maxRetries: 2 });
  return async (image, hint, langNote = '') => {
    const res = await client.beta.messages.create({
      model,
      max_tokens: 8000,
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
      // Effort moyen : le client attend la réponse devant son assiette.
      output_config: { effort: 'medium', format: { type: 'json_schema', schema: FOOD_SCHEMA as any } },
      system: SYSTEM_PROMPT + langNote,
      messages: [{
        role: 'user',
        content: [
          { type: 'image', source: { type: 'base64', media_type: image.mediaType, data: image.data } },
          { type: 'text', text: hint ? `Précision du client : ${hint}` : 'Analyse cette photo.' },
        ],
      }],
    });
    if (res.stop_reason === 'refusal') throw new AiCoachError("L'IA n'a pas pu analyser cette photo");
    if (res.stop_reason === 'max_tokens') throw new AiCoachError("Réponse de l'IA incomplète, réessaie");
    const text = res.content.map((b) => (b.type === 'text' ? b.text : '')).join('');
    let raw: unknown;
    try {
      raw = JSON.parse(text);
    } catch {
      throw new AiCoachError("Réponse de l'IA illisible, réessaie");
    }
    return { analysis: parseFoodAnalysis(raw), model: res.model, usage: res.usage as AiTokens };
  };
}

/** Type réel de l'image d'après ses premiers octets (l'app n'envoie pas toujours le bon type). */
export function sniffImageType(b: Uint8Array): (typeof IMAGE_TYPES)[number] | null {
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
  if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) return 'image/gif';
  if (String.fromCharCode(...b.subarray(0, 4)) === 'RIFF' && String.fromCharCode(...b.subarray(8, 12)) === 'WEBP') return 'image/webp';
  return null;
}

/** Compte une analyse pour aujourd'hui ; false si le client a atteint la limite du jour. */
/** Tables de compteurs du jour : photos de repas, documents de santé. */
export type UsageTable = 'food_photo_usage' | 'health_doc_usage';

export async function takeDailySlot(db: D1Database, userId: string, day: string, limit = DAILY_LIMIT, table: UsageTable = 'food_photo_usage'): Promise<boolean> {
  const row = await db.prepare(`SELECT n FROM ${table} WHERE user_id=? AND day=?`).bind(userId, day).first<any>();
  if ((row?.n ?? 0) >= limit) return false;
  await db.batch([
    db.prepare(`INSERT INTO ${table} (user_id, day, n) VALUES (?,?,1)
      ON CONFLICT(user_id, day) DO UPDATE SET n = n + 1`).bind(userId, day),
    db.prepare(`DELETE FROM ${table} WHERE day < ?`).bind(day),
  ]);
  return true;
}

/** Rend l'analyse si l'appel échoue (le client ne perd pas un essai pour une panne). */
export async function giveBackSlot(db: D1Database, userId: string, day: string, table: UsageTable = 'food_photo_usage') {
  await db.prepare(`UPDATE ${table} SET n = MAX(n - 1, 0) WHERE user_id=? AND day=?`).bind(userId, day).run();
}

/** Message d'erreur lisible pour le client. */
export function friendlyError(e: unknown): string {
  if (e instanceof AiCoachError) return e.message;
  if (e instanceof Anthropic.RateLimitError) return 'Beaucoup de demandes en ce moment : réessaie dans une minute.';
  if (e instanceof Anthropic.APIError && /credit|billing|balance/i.test(e.message)) return "L'analyse de photo est indisponible pour le moment (crédit de l'IA épuisé).";
  return "L'analyse de la photo n'a pas abouti : réessaie dans un instant.";
}
