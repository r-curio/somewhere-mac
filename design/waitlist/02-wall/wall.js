// The wall and its search. Used by index.html and copy.html.
import * as T from 'three';
// What each picture is about, in the words people reach for. The cards bring their own. The app works this out by itself, with a model on the computer.
const ABOUT = { 'beach-from-the-air': 'sea ocean waves sand drone summer blue water', 'bike-against-a-pale-wall': 'bicycle cycle black wall wood floor', 'birds-green-sky': 'bird flying flock green', 'coffee-on-red': 'cup mug drink red background', 'desert-road': 'highway drive empty sand road trip', 'espresso-first-drops': 'coffee machine pouring', 'floor-to-ceiling-shelves': 'library books bookcase', 'glacier-lake-still-morning': 'mountain mountains lake canada reflection calm', 'haworthia-in-a-white-cube': 'plant succulent cactus pot white', 'ink-in-water': 'smoke cloud blue purple pink paint', 'loaf-on-parchment': 'bread baking homemade', 'market-box': 'vegetables fruit food colorful oranges', 'new-zealand-line': 'old travel poster big ship boat cruise', 'one-red-boat': 'small boat sea alone teal water', 'orange-over-teal': 'painting abstract paint colorful brush', 'see-america': 'old travel poster desert red rock arch canyon', 'patterned-armchair-white-room': 'chair retro yellow sixties seat living room', 'patterned-bowls-on-pink': 'ceramic bowl stack blue', 'pink-fog-yellow-lines': 'road mist pink empty', 'potter-s-shelves': 'ceramics pots vases clay', 'praia-do-camilo': 'beach portugal cliffs sea', 'red-carpet-hexagonal-stairs': 'chandelier hotel fancy red stairs staircase', 'shell-shaped-stairwell': 'spiral stairs staircase seashell snail white swirl', 'stationery-set-on-yellow': 'pencil notebook desk yellow', 'string-lights-cobbles': 'street night alley fairy lights evening', 'taxi-light': 'cab car night yellow sign', 'teal-spiral-looking-down': 'green spiral stairs staircase round swirl', 'the-modern-poster-will-bradley': 'peacock feathers woman art nouveau blue', 'tile-one-flower': 'blue portuguese tile pattern flower', 'triangular-facade-panels': 'purple blue building triangles pattern', 'two-scoops-on-pink': 'ice cream cone hand summer pink', 'white-houses-above-the-sea-santorini': 'greece island village holiday', 'yellow-brick': 'wall yellow texture', 'yellow-shell-chair-corner-of-a-table': 'chair plastic eames seat yellow' };
let TRY = ['what the landlord said about the deposit', 'that article about not sleeping', 'a staircase like a seashell', 'lemon pasta thing', 'the washing machine warranty', 'where the cabin key is', 'quote about wasting time', 'one little red boat', 'gift ideas for dad'];
const canvas = document.getElementById('c'), stage = canvas.parentElement, still = SOME.still;
const r = new T.WebGLRenderer({ canvas, antialias: true }); r.setPixelRatio(Math.min(devicePixelRatio, 2)); r.setClearColor('#fff');
const scene = new T.Scene(), cam = new T.PerspectiveCamera(46, 1, .1, 80), wall = new T.Group(); scene.add(wall);
const RAD = 10, ROWS = 5, H = 1.62, GAP = .2, loader = new T.TextureLoader(), texs = {};
const tex = f => texs[f] ||= (() => { const t = loader.load(SOME.pic(f.replace('.webp', ''))); t.colorSpace = T.NoColorSpace; t.generateMipmaps = true; t.anisotropy = 8; return t; })();
const vert = `uniform float uBend;uniform vec2 uSize;varying vec2 vUv;varying float vSide;void main(){vUv=uv;vec3 p=position;p.xy*=uSize;float a=p.x/${RAD.toFixed(1)};vec3 b=vec3(sin(a)*${RAD.toFixed(1)},p.y,${RAD.toFixed(1)}-cos(a)*${RAD.toFixed(1)});p=mix(p,b,uBend);vec4 w=modelViewMatrix*vec4(p,1.);vSide=w.x/-w.z;gl_Position=projectionMatrix*w;}`;
const frag = `uniform sampler2D map;uniform vec2 uSize;uniform float uDim,uFade,uShow;varying vec2 vUv;varying float vSide;void main(){vec2 p=(vUv-.5)*uSize;float rr=.09;vec2 q=abs(p)-uSize*.5+rr;float d=length(max(q,0.))+min(max(q.x,q.y),0.)-rr;float a=1.-smoothstep(-fwidth(d),fwidth(d)*.4,d);vec3 c=texture2D(map,vUv).rgb;c=mix(c,vec3(.80,.84,.89),smoothstep(-.02,-.008,d)*smoothstep(.7,.95,dot(c,vec3(.3,.6,.1)))*.7);float g=dot(c,vec3(.3,.6,.1));c=mix(c,vec3(g),uDim*.75);c=mix(c,vec3(1.),uDim*.72);c=mix(c,vec3(1.),uFade*smoothstep(.42,1.15,abs(vSide))*.9);gl_FragColor=vec4(c,a*uShow);}`;
const plane = new T.PlaneGeometry(1, 1, 24, 1), tiles = [];
const order = SAVES.map((s, i) => [s, Math.sin(i * 91.7) * 1e4 % 1]).sort((a, b) => a[1] - b[1]).map(x => x[0]);
let n = 0;
for (let y = 0; y < ROWS; y++) {
  let a = y * .31; const end = a + Math.PI * 2, row = [];
  while (true) { const s = order[n++ % order.length], h = H * (y % 2 ? 1 : .94), w = Math.min(h * s.w / s.h, 3.9); if (a + (w + GAP) / RAD > end) break; row.push([s, a + w / 2 / RAD, w, h]); a += (w + GAP) / RAD; }
  const slack = (end - a) / row.length;
  row.forEach(([s, ang, w, h], i) => {
    const size = new T.Vector2(w, h), m = new T.ShaderMaterial({ vertexShader: vert, fragmentShader: frag, transparent: true, uniforms: { map: { value: tex(s.f) }, uSize: { value: size }, uDim: { value: 0 }, uFade: { value: 1 }, uBend: { value: 1 }, uShow: { value: still ? 1 : 0 } } });
    const o = new T.Mesh(plane, m), A = ang + slack * i; o.position.set(Math.sin(A) * RAD, ((ROWS - 1) / 2 - y) * (H + GAP), -Math.cos(A) * RAD); o.rotation.y = -A; o.frustumCulled = false; o.userData = { s, A }; wall.add(o); tiles.push(o);
  });
}
if (!still) tiles.forEach(o => { const d = Math.abs(Math.atan2(Math.sin(o.userData.A), Math.cos(o.userData.A))) * .28 + Math.random() * .35; gsap.to(o.material.uniforms.uShow, { value: 1, duration: .8, delay: d }); gsap.from(o.position, { z: o.position.z * 1.25, x: o.position.x * 1.25, duration: 1.4, delay: d, ease: 'power3.out' }); });

const view = { a: 0, v: still ? 0 : .035, drag: 0 }; let found = null, busy = false, lift = 1.35, frontW = 5;
function fit() { const w = stage.clientWidth, h = stage.clientHeight, p = w < 820; r.setSize(w, h, false); cam.aspect = w / h; cam.fov = p ? 62 : 46; cam.updateProjectionMatrix(); lift = p ? 2.5 : 1.55; cam.position.set(0, -lift, p ? 1.5 : 2.4); frontW = p ? 2.5 : 4.6; }
new ResizeObserver(fit).observe(stage); fit();
const KINDS = new Set(['article', 'quote', 'note', 'recipe', 'video', 'post', 'link', 'pdf', 'screenshot']), stop = new Set('a an the that this one with of in on at like and or from but by some i it was is to my for about where there what when did how thing things you your me not who had does want again'.split(' ')), stem = w => w.replace(/(ies)$/, 'y').replace(/(?<=..)(ing|s)$/, '');
function search(text) {
  const ws = text.toLowerCase().replace(/[^a-z0-9 ]/g, ' ').split(/\s+/).filter(w => w && !stop.has(w)).map(stem); if (!ws.length) return null;
  const score = s => { const t = s.t.toLowerCase().split(/[^a-z0-9]+/).map(stem), g = (s.g || []).join(' ').split(/[^a-z0-9]+/).map(stem), b = (s.about || ABOUT[s.f.replace('.webp', '')] || '').split(' ').map(stem); const kind = stem((s.k || '').toLowerCase()); return ws.reduce((n, w) => n + (w === kind ? .6 : 0) + (KINDS.has(w) ? 0 : 1) * Math.max(t.includes(w) ? 2.2 : 0, g.includes(w) ? 1.6 : 0, b.includes(w) ? 2 : 0, w.length > 3 && [...t, ...g, ...b].some(x => x.startsWith(w)) ? 1 : 0), 0); };
  const best = SAVES.map(s => [s, score(s)]).sort((a, b) => b[1] - a[1])[0]; return best[1] > 0 ? best[0] : null;
}
const norm = a => Math.atan2(Math.sin(a), Math.cos(a));
const halt = o => { const u = o.material.uniforms; gsap.killTweensOf([o.position, o.rotation, o.scale, u.uBend, u.uFade]); }; // so quick searches never leave a card half way
function putBack(fast) { if (!found) return; const o = found; found = null; halt(o); const u = o.material.uniforms, A = o.userData.A; gsap.to(o.position, { x: Math.sin(A) * RAD, y: o.userData.y, z: -Math.cos(A) * RAD, duration: .8, ease: 'power3.inOut' }); gsap.to(o.rotation, { y: -A, duration: .8 }); gsap.to(o.scale, { x: 1, y: 1, duration: .8 }); gsap.to(u.uBend, { value: 1, duration: .8 }); gsap.to(u.uFade, { value: 1, duration: .8, onComplete: () => o.renderOrder = 0 }); if (!fast) tiles.forEach(t => gsap.to(t.material.uniforms.uDim, { value: 0, duration: .7, overwrite: true })); }
function bring(s) {
  if (found && found.userData.s === s) return; putBack(true);
  const o = tiles.filter(t => t.userData.s === s).sort((a, b) => Math.abs(norm(a.userData.A - view.a)) - Math.abs(norm(b.userData.A - view.a)))[0]; found = o; halt(o); o.userData.y = o.userData.y ?? o.position.y; o.renderOrder = 9;
  const A = o.userData.A, to = view.a + norm(A - view.a), sz = o.material.uniforms.uSize.value, k = Math.min(frontW / sz.x, (stage.clientWidth < 820 ? 2.2 : 2.75) / sz.y), d = still ? .01 : 1.35;
  gsap.to(view, { a: to, duration: d, ease: 'power3.inOut', overwrite: true }); tiles.forEach(t => gsap.to(t.material.uniforms.uDim, { value: t === o ? 0 : 1, duration: .6, overwrite: true }));
  const R2 = 5.2; gsap.to(o.position, { x: Math.sin(A) * R2, z: -Math.cos(A) * R2, y: stage.clientWidth < 820 ? -.42 : .05, duration: d, delay: d * .35, ease: 'power3.inOut' }); gsap.to(o.scale, { x: k, y: k, duration: d, delay: d * .35, ease: 'power3.inOut' }); gsap.to(o.material.uniforms.uBend, { value: 0, duration: d, delay: d * .35 }); gsap.to(o.material.uniforms.uFade, { value: 0, duration: .4 });
  document.getElementById('said').textContent = 'Found: ' + s.t;
}
const q = document.getElementById('q'), form = document.getElementById('ask'); let mine = false, k = 0, timers = [];
const ask = text => { const s = search(text); if (s) bring(s); else { putBack(); if (!still) gsap.fromTo(form, { x: 0 }, { keyframes: { x: [0, -8, 7, -4, 2, 0] }, duration: .36 }); document.getElementById('said').textContent = 'Nothing like that here. Try another way of saying it'; } };
form.addEventListener('submit', e => { e.preventDefault(); take(); if (!q.value) { q.value = TRY[k++ % TRY.length]; } ask(q.value); });
const take = () => { mine = true; timers.forEach(clearTimeout); timers = []; };
q.addEventListener('focus', () => { if (!mine) { take(); q.value = ''; putBack(); } });
let deb; q.addEventListener('input', () => { clearTimeout(deb); if (!q.value) return putBack(); deb = setTimeout(() => { const s = search(q.value); if (s) bring(s); }, 420); });
let onShow; // wall.play(searches, each) restarts the demo with other searches
window.wall = { play(list, each) { take(); putBack(); q.value = ''; clearTimeout(deb); TRY = list; onShow = each; k = 0; mine = false; later(show, 700); } };
const later = (f, t) => timers.push(setTimeout(f, t));
function show() { if (mine || document.hidden) return later(show, 2000); const at = k++ % TRY.length, text = TRY[at]; onShow?.(at); q.value = ''; [...text].forEach((c, i) => later(() => q.value = text.slice(0, i + 1), still ? 0 : i * 46)); later(() => ask(text), (still ? 0 : text.length * 46) + 260); later(() => { putBack(); q.value = ''; }, text.length * 46 + 5600); later(show, text.length * 46 + 7000); }
later(show, 1900);
let px = 0; canvas.addEventListener('pointerdown', e => { view.drag = 1; px = e.clientX; canvas.setPointerCapture(e.pointerId); if (found) { take(); q.value = ''; putBack(); } });
canvas.addEventListener('pointermove', e => { if (!view.drag) return; const d = (px - e.clientX) * .0021; px = e.clientX; view.a += d; view.v = d * 50; }); ['pointerup', 'pointercancel'].forEach(t => canvas.addEventListener(t, () => view.drag = 0));
let my = 0, cy = 0; addEventListener('pointermove', e => my = (e.clientY / innerHeight - .5), { passive: true });
const clock = new T.Clock();
r.setAnimationLoop(() => { const dt = Math.min(clock.getDelta(), .05); if (!view.drag && !found) { view.v += ((still ? 0 : .035) - view.v) * dt * 2; view.a += view.v * dt; } cy += (my - cy) * dt * 2; const c = cam.position; const z = stage.clientWidth < 820 ? 1.5 : 2.4; c.x = -Math.sin(view.a) * z; c.z = Math.cos(view.a) * z; c.y = -lift + (still ? 0 : -cy * .5); cam.rotation.set(0, -view.a, 0); r.render(scene, cam); });
