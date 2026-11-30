import { describe, expect, it } from 'vitest';
import { addMonths, extendPaidUntil } from '../src/coaches';
import { parsePrice, planPrices, planProviders, priceOf } from '../src/platform';
import { stripeMode } from '../src/stripe';

const KEY = { CMI_ENCRYPTION_KEY: 'x'.repeat(32) };
const cmiLive = { cmi_client_id: '600001', cmi_store_key_enc: 'v1.a.b', cmi_mode: 'live' };
const cmiTest = { ...cmiLive, cmi_mode: 'test' };

describe('abonnement Coach212 payé par carte', () => {
  it('ajoute des mois sans déborder en fin de mois', () => {
    expect(addMonths('2026-01-31', 1)).toBe('2026-02-28');
    expect(addMonths('2026-11-30', 12)).toBe('2027-11-30');
    expect(addMonths('2026-12-15', 1)).toBe('2027-01-15');
  });

  it('prolonge à partir de l\'échéance si elle court encore, sinon d\'aujourd\'hui', () => {
    expect(extendPaidUntil({ status: 'actif', paid_until: '2026-12-20' }, 1, '2026-11-30')).toBe('2027-01-20');
    expect(extendPaidUntil({ status: 'actif', paid_until: '2026-10-01' }, 1, '2026-11-30')).toBe('2026-12-30');
    expect(extendPaidUntil({ status: 'essai', paid_until: null }, 12, '2026-11-30')).toBe('2027-11-30');
    expect(extendPaidUntil({ status: 'suspendu', paid_until: '2027-05-01' }, 1, '2026-11-30')).toBe('2026-12-30');
  });

  it('prix réglés par le propriétaire, sinon prix par défaut', () => {
    expect(priceOf({}, 'solo')).toBe(299);
    expect(priceOf({ price_pro: '450' }, 'pro')).toBe(450);
    expect(planPrices({ price_solo: '199' })).toMatchObject({ solo: 199, pro: 599, fondateur: 0 });
    expect(parsePrice('249,5')).toBe(249.5);
    expect(parsePrice('5')).toBeNull();
    expect(parsePrice('abc')).toBeNull();
  });

  it('carte proposée aux coachs seulement en production ; en test, seul le propriétaire peut essayer', () => {
    const live = { ...KEY, STRIPE_SECRET_KEY: 'sk_live_123' };
    const test = { ...KEY, STRIPE_SECRET_KEY: 'sk_test_123' };
    const cmi = (row: Record<string, string>) => Object.fromEntries(Object.entries(row).map(([k, v]) => [k, v]));
    expect(planProviders(live, cmi(cmiLive), false)).toMatchObject({ stripe: true, cmi: true, testOnly: false });
    expect(planProviders(test, cmi(cmiTest), false)).toMatchObject({ stripe: false, cmi: false });
    expect(planProviders(test, cmi(cmiTest), true)).toMatchObject({ stripe: true, cmi: true, testOnly: true });
    expect(planProviders({}, {}, true)).toMatchObject({ stripe: false, cmi: false });
    expect(planProviders({ STRIPE_SECRET_KEY: 'sk_live_1' }, cmi(cmiLive), false)).toMatchObject({ stripe: true, cmi: false });
  });

  it('mode de la clé Stripe', () => {
    expect(stripeMode({ STRIPE_SECRET_KEY: 'sk_test_abc' })).toBe('test');
    expect(stripeMode({ STRIPE_SECRET_KEY: 'rk_live_abc' })).toBe('live');
    expect(stripeMode({})).toBeNull();
  });
});
