/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import {
  cleanListing, cleanReview, followedDays, followedLabel, listingMissing, matches, rankScore, reviewEligibility, reviewerName, sortDirectory,
  type DirectoryEntry,
} from '../src/marketplace';

function fakeD1(): D1Database {
  const db = new DatabaseSync(':memory:');
  const dir = new URL('../migrations/', import.meta.url);
  for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) db.exec(readFileSync(new URL(f, dir), 'utf8'));
  const stmt = (sql: string, args: any[] = []): any => ({
    bind: (...a: any[]) => stmt(sql, a),
    first: async () => db.prepare(sql).get(...args) ?? null,
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    run: async () => ({ meta: { changes: Number(db.prepare(sql).run(...args).changes) } }),
  });
  return { prepare: (sql: string) => stmt(sql), batch: async (s: any[]) => { for (const x of s) await x.run(); }, raw: db } as any;
}

const entry = (o: Partial<DirectoryEntry>): DirectoryEntry => ({
  id: 'x', name: 'Coach', city: 'Casablanca', headline: '', listing: { specialties: [], languages: [], modes: [] },
  priceFrom: 300, rating: null, reviews: 0, createdAt: '2026-01-01', ...o,
});

describe('règles de la marketplace', () => {
  it('profil annuaire : seulement des valeurs connues', () => {
    expect(cleanListing({ specialties: ['Ramadan', 'Inventé', 'Ramadan'], languages: ['Darija', 7], modes: ['en_ligne', 'lune'] }))
      .toEqual({ specialties: ['Ramadan'], languages: ['Darija'], modes: ['en_ligne'] });
  });

  it('liste ce qui manque pour apparaître', () => {
    const ok = { wantsListed: true, published: true, hasPhoto: true, priceFrom: 300, canGrow: true, hiddenByAdmin: false };
    expect(listingMissing(ok)).toEqual([]);
    expect(listingMissing({ ...ok, published: false, priceFrom: null, canGrow: false })).toHaveLength(3);
  });

  it('avis : 14 jours de suivi ou un paiement, et 90 jours après le départ', () => {
    const link = (s: string, e: string | null = null) => ({ started_at: s, ended_at: e });
    expect(reviewEligibility([], true, '2026-12-01').ok).toBe(false);
    expect(reviewEligibility([link('2026-11-25')], false, '2026-12-01')).toMatchObject({ ok: false, days: 6 });
    expect(reviewEligibility([link('2026-11-25')], true, '2026-12-01').ok).toBe(true);
    expect(reviewEligibility([link('2026-11-01 10:00:00')], false, '2026-12-01').ok).toBe(true);
    expect(reviewEligibility([link('2026-01-01', '2026-06-01')], false, '2026-08-01').ok).toBe(true);
    expect(reviewEligibility([link('2026-01-01', '2026-06-01')], false, '2026-12-01').ok).toBe(false);
    expect(followedDays([link('2026-01-01', '2026-01-08'), link('2026-02-01', '2026-02-11')], '2026-12-01')).toBe(17);
  });

  it('avis nettoyé, nom abrégé et durée de suivi', () => {
    expect(cleanReview({ rating: 6 })).toMatch(/1 à 5/);
    expect(cleanReview({ rating: 4.5 })).toMatch(/1 à 5/);
    expect(cleanReview({ rating: 5, comment: '  Top  ' })).toEqual({ rating: 5, comment: 'Top' });
    expect(reviewerName('Sara El Alaoui')).toBe('Sara A.');
    expect(reviewerName('Sara')).toBe('Sara');
    expect(followedLabel(95)).toBe('suivi 3 mois');
    expect(followedLabel(15)).toBe('suivi 2 semaines');
  });

  it('classement bayésien : un seul 5 étoiles ne passe pas devant 4,8 sur 40 avis', () => {
    expect(rankScore(5, 1)).toBeLessThan(rankScore(4.8, 40));
    const a = entry({ id: 'a', name: 'A', rating: 5, reviews: 3 });
    const b = entry({ id: 'b', name: 'B', rating: 4.8, reviews: 40 });
    const n1 = entry({ id: 'n1', name: 'N1' });
    const n2 = entry({ id: 'n2', name: 'N2' });
    const out = sortDirectory([a, n1, b, n2], 'graine');
    expect(out.map((e) => e.id).slice(0, 2)).toEqual(['b', 'a']);
    expect(out).toHaveLength(4);
    expect(sortDirectory([b, entry({ id: 'c', name: 'C', priceFrom: 200 }), entry({ id: 'd', name: 'D', priceFrom: null })], 'x', 'price').map((e) => e.id)).toEqual(['c', 'b', 'd']);
  });

  it('filtres de l\'annuaire', () => {
    const e = entry({ name: 'Yassine', city: 'Rabat', listing: { specialties: ['Ramadan'], languages: [], modes: ['en_ligne'] }, priceFrom: 400 });
    expect(matches(e, { specialty: 'Ramadan', mode: 'en_ligne', city: 'rabat', maxPrice: 400, q: 'yassine' })).toBe(true);
    expect(matches(e, { maxPrice: 300 })).toBe(false);
    expect(matches(e, { mode: 'presentiel' })).toBe(false);
  });
});

const SECRET = 'secret-de-test';
const page = {
  headline: 'Transforme ton corps', subtitle: '', bio: '', city: 'Casablanca', instagram: '',
  offers: [{ name: 'Premium', price: 900, period: 'mois' }], testimonials: [], questions: ['Ton plus grand frein ?'],
};

describe('marketplace : du choix du coach à l\'avis', () => {
  it('parcours complet', async () => {
    const DB = fakeD1();
    const raw = (DB as any).raw as DatabaseSync;
    const env = { DB, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'X' } as any;
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,avatar_key,is_admin) VALUES ('coach1','c@t.ma','Yassine El Amrani','x','coach','k1',0), ('boss','b@t.ma','Boss','x','coach',NULL,1)`);
    raw.exec(`INSERT INTO coaches (user_id,plan,status) VALUES ('coach1','fondateur','actif'), ('boss','fondateur','actif')`);
    const coach = await signJwt({ sub: 'coach1', role: 'coach', coach: null }, SECRET);
    const boss = await signJwt({ sub: 'boss', role: 'coach', coach: null }, SECRET);
    const call = (path: string, init: RequestInit = {}, t: string | null = coach) =>
      app.request(`https://api.test${path}`, { ...init, headers: { ...(t ? { Authorization: `Bearer ${t}` } : {}), 'Content-Type': 'application/json' } }, env);
    const json = async (path: string, init: RequestInit = {}, t: string | null = coach) => (await call(path, init, t)).json<any>();

    // Le client s'inscrit sans code : il doit choisir son coach.
    const reg = await json('/auth/register-client', { method: 'POST', body: JSON.stringify({ email: 's@m.ma', password: 'motdepasse', name: 'Sara Alaoui', healthConsent: true }) }, null);
    let client = reg.token;
    expect(await json('/me', {}, client)).toMatchObject({ coachId: null, coachMode: 'ia', coachRequest: null });

    // Coach pas encore visible : il lui manque l'interrupteur et la page.
    let listing = await json('/coach/listing');
    expect(listing.visible).toBe(false);
    expect((await json('/marketplace/coaches', {}, client)).coaches).toHaveLength(0);
    await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'coach-yassine', published: true, data: page }) });
    listing = await json('/coach/listing', { method: 'PUT', body: JSON.stringify({ listed: true, specialties: ['Ramadan'], languages: ['Darija'], modes: ['en_ligne'] }) });
    expect(listing).toMatchObject({ visible: true, missing: [], specialties: ['Ramadan'], priceFrom: 900 });
    await call('/coach/billing/plans', { method: 'POST', body: JSON.stringify({ name: 'premium', price: 900, months: 1 }) });

    const dir = await json('/marketplace/coaches?specialty=Ramadan', {}, client);
    expect(dir.coaches).toHaveLength(1);
    expect(dir.coaches[0]).toMatchObject({ id: 'coach1', priceFrom: 900, rating: null, reviews: 0, isNew: true, city: 'Casablanca' });
    expect((await json('/marketplace/coaches?specialty=Femmes', {}, client)).coaches).toHaveLength(0);

    // Demande depuis l'app : le Coach IA prend le relais en attendant.
    expect((await call('/marketplace/coaches/coach1/request', { method: 'POST', body: JSON.stringify({ phone: '12' }) }, client)).status).toBe(400);
    const rq = await call('/marketplace/coaches/coach1/request', { method: 'POST', body: JSON.stringify({ phone: '0612345678', offer: 'Premium', goal: 'Perte de gras', answers: ['Le temps'] }) }, client);
    expect(rq.status).toBe(200);
    let me = await json('/me', {}, client);
    expect(me).toMatchObject({ coachId: null, coachMode: 'ia', coachRequest: { status: 'new', coachId: 'coach1' } });
    const fiche = await json('/marketplace/coaches/coach1', {}, client);
    expect(fiche).toMatchObject({ request: { status: 'new', offer: 'Premium' }, canReview: { ok: false } });

    // Le coach voit la demande « via l'annuaire » et l'accepte : rattachement direct et abonnement créé.
    const leads = await json('/coach/leads');
    expect(leads[0]).toMatchObject({ source: 'annuaire', name: 'Sara Alaoui', answers: [{ answer: 'Le temps' }] });
    const acc = await json(`/coach/leads/${leads[0].id}/accept`, { method: 'POST' });
    expect(acc).toMatchObject({ attached: true, subscription: 'premium' });
    me = await json('/me', {}, client);
    expect(me).toMatchObject({ coachId: 'coach1', coachMode: 'humain', coachRequest: null, reviewPrompt: false });
    expect((await json('/coach/clients')).map((x: any) => x.id)).toEqual([reg.user.id]);
    expect((await json('/messages/coach1', {}, client))[0].body).toContain('Bienvenue Sara');

    // Avis : refusé avant 14 jours, accepté ensuite.
    expect((await call('/marketplace/coaches/coach1/review', { method: 'PUT', body: JSON.stringify({ rating: 5 }) }, client)).status).toBe(403);
    raw.exec(`UPDATE coach_links SET started_at=datetime('now','-40 days')`);
    expect((await json('/me', {}, client)).reviewPrompt).toBe(true);
    const rv = await json('/marketplace/coaches/coach1/review', { method: 'PUT', body: JSON.stringify({ rating: 5, comment: 'Top coach' }) }, client);
    expect(rv).toMatchObject({ rating: 5, average: 5, reviews: 1 });
    await call('/marketplace/coaches/coach1/review', { method: 'PUT', body: JSON.stringify({ rating: 4, comment: 'Très bien' }) }, client);
    expect((await json('/me', {}, client)).reviewPrompt).toBe(false);
    let coachReviews = await json('/coach/reviews');
    expect(coachReviews).toMatchObject({ rating: 4, count: 1 });
    expect(coachReviews.reviews[0]).toMatchObject({ author: 'Sara A.', comment: 'Très bien', followed: 'suivi 1 mois' });

    // Réponse du coach (une seule), signalement, modération par le propriétaire.
    const rid = coachReviews.reviews[0].id;
    expect((await call(`/coach/reviews/${rid}/reply`, { method: 'PUT', body: JSON.stringify({ reply: 'Merci Sara !' }) })).status).toBe(200);
    expect((await call(`/coach/reviews/${rid}/reply`, { method: 'PUT', body: JSON.stringify({ reply: 'Encore' }) })).status).toBe(409);
    expect((await call(`/reviews/${rid}/report`, { method: 'POST', body: JSON.stringify({ reason: 'Faux' }) }, client)).status).toBe(404); // pas son propre avis
    expect((await call(`/reviews/${rid}/report`, { method: 'POST', body: JSON.stringify({ reason: 'Injuste' }) })).status).toBe(200);
    expect((await call('/admin/reviews?reported=1')).status).toBe(403);
    const reported = await json('/admin/reviews?reported=1', {}, boss);
    expect(reported).toMatchObject([{ id: rid, reportReason: 'Injuste', coachName: 'Yassine El Amrani' }]);
    await call(`/admin/reviews/${rid}`, { method: 'PUT', body: JSON.stringify({ hidden: true }) }, boss);
    expect((await json('/marketplace/coaches/coach1', {}, client))).toMatchObject({ reviews: 0, reviewList: [], myReview: { hidden: true } });

    // Le propriétaire masque le coach de l'annuaire.
    await call('/admin/coaches/coach1/listing', { method: 'PUT', body: JSON.stringify({ hidden: true }) }, boss);
    expect((await json('/marketplace/coaches', {}, client)).coaches).toHaveLength(0);
    // Son client peut toujours ouvrir sa fiche.
    expect((await call('/marketplace/coaches/coach1', {}, client)).status).toBe(200);

    // Le client quitte son coach pour le Coach IA : le coach ne le voit plus, la messagerie est fermée.
    const back = await json('/me/coach/ia', { method: 'POST' }, client);
    client = back.token;
    expect(back.user.coachId).toBeNull();
    expect(await json('/me', {}, client)).toMatchObject({ coachId: null, coachMode: 'ia' });
    expect(await json('/coach/clients')).toEqual([]);
    expect((await call('/messages/coach1', {}, reg.token)).status).toBe(403); // ancien jeton : refusé aussi
    // Ancien client : il peut encore modifier son avis.
    expect((await call('/marketplace/coaches/coach1/review', { method: 'PUT', body: JSON.stringify({ rating: 3 }) }, client)).status).toBe(200);
  });
});
