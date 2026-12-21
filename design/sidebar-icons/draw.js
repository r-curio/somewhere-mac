// Draws the Haunted icons: the sidebar places, the pages of Settings and the Space icon picker.
// Soft, solid things, most with one piece hovering a little free of the rest. No eyes or smiles, and
// nothing that reads as a face: Wisp is the only one with those.
// Each becomes one flat, single-colour SVG in the app's asset catalog, as haunted-<name>.
// Run: NODE_PATH=<folder with canvaskit-wasm>/node_modules node design/sidebar-icons/draw.js
const fs = require("fs"), path = require("path");
const init = require("canvaskit-wasm");

const CATALOG = path.join(__dirname, "../../Somewhere/Resources/Assets.xcassets/Haunted");

// --- Shapes, all on a 24 grid ---
const f = (v) => +(+v).toFixed(3);
const ell = (x, y, a, b) => `M${f(x - a)} ${f(y)}a${a} ${b} 0 1 0 ${2 * a} 0a${a} ${b} 0 1 0 ${-2 * a} 0z`;
const circ = (x, y, r) => ell(x, y, r, r);
/** A rectangle with round corners. */
const rr = (x, y, w, h, r) =>
  `M${f(x + r)} ${y}H${f(x + w - r)}A${r} ${r} 0 0 1 ${f(x + w)} ${f(y + r)}V${f(y + h - r)}A${r} ${r} 0 0 1 ${f(x + w - r)} ${f(y + h)}` +
  `H${f(x + r)}A${r} ${r} 0 0 1 ${x} ${f(y + h - r)}V${f(y + r)}A${r} ${r} 0 0 1 ${f(x + r)} ${y}Z`;
const poly = (s) => "M" + s.trim().split(/\s+/).map((p) => p.replace(",", " ")).join("L") + "z";
const polar = (cx, cy, r, deg) => [f(cx + r * Math.cos((deg * Math.PI) / 180)), f(cy - r * Math.sin((deg * Math.PI) / 180))];
const star = (n, R, r, cx, cy) =>
  poly(Array.from({ length: 2 * n }, (_, i) => polar(cx, cy, i % 2 ? r : R, 90 + (i * 180) / n).join(",")).join(" "));
/** A cog with n teeth: R to the tips, r to the valleys; a and b are half-widths in degrees. */
const cog = (n, R, r, a, b) =>
  poly(Array.from({ length: n }, (_, i) => 90 + (i * 360) / n).flatMap((t) => [[r, t - b], [R, t - a], [R, t + a], [r, t + b]].map(([q, d]) => polar(12, 12, q, d).join(","))).join(" "));
/** A four-pointed glint. A larger k makes it fuller. */
const spark = (x, y, r, k) => {
  const c = f(r * k);
  return `M${x} ${f(y - r)}Q${f(x + c)} ${f(y - c)} ${f(x + r)} ${y}Q${f(x + c)} ${f(y + c)} ${x} ${f(y + r)}Q${f(x - c)} ${f(y + c)} ${f(x - r)} ${y}Q${f(x - c)} ${f(y - c)} ${x} ${f(y - r)}Z`;
};
/** Wisp's bookmark, with a notch n deep. */
const mark = (x, y, w, h, n) => poly(`${x},${y} ${f(x + w)},${y} ${f(x + w)},${f(y + h)} ${f(x + w / 2)},${f(y + h - n)} ${x},${f(y + h)}`);

// --- Steps, applied in order ---
/** soft rounds the corners, by half that much outwards. */
const add = (d, soft = 0) => ({ d, soft });
const line = (d, w) => ({ d, w });
const cut = (d, soft = 0) => ({ d, soft, cut: true });
const score = (d, w) => ({ d, w, cut: true });
const at = (step, m) => [step].flat(9).map((s) => ({ ...s, m: [...(s.m || []), m] }));
const turn = (step, deg, cx = 12, cy = 12) => at(step, (ck) => ck.Matrix.rotated((deg * Math.PI) / 180, cx, cy));
const move = (step, x, y) => at(step, (ck) => ck.Matrix.translated(x, y));
const mirror = (step) => [step, at(step, () => [-1, 0, 24, 0, 1, 0, 0, 0, 1])];

const p = (s, soft = 1.4) => add(poly(s), soft);
const G = 1.3; // the gap around a piece that hovers
const wheel = (x, y, r) => [cut(circ(x, y, r + G)), add(circ(x, y, r))];
const haunted = {
  // Places
  unsorted: [mirror(p("4.6,7.6 10.7,7.6 8.9,4.4 2.5,4.4", 1.2)), add(rr(3.6, 9.5, 16.8, 12, 2.2))],
  "all-saves": [add(rr(3.2, 2.2, 17.6, 19.6, 3)), score("M2 12H22", G), cut(rr(9, 6.3, 6, 1.9, 0.95)), cut(rr(9, 16, 6, 1.9, 0.95))],
  favorites: [add(star(5, 10, 6.1, 12, 12.6), 3)],
  tags: [p("3.6,4.8 4.8,3.6 12.6,3.6 20.4,11.4 11.4,20.4 3.6,12.6", 2.4), cut(circ(7.9, 7.9, 1.75))],
  trash: [turn([add(rr(3.2, 4.2, 17.6, 2.9, 1.45)), add(rr(9.3, 2, 5.4, 4, 1.4))], -7), p("5.7,9.8 18.3,9.8 17.2,21 6.8,21", 1.8)],
  settings: [add(cog(8, 10.4, 8, 9, 15), 1.2), cut(circ(12, 12, 3.2))],
  // Spaces
  palette: [add("M12 2.4C17.6 2.4 21.9 6.2 21.9 11.1C21.9 14.9 19.1 16.4 16.5 16.1C14.3 15.8 13.1 17.2 13.8 19C14.5 20.7 13.5 21.7 11.9 21.7C6.4 21.7 2.1 17.4 2.1 12.1S6.4 2.4 12 2.4Z"), [[6.5, 13.4], [8, 8.2], [13, 6.4], [17.3, 9.8]].map(([x, y]) => cut(circ(x, y, 1.5)))],
  quotes: [[0, 10.6].map((x) => move(add("M1.6 8.6C1.6 5.6 3.6 3.8 6.2 3.8C9.2 3.8 11.2 6 11.2 9.6C11.2 14.6 8.6 18.6 5 20.2C3.9 20.7 3.1 19.5 3.9 18.7C5.2 17.3 5.9 15.6 6 13.3C3.4 13.3 1.6 11.4 1.6 8.6Z"), x, 0))],
  ideas: [add(circ(12, 9.7, 7.9)), p("8.2,14 15.8,14 15,17.2 9,17.2", 1), add(rr(8.2, 19.2, 7.6, 2.9, 1.45))],
  reading: [mirror(add("M11.3 6.3C8.8 4.3 5.4 3.7 2.8 4.1Q1.8 4.3 1.8 5.3V17.8Q1.8 18.9 2.9 18.8C6 18.4 8.9 19 11.3 20.9Z"))],
  home: [p("12,3.4 20.6,10.8 18.6,10.8 18.6,20.6 5.4,20.6 5.4,10.8 3.4,10.8", 2), cut("M9.7 23V16a2.3 2.3 0 0 1 4.6 0V23z")],
  travel: [line("M8.4 8V5.4Q8.4 3.2 10.6 3.2H13.4Q15.6 3.2 15.6 5.4V8", 1.9), add(rr(2.2, 6.8, 19.6, 14.6, 3)), score("M6.9 8.9V23", G), score("M17.1 8.9V23", G)],
  music: [p("8.4,4.9 20,2.8 20,6.2 8.4,8.3", 1.2), line("M8.8 6V18", 2), line("M19.6 4V15.8", 2), turn(add(ell(6.2, 18.2, 3.7, 3)), -14, 6.2, 18.2), turn(add(ell(17, 16, 3.7, 3)), -14, 17, 16)],
  folder: [add("M2.6 7.9V5.9Q2.6 3.9 4.6 3.9H8.6Q9.6 3.9 10.3 4.7L11.4 5.9H19.4Q21.4 5.9 21.4 7.9Z", 0.8), add(rr(2.2, 9.6, 19.6, 11, 2.6))],
  heart: [add("M12 21C11.4 21 10.9 20.7 10.3 20.2C5.2 15.9 1.9 12.8 1.9 8.8C1.9 5.6 4.3 3.3 7.3 3.3C9.2 3.3 10.9 4.2 12 5.8C13.1 4.2 14.8 3.3 16.7 3.3C19.7 3.3 22.1 5.6 22.1 8.8C22.1 12.8 18.8 15.9 13.7 20.2C13.1 20.7 12.6 21 12 21Z")],
  bookmark: [add(mark(5.9, 3, 12.2, 18, 4.8), 2)],
  sparkles: [add(spark(9.8, 13.8, 7.8, 0.22), 1), add(spark(18.7, 5.4, 3.4, 0.24), 0.8)],
  lightning: [p("13.7,2.8 4.7,13.2 10.9,13.2 9.9,21.2 19.3,10 12.9,10", 1.8)],
  brush: turn([add(rr(10, 0.2, 4, 11.6, 2)), add("M8.6 13.1H15.4C17.4 17 15.2 20.4 12.6 23.4Q12 24 11.4 23.4C8.8 20.4 6.6 17 8.6 13.1Z")], 45),
  pencil: turn([add(rr(8, -0.2, 8, 4, 1.5)), p("8.7,5.8 15.3,5.8 15.3,17.2 12,23 8.7,17.2")], 45),
  type: [line("M4.6 20L12 4L19.4 20", 3.7), line("M7.6 15.3H16.4", 3)],
  calligraphy: turn([add(rr(7.6, -0.2, 8.8, 3.8, 1.4)), p("8.8,5.6 15.2,5.6 17.6,13 12,23 6.4,13"), cut(circ(12, 12.6, 1.8)), score("M12 13V25", 1.2)], 45),
  "empty-box": [add(rr(2, 3.2, 20, 5.2, 1.8)), add("M3.6 9.7H20.4V18.2Q20.4 20.8 17.8 20.8H6.2Q3.6 20.8 3.6 18.2Z"), cut(rr(8.7, 12.6, 6.6, 2, 1))],
  picture: [add(rr(2.2, 3.4, 19.6, 17.2, 3)), cut(circ(8, 8.7, 1.9)), score("M1 18.6L7.8 13.6L11.6 16.4L16.8 11L23 16.6", G)],
  camera: [p("9,3.9 15,3.9 17,8 7,8", 1.4), add(rr(2, 6.2, 20, 14.6, 3)), wheel(12, 13.4, 3)],
  news: [add(rr(2.2, 3, 14.8, 18, 2.4)), add(rr(18.3, 7.6, 3.5, 13.4, 1.6)), cut(rr(5.2, 6.2, 8.8, 4.6, 1)), cut(rr(5.2, 13.2, 8.8, 1.5, 0.75)), cut(rr(5.2, 16.6, 5.8, 1.5, 0.75))],
  graduation: [p("12,3.7 21.6,8.4 12,13.1 2.4,8.4", 1.6), add("M6 13.2L12 16.2L18 13.2V17Q18 17.8 17.3 18.3C14.2 20.4 9.8 20.4 6.7 18.3Q6 17.8 6 17Z", 0.8), line("M21.2 12V17.4", 1.8)],
  briefcase: [line("M8.4 8V5.4Q8.4 3.2 10.6 3.2H13.4Q15.6 3.2 15.6 5.4V8", 1.9), add(rr(2.2, 6.4, 19.6, 14.6, 3)), score("M1 13H23", G), cut(rr(9.1, 11.6, 5.8, 4.9, 1.4)), add(rr(10.4, 10, 3.2, 5.2, 1))],
  hammer: move(turn([p("3.6,3.4 14.2,3.4 19.4,8.4 3.6,8.4", 1.6), add(rr(7.6, 10.5, 4, 12.4, 2))], 35), 0, 1.4),
  kitchen: [turn([add("M4.4 9.2C4.4 6.8 7.8 5 12 5S19.6 6.8 19.6 9.2Z", 0.8), add(circ(12, 3.9, 1.7))], -5), add("M4.4 12H19.6V17.2Q19.6 21 15.8 21H8.2Q4.4 21 4.4 17.2Z", 0.8), add(rr(1, 12.9, 22, 2.9, 1.45))],
  teacup: [add("M3.4 9.8H16.6V14.6Q16.6 18.2 13 18.2H7Q3.4 18.2 3.4 14.6Z", 0.8), line("M16.4 11.4H18.2Q20.6 11.4 20.6 13.4T18.2 15.4H16.4", 1.8), add(rr(2.6, 19.9, 14.8, 2.2, 1.1)), line("M7.6 7C6.4 5.4 8.8 4.4 7.6 2.6", 1.7), line("M12.4 7C11.2 5.4 13.6 4.4 12.4 2.6", 1.7)],
  leaf: [add("M20.4 2.9Q21.3 2.8 21.3 3.7C21.8 13.2 17.6 19.6 11 19.6C6.8 19.6 4 16.8 4 13C4 6.4 10.6 3.2 20.4 2.9Z"), line("M6.4 17.6L3.2 20.8", 2), score("M8.4 15.6L14.6 9.4", 1.4)],
  paw: [add("M12 11.2C15 11.2 18.4 15 18.4 18C18.4 20.2 16.8 21.3 15 21.3C13.8 21.3 13 20.9 12 20.9S10.2 21.3 9 21.3C7.2 21.3 5.6 20.2 5.6 18C5.6 15 9 11.2 12 11.2Z"), mirror([turn(add(ell(8.6, 5.9, 2.3, 3.2)), -8, 8.6, 5.9), turn(add(ell(3.9, 11.4, 2, 2.8)), -22, 3.9, 11.4)])],
  shopping: [line("M8.3 6.8V6.1a3.7 3.7 0 0 1 7.4 0V6.8", 1.9), p("6,10 18,10 19.4,20.8 4.6,20.8", 2.2)],
  gift: [mirror(line("M11.6 6C8.8 6.2 6.4 5.6 6.4 3.9C6.4 1.6 10.2 1.9 11.6 6Z", 1.7)), add(rr(2, 7.4, 20, 4.8, 1.5)), mirror(add("M4 13.9H10.95V21.2H6.2Q4 21.2 4 19Z", 0.8))],
  map: [p("3,6.2 7.4,4 7.4,17.8 3,20", 1.4), p("9.9,4 14.1,6.2 14.1,20 9.9,17.8", 1.4), p("16.6,6.2 21,4 21,17.8 16.6,20", 1.4)],
  car: [add("M1.8 12.4Q1.8 10.6 3.5 10.2L5 9.9L7.2 6.1Q8.2 4.4 10.2 4.4H13.6Q15.2 4.4 16.4 5.5L20.4 9.6Q22.2 10.4 22.2 12.6V16Q22.2 17.8 20.4 17.8H3.6Q1.8 17.8 1.8 16Z"), cut(poly("8.8,7.4 11,7.4 11,9.6 7.6,9.6"), 0.8), cut(poly("13.2,7.4 14.2,7.4 16.4,9.6 13.2,9.6"), 0.8), wheel(7, 17.6, 2.5), wheel(17, 17.6, 2.5)],
  film: [turn([add(rr(2.4, 4.6, 19.2, 4.4, 1.3)), [7.4, 12.4, 17.4].map((x) => score(`M${x + 1.2} 3L${x - 1.2} 10.6`, G))], -9, 3, 9), add(rr(2.4, 10.3, 19.2, 11, 2.4))],
  game: [add("M7.4 5.8H16.6C20 5.8 22.4 10.4 22.4 15.2C22.4 19.8 18.6 20.2 16.6 17.4L15.6 16H8.4L7.4 17.4C5.4 20.2 1.6 19.8 1.6 15.2C1.6 10.4 4 5.8 7.4 5.8Z"), score("M8 8.6V13", 1.5), score("M5.8 10.8H10.2", 1.5), cut(circ(14.8, 12.2, 1.15)), cut(circ(17.2, 9.6, 1.15))],
  people: [add(circ(8.9, 7.2, 4)), add("M1.8 18.8C1.8 15 4.8 12.6 8.9 12.6S16 15 16 18.8Q16 20.8 14 20.8H3.8Q1.8 20.8 1.8 18.8Z"), add("M15.6 10.7C16.4 9 16.4 6.8 15.6 5.2C17.8 4.6 19.8 6.1 19.8 8.1S17.8 11.4 15.6 10.7Z", 0.8), add("M17.1 13.5C20 13.8 22 15.7 22 18.4Q22 20.4 20 20.4H17.8C18 17.6 18 15.5 17.1 13.5Z", 0.8)],
  wave: turn([[[6.9, 5.7], [10.4, 3.4], [13.9, 3.6], [17.4, 5.9]].map(([x, y]) => line(`M${x} ${y}V14`, 2.5)), add("M5.65 12H18.65V15.4C18.65 19.6 16 22 12.4 22C9.4 22 7.6 20.8 6.2 18.8L1.9 13.5Q1.2 12.4 2.1 11.6T4.2 11.7L5.65 13.4Z")], 12),
  cloud: [add(circ(6.9, 14.2, 5)), add(circ(12.4, 10.4, 6.2)), add(circ(18, 14.9, 4.3)), add(rr(6.9, 12, 11.1, 7.2, 0))],
  information: [add(circ(12, 12, 10)), cut(circ(12, 7.4, 1.5)), cut(rr(10.7, 10.5, 2.6, 7.4, 1.3))],
};

const info = { author: "xcode", version: 1 };
const json = (value) => JSON.stringify(value, null, 2) + "\n";

init().then((ck) => {
  fs.mkdirSync(CATALOG, { recursive: true });
  fs.writeFileSync(path.join(CATALOG, "Contents.json"), json({ info }));
  for (const [icon, steps] of Object.entries(haunted)) {
    const name = `haunted-${icon}`, dir = path.join(CATALOG, `${name}.imageset`);
    let shape = new ck.Path();
    for (const s of [steps].flat(9)) {
      let d = ck.Path.MakeFromSVGString(s.d);
      if (!d) throw new Error(`${name}: bad path ${s.d}`);
      const outline = (width) => d.makeStroked({ width, cap: ck.StrokeCap.Round, join: ck.StrokeJoin.Round, precision: 4 });
      if (s.w) d = outline(s.w);
      else if (s.soft) d = ck.Path.MakeFromOp(d, outline(s.soft), ck.PathOp.Union);
      for (const m of s.m || []) d = new ck.PathBuilder(d).transform(m(ck)).detach();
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
