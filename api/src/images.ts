// Recherche de photos libres de droits pour illustrer les plats.
// Wikimedia Commons (sans clé) + Pexels (si PEXELS_KEY est défini).

export interface ImageResult {
  url: string;
  thumb: string;
  source: string;
  credit: string;
}

async function wikimedia(q: string): Promise<ImageResult[]> {
  const api = new URL('https://commons.wikimedia.org/w/api.php');
  api.search = new URLSearchParams({
    action: 'query', format: 'json', generator: 'search', gsrsearch: `${q} filetype:bitmap`,
    gsrnamespace: '6', gsrlimit: '12', prop: 'imageinfo', iiprop: 'url|extmetadata', iiurlwidth: '480', origin: '*',
  }).toString();
  const res = await fetch(api, { headers: { 'User-Agent': 'Coach212/1.0 (app de coaching)' } });
  if (!res.ok) return [];
  const json: any = await res.json();
  const pages = Object.values(json?.query?.pages ?? {}) as any[];
  return pages
    .map((p) => p.imageinfo?.[0])
    .filter((i) => i && i.thumburl)
    .map((i) => ({
      url: i.thumburl,
      thumb: i.thumburl,
      source: 'Wikimedia Commons',
      credit: String(i.extmetadata?.Artist?.value ?? '').replace(/<[^>]+>/g, '').slice(0, 120),
    }));
}

async function pexels(q: string, key: string): Promise<ImageResult[]> {
  const res = await fetch(`https://api.pexels.com/v1/search?per_page=12&query=${encodeURIComponent(q)}`, { headers: { Authorization: key } });
  if (!res.ok) return [];
  const json: any = await res.json();
  return (json.photos ?? []).map((p: any) => ({ url: p.src.large, thumb: p.src.medium, source: 'Pexels', credit: p.photographer }));
}

export async function searchImages(q: string, pexelsKey?: string): Promise<ImageResult[]> {
  const jobs: Promise<ImageResult[]>[] = [wikimedia(q).catch(() => [])];
  if (pexelsKey) jobs.push(pexels(q, pexelsKey).catch(() => []));
  return (await Promise.all(jobs)).flat();
}
