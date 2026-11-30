/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import app from '../src/index';
import { voiceLabel } from '../src/voice';
import { signJwt } from '../src/crypto';

// Mini D1 au-dessus de node:sqlite, avec toutes les migrations.
function fakeD1(): D1Database {
  const db = new DatabaseSync(':memory:');
  const dir = new URL('../migrations/', import.meta.url);
  for (const f of readdirSync(dir).sort()) db.exec(readFileSync(new URL(f, dir), 'utf8'));
  const fix = (a: any[]) => a.map((x) => (x instanceof ArrayBuffer ? new Uint8Array(x) : x === undefined ? null : x));
  const stmt = (sql: string, args: any[] = []): any => ({
    bind: (...a: any[]) => stmt(sql, fix(a)),
    first: async () => db.prepare(sql).get(...args) ?? null,
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    run: async () => {
      const r = db.prepare(sql).run(...args);
      return { meta: { changes: Number(r.changes) } };
    },
  });
  const d1 = { prepare: (sql: string) => stmt(sql), batch: async (s: any[]) => Promise.all(s.map((x) => x.run())) } as any;
  db.exec(`INSERT INTO users (id,email,name,pass_hash,role) VALUES ('coach1','c@t.ma','Coach','x','coach');
    INSERT INTO users (id,email,name,pass_hash,role,coach_id) VALUES ('cli1','a@t.ma','Client','x','client','coach1');
    INSERT INTO users (id,email,name,pass_hash,role,coach_id) VALUES ('cli2','b@t.ma','Autre','x','client','coach1');`);
  return d1;
}

const env = () => ({ DB: fakeD1(), JWT_SECRET: 'secret', COACH_SIGNUP_CODE: 'X' }) as any;
const tokenFor = (sub: string, role: 'coach' | 'client', coach: string | null) => signJwt({ sub, role, coach }, 'secret');

async function sendVoice(e: any, token: string, to: string, bytes: Uint8Array, durationMs: number, type = 'audio/webm;codecs=opus', mimeType?: string) {
  const form = new FormData();
  form.append('file', new File([bytes as any], 'vocal.webm', { type }));
  form.append('durationMs', String(durationMs));
  if (mimeType) form.append('mimeType', mimeType);
  return app.fetch(new Request(`http://api/messages/${to}/voice`, { method: 'POST', headers: { Authorization: `Bearer ${token}` }, body: form }), e);
}

describe('messages vocaux', () => {
  it('le client envoie un vocal, le coach le reçoit avec un lien lisible', async () => {
    const e = env();
    const client = await tokenFor('cli1', 'client', 'coach1');
    const audio = new Uint8Array(5000).map((_, i) => i % 251);
    const r = await sendVoice(e, client, 'coach1', audio, 12_400);
    expect(r.status).toBe(200);
    const sent = await r.json<any>();
    expect(sent).toMatchObject({ kind: 'voice', mediaType: 'audio/webm', durationMs: 12_400, body: '🎤 Message vocal (0:12)' });

    const coach = await tokenFor('coach1', 'coach', null);
    const list = await (await app.fetch(new Request('http://api/messages/cli1', { headers: { Authorization: `Bearer ${coach}` } }), e)).json<any[]>();
    expect(list).toHaveLength(1);
    expect(list[0].kind).toBe('voice');

    // Lecture complète puis partielle (Range), sans jeton : le lien est signé.
    const full = await app.fetch(new Request(list[0].mediaUrl), e);
    expect(full.status).toBe(200);
    expect(full.headers.get('Content-Type')).toBe('audio/webm');
    expect(new Uint8Array(await full.arrayBuffer())).toEqual(audio);
    const part = await app.fetch(new Request(list[0].mediaUrl, { headers: { Range: 'bytes=100-199' } }), e);
    expect(part.status).toBe(206);
    expect(part.headers.get('Content-Range')).toBe('bytes 100-199/5000');
    expect(new Uint8Array(await part.arrayBuffer())).toEqual(audio.slice(100, 200));
    const tail = await app.fetch(new Request(list[0].mediaUrl, { headers: { Range: 'bytes=4990-' } }), e);
    expect((await tail.arrayBuffer()).byteLength).toBe(10);
    const outside = await app.fetch(new Request(list[0].mediaUrl, { headers: { Range: 'bytes=9000-' } }), e);
    expect(outside.status).toBe(416);
    // Lien falsifié : refusé.
    expect((await app.fetch(new Request(list[0].mediaUrl.replace(/sig=[^&]+/, 'sig=abc')), e)).status).toBe(403);
  });

  it('refuse un vocal trop lourd, trop long ou vers quelqu\'un d\'autre que son coach', async () => {
    const e = env();
    const client = await tokenFor('cli1', 'client', 'coach1');
    expect((await sendVoice(e, client, 'coach1', new Uint8Array(1024 * 1024 + 1), 60_000)).status).toBe(400);
    expect((await sendVoice(e, client, 'coach1', new Uint8Array(1000), 4 * 60_000)).status).toBe(400);
    expect((await sendVoice(e, client, 'coach1', new Uint8Array(1000), 0)).status).toBe(400);
    expect((await sendVoice(e, client, 'cli2', new Uint8Array(1000), 3000)).status).toBe(403);
    // Le coach ne peut écrire qu'à ses propres clients.
    const coach = await tokenFor('coach1', 'coach', null);
    const ok = await sendVoice(e, coach, 'cli2', new Uint8Array(1000), 3000, 'application/octet-stream', 'audio/mp4');
    expect(ok.status).toBe(200);
    expect((await ok.json<any>()).mediaType).toBe('audio/mp4');
    expect((await sendVoice(e, coach, 'inconnu', new Uint8Array(1000), 3000)).status).toBe(403);
  });

  it('les messages texte restent inchangés', async () => {
    const e = env();
    const coach = await tokenFor('coach1', 'coach', null);
    const headers = { Authorization: `Bearer ${coach}`, 'Content-Type': 'application/json' };
    await app.fetch(new Request('http://api/messages/cli1', { method: 'POST', headers, body: JSON.stringify({ body: 'Salut' }) }), e);
    const list = await (await app.fetch(new Request('http://api/messages/cli1', { headers }), e)).json<any[]>();
    expect(list[0]).toEqual({ id: 1, from: 'coach1', to: 'cli1', body: 'Salut', createdAt: expect.any(String), read: false });
  });

  it('défis : seul le coach les enregistre', async () => {
    const e = env();
    const body = JSON.stringify({ items: [{ id: 'd1', title: '10 000 pas', type: 'steps', target: 10000, start: '2026-12-01', days: 7 }] });
    const coach = await tokenFor('coach1', 'coach', null);
    const put = await app.fetch(new Request('http://api/users/cli1/plans/challenges', { method: 'PUT', headers: { Authorization: `Bearer ${coach}` }, body }), e);
    expect(put.status).toBe(200);
    const client = await tokenFor('cli1', 'client', 'coach1');
    const got = await (await app.fetch(new Request('http://api/users/cli1/plans/challenges', { headers: { Authorization: `Bearer ${client}` } }), e)).json<any>();
    expect(got.data.items[0].title).toBe('10 000 pas');
    const byClient = await app.fetch(new Request('http://api/users/cli1/plans/challenges', { method: 'PUT', headers: { Authorization: `Bearer ${client}` }, body }), e);
    expect(byClient.status).toBe(403);
  });

  it('libellé du vocal', () => {
    expect(voiceLabel(400)).toBe('🎤 Message vocal (0:01)');
    expect(voiceLabel(75_000)).toBe('🎤 Message vocal (1:15)');
  });
});
