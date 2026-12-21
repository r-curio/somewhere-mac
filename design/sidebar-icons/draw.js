// Draws the Origami icons: the sidebar places, the pages of Settings and the Space icon picker.
// Each becomes one flat, single-colour SVG in the app's asset catalog, as origami-<name>.
// Run: NODE_PATH=<folder with canvaskit-wasm>/node_modules node design/sidebar-icons/draw.js
const fs = require("fs"), path = require("path");
const init = require("canvaskit-wasm");

const CATALOG = path.join(__dirname, "../../Somewhere/Resources/Assets.xcassets/Origami");

// --- Shapes, all on a 24 grid ---
const f = (v) => +v.toFixed(3);
const circ = (x, y, r) => `M${f(x - r)} ${f(y)}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0z`;
const rect = (x, y, w, h) => `M${x} ${y}h${w}v${h}h${-w}z`;
const poly = (s) => "M" + s.trim().split(/\s+/).map((p) => p.replace(",", " ")).join("L") + "z";
const polar = (cx, cy, r, deg) => [f(cx + r * Math.cos((deg * Math.PI) / 180)), f(cy - r * Math.sin((deg * Math.PI) / 180))];
const ray = (cx, cy, r1, r2, a) => `M${polar(cx, cy, r1, a).join(" ")}L${polar(cx, cy, r2, a).join(" ")}`;
const star = (n, R, r, cy = 12) =>
  poly(Array.from({ length: 2 * n }, (_, i) => polar(12, cy, i % 2 ? r : R, 90 + (i * 180) / n).join(",")).join(" "));
/** A cog with n straight-sided teeth: R to the tips, r to the valleys; a and b are half-widths in degrees. */
const cog = (n, R, r, a, b) =>
  poly(Array.from({ length: n }, (_, i) => 90 + (i * 360) / n).flatMap((t) => [[r, t - b], [R, t - a], [R, t + a], [r, t + b]].map(([q, d]) => polar(12, 12, q, d).join(","))).join(" "));

// --- Steps, applied in order ---
const add = (d, soft = 0) => ({ d, soft });
const line = (d, w = 1.5) => ({ d, w });
const cut = (d, soft = 0) => ({ d, soft, cut: true });
const score = (d, w = 1.5) => ({ d, w, cut: true });
const turn = (step, deg) => [step].flat(9).map((s) => ({ ...s, rot: (s.rot || 0) + deg }));
const spin = (step, n, from = 0) => Array.from({ length: n }, (_, i) => turn(step, from + (i * 360) / n));
const mirror = (step) => [step, [step].flat(9).map((s) => ({ ...s, flip: true }))];
const F = 1.1;

const fold = (d, w = F) => score(d, w);
const p = (s) => add(poly(s), 0.5);
const origami = {
  unsorted: [p("12,2.5 21.5,7.5 21.5,16.5 12,21.5 2.5,16.5 2.5,7.5"), cut(poly("12,5 17.3,7.7 12,10.5 6.7,7.7")), fold("M12 12.5V22"), fold("M2 7L12 12.6L22 7")],
  "all-saves": [spin([p("2.8,2.8 11,2.8 11,11 2.8,11"), fold("M2 11.8L11.8 2")], 4)],
  favorites: [add(star(5, 11.3, 5.4, 12.8), 0.5), Array.from({ length: 5 }, (_, i) => fold(ray(12, 12.8, 0, 7, 126 + i * 72)))],
  tags: [p("3,3 12.5,3 21.5,12 12,21.5 3,12.5"), cut(circ(7.7, 7.7, 1.8)), fold("M18 8L8 18")],
  trash: [p("3,3 21,3 20.4,6 3.6,6"), p("4.2,7.8 19.8,7.8 17.5,21.5 6.5,21.5"), fold("M3.5 7L15.5 22.5"), fold("M20.5 7L12.2 17.7")],
  settings: [add(cog(6, 11, 8, 11, 19), 0.5), cut(star(3, 3.8, 3.8)), [60, 180, 300].map((a) => fold(ray(12, 12, 3, 9, a)))], // cog
  palette: [spin(p("11.5,11 11.5,1.8 19,4.2"), 4)], // pinwheel
  quotes: [p("3,2.5 13,2.5 11.5,6.1 6.6,6.1 6.6,14 3,15.5"), p("21,21.5 11,21.5 12.5,17.9 17.4,17.9 17.4,10 21,8.5")], // 「」, too small for folds
  ideas: [p("12,1.8 18.5,4.8 20,10.5 15.5,16.5 8.5,16.5 4,10.5 5.5,4.8"), p("8.8,18.5 15.2,18.5 13.5,22 10.5,22"), fold("M3 10.5H21"), fold("M8 10.5L12 17.5L16 10.5")],
  reading: [mirror([p("11.2,7 2.2,3.5 2.2,17.5 11.2,21"), fold("M11.8 12.5L1.5 17.8")])],
  home: [p("2.5,11 8,3 13.5,11 13.5,21 2.5,21"), p("10.2,3 17,3 21.5,10.3 15.2,10.3"), p("15.2,12 21.5,12 21.5,21 15.2,21"), fold("M2 11.5H14")],
  travel: [ // crane
    p("8.6,13.3 14.5,1.8 16.2,13.3"), p("7.6,15 16.6,15 12.2,21.8"), p("3.6,6.2 7.2,13.8 6.8,16.8"), p("3.2,5.8 1,10.2 4.6,9"), p("22.8,5 17.8,16.5 17.4,13.8"),
  ],
  music: [p("9.5,2.5 12.2,2.5 12.2,18 9.5,18"), p("7.5,13.5 12,17.6 7.5,21.7 3,17.6"), p("13.8,2.8 21,6.8 21,12.5 13.8,8.3")],
};

// The rest of the Space icon picker.
const gem = (x, y, w, h) => poly(`${x},${y - h} ${x + w},${y} ${x},${y + h} ${x - w},${y}`);
const hex = (x, y, r) => poly([0, 1, 2, 3, 4, 5].map((i) => polar(x, y, r, 30 + i * 60).join(",")).join(" "));
Object.assign(origami, {
  folder: [p("2.5,3.8 9.5,3.8 12,7 21.5,7 21.5,20.2 2.5,20.2"), fold("M2 10.6H22"), fold("M22 13.5L14.5 21")],
  heart: [p("12,6.8 7.5,2.8 2.5,6 2.5,11.5 12,21.2 21.5,11.5 21.5,6 16.5,2.8"), fold("M12 6V22"), fold("M2 6.5L12 14L22 6.5")],
  bookmark: [p("5.5,2.5 18.5,2.5 18.5,21.5 12,16.5 5.5,21.5"), fold("M19 5.5L5 13.5")],
  sparkles: [p("10,4 12.6,10.4 19,13 12.6,15.6 10,22 7.4,15.6 1,13 7.4,10.4"), fold("M5.5 17.5L14.5 8.5"), p("18.5,1.5 19.8,4.7 23,6 19.8,7.3 18.5,10.5 17.2,7.3 14,6 17.2,4.7")],
  lightning: [p("14,1.8 4,13.5 11,13.5 9.5,22.2 20,9.8 13,9.8"), fold("M10.5 14.3L13.5 9")],
  brush: turn([p("10.4,0 13.6,0 14.2,11 9.8,11"), p("8,12.5 16,12.5 17,17 12,23.8 7,17"), fold("M12 12V24")], 45),
  pencil: turn([p("8.6,0 15.4,0 15.4,2.6 8.6,2.6"), p("8.6,4.2 15.4,4.2 15.4,16.2 8.6,16.2"), p("8.6,17.8 15.4,17.8 12,23.8"), fold("M12 3.5V16.8")], 45),
  type: [p("9.6,2.5 14,2.5 7,21.5 2.5,21.5"), p("14.6,5 21.5,21.5 17,21.5 12.3,10.6"), p("10.6,14.6 12.6,14.6 14.3,18.2 9.2,18.2")], // A, from folded strips
  calligraphy: [turn([p("10.7,0 13.3,0 13.7,11 10.3,11"), p("9.5,12.3 14.5,12.3 15.6,16 12,22.5 8.4,16"), fold("M8 16.5L16 14.5")], 45), p("11.5,19.7 21.5,18.7 20,21.7 10,22.2")], // fude and its ink stroke
  "empty-box": [mirror([p("4.5,12 11.2,15 11.2,21.8 4.5,18.6"), p("4.6,10 1.3,6 8.2,2.9 11.2,7.1")])],
  picture: [p("2.5,3.5 21.5,3.5 21.5,20.5 2.5,20.5"), cut(gem(16.6, 8.2, 2.2, 2.2)), fold("M2 16.5L8.5 10L14.3 16.2L17 13.5L22 18.3")],
  camera: [p("2.5,7 7,7 9,3.8 15,3.8 17,7 21.5,7 21.5,20.2 2.5,20.2"), cut(hex(12, 13.3, 4.9)), add(hex(12, 13.3, 3))],
  news: [p("2.5,3 16.8,3 16.8,21 2.5,21"), p("18.4,8 21.5,8 21.5,21 18.4,21"), cut(rect(5.4, 6, 8.5, 4.6)), fold("M6 13.7H13.3", 1.3), fold("M6 17.3H13.3", 1.3)],
  graduation: [p("12,3.5 22.5,9 12,14.5 1.5,9"), fold("M1 9H23"), p("5.5,13 12,16.3 18.5,13 18.5,17.6 12,21 5.5,17.6"), p("20.9,11.6 22.5,10.8 22.5,17.5 20.9,17.5")],
  briefcase: [p("7.5,3 16.5,3 17.5,8 6.5,8"), cut(poly("9.7,5.2 14.3,5.2 14.8,7.8 9.2,7.8")), p("2.5,7.5 21.5,7.5 21.5,20.5 2.5,20.5"), fold("M2 11.5L9.5 14.5H14.5L22 11.5")],
  hammer: turn([p("4,3.8 15,3.8 20.3,9.4 4,9.4"), fold("M8.2 3V10"), p("9.8,11 14,11 14,21.8 9.8,21.8")], 30),
  kitchen: [p("2.5,11.5 21.5,11.5 17.5,19 6.5,19"), p("8.5,20.4 15.5,20.4 15,22 9,22"), fold("M7 11L12 19.7L17 11"), p("8.5,10 16.2,1.8 17.6,2.9 11.3,10"), p("14,10 20.2,2.8 21.6,3.9 16.8,10")], // rice bowl
  teacup: [p("2.8,8.5 17,8.5 15,18.5 4.8,18.5"), p("17,9.5 22,9.5 20.5,15.8 15.5,15.8"), cut(poly("18.2,11.4 19.8,11.4 19.2,14 17.7,14")), fold("M2.5 8L13.5 19.2"), p("2.8,20.2 17,20.2 15.5,22 4.3,22"), p("6.5,6.6 8.5,2.3 10,2.3 8,6.6"), p("10.8,6.6 12.8,2.3 14.3,2.3 12.3,6.6")],
  leaf: [p("21,3 21,12 14.5,18.8 5.2,18.8 5.2,9.5 12,3"), line("M6 18L2.8 21.2", 1.8), fold("M21.5 2.5L6.5 17.5"), fold("M10.5 13.5V4"), fold("M10.5 13.5H20")],
  paw: [p("12,11.5 18,16 17,20.5 12,21.5 7,20.5 6,16"), fold("M12 11V22"), add(gem(4.2, 11.2, 2.5, 3.1), 0.5), add(gem(9, 5.8, 2.5, 3.5), 0.5), add(gem(15, 5.8, 2.5, 3.5), 0.5), add(gem(19.8, 11.2, 2.5, 3.1), 0.5)],
  shopping: [line("M8 8V5.3L10.2 2.8H13.8L16 5.3V8", 1.7), p("4,8 20,8 21.5,21.5 2.5,21.5"), fold("M14 22.5L22 13.5")],
  gift: [mirror(p("11.2,6.2 3.8,6.2 6.5,1.8")), p("2.5,7.8 21.5,7.8 21.5,11.7 2.5,11.7"), p("4,13.3 20,13.3 20,21.5 4,21.5"), fold("M12 5V22")],
  map: [p("2.5,5.5 7.9,3 7.9,18.8 2.5,21.3"), p("9.5,3 14.5,5.2 14.5,21 9.5,18.8"), p("16.1,5.2 21.5,2.7 21.5,18.5 16.1,21")],
  car: [p("7,4.5 15.5,4.5 19,10.5 4,10.5"), fold("M11.5 4V11"), p("1.8,12 22.2,12 22.2,17.8 1.8,17.8"), [7, 17].map((x) => [cut(hex(x, 18, 3.9)), add(hex(x, 18, 2.8))])],
  film: [p("2.5,3.5 21.5,3.5 21.5,20.5 2.5,20.5"), [6.8, 17.2].map((x) => fold(`M${x} 3V21`)), [8, 12, 16].map((y) => [fold(`M2 ${y}H6.8`), fold(`M17.2 ${y}H22`)]), cut(poly("10.2,8.5 14.8,12 10.2,15.5"))],
  game: [p("6,6 18,6 22,12 21.5,18.7 18,19 15,15.7 9,15.7 6,19 2.5,18.7 2,12"), score("M8 8.6V12.8", 1.4), score("M5.9 10.7H10.1", 1.4), cut(gem(16, 10.7, 2, 2))],
  people: [add(hex(8.8, 6.8, 4), 0.3), p("4.5,12.5 13.1,12.5 16,21 1.5,21"), fold("M8.8 12V22"), add(hex(17.7, 8.6, 3), 0.3), p("15.8,13 20.2,13 22.5,20 18,20")],
  wave: turn([p("5.5,5 8.2,5 8.75,2.8 12,2 15.25,3 15.8,4.8 18.5,4.8 18.5,17 15,22 9.5,22 5.5,18"), fold("M8.75 2V12"), fold("M12 1V12"), fold("M15.25 2V12"), p("5.5,18 1,12.8 2.7,11 5.5,13.2"), fold("M19 13.5L10 19")], 12),
  // The pages of Settings that no other icon covers.
  cloud: [p("6,19.5 1.8,15.8 3,11 7.2,9.8 9.8,5 15.2,4.5 18.2,9.2 22.2,12.2 22.2,16.2 18.8,19.5"), fold("M6.6 9.5L16.5 20"), fold("M18.6 8.8L11.2 14.4")],
  information: [p("7.8,2 16.2,2 22,7.8 22,16.2 16.2,22 7.8,22 2,16.2 2,7.8"), cut(gem(12, 7.2, 1.8, 1.8)), cut(poly("9.6,10.6 13.4,10.6 13.4,18 10.6,18 10.6,12.8 9.6,12.8"))],
});

const info = { author: "xcode", version: 1 };
const json = (value) => JSON.stringify(value, null, 2) + "\n";

init().then((ck) => {
  fs.mkdirSync(CATALOG, { recursive: true });
  fs.writeFileSync(path.join(CATALOG, "Contents.json"), json({ info }));
  for (const [icon, steps] of Object.entries(origami)) {
    const name = `origami-${icon}`, dir = path.join(CATALOG, `${name}.imageset`);
    let shape = new ck.Path();
    for (const s of [steps].flat(9)) {
      let d = ck.Path.MakeFromSVGString(s.d);
      if (!d) throw new Error(`${name}: bad path ${s.d}`);
      const outline = (width) => d.makeStroked({ width, cap: ck.StrokeCap.Round, join: ck.StrokeJoin.Round, precision: 4 });
      if (s.w) d = outline(s.w);
      else if (s.soft) d = ck.Path.MakeFromOp(d, outline(s.soft), ck.PathOp.Union);
      let m = s.rot ? ck.Matrix.rotated((s.rot * Math.PI) / 180, 12, 12) : ck.Matrix.identity();
      if (s.flip) m = ck.Matrix.multiply([-1, 0, 24, 0, 1, 0, 0, 0, 1], m);
      d = new ck.PathBuilder(d).transform(m).detach();
      shape = ck.Path.MakeFromOp(shape, d, s.cut ? ck.PathOp.Difference : ck.PathOp.Union);
      if (!shape) throw new Error(`${name}: path operation failed`);
    }
    const out = shape.toSVGString().replace(/-?\d*\.\d+(e-?\d+)?/g, (v) => String(Math.round(v * 100) / 100));
    const b = shape.computeTightBounds();
    if (b[0] < 0 || b[1] < 0 || b[2] > 24 || b[3] > 24) console.log("outside the grid:", name, [...b].map((v) => v.toFixed(1)).join(" "));
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, "Contents.json"), json({
      images: [{ filename: `${name}.svg`, idiom: "universal" }], info,
      properties: { "preserves-vector-representation": true, "template-rendering-intent": "template" },
    }));
    fs.writeFileSync(path.join(dir, name + ".svg"), `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path fill="#000" fill-rule="evenodd" d="${out}"/></svg>\n`);
  }
});
