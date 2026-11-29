import { describe, expect, it } from 'vitest';
import { hashPassword, verifyPassword, signJwt, verifyJwt, randomCode } from '../src/crypto';

describe('crypto', () => {
  it('hache et vérifie un mot de passe', async () => {
    const h = await hashPassword('motdepasse123');
    expect(await verifyPassword('motdepasse123', h)).toBe(true);
    expect(await verifyPassword('mauvais', h)).toBe(false);
  });
  it('signe et vérifie un JWT', async () => {
    const t = await signJwt({ sub: 'u1', role: 'client', coach: 'c1' }, 's3cret');
    expect((await verifyJwt(t, 's3cret'))?.sub).toBe('u1');
    expect(await verifyJwt(t, 'autre')).toBeNull();
    expect(await verifyJwt(t.slice(0, -2) + 'xx', 's3cret')).toBeNull();
  });
  it('refuse un JWT expiré', async () => {
    const t = await signJwt({ sub: 'u1', role: 'coach' }, 's', -10);
    expect(await verifyJwt(t, 's')).toBeNull();
  });
  it('génère des codes d’invitation', () => {
    expect(randomCode()).toMatch(/^[A-Z2-9]{8}$/);
  });
});
