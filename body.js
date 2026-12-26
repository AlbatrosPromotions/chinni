// Kub qanday turadi va qanday harakatlanadi: ilovadagi CubeBody.swift, InsideBody.swift va DaysBody.swift ning oʻzi.
import { Camera, LIGHT, Painter, RIGHT, SIGHT, STUFF, UP, clamp, flatPlace, flatView, ink, line, m4, signAt, sunAlong, sunOver, v } from './cube.js';

const { min, max, abs, sqrt, sin, exp, round, PI } = Math;
const PARTS = ['back', 'ice', 'disk', 'apps', 'junk', 'agents', 'large', 'developer'], MOUTHS = ['junk', 'large', 'agents', 'developer'];
const SEAT = { back: [0, 0, 0], ice: [0, 1, 0], disk: [1, 1, 1], apps: [1, 0, 1], junk: [0, 1, 1], agents: [1, 1, 0], large: [0, 0, 1], developer: [1, 0, 0] };
/** Kimning navbati uyga qaytishga, pastdan tepaga. */
const TURN = { developer: 1, apps: 2, junk: 3, agents: 4, ice: 5 };
const SIGN = { junk: 'crossed', agents: 'spark', large: 'large', developer: 'code', ice: 'flake' };
const H = 0.5, ROUND = 0.032, WIDE = 0.88, RAISED = 0.09, AIR = 1.13, GAP = 0.022;
/** Shuncha gigabayt ochib turadigan tirqish. */
const height = gb => gb > 0 ? 0.055 * gb ** 0.42 : 0;
const sum = list => (list ?? []).reduce((n, s) => n + s.gb, 0);
const COLORS = { false: { dim: ink(0xb3c1df), lit: ink(0x1c55e6), low: ink(0x8799c6), ice: ink(0xb8dcff), free: ink(0xeef3ff), shell: ink(0xeef2fb) }, true: { dim: ink(0x55659a), lit: ink(0xa9d0ff), low: ink(0x55659a), ice: ink(0x7fb4ea), free: ink(0x8ea4d6), shell: ink(0x3a4767) } };
const BLUE = ink(0x1c4fd6), TICK = ink(0x2f74ff), DEEP = ink(0x1c55e6);
/** Ichkariga qaragan yuzlar silliq moviy. Har biriga bitta bit. */
const inner = (seat, up, down) => (seat[0] > 0 ? 2 : 1) | (up ? 4 : 0) | (down ? 8 : 0) | (seat[2] > 0 ? 32 : 16);

/** Butun Macʼning kubi: yetti boʻlak, har boʻlimga bittadan. */
class Whole {
  constructor() {
    this.facts = { strips: {}, holding: new Set(), apps: [], full: 0.5, waiting: 0, ticked: 0, isFree: false, isChecked: true, looking: [] };
    this.g = Object.fromEntries(PARTS.map(p => [p, { gap: 0.035, speed: 0, rest: 0, shut: false, open: 0, fast: 0, lift: 0, glow: 0, sign: 0, at: [0, 0, 0] }]));
    Object.assign(this, { hover: null, pointer: [0, 0], still: false, breath: 0, spring: 0, wait: 0, turning: 0, full: 0.5, sink: 0, lean: [0, 0], phase: 0, speed: 0, fall: 0, up: false, clock: 0 });
  }
  get squeeze() { const h = p => height(sum(this.facts.strips[p])); return min(1, 0.72 / max(0.001, max(h('large'), h('developer')) + max(h('junk'), h('agents')))); }
  tall(p) { return height(sum(this.facts.strips[p])) * this.squeeze; }
  get forward() { return this.hover ?? (this.facts.looking.length ? this.facts.looking[Math.floor(this.clock / 1.1) % this.facts.looking.length] : null); }
  get spread() { return MOUTHS.some(p => sum(this.facts.strips[p]) > 0) ? 0.13 : this.facts.isChecked ? 0 : 0.035; }

  step(dt, snap = false) {
    const ease = r => snap ? 1 : 1 - exp(-dt * r), f = this.facts, spread = this.spread, forward = this.forward;
    this.clock = f.looking.length ? this.clock + dt : 0;
    this.phase = (this.phase + dt * 0.754) % (2 * PI); this.breath = this.still ? 0 : sin(this.phase);
    this.lean = this.lean.map((l, i) => l + ((this.still ? 0 : this.pointer[i]) - l) * ease(4));
    for (const p of PARTS) {
      const g = this.g[p];
      if (MOUTHS.includes(p)) this.jaw(g, this.tall(p), dt, snap);
      this.move(p, g, spread, dt, snap);
      g.lift += ((forward === p && !this.turning ? RAISED : 0) - g.lift) * ease(9);
    }
    // Disk joy olib turgan narsaning nuri ustida turadi, u ketgandagina tushadi.
    const rise = min(0.34, height(f.waiting));
    if (rise > 0) { this.wait += (rise - this.wait) * ease(4); this.fall = 0; this.up = true; } else if (this.up) {
      if (snap) this.wait = 0;
      this.fall += 9 * dt; this.wait -= this.fall * dt;
      if (this.wait <= 0) { this.wait = 0; this.up = false; this.speed -= 1.15; if (!snap && !this.still && f.isFree) this.turning = 5.4; }
    }
    this.speed += (-150 * this.spring - 11 * this.speed) * dt; this.spring += this.speed * dt;
    if (snap) this.speed = this.spring = 0;
    this.turning = f.isFree && !snap ? max(0, this.turning - dt) : 0;
    this.full += (f.full - this.full) * ease(4);
    const g = this.g, low = max(g.large.open, g.developer.open), top = max(g.junk.open, g.agents.open);
    this.sink = (low + top) * 0.42;
    for (const p of PARTS) {
      const base = p === 'junk' || p === 'agents' ? low + top - g[p].open : p === 'ice' ? low + top * 0.5 : p === 'disk' ? low + top * 0.5 + this.wait : 0, alone = g[p].shut && !g[p].open && base < 0.0001;
      const k = 1 + g[p].gap + g[p].lift + (alone ? 0 : this.breath * 0.014);
      g[p].at = [(SEAT[p][0] - 0.5) * k, (SEAT[p][1] - 0.5) * k + base, (SEAT[p][2] - 0.5) * k];
      if (!MOUTHS.includes(p)) continue;
      const list = f.strips[p] ?? [], all = max(0.0001, sum(list)), act = p === 'large' ? 0.62 + 0.5 * min(1, sqrt(max(0, f.ticked)) * 1.4) : list.reduce((n, s) => n + (1.05 - 0.4 * (s.age ?? 0)) * s.gb / all, 0);
      g[p].glow = min(1, g[p].open * 26) * min(1.2, act);
      g[p].sign += ((f.holding.has(p) ? 1 : 0) - g[p].sign) * ease(6);
    }
  }
  /** Ikki ogʻir yarim orasiga narsa kirsa, ularni koʻtaradi. Ketganda ustkisi tushadi. */
  jaw(g, want, dt, snap) {
    if (snap) { g.open = want; g.fast = 0; return; }
    if (want > g.open + 0.001) { g.fast = (g.fast + (want - g.open) * 210 * dt) * max(0, 1 - 19 * dt); g.open += g.fast * dt; return; }
    if (g.open <= want) { g.open = want; g.fast = 0; return; }
    g.fast = min(0, g.fast) - 7.5 * dt; g.open += g.fast * dt;
    if (g.open > want) return;
    const hit = -g.fast; g.open = want; g.fast = 0; if (hit > 0.3) this.speed -= hit * 0.22;
  }
  move(p, g, want, dt, snap) {
    if (snap) { g.gap = want; g.shut = want === 0; g.speed = 0; return; }
    if (want > 0) { g.gap += (want - g.gap) * (1 - exp(-dt * 6)); g.speed = g.rest = 0; g.shut = false; return; }
    if (g.shut) return;
    g.rest += dt; if (g.rest <= 0.25 + (TURN[p] ?? 0) * 0.13) return;
    g.speed += 4.2 * dt; g.gap -= g.speed * dt;
    if (g.gap <= 0) { g.gap = 0; g.shut = true; if (p !== 'back' && p !== 'disk') this.speed -= 0.14; }
  }
  /** Koʻrsatkichga ozgina ergashadi. Tozalashdan keyin bir marta sekin aylanadi: hamma tomoni toza ekani koʻrinsin. */
  get pose() {
    const q = m4.mul(m4.turn(this.lean[0] * 0.16, [0, 1, 0]), m4.turn(this.lean[1] * 0.06, RIGHT)), t = clamp(1 - this.turning / 5);
    return this.turning > 0 && t > 0 ? m4.mul(q, m4.turn(-2 * PI * (t * t * t * (t * (t * 6 - 15) + 10)), [0, 1, 0])) : q;
  }
  get root() { return m4.mul(m4.at([0, this.spring - this.sink, 0]), this.pose); }
  get moving() {
    const f = this.facts, spread = this.spread;
    if (f.looking.length || this.turning || this.up && !height(f.waiting) || abs(this.speed) > 0.002 || abs(this.spring) > 0.0005 || abs(this.full - f.full) > 0.001 || abs(this.wait - min(0.34, height(f.waiting))) > 0.001) return true;
    if (this.lean.some((l, i) => abs(l - (this.still ? 0 : this.pointer[i])) > 0.002)) return true;
    return PARTS.some(p => { const g = this.g[p]; return abs(g.lift - (this.forward === p ? RAISED : 0)) > 0.001 || (spread > 0 ? abs(g.gap - spread) > 0.0005 : !g.shut) || MOUTHS.includes(p) && (abs(g.open - this.tall(p)) > 0.001 || abs(g.sign - +f.holding.has(p)) > 0.01); });
  }
  part(eye, ray) {
    const back = m4.back(this.root), o = m4.point(back, eye), d = m4.point(back, ray, 0);
    let best = null, near = Infinity;
    for (const p of PARTS) {
      const g = this.g[p], h = p === 'apps' ? 0.56 : 0.5, at = hit(o, d, [g.at[0] - h, g.at[1] - h, g.at[2] - h], [g.at[0] + h, g.at[1] + h + g.open, g.at[2] + h]);
      if (at < near) { near = at; best = p; }
    }
    return best === 'back' ? null : best;
  }
  /** Boʻlak nomi turadigan joy, kubning oʻz oʻlchovida. */
  label(p) {
    const { g, full } = this, a = g[p].at, mid = o => max(g[p].open, g[o].open) / 2;
    return { disk: v.add(a, [0.5, (full < 0.4 ? max(0.5, full + 0.15) : min(0.5, full - 0.13)) - 0.5, 0.5]), ice: v.add(a, [-0.5, 0.5, -0.5]), apps: v.add(a, [0.5, -0.5, 0.5]), junk: v.add(a, [-0.5, g[p].open - mid('agents'), 0.5]), agents: v.add(a, [0.5, g[p].open - mid('junk'), -0.5]), large: v.add(a, [-0.5, mid('developer'), 0.5]), developer: v.add(a, [0.5, mid('large'), -0.5]) }[p];
  }

  things(out, dark, gone, without) {
    const { root } = this, ink = COLORS[dark], small = 1 - gone, half = [H, H / 2, H], from = out.boxes.length;
    for (const p of PARTS) {
      if (p === without) continue;
      const g = this.g[p], put = q => gone > 0 ? v.add(v.mul(g.at, 1 + 0.5 * gone), v.mul(v.sub(q, g.at), small)) : q, at = q => m4.mul(root, m4.at(put(q), small)), stand = (q, h) => out.near.push({ at: put(q), half: v.mul(h, small) });
      const mark = SIGN[p] ? [signAt(SIGN[p]), ...v.mix(ink.dim, p === 'ice' ? DEEP : ink.lit, p === 'ice' ? 1 : g.sign)] : undefined;
      if (MOUTHS.includes(p)) {
        const low = v.sub(g.at, [0, H / 2, 0]), top = v.add(g.at, [0, H / 2 + g.open, 0]), glow = g.glow * (dark ? 1 : 1.25), high = SEAT[p][1] > 0;
        out.boxes.push({ place: at(low), half: [...half, ROUND], ink: [...ink.shell, STUFF.shell], more: [inner(SEAT[p], true, high), glow, -1, 0] }, { place: at(top), half: [...half, ROUND], ink: [...ink.shell, STUFF.shell], more: [inner(SEAT[p], !high, true), glow, 1, 0], mark });
        stand(low, half); stand(top, half);
        if (g.open > 0.003) out.lamps.push(...this.strips(p, g, at(g.at)));
      } else if (p === 'ice') { out.clear.push({ place: at(g.at), half: [H, H, H, ROUND], ink: [...ink.ice, STUFF.ice], mark }); stand(g.at, [H, H, H]); } else if (p === 'disk') {
        out.boxes.push({ place: at(g.at), half: [H, H, H, ROUND], ink: [...BLUE, STUFF.disk] }); stand(g.at, [H, H, H]);
        if (this.wait > 0.004) out.lamps.push({ place: at(v.sub(g.at, [0, H + this.wait, 0])), size: [WIDE, this.wait, WIDE, LIGHT.even], at: [0, 0, 0, this.wait], act: 1 });
      } else {
        out.boxes.push({ place: at(g.at), half: [H, H, H, ROUND], ink: [...ink.shell, STUFF.shell], more: [inner(SEAT[p], true, false), 0, 0, 0] }); stand(g.at, [H, H, H]);
        if (p === 'apps') out.boxes.push(...this.tiles(ink.shell, q => at(v.add(g.at, q))));
      }
    }
    for (const b of [...out.boxes.slice(from), ...out.clear]) b.cut = [0.4, 0.13, 0, out.near.length];
  }
  /** Tirqishdagi nur hajmga qarab boʻlinadi: axlat mayda nuqta, agentlar qavat, loyihalar yonma-yon, katta fayllar bitta. */
  strips(p, g, place) {
    const list = this.facts.strips[p] ?? [], all = max(0.0001, sum(list));
    if (!list.length) return [{ place, size: [WIDE, g.open, WIDE, LIGHT.even], at: [0, 0, 0, g.open], act: g.glow }];
    let from = 0;
    return list.map(s => {
      const share = s.gb / all, at = [0, 0, 0], size = [WIDE, g.open, WIDE, LIGHT.even]; let act = 1.05 - 0.4 * (s.age ?? 0);
      if (p === 'agents') { const thin = list.length > 1 ? 0.12 / list.length : 0; size[3] = LIGHT.layer; at[1] = (from + thin / 2) * g.open; size[1] = max(0.0005, (share - thin) * g.open); }
      else if (p === 'developer') { at[2] = -(from + share / 2 - 0.5) * WIDE; size[2] = max(0.0005, share * WIDE - (list.length > 1 ? 0.014 : 0)); }
      else if (p === 'junk') { size[3] = LIGHT.points; at[0] = (from + share / 2 - 0.5) * WIDE; size[0] = share * WIDE; } else act = g.glow;
      from += share;
      return { place, size, at: [...at, g.open], act };
    });
  }
  /** Har yonida toʻqqizta ilova: kattasi koʻproq chiqib turadi, belgilangani moviy. */
  tiles(shell, at) {
    const spots = [[0, 0], [1, 0], [0, 1], [-1, 0], [0, -1], [1, 1], [-1, 1], [-1, -1], [1, -1]], step = 0.29, side = 0.125;
    return Array.from({ length: 18 }, (_, i) => {
      const a = this.facts.apps[i] ?? { share: 0 }, [x, y] = spots[i >> 1], deep = 0.04 + 0.09 * sqrt(a.share), out = 0.5 + deep / 2 - 0.02 + (a.on ? 0.07 : 0), right = i % 2;
      return { place: at(right ? [out, y * step, -x * step] : [x * step, y * step, out]), half: [...(right ? [deep / 2, side, side] : [side, side, deep / 2]), min(0.034, deep * 0.48)], ink: [...(a.on ? v.mix(shell, TICK, 0.9) : shell), STUFF.tile], more: [0, 0, 0, a.on ? 0.75 : 0] };
    });
  }
}
const hit = (o, d, a, b) => { let near = -Infinity, far = Infinity; for (let i = 0; i < 3; i++) { const s = (a[i] - o[i]) / d[i], t = (b[i] - o[i]) / d[i]; near = max(near, min(s, t)); far = min(far, max(s, t)); } return near <= far && far > 0 ? near : Infinity; };

/** Ochilgan boʻlak: yana kub, sabablarga qarab kesilgan, diskda esa papkalar qavat-qavat. */
class Inside {
  constructor() { Object.assign(this, { facts: null, shown: null, next: undefined, hover: null, out: 0, speed: 0, since: 0, opens: [], acts: [], near: {}, heal: 0, bottom: -1, tall: 2, icy: 0, stands: [], still: false }); }
  /** `facts`: from, parts [{ sign, gb, on }], hasRest, hasIce, layers [{ id, share, free }]. null boʻlsa butun kub. */
  show(facts, isDeeper = false) {
    if (facts && this.shown && this.shown.from !== facts.from && this.out > 0.02) { this.next = facts; this.facts = null; this.hover = null; return; }
    this.next = undefined; this.take(facts, isDeeper);
  }
  take(facts, isDeeper) {
    this.facts = facts; if (!facts) { this.hover = null; return; }
    const was = this.shown, fresh = !was || was.from !== facts.from || was.parts.length !== facts.parts.length;
    if (fresh) { this.opens = facts.parts.map(() => 0); this.acts = facts.parts.map(() => 0); this.near = {}; this.heal = 0; this.icy = facts.hasIce ? 1 : 0; this.since = this.out > 0.9 ? 0.25 : 0; [this.bottom, this.tall] = [-1, 2]; }
    if (!fresh && facts.layers?.length && was.key !== facts.key) {
      // Papka oʻzi turgan qavatdan oʻsib chiqadi, orqaga qaytganda qavatlar yigʻiladi.
      const s = isDeeper && this.stands.find(s => s.spot === this.hover);
      [this.bottom, this.tall] = s ? [s.least[1], max(0.05, s.most[1] - s.least[1])] : [-1.12, 2.24];
    }
    this.shown = facts; this.hover = null;
  }
  get goals() {
    const f = this.shown, all = f.parts.map(p => 1.6 * height(p.gb)), [low, top] = sums(all), k = min(1, (f.parts.length > 3 ? 0.95 : 0.57) / max(0.001, low + top));
    return all.map(h => h * k);
  }
  step(dt, snap = false) {
    if (!this.shown) { if (this.next !== undefined) { const n = this.next; this.next = undefined; this.take(n); } else return; }
    const ease = r => snap ? 1 : 1 - exp(-dt * r), want = this.facts ? 1 : 0, f = this.shown, goals = this.goals, hurry = this.next !== undefined ? 2.2 : 1;
    this.speed += ((want - this.out) * 42 * hurry - 13 * this.speed) * dt;
    this.out = snap ? want : clamp(this.out + this.speed * dt); if (snap) this.speed = 0;
    this.since = snap ? 9 : this.since + dt;
    const open = this.facts && this.since > 0.3;
    this.opens.forEach((_, i) => {
      const p = f.parts[i], lit = p.gb <= 0 ? 0 : p.on ? 1.3 : this.hover === i ? 1 : 0.6;
      this.opens[i] += ((open ? goals[i] : 0) - this.opens[i]) * ease(this.facts ? 5 : 12 * hurry);
      this.acts[i] += (lit - this.acts[i]) * ease(9);
    });
    for (const s of this.spots) this.near[s] = (this.near[s] ?? 0) + (+(this.hover === s) - (this.near[s] ?? 0)) * ease(9);
    this.heal += (+!!f.isWhole - this.heal) * ease(4); this.icy += (+!!f.hasIce - this.icy) * ease(4);
    this.bottom += (-1 - this.bottom) * ease(6); this.tall += (2 - this.tall) * ease(6);
    this.stands = this.stand();
    if (!this.facts && this.out < 0.02) { this.shown = null; this.out = this.speed = 0; this.stands = []; }
  }
  get spots() { const f = this.shown; return f ? [...f.parts.keys(), ...(f.layers ?? []).map(l => l.id), 'rest', 'ice'] : []; }
  get moving() {
    const f = this.shown; if (!f) return this.next !== undefined;
    if (!this.facts || this.out < 0.999 || abs(this.speed) > 0.002 || this.since < 0.35 || abs(this.tall - 2) > 0.001 || abs(this.heal - +!!f.isWhole) > 0.002 || abs(this.icy - +!!f.hasIce) > 0.002) return true;
    const goals = this.goals;
    return this.opens.some((o, i) => abs(o - goals[i]) > 0.0007 || abs(this.acts[i] - (f.parts[i].gb <= 0 ? 0 : f.parts[i].on ? 1.3 : this.hover === i ? 1 : 0.6)) > 0.01) || this.spots.some(s => abs((this.near[s] ?? 0) - +(this.hover === s)) > 0.01);
  }
  stand() {
    const f = this.shown, n = f.parts.length;
    if (f.layers?.length) {
      let y = this.bottom;
      return f.layers.map(l => {
        const h = this.tall * l.share, heat = this.near[l.id] ?? 0, thick = max(0.012, h - GAP), w = 1 + 0.035 * heat, at = [0, y + h / 2 + heat * RAISED * 0.4, 0]; y += h;
        return bounded({ spot: l.free ? null : l.id, seat: [1, 0, 1], top: { at, half: [w, thick / 2, w], round: min(ROUND, thick / 2.2) }, light: l.free ? { at: v.sub(at, [0, h / 2 + GAP / 2, 0]), half: [0.98, GAP, 0.98] } : null, act: l.free ? 1.2 : 0, heat: l.free ? 0 : heat, isWhole: true, isLayer: true, isFree: l.free, scale: 1 });
      });
    }
    const [low, top] = sums(this.opens), all = low + top, air = AIR + (1 - AIR) * this.heal, out = [];
    f.parts.forEach((p, i) => {
      const seat = f.ice ? [[0, 0, 1], [1, 0, 0]][i] : seats(n)[i], quarter = n > 3, whole = n === 1 && !f.ice, open = this.opens[i], lift = (this.near[i] ?? 0) * RAISED;
      const h = quarter ? 0.25 : whole ? 0.5 : (2 + all - open) / 4, w = whole ? 1 : 0.5, at = whole ? [0, 0, 0] : [(seat[0] - 0.5) * (air + lift), quarter ? (seat[1] - 0.5) * air : 0, (seat[2] - 0.5) * (air + lift)];
      if (quarter && seat[1] > 0) at[1] += all - open;
      at[1] -= all / 2;
      const floor = quarter ? -0.5 : -1, slit = floor + 2 * h;
      out.push(bounded({ spot: i, seat, low: { at: v.add(at, [0, floor + h, 0]), half: [w, h, w] }, top: { at: v.add(at, [0, slit + open + h, 0]), half: [w, h, w] }, light: { at: v.add(at, [0, slit, 0]), half: [w * WIDE, open, w * WIDE] }, act: this.acts[i], scale: 1, isWhole: whole, isTall: !quarter, sign: p.sign, isBright: p.gb > 0 }));
    });
    const post = (seat, spot, scale = 1) => out.push(bounded({ spot, seat, top: { at: [(seat[0] - 0.5) * (air + (this.near[spot] ?? 0) * RAISED), 0, (seat[2] - 0.5) * (air + (this.near[spot] ?? 0) * RAISED)], half: [0.5, 1 + all / 2, 0.5] }, scale }));
    if (n > 1) post([0, 0, 0], f.hasRest ? 'rest' : null);
    if (this.heal > 0.01 && !f.ice && (n === 2 || n === 4)) post([1, 0, 1], null, this.heal);
    if (f.ice && this.icy > 0.01) post([1, 0, 1], 'ice', this.icy);
    return out;
  }
  /** Boshqa boʻlaklar qanchalik chekinib joy bergan. */
  get away() { return this.shown ? min(1, this.out * 1.5) : 0; }
  place(whole) {
    const f = this.shown, home = m4.point(whole.root, whole.g[f.from].at), t = this.out ** 2 * (3 - 2 * this.out), layers = f.layers?.length;
    const sink = layers ? -0.12 : f.parts.length === 3 ? -0.06 : f.parts.length < 2 || f.hasIce || f.isWhole ? -0.16 : -0.32, size = 0.5 + ((layers ? 1.22 : 1) - 0.5) * t, p = v.mix(home, v.mul(UP, sink), t);
    return { p, matrix: m4.mul(m4.at(p, size), whole.pose) };
  }
  part(whole, eye, ray) {
    if (!this.facts || this.out < 0.6) return null;
    const back = m4.back(this.place(whole).matrix), o = m4.point(back, eye), d = m4.point(back, ray, 0); let best = null, near = Infinity;
    for (const s of this.stands) { const at = s.scale > 0.5 ? hit(o, d, s.least, s.most) : Infinity; if (at < near) { near = at; best = s.spot; } }
    return best;
  }
  things(out, dark, root) {
    const ink = COLORS[dark], from = [out.boxes.length, out.clear.length, out.near.length];
    for (const s of this.stands) {
      if (s.scale < 0.01) continue;
      const mid = v.mul(v.add(s.least, s.most), 0.5), put = q => v.add(mid, v.mul(v.sub(q, mid), s.scale)), at = q => m4.mul(root, m4.at(put(q), s.scale));
      const add = (b, color, stuff, more, mark, cut = [0, 0]) => { (stuff === STUFF.ice ? out.clear : out.boxes).push({ place: at(b.at), half: [...b.half, b.round ?? ROUND], ink: [...color, stuff], more, mark, cut: [...cut, 0, 0], own: true }); out.near.push({ at: put(b.at), half: v.mul(b.half, s.scale) }); };
      const side = (up, down) => s.isWhole ? (up ? 4 : 0) | (down ? 8 : 0) : inner(s.seat, up, down);
      if (s.isLayer) add(s.top, s.isFree ? ink.free : BLUE, s.isFree ? STUFF.shell : STUFF.layer, [0, 0, 0, s.heat * 0.4]);
      else if (s.low) {
        const glow = min(1.2, s.act) * min(1, (s.light?.half[1] ?? 0) * 26) * (dark ? 1 : 1.25), upper = s.seat[1] > 0;
        add(s.low, ink.shell, STUFF.shell, [side(true, upper), glow, -1, 0]);
        add(s.top, ink.shell, STUFF.shell, [side(!s.isTall && !upper, true), glow, 1, 0], s.sign ? [signAt(s.sign), ...(s.isBright ? ink.lit : ink.low)] : undefined, s.isWhole ? [0.52, 0] : [0.4, s.seat[0] === s.seat[2] ? 0 : 0.13]);
      } else if (s.spot === 'ice') add(s.top, ink.ice, STUFF.ice);
      else add(s.top, ink.shell, STUFF.shell, [side(false, false), 0, 0, 0]);
      if (s.light && s.light.half[1] > 0.003) out.lamps.push({ place: at(s.light.at), size: [s.light.half[0] * 2, s.light.half[1], s.light.half[2] * 2, LIGHT.even], at: [0, 0, 0, s.light.half[1]], act: s.act });
    }
    for (const b of [...out.boxes.slice(from[0]), ...out.clear.slice(from[1])]) { b.cut[2] = from[2]; b.cut[3] = out.near.length - from[2]; }
  }
}
const sums = o => o.length < 4 ? [max(0, ...o), 0] : [max(o[0], o[1]), max(o[2], o[3])];
/** Eng kattasi doim koʻzga eng yaqin. */
const seats = n => n < 2 ? [[1, 0, 1]] : n === 2 ? [[0, 0, 1], [1, 0, 0]] : n === 3 ? [[1, 0, 1], [0, 0, 1], [1, 0, 0]] : [[0, 0, 1], [1, 0, 0], [0, 1, 1], [1, 1, 0]];
const bounded = s => { const l = s.low ?? s.top; s.least = [0, 1, 2].map(i => min(l.at[i] - l.half[i], s.top.at[i] - s.top.half[i])); s.most = v.add(s.top.at, s.top.half); return s; };

// MARK: Sahna: hamma kublar bitta chizgichda, faqat koʻringanda va qimirlaganda

export class Stage {
  constructor(isTouch) { this.painter = new Painter(isTouch); Object.assign(this, { all: [], dark: false, still: false, frame: 0, last: 0, isTouch }); this.painter.canvas.addEventListener('webglcontextlost', () => { this.lost = true; this.onlost?.(); }); }
  add(one) {
    one.stage = this; this.all.push(one);
    const look = new IntersectionObserver(([e]) => { one.visible = e.isIntersecting; if (one.visible) { one.dirty = true; this.wake(); } }, { rootMargin: '80px' });
    look.observe(one.canvas); new ResizeObserver(() => { one.size(); one.dirty = true; this.wake(); }).observe(one.canvas);
    return one;
  }
  theme(dark, still) { this.dark = dark; this.still = still; for (const o of this.all) { o.dirty = true; o.rest?.(still); } this.wake(); }
  wake() { this.woken = performance.now(); if (!this.frame && !this.lost) this.frame = requestAnimationFrame(now => this.tick(now)); }
  tick(now) {
    this.frame = 0;
    const dt = this.last ? min(0.05, (now - this.last) / 1000) : 1 / 60; let busy = false;
    this.last = now;
    for (const o of this.all) if (o.visible && o.w) { const moves = o.step(dt, this.still); if (moves || o.dirty || o.breathes && !this.still && now - (o.drawn ?? 0) > 32) { o.draw(this.painter, o.dark ?? this.dark); o.drawn = now; o.dirty = false; } busy ||= moves || o.breathes && !this.still; }
    // Hech kim tegmasa, bir ozdan keyin nafasi ham tinadi.
    if (busy && (now - this.woken < 20000 || this.all.some(o => o.visible && o.moving))) this.frame = requestAnimationFrame(n => this.tick(n)); else this.last = 0;
  }
}

/** Sahifadagi bitta kub. `tall` rasm balandligiga sigʻadigan birlik. */
export class Cube {
  constructor(canvas, { tall = 4.7, facts } = {}) {
    Object.assign(this, { canvas, tall, whole: new Whole(), inside: new Inside(), breathes: true, visible: false, dirty: true });
    if (facts) this.whole.facts = { ...this.whole.facts, ...facts };
    this.size();
  }
  size() { this.w = this.canvas.clientWidth; this.h = this.canvas.clientHeight; if (this.w) { this.camera = new Camera(this.w, this.h, this.tall); this.onsize?.(); } }
  rest(still) { this.whole.still = still; if (still) this.snap(); }
  set(facts) { Object.assign(this.whole.facts, facts); this.dirty = true; this.stage?.wake(); }
  show(facts, deeper) { this.inside.show(facts, deeper); if (this.stage?.still) this.snap(); this.stage?.wake(); }
  snap() { this.whole.step(0, true); this.inside.step(0, true); if (this.inside.next !== undefined || !this.inside.shown) this.inside.step(0, true); this.dirty = true; }
  point(x, y) { this.whole.pointer = [x, y]; this.stage?.wake(); }
  light(spot) { if (this.inside.facts) this.inside.hover = spot; else this.whole.hover = spot; this.stage?.wake(); }
  /** Rasmning shu nuqtasida nima turibdi. */
  part(x, y) { if (!this.camera) return null; const ray = this.camera.ray(x, y); return this.inside.facts ? this.inside.part(this.whole, this.camera.eye, ray) : this.inside.shown ? null : this.whole.part(this.camera.eye, ray); }
  /** Nomlar joyi: kub tinch turgan paytdagi. */
  labels() { const calm = new Whole(); calm.facts = this.whole.facts; calm.still = true; calm.step(0, true); const root = calm.root; return Object.fromEntries(PARTS.slice(1).map(p => [p, this.camera.point(m4.point(root, calm.label(p)))])); }
  get moving() { return this.whole.moving || this.inside.moving; }
  step(dt) { this.whole.step(dt); this.inside.step(dt); return this.moving; }
  draw(painter, dark) {
    const k = min(devicePixelRatio || 1, 2, 1240 / this.h), out = { boxes: [], clear: [], lamps: [], near: [] }, { whole, inside } = this, root = whole.root;
    let middle = [0, 0, 0], toInside = m4.one();
    if (inside.away < 0.999) whole.things(out, dark, inside.away, inside.shown?.from);
    if (inside.shown) { const at = inside.place(whole); middle = at.p; toInside = m4.back(at.matrix); inside.things(out, dark, at.matrix); }
    painter.draw(this.canvas, round(this.w * k), round(this.h * k), { view: this.camera.view, eye: this.camera.eye, sunView: sunOver(middle), toRoot: m4.back(root), toInside, full: whole.full, breath: whole.breath }, out, dark);
  }
}

// MARK: Disk tarixi: har kunga bitta toxta, kelgani ustida turadi, ketgani ostida osiladi

const INKS = {
  false: [[0.037, 0.210, 0.462], [0.065, 0.279, 0.594], [0.136, 0.358, 0.698], [0.298, 0.500, 0.815], [0.402, 0.578, 0.853], [0.510, 0.656, 0.882], [0.430, 0.465, 0.520], [0.590, 0.615, 0.655]],
  true: [[0.800, 0.885, 1.000], [0.640, 0.780, 0.985], [0.480, 0.655, 0.940], [0.340, 0.530, 0.870], [0.235, 0.420, 0.770], [0.165, 0.330, 0.650], [0.560, 0.590, 0.650], [0.420, 0.450, 0.510]],
};
export const inkOf = (i, dark) => INKS[dark][i];
export class Days {
  /** `days`: [{ came: [{ ink, gb }], went: [...] }], eskisidan yangisiga. `ahead`: disk necha kunda toʻladi. */
  constructor(canvas, days, ahead) { Object.assign(this, { canvas, all: days, ahead, towers: [], out: 0, since: -1, lit: null, bright: 0, hover: null, told: null, visible: false, dirty: true, breathes: false, starts: false }); this.size(); }
  size() {
    const w = this.w = this.canvas.clientWidth, h = this.h = this.canvas.clientHeight; if (!w) return;
    const side = w < 600 ? 14 : 34, fits = max(12, min(this.all.length, Math.floor((w - 2 * side) / 13) - this.ahead));
    this.days = this.all.slice(-fits); if (this.towers.length !== fits) this.towers = this.days.map(() => ({ grown: 0, lift: 0, hush: 0, heat: 0 }));
    const total = fits + this.ahead, sumOf = l => l.reduce((n, b) => n + b.gb, 0), up = max(...this.days.map(d => sumOf(d.came))), down = max(...this.days.map(d => sumOf(d.went)));
    this.pitch = min(44, (w - 2 * side) / total); this.left = (w - this.pitch * total) / 2; this.unit = clamp(this.pitch / 23 * 107, 60, 107);
    const foot = 15 + this.pitch * 0.2, top = 40;
    this.scale = (h - top - foot - 12) / (up + down); this.ground = h - 12 - foot - this.scale * down; this.top = i => this.ground - this.scale * sumOf(this.days[i].came);
    this.onsize?.();
  }
  x(i) { return this.left + this.pitch * (i + 0.5); }
  column(x) { const i = Math.floor((x - this.left) / this.pitch); return i >= 0 && i < this.days.length ? i : null; }
  rest(still) { if (still) { this.starts = true; this.since = 99; this.out = 1; } }
  grow() { this.starts = true; this.stage?.wake(); }
  step(dt, still) {
    if (!this.starts) return false;
    const ease = r => still ? 1 : 1 - exp(-dt * r);
    this.since = still ? 99 : max(0, this.since) + dt; this.out = min(1, this.out + (still ? 1 : dt / 0.5)); this.bright += (+(this.lit !== null) - this.bright) * ease(11);
    let moves = this.since < 0.8 + this.towers.length * 0.034 || abs(this.bright - +(this.lit !== null)) > 0.004;
    this.towers.forEach((t, i) => {
      const k = clamp((this.since - 0.15 - i * 0.034) / 0.6) - 1, on = this.hover === i; t.grown = 1 + 2.1 * k ** 3 + 1.1 * k * k;
      const want = [on ? 0.05 : 0, on ? 1 : this.told === i && this.hover === null ? 0.55 : 0];
      t.lift += (want[0] - t.lift) * ease(13); t.heat += (want[1] - t.heat) * ease(11);
      moves ||= abs(t.lift - want[0]) > 0.0004 || abs(t.heat - want[1]) > 0.004;
    });
    return moves;
  }
  get moving() { return false; }
  draw(painter, dark) {
    const { w, h, unit: u } = this, k = min(devicePixelRatio || 1, 2), tall = UP[1], out = { boxes: [], clear: [], lamps: [], near: [] }, high = this.scale / u / tall, side = this.pitch * 0.7 / sqrt(2) / u, half = side / 2, rnd = min(0.012, half * 0.4), thick = 0.026, wide = half * 1.32, ease = this.out ** 2 * (3 - 2 * this.out);
    const shell = COLORS[dark].shell, pale = ink(dark ? 0x2c3a63 : 0xb9c9ec), ice = ink(dark ? 0x7fb4ea : 0xc9e4ff), inks = INKS[dark].map(line), last = this.days.length + this.ahead - 1;
    const tile = (p, s) => { const e = max(0.001, wide * s); return { place: m4.at(v.sub(p, [0, thick / 2, 0])), half: [e, thick / 2, e, min(0.008, e * 0.4)], ink: [...shell, STUFF.shell], own: true }; };
    const tower = (list, from, sign, grown, make) => { let at = 0; for (const b of list) { const t = b.gb * grown, low = at, size = max(0.008, t - 0.012); at += t; if (grown > 0.0001) make(b, from[1] + sign * (low + size / 2), size); } return at; };
    for (let i = 0; i <= last; i++) {
      const p = flatPlace(this.x(i), this.ground, w, h, u), from = [out.boxes.length, out.clear.length], cut = (a, n) => { for (const b of [...out.boxes.slice(from[0]), ...out.clear.slice(from[1])]) b.cut = [0, 0, max(0, a), n]; };
      if (i >= this.days.length) {
        out.boxes.push(tile(p, i < last ? 0.42 * ease : ease));
        const t = i === last ? 0.5 * high * max(...this.days.map(d => d.came.reduce((n, b) => n + b.gb, 0))) * min(...this.towers.map(t => max(0, t.grown))) : 0;
        if (t > 0.01) out.boxes.push({ place: m4.at(v.add(p, [0, t / 2, 0])), half: [half, t / 2, half, min(rnd, t / 2.2)], ink: [...ink(dark ? 0xe58a4c : 0xd9743a), STUFF.shell], own: true });
        cut(0, 0); continue;
      }
      const t = this.towers[i], d = this.days[i], grown = max(0, t.grown) * high, foot = v.add(p, [0, t.lift, 0]), hush = b => 0.85 * max(t.hush, this.lit === null || this.lit === b.ink ? 0 : this.bright);
      out.boxes.push(tile(p, ease));
      const all = tower(d.came, foot, 1, grown, (b, y, s) => out.boxes.push({ place: m4.at([foot[0], y, foot[2]]), half: [half, s / 2, half, min(rnd, s / 2.2)], ink: [...v.mix(inks[b.ink], pale, hush(b)), STUFF.layer], more: [0, 0, 0, 0.3 * t.heat + (this.lit === b.ink ? 0.3 * this.bright : 0)], own: true }));
      if (t.lift > 0.002 && d.came.length) out.lamps.push({ place: m4.at(p), size: [side * 0.86, t.lift, side * 0.86, LIGHT.even], at: [0, 0, 0, t.lift], act: 1.15 });
      tower(d.went, v.sub(p, [0, 15 / u / tall, 0]), -1, grown, (b, y, s) => out.clear.push({ place: m4.at([p[0], y, p[2]]), half: [half, s / 2, half, min(rnd, s / 2.2)], ink: [...v.mix(v.mix(ice, inks[b.ink], 0.25), pale, hush(b) * 0.8), STUFF.ice], own: true }));
      out.near.push({ at: v.sub(p, [0, thick / 2, 0]), half: [half, thick / 2, half] }, { at: v.add(foot, [0, all / 2, 0]), half: [half, max(0.001, all / 2), half] });
      cut(out.near.length - 4, min(4, out.near.length));
    }
    painter.draw(this.canvas, round(w * k), round(h * k), { view: flatView(w, h, u), eye: v.mul(SIGHT, 16), sunView: sunAlong(w / 2 / u + 0.3), toRoot: m4.one(), toInside: m4.one(), full: 0.5 }, out, dark);
  }
}
