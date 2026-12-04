// Mise à jour de l'app Android sans Play Store (mécanisme temporaire).
//
// L'APK Coach212.apk est publié par le workflow « Déploiement » dans une release GitHub
// (tag v0.1.<numéro>). Le dépôt est privé : le téléphone ne peut pas lire GitHub lui-même,
// alors l'API lit la dernière release avec un jeton en lecture seule (secret
// GITHUB_RELEASES_TOKEN) et renvoie le téléphone vers le lien de téléchargement signé.
//
// Pour couper le mécanisme (publication sur le Play Store / App Store) : variable
// APP_SELF_UPDATE = "off" dans wrangler.toml, puis retirer le code (voir README, « Mises à jour
// de l'app Android »).
import { Hono } from 'hono';

export interface UpdateEnv {
  /** Jeton GitHub en lecture seule sur le dépôt (Contents: read). Sans lui, pas de mise à jour proposée. */
  GITHUB_RELEASES_TOKEN?: string;
  /** Dépôt des releases (Abdelhamid2007/coach212 par défaut). */
  APP_RELEASES_REPO?: string;
  /** "off" : l'app ne propose plus de mise à jour. */
  APP_SELF_UPDATE?: string;
}

export const DEFAULT_REPO = 'Abdelhamid2007/coach212';
export const APK_NAME = 'Coach212.apk';
const CACHE_MS = 5 * 60 * 1000;

export type Release = { version: string; build: number; notes: string; size: number; assetId: number; publishedAt: string };

/** Numéro de build d'après le tag : v0.1.97 → 97 (c'est le versionCode Android de l'APK). */
export function buildFromTag(tag: string): number | null {
  const m = /^v?(\d+)\.(\d+)\.(\d+)$/.exec(tag.trim());
  return m ? Number(m[3]) : null;
}

/** Garde la release si elle a un tag lisible et l'APK attendu. */
export function parseRelease(json: any): Release | null {
  if (!json || json.draft || json.prerelease) return null;
  const build = buildFromTag(String(json.tag_name ?? ''));
  const asset = (json.assets ?? []).find((a: any) => a?.name === APK_NAME);
  if (build === null || !asset) return null;
  return {
    version: String(json.tag_name).replace(/^v/, ''),
    build,
    notes: String(json.body ?? '').slice(0, 2000),
    size: Number(asset.size) || 0,
    assetId: Number(asset.id),
    publishedAt: String(json.published_at ?? ''),
  };
}

let cached: { at: number; repo: string; release: Release | null } | null = null;
/** Pour les tests. */
export function clearReleaseCache() {
  cached = null;
}

const ghHeaders = (token: string, accept = 'application/vnd.github+json') => ({
  Authorization: `Bearer ${token}`,
  Accept: accept,
  'User-Agent': 'coach212-api',
  'X-GitHub-Api-Version': '2022-11-28',
});

async function latestRelease(env: UpdateEnv, now = Date.now()): Promise<Release | null> {
  const repo = env.APP_RELEASES_REPO || DEFAULT_REPO;
  if (cached && cached.repo === repo && now - cached.at < CACHE_MS) return cached.release;
  const res = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers: ghHeaders(env.GITHUB_RELEASES_TOKEN!) });
  if (!res.ok) throw new Error(`GitHub ${res.status}`);
  const release = parseRelease(await res.json());
  cached = { at: now, repo, release };
  return release;
}

const enabled = (env: UpdateEnv) => env.APP_SELF_UPDATE !== 'off' && !!env.GITHUB_RELEASES_TOKEN;

export function appUpdateRoutes() {
  const r = new Hono<{ Bindings: UpdateEnv }>();

  // Dernière version de l'APK. Public : l'app vérifie aussi avant la connexion.
  r.get('/app/android/latest', async (c) => {
    if (!enabled(c.env)) return c.json({ enabled: false });
    try {
      const rel = await latestRelease(c.env);
      if (!rel) return c.json({ enabled: false });
      const base = new URL(c.req.url).origin;
      return c.json({
        enabled: true,
        version: rel.version,
        build: rel.build,
        notes: rel.notes,
        size: rel.size,
        publishedAt: rel.publishedAt,
        url: `${base}/app/android/apk?build=${rel.build}`,
      });
    } catch (e) {
      console.error('app update', e);
      return c.json({ enabled: false });
    }
  });

  // Téléchargement : redirection vers le lien signé de GitHub (valable quelques minutes).
  r.get('/app/android/apk', async (c) => {
    if (!enabled(c.env)) return c.json({ error: 'Mise à jour indisponible' }, 404);
    const rel = await latestRelease(c.env).catch(() => null);
    if (!rel) return c.json({ error: 'Mise à jour indisponible' }, 404);
    const repo = c.env.APP_RELEASES_REPO || DEFAULT_REPO;
    const res = await fetch(`https://api.github.com/repos/${repo}/releases/assets/${rel.assetId}`, {
      headers: ghHeaders(c.env.GITHUB_RELEASES_TOKEN!, 'application/octet-stream'),
      redirect: 'manual',
    });
    const location = res.headers.get('Location');
    if (res.status >= 300 && res.status < 400 && location) return c.redirect(location, 302);
    if (res.ok && res.body) {
      return new Response(res.body, {
        headers: {
          'Content-Type': 'application/vnd.android.package-archive',
          'Content-Disposition': `attachment; filename="${APK_NAME}"`,
          ...(res.headers.get('Content-Length') ? { 'Content-Length': res.headers.get('Content-Length')! } : {}),
        },
      });
    }
    return c.json({ error: 'Téléchargement impossible' }, 502);
  });

  return r;
}
