/// <reference types="node" />
import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import { b64u, encryptPayload, fromB64u, sendDuePushes, vapidAuth, vapidKeys } from '../src/webpush';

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

const enc = new TextEncoder();
async function hkdf(salt: Uint8Array, ikm: Uint8Array, info: Uint8Array, n: number) {
  const k = await crypto.subtle.importKey('raw', ikm, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info }, k, n * 8));
}

/** Navigateur simulé : clés de l'abonnement et déchiffrement RFC 8291. */
async function browser() {
  const pair = (await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits'])) as CryptoKeyPair;
  const pub = new Uint8Array(await crypto.subtle.exportKey('raw', pair.publicKey) as ArrayBuffer);
  const auth = crypto.getRandomValues(new Uint8Array(16));
  const decrypt = async (body: Uint8Array) => {
    const salt = body.slice(0, 16);
    const idlen = body[20];
    const asPublic = body.slice(21, 21 + idlen);
    const cipher = body.slice(21 + idlen);
    const asKey = await crypto.subtle.importKey('raw', asPublic, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
    const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: asKey } as any, pair.privateKey, 256));
    const info = new Uint8Array([...enc.encode('WebPush: info\0'), ...pub, ...asPublic]);
    const ikm = await hkdf(auth, ecdh, info, 32);
    const cek = await hkdf(salt, ikm, enc.encode('Content-Encoding: aes128gcm\0'), 16);
    const nonce = await hkdf(salt, ikm, enc.encode('Content-Encoding: nonce\0'), 12);
    const key = await crypto.subtle.importKey('raw', cek, 'AES-GCM', false, ['decrypt']);
    const plain = new Uint8Array(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, key, cipher));
    expect(plain[plain.length - 1]).toBe(2);
    return new TextDecoder().decode(plain.slice(0, -1));
  };
  return { p256dh: b64u(pub), auth: b64u(auth), decrypt };
}

describe('web push', () => {
  it('chiffre un message que le navigateur sait lire', async () => {
    const b = await browser();
    const body = await encryptPayload('{"title":"Eau"}', b.p256dh, b.auth);
    expect(await b.decrypt(body)).toBe('{"title":"Eau"}');
  });

  it('signe un jeton VAPID vérifiable avec la clé publique', async () => {
    const DB = fakeD1();
    const keys = await vapidKeys(DB);
    expect((await vapidKeys(DB)).publicKey).toBe(keys.publicKey);
    const h = await vapidAuth('https://fcm.googleapis.com/fcm/send/abc', keys, 'https://coach212.pages.dev');
    const [, jwt, k] = h.match(/^vapid t=([^,]+), k=(.+)$/)!;
    expect(k).toBe(keys.publicKey);
    const [head, claims, sig] = jwt.split('.');
    expect(JSON.parse(new TextDecoder().decode(fromB64u(claims)))).toMatchObject({ aud: 'https://fcm.googleapis.com', sub: 'https://coach212.pages.dev' });
    const pub = await crypto.subtle.importKey('raw', fromB64u(keys.publicKey), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']);
    expect(await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, pub, fromB64u(sig), enc.encode(`${head}.${claims}`))).toBe(true);
  });

  it('abonnement, rappels à venir et envoi à l\'heure par la tâche planifiée', async () => {
    const DB = fakeD1();
    const raw = (DB as any).raw as DatabaseSync;
    raw.exec(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode) VALUES ('cli1','a@t.ma','Amine','x','client','ia')`);
    const env = { DB, JWT_SECRET: 's' } as any;
    const token = await signJwt({ sub: 'cli1', role: 'client', coach: null }, 's');
    const call = (method: string, path: string, body?: object) =>
      app.request(`https://api.test${path}`, { method, headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' }, ...(body ? { body: JSON.stringify(body) } : {}) }, env);

    expect(((await (await call('GET', '/me/push/key')).json()) as any).publicKey).toHaveLength(87);
    const b = await browser();
    expect((await call('POST', '/me/push/subscribe', { endpoint: 'https://evil.example/x', keys: { p256dh: b.p256dh, auth: b.auth } })).status).toBe(400);
    expect((await call('POST', '/me/push/subscribe', { endpoint: 'https://web.push.apple.com/abc', keys: { p256dh: b.p256dh, auth: b.auth } })).status).toBe(200);

    const soon = new Date(Date.now() + 60 * 1000).toISOString();
    const later = new Date(Date.now() + 3 * 3600 * 1000).toISOString();
    const r = (await (await call('PUT', '/me/push/reminders', { reminders: [
      { at: soon, title: 'Eau', body: 'Un verre maintenant', kind: 'eau' },
      { at: later, title: 'Séance', body: 'Push à 18:00', kind: 'seance' },
      { at: '2020-01-01T00:00:00Z', title: 'Passé', body: '' },
    ] })).json()) as any;
    expect(r.count).toBe(2);

    const sent: { url: string; text: string; auth: string }[] = [];
    const fakeFetch = (async (url: any, init: any) => {
      sent.push({ url: String(url), text: await b.decrypt(new Uint8Array(init.body)), auth: init.headers.Authorization });
      return new Response('', { status: 201 });
    }) as typeof fetch;
    // 5 min plus tard : seul le rappel « Eau » part, une seule fois.
    const t = new Date(Date.now() + 5 * 60 * 1000);
    expect(await sendDuePushes(DB, 'https://coach212.pages.dev', t, fakeFetch)).toBe(1);
    expect(await sendDuePushes(DB, 'https://coach212.pages.dev', t, fakeFetch)).toBe(0);
    expect(sent[0].url).toBe('https://web.push.apple.com/abc');
    expect(JSON.parse(sent[0].text)).toMatchObject({ title: 'Eau', body: 'Un verre maintenant' });
    expect(sent[0].auth).toMatch(/^vapid t=/);

    // Abonnement expiré (410) : supprimé.
    const gone = (async () => new Response('', { status: 410 })) as unknown as typeof fetch;
    expect(await sendDuePushes(DB, 'x', new Date(Date.now() + 3 * 3600 * 1000 + 60000), gone)).toBe(0);
    expect(raw.prepare('SELECT COUNT(*) AS n FROM push_subs').get()).toMatchObject({ n: 0 });
  });
});
