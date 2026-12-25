// Muzlatgich laganidagi qirov: Sources/Chinni/Freezer/Frost.swift dagi kabi oʻsadi.
// Chetdan boshlangan patlar ichkariga buriladi, ikki yoniga nina chiqaradi, boshqasiga tegsa toʻxtaydi. Har boʻlagi qachon muzlaganini biladi.

export const FROST_SIDE = 1024;
const { PI, cos, sin, floor, max, pow } = Math;

function dice(seed) {
  const next = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 2 ** 32; };
  return { next, between: (a, b) => a + (b - a) * next() };
}

/** Uchlar oʻsadi: har biri ikki yoniga nina chiqaradi, boshqasiga tegsa yoki chetga yetsa toʻxtaydi. */
function spread(d, STEP, cellSide, isInside, plant) {
  const out = [], taken = new Map();
  let tips = [], families = 0;
  plant((x, y, heading, bend, wait, whole) => { tips.push({ x, y, heading, bend, wait: floor(wait), whole: floor(whole), level: 0, age: 0, family: ++families, parent: -1 }); });
  for (let tick = 0; tips.length && tick < 900; tick++) {
    const next = [];
    for (const t of tips) {
      if (t.wait > 0) { t.wait--; next.push(t); continue; }
      const x = t.x + cos(t.heading) * STEP, y = t.y + sin(t.heading) * STEP, cell = floor(x / cellSide) * 4096 + floor(y / cellSide), who = taken.get(cell);
      if (!isInside(x, y) || t.age >= t.whole) continue;
      if (who !== undefined && who !== t.family && !(t.age < 2 && (who === t.parent || t.level === 0))) continue;
      if (t.level < 2 || who === undefined) taken.set(cell, t.family);
      const ending = 1 - t.age / t.whole;
      out.push([t.x, t.y, x, y, tick, [1, 0.56, 0.34][t.level] * (0.45 + 0.55 * ending)]);
      t.x = x; t.y = y; t.heading += t.bend; t.age++;
      if (t.level < 2 && t.age > 1 && t.age % (t.level ? 3 : 2) === 0) {
        const long = t.level === 0 ? t.whole * 0.40 * pow(ending, 0.8) : 3 * ending;
        if (long >= 2) for (const side of [-1, 1]) next.push({ x, y, heading: t.heading + side * (t.level === 0 ? 0.86 : 1), bend: -side * 0.012 + t.bend * 0.3, wait: t.level === 0 ? 1 : 3, whole: floor(long * d.between(0.75, 1.1)), level: t.level + 1, age: 0, family: ++families, parent: t.family });
      }
      if (t.level > 0) t.wait = 1;
      next.push(t);
    }
    tips = next;
  }
  const last = max(1, ...out.slice(-400).map(v => v[4]));
  return out.map(v => { v[4] /= last; return v; });
}

function needles() {
  const d = dice(4), STEP = 0.0105;
  return spread(d, STEP, STEP * 0.98, (x, y) => Math.hypot(x, y) < 0.975, tip => {
    let turn = 0, n = 0;
    while (turn < 2 * PI - 0.05) {
      const isLong = n++ % 2 === 0, way = d.next() < 0.5 ? -1 : 1;
      tip(cos(turn) * 0.962, sin(turn) * 0.962, turn + PI - way * d.between(0.15, 0.55), way * d.between(0.012, 0.030), d.between(0, isLong ? 8 : 22), isLong ? d.between(48, 84) : d.between(18, 36));
      turn += d.between(0.11, 0.21);
    }
    for (let i = 0; i < 26; i++) {
      const r = 0.70 * Math.sqrt(d.next()), t = d.between(0, 2 * PI), first = d.between(0, PI), wait = d.between(26, 74) - r * 22;
      for (let arm = 0; arm < 6; arm++) tip(cos(t) * r, sin(t) * r, first + arm * PI / 3, d.between(-0.02, 0.02), wait, d.between(9, 26));
    }
  }).reverse();
}

/** Bitta muz kartasining qirovi: toʻrt chetidan oʻsadi, oʻrtasi ochiq qoladi. */
export function cardFrost(width, height, seed) {
  const d = dice(seed), STEP = 1.9;
  return spread(d, STEP, STEP * 0.98, (x, y) => x > 0 && y > 0 && x < width && y < height, tip => {
    for (let way = d.between(0, 14); way < 2 * (width + height); way += d.between(10, 24)) {
      let w = way, at;
      if (w < width) at = [w, 0.5, PI / 2]; else if ((w -= width) < height) at = [width - 0.5, w, PI]; else if ((w -= height) < width) at = [width - w, height - 0.5, -PI / 2]; else at = [0.5, height - (w - width), 0];
      const side = d.next() < 0.5 ? -1 : 1;
      tip(at[0], at[1], at[2] - side * d.between(0.2, 0.8), side * d.between(0.02, 0.05), d.between(0, 9), d.between(8, 30));
    }
  });
}

/** Qizil kanal: qancha muz, yashil: qachon muzlagan. Boʻlib chiziladi, sahifa toʻxtab qolmaydi. */
export async function growFrost(atOnce = false) {
  const all = needles(), canvas = document.createElement('canvas'), side = canvas.width = canvas.height = FROST_SIDE;
  const c = canvas.getContext('2d', { alpha: false });
  c.fillStyle = '#0f0'; c.fillRect(0, 0, side, side);
  c.setTransform(side / 2, 0, 0, -side / 2, side / 2, side / 2);
  c.lineCap = 'round';
  const pass = async draw => {
    for (let i = 0; i < all.length; i++) {
      const [ax, ay, bx, by, birth, width] = all[i];
      draw(birth, width);
      c.beginPath(); c.moveTo(ax, ay); c.lineTo(bx, by); c.stroke();
      if (!atOnce && i % 1500 === 1499) await new Promise(r => setTimeout(r, 12));
    }
  };
  // Vaqti muzning oʻzidan kengroq: yumshoq cheti ham qachonligini bilsin.
  await pass(birth => { c.lineWidth = 0.022; c.strokeStyle = `rgb(0 ${Math.round(birth * 250)} 0)`; });
  c.globalCompositeOperation = 'lighten';
  await pass((_, width) => { c.lineWidth = 0.0022 + width * 0.0052; c.strokeStyle = `rgb(${Math.round((0.42 + 0.58 * width) * 255)} 0 0)`; });
  return canvas;
}
