import { describe, expect, it } from 'vitest';
import {
  addMonths, allowedWhileSuspended, formatMoney, nextPeriod, reminderFor, reminderMessage, subscriptionState, todayMorocco,
} from '../src/billing';

const sub = (paid_until: string, status: 'active' | 'suspended' = 'active') => ({ status, paid_until });
const rules = { graceDays: 3, autoSuspend: true, remindersEnabled: true };

describe('abonnements', () => {
  it('ajoute des mois en gardant la fin de mois', () => {
    expect(addMonths('2026-01-15', 1)).toBe('2026-02-15');
    expect(addMonths('2026-01-31', 1)).toBe('2026-02-28');
    expect(addMonths('2026-11-30', 3)).toBe('2027-02-28');
    expect(addMonths('2026-12-01', 12)).toBe('2027-12-01');
  });

  it("calcule l'état selon l'échéance et la tolérance", () => {
    expect(subscriptionState(null, '2026-12-01').state).toBe('none');
    expect(subscriptionState(sub('2026-12-20'), '2026-12-01')).toMatchObject({ state: 'active', suspended: false });
    expect(subscriptionState(sub('2026-12-03'), '2026-12-01')).toMatchObject({ state: 'due_soon', daysLeft: 2 });
    expect(subscriptionState(sub('2026-12-01'), '2026-12-01').state).toBe('due_soon');
    expect(subscriptionState(sub('2026-11-30'), '2026-12-01', rules)).toMatchObject({ state: 'grace', suspended: false });
    expect(subscriptionState(sub('2026-11-28'), '2026-12-01', rules)).toMatchObject({ state: 'grace', suspended: false });
    expect(subscriptionState(sub('2026-11-27'), '2026-12-01', rules)).toMatchObject({ state: 'overdue', suspended: true });
    expect(subscriptionState(sub('2026-11-26'), '2026-12-01', { ...rules, autoSuspend: false })).toMatchObject({ state: 'overdue', suspended: false });
    expect(subscriptionState(sub('2027-01-01', 'suspended'), '2026-12-01')).toMatchObject({ state: 'suspended', suspended: true });
  });

  it('prolonge sans trou, ou repart du jour si l’accès était coupé', () => {
    expect(nextPeriod(sub('2026-12-14'), 1, '2026-12-10', rules)).toEqual({ start: '2026-12-15', end: '2027-01-14' });
    // En retard mais dans la tolérance : la période suit la précédente.
    expect(nextPeriod(sub('2026-11-29'), 1, '2026-12-01', rules)).toEqual({ start: '2026-11-30', end: '2026-12-29' });
    // Accès coupé : le client ne paie pas les jours sans accès.
    expect(nextPeriod(sub('2026-11-01'), 3, '2026-12-01', rules)).toEqual({ start: '2026-12-01', end: '2027-02-28' });
  });

  it('envoie chaque relance une seule fois par échéance', () => {
    expect(reminderFor(sub('2026-12-20'), '2026-12-01', rules)).toBeNull();
    const soon = reminderFor(sub('2026-12-03'), '2026-12-01', rules);
    expect(soon).toEqual({ stage: 'soon', key: '2026-12-03:soon' });
    expect(reminderFor({ ...sub('2026-12-03'), reminder_key: '2026-12-03:soon' }, '2026-12-02', rules)).toBeNull();
    expect(reminderFor({ ...sub('2026-12-03'), reminder_key: '2026-12-03:soon' }, '2026-12-04', rules)?.stage).toBe('due');
    expect(reminderFor(sub('2026-11-20'), '2026-12-01', rules)?.stage).toBe('cut');
    expect(reminderFor(sub('2026-11-20'), '2026-12-01', { ...rules, autoSuspend: false })?.stage).toBe('late');
    expect(reminderFor(sub('2026-12-03'), '2026-12-01', { ...rules, remindersEnabled: false })).toBeNull();
    expect(reminderFor(sub('2026-11-20', 'suspended'), '2026-12-01', rules)).toBeNull();
  });

  it('rédige la relance avec le montant et les instructions du coach', () => {
    const m = reminderMessage('due', { plan_name: 'Suivi complet', price_cents: 120000, currency: 'MAD', paid_until: '2026-12-03' }, 'RIB 0123', 3);
    expect(m).toContain('1 200 DH');
    expect(m).toContain('3 décembre');
    expect(m).toContain('7 décembre');
    expect(m).toContain('RIB 0123');
    expect(formatMoney(39950)).toBe('399,50 DH');
  });

  it('laisse la messagerie et le compte à un client suspendu', () => {
    expect(allowedWhileSuspended('GET', '/me')).toBe(true);
    expect(allowedWhileSuspended('GET', '/me/subscription')).toBe(true);
    expect(allowedWhileSuspended('POST', '/me/subscription/declare')).toBe(true);
    expect(allowedWhileSuspended('POST', '/messages/coach1')).toBe(true);
    expect(allowedWhileSuspended('GET', '/users/u1/profile')).toBe(false);
    expect(allowedWhileSuspended('GET', '/dishes')).toBe(false);
  });

  it('prend la date du Maroc (UTC+1)', () => {
    expect(todayMorocco(Date.parse('2026-12-01T23:30:00Z'))).toBe('2026-12-02');
    expect(todayMorocco(Date.parse('2026-12-01T22:30:00Z'))).toBe('2026-12-01');
  });
});
