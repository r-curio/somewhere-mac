// Shows the waitlist page on this computer only. node serve.mjs [port], then open http://localhost:4321
import http from 'http'; import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
const root = path.dirname(fileURLToPath(import.meta.url)), port = +(process.argv[2] ?? 4321);
const type = { html: 'text/html; charset=utf-8', js: 'text/javascript', mjs: 'text/javascript', css: 'text/css', svg: 'image/svg+xml', webp: 'image/webp', jpg: 'image/jpeg', png: 'image/png', woff2: 'font/woff2', mp4: 'video/mp4' };
http.createServer((q, a) => {
  let url; try { url = decodeURIComponent(q.url.split('?')[0]); } catch { a.writeHead(400); return a.end(); }
  if (url === '/') { a.writeHead(302, { location: '/site/' }); return a.end(); }
  let file = path.join(root, url); if (!file.startsWith(root + path.sep)) { a.writeHead(403); return a.end(); }
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) { if (!url.endsWith('/')) { a.writeHead(302, { location: url + '/' }); return a.end(); } file = path.join(file, 'index.html'); }
  if (!fs.existsSync(file)) { a.writeHead(404); return a.end('Not found'); }
  const size = fs.statSync(file).size, head = { 'content-type': type[file.split('.').pop()] ?? 'text/plain', 'accept-ranges': 'bytes', 'cache-control': 'no-store' }, part = /^bytes=(\d+)-(\d*)$/.exec(q.headers.range ?? '');
  // Safari only plays video from a server that can send it in parts.
  if (part && +part[1] < size) { const from = +part[1], to = Math.min(part[2] ? +part[2] : size - 1, size - 1); a.writeHead(206, { ...head, 'content-range': `bytes ${from}-${to}/${size}`, 'content-length': to - from + 1 }); return fs.createReadStream(file, { start: from, end: to }).pipe(a); }
  a.writeHead(200, { ...head, 'content-length': size }); fs.createReadStream(file).pipe(a);
}).listen(port, '127.0.0.1', () => console.log(`http://localhost:${port}`));
