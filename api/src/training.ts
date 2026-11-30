// Système d'entraînement choisi par le coach pour un client (mêmes noms que TrainingSplit dans l'app).
export const TRAINING_SPLITS = ['auto', 'fullBody', 'upperLower', 'ppl', 'pplArms', 'broSplit'] as const;
export type TrainingSplit = (typeof TRAINING_SPLITS)[number];

/** Valeur reçue de l'app : le nom exact d'un système, sinon null (requête refusée). */
export function parseSplit(v: unknown): TrainingSplit | null {
  return typeof v === 'string' && (TRAINING_SPLITS as readonly string[]).includes(v) ? (v as TrainingSplit) : null;
}

/** Valeur lue en base : inconnue ou vide = automatique. */
export function storedSplit(v: unknown): TrainingSplit {
  return parseSplit(v) ?? 'auto';
}
