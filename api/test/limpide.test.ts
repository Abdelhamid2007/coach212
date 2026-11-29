/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { LIMPIDE_BASE, LimpideError, productAlert, profileToLimpide, scanBatch, scanOne, summarizeBasket, USER_LIMIT_PER_MIN } from '../src/limpide';

// Mini D1 au-dessus de node:sqlite, avec la migration du cache.
function fakeD1(): D1Database {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../migrations/0006_limpide_cache.sql', import.meta.url), 'utf8'));
  const stmt = (sql: string, args: any[] = []): any => ({
    bind: (...a: any[]) => stmt(sql, a),
    first: async () => db.prepare(sql).get(...args) ?? null,
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    run: async () => db.prepare(sql).run(...args),
  });
  return { prepare: (sql: string) => stmt(sql), batch: async (s: any[]) => Promise.all(s.map((x) => x.run())) } as any;
}

const product = (code: string, extra: any = {}) => ({
  code, found: true, kind: 'food', name: `Produit ${code}`, score: 60, rating: 'bon', nova: 1,
  allergens: { contains: [], traces: [], unknown: false, matching_user: { contains: [], traces: [] } },
  halal: { status: 'no_issue', label: 'aucun problème détecté', reasons: [] },
  verdict: { level: 'ok', title: 'OK', reasons: [] },
  ...extra,
});

function fakeFetch(handler: (url: string, init: any) => { status: number; body: any }) {
  const calls: { url: string; init: any }[] = [];
  const f = (async (url: string, init: any) => {
    calls.push({ url, init });
    const r = handler(url, init);
    return new Response(JSON.stringify(r.body), { status: r.status, headers: { 'x-limpide-api': '1' } });
  }) as unknown as typeof fetch;
  return { f, calls };
}

describe('profil Coach212 → Limpide', () => {
  it('traduit allergies, maladies, mode et halal', () => {
    const p = profileToLimpide({ age: 34, allergies: ['lactose', 'fruitsMer', 'sesame'], conditions: ['reflux', 'gastrite', 'sopk', 'retentionEau', 'thyroide', 'coeliaque', 'grossesse', 'renal'] });
    expect(p.allergies).toEqual(['crustaceans', 'gluten', 'milk', 'molluscs', 'sesame-seeds']);
    expect(p.conditions).toEqual(['coeliaque', 'diabete', 'estomac', 'grossesse', 'hypertension', 'lactose', 'renal']);
    expect(p.mode).toBe('sportif');
    expect(p.halal).toBe(true);
    expect(p.lang).toBe('fr');
    expect(p.approximations).toHaveLength(2);
  });
  it('gère âge, langue et profil absent', () => {
    expect(profileToLimpide({ age: 70 }).mode).toBe('senior');
    expect(profileToLimpide({ age: 14 }, 'dar').lang).toBe('dar');
    expect(profileToLimpide(null, 'xx')).toMatchObject({ lang: 'fr', mode: 'sportif', allergies: [], conditions: [] });
  });
});

describe('alertes et panier', () => {
  it('rouge si à éviter, allergène ou non halal ; orange si modération ou douteux', () => {
    expect(productAlert(product('1', { verdict: { level: 'eviter', title: 'À éviter pour toi', reasons: ['Très sucré'] } }))).toEqual({ level: 'rouge', reasons: ['Très sucré'] });
    expect(productAlert(product('1', { verdict: { level: 'eviter', title: 'À éviter pour toi', reasons: [] } }))).toEqual({ level: 'rouge', reasons: ['À éviter pour toi'] });
    expect(productAlert(product('1', { allergens: { matching_user: { contains: ['milk', 'nuts'], traces: [] } } }))).toEqual({ level: 'rouge', reasons: ['Contient un allergène à éviter : lait, fruits à coque.'] });
    // Pas de doublon quand Limpide explique déjà l'allergie ou le halal
    expect(productAlert(product('1', { allergens: { matching_user: { contains: ['milk'], traces: [] } }, verdict: { level: 'eviter', reasons: ['Contient du lait, auquel tu es allergique.'] } })).reasons)
      .toEqual(['Contient du lait, auquel tu es allergique.']);
    expect(productAlert(product('1', { halal: { status: 'not_halal', reasons: ['Porc'] } }))).toEqual({ level: 'rouge', reasons: ['Non halal : Porc'] });
    expect(productAlert(product('1', { halal: { status: 'doubtful', reasons: ['Gélatine'] }, verdict: { level: 'moderation', reasons: ['Halal douteux (gélatine)'] } })))
      .toEqual({ level: 'orange', reasons: ['Halal douteux (gélatine)'] });
    expect(productAlert(product('1')).level).toBeNull();
  });
  it('résume la qualité d\'un panier', () => {
    const s = summarizeBasket([
      product('1', { score: 80, rating: 'excellent' }),
      product('2', { score: 20, rating: 'mauvais', nova: 4, verdict: { level: 'eviter', title: 'À éviter', reasons: [] } }),
      product('3', { halal: { status: 'not_halal', reasons: [] } }),
      { code: '4', found: false, error: { code: 'not_found' } },
    ]);
    expect(s).toMatchObject({ count: 4, analysed: 3, averageScore: 53, notFound: ['4'] });
    expect(s.ratings).toEqual({ excellent: 1, bon: 1, mediocre: 0, mauvais: 1 });
    expect(s.avoid.map((x) => x.code)).toEqual(['2', '3']);
    expect(s.ultraProcessed.map((x) => x.code)).toEqual(['2']);
    expect(s.notHalal.map((x) => x.code)).toEqual(['3']);
  });
});

describe('relais vers Limpide', () => {
  const profile = profileToLimpide({ age: 30, allergies: ['lactose'], conditions: ['diabete'] });

  it('envoie la clé en en-tête et le profil, puis sert le cache', async () => {
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'cle-secrete-de-test' };
    const { f, calls } = fakeFetch(() => ({ status: 200, body: product('6111242100206') }));
    const p = await scanOne(env, 'u1', '6111242100206', profile, f, 1000);
    expect(p.name).toBe('Produit 6111242100206');
    expect(calls).toHaveLength(1);
    const url = new URL(calls[0].url);
    expect(url.origin + url.pathname).toBe(`${LIMPIDE_BASE}/products/6111242100206`);
    expect(Object.fromEntries(url.searchParams)).toEqual({ lang: 'fr', mode: 'sportif', halal: 'true', conditions: 'diabete,lactose', allergies: 'milk' });
    expect(calls[0].init.headers.Authorization).toBe('Bearer cle-secrete-de-test');
    await scanOne(env, 'u1', '6111242100206', profile, f, 2000);
    expect(calls).toHaveLength(1);
  });

  it('traduit les erreurs sans exposer la clé', async () => {
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'k' };
    const status = (s: number) => fakeFetch(() => ({ status: s, body: { error: { code: 'x', message: 'détail' } } })).f;
    await expect(scanOne(env, 'u1', '6111111111111', profile, status(404))).rejects.toMatchObject({ status: 404, code: 'not_found' });
    await expect(scanOne(env, 'u1', '6111111111112', profile, status(429))).rejects.toMatchObject({ status: 429 });
    await expect(scanOne(env, 'u1', '6111111111113', profile, status(401))).rejects.toMatchObject({ status: 503 });
    await expect(scanOne(env, 'u1', '12ab', profile, status(200))).rejects.toMatchObject({ status: 400 });
    await expect(scanOne({ DB: fakeD1() }, 'u1', '6111242100206', profile, status(200))).rejects.toMatchObject({ status: 503 });
  });

  it('passe par la liaison de service et ne prend pas un 404 Cloudflare pour un produit inconnu', async () => {
    const seen: string[] = [];
    const binding = { fetch: async (url: string) => { seen.push(url); return new Response('error code: 1042', { status: 404 }); } };
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'k', LIMPIDE: binding };
    await expect(scanOne(env, 'u1', '6111032009238', profile, undefined, 1000)).rejects.toMatchObject({ status: 502 });
    expect(seen[0]).toContain('/products/6111032009238');
    // Rien en cache : le scan suivant redemande
    await expect(scanOne(env, 'u1', '6111032009238', profile, undefined, 2000)).rejects.toMatchObject({ status: 502 });
    expect(seen).toHaveLength(2);
    binding.fetch = async () => new Response(JSON.stringify(product('6111032009238')), { status: 200, headers: { 'x-limpide-api': '1' } });
    await expect(scanOne(env, 'u1', '6111032009238', profile, undefined, 3000)).resolves.toMatchObject({ found: true });
  });

  it('garde en cache un produit inconnu', async () => {
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'k' };
    const { f, calls } = fakeFetch(() => ({ status: 404, body: { error: { code: 'not_found' } } }));
    await expect(scanOne(env, 'u1', '6111111111111', profile, f, 1000)).rejects.toBeInstanceOf(LimpideError);
    await expect(scanOne(env, 'u1', '6111111111111', profile, f, 2000)).rejects.toMatchObject({ status: 404 });
    expect(calls).toHaveLength(1);
    // « Réessayer » redemande à Limpide, et le produit trouvé remplace le « non trouvé »
    const ok = fakeFetch(() => ({ status: 200, body: product('6111111111111') }));
    await expect(scanOne(env, 'u1', '6111111111111', profile, ok.f, 3000, true)).resolves.toMatchObject({ found: true });
    await expect(scanOne(env, 'u1', '6111111111111', profile, ok.f, 4000)).resolves.toMatchObject({ found: true });
    expect(ok.calls).toHaveLength(1);
    // Le « non trouvé » expire au bout d'une heure
    const env2 = { DB: fakeD1(), LIMPIDE_API_KEY: 'k' };
    await expect(scanOne(env2, 'u1', '6111111111111', profile, f, 0)).rejects.toMatchObject({ status: 404 });
    await expect(scanOne(env2, 'u1', '6111111111111', profile, ok.f, 3600 * 1000 + 1)).resolves.toMatchObject({ found: true });
  });

  it('analyse un panier en n\'appelant que les produits absents du cache', async () => {
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'k' };
    const { f, calls } = fakeFetch((u, init) => {
      if (!init.body) return { status: 200, body: product(new URL(u).pathname.split('/').pop()!) };
      const b = JSON.parse(init.body);
      return { status: 200, body: { count: b.barcodes.length, products: b.barcodes.map((c: string) => (c === '6111111111111' ? { code: c, found: false, error: { code: 'not_found' } } : product(c))) } };
    });
    await scanOne(env, 'u1', '6111242100206', profile, f, 1000);
    const list = await scanBatch(env, 'u1', ['6111242101180', '6111242100206', '6111111111111', '6111242101180'], profile, f, 2000);
    expect(list.map((p) => p.code)).toEqual(['6111242101180', '6111242100206', '6111111111111']);
    const sent = JSON.parse(calls[1].init.body);
    expect(sent.barcodes).toEqual(['6111242101180', '6111111111111']);
    expect(sent.profile).toEqual({ lang: 'fr', mode: 'sportif', conditions: ['diabete', 'lactose'], allergies: ['milk'], halal: true });
    await expect(scanBatch(env, 'u1', Array.from({ length: 21 }, (_, i) => String(61112421000000 + i)), profile, f)).rejects.toMatchObject({ status: 400 });
  });

  it('limite le nombre d\'analyses par client et par minute', async () => {
    const env = { DB: fakeD1(), LIMPIDE_API_KEY: 'k' };
    const { f } = fakeFetch((url) => ({ status: 200, body: product(new URL(url).pathname.split('/').pop()!) }));
    for (let i = 0; i < USER_LIMIT_PER_MIN; i++) await scanOne(env, 'u1', String(6111000000000 + i), profile, f, 60000);
    await expect(scanOne(env, 'u1', '6119999999999', profile, f, 60000)).rejects.toMatchObject({ status: 429 });
    await expect(scanOne(env, 'u2', '6119999999999', profile, f, 60000)).resolves.toBeTruthy();
    await expect(scanOne(env, 'u1', '6119999999998', profile, f, 120000)).resolves.toBeTruthy();
  });
});
