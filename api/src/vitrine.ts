// Page de vente publique d'un coach (vitrine) et questionnaire d'entrée.
// Tout est rendu côté Worker en HTML simple : la page s'ouvre vite, sans l'app,
// et WhatsApp affiche un aperçu du lien (balises Open Graph).

import { FAVICON } from './brand';

export const SLUG_RE = /^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$/;
export const RESERVED_SLUGS = new Set(['admin', 'api', 'coach', 'coach212', 'demande', 'p', 'apercu']);

export const GOALS = [
  'Perte de gras',
  'Prise de muscle',
  'Recomposition corporelle',
  'Maintien',
  'Force et performance',
  'Endurance (course, cardio)',
  'Santé et bien-être',
  'Sèche / préparation compétition',
  'Reprise (grossesse, blessure, arrêt)',
  'Prise de poids saine',
];
export const LEVELS = ['Débutant', 'Intermédiaire', 'Avancé'];
export const PLACES = ['En salle', 'À la maison', 'Les deux'];

export type Offer = { name: string; price: number | null; period: string; description: string; features: string[]; highlight: boolean };
export type Testimonial = { name: string; text: string; result: string };
export type PageData = {
  headline: string;
  subtitle: string;
  bio: string;
  city: string;
  instagram: string;
  offers: Offer[];
  testimonials: Testimonial[];
  questions: string[];
};

const str = (v: unknown, max: number) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const list = <T>(v: unknown, max: number, map: (x: any) => T | null): T[] =>
  Array.isArray(v) ? v.slice(0, max).map(map).filter((x): x is T => x !== null) : [];

/** Nettoie la page envoyée par le coach (longueurs bornées, champs connus seulement). */
export function cleanPage(b: any): PageData {
  return {
    headline: str(b?.headline, 120),
    subtitle: str(b?.subtitle, 240),
    bio: str(b?.bio, 2000),
    city: str(b?.city, 60),
    instagram: str(b?.instagram, 60).replace(/^@/, ''),
    offers: list(b?.offers, 4, (o) => {
      const name = str(o?.name, 60);
      if (!name) return null;
      const p = Number(o?.price);
      return {
        name,
        price: Number.isFinite(p) && p >= 0 && p < 1_000_000 && o?.price !== '' && o?.price !== null ? Math.round(p) : null,
        period: str(o?.period, 30),
        description: str(o?.description, 300),
        features: list(o?.features, 8, (f) => str(f, 100) || null),
        highlight: o?.highlight === true,
      };
    }),
    testimonials: list(b?.testimonials, 8, (t) => {
      const text = str(t?.text, 600);
      return text ? { name: str(t?.name, 60), text, result: str(t?.result, 80) } : null;
    }),
    questions: list(b?.questions, 5, (q) => str(q, 160) || null),
  };
}

/** Propose une adresse de page à partir du nom du coach : « Yassine El Amrani » -> « yassine-el-amrani ». */
export function slugify(name: string): string {
  const s = name
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40)
    .replace(/-+$/g, '');
  return s.length >= 3 ? s : `coach-${s || 'page'}`.slice(0, 40);
}

export function validSlug(s: string) {
  return SLUG_RE.test(s) && !RESERVED_SLUGS.has(s) && !s.includes('--');
}

export type Lead = {
  name: string;
  phone: string;
  email: string;
  data: {
    age: number | null;
    sex: string;
    weight: number | null;
    height: number | null;
    goal: string;
    level: string;
    place: string;
    sessions: number | null;
    health: string;
    offer: string;
    message: string;
    answers: { question: string; answer: string }[];
  };
};

/** Numéro WhatsApp au format +212… (06… et 00212… acceptés). */
export function normalizePhone(input: string): string | null {
  let d = String(input || '').replace(/[^\d]/g, '');
  if (d.startsWith('00')) d = d.slice(2);
  if (d.startsWith('0') && d.length === 10) d = `212${d.slice(1)}`;
  return d.length >= 9 && d.length <= 15 ? `+${d}` : null;
}

function num(v: unknown, min: number, max: number): number | null {
  const n = Number(String(v ?? '').replace(',', '.'));
  return String(v ?? '').trim() !== '' && Number.isFinite(n) && n >= min && n <= max ? Math.round(n * 10) / 10 : null;
}

/** Vérifie le questionnaire d'entrée. Renvoie la demande ou un message d'erreur. */
export function parseLead(f: Record<string, string>, page: PageData): Lead | string {
  const name = str(f.name, 100);
  if (name.length < 2) return 'Indique ton prénom et ton nom.';
  const phone = normalizePhone(f.phone);
  if (!phone) return 'Indique un numéro WhatsApp valide (ex. 06 12 34 56 78).';
  const email = str(f.email, 200).toLowerCase();
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return 'Adresse email invalide.';
  if (f.consent !== 'oui') return 'Merci d\'accepter que le coach utilise ces informations pour te répondre.';
  const pick = (v: string, allowed: string[]) => (allowed.includes(v) ? v : '');
  const offers = page.offers.map((o) => o.name);
  return {
    name,
    phone,
    email,
    data: {
      age: num(f.age, 12, 99),
      sex: pick(f.sex, ['Homme', 'Femme']),
      weight: num(f.weight, 30, 300),
      height: num(f.height, 120, 230),
      goal: pick(f.goal, GOALS),
      level: pick(f.level, LEVELS),
      place: pick(f.place, PLACES),
      sessions: num(f.sessions, 1, 7),
      health: str(f.health, 1000),
      offer: pick(f.offer, offers),
      message: str(f.message, 1500),
      answers: page.questions.map((q, i) => ({ question: q, answer: str(f[`q${i}`], 1000) })).filter((a) => a.answer),
    },
  };
}

// ---------- Rendu HTML ----------
export function esc(s: unknown): string {
  return String(s ?? '').replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch]!);
}

const nl2br = (s: string) => esc(s).replace(/\n/g, '<br>');

function initials(name: string) {
  return esc(name.split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0]!.toUpperCase()).join(''));
}

const STYLE = `
:root{--navy:#0A0A0A;--deep:#050505;--accent:#D4FF00;--accent-text:#4D5E00;--orange:#FFB547;--bg:#F3F1EC;--card:#fff;--text:#0A0A0A;--muted:#6B6459;--line:#E6E1D6}
@media (prefers-color-scheme:dark){:root{--accent-text:#D4FF00;--bg:#050505;--card:#151515;--text:#F4F1EC;--muted:#A9A498;--line:#262626}}
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%}
body{margin:0;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:var(--bg);color:var(--text);line-height:1.5}
a{color:inherit}.wrap{max-width:960px;margin:0 auto;padding:0 16px}
.hero{background:linear-gradient(135deg,var(--deep),var(--navy) 60%,#1E1E1E);color:#fff;padding:40px 0 56px}
.hero .wrap{display:flex;gap:28px;align-items:center;flex-wrap:wrap}
.avatar{width:112px;height:112px;border-radius:50%;object-fit:cover;border:3px solid var(--accent);flex:none;background:#1E1E1E;display:flex;align-items:center;justify-content:center;font-size:40px;font-weight:800;color:var(--accent)}
.hero h1{font-size:clamp(28px,5vw,44px);line-height:1.1;margin:6px 0 10px}
.hero p{margin:0;color:#D6D2CB;font-size:18px;max-width:620px}
.tag{display:inline-block;font-size:13px;font-weight:700;color:var(--accent);letter-spacing:.04em;text-transform:uppercase}
.btn{display:inline-block;background:var(--accent);color:#0A0A0A;font-weight:800;text-decoration:none;border:0;border-radius:999px;padding:14px 26px;font-size:17px;cursor:pointer;margin-top:20px}
.btn:hover{filter:brightness(1.05)}
section{padding:36px 0}section h2{font-size:26px;margin:0 0 16px}
.card{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:20px}
.grid{display:grid;gap:14px;grid-template-columns:repeat(auto-fit,minmax(240px,1fr))}
.offer{display:flex;flex-direction:column}.offer.hl{border:2px solid var(--accent)}
.offer h3{margin:0 0 4px;font-size:20px}.price{font-size:30px;font-weight:800}.price small{font-size:15px;color:var(--muted);font-weight:600}
.offer ul{padding-left:20px;margin:10px 0 0}.offer li{margin:4px 0}
.pick{margin-top:auto;align-self:flex-start;padding:10px 22px;font-size:15px}.offer>:nth-last-child(2){margin-bottom:16px}
.badge{align-self:flex-start;background:var(--accent);color:#0A0A0A;font-size:12px;font-weight:800;border-radius:99px;padding:3px 10px;margin-bottom:8px}
.muted{color:var(--muted)}
blockquote{margin:0;font-style:italic}.who{margin-top:10px;font-weight:700}.res{color:var(--accent-text);font-weight:800}
form .row{display:grid;gap:12px;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));margin-bottom:12px}
label{display:block;font-weight:600;font-size:14px;margin-bottom:12px}
input,select,textarea{width:100%;margin-top:6px;font:inherit;color:var(--text);background:var(--bg);border:1px solid var(--line);border-radius:14px;padding:12px}
textarea{min-height:90px;resize:vertical}
.check{display:flex;gap:10px;align-items:flex-start;font-weight:500}.check input{width:auto;margin-top:4px}
.hp{position:absolute;left:-9999px;width:1px;height:1px;overflow:hidden}
footer{padding:28px 0 40px;text-align:center;font-size:13px;color:var(--muted)}
.notice{max-width:560px;margin:60px auto;text-align:center}
.notice .icon{font-size:56px}
`;

function shell(title: string, body: string, meta = '') {
  return `<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)}</title><link rel="icon" href="${FAVICON}">${meta}<style>${STYLE}</style></head><body>${body}
<footer>Propulsé par <img src="${FAVICON}" alt="" width="16" height="16" style="vertical-align:-3px"> <strong>Coach212</strong></footer></body></html>`;
}

export function renderNotice(title: string, text: string, back?: string) {
  return shell(title, `<div class="wrap notice card"><div class="icon">${title.startsWith('Merci') ? '✅' : 'ℹ️'}</div><h1>${esc(title)}</h1><p class="muted">${nl2br(text)}</p>${back ? `<a class="btn" href="${esc(back)}" onclick="history.back();return false">Retour</a>` : ''}</div>`);
}

function options(values: string[], placeholder: string) {
  return `<option value="">${esc(placeholder)}</option>${values.map((v) => `<option>${esc(v)}</option>`).join('')}`;
}

export function renderPage(p: { coachName: string; avatarUrl: string | null; slug: string; page: PageData; pageUrl: string; actionUrl: string; preview: boolean }) {
  const { page, coachName } = p;
  const headline = page.headline || `Coaching sport et nutrition avec ${coachName}`;
  const desc = page.subtitle || page.bio.slice(0, 160) || `Rejoins ${coachName} sur Coach212.`;
  const meta = `<meta name="description" content="${esc(desc)}">
<meta property="og:title" content="${esc(headline)}"><meta property="og:description" content="${esc(desc)}">
<meta property="og:type" content="website"><meta property="og:url" content="${esc(p.pageUrl)}">
${p.avatarUrl ? `<meta property="og:image" content="${esc(p.avatarUrl)}">` : ''}${p.preview ? '<meta name="robots" content="noindex">' : ''}`;
  const avatar = p.avatarUrl ? `<img class="avatar" src="${esc(p.avatarUrl)}" alt="${esc(coachName)}">` : `<div class="avatar">${initials(coachName)}</div>`;
  const facts = [page.city && `📍 ${esc(page.city)}`, page.instagram && `<a href="https://instagram.com/${encodeURIComponent(page.instagram)}" rel="noopener">📸 @${esc(page.instagram)}</a>`].filter(Boolean);
  const offers = page.offers.length
    ? `<section id="formules"><div class="wrap"><h2>Mes formules</h2><div class="grid">${page.offers
        .map(
          (o) => `<div class="card offer${o.highlight ? ' hl' : ''}">${o.highlight ? '<span class="badge">Le plus choisi</span>' : ''}<h3>${esc(o.name)}</h3>
${o.price !== null ? `<div class="price">${o.price.toLocaleString('fr-FR').replace(/ | /g, ' ')} DH${o.period ? ` <small>/ ${esc(o.period)}</small>` : ''}</div>` : ''}
${o.description ? `<p class="muted">${nl2br(o.description)}</p>` : ''}${o.features.length ? `<ul>${o.features.map((f) => `<li>${esc(f)}</li>`).join('')}</ul>` : ''}
<a class="btn pick" href="#inscription" data-offer="${esc(o.name)}" onclick="var s=document.querySelector('select[name=offer]');if(s)s.value=this.dataset.offer">Choisir</a></div>`,
        )
        .join('')}</div></div></section>`
    : '';
  const testimonials = page.testimonials.length
    ? `<section><div class="wrap"><h2>Ils m'ont fait confiance</h2><div class="grid">${page.testimonials
        .map((t) => `<div class="card"><blockquote>« ${nl2br(t.text)} »</blockquote><div class="who">${esc(t.name || 'Client')}${t.result ? ` · <span class="res">${esc(t.result)}</span>` : ''}</div></div>`)
        .join('')}</div></div></section>`
    : '';
  const custom = page.questions.map((q, i) => `<label>${esc(q)}<textarea name="q${i}" maxlength="1000"></textarea></label>`).join('');
  const offerSelect = page.offers.length
    ? `<label>Formule qui t'intéresse<select name="offer">${options(page.offers.map((o) => o.name), 'Je ne sais pas encore')}</select></label>`
    : '';
  const body = `
${p.preview ? '<div style="background:#FFB547;color:#0A0A0A;text-align:center;padding:8px;font-weight:700">Aperçu : cette page n\'est pas encore publiée</div>' : ''}
<header class="hero"><div class="wrap">${avatar}<div style="flex:1;min-width:240px"><span class="tag">Coach ${esc(coachName)}</span>
<h1>${esc(headline)}</h1>${page.subtitle ? `<p>${nl2br(page.subtitle)}</p>` : ''}
${facts.length ? `<p style="margin-top:10px;font-size:15px">${facts.join(' · ')}</p>` : ''}
<a class="btn" href="#inscription">Je veux être coaché</a></div></div></header>
${page.bio ? `<section><div class="wrap"><h2>Qui suis-je ?</h2><div class="card">${nl2br(page.bio)}</div></div></section>` : ''}
${offers}${testimonials}
<section id="inscription"><div class="wrap"><h2>Demande de coaching</h2>
<p class="muted">Réponds à ces quelques questions. ${esc(coachName.split(' ')[0])} lit ta demande et te répond sur WhatsApp avec ton code d'accès à l'app.</p>
<form class="card" method="post" action="${esc(p.actionUrl)}">
<div class="row"><label>Prénom et nom *<input name="name" required maxlength="100" autocomplete="name"></label>
<label>Numéro WhatsApp *<input name="phone" required type="tel" inputmode="tel" placeholder="06 12 34 56 78" autocomplete="tel"></label></div>
<div class="row"><label>Email<input name="email" type="email" maxlength="200" autocomplete="email"></label>
<label>Âge<input name="age" type="number" min="12" max="99" inputmode="numeric"></label>
<label>Sexe<select name="sex">${options(['Homme', 'Femme'], '—')}</select></label></div>
<div class="row"><label>Poids (kg)<input name="weight" type="number" min="30" max="300" step="0.1" inputmode="decimal"></label>
<label>Taille (cm)<input name="height" type="number" min="120" max="230" inputmode="numeric"></label>
<label>Séances possibles par semaine<input name="sessions" type="number" min="1" max="7" inputmode="numeric"></label></div>
<div class="row"><label>Ton objectif<select name="goal">${options(GOALS, 'Choisir')}</select></label>
<label>Ton niveau<select name="level">${options(LEVELS, 'Choisir')}</select></label>
<label>Où t'entraînes-tu ?<select name="place">${options(PLACES, 'Choisir')}</select></label></div>
${offerSelect}
<label>Santé : maladies, blessures, allergies, médicaments<textarea name="health" maxlength="1000" placeholder="Rien à signaler, ou précise ici"></textarea></label>
${custom}
<label>Ta motivation, un message pour le coach<textarea name="message" maxlength="1500"></textarea></label>
<div class="hp" aria-hidden="true"><label>Site web<input name="website" tabindex="-1" autocomplete="off"></label></div>
<label class="check"><input type="checkbox" name="consent" value="oui" required> J'accepte que ${esc(coachName)} utilise ces informations (y compris de santé) pour étudier ma demande et me contacter sur WhatsApp.</label>
<button class="btn" type="submit"${p.preview ? ' disabled title="Aperçu : envoi désactivé"' : ''}>Envoyer ma demande</button>
</form></div></section>`;
  return shell(`${headline} · ${coachName}`, body, meta);
}
