import { describe, expect, it } from 'vitest';
import {
  acceptsCards, checkoutParams, eventAction, feeCents, feePercent, parseFeePercent, formEncode, onlineStatus, signPayload, STRIPE_COUNTRIES, verifyStripeSignature,
} from '../src/stripe';

describe('Stripe : paiement par carte', () => {
  it('encode les paramètres imbriqués comme Stripe les attend', () => {
    const s = formEncode({ mode: 'payment', line_items: [{ quantity: 1, price_data: { currency: 'mad', unit_amount: 40000 } }], metadata: { a: 'b c' }, skip: undefined });
    expect(decodeURIComponent(s)).toBe('mode=payment&line_items[0][quantity]=1&line_items[0][price_data][currency]=mad&line_items[0][price_data][unit_amount]=40000&metadata[a]=b c');
  });

  it('commission Coach212 : 0 % par défaut, bornée à 30 %', () => {
    expect(feePercent({})).toBe(0);
    expect(feePercent({ PLATFORM_FEE_PERCENT: '' })).toBe(0);
    expect(feePercent({ PLATFORM_FEE_PERCENT: 'abc' })).toBe(0);
    expect(feePercent({ PLATFORM_FEE_PERCENT: '7,5' })).toBe(7.5);
    expect(feePercent({ PLATFORM_FEE_PERCENT: '80' })).toBe(30);
    expect(feeCents(40000, 0)).toBe(0);
    expect(feeCents(40000, 10)).toBe(4000);
  });

  it('paiement sur Coach212, reversé au coach ; pas de commission envoyée quand elle vaut 0', () => {
    const base = { clientId: 'c1', coachId: 'k1', planName: 'Suivi complet', months: 3, amountCents: 120000, currency: 'MAD', coachName: 'Sara Fit', returnBase: 'https://api.test', destination: 'acct_coach' };
    const p = checkoutParams({ ...base, feeCents: 0 });
    expect(p.payment_intent_data).not.toHaveProperty('application_fee_amount');
    expect(p.payment_intent_data.transfer_data).toEqual({ destination: 'acct_coach' }); // le reste va au coach
    expect(p.line_items[0].price_data).toMatchObject({ currency: 'mad', unit_amount: 120000 });
    expect(p.line_items[0].price_data.product_data.name).toBe('Suivi complet (3 mois)');
    expect(p.metadata).toEqual({ coach212_client: 'c1', coach212_coach: 'k1', coach212_months: '3' });
    expect(p.success_url).toBe('https://api.test/stripe/retour?pour=client&etat=ok');
    expect(checkoutParams({ ...base, feeCents: 6000 }).payment_intent_data.application_fee_amount).toBe(6000);
  });

  it('vérifie la signature du webhook et refuse les rejeux', async () => {
    const body = '{"id":"evt_1"}';
    const t = 1_800_000_000;
    const sig = await signPayload(body, 'whsec_test', t);
    expect(await verifyStripeSignature(body, `t=${t},v1=${sig}`, 'whsec_test', t + 10)).toBe(true);
    expect(await verifyStripeSignature(body, `t=${t},v1=bad,v1=${sig}`, 'whsec_test', t)).toBe(true);
    expect(await verifyStripeSignature(body + ' ', `t=${t},v1=${sig}`, 'whsec_test', t)).toBe(false);
    expect(await verifyStripeSignature(body, `t=${t},v1=${sig}`, 'autre', t)).toBe(false);
    expect(await verifyStripeSignature(body, `t=${t},v1=${sig}`, 'whsec_test', t + 600)).toBe(false);
    expect(await verifyStripeSignature(body, null, 'whsec_test', t)).toBe(false);
    expect(await verifyStripeSignature(body, `v1=${sig}`, 'whsec_test', t)).toBe(false);
  });

  it('état du compte Stripe du coach', () => {
    expect(onlineStatus(null)).toBe('none');
    expect(onlineStatus({ stripe_account_id: 'acct_1' })).toBe('incomplete');
    expect(onlineStatus({ stripe_account_id: 'acct_1', stripe_details_submitted: 1 })).toBe('review');
    expect(onlineStatus({ stripe_account_id: 'acct_1', stripe_details_submitted: 1, stripe_charges_enabled: 1 })).toBe('ready');
    const ready = { stripe_account_id: 'acct_1', stripe_charges_enabled: 1 };
    expect(acceptsCards({ STRIPE_SECRET_KEY: 'sk_test_x' }, ready)).toBe(true);
    expect(acceptsCards({}, ready)).toBe(false);
    expect(acceptsCards({ STRIPE_SECRET_KEY: 'sk_test_x' }, { stripe_account_id: 'acct_1' })).toBe(false);
  });

  it('ne valide le paiement que quand Stripe a encaissé', () => {
    expect(eventAction({ type: 'checkout.session.completed', data: { object: { payment_status: 'paid' } } })).toBe('settle');
    expect(eventAction({ type: 'checkout.session.completed', data: { object: { payment_status: 'unpaid' } } })).toBe('wait');
    expect(eventAction({ type: 'checkout.session.async_payment_succeeded', data: { object: {} } })).toBe('settle');
    expect(eventAction({ type: 'checkout.session.async_payment_failed' })).toBe('failed');
    expect(eventAction({ type: 'checkout.session.expired' })).toBe('expired');
    expect(eventAction({ type: 'account.updated' })).toBe('account');
    expect(eventAction({ type: 'charge.refunded' })).toBe('ignore');
  });

  it('le Maroc ne fait pas partie des pays proposés pour un compte Stripe', () => {
    expect(STRIPE_COUNTRIES.MA).toBeUndefined();
    expect(STRIPE_COUNTRIES.FR).toBe('France');
  });

  it('commission réglée par le propriétaire : lue et bornée', () => {
    expect(parseFeePercent('')).toBeNull();
    expect(parseFeePercent(null)).toBeNull();
    expect(parseFeePercent('-1')).toBeNull();
    expect(parseFeePercent('abc')).toBeNull();
    expect(parseFeePercent('0')).toBe(0);
    expect(parseFeePercent('10,5')).toBe(10.5);
    expect(parseFeePercent(45)).toBe(30);
  });
});
