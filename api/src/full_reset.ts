// « Recommencer à zéro » (Mon compte) : le client efface TOUT ce qu'il a saisi pour repartir comme
// un nouvel inscrit. Au prochain chargement, l'app n'a plus de profil et rouvre le questionnaire
// d'accueil.
//
// - Effacé : profil (dossier personnel, santé, objectif, habitudes), tout le journal (repas, eau,
//   pas, sommeil, humeur), séances, charges et records, poids et mensurations, bilans, photos de
//   progression (fichiers compris, R2 ou D1), analyses importées, programme, plan de repas, cibles,
//   charges proposées, ajustements et discussion du Coach IA, alertes de forme.
// - Gardé : le compte lui-même (email, mot de passe, empreinte, nom, photo de visage), l'abonnement
//   et les paiements, le coach éventuel et la messagerie avec lui (elle appartient aussi au coach),
//   le parrainage et les compteurs d'usage du jour (sinon effacer servirait à les contourner).

type Db = D1Database;
export type FullResetEnv = { DB: Db; PHOTOS?: R2Bucket };

export type FullReset = { records: number; plans: number; files: number };

/** Tables dont toutes les lignes du client sont effacées (colonne `user_id`). */
export const FULL_RESET_TABLES = ['profiles', 'records', 'plans', 'ai_adjustments', 'ai_chat'] as const;

/** Clés des photos de progression du client (la photo de visage n'en fait pas partie). */
async function photoKeys(db: Db, uid: string): Promise<string[]> {
  const { results } = await db.prepare("SELECT data FROM records WHERE user_id=? AND kind='photo'").bind(uid).all<any>();
  const keys = new Set<string>();
  for (const r of results) {
    try {
      const k = JSON.parse(r.data)?.key;
      if (typeof k === 'string' && k) keys.add(k);
    } catch {}
  }
  return [...keys];
}

/** Efface toutes les données du client `uid` (un seul lot D1, tout ou rien ; les fichiers R2 avant). */
export async function resetAllData(env: FullResetEnv, uid: string): Promise<FullReset> {
  const db = env.DB;
  const keys = await photoKeys(db, uid);
  if (env.PHOTOS && keys.length) {
    for (let i = 0; i < keys.length; i += 1000) await env.PHOTOS.delete(keys.slice(i, i + 1000));
  }
  const s: D1PreparedStatement[] = [];
  for (const k of keys) s.push(db.prepare('DELETE FROM photo_blobs WHERE key=?').bind(k));
  const first = s.length;
  for (const t of FULL_RESET_TABLES) s.push(db.prepare(`DELETE FROM ${t} WHERE user_id=?`).bind(uid));
  s.push(db.prepare('DELETE FROM alerts WHERE client_id=?').bind(uid));
  const results = await db.batch(s);
  const changes = (i: number) => Number(results[first + i].meta?.changes ?? 0);
  return { records: changes(1), plans: changes(2), files: keys.length };
}
