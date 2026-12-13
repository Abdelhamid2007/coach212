import { describe, expect, it } from 'vitest';
import { googleWeek, searchGyms, toGoogleResults, toGymResults } from '../src/gyms';

const sample = [
  {
    osm_type: 'node', osm_id: 1, lat: '33.58', lon: '-7.63', name: 'City Club Maarif', display_name: 'City Club Maarif, Rue X, Maarif, Casablanca',
    address: { road: 'Rue X', suburb: 'Maarif', city: 'Casablanca' },
    extratags: { opening_hours: 'Mo-Fr 06:00-23:00; Sa,Su 08:00-20:00', phone: '+212 5 22 00 00 00' },
  },
  { osm_type: 'way', osm_id: 2, lat: '33.5', lon: '-7.6', name: 'Gym Sans Horaires', display_name: 'Gym Sans Horaires, Casablanca', extratags: {} },
  { osm_type: 'node', osm_id: 1, name: 'Doublon' },
];

describe('salle de sport', () => {
  it('lit nom, adresse et horaires, horaires connus en premier, sans doublon', () => {
    const r = toGymResults([sample[1], sample[0], sample[2]]);
    expect(r.map((g) => g.id)).toEqual(['node/1', 'way/2']);
    expect(r[0]).toMatchObject({ name: 'City Club Maarif', address: 'Rue X, Maarif, Casablanca', openingHours: 'Mo-Fr 06:00-23:00; Sa,Su 08:00-20:00', lat: 33.58 });
    expect(r[1].openingHours).toBeNull();
    expect(toGymResults({})).toEqual([]);
  });

  it('cherche avec la ville, puis sans si rien', async () => {
    const urls: string[] = [];
    const fake = (async (u: string) => {
      urls.push(u);
      return new Response(JSON.stringify(urls.length === 1 ? [] : sample), { status: 200 });
    }) as unknown as typeof fetch;
    const r = await searchGyms('City Club', 'Casablanca', fake);
    expect(new URL(urls[0]).searchParams.get('q')).toBe('City Club, Casablanca');
    expect(new URL(urls[1]).searchParams.get('q')).toBe('City Club');
    expect(new URL(urls[0]).searchParams.get('extratags')).toBe('1');
    expect(r).toHaveLength(2);
  });
});

describe('salle de sport : Google Maps', () => {
  const place = {
    id: 'ChIJabcdefghijk', displayName: { text: 'Fitness Park Maarif' }, shortFormattedAddress: 'Bd Zerktouni, Casablanca',
    location: { latitude: 33.58, longitude: -7.63 },
    regularOpeningHours: {
      periods: [
        // lundi 06:00 – mardi 01:00 (passe minuit), samedi 08:00-20:00 ; dimanche fermé
        { open: { day: 1, hour: 6, minute: 0 }, close: { day: 2, hour: 1, minute: 0 } },
        { open: { day: 6, hour: 8, minute: 0 }, close: { day: 6, hour: 20, minute: 0 } },
      ],
      weekdayDescriptions: ['lundi: 06:00 – 01:00'],
    },
  };

  it('convertit les périodes Google en semaine lundi d\'abord, coupée à minuit', () => {
    const w = googleWeek(place.regularOpeningHours)!;
    expect(w[0]).toEqual([[360, 1440]]);
    expect(w[1]).toEqual([[0, 60]]);
    expect(w[5]).toEqual([[480, 1200]]);
    expect(w[6]).toEqual([]);
    expect(googleWeek({ periods: [{ open: { day: 0, hour: 0, minute: 0 } }] })).toEqual(Array(7).fill([[0, 1440]]));
    expect(googleWeek({})).toBeNull();
  });

  it('cherche d\'abord sur Google avec la clé, horaires de la fiche', async () => {
    const calls: { url: string; init: any }[] = [];
    const fake = (async (u: string, init: any) => {
      calls.push({ url: u, init });
      return new Response(JSON.stringify({ places: [place] }), { status: 200 });
    }) as unknown as typeof fetch;
    const r = await searchGyms('Fitness Park', 'Casablanca', fake, 'CLE');
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toContain('places:searchText');
    expect(calls[0].init.headers['X-Goog-Api-Key']).toBe('CLE');
    expect(calls[0].init.headers['X-Goog-FieldMask']).toContain('places.regularOpeningHours');
    expect(JSON.parse(calls[0].init.body).textQuery).toBe('Fitness Park, Casablanca');
    expect(r[0]).toMatchObject({ id: 'google:ChIJabcdefghijk', source: 'google', name: 'Fitness Park Maarif', address: 'Bd Zerktouni, Casablanca' });
    expect(r[0].week![0]).toEqual([[360, 1440]]);
    expect(toGoogleResults({})).toEqual([]);
  });

  it('repli sur OpenStreetMap si Google échoue', async () => {
    const fake = (async (u: string) =>
      u.includes('googleapis') ? new Response('{}', { status: 403 }) : new Response(JSON.stringify(sample), { status: 200 })) as unknown as typeof fetch;
    const r = await searchGyms('City Club', 'Casablanca', fake, 'CLE');
    expect(r[0].source).toBe('osm');
  });
});
