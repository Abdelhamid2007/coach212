/// <reference types="node" />
import { describe, expect, it, vi } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { foodPhotoClient, parseFoodAnalysis, sniffImageType, takeDailySlot } from '../src/food_photo';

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

const assiette = {
  isFood: true,
  dish: 'Poulet grillé, riz et salade',
  items: [
    { name: 'Blanc de poulet grillé', grams: 150, isDrink: false, kcal: 248, proteinG: 46.5, carbsG: 0, fatG: 5.4, confidence: 'moyenne' },
    { name: 'Riz blanc cuit', grams: 180, isDrink: false, kcal: 234, proteinG: 4.9, carbsG: 50.4, fatG: 0.5, confidence: 'moyenne' },
  ],
  note: "L'huile de cuisson n'est pas visible.",
};

const message = (json: object) => ({
  id: 'm', type: 'message', role: 'assistant', model: 'claude-opus-5-5', stop_reason: 'end_turn', stop_sequence: null,
  content: [{ type: 'text', text: JSON.stringify(json) }], usage: { input_tokens: 1, output_tokens: 1 },
});

describe('lecture de la réponse', () => {
  it('garde les aliments plausibles et corrige les calories incohérentes', () => {
    const a = parseFoodAnalysis({
      isFood: true, dish: 'Banane', note: '',
      items: [
        { name: 'Banane', grams: 120, isDrink: false, kcal: 2000, proteinG: 1.3, carbsG: 27, fatG: 0.4, confidence: 'haute' },
        { name: '', grams: 50, kcal: 10 },
        { name: 'Rien', grams: 0, kcal: 10 },
        { name: 'Jus d\'orange', grams: 250, isDrink: true, kcal: 110, proteinG: 1.7, carbsG: 26, fatG: 0.5, confidence: 'bizarre' },
      ],
    });
    expect(a.items).toHaveLength(2);
    expect(a.items[0].kcal).toBe(Math.round(1.3 * 4 + 27 * 4 + 0.4 * 9));
    expect(a.items[1]).toMatchObject({ isDrink: true, kcal: 110, confidence: 'moyenne' });
  });

  it('photo sans aliment : liste vide et conseil', () => {
    const a = parseFoodAnalysis({ isFood: false, dish: 'x', items: [{ name: 'Chaise', grams: 3000, kcal: 1 }], note: 'Photographie ton assiette.' });
    expect(a).toEqual({ isFood: false, dish: '', items: [], note: 'Photographie ton assiette.' });
  });
});

describe('appel à Claude', () => {
  it('envoie la photo avec la précision du client, JSON imposé et modèle de secours', async () => {
    let sent: any;
    const fakeFetch = (async (_u: any, init: any) => {
      sent = JSON.parse(init.body);
      return new Response(JSON.stringify(message(assiette)), { status: 200, headers: { 'content-type': 'application/json' } });
    }) as any;
    const r = await foodPhotoClient('k', undefined, fakeFetch)({ label: 'x', mediaType: 'image/jpeg', data: 'AAAA' }, 'sans huile');
    expect(r.analysis.items).toHaveLength(2);
    expect(sent.model).toBe('claude-opus-5-5');
    expect(sent.fallbacks).toBe('default');
    expect(sent.output_config.format.type).toBe('json_schema');
    expect(sent.messages[0].content[0]).toMatchObject({ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: 'AAAA' } });
    expect(sent.messages[0].content[1].text).toContain('sans huile');
    expect(sent.messages[0].content[0].source.media_type).toBe('image/jpeg');
  });
});

const SECRET = 'secret-de-test';
async function setup(withKey = true) {
  const DB = fakeD1();
  const raw = (DB as any).raw as DatabaseSync;
  const env = { DB, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'X', ...(withKey ? { ANTHROPIC_API_KEY: 'k' } : {}) } as any;
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,created_at) VALUES ('coach1','c@t.ma','Coach','x','coach','2026-01-01 00:00:00')`);
  raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_id,created_at) VALUES ('cli1','a@t.ma','Amine','x','client','coach1','2026-01-01 00:00:00')`);
  const coach = await signJwt({ sub: 'coach1', role: 'coach', coach: null }, SECRET);
  const client = await signJwt({ sub: 'cli1', role: 'client', coach: 'coach1' }, SECRET);
  const send = (t: string, hint?: string, bytes: Uint8Array<ArrayBuffer> = new Uint8Array([0xff, 0xd8, 0xff, 1, 2, 3])) => {
    const form = new FormData();
    form.append('file', new File([bytes], 'plat.jpg', { type: 'application/octet-stream' }));
    if (hint) form.append('hint', hint);
    return app.request('https://api.test/users/cli1/food-photo', { method: 'POST', body: form, headers: { Authorization: `Bearer ${t}` } }, env);
  };
  return { DB, raw, send, coach, client };
}

describe('route /food-photo', () => {
  it('analyse la photo du client et ne garde pas la photo', async () => {
    const { send, client, raw } = await setup();
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async () => new Response(JSON.stringify(message(assiette)), { status: 200, headers: { 'content-type': 'application/json' } }));
    const r = await send(client, 'sans huile');
    expect(r.status).toBe(200);
    const body = (await r.json()) as any;
    expect(body.items[0].name).toBe('Blanc de poulet grillé');
    expect(body.model).toBe('claude-opus-5-5');
    expect((raw.prepare("SELECT COUNT(*) AS n FROM records WHERE kind='photo'").get() as any).n).toBe(0);
    expect((raw.prepare('SELECT n FROM food_photo_usage WHERE user_id=?').get('cli1') as any).n).toBe(1);
    spy.mockRestore();
  });

  it('répond dans la langue du client (réglage du compte)', async () => {
    const { send, client, raw } = await setup();
    let system = '';
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async (_u: any, init: any) => {
      system = JSON.parse(init.body).system;
      return new Response(JSON.stringify(message(assiette)), { status: 200, headers: { 'content-type': 'application/json' } });
    });
    await send(client);
    expect(system).not.toContain('LANGUE');
    raw.exec("UPDATE users SET lang='ar' WHERE id='cli1'");
    await send(client);
    expect(system).toContain('en arabe');
    spy.mockRestore();
  });

  it('réservé au client lui-même, et clé obligatoire', async () => {
    const { send, coach } = await setup();
    expect((await send(coach)).status).toBe(403);
    const sansCle = await setup(false);
    expect((await sansCle.send(sansCle.client)).status).toBe(503);
  });

  it('une panne de l\'IA ne consomme pas d\'essai', async () => {
    const { send, client, raw } = await setup();
    const spy = vi.spyOn(globalThis, 'fetch').mockImplementation(async () => new Response(JSON.stringify({ type: 'error', error: { type: 'api_error', message: 'boom' } }), { status: 400, headers: { 'content-type': 'application/json' } }));
    const r = await send(client);
    expect(r.status).toBe(502);
    expect(((await r.json()) as any).error).toContain('réessaie');
    expect((raw.prepare('SELECT n FROM food_photo_usage WHERE user_id=?').get('cli1') as any).n).toBe(0);
    spy.mockRestore();
  });

  it('reconnaît le format de la photo et refuse le reste', async () => {
    expect(sniffImageType(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0, 0]))).toBe('image/png');
    expect(sniffImageType(new TextEncoder().encode('RIFF....WEBPVP8 '))).toBe('image/webp');
    const { send, client, raw } = await setup();
    const r = await send(client, '', new Uint8Array(new TextEncoder().encode('pas une image')));
    expect(r.status).toBe(400);
    expect(raw.prepare('SELECT n FROM food_photo_usage').get()).toBeUndefined();
  });

  it('limite par jour', async () => {
    const { DB } = await setup();
    expect(await takeDailySlot(DB, 'cli1', '2026-11-30', 2)).toBe(true);
    expect(await takeDailySlot(DB, 'cli1', '2026-11-30', 2)).toBe(true);
    expect(await takeDailySlot(DB, 'cli1', '2026-11-30', 2)).toBe(false);
    expect(await takeDailySlot(DB, 'cli1', '2026-12-01', 2)).toBe(true);
  });
});
