// Turns cards.js into shared/pics/<name>.webp and prints each card's size for shared/saves.js.
// Needs playwright (with Chrome) and cwebp. Run from a folder where playwright is installed: node <this file>
import { createRequire } from 'module'; import fs from 'fs'; import os from 'os'; import path from 'path'; import { execFileSync } from 'child_process'; import { fileURLToPath } from 'url';
const { chromium } = createRequire(process.cwd() + '/')('playwright'), here = path.dirname(fileURLToPath(import.meta.url)), tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'cards-'));
const b = await chromium.launch({ channel: 'chrome' }), p = await (await b.newContext({ viewport: { width: 800, height: 900 }, deviceScaleFactor: 3 })).newPage();
await p.goto('file://' + here + '/cards.html'); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(1000); await p.addStyleTag({ content: 'body{columns:auto!important}' });
for (const c of await p.evaluate(() => CARDS.map(({ f, big, hero }) => { const r = document.getElementById(f).getBoundingClientRect(); return { f, big, hero, r: r.height / r.width }; }))) {
  const png = path.join(tmp, c.f + '.png'), w = c.big ? 880 : 720; await p.locator('#' + c.f).screenshot({ path: png });
  if (!c.hero) execFileSync('cwebp', ['-quiet', '-q', '86', '-resize', w, '0', png, '-o', `${here}/../shared/pics/${c.f}.webp`]);
  console.log(c.f, w, Math.round(w * c.r), c.hero ? png + ' (for blender/drawer.py)' : '');
}
await b.close();
