import { describe, expect, it } from 'vitest';
import { access, addDays, canGrow, cleanBrandName, monthlyRevenue, normalizeColor, subscriptionJson, type CoachRow } from '../src/coaches';

const row = (o: Partial<CoachRow>): CoachRow => ({
  user_id: 'c1', brand_name: null, accent_color: null, logo_key: null, plan: 'essai', status: 'essai', trial_ends_at: null, paid_until: null, ...o,
});

describe('abonnement coach', () => {
  it('essai en cours puis terminé', () => {
    const r = row({ trial_ends_at: '2026-12-14' });
    expect(access(r, '2026-12-14')).toBe('essai');
    expect(access(r, '2026-12-15')).toBe('essai_termine');
    expect(canGrow(access(r, '2026-12-15'))).toBe(false);
  });

  it('actif sans limite, actif expiré, suspendu', () => {
    expect(access(row({ status: 'actif', plan: 'fondateur' }), '2030-01-01')).toBe('actif');
    expect(access(row({ status: 'actif', plan: 'solo', paid_until: '2026-12-31' }), '2027-01-01')).toBe('expire');
    expect(access(row({ status: 'suspendu', paid_until: '2099-01-01' }), '2026-12-01')).toBe('suspendu');
  });

  it('résumé avec jours restants', () => {
    const s = subscriptionJson(row({ trial_ends_at: addDays('2026-11-30', 14) }), '2026-11-30');
    expect(s).toMatchObject({ access: 'essai', canInvite: true, daysLeft: 14, trialEndsAt: '2026-12-14' });
  });

  it('revenu mensuel : seulement les abonnements payants actifs', () => {
    const rows = [
      row({ status: 'actif', plan: 'solo' }),
      row({ status: 'actif', plan: 'pro', paid_until: '2027-01-01' }),
      row({ status: 'actif', plan: 'pro', paid_until: '2026-01-01' }),
      row({ status: 'suspendu', plan: 'pro' }),
      row({ status: 'actif', plan: 'fondateur' }),
      row({ status: 'essai', plan: 'essai' }),
    ];
    expect(monthlyRevenue(rows, '2026-11-30')).toBe(299 + 599);
  });
});

describe('marque coach', () => {
  it('couleur #RRGGBB', () => {
    expect(normalizeColor('#1fe27a')).toBe('#1FE27A');
    expect(normalizeColor('FF8A3D')).toBe('#FF8A3D');
    expect(normalizeColor('rouge')).toBeNull();
    expect(normalizeColor('#FFF')).toBeNull();
  });

  it('nom nettoyé', () => {
    expect(cleanBrandName('  Fit   by  Sara ')).toBe('Fit by Sara');
    expect(cleanBrandName('   ')).toBeNull();
    expect(cleanBrandName('x'.repeat(100))?.length).toBe(60);
  });
});
