// Turns film.html into video. node render.mjs wide|tall [out.mp4]
// Needs playwright (with Chrome) and ffmpeg. Each finished frame is four moments blended, which gives fast moves their blur.
import { chromium } from 'playwright'; import { spawnSync } from 'child_process'; import http from 'http'; import fs from 'fs'; import os from 'os'; import path from 'path'; import { fileURLToPath } from 'url';
const fmt = process.argv[2] ?? 'wide', out = path.resolve(process.argv[3] ?? `film-${fmt}.mp4`), [W, H] = fmt === 'tall' ? [1080, 1350] : [1920, 1080], FPS = 60, SUB = 4, JOBS = 8;
const root = process.env.FILM_ROOT ?? path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), type = { html: 'text/html', js: 'text/javascript', css: 'text/css', svg: 'image/svg+xml', webp: 'image/webp', woff2: 'font/woff2' };
const server = http.createServer((q, a) => fs.readFile(path.join(root, decodeURIComponent(q.url.split('?')[0])), (e, d) => { a.writeHead(e ? 404 : 200, { 'content-type': type[q.url.split('?')[0].split('.').pop()] ?? 'text/plain' }); a.end(d); })); await new Promise(k => server.listen(0, k));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'film-')); let next = 0, total = 1, began = Date.now();
await Promise.all(Array.from({ length: JOBS }, async () => {
  const b = await chromium.launch({ channel: 'chrome' }), p = await b.newPage({ viewport: { width: W, height: H } });
  await p.goto(`http://localhost:${server.address().port}/film/film.html?still${fmt === 'tall' ? '&tall' : ''}`); await p.evaluate(() => ready); total = await p.evaluate(() => Math.round(DURATION * 60)) * SUB;
  for (let i; (i = next++) < total;) {
    await p.evaluate(t => new Promise(k => { seek(t); requestAnimationFrame(() => k()); }), (Math.floor(i / SUB) + (i % SUB) / SUB * .6) / FPS); // the shutter is open for 60% of the frame
    await p.screenshot({ path: `${dir}/${String(i).padStart(5, '0')}.jpg`, type: 'jpeg', quality: 96 });
  }
  b.close().catch(() => {}); // not waited for, Chrome sometimes never answers
}));
console.log(total, 'moments in', Math.round((Date.now() - began) / 1000), 's');
const r = spawnSync('ffmpeg', ['-v', 'error', '-y', '-framerate', String(FPS * SUB), '-i', `${dir}/%05d.jpg`, '-vf', `tmix=frames=${SUB},select='eq(mod(n,${SUB}),${SUB - 1})',setpts=N/${FPS}/TB,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p`, '-r', String(FPS), '-c:v', 'libx264', '-preset', 'slow', '-crf', '23', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-movflags', '+faststart', '-an', out], { stdio: 'inherit' });
fs.rmSync(dir, { recursive: true }); server.close(); console.log(r.status ? 'failed' : `${out} ${(fs.statSync(out).size / 1e6).toFixed(1)} MB`); process.exit(r.status ?? 1);
