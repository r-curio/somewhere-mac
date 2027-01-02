const ENSO = 'M9.14 3.58L10.54 3.04L12.01 2.69L13.5 2.54L15 2.59L16.48 2.83L17.91 3.27L19.26 3.89L20.52 4.68L21.67 5.63L22.67 6.72L23.52 7.93L24.2 9.24L24.71 10.62L25.02 12.06L25.15 13.51L25.08 14.97L24.82 16.4L24.37 17.78L23.76 19.08L22.97 20.28L22.04 21.37L20.98 22.32L19.81 23.12L18.55 23.76L17.22 24.23L15.85 24.51L14.46 24.61L13.08 24.53L11.72 24.26L10.42 23.83L9.2 23.23L8.07 22.47L7.05 21.58L6.17 20.57L5.42 19.46L4.84 18.27L4.42 17.02L4.17 15.73L4.09 14.43L4.19 13.14L4.69 13.19L4.72 14.4L4.92 15.6L5.27 16.75L5.76 17.84L6.38 18.85L7.13 19.77L7.98 20.57L8.92 21.25L9.94 21.8L11.01 22.21L12.12 22.48L13.25 22.6L14.37 22.57L15.48 22.4L16.55 22.09L17.56 21.64L18.5 21.07L19.36 20.38L20.11 19.6L20.75 18.73L21.27 17.79L21.67 16.79L21.93 15.76L22.05 14.7L22.04 13.65L21.89 12.61L21.6 11.6L21.2 10.64L20.67 9.75L20.04 8.94L19.3 8.21L18.49 7.59L17.6 7.08L16.66 6.69L15.68 6.42L14.67 6.29L13.66 6.28L12.66 6.4L11.68 6.65L10.75 7.02Z';
// The film. Every frame is a function of time: seek(t) draws the whole picture for second t, with no clocks and no chance in it.
// film.html plays it live, film.html?tall is the phone cut, and render.mjs turns either into a video.
const q = new URLSearchParams(location.search), TALL = q.has('tall'), W = TALL ? 1080 : 1920, H = TALL ? 1350 : 1080, F = (wide, tall) => TALL ? tall : wide;
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, k) => a + (b - a) * k;
const BG = [220, 231, 250], NIGHT = [18, 35, 60];

// ---------- Springs, solved rather than stepped, so any frame can be drawn on its own ----------
const sp = (T, z = 1) => ({ w: 2 * Math.PI / T, z });
const SNAP = sp(.34, .86), MOVE = sp(.62, .88), CAM = sp(.95, 1), SOFT = sp(.5, 1), HAND = sp(.55, 1);
function step(tau, { w, z }) {
  if (tau <= 0) return 0;
  if (z >= 1) { const x = w * tau; return 1 - Math.exp(-x) * (1 + x); }
  const wd = w * Math.sqrt(1 - z * z); return 1 - Math.exp(-z * w * tau) * (Math.cos(wd * tau) + z * w / wd * Math.sin(wd * tau));
}
class Track { // a value that springs to each new target in turn
  constructor(v) { this.v0 = this.cur = v; this.ev = []; }
  to(t, v, s = MOVE) { if (v !== this.cur) { this.ev.push([t, v - this.cur, s]); this.cur = v; } return this; }
  at(t) { let v = this.v0; for (const [ti, d, s] of this.ev) v += d * step(t - ti, s); return v; }
}
const swap = (t, tin, tout = 1e9, out = .16) => { const e = step(t - tin, sp(.34)), x = clamp((t - tout) / out) ** 2; return { o: e * (1 - x), b: (1 - e) * 10 + x * 10, e, x }; };

// ---------- The set ----------
const stage = document.getElementById('stage'); stage.style.width = W + 'px'; stage.style.height = H + 'px'; if (TALL) { const d = document.createElement('div'); d.id = 'tall'; stage.append(d); }
const root = TALL ? stage.firstChild : stage;
const add = (html, to = root) => { const t = document.createElement('template'); t.innerHTML = html.trim(); const e = t.content.firstChild; to.append(e); return e; };
const MARK = '<path class="mk-f" fill="#E0432B" d="M89.2 13.5Q89.8 10.3 93 10.9L110.3 14Q113.4 14.6 112.8 17.7L107.3 47Q107 48.7 105.8 47.1L98.5 37.8L85 46.3Q83 47.6 83.4 45.3Z"/>';
const BODY = 'M7.9 90C16 85.7 21.3 77.6 22.8 62.5C24.9 40.8 40.2 24.6 58.1 24.6C71 24.6 81.8 31.8 86 44.5C90.9 38.2 97.7 39.4 97 45.8C99 49.2 96.2 52.5 93.1 53.8Q92.4 57.1 90.6 59.1C92.8 74.3 89.2 94.1 84.4 100.9C79.4 108.3 71.8 109 65 103.1Q61 99.2 57 103C50.6 109.1 42 110.7 35.5 101.4Q32.7 97.1 27.4 99.4C20.4 102 13.3 101 7.3 93.8Q5.3 91.4 7.9 90Z';
const EYES = '<path class="ey" fill="#fff" d="M60.6 40.2C54.4 36 47.9 42.9 49.5 51.2C50.7 57.7 56 61.2 61 58.3C65.8 55.5 66.6 48.4 63.3 43.1C64.7 50.3 56.6 50.9 56 44.8C55.7 42 57.9 39.4 60.6 40.2Z M75.5 35.2C70.6 32.5 65.6 37.6 66.9 44.1C68.3 51.9 75.1 54.8 79 49.9C81.9 46.3 81.1 40.9 78.4 37.7C81 44.1 73.9 44.9 72.4 39.6C71.7 37 73.1 34.8 75.5 35.2Z"/>';
const wisp = (body = '#1D3557') => `<svg viewBox="0 0 120 120" style="overflow:visible"><g class="all">${MARK}<path fill="${body}" d="${BODY}"/>${EYES}</g></svg>`;
function hop(svg, t) { // Wisp's hello when a save lands: squash, hop, settle, a flick of the bookmark and a blink
  const k = clamp(t / .76), ks = [[0, 0], [.18, 7], [.48, -16], [.76, 3], [1, 0]], i = Math.max(1, ks.findIndex(a => a[0] >= k)), [a, b] = [ks[i - 1], ks[i]], u = (k - a[0]) / (b[0] - a[0]), e = u * u * (3 - 2 * u);
  const y = mix(a[1], b[1], e), sq = clamp(y / 7), r = k <= 0 || k >= 1 ? 0 : Math.sin(k * Math.PI * 3) * -17 * (1 - k);
  const g = svg.querySelector('.all'); g.style.transformOrigin = '60px 106px'; g.style.transform = `translateY(${y * 1.2}px) scale(${1 + sq * .05},${1 - sq * .07})`;
  const m = svg.querySelector('.mk-f'); m.style.transformOrigin = '92px 43px'; m.style.transform = `rotate(${r}deg)`;
  const bl = Math.abs(t - .5) < .07 ? .1 + .9 * Math.abs(t - .5) / .07 : 1, ey = svg.querySelector('.ey'); ey.style.transformOrigin = '64px 48px'; ey.style.transform = `scaleY(${bl})`;
}
const LIGHTS = '<div class="lights"><i></i><i></i><i></i></div>';

// A scene is a window and the camera that looks at it.
function scene(html, w, h) {
  const el = add(html); el.classList.add('layer'); el.style.width = w + 'px'; el.style.height = h + 'px';
  return { el, w, h, cx: new Track(w / 2), cy: new Track(h / 2), lz: new Track(0), o: new Track(0), b: new Track(12),
    look(t, x, y, z, s = CAM) { this.cx.to(t, x, s); this.cy.to(t, y, s); this.lz.to(t, Math.log(z), s); return this; },
    from(x, y, z) { this.cx = new Track(x); this.cy = new Track(y); this.lz = new Track(Math.log(z)); return this; },
    show(a, b) { this.o.to(a, 1, SOFT).to(b, 0, sp(.3)); this.b.to(a, 0, SOFT).to(b, 14, sp(.4)); this.a = a; this.z = b; return this; },
    pt(t, x, y) { const z = Math.exp(this.lz.at(t)); return [W / 2 + (x - this.cx.at(t)) * z, H / 2 + (y - this.cy.at(t)) * z, z]; },
    box(t, r) { const [x, y, z] = this.pt(t, r.x + r.w / 2, r.y + r.h / 2); return { x, y, w: r.w * z, r: (r.r ?? 10) * z, a: 0 }; },
    draw(t) {
      const on = t >= this.a && t < this.z + .6; this.el.style.display = on ? '' : 'none'; if (!on) return;
      const [x, y, z] = this.pt(t, 0, 0), b = this.b.at(t); this.el.style.transform = `translate(${x}px,${y}px) scale(${z})`; this.el.style.opacity = clamp(this.o.at(t)); this.el.style.filter = b > .15 ? `blur(${b / z}px)` : 'none';
    } };
}
const inside = (el, s) => { let x = 0, y = 0, e = el; while (e && e !== s.el) { x += e.offsetLeft; y += e.offsetTop; e = e.offsetParent; } return { x, y, w: el.offsetWidth, h: el.offsetHeight }; };

// ---------- Times ----------
const T = { web: 1.15, press1: 2.4, saved1: 3, lift1: 3.8, pile1: 4.65, look: 4.65, dim: 5.35, drag: 5.62, drop: 6.5, pile2: 7.35, dish: 7.3, press3: 8, saved3: 8.35, lift3: 8.75, pile3: 9.4, art: 9.35, press4: 9.95, saved4: 10.3, lift4: 10.7, lib: 11.45, land: 11.6,
  night: 13.2, forget: 13.35, day: 14.75, find: 14.82, back: 15.65, q1: 16.2, r1: 17.2, q2: 19.5, r2: 20.25, q3: 21.75, r3: 22.65, q4: 24.1, r4: 24.9, end: 27.1, tuck: 28.15, lock: 28.37, over: 31 };
const DURATION = T.over;

// ---------- Saving: four pages, each for a different reason ----------
const PW = 1180, PH = 760, EXT = { x: 1130, y: 11 };
const browser = (name, body, h = PH) => scene(`<div class="win web"><div class="top">${LIGHTS}<div class="url">${name}</div><div class="ext">${wisp()}</div></div>${body}
  <div class="save at" style="left:844px;top:72px;height:48px"><div class="bar"></div><div class="row"><div class="mk"><svg viewBox="-.4 -1.4 30 30"><path fill="#12233C" d="${ENSO}"/></svg>${wisp()}</div><div class="tx"><span>Saving to Somewhere</span><span>Saved to Somewhere</span></div></div></div></div>`, PW, h);
const story = (site, title, text, list, pic, h) => `<div class="page"><div><p class="site" style="margin:0 0 54px;color:#12233C">${site}</p><h1>${title}</h1><p>${text}</p>${list}</div><div class="hero" style="height:${h}px;border-radius:10px;background:#EDF0F5"><img src="../site/pics/2x/${pic}.webp" style="width:400px;height:${h}px;border-radius:10px;display:block"></div></div>`;
const CH = PW * 894 / 1440, web = browser('Perch', `<div style="height:${CH}px;background:#EDF0F5"><img class="it" src="../site/pics/2x/t-site-chair.webp" style="width:${PW}px;height:${CH}px;display:block"></div>`, 56 + CH);
web.from(590, F(420, 330), F(1.1, .8)).show(T.web, T.lift1 + .12).look(T.web, 590, 394, F(1.24, .88), sp(1.1)).look(T.web + .7, F(858, 900), F(262, 330), F(2.06, 1.86), sp(1.2)).look(T.saved1 + .3, 590, 394, F(1.24, .88), sp(.8));
const dish = browser('Weeknight suppers', story('Weeknight suppers', 'Lemon pasta in 15 minutes', 'Two lemons, one pan and whatever cheese is left. It’s on the table before the water for anything else would boil.', '<ul><li>Spaghetti <b>200 g</b></li><li>Lemons <b>2</b></li><li>Butter <b>40 g</b></li><li>Parmesan <b>60 g</b></li></ul>', 't-pasta', 435));
const art = browser('The Long Way', story('The Long Way', 'The quiet case for walking to work', 'For a year I left the car at home on Mondays. Then on Tuesdays. Here is what the extra forty minutes gave back.', '<p>The first week it rained. By the third I knew which bakery opened early, which dog waited at which gate, and how long a thought can run when nobody interrupts it.</p>', 't-walking', 406));
dish.from(F(800, 850), 380, F(1.35, 1.25)).show(T.dish, T.lift3 + .12).look(T.dish, F(800, 870), F(300, 350), F(1.72, 1.6), sp(.9));
art.from(F(800, 850), 380, F(1.35, 1.25)).show(T.art, T.lift4 + .12).look(T.art, F(800, 870), F(300, 350), F(1.72, 1.6), sp(.9));
const clicks = [[web, T.press1, T.saved1], [dish, T.press3, T.saved3], [art, T.press4, T.saved4]].map(([s, press, saved]) => { const $ = q => s.el.querySelector(q), [says, said] = s.el.querySelectorAll('.save .tx span'), [enso, smile] = s.el.querySelectorAll('.save .mk>svg'); return { s, press, saved, ext: $('.ext'), card: $('.save'), bar: $('.bar'), says, said, enso, smile }; });
const siteImg = web.el.querySelector('.it'), siteAt = { x: 0, y: 56, w: PW, h: CH, r: 0 }, dishImg = dish.el.querySelector('.hero img'), artImg = art.el.querySelector('.hero img'), dishAt = { ...inside(dishImg, dish), r: 10 }, artAt = { ...inside(artImg, art), r: 10 };

// an outfit, cut out of a page with a screenshot
const look = browser('Friday looks', `<div style="padding:44px 64px"><h1 style="font-size:58px;line-height:1;font-weight:600;letter-spacing:-.05em">What to wear on Friday</h1><div style="display:grid;grid-template-columns:repeat(3,1fr);gap:24px;margin-top:36px">${['t-fit-pink', 't-fit-khaki', 't-fit-leopard'].map(f => `<div style="height:455px;border-radius:4px;overflow:hidden;background:#EDF0F5"><img class="${f}" src="../site/pics/2x/${f}.webp" style="width:100%;display:block${f === 't-fit-khaki' ? '' : ';height:100%;object-fit:cover'}"></div>`).join('')}</div></div>`);
look.el.querySelector('.save').remove(); const fit = look.el.querySelector('.t-fit-khaki'), AR = 1372 / 1024, fw = fit.offsetWidth, rAt = { ...inside(fit, look), w: fw, h: fw * AR, r: 0 };
look.from(590, F(330, 300), F(1.1, .8)).show(T.look, T.drop + .1).look(T.look, 590, F(390, 400), F(1.3, .9), sp(.9)).look(T.dim - .1, rAt.x + fw / 2, rAt.y + rAt.h / 2 + F(-6, 60), F(1.95, 1.9), sp(1.1));

// ---------- The library ----------
const LINE = {
  all: 'M9.114 13.007c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988Zm14.108-1.999c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988ZM9.114 3.007C10.202 3.106 10.96 3.908 11 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376C3.307 10.244 3.024 9.645 3 9V5c.042-1.135.865-1.958 2-2h4ZM5.006 5.006v3.988h3.988V5.006Zm14.108-1.999C20.202 3.106 20.96 3.908 21 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624V5c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988V5.006Z',
  inbox: 'M22 18.04c-.067 1.67-1.29 2.893-2.96 2.96H4.96c-1.67-.067-2.893-1.29-2.96-2.96v-5.552c.016-.378.044-.614.174-.975l.2-.433L5.87 4.962c.38-.591.956-.925 1.657-.962h8.946c.554.029 1.064.241 1.439.661l.218.301l3.496 6.118c.235.456.352.896.374 1.408ZM8 13H4v4.96c.025.622.418 1.015 1.04 1.04h13.92c.622-.025 1.015-.418 1.04-1.04V13h-4v1.58c-.037.461-.226.861-.607 1.14c-.28.205-.482.253-.813.28H9.42c-.331-.027-.533-.075-.813-.28c-.381-.279-.57-.679-.607-1.14Zm2 1h4v-1.58l.064-.395c.2-.607.736-.975 1.356-1.025h3.857l-2.86-4.995H7.583L4.723 11H8.58c.62.05 1.156.418 1.356 1.025l.064.395Z',
  star: 'm12 19.093l-5.18 2.282l-.423.087l-.509-.117l-.411-.299l-.269-.448l-.048-.429l.57-5.632l-3.772-4.221l-.213-.375l-.046-.521l.157-.483l.344-.394l.393-.179l5.532-1.198l2.849-4.891l.291-.319l.481-.204h.508l.481.204l.291.319l2.849 4.891l5.533 1.198l.393.179l.343.394l.157.483l-.046.52l-.213.376l-3.772 4.221l.57 5.632l-.048.429l-.269.448l-.411.299l-.509.117l-.423-.087Zm7.621-9.069l-4.594-.995c-.356-.117-.44-.178-.661-.481L12 4.487L9.634 8.549c-.221.302-.305.363-.661.48l-4.594.995l3.132 3.505c.219.303.251.403.252.777l-.473 4.677l4.301-1.896c.357-.114.461-.114.818 0l4.301 1.896l-.473-4.677c.001-.374.033-.473.252-.777Z',
};
const LW = F(1120, 640), LH = F(760, 800), SX = F(212, 8), SW = LW - SX - 8, N = F(3, 2), GAP = 12, CW = (SW - 40 - GAP * (N - 1)) / N;
const lib = scene(`<div class="win lib"><div class="side">${LIGHTS}<div class="name">${wisp('#2858CC')}Somewhere</div>
  ${[['all', 'All saves'], ['inbox', 'Unsorted'], ['star', 'Favorites']].map(([i, n], k) => `<div class="r${k ? '' : ' on'}"><svg viewBox="0 0 24 24"><path d="${LINE[i]}"/></svg>${n}<b>${['', '', 7][k]}</b></div>`).join('')}
  <p>Spaces</p>${[['design', 'Websites I like', '#2858CC', 8], ['outfits', 'Outfits', '#A03468', 8], ['kitchen', 'Recipes', '#2F6B4A', 8], ['reading', 'Read later', '#2A5F94', 7], ['code', 'Code', '#6B4BA3', 3], ['ideas', 'Inspiration', '#9A5B12', 10]].map(([i, n, c, k]) => `<div class="r"><span class="i" style="--i:url(../site/icons/${i}.svg);background:${c}"></span>${n}<b>${k}</b></div>`).join('')}</div>
  <div class="sheet"><div class="bar2"><h3>All saves</h3><span class="n"></span><div class="find"><svg viewBox="0 0 24 24"><path d="M10.5 3.5a7 7 0 1 0 4.2 12.6l4.1 4.1a1 1 0 0 0 1.4-1.4l-4.1-4.1A7 7 0 0 0 10.5 3.5Zm0 2a5 5 0 1 1 0 10 5 5 0 0 1 0-10Z"/></svg><span class="q"></span><span class="k">⌘K</span></div><div class="filters">Filters</div></div><div class="grid"></div></div></div>`, LW, LH);
const MINE = ['t-walking', 't-pasta', 't-fit-khaki', 't-site-chair'], REST = SAVES.map(s => s.f.replace('.webp', '')).filter(f => !MINE.includes(f));
const LATER = [...REST.slice(13), ...REST.slice(0, 13), ...MINE];
const SETS = [[T.lib, REST], [T.land + .2, [...MINE, ...REST]], [T.night + .8, LATER], [T.r1, 't-site-chair t-site-radio t-site-type t-site-stairs t-site-coffee t-site-bowls t-site-tides t-site-price'.split(' ')],
  [T.r2, 't-pasta t-farfalle t-soup t-crepes t-bread market-box'.split(' ')], [T.r3, 't-walking t-attention t-sleep t-streets t-plants'.split(' ')], [T.r4, 't-fit-khaki t-fit-pink t-fit-denim t-fit-leopard t-fit-stripes t-fit-boots t-fit-white'.split(' ')]];
const grid = lib.el.querySelector('.grid'), cells = new Map(SAVES.map(s => { const f = s.f.replace('.webp', ''), img = add(`<img src="../site/pics/${s.f}" style="width:${CW}px;height:${CW * s.h / s.w}px">`, grid); return [f, { img, h: CW * s.h / s.w, x: null, y: null, o: new Track(0), s: new Track(.94) }]; }));
const spots = SETS.map(([t, list], n) => { // each card goes under the shortest column, as the app does it
  const cols = Array(N).fill(20), out = {};
  list.forEach((f) => { const c = cols.reduce((a, h, i) => h < cols[a] - 2 ? i : a, 0), m = cells.get(f); out[f] = { x: SX + 20 + c * (CW + GAP), y: 8 + 64 + cols[c], w: CW, h: m.h, r: 10 }; cols[c] += m.h + GAP; }); return out;
});
// Before the three land, the same columns stand higher by what is about to be added, so landing only pushes them down.
for (const f of REST) { const p = spots[1][f]; spots[0][f] = { ...p, y: p.y - MINE.reduce((a, m) => a + (spots[1][m].x === p.x ? spots[1][m].h + GAP : 0), 0) }; }
SETS.forEach(([t, list], n) => { for (const [f, m] of cells) {
  const p = spots[n][f], i = list.indexOf(f), d = t + (n ? Math.min(i, 12) * .018 : Math.min(i, 14) * .03);
  if (!p) { if (m.x) { m.o.to(t, 0, sp(.24)); m.s.to(t, .94, SOFT); } continue; }
  const x = p.x - SX, y = p.y - 72;
  if (!m.x) { m.x = new Track(x); m.y = new Track(y + (n ? 0 : 26)); m.y.to(d, y, MOVE); }
  else if (m.o.cur === 0 || n > 2 && m.y.cur > LH * .45) { // it was out of sight, so it fades in where it belongs
    if (m.o.cur) { m.o.to(t - .01, 0, sp(.01)); m.s.to(t - .01, .94, sp(.01)); } const a = t + .01; m.x.to(a, x, sp(.05)); m.y.to(a, y, sp(.05)); m.o.to(d + .1, 1, SOFT); m.s.to(d + .1, 1, MOVE); continue; }
  else { m.x.to(d, x, MOVE); m.y.to(d, y, MOVE); }
  m.o.to(d, 1, SOFT); m.s.to(d, 1, MOVE);
} });
const SM = SX + SW / 2, seeZ = F(2.04, 1.66), seeY = F((H / 2 - 34) / 2.04, (H / 2 - 40) / 1.66);
lib.from(LW / 2, F(400, 420), F(1.5, 1.72)).show(T.lib, T.night); lib.look(T.lib, LW / 2, LH / 2, F(1.3, 1.56), sp(1.2)).look(T.night - .1, LW / 2, LH / 2, F(1.16, 1.4), sp(1.2));
lib.o.to(T.back, 1, SOFT).to(T.end, 0, sp(.3)); lib.b.to(T.back, 0, SOFT).to(T.end, 14, sp(.4)); lib.z = T.end;
lib.look(T.back - .3, F(SM + 150, SM + 60), F(190, 250), F(2.3, 1.7), sp(.2)).look(T.back, F(SM + 170, SM + 70), F(150, 220), F(2.8, 1.95), sp(1)).look(T.r1 - .15, F(LW / 2, SM), F((H / 2 - 30) / 1.62, seeY), F(1.62, seeZ), sp(1.1)).look(T.q2 - .1, SM, seeY, seeZ, sp(1.1)).look(T.r4 - .25, F(LW / 2, SM), F((H / 2 - 30) / 1.62, seeY), F(1.62, seeZ), sp(1.1)).look(T.end, SM, LH / 2, F(1.3, 1.3), sp(1.1));
const count = lib.el.querySelector('.n'), field = lib.el.querySelector('.find'), words = field.querySelector('.q'), hint = field.querySelector('.k');
const QUERY = [[T.q1, .85, 'websites with big type'], [T.q2, .6, 'that lemon recipe'], [T.q3, .75, 'the article about walking'], [T.q4, .65, 'outfits with a jacket']];
const num = new Track(65).to(T.land + .3, 69, sp(.8)).to(T.night + .8, 347, sp(.05));

// ---------- The four cards that go all the way through ----------
const PILE = F([[185, 880, 300, -5], [140, 690, 190, 4], [262, 715, 205, 7]], [[235, 1215, 330, -5], [540, 1190, 200, 3], [800, 1195, 235, 6]]), END = F({ x: 960, y: 400 }, { x: 540, y: 500 });
const FAN = F([[-570, 0, 470, -4], [-140, 10, 290, 3], [225, -10, 340, -3], [610, 10, 340, 4]], [[-235, -260, 470, -4], [-215, 190, 350, 4], [265, -235, 370, 5], [225, 225, 400, -3]]);
const mid = (w, y = H / 2) => () => ({ x: W / 2, y, w, r: 26, a: 0 }), pile = i => () => ({ x: PILE[i][0], y: PILE[i][1], w: PILE[i][2], r: 12, a: PILE[i][3] }), cell = (n, f) => t => lib.box(t, spots[n][f]);
// at: where it is going and from when. cut: times it jumps rather than springs, always unseen. z: what it is in front of.
const cards = [
  { f: 't-site-chair', ar: 894 / 1440, on: [[T.lift1, T.land + 1]], cut: [], z: [[T.pile1 + .28, 11], [T.land, 30]], at: [[0, t => web.box(t, siteAt)], [T.lift1, mid(F(1180, 980))], [T.pile1, pile(0)], [T.land, cell(1, 't-site-chair')]] },
  { f: 't-fit-khaki', ar: AR, on: [[T.drop, T.land + 1]], cut: [], z: [[T.pile2 + .28, 12], [T.land, 31]], at: [[0, t => look.box(t, rAt)], [T.drop, mid(F(640, 720))], [T.pile2, pile(1)], [T.land, cell(1, 't-fit-khaki')]] },
  { f: 't-pasta', ar: 1566 / 1440, on: [[T.lift3, T.land + 1], [T.r2, T.q3 + .88]], cut: [T.r2], z: [[T.pile3 + .28, 13], [T.land, 32], [T.r2, 41], [T.q3 + .5, 20]], at: [[0, t => dish.box(t, dishAt)], [T.lift3, mid(F(680, 700))], [T.pile3, pile(2)], [T.land, cell(1, 't-pasta')], [T.r2, cell(4, 't-pasta')], [T.r2 + .15, mid(F(730, 800), F(618, 720))], [T.q3 + .25, cell(4, 't-pasta')]] },
  { f: 't-walking', ar: 1460 / 1440, on: [[T.lift4, T.land + 1], [T.r3, T.q4 + .83]], cut: [T.r3], z: [[T.land, 33], [T.r3, 42], [T.q4 + .5, 21]], at: [[0, t => art.box(t, artAt)], [T.lift4, mid(F(720, 720))], [T.land, cell(1, 't-walking')], [T.r3, cell(5, 't-walking')], [T.r3 + .15, mid(F(760, 800), F(618, 720))], [T.q4 + .25, cell(5, 't-walking')]] },
];
// At the end they stand side by side, then tuck themselves away behind Wisp.
cards.forEach((c, i) => { const [x, y, w, a] = FAN[i], back = T.end - .01; c.on.push([T.end, T.over]); c.cut.push(back); c.z.push([T.end, i === 1 ? 50 : 46 + i]);
  c.at.push([back, cell(6, 't-fit-khaki')], [T.end, () => ({ x: W / 2 + x, y: H / 2 + y, w, r: 20, a })], [T.tuck + i * .05, () => ({ x: END.x, y: END.y + 34, w: 64, r: 10, a: [-14, 8, -6, 12][i] })]);
  c.el = add(`<div class="card at"><img src="../site/pics/2x/${c.f}.webp"></div>`); c.grid = cells.get(c.f).img; });
function fly(c, i, t) {
  const on = c.on.some(([a, b]) => t >= a && t < b); c.el.style.display = on ? '' : 'none'; c.grid.style.visibility = on ? 'hidden' : ''; if (!on) return;
  let prev = c.at[0][1](t), v = { ...prev };
  for (const [ti, f] of c.at.slice(1)) { const k = c.cut.includes(ti) ? +(t >= ti) : step(t - ti, MOVE), next = f(t); for (const n in v) v[n] += (next[n] - prev[n]) * k; prev = next; }
  const big = clamp((v.w - lib.pt(t, 0, 0)[2] * CW) / 200), h = v.w * c.ar, m = Math.max(big, t < T.land || t > T.end ? .6 : 0);
  let z = 40; for (const [ti, n] of c.z) if (t >= ti) z = n;
  const s = c.el.style; s.zIndex = z; s.width = v.w + 'px'; s.height = h + 'px'; s.borderRadius = Math.max(0, v.r) + 'px'; s.transform = `translate(${v.x - v.w / 2}px,${v.y - h / 2}px) rotate(${v.a}deg)`;
  s.boxShadow = `0 0 0 1px rgb(18 35 60/.09),0 ${50 * m}px ${100 * m}px ${-24 * m}px rgb(18 35 60/${.42 * m}),0 ${14 * m}px ${30 * m}px ${-10 * m}px rgb(18 35 60/${.2 * m})`;
  s.opacity = t > T.end ? 1 - clamp((t - T.tuck - .34 - .05 * i) / .12) : 1;
}

// ---------- Over everything ----------
const veil = add('<div class="layer" style="background:#fff;z-index:35"></div>'); veil.style.cssText += `;width:${W}px;height:${H}px`;
const shade = add('<div class="layer sel" style="z-index:25"></div>'), flash = add('<div class="layer" style="background:#fff;z-index:45"></div>');
const big = (s, size, c = '#12233C') => { const e = add(`<div class="word" style="font-size:${size}px;color:${c};z-index:60">${s}</div>`); return e; };
const titles = [[big('Save it', F(250, 210)), .12, T.web - .02], [big('Forget about it', F(230, 150), '#fff'), T.forget, T.day - .05], [big('Find it', F(250, 210)), T.find, T.back - .02]];
const arrow = add(`<svg class="layer" style="z-index:70;overflow:visible;width:44px;height:44px;transform-origin:0 0;filter:drop-shadow(0 3px 5px rgb(0 0 0/.3))" viewBox="0 0 24 24"><path d="M1 1v17.6l4.5-4.2 2.9 6.9 3.3-1.4-2.9-6.7h6.1Z" fill="#000" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>`);
const cross = add(`<svg class="layer" style="z-index:70;width:52px;height:52px;overflow:visible" viewBox="-13 -13 26 26"><path d="M0-11V11M-11 0H11" stroke="#fff" stroke-width="3.4"/><path d="M0-11V11M-11 0H11" stroke="#000" stroke-width="1.3"/></svg>`);
const ring = add('<div class="layer" style="z-index:69;border-radius:50%;background:#12233C"></div>');
const who = add(`<div class="at" style="z-index:55;width:${F(260, 240)}px;height:${F(260, 240)}px">${wisp()}</div>`), name = big('Somewhere', F(190, 168)), line = big('Coming to Mac and Windows', F(50, 50)); line.style.letterSpacing = '-.03em';
// The pointer, in the coordinates of the window it is over.
for (const [i, k] of clicks.entries()) { const from = i ? T.press1 : 0, d = i ? .5 : .85; k.x = new Track(i ? 1010 : F(1000, 760)).to(k.press - d, EXT.x + 15, sp(i ? .55 : .95)).to(k.press + .45, EXT.x - 50, sp(1.1)); k.y = new Track(i ? 260 : 620).to(k.press - d, EXT.y + 15, sp(i ? .6 : 1.05)).to(k.press + .45, EXT.y + 210, sp(1.1)); }
const cxs = new Track(rAt.x + fw + 160).to(T.look + .25, rAt.x - 1, HAND).to(T.drag, rAt.x + fw, sp(.82)), cys = new Track(rAt.y + rAt.h + 60).to(T.look + .25, rAt.y - 1, HAND).to(T.drag + .04, rAt.y + rAt.h, sp(.82));
const fade = (e, o, b, x, y, s = 1) => { e.style.display = o < .004 ? 'none' : ''; e.style.opacity = clamp(o); e.style.filter = b > .15 ? `blur(${b}px)` : 'none'; e.style.transform = `translate(${x}px,${y}px) translate(-50%,-50%) scale(${s})`; };

function seek(t) {
  t = clamp(t, 0, DURATION - 1e-4);
  const night = clamp(step(t - T.night, sp(.6)) - step(t - T.day, sp(.4))); stage.style.background = `rgb(${BG.map((c, i) => Math.round(mix(c, NIGHT[i], night))).join()})`;
  for (const s of [web, look, dish, art]) { s.el.style.zIndex = 10; s.draw(t); }
  lib.el.style.zIndex = 5; lib.draw(t); if (t > T.night + .6 && t < T.back) lib.el.style.display = 'none';
  // the browser button, and the card that says it worked
  let held = null; for (const k of clicks) {
    const { press: at, saved } = k; if (t < k.s.a || t > k.s.z + .6) continue; k.p = step(t - at + .07, sp(.16)) - step(t - at - .07, sp(.3)); if (t < k.s.z + .15) held = k;
    k.ext.style.transform = `scale(${1 - k.p * .16})`; k.ext.style.background = `rgb(18 35 60/${clamp(step(t - at + .3, sp(.25)) - step(t - at - .7, sp(.3))) * .1})`;
    const pop = step(t - at - .08, sp(.34, .9)), ok = step(t - saved, sp(.3)), off = clamp((t - saved) / .15), into = step(t - saved - .1, sp(.3));
    k.card.style.opacity = clamp(pop * 1.2); k.card.style.transform = `translateY(${(1 - pop) * -14}px)`; k.enso.style.transform = `rotate(${(t - at) * 420}deg) scale(${1 + .5 * ok})`; k.enso.style.opacity = 1 - ok;
    k.smile.style.opacity = ok; k.smile.style.transform = `scale(${mix(.5, 1, step(t - saved, sp(.34, .7)))})`; hop(k.smile, t - saved - .05);
    k.says.style.opacity = 1 - off; k.says.style.transform = `translateY(${-6 * off}px)`; k.said.style.opacity = into; k.said.style.transform = `translateY(${(1 - into) * 6}px)`; k.bar.style.transform = `scaleX(${clamp((t - saved) / 3)})`;
  }
  siteImg.style.visibility = t >= T.lift1 ? 'hidden' : ''; fit.style.visibility = t >= T.drop ? 'hidden' : ''; dishImg.style.visibility = t >= T.lift3 ? 'hidden' : ''; artImg.style.visibility = t >= T.lift4 ? 'hidden' : '';
  // the screenshot
  const d = clamp(step(t - T.dim, sp(.3)) - step(t - T.drop, sp(.3))), sel = t >= T.drag - .02 && t < T.drop + .5; shade.style.display = d > .004 ? '' : 'none';
  if (d > .004) { const k = t < T.drop ? t : T.drop, [ax, ay] = look.pt(t, rAt.x, rAt.y), [bx, by] = look.pt(t, Math.max(cxs.at(k), rAt.x), Math.max(cys.at(k), rAt.y)); shade.style.cssText += `;transform:translate(${ax}px,${ay}px);width:${sel ? bx - ax : 0}px;height:${sel ? by - ay : 0}px;box-shadow:0 0 0 ${sel ? 2 : 0}px rgb(255 255 255/${d}),0 0 0 6000px rgb(0 0 0/${.3 * d})`; }
  // the library
  if (lib.el.style.display !== 'none') {
    const m = Math.round(num.at(t)); count.textContent = m; const [all, un] = lib.el.querySelectorAll('.r b'); all.textContent = m; un.textContent = m > 100 ? 12 : m - 62;
    let said = ''; for (const [a, d, s] of QUERY) if (t >= a) said = s.slice(0, Math.floor(clamp((t - a) / d) * s.length + 1e-6)); const on = t > T.q1 - .35; words.innerHTML = said ? said + '<i class="caret" style="height:17px;width:1.5px;vertical-align:-3px"></i>' : on ? '<i class="caret" style="height:17px;width:1.5px;vertical-align:-3px;margin:0 2px 0 0"></i><span style="color:#566377">Search saves</span>' : '<span style="color:#566377">Search saves</span>';
    hint.style.opacity = on ? 0 : 1; field.style.boxShadow = `inset 0 0 0 1.5px rgb(18 35 60/${clamp(step(t - T.q1 + .35, sp(.3)))})`; field.style.background = on ? '#fff' : '#F7F8FA'; if (t >= T.r1) count.textContent = SETS[t >= T.r4 ? 6 : t >= T.r3 ? 5 : t >= T.r2 ? 4 : 3][1].length;
    for (const [, c] of cells) { const o = clamp(c.o.at(t)), y = c.y.at(t); if (o < .004 || y > LH) { c.img.style.display = 'none'; continue; } const s = c.img.style; s.display = ''; s.opacity = o; s.transform = `translate(${c.x.at(t)}px,${y}px) scale(${c.s.at(t)})`; }
  }
  cards.forEach((c, i) => fly(c, i, t));
  // the best match is brought forward and the rest step back, below the search field
  const v = clamp(step(t - T.r2 - .15, SOFT) - step(t - T.q3 - .2, sp(.35)) + step(t - T.r3 - .15, SOFT) - step(t - T.q4 - .2, sp(.35))) * .74, [vx, vy, vz] = lib.pt(t, SX, 73), [, vb] = lib.pt(t, 0, LH - 8);
  veil.style.opacity = v; veil.style.display = v > .004 ? '' : 'none'; veil.style.transform = `translate(${vx}px,${vy}px)`; veil.style.width = SW * vz + 'px'; veil.style.height = vb - vy + 'px'; veil.style.borderRadius = `0 0 ${12 * vz}px ${12 * vz}px`;
  // the shutter
  const fl = t >= T.drop ? 1 - clamp((t - T.drop) / .28) : 0, r = cards[1].el.style; flash.style.display = fl ? '' : 'none'; if (fl) { flash.style.transform = r.transform; flash.style.transformOrigin = '50% 50%'; flash.style.width = r.width; flash.style.height = r.height; flash.style.borderRadius = r.borderRadius; flash.style.opacity = fl * .85; }
  // pointers
  arrow.style.display = ring.style.display = 'none'; if (held) { const { s, press: at, x, y, p } = held, [ax, ay] = s.pt(t, x.at(t), y.at(t)), ao = clamp((t - s.a - .25) / .2) * (1 - clamp((t - s.z + .12) / .15)); if (ao > .004) { arrow.style.display = ''; arrow.style.opacity = ao; arrow.style.transform = `translate(${ax}px,${ay}px) scale(${(1 - p * .12) * F(1.25, 1.2)})`; }
    const rp = clamp((t - at) / .45), rs = 20 + 90 * (1 - (1 - rp) ** 3); if (rp > 0 && rp < 1) { const [ex, ey] = s.pt(t, EXT.x + 17, EXT.y + 17); ring.style.cssText += `;display:block;width:${rs}px;height:${rs}px;opacity:${.2 * (1 - rp)};transform:translate(${ex - rs / 2}px,${ey - rs / 2}px)`; } }
  const [hx, hy] = look.pt(t, cxs.at(t), cys.at(t)), co = clamp((t - T.look - .25) / .2) * (1 - clamp((t - T.drop - .05) / .12)); cross.style.display = co > .004 ? '' : 'none'; cross.style.opacity = co; cross.style.transform = `translate(${hx - 26}px,${hy - 26}px)`;
  // words
  for (const [e, a, b] of titles) { const k = swap(t, a, b); fade(e, k.o, k.b * 1.6, W / 2, H / 2 + (1 - k.e) * 46 - k.x * 30, mix(.97, 1, k.e) + clamp((t - a) / 2) * .015); }
  // the end
  const w = step(t - T.lock + .12, sp(.5, .74)); who.style.display = w > .01 ? '' : 'none'; const ws = F(260, 240); who.style.transform = `translate(${END.x - ws / 2}px,${END.y - ws / 2}px) scale(${Math.max(0, w)})`; hop(who.firstChild, t - T.lock - .3);
  const a = swap(t, T.lock + .2), b = swap(t, T.lock + .5); fade(name, a.o, a.b * 1.4, W / 2, END.y + F(250, 235) + (1 - a.e) * 40); fade(line, b.o, b.b, W / 2, END.y + F(390, 365) + (1 - b.e) * 24);
}
Object.assign(window, { seek, DURATION, T, ready: Promise.all([document.fonts.load('500 20px "Instrument Sans"'), ...[...document.images].map(i => i.decode().catch(() => {}))]) });

if (!q.has('still')) { // live, looped, fitted to the window
  const fit = () => { const k = Math.min(innerWidth / W, innerHeight / H); stage.style.transform = `translate(${(innerWidth - W * k) / 2}px,${(innerHeight - H * k) / 2}px) scale(${k})`; }; fit(); addEventListener('resize', fit);
  let t = 0, last = 0, play = true; const loop = n => { if (play && last) t = (t + (n - last) / 1000) % DURATION; last = n; seek(t); requestAnimationFrame(loop); }; ready.then(() => requestAnimationFrame(loop));
  addEventListener('keydown', e => { if (e.key === ' ') play = !play; if (e.key === 'ArrowRight') t = (t + .1) % DURATION; if (e.key === 'ArrowLeft') t = Math.max(0, t - .1); });
}
