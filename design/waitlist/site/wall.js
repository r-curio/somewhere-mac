// The wall of saves and the search box over it.
// The app finds things with a model that runs on the computer. This page only imitates that with word matching,
// so ABOUT lists what each picture shows, in the words people reach for. The drawn cards carry theirs in saves.js.
const ABOUT = {
  'bike-against-a-pale-wall': 'bicycle cycle black wall wood floor',
  'birds-green-sky': 'bird flying flock green',
  'coffee-on-red': 'cup mug drink red background',
  'floor-to-ceiling-shelves': 'library books bookcase',
  'haworthia-in-a-white-cube': 'plant succulent cactus pot white',
  'ink-in-water': 'smoke cloud blue purple pink paint',
  'market-box': 'vegetables fruit food colorful oranges',
  'new-zealand-line': 'old travel poster big ship boat cruise',
  'one-red-boat': 'small boat sea alone teal water',
  'orange-over-teal': 'painting abstract paint colorful brush',
  'see-america': 'old travel poster desert red rock arch canyon',
  'patterned-bowls-on-pink': 'ceramic bowl stack blue',
  'pink-fog-yellow-lines': 'road mist pink empty',
  'potter-s-shelves': 'ceramics pots vases clay',
  'praia-do-camilo': 'beach portugal cliffs sea',
  'red-carpet-hexagonal-stairs': 'chandelier hotel fancy red stairs staircase',
  'shell-shaped-stairwell': 'spiral stairs staircase seashell snail white swirl',
  'stationery-set-on-yellow': 'pencil notebook desk yellow',
  'the-modern-poster-will-bradley': 'peacock feathers woman art nouveau blue',
  'tile-one-flower': 'blue portuguese tile pattern flower',
  'triangular-facade-panels': 'purple blue building triangles pattern',
  'two-scoops-on-pink': 'ice cream cone hand summer pink',
  'white-houses-above-the-sea-santorini': 'greece island village holiday',
  'yellow-brick': 'wall yellow texture',
  'yellow-shell-chair-corner-of-a-table': 'chair plastic eames seat yellow',
};
// What the page types by itself until someone takes over. On phones, only the ones that fit in the box.
const TRY = ['yellow website with the chair', 'the lemon pasta', 'outfit with white sneakers', 'that article about not sleeping', 'how to undo a commit', 'pricing page with three columns', 'the pink coat', 'a staircase like a seashell', 'the crepe recipe'];

const $ = id => document.getElementById(id), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const canvas = $('wall'), stage = canvas.parentElement, form = $('ask'), q = $('q'), said = $('said'), miss = $('miss');
const phone = () => stage.clientWidth <= 820;
const pic = f => 'pics/' + f, sharp = f => f.startsWith('t-') ? 'pics/2x/' + f : null;

// ---------- Search ----------
const KINDS = new Set(['website', 'outfit', 'code', 'article', 'quote', 'note', 'recipe', 'video', 'post', 'link', 'pdf', 'screenshot']);
const SKIP = new Set('a an the that this one with of in on at like and or from but by some i it was is to my for about where there what when did how thing things you your me not who had does want again saved save somewhere find know something anything'.split(' '));
const stem = w => w.replace(/(ies)$/, 'y').replace(/(?<=..)(ing|s)$/, '');
const words = text => text.toLowerCase().replace(/[^a-z0-9 ]/g, ' ').split(/\s+/).filter(Boolean);
const index = SAVES.map(s => ({ s, kind: stem((s.k || '').toLowerCase()), title: words(s.t).map(stem), tags: words((s.g || []).join(' ')).map(stem), about: words(s.about || ABOUT[s.f.replace('.webp', '')] || '').map(stem) }));
function search(text) {
  const asked = words(text).filter(w => !SKIP.has(w)).map(stem);
  let best = null, top = 0;
  for (const i of index) {
    const all = [...i.title, ...i.tags, ...i.about];
    const score = asked.reduce((n, w) => n + (w === i.kind ? .6 : 0) + (KINDS.has(w) ? 0 : Math.max(i.title.includes(w) ? 2.2 : 0, i.about.includes(w) ? 2 : 0, i.tags.includes(w) ? 1.6 : 0, w.length > 3 && all.some(x => x.startsWith(w)) ? 1 : 0)), 0);
    if (score > top) { top = score; best = i.s; }
  }
  return best;
}

// ---------- The wall ----------
const RAD = 10, ROWS = 5, H = 1.62, GAP = .2;
const vert = `uniform float uBend;uniform vec2 uSize;varying vec2 vUv;varying float vSide;void main(){vUv=uv;vec3 p=position;p.xy*=uSize;float a=p.x/${RAD.toFixed(1)};vec3 b=vec3(sin(a)*${RAD.toFixed(1)},p.y,${RAD.toFixed(1)}-cos(a)*${RAD.toFixed(1)});p=mix(p,b,uBend);vec4 w=modelViewMatrix*vec4(p,1.);vSide=w.x/-w.z;gl_Position=projectionMatrix*w;}`;
const frag = `uniform sampler2D map;uniform vec2 uSize;uniform float uDim,uFade,uShow;varying vec2 vUv;varying float vSide;void main(){vec2 p=(vUv-.5)*uSize;float rr=.09;vec2 q=abs(p)-uSize*.5+rr;float d=length(max(q,0.))+min(max(q.x,q.y),0.)-rr;float a=1.-smoothstep(-fwidth(d),fwidth(d)*.4,d);vec3 c=texture2D(map,vUv).rgb;c=mix(c,vec3(.80,.84,.89),smoothstep(-.02,-.008,d)*smoothstep(.7,.95,dot(c,vec3(.3,.6,.1)))*.7);float g=dot(c,vec3(.3,.6,.1));c=mix(c,vec3(g),uDim*.75);c=mix(c,vec3(1.),uDim*.72);c=mix(c,vec3(1.),uFade*smoothstep(.42,1.15,abs(vSide))*.9);gl_FragColor=vec4(c,a*uShow);}`;
const norm = a => Math.atan2(Math.sin(a), Math.cos(a));

async function makeWall() {
  const T = await import('./vendor/three.module.min.js');
  const r = new T.WebGLRenderer({ canvas, antialias: true });
  r.setPixelRatio(Math.min(devicePixelRatio, 2)); r.setClearColor('#fff');
  const scene = new T.Scene(), cam = new T.PerspectiveCamera(46, 1, .1, 80), wall = new T.Group(); scene.add(wall);
  const loader = new T.TextureLoader(), texs = {};
  const load = url => texs[url] ||= loader.loadAsync(url).then(t => { t.colorSpace = T.NoColorSpace; t.anisotropy = 8; return t; });

  // Fill each row until it meets itself, in an order that looks shuffled but is the same every time.
  const plane = new T.PlaneGeometry(1, 1, 24, 1), tiles = [];
  const order = SAVES.map((s, i) => [s, Math.sin(i * 91.7) * 1e4 % 1]).sort((a, b) => a[1] - b[1]).map(x => x[0]);
  let n = 0;
  for (let y = 0; y < ROWS; y++) {
    let a = y * .31; const end = a + Math.PI * 2, row = [];
    while (true) { const s = order[n++ % order.length], h = H * (y % 2 ? 1 : .94), w = Math.min(h * s.w / s.h, 3.9); if (a + (w + GAP) / RAD > end) break; row.push([s, a + w / 2 / RAD, w, h]); a += (w + GAP) / RAD; }
    const slack = (end - a) / row.length;
    row.forEach(([s, at, w, h], i) => {
      const m = new T.ShaderMaterial({ vertexShader: vert, fragmentShader: frag, transparent: true, uniforms: { map: { value: null }, uSize: { value: new T.Vector2(w, h) }, uDim: { value: 0 }, uFade: { value: 1 }, uBend: { value: 1 }, uShow: { value: 0 } } });
      const o = new T.Mesh(plane, m), A = norm(at + slack * i), top = ((ROWS - 1) / 2 - y) * (H + GAP);
      o.position.set(Math.sin(A) * RAD, top, -Math.cos(A) * RAD); o.rotation.y = -A; o.frustumCulled = false; o.visible = false; o.userData = { s, A, y: top, u: m.uniforms };
      wall.add(o); tiles.push(o);
    });
  }
  // Cards in view load first, and each one appears once its picture is there.
  tiles.sort((a, b) => Math.abs(a.userData.A) - Math.abs(b.userData.A)).forEach((o, i) => load(pic(o.userData.s.f)).then(t => {
    const u = o.userData.u; u.map.value = t; o.visible = true;
    gsap.to(u.uShow, { value: 1, duration: still ? .3 : .8, delay: still ? 0 : Math.min(i * .012, .5) });
  }, () => {}));
  if (!still) gsap.from(wall.scale, { x: 1.18, z: 1.18, duration: 1.8, ease: 'power3.out' });

  const view = { a: 0, v: still ? 0 : .035, held: false }; let found = null, lift = 1.55, near = 2.4;
  function fit() {
    const w = stage.clientWidth, h = stage.clientHeight, p = phone();
    r.setSize(w, h, false); cam.aspect = w / h; cam.fov = p ? 62 : 46; cam.updateProjectionMatrix(); lift = p ? 2.5 : 1.55; near = p ? 1.5 : 2.4;
  }
  new ResizeObserver(fit).observe(stage); fit();

  const halt = o => { const u = o.userData.u; gsap.killTweensOf([o.position, o.scale, u.uBend, u.uFade]); }; // so quick searches never leave a card half way
  function putBack(next) {
    if (!found) return;
    const o = found, { A, y, u } = o.userData, d = still ? .01 : .8; found = null; halt(o);
    gsap.to(o.position, { x: Math.sin(A) * RAD, y, z: -Math.cos(A) * RAD, duration: d, ease: 'power3.inOut' }); gsap.to(o.scale, { x: 1, y: 1, duration: d, ease: 'power3.inOut' });
    gsap.to(u.uBend, { value: 1, duration: d }); gsap.to(u.uFade, { value: 1, duration: d, onComplete: () => o.renderOrder = 0 });
    if (!next) tiles.forEach(t => gsap.to(t.userData.u.uDim, { value: 0, duration: .7, overwrite: true }));
  }
  function bring(s, tile) {
    if (found?.userData.s === s) return; putBack(true);
    const o = tile || tiles.filter(t => t.userData.s === s).sort((a, b) => Math.abs(norm(a.userData.A - view.a)) - Math.abs(norm(b.userData.A - view.a)))[0];
    found = o; halt(o); o.renderOrder = 9;
    const { A, u } = o.userData, size = u.uSize.value, p = phone(), k = Math.min((p ? 2.5 : 4.6) / size.x, (p ? 2.2 : 2.75) / size.y), d = still ? .01 : 1.35, R = 5.2, at = { duration: d, delay: d * .35, ease: 'power3.inOut' };
    gsap.to(view, { a: view.a + norm(A - view.a), duration: d, ease: 'power3.inOut', overwrite: true });
    tiles.forEach(t => gsap.to(t.userData.u.uDim, { value: t === o ? 0 : 1, duration: .6, overwrite: true }));
    gsap.to(o.position, { x: Math.sin(A) * R, z: -Math.cos(A) * R, y: p ? -.42 : .05, ...at }); gsap.to(o.scale, { x: k, y: k, ...at });
    gsap.to(u.uBend, { value: 0, ...at }); gsap.to(u.uFade, { value: 0, duration: .4 });
    if (sharp(s.f)) load(sharp(s.f)).then(t => u.map.value = t, () => {});
  }

  // Which card is under the pointer: where its ray meets the cylinder.
  const ray = new T.Vector3();
  function under(e) {
    const b = canvas.getBoundingClientRect(); ray.set((e.clientX - b.left) / b.width * 2 - 1, 1 - (e.clientY - b.top) / b.height * 2, .5).unproject(cam).sub(cam.position);
    const c = cam.position, a = ray.x ** 2 + ray.z ** 2, h = c.x * ray.x + c.z * ray.z, t = (-h + Math.sqrt(h * h - a * (c.x ** 2 + c.z ** 2 - RAD ** 2))) / a;
    const x = c.x + ray.x * t, y = c.y + ray.y * t, z = c.z + ray.z * t, A = Math.atan2(x, -z);
    return tiles.find(o => o !== found && o.visible && Math.abs(norm(o.userData.A - A)) * RAD < o.userData.u.uSize.value.x / 2 && Math.abs(o.userData.y - y) < o.userData.u.uSize.value.y / 2);
  }
  let px = 0, moved = 0;
  canvas.addEventListener('pointerdown', e => { view.held = true; px = e.clientX; moved = 0; canvas.setPointerCapture(e.pointerId); canvas.classList.add('held'); });
  canvas.addEventListener('pointermove', e => {
    if (!view.held) { if (e.pointerType === 'mouse') canvas.classList.toggle('card', !found && !!under(e)); return; }
    const d = (px - e.clientX) * .0021; px = e.clientX; moved += Math.abs(d); if (moved < .01) return;
    if (found) { take(); q.value = ''; putBack(); } gsap.killTweensOf(view); view.a += d; view.v = d * 50;
  });
  canvas.addEventListener('pointerup', e => {
    if (moved >= .01) return; take(); q.value = ''; say();
    if (found) return putBack();
    const o = under(e); if (o) { bring(o.userData.s, o); say('found', o.userData.s); }
  });
  for (const t of ['pointerup', 'pointercancel']) canvas.addEventListener(t, () => { view.held = false; canvas.classList.remove('held'); });
  let my = 0, cy = 0; addEventListener('pointermove', e => { if (e.pointerType === 'mouse') my = e.clientY / innerHeight - .5; }, { passive: true });

  const clock = new T.Clock();
  const frame = () => {
    const dt = Math.min(clock.getDelta(), .05);
    if (!view.held && !found) { view.v += ((still ? 0 : .035) - view.v) * dt * 2; view.a += view.v * dt; }
    cy += (my - cy) * dt * 2;
    cam.position.set(-Math.sin(view.a) * near, -lift + (still ? 0 : -cy * .5), Math.cos(view.a) * near); cam.rotation.set(0, -view.a, 0);
    r.render(scene, cam);
  };
  return { bring, putBack, run: on => r.setAnimationLoop(on ? frame : null) };
}

// Without WebGL: a picture of the wall, and the found card on top of it.
function flatWall() {
  stage.classList.add('flat'); let img;
  const putBack = () => { img?.remove(); img = null; };
  return { putBack, run() {}, bring(s) { putBack(); img = Object.assign(new Image(), { src: sharp(s.f) || pic(s.f), alt: '', className: 'plain' }); stage.append(img); } };
}
const wall = await makeWall().catch(e => { console.warn('The wall needs WebGL. Showing a picture of it instead.', e); return flatWall(); });

// ---------- The box ----------
const shake = el => still || el.animate({ transform: ['none', 'translateX(-8px)', 'translateX(7px)', 'translateX(-4px)', 'translateX(2px)', 'none'] }, 360);
function say(what, s) {
  said.textContent = what === 'found' ? 'Found: ' + s.t : '';
  miss.classList.toggle('on', what === 'miss');
  if (what === 'miss') {
    miss.innerHTML = (words(q.value).some(w => !SKIP.has(w)) ? 'Nothing like that on this wall.' : 'That could be anything.') + ' Try <button type="button">the one with the lemons</button>';
    miss.firstElementChild.onclick = e => { q.value = e.target.textContent; ask(q.value); q.focus(); };
  }
}
function ask(text) { const s = search(text); if (s) { wall.bring(s); say('found', s); } else { wall.putBack(); shake(form); say('miss'); } }

let mine = false, seen = true, k = 0, timers = [], wait;
const later = (f, t) => timers.push(setTimeout(f, t));
function take() { mine = true; timers.forEach(clearTimeout); timers = []; }
form.addEventListener('submit', e => { e.preventDefault(); take(); clearTimeout(wait); if (!q.value.trim()) q.value = TRY[k++ % TRY.length]; ask(q.value); if (phone()) q.blur(); });
q.addEventListener('focus', () => { if (!mine) { take(); q.value = ''; wall.putBack(); } });
q.addEventListener('input', () => { clearTimeout(wait); say(); if (!q.value.trim()) return wall.putBack(); wait = setTimeout(() => { const s = search(q.value); if (s) { wall.bring(s); say('found', s); } }, 420); });

function show() {
  if (mine) return; if (!seen || document.hidden) return later(show, 1500);
  let text; do text = TRY[k++ % TRY.length]; while (phone() && text.length > 24);
  if (still) { q.value = text; const s = search(text); if (s) wall.bring(s); return; } // one answer, then it holds still
  q.value = ''; [...text].forEach((_, i) => later(() => q.value = text.slice(0, i + 1), i * 46));
  const typed = text.length * 46; later(() => wall.bring(search(text)), typed + 260); later(() => { wall.putBack(); q.value = ''; }, typed + 5600); later(show, typed + 7000);
}
new IntersectionObserver(([e]) => { seen = e.isIntersecting; wall.run(seen); }).observe(stage);
later(show, 1900);
