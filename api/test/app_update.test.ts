import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { app } from '../src/index';
import { buildFromTag, clearReleaseCache, parseRelease } from '../src/app_update';
import { testD1 } from './d1';

const release = {
  tag_name: 'v0.1.98',
  body: 'APK Android de Coach212.',
  published_at: '2026-12-04T14:00:00Z',
  draft: false,
  prerelease: false,
  assets: [{ id: 555, name: 'Coach212.apk', size: 96546769 }],
};

let calls: { url: string; init: any }[] = [];
function stubGitHub(latest: any = release, status = 200) {
  calls = [];
  vi.stubGlobal('fetch', async (url: string, init: any) => {
    calls.push({ url, init });
    if (url.endsWith('/releases/latest')) return new Response(JSON.stringify(latest), { status });
    if (url.includes('/releases/assets/')) return new Response(null, { status: 302, headers: { Location: 'https://objects.githubusercontent.com/signed?x=1' } });
    return new Response('?', { status: 404 });
  });
}

const env = (extra: Record<string, string> = {}) => ({ DB: testD1(), JWT_SECRET: 's', COACH_SIGNUP_CODE: 'x', GITHUB_RELEASES_TOKEN: 'ghp_test', ...extra }) as any;
const get = (path: string, e = env()) => app.fetch(new Request(`https://api.test${path}`), e);

beforeEach(() => clearReleaseCache());
afterEach(() => vi.unstubAllGlobals());

describe('mise à jour Android', () => {
  it('lit le numéro de build dans le tag', () => {
    expect(buildFromTag('v0.1.97')).toBe(97);
    expect(buildFromTag('0.2.5')).toBe(5);
    expect(buildFromTag('latest')).toBeNull();
    expect(parseRelease({ ...release, assets: [] })).toBeNull();
    expect(parseRelease({ ...release, draft: true })).toBeNull();
  });

  it('donne la dernière version sans connexion, avec le jeton côté serveur seulement', async () => {
    stubGitHub();
    const res = await get('/app/android/latest');
    expect(res.status).toBe(200);
    const json = (await res.json()) as any;
    expect(json).toMatchObject({ enabled: true, version: '0.1.98', build: 98, size: 96546769, url: 'https://api.test/app/android/apk?build=98' });
    expect(JSON.stringify(json)).not.toContain('ghp_test');
    expect(calls[0].url).toBe('https://api.github.com/repos/Abdelhamid2007/coach212/releases/latest');
    expect(calls[0].init.headers.Authorization).toBe('Bearer ghp_test');
    // Deuxième appel : servi depuis le cache, GitHub n'est pas relu.
    await get('/app/android/latest');
    expect(calls.length).toBe(1);
  });

  it('redirige le téléchargement vers le lien signé de GitHub', async () => {
    stubGitHub();
    const res = await get('/app/android/apk?build=98');
    expect(res.status).toBe(302);
    expect(res.headers.get('Location')).toBe('https://objects.githubusercontent.com/signed?x=1');
    const asset = calls.find((c) => c.url.includes('/assets/'))!;
    expect(asset.url).toBe('https://api.github.com/repos/Abdelhamid2007/coach212/releases/assets/555');
    expect(asset.init.headers.Accept).toBe('application/octet-stream');
    expect(asset.init.redirect).toBe('manual');
  });

  it('coupé par le drapeau, sans jeton ou si GitHub répond mal', async () => {
    stubGitHub();
    expect(await (await get('/app/android/latest', env({ APP_SELF_UPDATE: 'off' }))).json()).toEqual({ enabled: false });
    expect((await get('/app/android/apk', env({ APP_SELF_UPDATE: 'off' }))).status).toBe(404);
    expect(await (await get('/app/android/latest', env({ GITHUB_RELEASES_TOKEN: '' }))).json()).toEqual({ enabled: false });
    expect(calls.length).toBe(0);
    stubGitHub({ message: 'Bad credentials' }, 401);
    expect(await (await get('/app/android/latest')).json()).toEqual({ enabled: false });
  });
});
