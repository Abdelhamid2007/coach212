#!/usr/bin/env node
// Cherche, pour chaque exercice, un YouTube Short (60 s max) avec animation 3D anatomique,
// via l'API YouTube Data v3, et écrit un JSON propre.
//
//   node tool/shorts/find_shorts.mjs                  # tous les exercices de tool/shorts/exercises.json
//   node tool/shorts/find_shorts.mjs --only squat,dc_barre
//   node tool/shorts/find_shorts.mjs --apply          # écrit aussi app/lib/core/exercise_shorts.dart
//
// Les exercices qui ont déjà une vidéo dans tool/shorts/exercise_shorts.json sont gardés ;
// --refresh les recherche à nouveau. Pour écarter une vidéo après relecture : mets youtube_video_id à null
// et ajoute son id dans rejected_ids de l'exercice, puis relance.
//
// Options : --input <fichier.json>  --out <fichier.json>  --only <ids>  --apply  --refresh  --no-cache
// La clé se lit dans YOUTUBE_API_KEY (variable d'environnement ou fichier .env à la racine du dépôt).
// Aucune dépendance : Node 22 suffit.
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');

// ---------------------------------------------------------------- règles de recherche

/** Requêtes par ordre de priorité. */
export const queryTemplates = [
  (n) => `${n} 3d muscle anatomy animation shorts`,
  (n) => `${n} muscle activation 3d animation`,
  (n) => `${n} anatomy in motion`,
];

/** Chaînes de référence (score de priorité élevé). Comparaison sans casse ni ponctuation. */
export const preferredChannels = ['Exercise Corrector', 'Muscle & Motion', 'Muscle and Motion', 'FitToon Gym', 'FitToon', 'Workout Express'];

export const MAX_SECONDS = 60;
/** En dessous, c'est souvent un extrait de 3 s sans démonstration complète. */
export const MIN_SECONDS = 5;

/**
 * Variantes d'un mouvement : si le titre en cite une qui n'est pas dans le nom de l'exercice,
 * c'est probablement un autre exercice (« Pistol squat » pour « Squat », « Pec deck » pour « Cable fly »).
 */
const variantWords = [
  'pistol', 'lateral', 'side', 'single leg', 'single arm', 'one arm', 'reverse', 'decline', 'incline', 'sumo', 'front',
  'hack', 'smith', 'cable', 'machine', 'band', 'barbell', 'dumbbell', 'kettlebell', 'seated', 'lying', 'standing',
  'hanging', 'jump', 'close grip', 'wide grip', 'pec deck', 'split', 'bulgarian', 'goblet', 'lunge', 'diamond', 'pike',
  'hammer', 'preacher', 'rope', 'rear delt', 'high row',
];

/** Vidéos qui parlent de l'exercice sans bien le montrer (comparaisons, erreurs, bienfaits). */
const offTopic = [/\bvs\.?\b|\bversus\b/i, /\bmistakes?\b|\bavoid\b|\bstop doing\b|\bdangerous\b/i, /\bvariations?\b/i, /\bbenefits?\b/i, /\bday \d+\b/i];

/** Vlogs, compilations, face caméra : titres à écarter. */
const excluded = [
  /\b(top|best)\s*\d+/i,
  /\b\d+\s*(best\s+)?(exercises?|exercices?|moves?|variations?|mistakes?|tips?)\b/i,
  /\bcompilation\b/i,
  /\bvlog\b/i,
  /\bfull\s+(body\s+)?(workout|routine|day)\b/i,
  /\b(workout|training)\s+routine\b/i,
  /\bday in (my|the) life\b/i,
  /\bwhat i eat\b/i,
  /\b(podcast|reaction|prank|transformation)\b/i,
];

/** Indices d'une animation anatomique dans le titre, la description ou les tags. */
const animationHints = [/\b3\s?d\b/i, /\banatom/i, /\banimat/i, /\bmuscles?\s+(worked|activation|activated|used|involved|targeted)\b/i, /\bin motion\b/i];

// ---------------------------------------------------------------- fonctions pures (testées)

/** Durée ISO 8601 (PT1M5S) en secondes. */
export function isoDurationSeconds(iso) {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec(iso ?? '');
  if (!m) return Infinity;
  const [, d, h, min, s] = m.map((x) => Number(x ?? 0));
  return d * 86400 + h * 3600 + min * 60 + s;
}

const normalize = (s) =>
  ` ${(s ?? '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/&/g, ' and ')
    .replace(/(push|pull|sit|chin)[\s-]?(up)s?\b/g, '$1 up')
    .replace(/pull\s?downs?\b/g, 'pulldown')
    .replace(/[^a-z0-9]+/g, ' ')
    .split(' ')
    .filter(Boolean)
    .map((w) => (w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? w.slice(0, -1) : w))
    .join(' ')} `;

const filler = new Set(['exercise', 'the', 'a', 'and', 'with']);

/** Part des mots du nom (ou d'un alias) présents dans le texte, de 0 à 1. */
export function nameMatch(text, names) {
  const t = normalize(text);
  let best = 0;
  for (const n of names) {
    const words = normalize(n).trim().split(' ').filter((w) => !filler.has(w));
    if (!words.length) continue;
    const hit = words.filter((w) => t.includes(` ${w} `)).length / words.length;
    best = Math.max(best, hit);
  }
  return best;
}

export function isPreferredChannel(title) {
  const t = normalize(title).trim();
  return preferredChannels.some((c) => t.includes(normalize(c).trim()));
}

export function isExcluded(title) {
  return excluded.some((r) => r.test(title ?? ''));
}

/**
 * Note une vidéo (réponse videos.list) pour un exercice. Renvoie null si elle est écartée.
 * @param {object} video  ressource YouTube (snippet, contentDetails, status, statistics)
 * @param {{name_en: string, aliases_en?: string[]}} exercise
 * @param {number} queryIndex  0 = requête principale
 */
export function scoreVideo(video, exercise, queryIndex = 0) {
  const sn = video.snippet ?? {};
  const seconds = isoDurationSeconds(video.contentDetails?.duration);
  if (seconds > MAX_SECONDS || seconds < MIN_SECONDS) return null;
  if (video.status && (video.status.embeddable === false || video.status.privacyStatus !== 'public')) return null;
  if (video.contentDetails?.regionRestriction?.blocked?.includes('MA')) return null;
  if (isExcluded(sn.title)) return null;

  const names = [exercise.name_en, ...(exercise.aliases_en ?? [])];
  const titleMatch = nameMatch(sn.title, names);
  const fullMatch = Math.max(titleMatch, nameMatch(`${sn.title} ${(sn.tags ?? []).join(' ')}`, names));
  if (fullMatch < 1) return null; // le nom complet (ou un alias) doit apparaître : sinon, autre exercice
  const title = normalize(sn.title);
  if ((exercise.exclude_en ?? []).some((w) => title.includes(normalize(w)))) return null;
  const ownWords = normalize(names.join(' '));
  const variants = variantWords.filter((w) => title.includes(normalize(w)) && !ownWords.includes(normalize(w))).length;
  const offTopicHits = offTopic.filter((r) => r.test(sn.title ?? '')).length;

  const preferred = isPreferredChannel(sn.channelTitle);
  const text = `${sn.title} ${sn.description ?? ''} ${(sn.tags ?? []).join(' ')}`;
  const hints = animationHints.filter((r) => r.test(text)).length;
  if (!preferred && hints === 0) return null; // probablement face caméra, sans animation

  const views = Number(video.statistics?.viewCount ?? 0);
  return (
    (preferred ? 100 : 0) +
    variants * -40 +
    offTopicHits * -30 +
    hints * 10 +
    titleMatch * 40 +
    fullMatch * 10 +
    (2 - queryIndex) * 5 +
    Math.min(10, Math.log10(views + 1)) // départage
  );
}

// ---------------------------------------------------------------- appels à l'API

function loadKey() {
  if (!process.env.YOUTUBE_API_KEY && existsSync(join(root, '.env'))) process.loadEnvFile(join(root, '.env'));
  const key = process.env.YOUTUBE_API_KEY;
  if (!key) {
    console.error('YOUTUBE_API_KEY manquante : ajoute la ligne YOUTUBE_API_KEY=ta_clé dans le fichier .env à la racine du dépôt (voir .env.example).');
    process.exit(1);
  }
  return key;
}

const cacheDir = join(here, '.cache');

async function api(path, params, { key, useCache }) {
  const url = new URL(`https://www.googleapis.com/youtube/v3/${path}`);
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, String(v));
  const cacheFile = join(cacheDir, `${path}-${Buffer.from(url.search).toString('base64url').slice(0, 180)}.json`);
  if (useCache && existsSync(cacheFile)) return JSON.parse(readFileSync(cacheFile, 'utf8'));
  url.searchParams.set('key', key);
  let res;
  let body;
  // Limite « par minute » : on attend et on réessaie (3 fois au plus).
  for (let attempt = 0; ; attempt++) {
    res = await fetch(url);
    body = await res.json();
    const reason = body?.error?.errors?.[0]?.reason;
    if (res.ok || reason !== 'rateLimitExceeded' || attempt >= 3) break;
    console.error('Limite par minute atteinte : pause de 65 s…');
    await new Promise((r) => setTimeout(r, 65_000));
  }
  if (!res.ok) {
    const reason = body?.error?.errors?.[0]?.reason ?? res.status;
    const err = new Error(`YouTube API ${path} : ${body?.error?.message ?? res.statusText} (${reason})`);
    err.reason = reason;
    throw err;
  }
  mkdirSync(cacheDir, { recursive: true });
  writeFileSync(cacheFile, JSON.stringify(body));
  return body;
}

/** Cherche le meilleur Short pour un exercice. Arrête dès qu'un très bon candidat est trouvé (économise le quota). */
async function findShort(exercise, opts, skip = new Set()) {
  let best = null;
  for (const [qi, template] of queryTemplates.entries()) {
    const q = template(exercise.name_en);
    const search = await api(
      'search',
      { part: 'snippet', q, type: 'video', videoDuration: 'short', videoEmbeddable: 'true', videoSyndicated: 'true', safeSearch: 'strict', maxResults: 25, relevanceLanguage: 'en' },
      opts,
    );
    const ids = (search.items ?? []).map((i) => i.id?.videoId).filter(Boolean);
    if (!ids.length) continue;
    const details = await api('videos', { part: 'snippet,contentDetails,status,statistics', id: ids.join(','), maxResults: 50 }, opts);
    for (const v of details.items ?? []) {
      if (skip.has(v.id)) continue;
      const score = scoreVideo(v, exercise, qi);
      if (score != null && (!best || score > best.score)) best = { score, video: v, query: q };
    }
    if (best && (isPreferredChannel(best.video.snippet.channelTitle) || best.score >= 80)) break;
  }
  return best;
}

// ---------------------------------------------------------------- écriture

function dartMap(results) {
  const lines = results.filter((r) => r.youtube_video_id).map((r) => `  '${r.exercise_id}': '${r.youtube_video_id}',`);
  return `// Fichier généré par tool/shorts/find_shorts.mjs --apply : ne pas modifier à la main.
// YouTube Shorts (60 s max, animation 3D anatomique) de chaque exercice, lus en format vertical.
// Prioritaires sur exerciseVideos ; la vidéo choisie par le coach reste prioritaire sur les deux.
// Vérifiés chaque semaine par .github/workflows/videos.yml (vidéo en ligne et intégrable).
const exerciseShorts = <String, String>{
${lines.join('\n')}${lines.length ? '\n' : ''}};
`;
}

function parseArgs(argv) {
  const o = { input: join(here, 'exercises.json'), out: join(here, 'exercise_shorts.json'), only: null, apply: false, useCache: true };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--input') o.input = resolve(argv[++i]);
    else if (a === '--out') o.out = resolve(argv[++i]);
    else if (a === '--only') o.only = new Set(argv[++i].split(','));
    else if (a === '--apply') o.apply = true;
    else if (a === '--no-cache') o.useCache = false;
    else if (a === '--refresh') o.refresh = true;
    else throw new Error(`Option inconnue : ${a}`);
  }
  return o;
}

async function main() {
  const o = parseArgs(process.argv.slice(2));
  const key = loadKey();
  const all = JSON.parse(readFileSync(o.input, 'utf8'));
  const list = o.only ? all.filter((e) => o.only.has(e.exercise_id)) : all;

  // Reprend les résultats déjà trouvés (utile avec --only, ou après un quota épuisé).
  // Un exercice qui a déjà sa vidéo n'est pas recherché à nouveau (sauf --refresh) : ça économise le quota
  // et garde les choix relus à la main. rejected_ids liste les vidéos écartées après relecture.
  const previous = existsSync(o.out) ? JSON.parse(readFileSync(o.out, 'utf8')) : [];
  const byId = new Map(previous.map((r) => [r.exercise_id, r]));
  const used = new Set(previous.map((r) => r.youtube_video_id).filter(Boolean));

  let quotaHit = false;
  for (const ex of list) {
    const old = byId.get(ex.exercise_id);
    if (old?.youtube_video_id && !o.refresh) {
      console.log(`GARDÉ  ${ex.exercise_id.padEnd(18)} ${old.youtube_video_id}  ${old.title ?? ''}`);
      continue;
    }
    if (old?.youtube_video_id) used.delete(old.youtube_video_id);
    const rejected = old?.rejected_ids ?? [];
    let best = null;
    try {
      // Une même vidéo ne sert qu'à un exercice.
      best = await findShort(ex, { key, useCache: o.useCache }, new Set([...used, ...rejected]));
    } catch (e) {
      if (e.reason === 'quotaExceeded' || e.reason === 'dailyLimitExceeded') {
        console.error(`Quota YouTube épuisé pour aujourd'hui. Relance demain : les exercices déjà trouvés sont gardés.`);
        quotaHit = true;
        break;
      }
      throw e;
    }
    const v = best?.video;
    const row = {
      exercise_id: ex.exercise_id,
      exercise_name: ex.exercise_name,
      youtube_video_id: v?.id ?? null,
      embed_url: v ? `https://www.youtube.com/embed/${v.id}` : null,
      duration: v ? isoDurationSeconds(v.contentDetails.duration) : null,
      title: v?.snippet.title ?? null,
      channel: v?.snippet.channelTitle ?? null,
      query: best?.query ?? null,
      score: best ? Math.round(best.score) : null,
      ...(rejected.length ? { rejected_ids: rejected } : {}),
    };
    if (v) used.add(v.id);
    byId.set(ex.exercise_id, row);
    console.log(v ? `OK     ${ex.exercise_id.padEnd(18)} ${v.id}  ${row.duration}s  ${row.channel} · ${row.title}` : `AUCUN  ${ex.exercise_id}`);
  }

  // Ordre du fichier d'entrée ; les exercices pas encore cherchés n'apparaissent pas.
  const results = all.map((e) => byId.get(e.exercise_id)).filter(Boolean);
  writeFileSync(o.out, `${JSON.stringify(results, null, 2)}\n`);
  const found = results.filter((r) => r.youtube_video_id).length;
  console.log(`\n${found}/${all.length} exercices avec un Short → ${o.out}`);

  if (o.apply) {
    const dart = join(root, 'app', 'lib', 'core', 'exercise_shorts.dart');
    writeFileSync(dart, dartMap(results));
    console.log(`Écrit ${dart} (les exercices sans Short gardent leur vidéo actuelle).`);
  }
  if (quotaHit) process.exitCode = 2;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
