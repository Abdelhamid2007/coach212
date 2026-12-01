// Identité visuelle Coach212 : une seule source pour le logo, les couleurs et toutes les icônes.
// Changer une couleur ici puis relancer `node tool/brand/generate.mjs` régénère tout
// (icône Android, icône adaptative, notification, écran de démarrage, favicon, PWA, logo dans l'app).

export const colors = {
  lime: '#D4FF00', // Citron : couleur de la marque (boutons, anneaux, « 212 », bras du logo)
  ink: '#0A0A0A', // Noir : fond de l'icône, textes, fonds sombres
  inkDeep: '#050505', // Noir profond : écran de démarrage et mode sombre
  sand: '#F3F1EC', // Crème : fond clair
  saffron: '#FFB547', // Orange pastel : alertes, dépassements
  mint: '#7BE495', // Vert pastel : réussite, pas
};
// Ancien nom, gardé pour les fichiers générés (Android : @color/brand_red).
colors.red = colors.lime;

// Bras contracté (biceps), dessiné dans une boîte de 100 x 100.
export const ARM =
  'M 6 96 L 6 72 C 8 56, 18 40, 34 36 C 48 33, 58 40, 60 52 C 61 46, 60 42, 58 37 C 53 36, 51 32, 52 27 L 53 15 ' +
  'C 54 8, 61 5, 69 5 C 78 5, 84 9, 84 16 L 84 29 C 84 33, 82 36, 80 37 C 86 47, 92 60, 92 73 C 92 88, 82 96, 68 96 Z';
// « 212 » en police Anton, vectorisé (aucune police nécessaire pour l'afficher).
export const T212 =
  'M19.5 88V86.73Q19.5 84.75 20.11 83.16Q20.72 81.58 21.69 80.23Q22.66 78.87 23.73 77.57Q24.78 76.3 25.73 74.96Q26.67 73.62 27.27 72.05Q27.87 70.49 27.87 68.53Q27.87 67.6 27.59 66.92Q27.31 66.25 26.43 66.25Q25.1 66.25 25.1 68.62V71.88H19.5Q19.48 71.53 19.46 71.09Q19.44 70.65 19.44 70.24Q19.44 67.37 20.04 65.36Q20.65 63.36 22.18 62.31Q23.72 61.25 26.5 61.25Q29.82 61.25 31.66 63.12Q33.5 64.98 33.5 68.43Q33.5 70.77 32.89 72.54Q32.29 74.3 31.29 75.75Q30.29 77.19 29.09 78.63Q28.25 79.64 27.45 80.7Q26.66 81.76 26.05 82.97H33.32V88ZM37.55 88V67.47Q37.01 68.13 36.06 68.53Q35.1 68.93 34.25 68.93V64.67Q35.06 64.55 35.98 64.15Q36.9 63.75 37.7 63.05Q38.49 62.34 38.92 61.34H43.2V88ZM45.06 88V86.73Q45.06 84.75 45.68 83.16Q46.29 81.58 47.26 80.23Q48.23 78.87 49.3 77.57Q50.34 76.3 51.29 74.96Q52.24 73.62 52.83 72.05Q53.43 70.49 53.43 68.53Q53.43 67.6 53.15 66.92Q52.87 66.25 51.99 66.25Q50.66 66.25 50.66 68.62V71.88H45.06Q45.05 71.53 45.02 71.09Q45 70.65 45 70.24Q45 67.37 45.61 65.36Q46.21 63.36 47.75 62.31Q49.29 61.25 52.07 61.25Q55.39 61.25 57.22 63.12Q59.06 64.98 59.06 68.43Q59.06 70.77 58.46 72.54Q57.85 74.3 56.85 75.75Q55.85 77.19 54.66 78.63Q53.81 79.64 53.02 80.7Q52.22 81.76 51.62 82.97H58.88V88Z';
// Pli du coude.
export const CREASE = 'M60 52 C 62 57, 66 60, 71 61';

/// Le bras avec « 212 » dans le biceps, dans une boîte de 100 x 100.
/// [arm] : couleur du bras ; [cut] : couleur du pli et de « 212 » (ou 'transparent' pour un trou).
export function mark({ arm = colors.lime, cut = colors.ink, scale = 1, withText = true } = {}) {
  const k = 0.76 * scale;
  const off = 50 - 49 * k; // centre visuel du bras (49, 50)
  const offY = 50 - 50.5 * k;
  if (cut === 'transparent') {
    // Trou : masque blanc/noir pour l'icône monochrome et la notification.
    return `<defs><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="100"><rect width="100" height="100" fill="#fff"/>
<g transform="translate(${off} ${offY}) scale(${k})"><path d="${CREASE}" stroke="#000" stroke-width="2.4" fill="none" stroke-linecap="round"/>
${withText ? `<path d="${T212}" fill="#000"/>` : ''}</g></mask></defs>
<g mask="url(#m)"><g transform="translate(${off} ${offY}) scale(${k})"><path d="${ARM}" fill="${arm}"/></g></g>`;
  }
  return `<g transform="translate(${off} ${offY}) scale(${k})"><path d="${ARM}" fill="${arm}"/>
<path d="${CREASE}" stroke="${cut}" stroke-width="2.4" fill="none" stroke-linecap="round"/>
${withText ? `<path d="${T212}" fill="${cut}"/>` : ''}</g>`;
}

/// Icône complète : fond noir (carré arrondi si [radius] > 0) et bras citron.
export function icon({ radius = 22, scale = 1, bg = colors.ink, arm = colors.lime } = {}) {
  return `<rect width="100" height="100" rx="${radius}" fill="${bg}"/>${mark({ arm, cut: bg, scale })}`;
}

export const svg = (body, size = 100) =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 100 100">${body}</svg>`;

// Logotype « COACH212 » en Anton vectorisé, dans une boîte de 374 x 86 (viewBox "0 14 374 86").
export const WORDMARK_COACH = 'M23.83 100.78Q14.5 100.78 8.81 94.97Q3.12 89.16 3.12 78.71V39.06Q3.12 26.56 8.08 19.92Q13.04 13.28 24.22 13.28Q30.32 13.28 35.08 15.53Q39.84 17.77 42.58 22.24Q45.31 26.71 45.31 33.5V48.34H28.22V35.64Q28.22 31.79 27.25 30.44Q26.27 29.1 24.22 29.1Q21.83 29.1 21 30.83Q20.17 32.57 20.17 35.45V78.47Q20.17 82.03 21.22 83.5Q22.27 84.96 24.22 84.96Q26.42 84.96 27.32 83.15Q28.22 81.35 28.22 78.47V62.99H45.51V79.25Q45.51 90.58 39.79 95.68Q34.08 100.78 23.83 100.78ZM71.73 100.78Q61.43 100.78 55.98 94.56Q50.54 88.33 50.54 76.56V35.74Q50.54 24.71 55.93 18.99Q61.33 13.28 71.73 13.28Q82.13 13.28 87.52 18.99Q92.92 24.71 92.92 35.74V76.56Q92.92 88.33 87.48 94.56Q82.03 100.78 71.73 100.78ZM71.88 84.96Q75.78 84.96 75.78 77.39V35.45Q75.78 29.1 71.97 29.1Q67.68 29.1 67.68 35.6V77.49Q67.68 81.49 68.65 83.23Q69.63 84.96 71.88 84.96ZM97.51 100 105.81 14.06H134.96L143.12 100H126.86L125.63 86.13H115.28L114.21 100ZM116.5 72.41H124.32L120.56 28.71H119.78ZM168.41 100.78Q159.08 100.78 153.39 94.97Q147.71 89.16 147.71 78.71V39.06Q147.71 26.56 152.66 19.92Q157.62 13.28 168.8 13.28Q174.9 13.28 179.66 15.53Q184.42 17.77 187.16 22.24Q189.89 26.71 189.89 33.5V48.34H172.8V35.64Q172.8 31.79 171.83 30.44Q170.85 29.1 168.8 29.1Q166.41 29.1 165.58 30.83Q164.75 32.57 164.75 35.45V78.47Q164.75 82.03 165.8 83.5Q166.85 84.96 168.8 84.96Q171 84.96 171.9 83.15Q172.8 81.35 172.8 78.47V62.99H190.09V79.25Q190.09 90.58 184.38 95.68Q178.66 100.78 168.41 100.78ZM195.8 100V14.06H212.89V44.78H221V14.06H238.09V100H221V61.04H212.89V100Z';
export const WORDMARK_212 = 'M244.92 100V95.9Q244.92 89.5 246.9 84.4Q248.88 79.3 252 74.93Q255.13 70.56 258.59 66.36Q261.96 62.26 265.01 57.93Q268.07 53.61 270 48.56Q271.92 43.51 271.92 37.21Q271.92 34.18 271.02 32.01Q270.12 29.83 267.29 29.83Q262.99 29.83 262.99 37.5V48H244.92Q244.87 46.88 244.8 45.46Q244.73 44.04 244.73 42.72Q244.73 33.45 246.68 26.98Q248.63 20.51 253.59 17.11Q258.54 13.72 267.53 13.72Q278.22 13.72 284.16 19.73Q290.09 25.73 290.09 36.87Q290.09 44.43 288.13 50.12Q286.18 55.81 282.96 60.47Q279.74 65.14 275.88 69.78Q273.14 73.05 270.58 76.46Q268.02 79.88 266.06 83.79H289.5V100ZM303.17 100V33.79Q301.42 35.89 298.34 37.18Q295.26 38.48 292.53 38.48V24.76Q295.12 24.37 298.1 23.07Q301.07 21.78 303.64 19.51Q306.2 17.24 307.57 14.01H321.39V100ZM327.39 100V95.9Q327.39 89.5 329.37 84.4Q331.35 79.3 334.47 74.93Q337.6 70.56 341.06 66.36Q344.43 62.26 347.49 57.93Q350.54 53.61 352.47 48.56Q354.39 43.51 354.39 37.21Q354.39 34.18 353.49 32.01Q352.59 29.83 349.76 29.83Q345.46 29.83 345.46 37.5V48H327.39Q327.34 46.88 327.27 45.46Q327.2 44.04 327.2 42.72Q327.2 33.45 329.15 26.98Q331.1 20.51 336.06 17.11Q341.02 13.72 350 13.72Q360.69 13.72 366.63 19.73Q372.56 25.73 372.56 36.87Q372.56 44.43 370.61 50.12Q368.65 55.81 365.43 60.47Q362.21 65.14 358.35 69.78Q355.62 73.05 353.05 76.46Q350.49 79.88 348.54 83.79H371.97V100Z';

/// Logotype : « COACH » en [ink], « 212 » en citron. Sur fond clair ([marker]), « 212 » est noir sur un surligné citron.
export const wordmark = ({ ink = colors.ink, accent = colors.lime, marker = false, height = 86 } = {}) =>
  `<svg xmlns="http://www.w3.org/2000/svg" height="${height}" width="${Math.round((height * 374) / 86)}" viewBox="0 14 374 86">${marker ? `<rect x="240" y="8" width="138" height="98" rx="10" fill="${accent}"/>` : ''}<path d="${WORDMARK_COACH}" fill="${ink}"/><path d="${WORDMARK_212}" fill="${marker ? ink : accent}"/></svg>`;
