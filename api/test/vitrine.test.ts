/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { cleanPage, esc, normalizePhone, parseLead, renderPage, slugify, validSlug } from '../src/vitrine';

// Mini D1 au-dessus de node:sqlite, avec toutes les migrations.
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

const SECRET = 'secret-de-test';
async function setup() {
  const DB = fakeD1();
  const env = { DB, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'X' } as any;
  (DB as any).raw.exec(`INSERT INTO users (id,email,name,pass_hash,role) VALUES ('coach1','c@t.ma','Yassine El Amrani','x','coach'), ('coach2','d@t.ma','Autre Coach','x','coach')`);
  const token = await signJwt({ sub: 'coach1', role: 'coach', coach: null }, SECRET);
  const token2 = await signJwt({ sub: 'coach2', role: 'coach', coach: null }, SECRET);
  const call = (path: string, init: RequestInit = {}, t: string | null = token) =>
    app.request(`https://api.test${path}`, { ...init, headers: { ...(t ? { Authorization: `Bearer ${t}` } : {}), 'Content-Type': 'application/json', ...(init.headers || {}) } }, env);
  const form = (path: string, fields: Record<string, string>) =>
    app.request(`https://api.test${path}`, { method: 'POST', body: new URLSearchParams(fields), headers: { 'Content-Type': 'application/x-www-form-urlencoded' } }, env);
  return { DB, env, call, form, token2 };
}

const page = {
  headline: 'Transforme ton corps en 12 semaines',
  subtitle: 'Coaching en ligne, sport et nutrition marocaine',
  bio: 'Coach diplômé, 8 ans d\'expérience.',
  city: 'Casablanca',
  instagram: '@yassine.fit',
  offers: [
    { name: 'Essentiel', price: 400, period: 'mois', features: ['Programme', 'Plan repas'] },
    { name: 'Premium', price: '900', period: 'mois', highlight: true, features: ['Suivi WhatsApp'] },
  ],
  testimonials: [{ name: 'Sara', text: 'Super coach <3', result: '-8 kg' }],
  questions: ['Quel est ton plus grand frein ?'],
};

const answers = {
  name: 'Sara Alaoui', phone: '06 12 34 56 78', email: 'Sara@Mail.ma', age: '29', sex: 'Femme', weight: '72,5', height: '165',
  goal: 'Perte de gras', level: 'Débutant', place: 'À la maison', sessions: '3', health: 'Asthme léger', offer: 'Premium',
  message: 'Motivée !', q0: 'Le temps', consent: 'oui',
};

describe('fonctions de la page de vente', () => {
  it('propose une adresse lisible', () => {
    expect(slugify('Yassine El Amrani')).toBe('yassine-el-amrani');
    expect(slugify('Hélène Ça')).toBe('helene-ca');
    expect(slugify('A')).toBe('coach-a');
    expect(validSlug('coach-yassine')).toBe(true);
    expect(validSlug('Coach')).toBe(false);
    expect(validSlug('ab')).toBe(false);
    expect(validSlug('admin')).toBe(false);
    expect(validSlug('a--b')).toBe(false);
  });

  it('nettoie la page et normalise les numéros', () => {
    const p = cleanPage(page);
    expect(p.instagram).toBe('yassine.fit');
    expect(p.offers[1]).toMatchObject({ price: 900, highlight: true });
    expect(cleanPage({ offers: [{ name: '' }, { name: 'Sans prix', price: '' }] }).offers).toEqual([
      { name: 'Sans prix', price: null, period: '', description: '', features: [], highlight: false },
    ]);
    expect(normalizePhone('06 12 34 56 78')).toBe('+212612345678');
    expect(normalizePhone('00212 6 12 34 56 78')).toBe('+212612345678');
    expect(normalizePhone('123')).toBeNull();
  });

  it('valide le questionnaire', () => {
    const p = cleanPage(page);
    const lead = parseLead(answers, p);
    expect(lead).toMatchObject({ name: 'Sara Alaoui', phone: '+212612345678', email: 'sara@mail.ma' });
    if (typeof lead === 'string') throw new Error(lead);
    expect(lead.data).toMatchObject({ age: 29, weight: 72.5, goal: 'Perte de gras', offer: 'Premium', answers: [{ question: 'Quel est ton plus grand frein ?', answer: 'Le temps' }] });
    expect(parseLead({ ...answers, consent: '' }, p)).toMatch(/accepter/);
    expect(parseLead({ ...answers, phone: '12' }, p)).toMatch(/WhatsApp/);
    expect((parseLead({ ...answers, goal: 'Inventé', offer: 'Autre' }, p) as any).data).toMatchObject({ goal: '', offer: '' });
  });

  it('échappe le contenu du coach dans la page', () => {
    const out = renderPage({ coachName: 'Coach <b>', avatarUrl: null, slug: 'x', page: cleanPage({ ...page, headline: '<script>alert(1)</script>' }), pageUrl: 'u', actionUrl: '/p/x/demande', preview: false });
    expect(out).not.toContain('<script>alert');
    expect(out).toContain(esc('<script>alert(1)</script>'));
    expect(out).toContain('Super coach &lt;3');
    expect(out).toContain('900 DH');
  });
});

describe('page de vente : de la publication à l\'activation', () => {
  it('le coach publie sa page, un client remplit le questionnaire, le coach accepte', async () => {
    const { call, form, DB } = await setup();
    // Avant enregistrement : adresse proposée d'après le nom.
    let r = await call('/coach/page');
    expect(await r.json()).toMatchObject({ saved: false, slug: 'yassine-el-amrani', published: false });

    // Brouillon : page invisible, sauf avec le lien d'aperçu.
    r = await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'coach-yassine', published: false, data: page }) });
    const saved = await r.json<any>();
    expect(saved.url).toBe('https://api.test/p/coach-yassine');
    expect((await call('/p/coach-yassine', {}, null)).status).toBe(404);
    const preview = await app.request(saved.previewUrl, {}, (await setup()).env);
    expect(preview.status).toBe(404); // autre base : rien
    const previewOk = await call(new URL(saved.previewUrl).pathname + new URL(saved.previewUrl).search, {}, null);
    expect(previewOk.status).toBe(200);
    expect(await previewOk.text()).toContain('Aperçu');
    expect((await form('/p/coach-yassine/demande', answers)).status).toBe(404);

    // Publication.
    await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'coach-yassine', published: true, data: page }) });
    r = await call('/p/Coach-Yassine', {}, null);
    expect(r.status).toBe(200);
    const htmlText = await r.text();
    expect(htmlText).toContain('Transforme ton corps en 12 semaines');
    expect(htmlText).toContain('og:title');
    expect(htmlText).toContain('Premium');

    // Questionnaire incomplet, puis complet (deux fois : la demande est remplacée, pas doublée).
    expect((await form('/p/coach-yassine/demande', { ...answers, consent: '' })).status).toBe(400);
    expect((await form('/p/coach-yassine/demande', answers)).status).toBe(200);
    expect(await (await form('/p/coach-yassine/demande', { ...answers, message: 'Très motivée' })).text()).toContain('Merci');
    // Robot (champ caché rempli) : faux succès, rien d'enregistré.
    expect((await form('/p/coach-yassine/demande', { ...answers, phone: '0700000000', website: 'spam' })).status).toBe(200);

    r = await call('/coach/leads');
    const leads = await r.json<any[]>();
    expect(leads).toHaveLength(1);
    expect(leads[0]).toMatchObject({ name: 'Sara Alaoui', phone: '+212612345678', status: 'new', goal: 'Perte de gras', message: 'Très motivée', offer: 'Premium' });

    // Accepter : code d'activation lié au client (comme une invitation WhatsApp).
    r = await call(`/coach/leads/${leads[0].id}/accept`, { method: 'POST' });
    const acc = await r.json<any>();
    expect(acc).toMatchObject({ name: 'Sara Alaoui', phone: '+212612345678' });
    expect(acc.code).toMatch(/^[A-Z0-9]{6,}$/);
    const inv = await DB.prepare('SELECT * FROM invites WHERE code=?').bind(acc.code).first<any>();
    expect(inv).toMatchObject({ coach_id: 'coach1', client_name: 'Sara Alaoui', phone: '+212612345678', used_by: null });
    // Accepter à nouveau renvoie le même code.
    expect((await (await call(`/coach/leads/${leads[0].id}/accept`, { method: 'POST' })).json<any>()).code).toBe(acc.code);
    expect((await (await call('/coach/leads')).json<any[]>())[0].status).toBe('accepted');
    expect((await call(`/coach/leads/${leads[0].id}/decline`, { method: 'POST' })).status).toBe(404);
  });

  it('protège les pages et les demandes des autres coachs', async () => {
    const { call, form, token2, DB } = await setup();
    await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'coach-yassine', published: true, data: page }) });
    // Adresse déjà prise.
    expect((await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'coach-yassine', published: true, data: {} }) }, token2)).status).toBe(409);
    expect((await call('/coach/page', { method: 'PUT', body: JSON.stringify({ slug: 'x', data: {} }) })).status).toBe(400);
    await form('/p/coach-yassine/demande', answers);
    const [lead] = await (await call('/coach/leads')).json<any[]>();
    expect(await (await call('/coach/leads', {}, token2)).json()).toEqual([]);
    expect((await call(`/coach/leads/${lead.id}/accept`, { method: 'POST' }, token2)).status).toBe(404);
    expect((await call(`/coach/leads/${lead.id}/decline`, { method: 'POST' }, token2)).status).toBe(404);
    expect((await call(`/coach/leads/${lead.id}/decline`, { method: 'POST' })).status).toBe(200);
    expect((await call('/coach/leads', {}, null)).status).toBe(401);
    // Essai terminé : la demande ne peut plus être acceptée (comme une invitation).
    await form('/p/coach-yassine/demande', { ...answers, phone: '0611111111' });
    const second = (await (await call('/coach/leads')).json<any[]>()).find((l) => l.status === 'new');
    (DB as any).raw.exec(`INSERT OR REPLACE INTO coaches (user_id,plan,status,trial_ends_at) VALUES ('coach1','essai','essai','2020-01-01')`);
    (DB as any).raw.exec(`UPDATE users SET is_admin=0`);
    const refused = await call(`/coach/leads/${second.id}/accept`, { method: 'POST' });
    expect(refused.status).toBe(402);
    expect((await refused.json<any>()).code).toBe('subscription');
    (DB as any).raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_id) VALUES ('c','cl@t.ma','Client','x','client','coach1')`);
    const client = await signJwt({ sub: 'c', role: 'client', coach: 'coach1' }, SECRET);
    expect((await call('/coach/page', {}, client)).status).toBe(403);
  });
});
