// Langues de l'app (réglage « Langue » de Mon compte). Le français reste la langue de référence.
export const LANGS = ['fr', 'ar', 'en'] as const;
export type Lang = (typeof LANGS)[number];

export function parseLang(v: unknown): Lang {
  return (LANGS as readonly string[]).includes(v as string) ? (v as Lang) : 'fr';
}

/** Consigne ajoutée aux prompts de l'IA pour écrire dans la langue du client. */
export function langInstruction(lang: Lang): string {
  if (lang === 'ar') {
    return "\n\nLANGUE : le client utilise l'app en arabe. Écris TOUS les textes destinés au client (y compris les noms d'aliments, de plats et les notes) en arabe standard moderne simple, compréhensible au Maroc. Garde les valeurs techniques du JSON (identifiants, énumérations, nombres) telles quelles.";
  }
  if (lang === 'en') {
    return "\n\nLANGUAGE: the client uses the app in English. Write ALL client-facing text (including food and dish names and notes) in simple English. Keep the JSON technical values (ids, enums, numbers) unchanged.";
  }
  return '';
}
