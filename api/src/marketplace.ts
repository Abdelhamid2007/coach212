// Marketplace : annuaire des coachs, choix du coach (IA ou humain) et avis vérifiés.
// Fonctions pures, testées sans base de données.

import type { PageData } from './vitrine';

export const SPECIALTIES = [
  'Perte de poids',
  'Prise de muscle',
  'Remise en forme',
  'Femmes',
  'Post-grossesse',
  'Ramadan',
  'Nutrition',
  'Préparation compétition',
  'Seniors',
  'Rééducation / reprise',
] as const;
export const LANGUAGES = ['Darija', 'Français', 'Arabe', 'Anglais', 'Amazigh', 'Espagnol'] as const;
export const MODES = ['en_ligne', 'presentiel'] as const;

/** Durée de suivi minimale avant de pouvoir noter un coach. */
export const REVIEW_MIN_DAYS = 14;
/** Un ancien client peut encore noter pendant cette durée après avoir quitté le coach. */
export const REVIEW_AFTER_LEAVE_DAYS = 90;
/** Le client est invité à noter une fois, après ce nombre de jours de suivi. */
export const REVIEW_PROMPT_DAYS = 30;
/** En dessous de ce nombre d'avis, le coach est « Nouveau ». */
export const NEW_COACH_REVIEWS = 3;
/** Moyenne bayésienne : poids et note « a priori » (évite qu'un seul 5 étoiles passe devant tout le monde). */
export const PRIOR_WEIGHT = 5;
export const PRIOR_MEAN = 4;
export const COMMENT_MAX = 500;

export type Listing = { specialties: string[]; languages: string[]; modes: string[] };

const pickList = (v: unknown, allowed: readonly string[]) =>
  Array.isArray(v) ? [...new Set(v.filter((x): x is string => typeof x === 'string' && allowed.includes(x)))] : [];

/** Profil annuaire envoyé par le coach : seulement des valeurs connues. */
export function cleanListing(b: any): Listing {
  return {
    specialties: pickList(b?.specialties, SPECIALTIES).slice(0, 5),
    languages: pickList(b?.languages, LANGUAGES),
    modes: pickList(b?.modes, MODES),
  };
}

export function parseListing(raw: string | null | undefined): Listing {
  try {
    return cleanListing(raw ? JSON.parse(raw) : {});
  } catch {
    return cleanListing({});
  }
}

/** Prix « à partir de » : la formule la moins chère de la page de vente (en DH). */
export function priceFrom(page: Pick<PageData, 'offers'>): number | null {
  const prices = page.offers.map((o) => o.price).filter((p): p is number => p != null && p > 0);
  return prices.length ? Math.min(...prices) : null;
}

/** Ce qui manque au coach pour apparaître dans l'annuaire (liste vide = visible). */
export function listingMissing(x: {
  wantsListed: boolean;
  published: boolean;
  hasPhoto: boolean;
  priceFrom: number | null;
  canGrow: boolean;
  hiddenByAdmin: boolean;
}): string[] {
  const out: string[] = [];
  if (!x.wantsListed) out.push('Active « Apparaître dans l\'annuaire »');
  if (!x.published) out.push('Publie ta page de vente');
  if (x.priceFrom == null) out.push('Ajoute au moins une formule avec un prix');
  if (!x.hasPhoto) out.push('Ajoute ta photo de profil ou ton logo');
  if (!x.canGrow) out.push('Ton abonnement Coach212 doit être actif (ou en essai)');
  if (x.hiddenByAdmin) out.push('Ton profil a été masqué par Coach212 : contacte-nous');
  return out;
}

/** Note de classement : moyenne bayésienne. */
export function rankScore(avg: number | null, count: number) {
  const sum = (avg ?? 0) * count;
  return (sum + PRIOR_MEAN * PRIOR_WEIGHT) / (count + PRIOR_WEIGHT);
}

export function roundRating(avg: number | null) {
  return avg == null ? null : Math.round(avg * 10) / 10;
}

export type Link = { started_at: string; ended_at: string | null };

/** Jours de suivi cumulés avec un coach (tous les passages), à une date donnée. */
export function followedDays(links: Link[], today: string) {
  const day = (s: string) => Date.parse(s.slice(0, 10) + 'T00:00:00Z');
  return links.reduce((n, l) => n + Math.max(0, Math.round((day(l.ended_at ?? today) - day(l.started_at)) / 86400000)), 0);
}

/**
 * Le client peut-il noter ce coach ? Il faut l'avoir suivi au moins 14 jours (ou avoir un paiement
 * confirmé), et être encore son client ou l'avoir quitté depuis moins de 90 jours.
 */
export function reviewEligibility(links: Link[], paid: boolean, today: string): { ok: boolean; reason?: string; days: number } {
  const days = followedDays(links, today);
  if (!links.length) return { ok: false, reason: 'Seuls les clients de ce coach peuvent laisser un avis.', days };
  const current = links.some((l) => !l.ended_at);
  const lastEnd = links.map((l) => l.ended_at ?? today).sort().at(-1)!;
  const since = Math.round((Date.parse(today + 'T00:00:00Z') - Date.parse(lastEnd.slice(0, 10) + 'T00:00:00Z')) / 86400000);
  if (!current && since > REVIEW_AFTER_LEAVE_DAYS) return { ok: false, reason: 'Tu as quitté ce coach il y a plus de 90 jours.', days };
  if (days < REVIEW_MIN_DAYS && !paid) {
    return { ok: false, reason: `Tu pourras noter ton coach après ${REVIEW_MIN_DAYS} jours de suivi (encore ${REVIEW_MIN_DAYS - days} j).`, days };
  }
  return { ok: true, days };
}

/** Avis envoyé par le client : note entière de 1 à 5, commentaire facultatif. */
export function cleanReview(b: any): { rating: number; comment: string } | string {
  const rating = Number(b?.rating);
  if (!Number.isInteger(rating) || rating < 1 || rating > 5) return 'Choisis une note de 1 à 5 étoiles.';
  const comment = typeof b?.comment === 'string' ? b.comment.replace(/\s+\n/g, '\n').trim().slice(0, COMMENT_MAX) : '';
  return { rating, comment };
}

/** Nom affiché sous un avis : prénom + initiale du nom (« Sara A. »). */
export function reviewerName(full: string) {
  const parts = String(full || '').trim().split(/\s+/).filter(Boolean);
  if (!parts.length) return 'Client';
  return parts.length > 1 ? `${parts[0]} ${parts.at(-1)![0].toUpperCase()}.` : parts[0];
}

/** « suivi 3 mois », « suivi 2 semaines »… */
export function followedLabel(days: number) {
  if (days >= 60) return `suivi ${Math.round(days / 30)} mois`;
  if (days >= 28) return 'suivi 1 mois';
  if (days >= 14) return `suivi ${Math.floor(days / 7)} semaines`;
  return 'suivi récent';
}

export type DirectoryFilters = { q?: string; specialty?: string; city?: string; mode?: string; maxPrice?: number | null };

export type DirectoryEntry = {
  id: string;
  name: string;
  city: string;
  headline: string;
  listing: Listing;
  priceFrom: number | null;
  rating: number | null;
  reviews: number;
  createdAt: string;
};

const fold = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

export function matches(e: DirectoryEntry, f: DirectoryFilters) {
  if (f.specialty && !e.listing.specialties.includes(f.specialty)) return false;
  if (f.mode && !e.listing.modes.includes(f.mode)) return false;
  if (f.city && !fold(e.city).includes(fold(f.city))) return false;
  if (f.maxPrice != null && (e.priceFrom == null || e.priceFrom > f.maxPrice)) return false;
  if (f.q) {
    const hay = fold([e.name, e.headline, e.city, ...e.listing.specialties].join(' '));
    if (!fold(f.q).split(/\s+/).filter(Boolean).every((w) => hay.includes(w))) return false;
  }
  return true;
}

/**
 * Ordre de l'annuaire : meilleur score bayésien d'abord. Les coachs « Nouveau » (moins de 3 avis)
 * sont glissés tous les 3 rangs, dans un ordre qui change chaque jour, pour qu'ils aient leur chance.
 */
export function sortDirectory(list: DirectoryEntry[], seed: string, sort: 'score' | 'price' = 'score'): DirectoryEntry[] {
  if (sort === 'price') return [...list].sort((a, b) => (a.priceFrom ?? Infinity) - (b.priceFrom ?? Infinity) || a.name.localeCompare(b.name));
  const rated = list.filter((e) => e.reviews >= NEW_COACH_REVIEWS)
    .sort((a, b) => rankScore(b.rating, b.reviews) - rankScore(a.rating, a.reviews) || b.reviews - a.reviews || a.name.localeCompare(b.name));
  const fresh = list.filter((e) => e.reviews < NEW_COACH_REVIEWS)
    .sort((a, b) => hash(seed + a.id) - hash(seed + b.id));
  const out: DirectoryEntry[] = [];
  while (rated.length || fresh.length) {
    out.push(...rated.splice(0, 2));
    if (fresh.length) out.push(fresh.shift()!);
  }
  return out;
}

function hash(s: string) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}
