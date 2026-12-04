/// <reference types="node" />
import { describe, expect, it, vi } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { cleanDate, healthDocClient, parseHealthDoc, standardize } from '../src/health_doc';
import { healthDocsSummary } from '../src/ai_chat';
import { bmr, measuredBodyFat } from '../src/ai_coach';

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

const zeros = { weightKg: 0, heightCm: 0, age: 0, bodyFatPct: 0, fatMassKg: 0, muscleKg: 0, leanMassKg: 0, waterL: 0, visceralFat: 0, bmrKcal: 0, bmi: 0, score: 0, vatG: 0, boneTScore: 99 };
const analyses = {
  readable: true, kind: 'analyses', date: '2026-11-20', source: 'Laboratoire Atlas', note: '',
  body: zeros,
  labs: [
    { key: 'glucose', name: 'Glycémie à jeun', value: 1.18, unit: 'g/L', ref: '0,70 - 1,10', flag: 'haut' },
    { key: 'hba1c', name: 'HbA1c', value: 46, unit: 'mmol/mol', ref: '< 42', flag: 'haut' },
    { key: 'ldl', name: 'LDL', value: 4.5, unit: 'mmol/L', ref: '', flag: '' },
    { key: 'vitaminD', name: 'Vitamine D', value: 30, unit: 'nmol/L', ref: '75 - 250', flag: 'bas' },
    { key: 'tsh', name: 'TSH', value: 2.1, unit: 'µUI/mL', ref: '0,4 - 4', flag: '' },
    { key: 'glucose', name: 'Glycémie', value: 118, unit: 'unité inconnue', ref: '', flag: '' },
    { key: 'autre', name: 'VGM', value: 88, unit: 'fL', ref: '80 - 100', flag: '' },
    { key: 'ldl', name: '', value: 1, unit: 'g/L', ref: '', flag: '' },
  ],
};
const dexa = {
  readable: true, kind: 'dexa', date: '2026-11-02', source: 'Hologic', note: '',
  body: { ...zeros, weightKg: 82.4, heightCm: 178, bodyFatPct: 24.8, fatMassKg: 20.4, leanMassKg: 59.1, vatG: 640, boneTScore: -1.2 },
  labs: [],
};

const message = (json: object) => ({
  id: 'm', type: 'message', role: 'assistant', model: 'claude-sonnet-5-5', stop_reason: 'end_turn', stop_sequence: null,
  content: [{ type: 'text', text: JSON.stringify(json) }], usage: { input_tokens: 1, output_tokens: 1 },
});

describe('conversion des analyses', () => {
  it('ramène chaque marqueur à l\'unité des labos marocains', () => {
    expect(standardize('glucose', 126, 'mg/dL')).toBe(1.26);
    expect(standardize('glucose', 7, 'mmol/L')).toBeCloseTo(1.261, 2);
    expect(standardize('cholesterol', 5.2, 'mmol/l')).toBeCloseTo(2.01, 2);
    expect(standardize('triglycerides', 1.7, 'mmol/L')).toBeCloseTo(1.506, 2);
    expect(standardize('hba1c', 48, 'mmol/mol')).toBeCloseTo(6.54, 1);
    expect(standardize('vitaminD', 50, 'nmol/L')).toBeCloseTo(20.03, 1);
    expect(standardize('creatinine', 80, 'µmol/L')).toBeCloseTo(9.05, 1);
    expect(standardize('hemoglobin', 135, 'g/L')).toBe(13.5);
    expect(standardize('tsh', 2.5, 'μUI/mL')).toBe(2.5);
  });

  it('unité inconnue ou valeur absurde : pas de valeur convertie', () => {
    expect(standardize('glucose', 1.1, 'mg')).toBeNull();
    expect(standardize('glucose', 110, 'g/L')).toBeNull();
  });

  it('date du document valide, pas dans le futur', () => {
    expect(cleanDate('2026-11-20', '2026-12-04')).toBe('2026-11-20');
    expect(cleanDate('2026-12-20', '2026-12-04')).toBe('');
    expect(cleanDate('2026-02-30', '2026-12-04')).toBe('');
    expect(cleanDate('20/11/2026', '2026-12-04')).toBe('');
  });
});

describe('lecture de la réponse', () => {
  it('analyses : convertit, garde les lignes nommées, ignore le reste', () => {
    const d = parseHealthDoc(analyses, '2026-12-04');
    expect(d.kind).toBe('analyses');
    expect(d.labs).toHaveLength(7);
    expect(d.labs[0]).toMatchObject({ key: 'glucose', std: 1.18, stdUnit: 'g/L', flag: 'haut' });
    expect(d.labs[1].std).toBeCloseTo(6.36, 1);
    expect(d.labs[2].std).toBeCloseTo(1.74, 1);
    expect(d.labs[5]).toMatchObject({ value: 118, std: null });
    expect(d.labs[6]).toMatchObject({ key: 'autre', std: null, stdUnit: '' });
    expect(d.body.boneTScore).toBe(99);
  });

  it('DEXA : valeurs du corps entier, T-score négatif gardé', () => {
    const d = parseHealthDoc({ ...dexa, body: { ...dexa.body, muscleKg: 500, age: 0 } }, '2026-12-04');
    expect(d.kind).toBe('dexa');
    expect(d.body).toMatchObject({ weightKg: 82.4, bodyFatPct: 24.8, leanMassKg: 59.1, vatG: 640, boneTScore: -1.2, muscleKg: 0 });
  });

  it('document illisible : rien à proposer', () => {
    const d = parseHealthDoc({ readable: true, kind: 'autre', date: '', source: '', body: zeros, labs: [], note: 'Photo floue' }, '2026-12-04');
    expect(d.readable).toBe(false);
    expect(d.note).toBe('Photo floue');
  });
});

describe('appel à Claude', () => {
  it('envoie le PDF comme document, JSON imposé et effort élevé', async () => {
    let sent: any;
    const fakeFetch = (async (_u: any, init: any) => {
      sent = JSON.parse(init.body);
      return new Response(JSON.stringify(message(dexa)), { status: 200, headers: { 'content-type': 'application/json' } });
    }) as any;
    const r = await healthDocClient('k', 'claude-sonnet-5-5', fakeFetch)([{ mediaType: 'application/pdf', data: 'JVBERi0=' }], 'dexa');
    expect((r.raw as any).kind).toBe('dexa');
    expect(sent.messages[0].content[0]).toMatchObject({ type: 'document', source: { type: 'base64', media_type: 'application/pdf' } });
    expect(sent.messages[0].content[1].text).toContain('DEXA');
    expect(sent.output_config).toMatchObject({ effort: 'high', format: { type: 'json_schema' } });
  });
});

const SECRET = 'secret-de-test';
async function setup() {
  const DB = fakeD1();
  const raw = (DB as any).raw as DatabaseSync;
  const env = { DB, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'X', ANTHROPIC_API_KEY: 'k' } as any;
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_id,created_at) VALUES ('cli1','a@t.ma','Amine','x','client',NULL,'2026-01-01 00:00:00')`);
  raw.exec("UPDATE users SET ai_paid_until='2099-12-31' WHERE id='cli1'");
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,created_at) VALUES ('cli2','b@t.ma','Sara','x','client','2026-01-01 00:00:00')`);
  const client = await signJwt({ sub: 'cli1', role: 'client', coach: null }, SECRET);
  const other = await signJwt({ sub: 'cli2', role: 'client', coach: null }, SECRET);
  const send = (t: string, files: Uint8Array<ArrayBuffer>[]) => {
    const form = new FormData();
    for (const b of files) form.append('file', new File([b], 'page', { type: 'application/octet-stream' }));
    form.append('kind', 'analyses');
    return app.request('https://api.test/users/cli1/health-doc', { method: 'POST', body: form, headers: { Authorization: `Bearer ${t}` } }, env);
  };
  return { raw, send, client, other, env };
}
const JPEG = () => new Uint8Array([0xff, 0xd8, 0xff, 1, 2, 3]);
const PDF = () => new Uint8Array(new TextEncoder().encode('%PDF-1.7 ...'));

describe('route /health-doc', () => {
  it('lit le document du client sans le garder ni toucher au profil', async () => {
    const { send, client, raw } = await setup();
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async () => new Response(JSON.stringify(message(analyses)), { status: 200, headers: { 'content-type': 'application/json' } }));
    const r = await send(client, [JPEG(), JPEG()]);
    expect(r.status).toBe(200);
    const body = (await r.json()) as any;
    expect(body.labs[0]).toMatchObject({ key: 'glucose', std: 1.18 });
    expect((raw.prepare('SELECT COUNT(*) AS n FROM records').get() as any).n).toBe(0);
    expect((raw.prepare('SELECT COUNT(*) AS n FROM profiles').get() as any).n).toBe(0);
    expect((raw.prepare('SELECT n FROM health_doc_usage WHERE user_id=?').get('cli1') as any).n).toBe(1);
    spy.mockRestore();
  });

  it('refuse un autre compte, trop de pages, un PDF mêlé à des photos, un format inconnu', async () => {
    const { send, client, other } = await setup();
    expect((await send(other, [JPEG()])).status).toBe(403);
    expect((await send(client, [JPEG(), JPEG(), JPEG(), JPEG(), JPEG()])).status).toBe(400);
    expect((await send(client, [PDF(), JPEG()])).status).toBe(400);
    expect((await send(client, [new Uint8Array(new TextEncoder().encode('texte'))])).status).toBe(400);
  });

  it('une panne de l\'IA rend l\'essai', async () => {
    const { send, client, raw } = await setup();
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async () => new Response(JSON.stringify({ type: 'error', error: { type: 'api_error', message: 'boom' } }), { status: 400, headers: { 'content-type': 'application/json' } }));
    const r = await send(client, [PDF()]);
    expect(r.status).toBe(502);
    expect(((await r.json()) as any).error).toContain('document');
    expect((raw.prepare('SELECT n FROM health_doc_usage WHERE user_id=?').get('cli1') as any).n).toBe(0);
    spy.mockRestore();
  });

  it('les valeurs validées se gardent dans records (kind healthdoc)', async () => {
    const { client, env } = await setup();
    const r = await app.request('https://api.test/users/cli1/records/healthdoc/2026-11-20-analyses', {
      method: 'PUT', body: JSON.stringify({ date: '2026-11-20', data: { kind: 'analyses', labs: [] } }),
      headers: { Authorization: `Bearer ${client}`, 'content-type': 'application/json' },
    }, env);
    expect(r.status).toBe(200);
  });
});

describe('Coach IA et calories', () => {
  it('résume les derniers documents pour le Coach IA', () => {
    const s = healthDocsSummary([
      { date: '2026-11-20', data: parseHealthDoc(analyses, '2026-12-04') },
      { date: '2026-11-02', data: parseHealthDoc(dexa, '2026-12-04') },
    ]);
    expect(s).toContain('analyses de sang du 2026-11-20 : Glycémie à jeun 1.18 g/L (haut)');
    expect(s).toContain('DEXA du 2026-11-02 (référence) : 24.8 % de masse grasse');
    expect(s).toContain('T-score osseux -1.2');
  });

  it('masse grasse mesurée récente : métabolisme sur la masse maigre (Katch-McArdle)', () => {
    const today = new Date().toISOString().slice(0, 10);
    const p = { sex: 'homme', age: 30, heightCm: 178, weightKg: 82, bodyFat: { pct: 25, source: 'dexa', date: today } };
    expect(measuredBodyFat(p)).toBe(25);
    expect(bmr(p)).toBeCloseTo(370 + 21.6 * 82 * 0.75, 5);
    const ancien = { ...p, bodyFat: { pct: 25, source: 'dexa', date: '2020-01-01' } };
    expect(measuredBodyFat(ancien)).toBeNull();
    expect(bmr(ancien)).toBe(10 * 82 + 6.25 * 178 - 5 * 30 + 5);
  });
});
