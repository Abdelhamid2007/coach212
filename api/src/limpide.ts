// Analyse de produits par code-barres via l'API Limpide.
// La clé (secret LIMPIDE_API_KEY) reste dans le Worker : l'app n'appelle jamais Limpide directement.

export const LIMPIDE_BASE = 'https://limpide.bahajjiabdelhamid.workers.dev/api/v1';
export const BARCODE_RE = /^\d{8,14}$/;
export const MAX_BATCH = 20;
/** Produits analysés par client et par minute (le quota global de la clé est de 100). */
export const USER_LIMIT_PER_MIN = 40;
const CACHE_TTL_FOUND = 3 * 24 * 3600 * 1000;
/** Court : un produit absent peut être ajouté à Open Food Facts entre-temps. */
const CACHE_TTL_NOT_FOUND = 3600 * 1000;

export interface LimpideProfile {
  lang: 'fr' | 'en' | 'dar';
  mode: 'adulte' | 'sportif' | 'enfant' | 'senior';
  conditions: string[];
  allergies: string[];
  halal: true;
  /** Correspondances approximatives, à afficher au client. */
  approximations: string[];
}

// Allergènes Coach212 (enum Allergen) → valeurs Limpide
const ALLERGEN_MAP: Record<string, string[]> = {
  gluten: ['gluten'],
  lactose: ['milk'],
  oeuf: ['eggs'],
  arachide: ['peanuts'],
  fruitsCoque: ['nuts'],
  poisson: ['fish'],
  fruitsMer: ['crustaceans', 'molluscs'],
  sesame: ['sesame-seeds'],
  soja: ['soybeans'],
};

// Maladies Coach212 (enum Condition) → valeurs Limpide. thyroide : rien d'équivalent.
const CONDITION_MAP: Record<string, string[]> = {
  diabete: ['diabete'],
  hypertension: ['hypertension'],
  cholesterol: ['cholesterol'],
  coeliaque: ['coeliaque'],
  sii: ['sii'],
  reflux: ['estomac'],
  gastrite: ['estomac'],
  sopk: ['diabete'],
  retentionEau: ['hypertension'],
  grossesse: ['grossesse'],
  renal: ['renal'],
};

const APPROXIMATIONS: Record<string, string> = {
  sopk: 'SOPK : analysé comme une sensibilité au sucre (approximation, pas un diagnostic).',
  retentionEau: 'Rétention d\'eau : analysée via le sel, comme pour l\'hypertension (approximation).',
};

const LANGS = new Set(['fr', 'en', 'dar']);

/** Construit les paramètres Limpide à partir du profil Coach212 (JSON du formulaire d'accueil). */
export function profileToLimpide(profile: any, lang?: string): LimpideProfile {
  const p = profile && typeof profile === 'object' ? profile : {};
  const allergies = new Set<string>();
  const conditions = new Set<string>();
  const approximations: string[] = [];
  for (const a of Array.isArray(p.allergies) ? p.allergies : []) {
    for (const v of ALLERGEN_MAP[a] ?? []) allergies.add(v);
    if (a === 'lactose') conditions.add('lactose');
  }
  for (const c of Array.isArray(p.conditions) ? p.conditions : []) {
    for (const v of CONDITION_MAP[c] ?? []) conditions.add(v);
    if (c === 'coeliaque') allergies.add('gluten');
    if (APPROXIMATIONS[c]) approximations.push(APPROXIMATIONS[c]);
  }
  const age = typeof p.age === 'number' ? p.age : 30;
  const mode = age >= 65 ? 'senior' : age < 16 ? 'enfant' : 'sportif';
  return {
    lang: (lang && LANGS.has(lang) ? lang : 'fr') as LimpideProfile['lang'],
    mode,
    conditions: [...conditions].sort(),
    allergies: [...allergies].sort(),
    halal: true,
    approximations,
  };
}

function profileKey(p: LimpideProfile) {
  return `${p.lang}|${p.mode}|${p.conditions.join(',')}|${p.allergies.join(',')}|h`;
}

export class LimpideError extends Error {
  constructor(public status: number, public code: string, message: string) {
    super(message);
  }
}

/** Erreur Limpide → réponse claire pour l'app (la clé et les détails techniques ne sortent jamais). */
function toAppError(status: number, code: string | undefined): LimpideError {
  if (status === 429) return new LimpideError(429, 'rate_limited', 'Trop de scans en même temps, réessaie dans une minute.');
  if (status === 404) return new LimpideError(404, 'not_found', 'Produit inconnu des bases Open Food Facts.');
  if (status === 400) return new LimpideError(400, code || 'bad_request', 'Code-barres invalide.');
  if (status === 401 || status === 403) return new LimpideError(503, 'unavailable', 'Analyse des produits indisponible (configuration).');
  return new LimpideError(502, 'upstream', 'Analyse indisponible pour le moment, réessaie.');
}

type Fetch = typeof fetch;

/**
 * Coach212 et Limpide sont deux Workers du même compte Cloudflare : un fetch direct vers *.workers.dev
 * est bloqué (erreur 1042, 404). On passe donc par la liaison de service LIMPIDE quand elle existe.
 */
function limpideFetch(env: ScanEnv, f?: Fetch): Fetch {
  if (f) return f;
  const binding = env.LIMPIDE;
  if (binding && !env.LIMPIDE_URL) return ((url: string, init?: RequestInit) => binding.fetch(url, init)) as Fetch;
  return fetch;
}

async function callLimpide(env: ScanEnv, key: string, path: string, init: RequestInit = {}, f?: Fetch): Promise<any> {
  const res = await limpideFetch(env, f)(`${env.LIMPIDE_URL || LIMPIDE_BASE}${path}`, {
    ...init,
    headers: { ...(init.headers as Record<string, string> | undefined), Authorization: `Bearer ${key}`, Accept: 'application/json' },
  });
  const body: any = await res.json().catch(() => null);
  if (!res.ok && !res.headers.has('x-limpide-api')) {
    // Une vraie réponse Limpide porte toujours cet en-tête : sinon c'est Cloudflare (ex. erreur 1042),
    // et un 404 ne veut pas dire « produit inconnu » (donc rien en cache).
    console.warn(`Réponse non Limpide ${res.status} ${path.split('?')[0]} (liaison de service LIMPIDE absente ?)`);
    throw new LimpideError(502, 'upstream', 'Analyse indisponible pour le moment, réessaie.');
  }
  if (!res.ok) {
    // Visible avec « wrangler tail » (jamais la clé).
    console.warn(`Limpide ${res.status} ${path.split('?')[0]} : ${body?.error?.code ?? ''} ${body?.error?.message ?? ''}`);
    throw toAppError(res.status, body?.error?.code);
  }
  return body;
}

function limpideQuery(p: LimpideProfile) {
  const q = new URLSearchParams({ lang: p.lang, mode: p.mode, halal: 'true' });
  if (p.conditions.length) q.set('conditions', p.conditions.join(','));
  if (p.allergies.length) q.set('allergies', p.allergies.join(','));
  return q.toString();
}

// ---------- Cache D1 ----------
async function cacheGet(db: D1Database, keys: string[], now: number): Promise<Map<string, any>> {
  const out = new Map<string, any>();
  if (!keys.length) return out;
  const { results } = await db.prepare(`SELECT key, data FROM limpide_cache WHERE expires_at > ? AND key IN (${keys.map(() => '?').join(',')})`)
    .bind(now, ...keys).all<any>();
  for (const r of results) out.set(r.key, JSON.parse(r.data));
  return out;
}

function cachePut(db: D1Database, key: string, product: any, now: number) {
  const ttl = product?.found === false ? CACHE_TTL_NOT_FOUND : CACHE_TTL_FOUND;
  return db.prepare('INSERT OR REPLACE INTO limpide_cache (key, data, expires_at) VALUES (?,?,?)').bind(key, JSON.stringify(product), now + ttl);
}

function cacheCleanup(db: D1Database, now: number) {
  return db.prepare('DELETE FROM limpide_cache WHERE expires_at < ?').bind(now);
}

/** Compte `n` analyses pour ce client ; refuse au-delà de USER_LIMIT_PER_MIN par minute. */
async function consume(db: D1Database, userId: string, n: number, now: number) {
  if (n <= 0) return;
  const minute = Math.floor(now / 60000);
  const row = await db.prepare('SELECT n FROM limpide_usage WHERE user_id=? AND minute=?').bind(userId, minute).first<any>();
  if ((row?.n ?? 0) + n > USER_LIMIT_PER_MIN) throw toAppError(429, 'rate_limited');
  await db.batch([
    db.prepare(`INSERT INTO limpide_usage (user_id, minute, n) VALUES (?,?,?)
      ON CONFLICT(user_id, minute) DO UPDATE SET n = n + excluded.n`).bind(userId, minute, n),
    db.prepare('DELETE FROM limpide_usage WHERE minute < ?').bind(minute - 5),
  ]);
}

export interface ScanEnv {
  DB: D1Database;
  LIMPIDE_API_KEY?: string;
  /** Facultatif, pour le développement local : autre adresse de l'API Limpide. */
  LIMPIDE_URL?: string;
  /** Liaison de service vers le Worker « limpide » (wrangler.toml). */
  LIMPIDE?: { fetch: (input: string, init?: RequestInit) => Promise<Response> };
}

function requireKey(env: ScanEnv) {
  if (!env.LIMPIDE_API_KEY) throw new LimpideError(503, 'unavailable', 'Analyse des produits pas encore configurée (clé LIMPIDE_API_KEY manquante).');
  return env.LIMPIDE_API_KEY;
}

/** Analyse un produit pour un client (avec cache). */
export async function scanOne(env: ScanEnv, userId: string, code: string, profile: LimpideProfile, f?: Fetch, now = Date.now(), refresh = false) {
  if (!BARCODE_RE.test(code)) throw new LimpideError(400, 'invalid_barcode', 'Code-barres invalide (8 à 14 chiffres).');
  const key = requireKey(env);
  const cacheKey = `${code}|${profileKey(profile)}`;
  // « Réessayer » ignore le cache pour redemander à Limpide.
  const cached = refresh ? undefined : (await cacheGet(env.DB, [cacheKey], now)).get(cacheKey);
  if (cached) {
    if (cached.found === false) throw toAppError(404, 'not_found');
    return cached;
  }
  await consume(env.DB, userId, 1, now);
  try {
    const product = await callLimpide(env, key, `/products/${code}?${limpideQuery(profile)}`, {}, f);
    await env.DB.batch([cachePut(env.DB, cacheKey, product, now), cacheCleanup(env.DB, now)]);
    return product;
  } catch (e) {
    if (e instanceof LimpideError && e.code === 'not_found') await cachePut(env.DB, cacheKey, { code, found: false }, now).run();
    throw e;
  }
}

/** Analyse un panier (jusqu'à 20 codes, doublons retirés), avec cache, dans l'ordre demandé. */
export async function scanBatch(env: ScanEnv, userId: string, codes: string[], profile: LimpideProfile, f?: Fetch, now = Date.now()) {
  const unique = [...new Set(codes)];
  if (!unique.length || unique.length > MAX_BATCH) throw new LimpideError(400, 'too_many', `Entre 1 et ${MAX_BATCH} codes-barres.`);
  if (unique.some((c) => !BARCODE_RE.test(c))) throw new LimpideError(400, 'invalid_barcode', 'Code-barres invalide (8 à 14 chiffres).');
  const key = requireKey(env);
  const pk = profileKey(profile);
  const cached = await cacheGet(env.DB, unique.map((c) => `${c}|${pk}`), now);
  const missing = unique.filter((c) => !cached.has(`${c}|${pk}`));
  const byCode = new Map<string, any>(unique.filter((c) => cached.has(`${c}|${pk}`)).map((c) => [c, cached.get(`${c}|${pk}`)]));
  if (missing.length) {
    await consume(env.DB, userId, missing.length, now);
    const { lang, mode, conditions, allergies, halal } = profile;
    const body = await callLimpide(env, key, '/products/batch', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ barcodes: missing, profile: { lang, mode, conditions, allergies, halal } }),
    }, f);
    const puts: D1PreparedStatement[] = [];
    for (const p of Array.isArray(body?.products) ? body.products : []) {
      if (!p || typeof p.code !== 'string') continue;
      // Une erreur passagère (upstream…) n'est pas gardée en cache.
      const item = p.found === false ? { code: p.code, found: false, error: p.error ?? null } : p;
      byCode.set(p.code, item);
      if (p.found !== false || p.error?.code === 'not_found') puts.push(cachePut(env.DB, `${p.code}|${pk}`, item, now));
    }
    if (puts.length) await env.DB.batch([...puts, cacheCleanup(env.DB, now)]);
  }
  return unique.map((c) => byCode.get(c) ?? { code: c, found: false, error: { code: 'upstream', message: 'Pas de réponse pour ce produit.' } });
}

// ---------- Alerte et résumé du panier ----------
export type AlertLevel = 'rouge' | 'orange' | null;

const ALLERGEN_FR: Record<string, string> = {
  gluten: 'gluten', milk: 'lait', eggs: 'œuf', peanuts: 'arachide', nuts: 'fruits à coque', fish: 'poisson',
  crustaceans: 'crustacés', molluscs: 'mollusques', 'sesame-seeds': 'sésame', soybeans: 'soja', celery: 'céleri',
  mustard: 'moutarde', 'sulphur-dioxide-and-sulphites': 'sulfites', lupin: 'lupin',
};
const fr = (codes: string[]) => codes.map((c) => ALLERGEN_FR[c] ?? c).join(', ');

/** Alerte à afficher pour un produit : rouge si à éviter, allergène du client ou non halal ; orange si modération ou douteux. */
export function productAlert(p: any): { level: AlertLevel; reasons: string[] } {
  if (!p || p.found === false) return { level: null, reasons: [] };
  let level: AlertLevel = null;
  const red = () => { level = 'rouge'; };
  const orange = () => { if (level !== 'rouge') level = 'orange'; };
  // Les raisons de Limpide d'abord (déjà personnalisées) ; nos lignes seulement pour ce qu'elles ne couvrent pas.
  const verdictReasons: string[] = (p.verdict?.reasons ?? []).filter((r: unknown) => typeof r === 'string' && r.trim());
  const reasons = [...verdictReasons];
  const mentions = (re: RegExp) => verdictReasons.some((r) => re.test(r));
  const allergens: string[] = p.allergens?.matching_user?.contains ?? [];
  const traces: string[] = p.allergens?.matching_user?.traces ?? [];
  if (allergens.length) {
    red();
    if (!mentions(/allerg/i)) reasons.push(`Contient un allergène à éviter : ${fr(allergens)}.`);
  }
  if (traces.length) {
    orange();
    if (!mentions(/trace/i)) reasons.push(`Traces possibles d'allergène : ${fr(traces)}.`);
  }
  const halalWhy = () => (p.halal.reasons ?? []).join(' ') || p.halal.label || '';
  if (p.halal?.status === 'not_halal') {
    red();
    if (!mentions(/halal/i)) reasons.push(`Non halal : ${halalWhy()}`.trim());
  } else if (p.halal?.status === 'doubtful') {
    orange();
    if (!mentions(/halal/i)) reasons.push(`Halal douteux : ${halalWhy()}`.trim());
  }
  if (p.verdict?.level === 'eviter') red();
  else if (p.verdict?.level === 'moderation') orange();
  if (level && !reasons.length && p.verdict?.title) reasons.push(p.verdict.title);
  return { level, reasons };
}

/** Résumé de la qualité d'un panier analysé. */
export function summarizeBasket(products: any[]) {
  const found = products.filter((p) => p && p.found !== false && p.kind !== 'cosmetic');
  const scores = found.map((p) => p.score).filter((s): s is number => typeof s === 'number');
  const ratings = { excellent: 0, bon: 0, mediocre: 0, mauvais: 0 } as Record<string, number>;
  for (const p of found) if (p.rating in ratings) ratings[p.rating]++;
  const item = (p: any) => ({ code: p.code, name: p.name ?? p.code, ...productAlert(p) });
  return {
    count: products.length,
    analysed: found.length,
    averageScore: scores.length ? Math.round(scores.reduce((a, b) => a + b, 0) / scores.length) : null,
    ratings,
    avoid: found.filter((p) => productAlert(p).level === 'rouge').map(item),
    moderation: found.filter((p) => productAlert(p).level === 'orange').map(item),
    ultraProcessed: found.filter((p) => p.nova === 4).map((p) => ({ code: p.code, name: p.name ?? p.code })),
    notHalal: found.filter((p) => p.halal?.status === 'not_halal').map((p) => ({ code: p.code, name: p.name ?? p.code })),
    doubtfulHalal: found.filter((p) => p.halal?.status === 'doubtful').map((p) => ({ code: p.code, name: p.name ?? p.code })),
    allergens: [...new Set(found.flatMap((p) => p.allergens?.matching_user?.contains ?? []))].map((c) => ALLERGEN_FR[c] ?? c),
    notFound: products.filter((p) => !p || p.found === false).map((p) => p?.code),
    nonFood: products.filter((p) => p?.kind === 'cosmetic').map((p) => ({ code: p.code, name: p.name ?? p.code })),
  };
}
