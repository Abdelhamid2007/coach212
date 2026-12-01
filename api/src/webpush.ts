// Notifications web push (RFC 8030) : clés VAPID (RFC 8292) et chiffrement aes128gcm (RFC 8291),
// avec WebCrypto uniquement. Les clés VAPID sont créées une fois et gardées dans platform_settings.

const enc = new TextEncoder();

export function b64u(bytes: ArrayBuffer | Uint8Array): string {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let s = '';
  for (const x of b) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function fromB64u(s: string): Uint8Array {
  const b64 = s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4);
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
}

function concat(...parts: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let i = 0;
  for (const p of parts) {
    out.set(p, i);
    i += p.length;
  }
  return out;
}

async function hkdf(salt: Uint8Array, ikm: Uint8Array, info: Uint8Array, bytes: number): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey('raw', ikm, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info }, key, bytes * 8));
}

export interface VapidKeys {
  publicKey: string; // point P-256 non compressé, base64url (65 octets)
  privateJwk: JsonWebKey;
}

/** Clés VAPID de la plateforme (créées au premier appel). */
export async function vapidKeys(db: D1Database): Promise<VapidKeys> {
  const row = await db.prepare("SELECT value FROM platform_settings WHERE key='vapid'").first<any>();
  if (row?.value) return JSON.parse(row.value);
  const pair = (await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify'])) as CryptoKeyPair;
  const keys: VapidKeys = {
    publicKey: b64u(await crypto.subtle.exportKey('raw', pair.publicKey) as ArrayBuffer),
    privateJwk: (await crypto.subtle.exportKey('jwk', pair.privateKey)) as JsonWebKey,
  };
  // Deux appels simultanés : le premier enregistré gagne.
  await db.prepare("INSERT OR IGNORE INTO platform_settings (key, value) VALUES ('vapid', ?)").bind(JSON.stringify(keys)).run();
  const saved = await db.prepare("SELECT value FROM platform_settings WHERE key='vapid'").first<any>();
  return JSON.parse(saved.value);
}

/** En-tête Authorization VAPID pour le service de push de l'abonnement. */
export async function vapidAuth(endpoint: string, keys: VapidKeys, subject: string): Promise<string> {
  const aud = new URL(endpoint).origin;
  const header = b64u(enc.encode(JSON.stringify({ typ: 'JWT', alg: 'ES256' })));
  const claims = b64u(enc.encode(JSON.stringify({ aud, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: subject })));
  const key = await crypto.subtle.importKey('jwk', keys.privateJwk, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, enc.encode(`${header}.${claims}`));
  return `vapid t=${header}.${claims}.${b64u(sig)}, k=${keys.publicKey}`;
}

/** Chiffre le message pour l'abonnement (aes128gcm, un seul enregistrement). */
export async function encryptPayload(payload: string, p256dh: string, auth: string): Promise<Uint8Array> {
  const uaPublic = fromB64u(p256dh);
  const authSecret = fromB64u(auth);
  const local = (await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits'])) as CryptoKeyPair;
  const asPublic = new Uint8Array(await crypto.subtle.exportKey('raw', local.publicKey) as ArrayBuffer);
  const uaKey = await crypto.subtle.importKey('raw', uaPublic, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: uaKey } as any, local.privateKey, 256));
  const ikm = await hkdf(authSecret, ecdh, concat(enc.encode('WebPush: info\0'), uaPublic, asPublic), 32);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(salt, ikm, enc.encode('Content-Encoding: aes128gcm\0'), 16);
  const nonce = await hkdf(salt, ikm, enc.encode('Content-Encoding: nonce\0'), 12);
  const key = await crypto.subtle.importKey('raw', cek, 'AES-GCM', false, ['encrypt']);
  const plain = concat(enc.encode(payload), new Uint8Array([2]));
  const cipher = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce }, key, plain));
  const rs = new Uint8Array(4);
  new DataView(rs.buffer).setUint32(0, 4096);
  return concat(salt, rs, new Uint8Array([asPublic.length]), asPublic, cipher);
}

export interface PushSub {
  endpoint: string;
  p256dh: string;
  auth: string;
}

/** Envoie une notification. Renvoie le code HTTP du service de push (404 / 410 : abonnement expiré). */
export async function sendPush(sub: PushSub, message: object, keys: VapidKeys, subject: string, fetchFn: typeof fetch = fetch): Promise<number> {
  const body = await encryptPayload(JSON.stringify(message), sub.p256dh, sub.auth);
  const r = await fetchFn(sub.endpoint, {
    method: 'POST',
    headers: {
      Authorization: await vapidAuth(sub.endpoint, keys, subject),
      'Content-Encoding': 'aes128gcm',
      'Content-Type': 'application/octet-stream',
      TTL: '3600',
      Urgency: 'normal',
    },
    body,
  });
  return r.status;
}

/** Adresse du service de push autorisée (évite d'envoyer des requêtes vers n'importe quel serveur). */
export function allowedEndpoint(endpoint: string): boolean {
  try {
    const u = new URL(endpoint);
    return u.protocol === 'https:' && /(^|\.)(googleapis\.com|mozilla\.com|mozaws\.net|push\.apple\.com|windows\.com|microsoft\.com)$/.test(u.hostname);
  } catch {
    return false;
  }
}

/** Tâche planifiée : envoie les rappels arrivés à l'heure (20 min de retard au plus). */
export async function sendDuePushes(db: D1Database, subject: string, now = new Date(), fetchFn: typeof fetch = fetch): Promise<number> {
  const nowIso = now.toISOString();
  const from = new Date(now.getTime() - 20 * 60 * 1000).toISOString();
  const { results: due } = await db
    .prepare('SELECT * FROM push_queue WHERE sent=0 AND at<=? AND at>=? ORDER BY at LIMIT 500')
    .bind(nowIso, from)
    .all<any>();
  await db.prepare('UPDATE push_queue SET sent=1 WHERE sent=0 AND at<=?').bind(nowIso).run();
  await db.prepare('DELETE FROM push_queue WHERE sent=1 AND at<?').bind(new Date(now.getTime() - 2 * 86400000).toISOString()).run();
  if (!due.length) return 0;
  const keys = await vapidKeys(db);
  const subsByUser = new Map<string, PushSub[]>();
  let sent = 0;
  for (const r of due) {
    if (!subsByUser.has(r.user_id)) {
      const { results } = await db.prepare('SELECT endpoint, p256dh, auth FROM push_subs WHERE user_id=?').bind(r.user_id).all<any>();
      subsByUser.set(r.user_id, results);
    }
    for (const s of subsByUser.get(r.user_id)!) {
      try {
        const status = await sendPush(s, { title: r.title, body: r.body, tag: r.kind || 'coach212' }, keys, subject, fetchFn);
        if (status === 404 || status === 410) await db.prepare('DELETE FROM push_subs WHERE endpoint=?').bind(s.endpoint).run();
        else if (status < 300) sent++;
      } catch (e) {
        console.log(`Push non envoyé : ${e}`);
      }
    }
  }
  return sent;
}
