// Har Macʼning oʻz naqshi: Sources/Chinni/Plate/NaqshPainter.swift ning nusxasi. Oʻsha tanlov bilan oʻsha naqsh chiqadi.
// Naqsh kanvaslarga chiziladi (qizil, yashil, koʻk kanal = uch boʻyoq), sir va yorugʻlikni plate.js beradi.

import { tr } from './words.js';

const SCHOOLS = ['rishton', 'gijduvon', 'xorazm', 'shahrisabz'];
const RIMS = ['anor', 'bodom', 'qalampir', 'lola', 'qochqor', 'atirgul', 'paxta'];
const WALLS = ['islimi', 'ilon', 'zanjira', 'tolqin', 'marjon', 'panjara'];
const WELLS = ['girih', 'gulbarg', 'quyosh', 'mehrob', 'kosagul', 'yulduz'];
const HEARTS = ['lens', 'round', 'tulip', 'swirl'];
const GROUNDS = ['none', 'rim', 'wall', 'well'];
const EDGES = ['line', 'beads', 'teeth', 'scallops'];
const BETWEENS = ['drop', 'sprig', 'star', 'dots'];
const FOLDS = [8, 9, 10, 12, 7, 11], LIPS = [32, 24, 40, 0];

const MILK = [0.968, 0.958, 0.932], CREAM = [0.950, 0.905, 0.800], SNOW = [0.955, 0.964, 0.955];
/** Asosiy, ikkinchi, uchinchi boʻyoq va chinnining oʻzi. Har maktabda ikki xil. */
const COLORS = {
  rishton: [[[0.070, 0.190, 0.560], [0.060, 0.500, 0.570], [0.800, 0.460, 0.130], MILK], [[0.010, 0.330, 0.420], [0.090, 0.200, 0.550], [0.780, 0.420, 0.140], MILK]],
  gijduvon: [[[0.270, 0.130, 0.060], [0.200, 0.400, 0.130], [0.860, 0.580, 0.110], CREAM], [[0.070, 0.235, 0.135], [0.450, 0.160, 0.080], [0.870, 0.610, 0.130], CREAM]],
  xorazm: [[[0.055, 0.135, 0.430], [0.180, 0.470, 0.740], [0.270, 0.690, 0.680], SNOW], [[0.020, 0.265, 0.270], [0.090, 0.270, 0.590], [0.160, 0.650, 0.630], SNOW]],
  shahrisabz: [[[0.500, 0.085, 0.070], [0.100, 0.280, 0.500], [0.870, 0.570, 0.120], CREAM], [[0.340, 0.060, 0.095], [0.720, 0.230, 0.100], [0.890, 0.630, 0.170], MILK]],
};
const WORDS = {
  rishton: tr('Rişton'), gijduvon: tr('Ğijduvon'), xorazm: tr('Xorazm'), shahrisabz: tr('Şahrisabz'),
  anor: [tr('anori'), tr('Anor'), tr('Tökinlik belgisi')], bodom: [tr('bodomi'), tr('Bodom'), tr('Uzoq umr va salomatlik')], qalampir: [tr('qalampiri'), tr('Qalampir'), tr('Yomonlikdan asraydi')],
  lola: [tr('lolasi'), tr('Lola'), tr('Poklik belgisi')], qochqor: [tr('qöçqoragi'), tr('Qöçqorak'), tr('Kuç va jasorat')], atirgul: [tr('atirguli'), tr('Atirgul'), tr('Tinçlik va gözallik')], paxta: [tr('paxtasi'), tr('Paxta'), tr('Özbek çinnisining taniş guli')],
  islimi: [tr('Islimi'), tr('Uzluksiz ösadigan novda')], ilon: [tr('Ilon izi'), tr('Yomon közdan asraydi')], zanjira: [tr('Zanjira'), tr('Bir-biriga örilgan halqalar')], tolqin: [tr('Tölqin'), tr('Aylanib oqadigan suv')], marjon: [tr('Marjon'), tr('Ipga tizilgan munçoq')], panjara: [tr('Panjara'), tr('Ganç derazalardagi töqima')],
  girih: [tr('Girih'), tr('Boşi ham, oxiri ham yöq tugun')], gulbarg: [tr('Gulbarg'), tr('Bir-birini quçgan doiralar')], quyosh: [tr('Quyoş'), tr('Ortadan taralgan nurlar')], mehrob: [tr('Mehrob'), tr('Aylana turgan ravoqlar')], kosagul: [tr('Kosagul'), tr('Qatma-qat oçilgan gul')], yulduz: [tr('Yulduz'), tr('Kökdagi eng yoruğ nuqta')],
};

/** Ilova belgisidagi lagan. */
export const RISHTON = { school: 'rishton', mix: 0, rim: 'anor', wall: 'islimi', well: 'yulduz', heart: 'round', ground: 'wall', edge: 'line', between: 'drop', fold: 8, lobes: 32, hand: 0x4b9301710693n };

export const nameOf = n => `${WORDS[n.school]} ${WORDS[n.rim][0]}`;
/** Chet, devor va oʻrtadagi naqsh: nomi va maʼnosi. */
export const ringsOf = n => [WORDS[n.rim].slice(1), WORDS[n.wall], WORDS[n.well]];

const one = all => all[Math.floor(Math.random() * all.length)];
/** Boshqa bir Macʼning lagani. Yonma-yon ikkitasi bir-biriga oʻxshamaydi. */
export function another(n) {
  const not = (all, v) => one(all.filter(x => x !== v));
  return {
    school: not(SCHOOLS, n.school), mix: one([0, 1]), rim: not(RIMS, n.rim), wall: not(WALLS, n.wall), well: not(WELLS, n.well), heart: one(HEARTS), ground: not(GROUNDS, n.ground),
    edge: one(EDGES), between: one(BETWEENS), fold: one(FOLDS), lobes: one(LIPS), hand: BigInt(Math.floor(Math.random() * 2 ** 48)),
  };
}

export const OWN = 10;
export function ownStyle(n) {
  const [glaze, accent, flower, body] = COLORS[n.school][n.mix];
  return { motif: OWN, glaze, accent, flower, body, lobes: n.lobes, naqsh: n };
}

// MARK: Shakllar. Lagan radiusi 1, y yuqoriga. Shakl boʻlaklardan iborat: { d: buyruqlar, w: chiziq eni yoki 0 }.

const { PI, sin, cos, min, max, abs, hypot } = Math, TAU = 2 * PI;
const LENGTH = { M: 2, L: 2, Q: 4, C: 6, Z: 0 };

/** SVG yozuvidagi yoʻl: faqat katta M L Q C Z. */
function path(text) {
  const d = [], parts = text.match(/[MLQCZ]|-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/g);
  for (let i = 0; i < parts.length;) { const op = parts[i++], n = LENGTH[op]; d.push([op, ...parts.slice(i, i + n).map(Number)]); i += n; }
  return [{ d, w: 0 }];
}
const polygon = points => [{ d: [...points.map((p, i) => [i ? 'L' : 'M', ...p]), ['Z']], w: 0 }];
const map = (shape, f, k = 1) => shape.map(({ d, w, cap, clip }) => {
  const along = c => c.map(([op, ...v]) => { const out = [op]; for (let i = 0; i < v.length; i += 2) out.push(...f(v[i], v[i + 1])); return out; });
  return { d: along(d), w: w * k, cap, clip: clip && along(clip) };
});
/** Toʻldiriladigan boʻlaklar bitta yoʻlga qoʻshiladi, ilovadagidek. */
function joined(all) {
  const flat = all.flat(), filled = flat.filter(i => !i.w);
  return [...filled.length ? [{ d: filled.flatMap(i => i.d), w: 0 }] : [], ...flat.filter(i => i.w)];
}
const moved = (shape, x = 0, y = 0, { scale = 1, turn = 0, flip = false } = {}) => {
  const c = cos(turn) * scale, s = sin(turn) * scale, k = flip ? -1 : 1;
  return map(shape, (a, b) => [x + k * a * c - b * s, y + k * a * s + b * c], scale);
};
const flipped = shape => moved(shape, 0, 0, { flip: true });
const outline = (shape, width, cap = 'round') => shape.map(i => ({ ...i, w: i.w + width, cap }));
const swollen = (shape, by) => [...shape, ...outline(shape, by * 2)];

function leaf(length, width, lean = 0) {
  return path(`M0 0C${width * .72 - lean * .15} ${length * .22} ${width * .55 + lean * .55} ${length * .72} ${lean} ${length}C${-width * .55 + lean * .55} ${length * .72} ${-width * .72 - lean * .15} ${length * .22} 0 0Z`);
}
function dot(r, x = 0, y = 0) {
  const k = r * .5522847498;
  return path(`M${x + r} ${y}C${x + r} ${y + k} ${x + k} ${y + r} ${x} ${y + r}C${x - k} ${y + r} ${x - r} ${y + k} ${x - r} ${y}C${x - r} ${y - k} ${x - k} ${y - r} ${x} ${y - r}C${x + k} ${y - r} ${x + r} ${y - k} ${x + r} ${y}Z`);
}
/** Nuqtalar boʻylab moʻyqalam izi, eni `width` aytganidek. */
function brush(points, width) {
  const n = points.length - 1, left = [], right = [];
  points.forEach((p, i) => {
    const a = points[max(0, i - 1)], b = points[min(n, i + 1)], d = max(1e-6, hypot(b[0] - a[0], b[1] - a[1])), w = width(i / n) / 2;
    const nx = -(b[1] - a[1]) / d * w, ny = (b[0] - a[0]) / d * w;
    left.push([p[0] + nx, p[1] + ny]); right.push([p[0] - nx, p[1] - ny]);
  });
  const ends = [[points[0], 0], [points[n], 1]].filter(([, t]) => width(t) > .002).map(([p, t]) => dot(width(t) / 2, ...p));
  return joined([polygon([...left, ...right.reverse()]), ...ends]);
}
const curl = (x, y, radius, start, turns, end = .16, steps = 40) => Array.from({ length: steps + 1 }, (_, i) => {
  const t = i / steps, a = start + turns * TAU * t, r = radius * (1 - (1 - end) * t ** .85);
  return [x + r * cos(a), y + r * sin(a)];
});
const arc = (a, c, b, steps = 18) => Array.from({ length: steps + 1 }, (_, i) => { const t = i / steps, s = 1 - t; return [0, 1].map(k => s * s * a[k] + 2 * s * t * c[k] + t * t * b[k]); });
/** Tasmani lagan atrofida bukadi: x aylana boʻylab, y tashqariga. */
const bent = (shape, turn, radius) => map(shape, (x, y) => { const a = turn + x / radius, r = radius + y; return [sin(a) * r, cos(a) * r]; });
const round = (shape, count, radius, shift = 0, mirrored = false) => {
  const other = mirrored ? flipped(shape) : shape;
  return joined(Array.from({ length: count }, (_, i) => bent(i % 2 ? other : shape, (i + shift) / count * TAU, radius)));
};
const turned = (shape, count, shift = 0) => joined(Array.from({ length: count }, (_, i) => moved(shape, 0, 0, { turn: -(i + shift) / count * TAU })));

/** Bir gulbarg ikkinchisidan biroz farq qiladi, har safar bir xil. */
function handOf(seed) {
  let state = BigInt(seed);
  const m = v => BigInt.asUintN(64, v);
  const next = () => {
    state = m(state + 0x9E3779B97F4A7C15n);
    let z = state;
    z = m((z ^ (z >> 30n)) * 0xBF58476D1CE4E5B9n);
    z = m((z ^ (z >> 27n)) * 0x94D049BB133111EBn);
    return Number((z ^ (z >> 31n)) >> 11n) / 2 ** 53;
  };
  return (a, b) => a + (b - a) * next();
}

// MARK: Chizish

const INKS = { main: '#f00', second: '#0f0', third: '#00f', bare: '#000' };
/** Barglarda koʻk kanal: barg ostidagi naqshni qayerda yopishi. */
const LEAF_INKS = { main: '#f0f', second: '#0ff', bare: '#00f' };
const WELL = .476, WALL = [.514, .688], RIM = [.734, .940], WALL_AT = .601, RIM_AT = .837, HALO = .0062;

function sheet(side) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = side;
  const c = canvas.getContext('2d', { alpha: false });
  c.fillStyle = '#000'; c.fillRect(0, 0, side, side);
  c.setTransform(side / 2, 0, 0, -side / 2, side / 2, side / 2);
  c.lineJoin = 'round';
  return c;
}
function trace(d) {
  const p = new Path2D();
  for (const [op, a, b, c, e, f, g] of d) {
    if (op === 'M') p.moveTo(a, b); else if (op === 'L') p.lineTo(a, b); else if (op === 'Q') p.quadraticCurveTo(a, b, c, e); else if (op === 'C') p.bezierCurveTo(a, b, c, e, f, g); else p.closePath();
  }
  return p;
}
function ink(c, shape, color) {
  c.fillStyle = c.strokeStyle = color;
  for (const { d, w, cap, clip } of shape) {
    if (clip) { c.save(); c.clip(trace(clip)); }
    if (w) { c.lineWidth = w; c.lineCap = cap === 'butt' ? 'butt' : 'round'; c.lineJoin = cap === 'butt' ? 'miter' : 'round'; c.stroke(trace(d)); } else c.fill(trace(d));
    if (clip) c.restore();
  }
}

/** Beshta kanvas: asl naqsh, barglar, gullar, barglar qachon chiqishi (va zarhal joyi), gullar qachon chiqishi (va gul joyi). */
export function paintNaqsh(n, side = 1024) {
  const base = sheet(side), leaves = sheet(side), flowers = sheet(side), leafBirth = sheet(side), flowerBirth = sheet(side);
  const hand = handOf(n.hand), starts = new Set();
  const wide = ['paxta', 'qochqor', 'atirgul'].includes(n.rim), f = n.fold;
  const count = { 7: 14, 8: wide ? 12 : 16, 9: wide ? 12 : 18, 10: wide ? 14 : 20, 11: wide ? 11 : 16 }[f] ?? (wide ? 12 : 18);

  // Boʻyalgan zaminda och va toʻq oʻrin almashadi.
  let inverse = false;
  const SWAP = { main: 'bare', bare: 'main', second: 'third', third: 'third' };
  const put = (shape, i) => ink(base, shape, INKS[inverse ? SWAP[i] : i]);
  const ring = (r, w, i) => ink(base, outline(dot(r), w), INKS[i]);
  const ground = ([a, b]) => { ring((a + b) / 2, b - a + .012, 'main'); inverse = true; };

  // Gul: keng tashqi gulbarg, ichida kichigi, oʻrtasi och.
  function rosette(r, petals, outer = 'main', inner = 'third') {
    const step = TAU / petals, w = r * sin(step / 2);
    const petal = path(`M0 ${r * .18}C${w * .75} ${r * .42} ${w * 1.32} ${r * .94} ${w * .55} ${r}Q${w * .18} ${r * 1.02} 0 ${r * .90}Q${-w * .18} ${r * 1.02} ${-w * .55} ${r}C${-w * 1.32} ${r * .94} ${-w * .75} ${r * .42} 0 ${r * .18}Z`);
    const all = (p, shift = 0) => joined(Array.from({ length: petals }, (_, i) => moved(p, 0, 0, { turn: (i + shift) * step })));
    return [[all(petal), outer], [all(moved(leaf(r * .42, w * .55), 0, r * .40)), 'bare'], [all(moved(leaf(r * .50, w * 1.15), 0, r * .06), .5), 'bare'],
      [all(moved(leaf(r * .40, w * .78), 0, r * .10), .5), inner], [dot(r * .17), 'bare'], [dot(r * .115), outer]];
  }

  /** Laganga nom beradigan katta naqsh. */
  function rimMotif(s) {
    const line = .0062 / s, at = p => moved(p, 0, 0, { scale: s });
    const parts = {
      bodom() {
        const drop = path('M0 -.5C.2 -.5 .34 -.35 .34 -.13C.34 .06 .12 .12 .05 .27C0 .4 .08 .52 .22 .5C0 .55 -.17 .4 -.22 .16C-.26 .02 -.34 -.04 -.34 -.16C-.34 -.36 -.2 -.5 0 -.5Z');
        return [[drop, 'main', 1], [drop, 'bare', 1], [outline(drop, line * 2.3).map(i => ({ ...i, clip: i.d })), 'main', 1], [moved(drop, 0, -.085, { scale: .6 }), 'main', 1], [moved(leaf(.34, .20), 0, -.34), 'third', 1],
          [joined([-.2, 0, .2].map(x => dot(.030, x, -.60))), 'second']];
      },
      anor() {
        const body = path('M.08 .2C.23 .18 .33 .04 .33 -.12C.33 -.31 .17 -.42 0 -.42C-.17 -.42 -.33 -.31 -.33 -.12C-.33 .04 -.23 .18 -.08 .2Z');
        const crown = path('M-.085 .17Q-.1 .31 -.2 .46Q-.12 .42 -.065 .35Q-.03 .42 0 .52Q.03 .42 .065 .35Q.12 .42 .2 .46Q.1 .31 .085 .17Z');
        const seeds = joined([[0, -.27], [-.075, -.18], [.075, -.18], [0, -.13], [-.055, -.055], [.055, -.055], [0, .01]].map(p => dot(.036, ...p)));
        return [[body, 'main'], [crown, 'main'], [moved(leaf(.46, .44), 0, -.36), 'bare'], [seeds, 'third'],
          [joined([moved(leaf(.30, .17, .06), .10, -.44, { turn: -1.25 }), moved(leaf(.30, .17, -.06), -.10, -.44, { turn: 1.25 })]), 'second']];
      },
      qalampir() {
        const body = path('M-.16 .25C-.27 -.12 0 -.42 .3 -.5C.13 -.26 .26 -.02 .17 .25Q0 .35 -.16 .25Z');
        const cap = path('M-.22 .2Q-.15 .38 0 .42Q.16 .38 .23 .2Q.17 .27 .1 .27Q.04 .25 0 .18Q-.03 .25 -.09 .27Q-.16 .27 -.22 .2Z');
        const shine = brush(arc([-.07, .16], [-.13, -.12], [.10, -.34]), t => .055 * sin(PI * min(1, t * .9 + .08)));
        return [[body, 'main', 1], [shine, 'bare', 1], [swollen(cap, line * .8), 'bare', 1], [cap, 'second', 1], [brush(arc([0, .38], [0, .50], [-.13, .54]), t => .055 - .015 * t), 'second', 1]];
      },
      lola() {
        const outer = path('M0 -.1C-.33 -.1 -.31 .22 -.29 .47C-.17 .38 -.05 .26 0 .06Z'), middle = moved(leaf(.50, .30), 0, .01);
        const green = joined([moved(leaf(.42, .17, .12), .01, -.50, { turn: -.62 }), moved(leaf(.42, .17, -.12), -.01, -.50, { turn: .62 })]);
        return [[green, 'second'], [brush(arc([0, -.12], [.03, -.30], [0, -.52]), () => .045), 'main'], [joined([outer, flipped(outer)]), 'main'], [swollen(middle, line), 'bare'], [middle, 'third']];
      },
      qochqor() {
        const horn = brush([[0, -.50], [.005, -.34], [.02, -.18], [.05, -.04], ...curl(.29, .12, .24, PI * 1.02, -1.28, .22)], t => .115 - .060 * t);
        const feet = joined([moved(leaf(.28, .16, .05), .03, -.46, { turn: -1.05 }), moved(leaf(.28, .16, -.05), -.03, -.46, { turn: 1.05 })]);
        return [[joined([horn, flipped(horn)]), 'main'], [moved(leaf(.40, .26), 0, .14), 'third'], [feet, 'second'], [joined([dot(.05, .29, .12), dot(.05, -.29, .12)]), 'third']];
      },
      atirgul: () => rosette(.47, 8),
      paxta() {
        const lobes = [[0, .21], [-.20, .07], [.20, .07], [-.10, -.11], [.10, -.11]], boll = joined(lobes.map(p => dot(.165, ...p)));
        const seams = joined(lobes.map(([x, y]) => brush(arc([0, .03], [x * .4 + y * .18, .03 + (y - .03) * .4], [x * .86, y * .86]), t => .030 * (1 - t * .7))));
        const sepal = (turn, l) => moved(leaf(l, .19), 0, -.26, { turn }), cup = joined([sepal(-1.15, .42), sepal(1.15, .42), sepal(-1.95, .24), sepal(1.95, .24)]);
        return [[brush([[0, -.24], [0, -.38], [0, -.54]], () => .055), 'main'], [swollen(boll, line * 1.3), 'main'], [boll, 'bare'], [seams, 'main'], [dot(.05, 0, .03), 'third'], [swollen(cup, line * .8), 'bare'], [cup, 'second']];
      },
    }[n.rim]();
    return parts.map(([p, i, leans]) => [at(p), i, !!leans]);
  }
  function betweenMotif(s) {
    const at = p => moved(p, 0, 0, { scale: s });
    return {
      drop: () => [[moved(leaf(.74, .35), 0, -.10), 'main'], [joined([dot(.085, 0, -.33), dot(.055, 0, -.58)]), 'second']],
      sprig() { const side = moved(leaf(.52, .24, .10), 0, -.36, { turn: -.80 }); return [[joined([side, flipped(side)]), 'second'], [moved(leaf(.80, .27), 0, -.24), 'main'], [brush([[0, -.7], [0, -.2]], () => .05), 'main']]; },
      star: () => [[joined([0, 1, 2, 3].map(i => moved(leaf(.36, .26), 0, .06, { turn: i * PI / 2 }))), 'main'], [dot(.075, 0, .06), 'bare'], [joined([dot(.06, 0, -.52), dot(.06, 0, .62)]), 'second']],
      dots: () => [[joined([[0, .34], [-.17, .05], [.17, .05]].map(p => dot(.105, ...p))), 'second'], [moved(leaf(.52, .20), 0, -.70), 'main']],
    }[n.between]().map(([p, i]) => [at(p), i]);
  }

  // MARK: Doim turadigan qismi

  function paintWell() {
    const R = WELL - .004;
    const star = (outer, inner) => polygon(Array.from({ length: f * 2 }, (_, i) => { const a = i / (f * 2) * TAU, r = i % 2 ? inner : outer; return [sin(a) * r, cos(a) * r]; }));
    ({
      girih() {
        weave(max(2, Math.round(f * .36)), R);
        put(turned(moved(leaf(.050, .030), 0, R - .070), f), 'second');
        const gap = R * sin(PI / f);
        put(turned(moved(leaf(gap * .95, gap * .52), 0, R - gap * 1.12), f, .5), 'main');
        put(turned(moved(leaf(gap * .50, gap * .22), 0, R - gap * .96), f, .5), 'third');
        const arm = moved(leaf(gap * .62, gap * .26, gap * .10), 0, R - gap * 1.10, { turn: -.95 });
        put(turned(joined([arm, flipped(arm)]), f, .5), 'second');
      },
      gulbarg() {
        put(outline(turned(dot(R / 2, 0, R / 2), f), .0058), 'main');
        put(turned(moved(leaf(.105, .050), 0, .352), f), 'main');
        put(turned(moved(leaf(.062, .026), 0, .372), f), 'bare');
        put(turned(moved(leaf(.070, .034), 0, .268), f, .5), 'second');
        put(turned(dot(.0085, 0, .436), f, .5), 'third');
      },
      quyosh() {
        const m = f * 2, w = TAU * .30 / m, ray = moved(leaf(.285, w * .92), 0, .172);
        put(turned(ray, f), 'main');
        put(turned(moved(leaf(.16, w * .26), 0, .225), f), 'bare');
        put(turned(ray, f, .5), 'main');
        put(turned(moved(leaf(.255, w * .72), 0, .188), f, .5), 'bare');
        put(turned(moved(leaf(.185, w * .48), 0, .210), f, .5), 'second');
        put(turned(dot(.0080, 0, .448), m, .5), 'third');
        put(outline(dot(.158), .0050), 'main');
      },
      mehrob() {
        const w = TAU * .36 / f / 2;
        const ogee = k => { const y = .250 + .018 * (1 - k) * 6; return path(`M${-w * k} ${y}C${-w * 1.22 * k} ${.250 + .150 * k} ${-w * .24 * k} ${.250 + .135 * k} 0 ${.250 + .212 * k}C${w * .24 * k} ${.250 + .135 * k} ${w * 1.22 * k} ${.250 + .150 * k} ${w * k} ${y}`); };
        put(outline(turned(ogee(1), f), .0095, 'butt'), 'main');
        put(outline(turned(ogee(.80), f), .0036, 'butt'), 'main');
        put(outline(dot(.246), .0100), 'main');
        put(outline(dot(.231), .0034), 'main');
        const arms = moved(leaf(.058, .026, .012), 0, .282, { turn: -.85 });
        put(turned(moved(leaf(.088, .050), 0, .300), f), 'third');
        put(turned(joined([arms, flipped(arms)]), f), 'second');
        put(turned(moved(leaf(.066, .036), 0, .398), f, .5), 'main');
        put(turned(dot(.0072, 0, .378), f, .5), 'second');
        put(turned(moved(leaf(.036, .024), 0, .186), f * 2), 'second');
      },
      kosagul() {
        const w = TAU * .36 / f;
        const wide = path(`M0 .15C${w * .60} .25 ${w * .72} .43 ${w * .30} .452Q${w * .10} .462 0 .436Q${-w * .10} .462 ${-w * .30} .452C${-w * .72} .43 ${-w * .60} .25 0 .15Z`);
        put(turned(wide, f), 'main');
        put(turned(moved(wide, 0, .030, { scale: .90 }), f), 'bare');
        put(turned(joined([-.42, -.21, 0, .21, .42].map(k => brush(arc([k * w * .35, .30], [k * w * .62, .36], [k * w * .80, .418 - abs(k) * .03]), t => .0052 * (1 - t * .6)))), f), 'main');
        put(turned(moved(leaf(.215, w * .66), 0, .120), f, .5), 'bare');
        put(turned(moved(leaf(.195, w * .54), 0, .128), f, .5), 'second');
        put(turned(moved(leaf(.110, w * .20), 0, .165), f, .5), 'bare');
        put(turned(dot(.0095, 0, .420), f, .5), 'third');
      },
      yulduz() {
        put(star(.470, .300), 'main'); put(star(.442, .284), 'bare'); put(star(.424, .274), 'main'); put(star(.300, .206), 'bare');
        put(turned(moved(leaf(.060, .026), 0, .322), f), 'third');
        put(turned(moved(leaf(.076, .044), 0, .376), f, .5), 'second');
        put(turned(dot(.0072, 0, .352), f, .5), 'main');
        put(outline(star(.284, .198), .0040, 'butt'), 'main');
      },
    })[n.well]();
  }
  /** Bitta aylananing vatarlari: ikki qavat tasma, navbat bilan ostidan va ustidan oʻtadi. */
  function weave(skip, R) {
    const far = R * cos(PI * skip / f), half = R * sin(PI * skip / f), wide = f > 10 ? .0165 : .0200, slit = wide * .36;
    const straps = (a, b, w) => joined(Array.from({ length: f }, (_, j) => moved(polygon([[a, far - w / 2], [b, far - w / 2], [b, far + w / 2], [a, far + w / 2]]), 0, 0, { turn: -TAU * (j + skip / 2) / f })));
    put(straps(-half, half, wide), 'main');
    put(straps(-half, half, slit), 'bare');
    const meets = [];
    for (let k = 1; k < f; k++) {
      const d = TAU * k / f;
      if (abs(sin(d)) <= 1e-4) continue;
      const at = far * (1 - cos(d)) / sin(d);
      if (abs(at) < half - .002) meets.push([at, d]);
    }
    meets.sort((a, b) => a[0] - b[0]).forEach(([at, d], i) => {
      if (i % 2) return;
      const reach = min(.030, wide * .62 / abs(sin(d)) + .004);
      put(straps(at - reach, at + reach, wide + .0085), 'bare');
      put(straps(at - reach - .003, at + reach + .003, wide), 'main');
      put(straps(at - reach - .006, at + reach + .006, slit), 'bare');
    });
  }
  function paintHeart() {
    const r = n.well === 'quyosh' || n.well === 'kosagul' ? .135 : .165, w = TAU * r * .62 / f;
    ({
      lens() { put(turned(moved(leaf(r * .86, w), 0, r * .12), f), 'main'); put(turned(moved(leaf(r * .34, w * .44), 0, r * .72), f, .5), 'second'); },
      round() {
        put(turned(joined([dot(w * .52, 0, r * .78), moved(leaf(r * .80, w * .9), 0, r * .08)]), f), 'main');
        put(turned(dot(w * .20, 0, r * .80), f), 'bare');
        put(turned(dot(w * .17, 0, r * 1.02), f, .5), 'second');
      },
      tulip() {
        put(turned(path(`M0 ${r * .14}C${w * .72} ${r * .40} ${w * .60} ${r * .80} ${w * .50} ${r}Q${w * .16} ${r * .84} 0 ${r * .72}Q${-w * .16} ${r * .84} ${-w * .50} ${r}C${-w * .60} ${r * .80} ${-w * .72} ${r * .40} 0 ${r * .14}Z`), f), 'main');
        put(turned(moved(leaf(r * .30, w * .32), 0, r * .80), f), 'third');
      },
      swirl() { put(turned(moved(leaf(r * .94, w * .95, r * .42), 0, r * .13), f), 'main'); put(turned(moved(leaf(r * .50, w * .42, r * .20), 0, r * .52), f, .62), 'second'); },
    })[n.heart]();
    put(dot(r * .200), 'bare'); put(dot(r * .150), 'third'); put(dot(r * .055), 'bare');
  }
  function paintWall() {
    const c = count, r = WALL_AT, w = TAU * r / c, h = .132;
    const wave = (amplitude, phase = 0, k = 1) => Array.from({ length: 25 }, (_, i) => { const t = i / 24 - .5; return [t * w, amplitude * k * cos(TAU * t + phase)]; });
    const go = (shape, i, shift = 0, m = c) => put(round(shape, m, r, shift), i);
    ({
      islimi() {
        go(brush(wave(h * .27), () => .0070), 'main');
        const up = brush([[-w * .27, 0], ...curl(-w * .02, -h * .13, h * .24, PI * .86, -.78, .42)], t => .0062 - .0020 * t), tip = moved(leaf(h * .34, h * .23), 0, -h * .17, { turn: 2.55 });
        go(up, 'main'); go(tip, 'second');
        go(moved(up, w * .5, 0, { turn: PI }), 'main'); go(moved(tip, w * .5, 0, { turn: PI }), 'second');
        const small = leaf(h * .30, h * .17, h * .05);
        go(moved(small, w * .23, h * .05, { turn: -.75 }), 'main'); go(moved(small, -w * .27, -h * .05, { turn: PI - .75 }), 'main');
      },
      ilon() {
        go(brush(wave(h * .24), () => .0170), 'main'); go(brush(wave(h * .24), () => .0046), 'bare');
        for (const y of [h * .25, -h * .25]) go(brush(wave(h * .24).map(p => [p[0], p[1] * .62 + y]), () => .0034), 'main');
        go(dot(.0100, 0, -h * .20), 'third'); go(dot(.0100, 0, h * .20), 'second', .5);
      },
      zanjira() {
        const a = wave(h * .30), b = wave(h * .30, PI);
        for (const s of [a, b]) { go(brush(s, () => .0280), 'bare'); go(brush(s, () => .0190), 'main'); go(brush(s, () => .0070), 'bare'); }
        go(brush(a.slice(4, 9), () => .0280), 'bare'); go(brush(a.slice(2, 11), () => .0190), 'main'); go(brush(a.slice(1, 12), () => .0070), 'bare');
        go(dot(.0120), 'third'); go(dot(.0120), 'second', .5);
      },
      tolqin() {
        const q = min(w * .25, h * .33), top = [w * .08, h * .10], foot = -h * .40;
        const climb = arc([-w * .62, foot], [top[0] - q, foot], [top[0] - q, top[1]]);
        put(outline(dot(r + foot), .0085), 'main');
        go(brush([...climb.slice(0, -1), ...curl(...top, q, PI, -1.30, .24)], t => .0085 + .0075 * sin(PI * min(1, t * 1.25)) - .0020 * t), 'main');
        go(moved(leaf(h * .36, h * .20, -h * .07), w * .36, foot + h * .16, { turn: -.30 }), 'second');
        go(dot(.0066, w * .42, h * .36), 'third');
      },
      marjon() {
        put(outline(dot(r), .0040), 'main');
        go(dot(.0350), 'bare'); go(outline(dot(.0310), .0058), 'main'); go(dot(.0190), 'second'); go(dot(.0070), 'bare');
        go(joined([leaf(h * .42, h * .20), moved(leaf(h * .42, h * .20), 0, 0, { turn: PI })]), 'main', .5);
        go(joined([[-1, 1], [1, 1], [-1, -1], [1, -1]].map(([x, y]) => dot(.0062, x * w * .13, y * .030))), 'third', .5);
      },
      panjara() {
        const m = c * 2, u = TAU * r / m, top = h * .52;
        go(joined([1, -1].map(k => brush(arc([-u / 2, -top * k], [0, 0], [u / 2, top * k], 8), () => .0054))), 'main', 0, m);
        go(moved(leaf(top * .72, u * .34), 0, -top * .36), 'second', .5, m);
        go(dot(.0080), 'main', 0, m);
        go(joined([dot(.0062, 0, top * .74), dot(.0062, 0, -top * .74)]), 'third', 0, m);
      },
    })[n.wall]();
  }
  function paintRim() {
    const room = TAU * RIM_AT / count;
    for (const [p, i, leans] of rimMotif(min(.168, room * .80))) put(round(p, count, RIM_AT, 0, leans), i);
    for (const [p, i] of betweenMotif(min(.13, room * .42))) put(round(p, count, RIM_AT, .5), i);
  }
  function paintEdges() {
    ring(.490, .0115, 'main'); ring(.505, .0034, 'main'); ring(.699, .0034, 'main'); ring(.714, .0110, 'main'); ring(.951, .0042, 'main');
    const m = count * 6, step = TAU * .727 / m, tooth = (foot, tip) => polygon([[-step * .36, foot], [step * .36, foot], [0, tip]]);
    inverse = n.ground === 'rim';
    if (n.edge === 'line') put(outline(dot(.7265), .0030), 'second');
    if (n.edge === 'beads') put(round(dot(.0056), m, .7285), 'main');
    if (n.edge === 'teeth') { put(round(tooth(-.008, .010), m, .729), 'main'); put(round(tooth(.009, -.009), m, .940), 'main'); }
    if (n.edge === 'scallops') { const w = TAU * .94 / m; put(round(brush(arc([-w / 2, .008], [0, -.018], [w / 2, .008]), () => .0034), m, .940), 'main'); }
    inverse = false;
  }

  // MARK: Oʻsadigan qismi

  const gray = v => Math.round(min(1, max(0, v)) * 255), flowerSpots = [];
  /** Oʻsgan narsa ostini ochiq chinni bilan yopadi va vaqtini yozadi: markazda t0, chetida t1. */
  function sprout(shape, [t0, t1], [x, y], reach, isFlower = false) {
    starts.add(t0);
    const birth = isFlower ? flowerBirth : leafBirth, hours = birth.createRadialGradient(x, y, 0, x, y, reach);
    hours.addColorStop(0, `rgb(${gray(t0)} ${gray(t0)} 0)`); hours.addColorStop(1, `rgb(${gray(t1)} ${gray(t0)} 0)`);
    // Shakldan kengroq: kichraytirilganda qoʻshnisining vaqti aralashmasin.
    for (const part of [shape, ...[2, 4, 8].map(k => outline(shape, HALO * k))]) ink(birth, part, hours);
    for (const part of [shape, outline(shape, HALO * 2)]) {
      ink(isFlower ? flowers : leaves, part, isFlower ? INKS.bare : LEAF_INKS.bare);
      if (isFlower) flowerSpots.push(part);
    }
  }
  const delay = turn => abs(turn - Math.round(turn)) * 2;
  const paintLeaf = (p, i) => ink(leaves, p, LEAF_INKS[i]), paintFlower = (p, i) => ink(flowers, p, INKS[i]);

  function growOnWall() {
    const c = count, r = WALL_AT, k = c > 14 ? Math.floor(c / 2) : c;
    for (let i = 0; i < k; i++) {
      const turn = (i + (n.wall === 'marjon' ? 0 : .25 * k / c)) / k, a = turn * TAU, size = .047 * hand(.94, 1.06), lean = hand(-.12, .12), at = [sin(a) * r, cos(a) * r];
      const arm = moved(leaf(size * 1.75, size * .80, size * .30), size * .35, 0, { turn: -1.42 + lean }), green = bent(joined([arm, flipped(arm)]), a, r), t = .05 + .16 * delay(turn);
      sprout(green, [t, t + .13], at, size * 2.2);
      paintLeaf(green, 'second');
      const flower = rosette(size, 5, 'third', 'main').map(([p, i]) => [bent(p, a, r), i]), t2 = .20 + .18 * delay(turn);
      sprout(flower[0][0], [t2, t2 + .14], at, size, true);
      for (const [p, i] of flower) paintFlower(p, i);
    }
  }
  function bloom(r) {
    const five = p => joined([0, 1, 2, 3, 4].map(i => moved(p, 0, 0, { turn: i / 5 * TAU })));
    if (n.between === 'drop') return rosette(r, 5, 'third', 'main');
    if (n.between === 'star') return rosette(r, 6, 'third', 'second');
    if (n.between === 'dots') return [[joined([five(dot(r * .36, 0, r * .62)), dot(r * .4)]), 'third'], [five(moved(leaf(r * .46, r * .16), 0, r * .26)), 'bare'], [dot(r * .26), 'bare'], [dot(r * .18), 'main']];
    const cup = turn => moved(leaf(r * 1.55, r * .92), 0, -r * .55, { turn });
    return [[joined([-.62, .62, 0].map(cup)), 'third'], [outline(cup(0), r * .10), 'bare'], [moved(leaf(r * .8, r * .34), 0, -r * .30), 'main']];
  }
  function growOnRim() {
    const r = RIM_AT, size = min(.050, TAU * r / count * .21);
    for (let i = 0; i < count; i++) {
      const turn = (i + .5) / count, a = turn * TAU, late = delay(turn), place = p => bent(p, a, r), spot = y => [sin(a) * (r + y), cos(a) * (r + y)];
      const sway = hand(-.010, .010), stalk = brush(arc([0, -.098], [sway * 2, -.045], [0, .030]), t => .0072 - .0022 * t);
      const l = moved(leaf(size * 1.70, size * .86, size * .34), 0, -.080, { turn: -.92 }), pair = [l, flipped(l)], t = .10 + .24 * late;
      sprout(place(joined([stalk, ...pair, brush([[0, -.070], [0, 0]], () => .024)])), [t, t + .16], spot(-.098), .13);
      paintLeaf(place(joined(pair)), 'second'); paintLeaf(place(stalk), 'main');
      const flower = bloom(size).map(([p, i]) => [place(moved(p, 0, .030)), i]), t2 = .34 + .32 * late;
      sprout(flower[0][0], [t2, t2 + .15], spot(.030), size, true);
      for (const [p, i] of flower) paintFlower(p, i);
    }
  }
  function growInWell() {
    const open = .268, w = TAU * open * .70 / f, green = turned(moved(leaf(.170, w * .74), 0, .160), f, .5);
    sprout(green, [.47, .62], [0, 0], .33);
    paintLeaf(green, 'second');
    paintLeaf(turned(brush([[0, .20], [0, .26], [0, .312]], t => .0050 * (1 - t * .7)), f, .5), 'bare');
    const petals = turned(path(`M0 .06${{
      lens: `C${w * .95} .12 ${w * .62} ${open * .90} 0 ${open}C${-w * .62} ${open * .90} ${-w * .95} .12 0 .06`,
      round: `C${w * .80} .13 ${w * 1.05} ${open * 1.01} 0 ${open}C${-w * 1.05} ${open * 1.01} ${-w * .80} .13 0 .06`,
      tulip: `C${w * .75} .12 ${w * .92} ${open * .90} ${w * .30} ${open}Q${w * .08} ${open * .985} 0 ${open * .915}Q${-w * .08} ${open * .985} ${-w * .30} ${open}C${-w * .92} ${open * .90} ${-w * .75} .12 0 .06`,
      swirl: `C${w * .85} .105 ${w} ${open * .80} ${w * .55} ${open * .985}C${-w * .35} ${open * .96} ${-w * .85} .15 0 .06`,
    }[n.heart]}Z`), f);
    sprout(joined([petals, dot(.13)]), [.69, .98], [0, 0], open, true);
    paintFlower(petals, 'third');
    paintFlower(outline(petals, .0062), 'main');
    paintFlower(turned(joined([-.55, 0, .55].map(k => brush(arc([k * w * .12, .135], [k * w * .50, .180], [k * w * .42, open * (.90 - abs(k) * .10)]), t => .0050 * (1 - t * .75)))), f), 'main');
    const inner = turned(moved(leaf(.120, w * .60), 0, .034), f, .5);
    paintFlower(swollen(inner, .0045), 'bare'); paintFlower(inner, 'main');
    paintFlower(turned(moved(leaf(.052, w * .24), 0, .078), f, .5), 'bare');
    paintFlower(dot(.046), 'bare'); paintFlower(dot(.036), 'second');
    paintFlower(turned(dot(.0050, 0, .024), max(5, Math.floor(f / 2))), 'bare');
  }
  /** Zarhal eng oxirida. Qachon chiqishini sheyderdagi goldBegins biladi. */
  function gild() {
    leafBirth.globalCompositeOperation = flowerBirth.globalCompositeOperation = 'lighten';
    const gold = (p, begins) => { starts.add(begins); ink(leafBirth, p, '#00f'); };
    for (const [r, w, t] of [[.4975, .0060, .90], [.7065, .0060, .93], [.9595, .0070, .965]]) gold(outline(dot(r), w), t);
    for (let i = 0; i < count; i++) {
      const turn = (i + .5) / count;
      gold(bent(dot(.0085, 0, .030), turn * TAU, RIM_AT), .73 + .09 * delay(turn));
      for (const s of [-1, 1]) gold(bent(dot(.0052, s * .030, .090), turn * TAU, RIM_AT), .83 + .06 * delay(turn));
    }
    gold(turned(dot(.0068, 0, .352), f, .5), .87);
    gold(outline(dot(.0405), .0052), .80);
    for (const p of flowerSpots) ink(flowerBirth, p, '#00f');
  }

  if (n.ground === 'well') { ink(base, dot(WELL), INKS.main); inverse = true; }
  paintWell(); paintHeart(); inverse = false;
  if (n.ground === 'wall') ground(WALL);
  paintWall(); inverse = false;
  if (n.ground === 'rim') ground(RIM);
  paintRim(); inverse = false;
  paintEdges();
  growOnWall(); growOnRim(); growInWell(); gild();
  return { sheets: [base, leaves, flowers, leafBirth, flowerBirth].map(c => c.canvas), starts: [...starts].sort((a, b) => a - b), side };
}
