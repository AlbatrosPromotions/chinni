// Disk xaritasi: ilovadagi MapModel.swift, MapPaint.swift va MapView.swift ning qisqa nusxasi. Papkalar uydirma.
// Burchaklar aylananing ulushi, tepadan soat yoʻnalishida. Radiuslar lagan radiusining ulushi.

import { FONT, number, size, tr, unit } from './words.js';

const RINGS = [[0.318, 0.492], [0.502, 0.690], [0.702, 0.822], [0.832, 0.932]], WELL = 0.300;
/** Papka qancha katta boʻlsa, moviysi shuncha toʻq. */
const GLAZES = [[0.037, 0.210, 0.462], [0.065, 0.279, 0.594], [0.136, 0.358, 0.698], [0.298, 0.500, 0.815], [0.402, 0.578, 0.853], [0.510, 0.656, 0.882]];
const CLAY = [0.600, 0.620, 0.650], INK = [0.150, 0.225, 0.330], PORCELAIN = [0.930, 0.915, 0.880];
const LETTER = 'rgb(13 20 36)', TAU = 2 * Math.PI;
/** Shu rang ustida toʻq yozuv oʻqiladimi. */
const pale = c => 0.2126 * c[0] ** 2.2 + 0.7152 * c[1] ** 2.2 + 0.0722 * c[2] ** 2.2 > 0.25;
const mix = (a, b, t) => a + (b - a) * t, tint = (c, t) => c.map((v, i) => mix(v, PORCELAIN[i], t));

// MARK: Uydirma disk

let ids = 0;
const file = (name, size) => ({ id: ++ids, name, size, children: [] });
const dir = (name, children, kind = 'folder') => ({ id: ++ids, name, kind, children: children.sort((a, b) => b.size - a.size), size: children.reduce((n, c) => n + c.size, 0) });
/** Koʻp papkada boʻlganidek, borgan sari maydalashadigan fayllar. */
const many = (name, size, count) => {
  const parts = Array.from({ length: count }, (_, i) => 0.72 ** i), sum = parts.reduce((a, b) => a + b);
  return dir(name, parts.map((p, i) => file(`${name.toLowerCase().replaceAll(' ', '-')}-${i + 1}`, p / sum * size)));
};
export const sample = () => {
  const home = dir(tr('Uy papkasi'), [
    dir('Movies', [many(tr('Sayohat 2025'), 41, 8), many(tr('Töy'), 27, 5), many(tr('Darslar'), 22, 9)]),
    dir('Projects', [dir(tr('dokon'), [many('worktrees', 24, 10), many('media', 3.4, 7), many('node_modules', 2.1, 16)]), many(tr('taqvim'), 18, 9), many(tr('oyin'), 11, 8), many(tr('sayt'), 6, 9)]),
    dir('Library', [many('Application Support', 22, 14), many('Caches', 15, 12), many('Developer', 13, 7), many('Mail', 5, 5)]),
    dir('Pictures', [many(tr('Oila'), 26, 9), many(tr('Skanerlar'), 9, 7), many(tr('Ekran rasmlari'), 5, 10)]),
    many('Downloads', 33, 16), many('Documents', 13, 13), many('Music', 6, 8),
  ], 'home');
  const top = [home, many('Applications', 38, 20), many('Library', 10, 8),
    { id: ++ids, name: tr('macOS va boşqalar'), kind: 'system', size: 52, children: [] }, { id: ++ids, name: tr('Böş joy'), kind: 'free', size: 92, children: [] }];
  return { id: 0, name: tr('Disk'), kind: 'disk', children: top, size: top.reduce((n, c) => n + c.size, 0) };
};

export const gigabytes = n => n >= 1 ? [n >= 100 ? Math.round(n) : (Math.round(n * 10) / 10), 'GB'] : [Math.max(1, Math.round(n * 1000)), 'MB'];
export const said = n => size(...gigabytes(n));
export const share = (part, whole) => part / whole < 0.01 ? '<1%' : `${Math.round(part / whole * 100)}%`;
export const canOpen = n => n.children.length > 0;

// MARK: Papkalarni aylanaga joylash

const THINNEST = 0.0028, TRUNK = 0.6;
function place(focus) {
  const out = [];
  const fill = (node, ring, from, to, family, depth) => {
    if (ring >= RINGS.length || !(node.size > 0)) return;
    const isBig = c => canOpen(c) && c.size > TRUNK * node.size, hasTrunk = ring === 0 && node.children.some(isBig);
    let at = from, plain = 0;
    for (const [i, child] of node.children.entries()) {
      const span = (to - from) * child.size / node.size;
      if (span < THINNEST && node.kind !== 'disk') {
        // Chizib boʻlmaydigan mayda-chuyda bitta boʻlak boʻladi.
        if (to - at >= THINNEST) out.push({ id: -1 - node.id, node, isTail: true, ring, from: at, to, color: tint(family ?? CLAY, 0.62) });
        return;
      }
      const isTrunk = hasTrunk && isBig(child);
      let color;
      if (child.kind === 'system') color = tint(CLAY, 0.30 + 0.12 * depth);
      else if (child.kind === 'free') color = PORCELAIN;
      else if (family) color = tint(family, [0, 0.26, 0.46, 0.60][Math.min(3, depth)] + (i % 2 ? 0.07 : 0));
      else if (isTrunk) color = INK;
      else if (!hasTrunk && i < GLAZES.length) color = GLAZES[i];
      else color = tint(INK, 0.30 + 0.12 * (plain++ % 3));
      out.push({ id: child.id, node: child, isTail: false, ring, from: at, to: at + span, color });
      fill(child, ring + 1, at, at + span, isTrunk ? null : family ?? color, isTrunk ? 0 : depth + 1);
      at += span;
    }
  };
  fill(focus, 0, 0, 1, null, 0);
  return out;
}
const tile = (p, { ring = p.ring, from = p.from, to = p.to, visible = true } = {}) => {
  // Kirayotgan va chiqayotgan papkalar oʻrtaga yoki chetga yigʻiladi.
  const [inner, outer] = ring < 0 ? [WELL, WELL] : ring >= RINGS.length ? [RINGS.at(-1)[1], RINGS.at(-1)[1]] : RINGS[ring];
  return { id: p.id, from, to, inner, outer, color: p.color, alpha: visible && ring >= 0 && ring < RINGS.length && p.node.kind !== 'free' ? 1 : 0 };
};

// MARK: Lagandagi xarita

export class DiskPlate {
  constructor(root) {
    this.path = [root]; this.placed = place(root);
    this.version = 0; this.glow = new Map(); this.lit = null;
    this.start = this.goal = this.now = this.placed.map(p => tile(p));
    this.progress = 1; this.seconds = 1; this.shownFor = 9;
  }
  get focus() { return this.path.at(-1); }
  get resting() { return this.progress >= 1 && this.shownFor >= this.seconds + 0.5 && ![...this.glow].some(([id, v]) => v !== (id === this.lit ? 1 : 0)); }
  onchange() {}

  /** Lagan agʻdarilib kelganda boʻlaklar tepadan yelpigʻichdek ochiladi. */
  unfold(instantly) {
    this.#move(this.placed.map(p => tile(p, { from: 0, to: 0, visible: false })), this.placed.map(p => tile(p)), instantly ? 0 : 1.25);
  }
  open(node, instantly) { if (canOpen(node) && node !== this.focus) { const steps = this.#steps(this.focus, node); if (steps) this.#go([...this.path, ...steps], true, instantly); } }
  back(depth = this.path.length - 1, instantly) { if (depth >= 1 && depth < this.path.length) this.#go(this.path.slice(0, depth), false, instantly); }
  #steps(from, to) {
    if (from === to) return [];
    for (const c of from.children) { const rest = this.#steps(c, to); if (rest) return [c, ...rest]; }
    return null;
  }
  // Eski va yangi koʻrinish bitta doiraning ikki balandligi, shuning uchun har boʻlakning ikkalasida ham oʻrni bor.
  #go(next, inward, instantly) {
    const old = this.placed, now = place(next.at(-1)), upper = inward ? this.path : next, lower = inward ? next : this.path, depth = lower.length - upper.length;
    let low = 0, width = 1;
    for (let i = upper.length; i < lower.length; i++) {
      const outer = lower[i - 1], inner = lower[i];
      let before = 0; for (const c of outer.children) { if (c === inner) break; before += c.size; }
      low += width * before / outer.size; width *= inner.size / outer.size;
    }
    const above = p => tile(p, { ring: p.ring + depth, from: low + p.from * width, to: low + p.to * width });
    const at = x => Math.min(1, Math.max(0, (x - low) / width));
    const below = p => tile(p, { ring: p.ring - depth, from: at(p.from), to: at(p.to), visible: at(p.to) - at(p.from) > 1e-6 });
    const [into, away] = inward ? [above, below] : [below, above];
    const staying = new Set(now.map(p => p.id)), leaving = old.filter(p => !staying.has(p.id));
    this.path = next; this.placed = now; this.lit = null;
    this.#move([...now.map(into), ...leaving.map(p => tile(p))], [...now.map(p => tile(p)), ...leaving.map(p => ({ ...away(p), alpha: 0 }))], instantly ? 0 : 0.85);
    this.onchange();
  }
  #move(start, goal, seconds) {
    this.start = start; this.goal = goal; this.seconds = seconds; this.progress = seconds ? 0 : 1; this.shownFor = seconds ? 0 : 9; this.version++;
    this.#blend();
  }
  #blend() {
    const t = this.progress >= 1 ? 1 : 1 - (1 - this.progress) ** 3.4;
    this.now = t >= 1 ? this.goal.filter(g => g.alpha > 0) : this.goal.map((g, i) => {
      const s = this.start[i], m = k => mix(s[k], g[k], t);
      return { id: g.id, from: m('from'), to: m('to'), inner: m('inner'), outer: m('outer'), alpha: m('alpha'), color: s.color.map((v, k) => mix(v, g.color[k], t)) };
    });
  }
  light(id) { if (id === this.lit) return false; this.lit = id; if (id !== null && !this.glow.has(id)) this.glow.set(id, 0); return true; }
  advance(dt) {
    this.shownFor += dt;
    if (this.progress < 1) { this.progress = Math.min(1, this.progress + dt / this.seconds); this.#blend(); this.version++; }
    for (const [id, v] of this.glow) {
      const goal = id === this.lit ? 1 : 0;
      if (v === goal) { if (!goal) this.glow.delete(id); continue; }
      const next = v + (goal - v) * (1 - Math.exp(-dt * 16));
      this.glow.set(id, Math.abs(next - goal) < 0.01 ? goal : next); this.version++;
    }
  }
  tiles() { return this.now.filter(t => t.to - t.from > 0.0004 && t.alpha > 0.005).map(t => [t.from * TAU, t.to * TAU, t.inner, t.outer, ...t.color, t.alpha, this.glow.get(t.id) ?? 0]); }

  /** x, y lagan radiusida, y pastga. Oʻrtasi orqaga qaytaradi. */
  at(x, y) {
    const r = Math.hypot(x, y), ring = RINGS.findIndex(([a, b]) => r >= a - 0.006 && r <= b + 0.006);
    if (r < WELL) return 'heart';
    const turn = (Math.atan2(x, -y) / TAU + 1) % 1;
    return this.placed.find(p => p.ring === ring && p.from <= turn && turn < p.to) ?? null;
  }
  color(node) { return this.placed.find(p => p.node === node && p.ring === 0 && !p.isTail)?.color ?? PORCELAIN; }

  // MARK: Yozuvlar

  /** `fade`: changdan qancha chiqqani. Yozuv chang ustida suzib turmasin. */
  letter(ctx, middle, radius, scale, fade) {
    if (!fade) return;
    const settled = fade * Math.min(1, Math.max(0, (this.shownFor - this.seconds * 0.62) / 0.35));
    ctx.save();
    ctx.translate(middle, middle);
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    if (settled > 0) for (const p of this.placed) if (p.ring < 2 && !p.isTail) this.#inscribe(ctx, p, radius, scale, settled);
    ctx.globalAlpha = fade * Math.min(1, this.shownFor / 0.5);
    this.#heart(ctx, radius);
    ctx.restore();
  }
  #inscribe(ctx, p, radius, scale, alpha) {
    const [inner, outer] = RINGS[p.ring], middle = (inner + outer) / 2 * radius, room = (p.to - p.from) * TAU * middle - 16 * scale;
    if (room < 34 * scale) return;
    const size = Math.min(15 * scale, (outer - inner) * radius * 0.30), turn = (p.from + p.to) / 2, flips = turn > 0.25 && turn < 0.75, gap = size * 0.62;
        const measure = text => [...text].map(c => [c, ctx.measureText(c).width]), sum = g => g.reduce((n, [, w]) => n + w, 0);
    const write = (glyphs, r) => {
      const way = flips ? -1 : 1;
      let along = -sum(glyphs) / 2;
      for (const [c, w] of glyphs) {
        const a = turn * TAU + way * (along + w / 2) / r;
        ctx.save(); ctx.translate(Math.sin(a) * r, -Math.cos(a) * r); ctx.rotate(a + (flips ? Math.PI : 0)); ctx.fillText(c, 0, 0); ctx.restore();
        along += w;
      }
    };
    ctx.fillStyle = pale(p.color) ? LETTER : '#fff';
    ctx.font = `400 ${size * 0.86}px ${FONT}`;
    let amount = measure(said(p.node.size)); if (sum(amount) > room) amount = [];
    ctx.font = `600 ${size}px ${FONT}`;
    let name = measure(p.node.name);
    if (sum(name) > room) { const dots = measure('…'); while (name.length && sum(name) + dots[0][1] > room) name.pop(); if (name.length < 3) return; name.push(...dots); }
    ctx.globalAlpha = alpha;
    write(name, amount.length ? middle + (flips ? -gap : gap) : middle);
    ctx.globalAlpha = alpha * 0.9;
    ctx.font = `400 ${size * 0.86}px ${FONT}`;
    write(amount, middle + (flips ? gap : -gap));
  }
  #heart(ctx, radius) {
    const place = this.lit === null ? null : this.placed.find(p => p.id === this.lit), node = place?.node ?? this.focus, whole = this.focus.size, well = radius * WELL;
    const isDisk = node.kind === 'disk', size = isDisk ? node.size - (node.children.find(c => c.kind === 'free')?.size ?? 0) : place?.isTail ? (place.to - place.from) * whole : node.size;
    const [amount, name] = gigabytes(size), big = well * 0.40, small = well * 0.165;
    const caption = isDisk ? tr('band, jami %@', said(node.size)) : node.kind === 'free' ? tr('oq çinni, hali böş') : place ? share(size, whole) : tr('örtasi orqaga qaytaradi');
    ctx.fillStyle = LETTER;
    ctx.font = `600 ${small}px ${FONT}`; ctx.fillText(place?.isTail ? tr('Qolgan maydalari') : node.name, 0, -big * 0.98, well * 1.6);
    ctx.font = `600 ${big}px ${FONT}`;
    const text = number(amount), w = ctx.measureText(text).width;
    ctx.font = `600 ${big * 0.5}px ${FONT}`;
    const u = ctx.measureText(unit(name)).width, gap = big * 0.14, left = -(w + gap + u) / 2;
    ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
    const alpha = ctx.globalAlpha; ctx.globalAlpha = alpha * 0.62; ctx.fillText(unit(name), left + w + gap, big * 0.36);
    ctx.globalAlpha = alpha;
    ctx.font = `600 ${big}px ${FONT}`; ctx.fillText(text, left, big * 0.36);
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.globalAlpha = alpha * 0.66;
    ctx.font = `400 ${small * 0.92}px ${FONT}`; ctx.fillText(caption, 0, big * 0.92, well * 1.7);
    ctx.globalAlpha = alpha;
  }
}
