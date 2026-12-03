// « Recommencer à zéro » (Mon compte) : le client efface ses données sportives pour repartir du début.
//
// - Effacé : repas notés (journal alimentaire) et repas cochés « mangé », séances faites (séries,
//   charges, records, courbes), poids et mensurations (et le % de masse grasse calculé avec),
//   poids noté dans les bilans, charges prescrites par le Coach IA d'après les séances.
// - Gardé : compte, abonnement, coach, profil (formulaire d'accueil), programme et remplacements
//   d'exercices gardés, plan de repas, eau, pas, sommeil, bilans (sans le poids), photos de
//   progression, messages et Coach IA.

type Db = D1Database;

/** Types d'enregistrements effacés en entier. */
export const SPORT_RECORD_KINDS = ['food', 'session', 'measurement'] as const;

/** Champs retirés du journal de chaque jour (le reste du journal est gardé). */
export const SPORT_DAYLOG_FIELDS = ['mealsEaten', 'workoutDone', 'workout', 'swaps'] as const;

export type SportReset = { records: number; days: number };

/** Efface les données sportives du client `uid`, en un seul lot (tout ou rien). */
export async function resetSportData(db: Db, uid: string): Promise<SportReset> {
  const kinds = SPORT_RECORD_KINDS.map(() => '?').join(',');
  const paths = SPORT_DAYLOG_FIELDS.map((f) => `'$.${f}'`).join(',');
  const results = await db.batch([
    db.prepare(`DELETE FROM records WHERE user_id=? AND kind IN (${kinds})`).bind(uid, ...SPORT_RECORD_KINDS),
    db.prepare(`UPDATE records SET data=json_remove(data,${paths}), updated_at=datetime('now') WHERE user_id=? AND kind='daylog' AND json_valid(data)
      AND (${SPORT_DAYLOG_FIELDS.map((f) => `json_type(data,'$.${f}') IS NOT NULL`).join(' OR ')})`).bind(uid),
    db.prepare(`UPDATE records SET data=json_remove(data,'$.weight'), updated_at=datetime('now') WHERE user_id=? AND kind='checkin' AND json_valid(data) AND json_type(data,'$.weight') IS NOT NULL`).bind(uid),
    db.prepare(`DELETE FROM plans WHERE user_id=? AND kind='loads'`).bind(uid),
  ]);
  return { records: Number(results[0].meta?.changes ?? 0), days: Number(results[1].meta?.changes ?? 0) };
}
