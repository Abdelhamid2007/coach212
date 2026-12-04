import { beforeEach, describe, expect, it } from 'vitest';
import { app } from '../src/index';
import { signJwt } from '../src/crypto';
import {
  cardProvider, cmiAccepts, cmiAmount, cmiHash, cmiStatus, decryptSecret, encryptSecret, natCaseCompare, verifyCmiHash,
} from '../src/cmi';
import { testD1 } from './d1';

const SECRET = 'secret-de-test';
const CMI_KEY = 'cle-de-chiffrement-cmi-de-test';
const STORE_KEY = 'TEST1234';
let db: ReturnType<typeof testD1>;
let extraEnv: Record<string, string> = {};

const env = () => ({ DB: db, JWT_SECRET: SECRET, COACH_SIGNUP_CODE: 'x', CMI_ENCRYPTION_KEY: CMI_KEY, ...extraEnv }) as any;
async function call(path: string, sub: string, role: 'coach' | 'client', init: { method?: string; body?: unknown } = {}) {
  const res = await app.fetch(
    new Request(`https://api.test${path}`, {
      method: init.method ?? 'GET',
      headers: { Authorization: `Bearer ${await signJwt({ sub, role, coach: role === 'client' ? 'coach' : null }, SECRET)}`, 'Content-Type': 'application/json' },
      body: init.body === undefined ? undefined : JSON.stringify(init.body),
    }),
    env(),
  );
  return { status: res.status, json: (await res.json().catch(() => null)) as any };
}
const fetchPublic = (path: string, init?: RequestInit) => app.fetch(new Request(`https://api.test${path}`, init), env());
const run = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).run(...(args as any[]));
const one = (sql: string, ...args: unknown[]) => db.raw.prepare(sql).get(...(args as any[])) as any;

/** Simule l'appel serveur du CMI après un paiement (champs renvoyés + HASH signé par la clé). */
async function cmiCallback(fields: Record<string, string>, key = STORE_KEY) {
  const p = { ...fields, HASH: await cmiHash(fields, key) };
  const res = await fetchPublic('/cmi/callback', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(p).toString() });
  return res.text();
}

/** Lit les champs du formulaire de la page de redirection vers le CMI. */
function formFields(html: string) {
  const out: Record<string, string> = {};
  for (const m of html.matchAll(/<input type="hidden" name="([^"]+)" value="([^"]*)">/g)) {
    out[m[1]] = m[2].replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
  }
  return out;
}

describe('CMI : fonctions de base', () => {
  it('hash ver3 identique au kit CMI (tri naturel, échappement, clé à la fin)', async () => {
    const p = { clientid: '600000000', amount: '250.00', oid: 'C212X', okUrl: 'https://a/ok', BillToStreet1: 'x|y', BillToStreet12: 'z', BillToStreet2: ' w ', currency: '504', encoding: 'UTF-8', rnd: 'abc\\d' };
    // Valeur calculée indépendamment (Python, même algorithme que le kit PHP du CMI).
    const expected = 'mRinQjhfLyHcdyzhRZ4U7eeuguh6NZQV9gJ7l+FzALxpgMqX00aCCpM0d3Sheb+1nuq9BsOoMgIzcvqHyzaOBA==';
    expect(await cmiHash(p, STORE_KEY)).toBe(expected);
    expect(await cmiHash({ ...p, HASH: 'peu importe' }, STORE_KEY)).toBe(expected);
    expect(await verifyCmiHash({ ...p, HASH: expected }, STORE_KEY)).toBe(true);
    expect(await verifyCmiHash({ ...p, amount: '2500.00', HASH: expected }, STORE_KEY)).toBe(false);
    expect(await verifyCmiHash({ ...p, HASH: expected }, 'autre')).toBe(false);
    expect(await verifyCmiHash(p, STORE_KEY)).toBe(false);
  });

  it('tri des champs comme natcasesort', () => {
    expect(['okUrl', 'BillToStreet12', 'amount', 'BillToStreet2', 'CallbackResponse'].sort(natCaseCompare))
      .toEqual(['amount', 'BillToStreet2', 'BillToStreet12', 'CallbackResponse', 'okUrl']);
  });

  it('montant au format CMI', () => {
    expect(cmiAmount(40000)).toBe('400.00');
    expect(cmiAmount(12345)).toBe('123.45');
  });

  it('chiffre la clé de hachage, liée au coach', async () => {
    const enc = await encryptSecret(STORE_KEY, CMI_KEY, 'coach');
    expect(enc).toMatch(/^v1\./);
    expect(enc).not.toContain(STORE_KEY);
    expect(await decryptSecret(enc, CMI_KEY, 'coach')).toBe(STORE_KEY);
    await expect(decryptSecret(enc, CMI_KEY, 'autre-coach')).rejects.toThrow();
    await expect(decryptSecret(enc, 'mauvaise-cle-de-chiffrement', 'coach')).rejects.toThrow();
  });

  it('état et choix de la passerelle', () => {
    const live = { cmi_client_id: '600000000', cmi_store_key_enc: 'v1.x.y', cmi_mode: 'live' };
    expect(cmiStatus(null)).toBe('none');
    expect(cmiStatus({ cmi_client_id: '600000000' })).toBe('none');
    expect(cmiStatus({ ...live, cmi_mode: 'test' })).toBe('test');
    expect(cmiStatus(live)).toBe('live');
    expect(cmiAccepts({ CMI_ENCRYPTION_KEY: CMI_KEY }, live)).toBe(true);
    expect(cmiAccepts({}, live)).toBe(false);
    expect(cmiAccepts({ CMI_ENCRYPTION_KEY: CMI_KEY }, { ...live, cmi_mode: 'test' })).toBe(false);
    const both = { ...live, stripe_account_id: 'acct_1', stripe_charges_enabled: 1 };
    const e = { CMI_ENCRYPTION_KEY: CMI_KEY, STRIPE_SECRET_KEY: 'sk_test_x' };
    expect(cardProvider(e, both)).toBe('cmi');
    expect(cardProvider(e, both, 'EUR')).toBe('stripe');
    expect(cardProvider({ STRIPE_SECRET_KEY: 'sk_test_x' }, both)).toBe('stripe');
    expect(cardProvider({}, both)).toBe(null);
  });
});

// Échéance dans 30 jours : l'abonnement de Sara reste actif quel que soit le jour du test.
const PAID_UNTIL = new Date(Date.now() + 30 * 86400_000).toISOString().slice(0, 10);

describe('CMI : parcours complet', () => {
  beforeEach(() => {
    db = testD1();
    extraEnv = {};
    const user = (id: string, role: string, name: string, coach: string | null = null) =>
      run('INSERT INTO users (id,email,name,pass_hash,role,coach_id) VALUES (?,?,?,?,?,?)', id, `${id}@test.ma`, name, 'x', role, coach);
    user('coach', 'coach', 'Karim Coach');
    user('sara', 'client', 'Sara Alami', 'coach');
    run("INSERT INTO coaches (user_id,plan,status) VALUES ('coach','essai','actif')");
    run("INSERT INTO billing_plans (id,coach_id,name,price_cents) VALUES ('p1','coach','Mensuel',40000)");
    run("INSERT INTO subscriptions (client_id,coach_id,plan_id,plan_name,price_cents,start_date,paid_until) VALUES ('sara','coach','p1','Mensuel',40000,'2026-11-01',?)", PAID_UNTIL);
  });

  it('le coach enregistre ses identifiants : clé chiffrée, jamais renvoyée', async () => {
    expect((await call('/coach/cmi', 'coach', 'coach')).json).toMatchObject({ available: true, status: 'none', hasStoreKey: false });
    expect((await call('/coach/cmi', 'sara', 'client')).status).toBe(403);
    expect((await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000' } })).status).toBe(400);
    expect((await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '60|0', storeKey: STORE_KEY } })).status).toBe(400);
    const saved = await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600 000 000', storeKey: STORE_KEY, mode: 'test' } });
    expect(saved.status).toBe(200);
    expect(saved.json).toMatchObject({ status: 'test', clientId: '600000000', hasStoreKey: true, acceptsCards: false, callbackUrl: 'https://api.test/cmi/callback' });
    expect(JSON.stringify(saved.json)).not.toContain(STORE_KEY);
    const row = one("SELECT cmi_store_key_enc FROM coaches WHERE user_id='coach'");
    expect(row.cmi_store_key_enc).not.toContain(STORE_KEY);
    // Passage en production sans ressaisir la clé (même identifiant).
    const live = await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', mode: 'live' } });
    expect(live.json).toMatchObject({ status: 'live', acceptsCards: true });
    // Nouvel identifiant : la clé doit être ressaisie.
    expect((await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '700000000', mode: 'live' } })).status).toBe(400);
  });

  it('sans CMI_ENCRYPTION_KEY, le CMI est caché', async () => {
    extraEnv = { CMI_ENCRYPTION_KEY: '' };
    expect((await call('/coach/cmi', 'coach', 'coach')).json.available).toBe(false);
    expect((await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY } })).status).toBe(503);
  });

  it('mode test : paiement d\'essai du coach sur la plateforme de test, sans toucher aux abonnements', async () => {
    await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY, mode: 'test' } });
    // Les clients ne voient pas la carte tant que le coach est en test.
    expect((await call('/me/subscription', 'sara', 'client')).json.onlinePayment).toBe(false);
    expect((await call('/me/subscription/checkout', 'sara', 'client', { method: 'POST', body: {} })).status).toBe(409);

    const t = await call('/coach/cmi/test', 'coach', 'coach', { method: 'POST' });
    expect(t.status).toBe(200);
    const page = await fetchPublic(new URL(t.json.url).pathname + new URL(t.json.url).search);
    const html = await page.text();
    expect(html).toContain('action="https://testpayment.cmi.co.ma/fim/est3Dgate"');
    const f = formFields(html);
    expect(f).toMatchObject({ clientid: '600000000', amount: '10.00', currency: '504', storetype: '3D_PAY_HOSTING', hashAlgorithm: 'ver3', callbackUrl: 'https://api.test/cmi/callback' });
    expect(await verifyCmiHash(f, STORE_KEY)).toBe(true);
    // Lien falsifié refusé.
    expect((await fetchPublic(`/cmi/payer/${t.json.id}?t=faux`)).status).toBe(400);

    const reply = await cmiCallback({ oid: t.json.id, clientid: '600000000', amount: '10.00', currency: '504', ProcReturnCode: '00', Response: 'Approved', TransId: 'T1' });
    expect(reply).toBe('ACTION=POSTAUTH');
    expect((await call('/coach/cmi', 'coach', 'coach')).json).toMatchObject({ lastTest: { status: 'paid' } });
    expect((await call('/coach/cmi', 'coach', 'coach')).json.testedAt).toBeTruthy();
    expect(one("SELECT paid_until FROM subscriptions WHERE client_id='sara'").paid_until).toBe(PAID_UNTIL);
    expect(one("SELECT store_key_enc FROM cmi_orders WHERE id=?", t.json.id).store_key_enc).toBe(null);
  });

  it('production : le client paie, le callback vérifié prolonge l\'abonnement une seule fois', async () => {
    await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY, mode: 'live' } });
    const sub = await call('/me/subscription', 'sara', 'client');
    expect(sub.json).toMatchObject({ onlinePayment: true, onlineProvider: 'cmi' });
    const co = await call('/me/subscription/checkout', 'sara', 'client', { method: 'POST', body: {} });
    expect(co.json).toMatchObject({ provider: 'cmi', amount: 400, months: 1 });
    const html = await (await fetchPublic(new URL(co.json.url).pathname + new URL(co.json.url).search)).text();
    expect(html).toContain('action="https://payment.cmi.co.ma/fim/est3Dgate"');
    const f = formFields(html);
    expect(f).toMatchObject({ amount: '400.00', BillToName: 'Sara Alami', email: 'sara@test.ma' });

    const base = { oid: co.json.id, clientid: '600000000', amount: '400.00', currency: '504', TransId: 'T9' };
    // Hash signé avec une autre clé, ou montant modifié : refusé.
    expect(await cmiCallback({ ...base, ProcReturnCode: '00', Response: 'Approved' }, 'pirate')).toBe('FAILURE');
    expect(await cmiCallback({ ...base, amount: '1.00', ProcReturnCode: '00', Response: 'Approved' })).toBe('FAILURE');
    expect(one("SELECT paid_until FROM subscriptions WHERE client_id='sara'").paid_until).toBe(PAID_UNTIL);

    expect(await cmiCallback({ ...base, ProcReturnCode: '00', Response: 'Approved' })).toBe('ACTION=POSTAUTH');
    expect(await cmiCallback({ ...base, ProcReturnCode: '00', Response: 'Approved' })).toBe('ACTION=POSTAUTH');
    const paidUntil = one("SELECT paid_until FROM subscriptions WHERE client_id='sara'").paid_until;
    expect(paidUntil > PAID_UNTIL).toBe(true);
    expect(one("SELECT period_end FROM payments WHERE provider='cmi'").period_end).toBe(paidUntil);
    expect(one("SELECT COUNT(*) n FROM payments WHERE provider='cmi' AND method='cmi' AND status='paid'").n).toBe(1);
    expect(one("SELECT status, trans_id FROM cmi_orders WHERE id=?", co.json.id)).toMatchObject({ status: 'paid', trans_id: 'T9' });
    expect(one("SELECT COUNT(*) n FROM messages WHERE body LIKE '%par carte%'").n).toBe(2);
    // Page déjà utilisée : plus de redirection vers le CMI.
    expect((await fetchPublic(new URL(co.json.url).pathname + new URL(co.json.url).search)).status).toBe(400);
  });

  it('paiement refusé par la banque : rien n\'est prolongé', async () => {
    await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY, mode: 'live' } });
    const co = await call('/me/subscription/checkout', 'sara', 'client', { method: 'POST', body: { months: 2 } });
    expect(co.json.amount).toBe(800);
    const reply = await cmiCallback({ oid: co.json.id, clientid: '600000000', amount: '800.00', currency: '504', ProcReturnCode: '51', Response: 'Declined', ErrMsg: 'Fonds insuffisants' });
    expect(reply).toBe('APPROVED');
    expect(one("SELECT status, proc_code, error FROM cmi_orders WHERE id=?", co.json.id)).toMatchObject({ status: 'failed', proc_code: '51', error: 'Fonds insuffisants' });
    expect(one("SELECT paid_until FROM subscriptions WHERE client_id='sara'").paid_until).toBe(PAID_UNTIL);
  });

  it('client sans abonnement au moment du paiement : pas d\'encaissement, le coach est prévenu', async () => {
    await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY, mode: 'live' } });
    const co = await call('/me/subscription/checkout', 'sara', 'client', { method: 'POST', body: {} });
    run("DELETE FROM subscriptions WHERE client_id='sara'");
    expect(await cmiCallback({ oid: co.json.id, clientid: '600000000', amount: '400.00', currency: '504', ProcReturnCode: '00', Response: 'Approved' })).toBe('APPROVED');
    expect(one("SELECT body FROM notices WHERE user_id='coach'").body).toMatch(/Rien n'a été encaissé/);
  });

  it('retirer le CMI efface les identifiants et ferme les paiements ouverts', async () => {
    await call('/coach/cmi', 'coach', 'coach', { method: 'PUT', body: { clientId: '600000000', storeKey: STORE_KEY, mode: 'live' } });
    const co = await call('/me/subscription/checkout', 'sara', 'client', { method: 'POST', body: {} });
    expect((await call('/coach/cmi', 'coach', 'coach', { method: 'DELETE' })).json.status).toBe('none');
    expect(one("SELECT cmi_client_id, cmi_store_key_enc FROM coaches WHERE user_id='coach'")).toMatchObject({ cmi_client_id: null, cmi_store_key_enc: null });
    expect(one("SELECT status, store_key_enc FROM cmi_orders WHERE id=?", co.json.id)).toMatchObject({ status: 'expired', store_key_enc: null });
    expect((await call('/me/subscription', 'sara', 'client')).json.onlinePayment).toBe(false);
  });

  it('page de retour du navigateur (POST du CMI)', async () => {
    const ok = await fetchPublic('/cmi/retour?etat=ok', { method: 'POST', body: 'oid=x' });
    expect(await ok.text()).toContain('ton paiement est reçu');
    const ko = await fetchPublic('/cmi/retour?etat=echec');
    expect(await ko.text()).toContain('aucun montant');
  });
});
