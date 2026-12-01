// Régénère toutes les icônes et images de la marque à partir de brand.mjs.
// Usage (depuis la racine du dépôt) : node tool/brand/generate.mjs
// Nécessite Playwright (Chromium) : npm i -D playwright && npx playwright install chromium
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { ARM, colors, icon, mark, svg, wordmark } from './brand.mjs';

const { chromium } = createRequire(import.meta.url)('playwright'); // NODE_PATH accepté

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const app = join(root, 'app');
const res = join(app, 'android', 'app', 'src', 'main', 'res');
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

const write = (path, content) => {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
};

const browser = await chromium.launch();
const page = await browser.newPage();
async function png(path, body, size) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<html><body style="margin:0;background:transparent">${svg(body, size)}</body></html>`);
  mkdirSync(dirname(path), { recursive: true });
  await page.screenshot({ path, omitBackground: true, clip: { x: 0, y: 0, width: size, height: size } });
}

// Icônes vues dans l'app, le site et les documents.
const full = icon(); // carré arrondi
const square = icon({ radius: 0 }); // plein cadre (iOS, PWA maskable : le système arrondit)
const safe = icon({ radius: 0, scale: 0.78 }); // marge de sécurité de la PWA « maskable »
write(join(app, 'assets', 'brand', 'logo.svg'), svg(full, 512));
write(join(app, 'assets', 'brand', 'wordmark.svg'), wordmark({ marker: true }));
write(join(app, 'assets', 'brand', 'wordmark-white.svg'), wordmark({ ink: '#fff' }));
await png(join(app, 'assets', 'brand', 'logo.png'), full, 512);

// Web : favicon, PWA, iOS.
write(join(app, 'web', 'favicon.svg'), svg(full, 64));
write(join(app, 'web', 'icons', 'wordmark-white.svg'), wordmark({ ink: '#fff' })); // écran de chargement du site
await png(join(app, 'web', 'favicon.png'), full, 64);
await png(join(app, 'web', 'icons', 'Icon-192.png'), full, 192);
await png(join(app, 'web', 'icons', 'Icon-512.png'), full, 512);
await png(join(app, 'web', 'icons', 'Icon-maskable-192.png'), safe, 192);
await png(join(app, 'web', 'icons', 'Icon-maskable-512.png'), safe, 512);
await png(join(app, 'web', 'icons', 'apple-touch-icon.png'), square, 180);

// Android.
// Icône classique (avant Android 8) : 48 dp.
// Icône adaptative (Android 8+) : 108 dp, le dessin reste dans le cercle central de 66 dp.
// Monochrome (icônes à thème d'Android 13) : silhouette blanche, « 212 » évidé.
const fg = mark({ arm: colors.lime, cut: colors.ink, scale: 0.62 });
const mono = mark({ arm: '#fff', cut: 'transparent', scale: 0.62 });
for (const [d, k] of Object.entries(densities)) {
  await png(join(res, `mipmap-${d}`, 'ic_launcher.png'), full, Math.round(48 * k));
  await png(join(res, `mipmap-${d}`, 'ic_launcher_foreground.png'), fg, Math.round(108 * k));
  await png(join(res, `mipmap-${d}`, 'ic_launcher_monochrome.png'), mono, Math.round(108 * k));
  await png(join(res, `drawable-${d}`, 'splash_logo.png'), full, Math.round(112 * k));
}
// Notification : le bras seul, en blanc (Android n'utilise que la forme), en vectoriel.
write(
  join(res, 'drawable', 'ic_stat_coach212.xml'),
  `<?xml version="1.0" encoding="utf-8"?>
<!-- Icône de notification : bras contracté Coach212, blanc sur fond transparent. Généré par tool/brand/generate.mjs -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="100"
    android:viewportHeight="100">
    <group android:translateX="5.5" android:translateY="4" android:scaleX="0.9" android:scaleY="0.9">
        <path android:fillColor="#FFFFFFFF" android:pathData="${ARM.replace(/,/g, '')}" />
    </group>
</vector>
`,
);
write(
  join(res, 'mipmap-anydpi-v26', 'ic_launcher.xml'),
  `<?xml version="1.0" encoding="utf-8"?>
<!-- Généré par tool/brand/generate.mjs -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
`,
);
write(
  join(res, 'values', 'colors.xml'),
  `<?xml version="1.0" encoding="utf-8"?>
<!-- Généré par tool/brand/generate.mjs -->
<resources>
    <color name="ic_launcher_background">${colors.ink}</color>
    <color name="brand_red">${colors.ink}</color><!-- fond de l'icône au démarrage (Android 12+) -->
    <color name="splash_background">${colors.inkDeep}</color>
</resources>
`,
);

// API : favicon de la page de vente des coachs (« Propulsé par Coach212 »).
write(
  join(root, 'api', 'src', 'brand.ts'),
  `// Généré par tool/brand/generate.mjs : ne pas modifier à la main.
export const FAVICON = 'data:image/svg+xml,${encodeURIComponent(svg(full, 64))}';
`,
);

await browser.close();
console.log('Identité Coach212 régénérée.');
