import { describe, expect, it } from 'vitest';
import { parseSplit, storedSplit, TRAINING_SPLITS } from '../src/training';

describe("système d'entraînement", () => {
  it('accepte les 5 systèmes', () => {
    for (const s of TRAINING_SPLITS) expect(parseSplit(s)).toBe(s);
    expect(TRAINING_SPLITS).toEqual(['auto', 'pplArms', 'ppl', 'upperLower', 'broSplit']);
  });

  it('refuse une valeur inconnue', () => {
    expect(parseSplit('fullBody')).toBeNull();
    expect(parseSplit('')).toBeNull();
    expect(parseSplit(3)).toBeNull();
    expect(parseSplit(undefined)).toBeNull();
  });

  it('valeur en base inconnue = automatique', () => {
    expect(storedSplit(null)).toBe('auto');
    expect(storedSplit('ancien')).toBe('auto');
    expect(storedSplit('ppl')).toBe('ppl');
  });
});
