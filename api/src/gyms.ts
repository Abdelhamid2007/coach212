// Recherche d'une salle de sport par nom et ville, avec ses horaires d'ouverture.
// Source principale : Google Maps (Places API New, Text Search), les horaires affichés sur la fiche Google
// de la salle (`regularOpeningHours`), convertis en semaine `week` (lundi d'abord, minutes [début, fin],
// plage après minuit coupée sur le jour suivant). Clé `GOOGLE_PLACES_KEY` (secret Cloudflare).
// Sans clé, ou si Google ne répond pas : OpenStreetMap via Nominatim (horaires bruts `openingHours`, lus par l'app).
// L'app garde les horaires dans le profil, pour savoir hors ligne si la salle est ouverte.

export interface GymResult {
  id: string; // « google:ChIJ… » ou « node/123 », « way/456 »… (OpenStreetMap)
  source: 'google' | 'osm';
  name: string;
  address: string;
  lat: number;
  lon: number;
  openingHours: string | null;
  phone: string | null;
  website: string | null;
  /** Horaires par jour (index 0 = lundi), plages [début, fin] en minutes ; null si inconnus. */
  week?: number[][][] | null;
  /** Horaires tels qu'affichés par Google (« lundi: 06:00 – 23:00 »…). */
  hoursText?: string[];
}

const UA = 'Coach212/1.0 (app de coaching sportif)';

/** Nom de rue, quartier et ville lisibles depuis l'adresse détaillée de Nominatim. */
function shortAddress(a: any, fallback: string): string {
  if (!a || typeof a !== 'object') return fallback.split(',').slice(1, 4).join(',').trim();
  const street = [a.house_number, a.road].filter(Boolean).join(' ');
  const area = a.suburb || a.neighbourhood || a.quarter || a.city_district || '';
  const city = a.city || a.town || a.village || a.municipality || '';
  return [street, area, city].filter(Boolean).join(', ');
}

export function toGymResults(json: unknown): GymResult[] {
  if (!Array.isArray(json)) return [];
  const out: GymResult[] = [];
  const seen = new Set<string>();
  for (const r of json as any[]) {
    if (!r || typeof r !== 'object') continue;
    const id = `${r.osm_type ?? ''}/${r.osm_id ?? ''}`;
    if (seen.has(id)) continue;
    seen.add(id);
    const tags = r.extratags ?? {};
    const name = String(r.name || r.namedetails?.name || String(r.display_name ?? '').split(',')[0] || '').trim();
    if (!name) continue;
    out.push({
      id,
      source: 'osm',
      name: name.slice(0, 120),
      address: shortAddress(r.address, String(r.display_name ?? '')).slice(0, 200),
      lat: Number(r.lat) || 0,
      lon: Number(r.lon) || 0,
      openingHours: typeof tags.opening_hours === 'string' ? tags.opening_hours.slice(0, 500) : null,
      phone: typeof (tags.phone ?? tags['contact:phone']) === 'string' ? String(tags.phone ?? tags['contact:phone']).slice(0, 40) : null,
      website: typeof (tags.website ?? tags['contact:website']) === 'string' ? String(tags.website ?? tags['contact:website']).slice(0, 200) : null,
    });
  }
  // Les salles dont on connaît les horaires d'abord.
  return out.sort((a, b) => Number(b.openingHours != null) - Number(a.openingHours != null));
}

// ---------------- Google Maps (Places API New) ----------------

/**
 * Périodes Google (`day` 0 = dimanche, `close` absent = ouvert 24 h/24) → semaine lundi d'abord,
 * plages [début, fin] en minutes, coupées à minuit.
 */
export function googleWeek(hours: any): number[][][] | null {
  const periods: any[] = Array.isArray(hours?.periods) ? hours.periods : [];
  if (!periods.length) return null;
  const week: number[][][] = [[], [], [], [], [], [], []];
  const idx = (gDay: number) => (gDay + 6) % 7; // 0 = dimanche → 6
  for (const p of periods) {
    const o = p?.open;
    if (!o || typeof o.day !== 'number') continue;
    if (!p.close) {
      // Ouvert en continu.
      return week.map(() => [[0, 1440]]);
    }
    const c = p.close;
    const start = (o.hour ?? 0) * 60 + (o.minute ?? 0);
    let end = (c.hour ?? 0) * 60 + (c.minute ?? 0);
    let days = ((c.day ?? o.day) - o.day + 7) % 7;
    if (days === 0 && end <= start) days = 7; // fermé une semaine plus tard (rare)
    end += days * 1440;
    for (let d = 0, a = start; a < end; d++) {
      const dayEnd = (d + 1) * 1440;
      const b = Math.min(end, dayEnd);
      week[idx((o.day + d) % 7)].push([a - d * 1440, b - d * 1440]);
      a = b;
      if (d > 7) break;
    }
  }
  for (const d of week) d.sort((x, y) => x[0] - y[0]);
  return week.some((d) => d.length) ? week : null;
}

export function toGoogleResults(json: any): GymResult[] {
  const places: any[] = Array.isArray(json?.places) ? json.places : [];
  const out: GymResult[] = [];
  for (const p of places) {
    const name = String(p?.displayName?.text ?? '').trim();
    if (!name || !p.id) continue;
    out.push({
      id: `google:${p.id}`,
      source: 'google',
      name: name.slice(0, 120),
      address: String(p.shortFormattedAddress ?? p.formattedAddress ?? '').slice(0, 200),
      lat: Number(p.location?.latitude) || 0,
      lon: Number(p.location?.longitude) || 0,
      openingHours: null,
      phone: typeof p.nationalPhoneNumber === 'string' ? p.nationalPhoneNumber.slice(0, 40) : null,
      website: typeof p.websiteUri === 'string' ? p.websiteUri.slice(0, 200) : null,
      week: googleWeek(p.regularOpeningHours),
      hoursText: Array.isArray(p.regularOpeningHours?.weekdayDescriptions)
        ? p.regularOpeningHours.weekdayDescriptions.slice(0, 7).map((x: unknown) => String(x).slice(0, 120))
        : undefined,
    });
  }
  return out;
}

const GOOGLE_FIELDS = ['id', 'displayName', 'formattedAddress', 'shortFormattedAddress', 'location', 'regularOpeningHours', 'nationalPhoneNumber', 'websiteUri'];

async function googleSearch(q: string, key: string, fetcher: typeof fetch): Promise<GymResult[]> {
  const res = await fetcher('https://places.googleapis.com/v1/places:searchText', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': key,
      'X-Goog-FieldMask': GOOGLE_FIELDS.map((f) => `places.${f}`).join(','),
    },
    body: JSON.stringify({ textQuery: q, languageCode: 'fr', regionCode: 'MA', pageSize: 8 }),
  });
  if (!res.ok) throw new Error(`google ${res.status}`);
  return toGoogleResults(await res.json());
}

/** Horaires à jour d'une salle Google déjà choisie (id « google:… »), pour les rafraîchir de temps en temps. */
export async function googleGymDetails(id: string, key: string, fetcher: typeof fetch = fetch): Promise<GymResult | null> {
  const placeId = id.replace(/^google:/, '');
  if (!/^[A-Za-z0-9_-]{10,300}$/.test(placeId)) return null;
  const res = await fetcher(`https://places.googleapis.com/v1/places/${placeId}?languageCode=fr`, {
    headers: { 'X-Goog-Api-Key': key, 'X-Goog-FieldMask': GOOGLE_FIELDS.join(',') },
  });
  if (!res.ok) throw new Error(`google ${res.status}`);
  return toGoogleResults({ places: [await res.json()] })[0] ?? null;
}

// ---------------- OpenStreetMap (repli) ----------------

async function nominatim(q: string, fetcher: typeof fetch): Promise<GymResult[]> {
  const url = new URL('https://nominatim.openstreetmap.org/search');
  url.search = new URLSearchParams({
    q, format: 'jsonv2', extratags: '1', addressdetails: '1', namedetails: '1', limit: '10', 'accept-language': 'fr',
  }).toString();
  const res = await fetcher(url.toString(), { headers: { 'User-Agent': UA, Accept: 'application/json' } });
  if (!res.ok) throw new Error(`nominatim ${res.status}`);
  return toGymResults(await res.json());
}

/** Cherche « nom, ville » sur Google Maps (si [googleKey]), sinon sur OpenStreetMap (puis le nom seul si rien). */
export async function searchGyms(query: string, city: string, fetcher: typeof fetch = fetch, googleKey?: string): Promise<GymResult[]> {
  const q = query.trim().slice(0, 120);
  const c = city.trim().slice(0, 60);
  if (!q) return [];
  const withCity = c && !q.toLowerCase().includes(c.toLowerCase()) ? `${q}, ${c}` : q;
  if (googleKey) {
    try {
      const g = await googleSearch(withCity, googleKey, fetcher);
      if (g.length) return g;
    } catch (e) {
      console.log(`Recherche Google de salle impossible : ${e}`);
    }
  }
  const first = await nominatim(withCity, fetcher);
  if (first.length || withCity === q) return first;
  return nominatim(q, fetcher);
}
