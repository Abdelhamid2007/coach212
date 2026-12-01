// Parrainage : code personnel du client, jours offerts au parrain et au filleul.

/** Jours de Coach IA offerts à chacun quand un ami s'inscrit avec le code. */
export const REFERRAL_DAYS = 7;
/** Plafond des jours gagnés par parrainage (le filleul reçoit toujours les siens). */
export const REFERRAL_MAX_DAYS = 90;

// Sans 0/O ni 1/I/L, pour un code facile à dicter.
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

export function newCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  return Array.from(bytes, (b) => ALPHABET[b % ALPHABET.length]).join('');
}

export function normalizeCode(v: unknown): string {
  return String(v ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 12);
}

/** Code du client (créé à la première demande). */
export async function referralCode(db: D1Database, userId: string): Promise<string> {
  const row = await db.prepare('SELECT referral_code FROM users WHERE id=?').bind(userId).first<any>();
  if (row?.referral_code) return row.referral_code;
  for (let i = 0; i < 5; i++) {
    const code = newCode();
    try {
      const r = await db.prepare('UPDATE users SET referral_code=? WHERE id=? AND referral_code IS NULL').bind(code, userId).run();
      if (r.meta.changes) return code;
      const again = await db.prepare('SELECT referral_code FROM users WHERE id=?').bind(userId).first<any>();
      if (again?.referral_code) return again.referral_code;
    } catch {
      // Code déjà pris : on en tire un autre.
    }
  }
  throw new Error('Code de parrainage indisponible');
}

/** Nouvel inscrit avec un code : jours offerts au filleul et au parrain (dans la limite du plafond). */
export async function applyReferral(db: D1Database, newUserId: string, code: unknown): Promise<boolean> {
  const c = normalizeCode(code);
  if (!c) return false;
  const sponsor = await db.prepare("SELECT id, bonus_days FROM users WHERE referral_code=? AND role='client'").bind(c).first<any>();
  if (!sponsor || sponsor.id === newUserId) return false;
  const invited = await db.prepare('SELECT COUNT(*) AS n FROM users WHERE referred_by=?').bind(sponsor.id).first<any>();
  const earned = Number(invited?.n ?? 0) * REFERRAL_DAYS;
  const gain = Math.max(0, Math.min(REFERRAL_DAYS, REFERRAL_MAX_DAYS - earned));
  await db.batch([
    db.prepare('UPDATE users SET referred_by=?, bonus_days=bonus_days+? WHERE id=?').bind(sponsor.id, REFERRAL_DAYS, newUserId),
    db.prepare('UPDATE users SET bonus_days=bonus_days+? WHERE id=?').bind(gain, sponsor.id),
  ]);
  return true;
}

export async function referralInfo(db: D1Database, userId: string) {
  const code = await referralCode(db, userId);
  const u = await db.prepare('SELECT bonus_days FROM users WHERE id=?').bind(userId).first<any>();
  const invited = await db.prepare('SELECT COUNT(*) AS n FROM users WHERE referred_by=?').bind(userId).first<any>();
  return { code, invited: Number(invited?.n ?? 0), bonusDays: Number(u?.bonus_days ?? 0), daysPerFriend: REFERRAL_DAYS };
}
