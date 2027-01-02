// Turns sites.html into saves, at the two sizes the page uses. node sites.mjs, with playwright (and Chrome) and cwebp installed.
import { chromium } from 'playwright'; import fs from 'fs'; import os from 'os'; import path from 'path'; import { execFileSync } from 'child_process'; import { fileURLToPath } from 'url';
const here = process.env.CARDS ?? path.dirname(fileURLToPath(import.meta.url)), out = path.join(here, '../site/pics'), tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'sites-'));
const b = await chromium.launch({ channel: 'chrome' }), p = await (await b.newContext({ viewport: { width: 1240, height: 900 }, deviceScaleFactor: 2 })).newPage();
await p.goto('file://' + path.join(here, 'sites.html')); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(800);
for (const id of await p.evaluate(() => [...document.querySelectorAll('.s')].map(e => e.id))) {
  const png = path.join(tmp, id + '.png'); await p.locator('#' + id).screenshot({ path: png }); const d = fs.readFileSync(png), w = d.readUInt32BE(16), h = d.readUInt32BE(20);
  for (const [size, q, dir] of [[1440, 82, '2x/'], [720, 86, '']]) execFileSync('cwebp', ['-quiet', '-q', q, '-crop', 2, 2, w - 4, h - 4, '-resize', size, 0, png, '-o', path.join(out, dir, id + '.webp')].map(String));
}
fs.rmSync(tmp, { recursive: true }); b.close().catch(() => {}); setTimeout(() => process.exit(), 500);
