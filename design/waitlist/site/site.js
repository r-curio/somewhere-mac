// Where sign-ups go: an address that takes a POST of {"email": "…"} as JSON and answers 2xx.
// While this is empty the form only pretends, and only on a preview. On a real site it says it isn't open yet.
const WAITLIST_URL = '';

const $ = id => document.getElementById(id), $$ = s => [...document.querySelectorAll(s)];
const still = matchMedia('(prefers-reduced-motion: reduce)').matches, root = document.documentElement;
const preview = !location.hostname || 'claude' in window || /^(localhost|127\.|\[::1\])|(^|\.)claude(usercontent)?\.(ai|com)$/.test(location.hostname);

// ---------- Waitlist ----------
const TICK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.6 4.6L19.2 7.4"/></svg><span>Your spot is saved</span>';
const forms = $$('.waitlist');
for (const form of forms) {
  const input = form.elements.email, why = form.querySelector('.why');
  const no = text => { why.textContent = text; form.classList.remove('no'); void form.offsetWidth; form.classList.add('no', 'bad'); input.setAttribute('aria-invalid', 'true'); input.focus(); dispatchEvent(new Event('refused')); };
  input.addEventListener('input', () => { form.classList.remove('bad'); input.removeAttribute('aria-invalid'); });
  form.addEventListener('submit', async e => {
    e.preventDefault(); if (form.classList.contains('busy')) return;
    const email = input.value.trim();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) return no(email ? 'That email doesn’t look right' : 'Type your email first');
    if (!WAITLIST_URL && !preview) return no('The list isn’t open yet. Try again soon');
    form.classList.add('busy');
    try {
      const wait = new Promise(r => setTimeout(r, 500));
      if (WAITLIST_URL && !form.elements.website.value) { const r = await fetch(WAITLIST_URL, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email }) }); if (!r.ok) throw new Error(r.status); }
      await wait;
      for (const f of forms) { const done = f.querySelector('.done'); f.reset(); f.classList.remove('bad'); f.classList.add('in'); if (f === form) { done.tabIndex = -1; done.innerHTML = TICK; done.focus({ preventScroll: true }); } else { done.removeAttribute('role'); done.innerHTML = TICK; } }
      dispatchEvent(new Event('joined'));
    } catch { no('That didn’t go through. Try again'); } finally { form.classList.remove('busy'); }
  });
}

const ease = 'power3.out';

// ---------- The library window ----------
const LINE = {
  all: 'M9.114 13.007c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988Zm14.108-1.999c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988ZM9.114 3.007C10.202 3.106 10.96 3.908 11 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376C3.307 10.244 3.024 9.645 3 9V5c.042-1.135.865-1.958 2-2h4ZM5.006 5.006v3.988h3.988V5.006Zm14.108-1.999C20.202 3.106 20.96 3.908 21 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624V5c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988V5.006Z',
  inbox: 'M22 18.04c-.067 1.67-1.29 2.893-2.96 2.96H4.96c-1.67-.067-2.893-1.29-2.96-2.96v-5.552c.016-.378.044-.614.174-.975l.2-.433L5.87 4.962c.38-.591.956-.925 1.657-.962h8.946c.554.029 1.064.241 1.439.661l.218.301l3.496 6.118c.235.456.352.896.374 1.408ZM8 13H4v4.96c.025.622.418 1.015 1.04 1.04h13.92c.622-.025 1.015-.418 1.04-1.04V13h-4v1.58c-.037.461-.226.861-.607 1.14c-.28.205-.482.253-.813.28H9.42c-.331-.027-.533-.075-.813-.28c-.381-.279-.57-.679-.607-1.14Zm2 1h4v-1.58l.064-.395c.2-.607.736-.975 1.356-1.025h3.857l-2.86-4.995H7.583L4.723 11H8.58c.62.05 1.156.418 1.356 1.025l.064.395Z',
  star: 'm12 19.093l-5.18 2.282l-.423.087l-.509-.117l-.411-.299l-.269-.448l-.048-.429l.57-5.632l-3.772-4.221l-.213-.375l-.046-.521l.157-.483l.344-.394l.393-.179l5.532-1.198l2.849-4.891l.291-.319l.481-.204h.508l.481.204l.291.319l2.849 4.891l5.533 1.198l.393.179l.343.394l.157.483l-.046.52l-.213.376l-3.772 4.221l.57 5.632l-.048.429l-.269.448l-.411.299l-.509.117l-.423-.087Zm7.621-9.069l-4.594-.995c-.356-.117-.44-.178-.661-.481L12 4.487L9.634 8.549c-.221.302-.305.363-.661.48l-4.594.995l3.132 3.505c.219.303.251.403.252.777l-.473 4.677l4.301-1.896c.357-.114.461-.114.818 0l4.301 1.896l-.473-4.677c.001-.374.033-.473.252-.777Z',
};
const SPACES = [
  ['Websites I like', 'design', '#2858CC', 't-site-chair t-site-type t-site-radio t-site-bowls t-site-price t-site-coffee t-site-stairs t-site-tides'],
  ['Outfits', 'outfits', '#A03468', 't-fit-khaki t-fit-pink t-fit-leopard t-fit-stripes t-fit-boots t-fit-denim t-fit-shades t-fit-white'],
  ['Recipes', 'kitchen', '#2F6B4A', 't-pasta t-farfalle t-crepes t-bread t-soup market-box t-espresso two-scoops-on-pink'],
  ['Read later', 'reading', '#2A5F94', 't-walking t-sleep t-streets t-plants t-tides t-attention t-books'],
  ['Code', 'code', '#6B4BA3', 't-code-debounce t-code-commit t-code-grid'],
  ['Inspiration', 'ideas', '#9A5B12', 'the-modern-poster-will-bradley shell-shaped-stairwell tile-one-flower orange-over-teal ink-in-water t-violet see-america triangular-facade-panels potter-s-shelves t-teal'],
].map(([name, icon, color, f]) => ({ name, icon, color, items: f.split(' ') }));
const UNSORTED = 't-post t-words t-armchair t-stairs new-zealand-line one-red-boat'.split(' ');
const FIRST = 't-site-chair t-fit-khaki t-pasta t-walking t-code-debounce t-fit-pink t-site-type t-site-bowls t-farfalle t-sleep t-site-radio t-fit-leopard shell-shaped-stairwell t-plants t-site-price t-fit-stripes t-crepes the-modern-poster-will-bradley t-site-coffee t-dickinson'.split(' ');
const PLACES = [
  { name: 'All saves', line: 'all', items: [...new Set([...FIRST, ...SPACES.flatMap(s => s.items), ...UNSORTED, 't-seneca', 'one-red-boat'])] },
  { name: 'Unsorted', line: 'inbox', items: UNSORTED },
  { name: 'Favorites', line: 'star', items: 't-site-type t-pasta t-fit-pink shell-shaped-stairwell t-walking t-dickinson t-site-bowls'.split(' ') },
  ...SPACES,
];
const grid = $('grid'), shots = new Map(PLACES[0].items.map(f => {
  const s = SAVES.find(s => s.f === f + '.webp'), img = new Image(s.w, s.h); img.alt = s.t; img.src = 'pics/' + s.f; img.decoding = 'async'; grid.append(img); return [f, { img, r: s.h / s.w }];
}));
let at = PLACES[0];
function lay(quiet) { // each card goes under the shortest column, as the app does it
  const W = grid.clientWidth, n = W > 860 ? 4 : W > 520 ? 3 : 2, gap = 12, w = (W - gap * (n - 1)) / n, cols = Array(n).fill(0), to = new Map();
  for (const f of at.items) { const c = cols.reduce((a, h, i) => h < cols[a] - 2 ? i : a, 0); to.set(f, [c * (w + gap), cols[c]]); cols[c] += w * shots.get(f).r + gap; }
  grid.classList.toggle('now', !!quiet);
  for (const [f, { img, r }] of shots) {
    img.style.width = w + 'px'; img.style.height = w * r + 'px'; const p = to.get(f), was = img.classList.contains('off');
    img.ariaHidden = p ? null : 'true';
    if (!p) { img.classList.add('off'); if (img.dataset.p) img.style.transform = `${img.dataset.p} scale(.96)`; continue; }
    const t = `translate(${p[0]}px,${p[1]}px)`;
    if (was && !quiet) { img.style.transition = 'none'; img.style.transform = t + ' scale(.94)'; void img.offsetWidth; img.style.transition = ''; }
    img.dataset.p = t; img.style.transform = t; img.classList.remove('off');
  }
  if (quiet) requestAnimationFrame(() => requestAnimationFrame(() => grid.classList.remove('now')));
}
const rows = $('rows'), count = $('count'), num = { v: at.items.length };
rows.innerHTML = PLACES.map((p, i) => `${i === 3 ? '<p>Spaces</p>' : ''}<button type="button" aria-pressed="${!i}">${p.line ? `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${LINE[p.line]}"/></svg>` : `<span class="i" style="--i:url(icons/${p.icon}.svg);background:${p.color}"></span>`}${p.name}<b>${p.items.length}</b></button>`).join('');
count.textContent = num.v;
[...rows.querySelectorAll('button')].forEach((b, i, all) => b.addEventListener('click', () => {
  if (at === PLACES[i]) return; at = PLACES[i]; all.forEach(x => x.setAttribute('aria-pressed', x === b));
  $('where').textContent = at.name; gsap.to(num, { v: at.items.length, duration: still ? 0 : .3, snap: { v: 1 }, overwrite: true, onUpdate: () => count.textContent = num.v }); lay();
  if (rows.scrollWidth > rows.clientWidth) rows.scrollTo({ left: b.offsetLeft - rows.offsetLeft - (rows.clientWidth - b.offsetWidth) / 2, behavior: still ? 'auto' : 'smooth' });
}));
let wide = 0; new ResizeObserver(() => { if (grid.clientWidth !== wide) { wide = grid.clientWidth; lay(true); } }).observe(grid);


// ---------- The film plays while it is on screen, until you pause it ----------
{
  const frame = $('film'), v = frame.querySelector('video'), b = frame.querySelector('button'); let wanted = !still, near = false;
  v.controls = false; v.muted = true; b.hidden = false; if (matchMedia('(max-width: 700px)').matches) v.poster = 'film/poster-phone.jpg';
  const say = () => { const on = !v.paused; frame.classList.toggle('on', on); b.setAttribute('aria-label', on ? 'Pause the film' : 'Play the film'); };
  const go = () => near && wanted ? v.play().catch(() => {}) : v.pause(); v.addEventListener('play', say); v.addEventListener('pause', say);
  b.addEventListener('click', () => { wanted = v.paused; near = true; go(); });
  new IntersectionObserver(([e]) => { near = e.isIntersecting; go(); }, { threshold: .3 }).observe(frame);
}

// ---------- Questions open and close without a jump ----------
for (const d of $$('details')) {
  const body = d.querySelector('div'); let run;
  d.firstElementChild.addEventListener('click', e => {
    e.preventDefault(); const opening = !d.classList.contains('open'), from = d.open ? body.offsetHeight : 0; run?.cancel();
    d.classList.toggle('open', opening); d.open = true; const to = opening ? body.scrollHeight : 0;
    run = body.animate({ height: [from + 'px', to + 'px'], opacity: opening ? [from ? 1 : 0, 1] : [1, 0] }, { duration: still ? 1 : opening ? 280 : 220, easing: 'cubic-bezier(.2,.8,.2,1)' });
    run.onfinish = () => { d.open = d.classList.contains('open'); };
  });
}

// ---------- Sections come up as they are reached ----------
const rise = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('seen'); rise.unobserve(e.target); } }), { rootMargin: '0px 0px -12% 0px' });
$$('.place .top > *, .app, .yours h2, .yours dl > div, .asked h2, .end h2').forEach(el => { el.classList.add('rise'); rise.observe(el); });

// ---------- Wisp looks at the pointer, hops when you join ----------
const ghost = $('ghost'), eyes = ghost.querySelector('.eyes'), look = ghost.querySelector('.look'), mark = ghost.querySelector('.mark'), body = ghost.querySelector('.body');
if (!still) {
  const lx = gsap.quickTo(look, 'x', { duration: .5, ease }), ly = gsap.quickTo(look, 'y', { duration: .5, ease });
  let near = false, blink;
  new IntersectionObserver(([e]) => { near = e.isIntersecting; clearTimeout(blink); if (near) wink(); }).observe(ghost);
  const wink = () => { blink = setTimeout(() => { gsap.to(eyes, { scaleY: .08, duration: .07, yoyo: true, repeat: 1 }); wink(); }, 2600 + Math.random() * 2600); };
  addEventListener('pointermove', e => { if (!near) return; const r = ghost.getBoundingClientRect(), x = e.clientX - r.left - r.width * .55, y = e.clientY - r.top - r.height * .4, d = Math.hypot(x, y) || 1, k = Math.min(1, d / 260); lx(x / d * 4.5 * k); ly(y / d * 4 * k); }, { passive: true });
  addEventListener('joined', () => gsap.timeline().to(body, { scaleY: .9, scaleX: 1.05, duration: .12 }).to(body, { y: -16, scaleY: 1.05, scaleX: .97, duration: .24, ease: 'power2.out' }).to(body, { y: 0, scaleY: .94, scaleX: 1.04, duration: .2, ease: 'power2.in' }).to(body, { scaleX: 1, scaleY: 1, duration: .5, ease: 'elastic.out(1,.5)' }).fromTo(mark, { rotation: 0 }, { rotation: 18, duration: .14, yoyo: true, repeat: 3, ease: 'sine.inOut' }, .14));
  addEventListener('refused', () => gsap.fromTo(look, { x: -5 }, { keyframes: { x: [0, -5, 5, -4, 0] }, duration: .5 }));
}
