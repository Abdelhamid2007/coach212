// Images des aliments de « Mon assiette » : chaque emoji (police Noto Color Emoji, licence Apache 2.0)
// rendu en autocollant détouré blanc, 160 × 160 px, dans app/assets/foods/<id>.png.
// Lancer : node tool/foods/render.mjs puis python3 tool/foods/compress.py
// (Chromium de Playwright et la police Noto Color Emoji installés).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const src = readFileSync(join(root, 'app/lib/core/plate.dart'), 'utf8');
const looks = [...src.matchAll(/'([a-z0-9_]+)': FoodLook\('([^']+)'/g)].map((m) => [m[1], m[2]]);
// Compléments alimentaires : Supplement('id', 'emoji', …) dans supplements.dart.
const sup = readFileSync(join(root, 'app/lib/core/supplements.dart'), 'utf8');
looks.push(...[...sup.matchAll(/Supplement\('([a-z0-9_]+)', '([^']+)'/g)].map((m) => [m[1], m[2]]));
looks.push(['_default', '🍽️']);

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 160, height: 160 }, deviceScaleFactor: 1 });
for (const [id, emoji] of looks) {
  await page.setContent(`<html><body style="margin:0;background:transparent">
    <div style="width:160px;height:160px;display:flex;align-items:center;justify-content:center;
      font: 108px 'Noto Color Emoji';
      filter: drop-shadow(0 0 0 #fff) drop-shadow(3px 0 0 #fff) drop-shadow(-3px 0 0 #fff) drop-shadow(0 3px 0 #fff) drop-shadow(0 -3px 0 #fff) drop-shadow(0 4px 4px rgba(0,0,0,.28))">${emoji}</div></body></html>`);
  await page.screenshot({ path: join(root, 'app/assets/foods', `${id}.png`), omitBackground: true });
}
await browser.close();
console.log(`${looks.length} images`);
