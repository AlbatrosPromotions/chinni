// Disk tarixi: ilovadagi abr matoning oʻzi (Sources/Chinni/History/RibbonShader.swift, WebGL2 da).
// Har kun bitta sarv: rangi kim joy olganini, boʻyi qancha olganini bildiradi. Hali toʻqilmagan iplar disk toʻladigan kungacha.

import { tr } from './words.js';

const { abs, min, max, round, floor, exp } = Math;
export const DAYS = 30, AHEAD = 9, MOST = 6, SIDE = 20, EDGE = 12, ABOVE = 34, BELOW = 34;
const SECONDS = 2.3;

/** Kim: nomi, papkasi, rangi. Ranglar xaritadagi sirlar, eng kattasi birinchi. */
export const OWNERS = {
  xcode:     ['Xcode', '~/Library/Developer/Xcode', [0.037, 0.210, 0.462]],
  films:     ['Movies', '~/Movies', [0.065, 0.279, 0.594]],
  worktrees: [tr('Loyiha nusxalari'), tr('~/Projects/dokon/.claude/worktrees'), [0.136, 0.358, 0.698]],
  photos:    [tr('Fotolar'), '~/Pictures/Photos Library', [0.298, 0.500, 0.815]],
  docker:    ['Docker', '~/Library/Containers/com.docker.docker', [0.402, 0.578, 0.853]],
  loads:     ['Downloads', '~/Downloads', [0.510, 0.656, 0.882]],
  figma:     ['Figma', '~/Library/Application Support/Figma', [0.430, 0.465, 0.520]],
  claude:    ['Claude', '~/.claude/projects', [0.590, 0.615, 0.655]],
  rest:      [tr('macOS va mayda narsalar'), '', [0.690, 0.705, 0.730]],
};
const NAMES = Object.keys(OWNERS);

/** Necha kun oldin, kim, necha GB. Minus: boʻshagan joy. */
const STORY = {
  29: { rest: .6 }, 28: { docker: 1.2, rest: .3 }, 26: { photos: 3.8, docker: .9 }, 24: { xcode: 2.1, photos: 1 }, 22: { worktrees: 5.2, docker: 1.4, rest: .6 }, 21: { docker: .8 },
  20: { films: 2.6, rest: .4 }, 18: { xcode: 6.9, worktrees: 1.6, rest: .5 }, 16: { photos: 1.4 }, 15: { loads: 3.1, docker: 1.1 }, 13: { docker: 2.2, worktrees: 1.2 },
  12: { xcode: 1.1, worktrees: -5.6, docker: -2 }, 10: { films: 4.4, photos: 1.9, docker: .8 }, 9: { figma: .7 }, 8: { docker: 1, worktrees: .6 }, 6: { photos: 2.4, claude: .6 },
  5: { films: -4.1, rest: .4 }, 4: { worktrees: 3.3, xcode: 1.8 }, 3: { xcode: 14.2, docker: 1.3, rest: .7 }, 2: { loads: 2, photos: 1.2, xcode: -1 }, 1: { films: 6.1, worktrees: 1, rest: .5 }, 0: { docker: .9, rest: .2 },
};
const sum = (day, way) => Object.values(day).reduce((n, v) => n + max(0, v * way), 0);
export const month = Array.from({ length: DAYS }, (_, i) => { const back = DAYS - 1 - i, all = STORY[back] ?? {}; return { back, all, added: sum(all, 1), removed: sum(all, -1) }; });
export const peak = month.reduce((a, b) => b.added > a.added ? b : a);
/** Tanlangan kun yoki butun oy: kim qancha qoʻshgani, kattasi birinchi. */
export function rows(days) {
  const out = new Map();
  for (const { all } of days) for (const [who, gb] of Object.entries(all)) { const r = out.get(who) ?? { who, added: 0, removed: 0 }; if (gb > 0) r.added += gb; else r.removed -= gb; out.set(who, r); }
  return [...out.values()].sort((a, b) => b.added - a.added || b.removed - a.removed);
}

const VS = `#version 300 es
void main() { gl_Position = vec4(vec2((gl_VertexID << 1) & 2, gl_VertexID & 2) * 2. - 1., 0., 1.); }`;
const FS = `#version 300 es
precision highp float; precision highp int; precision highp sampler2D;
uniform vec2 uSize; uniform float uScale, uDark; uniform vec4 uCloth;
uniform float uPitch, uDays, uWoven, uBeam, uTime, uSway, uPick, uPicked, uLit, uHush, uMonday;
uniform vec2 uLight; uniform vec3 uInks[${NAMES.length}]; uniform sampler2D uStitches;
out vec4 result;
const vec3 GLAZE = vec3(.080, .215, .520), ACCENT = vec3(.300, .470, .700);
const float EDGE = ${EDGE}., STRAND = 2., PI = 3.14159265;
float hash(float n) { return fract(sin(n * 127.1 + 11.7) * 43758.5453); }
float noise(float x, float seed) { float i = floor(x), f = fract(x); f = f * f * (3. - 2. * f); return mix(hash(i + seed * 57.), hash(i + 1. + seed * 57.), f); }
vec2 fold(float x) { float a = x * .0125 + .6 + uTime * .9, b = x * .0047 + 2.1 - uTime * .5; return vec2(2.2 * sin(a) + 2.6 * sin(b), .62 * cos(a) + .38 * cos(b)); }
float cypress(float t) { if (t >= 1.) return -1.; return sqrt(max(0., 1. - t)) * (.80 + .34 * t) * mix(.72, 1., smoothstep(-.10, .10, t)); }

vec3 dye(float x, float y, float high, float row, vec3 ivory) {
  float slip = (hash(floor(row / 4.) + 3.) - .5) * 2.6 + (hash(row) - .5) * 2.2;
  float at = (x + slip) / uPitch, day = floor(at);
  vec3 ground = ivory;
  if (day < 0. || day >= uDays) return ground;
  float monday = uMonday + floor((day - uMonday) / 7.) * 7.;
  float side = abs(fract(at) - .5) * uPitch, wide = min(uPitch * .5, 15.);
  float week = (day - monday + fract(at)) / 7., rise = y / high - .5;
  float ring = abs(week - .5) * 2. + abs(rise) * 2. * (1. - .25 * cos(rise * 6.283));
  float weave = max(smoothstep(.05, 0., abs(ring - .80) - .030), max(smoothstep(.05, 0., abs(ring - .60) - .012), smoothstep(.06, 0., ring - .34) * smoothstep(0., .05, ring - .16)));
  ground = mix(ground, ground * vec3(.948, .930, .896), weave);
  if (day == monday) ground = mix(ground, ground * vec3(.93, .905, .86), 1. - smoothstep(.5, 1.4, abs(fract(at) * uPitch - .4)));
  float grown = 1. - pow(1. - smoothstep(0., 1., (uWoven - day - .4) / 4.), 2.2);
  vec3 c = ground;
  float soft = .75 + .5 * hash(row + day * 7.);
  for (int way = 0; way < 2; way++) {
    float h = way == 0 ? y : high - y;
    for (int k = ${MOST - 1}; k >= 0; k--) {
      vec2 s = texelFetch(uStitches, ivec2(k + way * ${MOST}, int(day)), 0).xy;
      if (s.x <= 0.) continue;
      float tall = max(2., s.x * high * grown), half_ = cypress(h / tall) * wide * .94;
      if (half_ <= 0.) continue;
      float cover = smoothstep(-soft, soft, half_ - side);
      vec3 ink = uInks[int(s.y + .5)];
      float quiet = uHush * (abs(s.y - uLit) < .5 ? 0. : .80);
      if (way == 1) {
        float rim = 1. - smoothstep(.7, 1.9, abs(half_ - side - .9));
        c = mix(c, mix(mix(ivory, ink, .20 + .62 * rim), ivory, quiet), cover);
      } else {
        vec3 tone = mix(ink, ink * 1.10 + .03, h / tall);
        tone = mix(tone, mix(ivory, ink, .72), (1. - smoothstep(.6, 2.6, half_ - side)) * .45);
        c = mix(c, mix(tone, ivory, quiet), cover);
      }
    }
  }
  float away = uPicked * (abs(day - uPick) < .5 ? 0. : 1.);
  return mix(c, mix(c, ivory, .60), away);
}
vec3 border(float x, float y, vec3 ivory) {
  vec2 cell = floor(vec2(x, y) / 1.5);
  float rows = floor(EDGE / 1.5), up = abs(mod(cell.x, 12.) - 6.), v = cell.y;
  if (v == 0. || v == rows - 1.) return GLAZE * .72;
  float tooth = floor((rows - 2.) * (1. - up / 6.));
  return v <= tooth - 2. ? ACCENT : v <= tooth ? ivory * .97 : GLAZE;
}
void over(inout vec3 color, inout float alpha, vec3 c, float a) { color = mix(color * alpha, c, a); alpha = a + alpha * (1. - a); color /= max(alpha, 1e-4); }

void main() {
  vec2 p = vec2(gl_FragCoord.x, uSize.y * uScale - gl_FragCoord.y) / uScale;
  float px = 1. / uScale;
  vec2 f = fold(p.x), q = vec2(p.x, p.y - f.x);
  float left = uCloth.x, top = uCloth.y, bottom = uCloth.w, high = bottom - top, front = min(left + min(uWoven, uDays) * uPitch, uCloth.z);
  vec3 ivory = mix(vec3(.955, .950, .938), vec3(.905, .900, .890), uDark), color = vec3(0);
  vec2 away = vec2(max(max(left + 3. - p.x, p.x - (front - 5.)), 0.), max(max(top + 14. - q.y, q.y - (bottom + 7.)), 0.));
  float alpha = exp(-dot(away, away) / 70.) * mix(.20, .55, uDark) * smoothstep(0., 20., front - left);

  if (p.x > front - 6. && p.x < uBeam) {
    float t = clamp((p.x - front) / max(1., uBeam - front), 0., 1.), slack = sin(PI * t), lift = f.x * (1. - smoothstep(0., .9, t));
    const float GAP = 4.;
    float y0 = p.y - lift, best = 0., tone = 0., base = floor((y0 - top) / GAP);
    for (float j = base - 2.; j <= base + 2.; j++) {
      float rest = top + (j + .5) * GAP;
      if (rest < top || rest > bottom) continue;
      float hang = slack * (1.6 * (hash(j + 40.) - .35) + uSway * 3.2 * sin(uTime * (5. + 3. * hash(j)) + j * 1.7 + p.x * .02));
      float cover = 1. - smoothstep(.42 - px * .5, .42 + px * .6, abs(y0 - rest - hang));
      if (cover > best) { best = cover; tone = hash(j + 9.); }
    }
    vec3 yarn = mix(mix(vec3(.66, .59, .47), vec3(.78, .71, .58), tone), mix(vec3(.58, .54, .48), vec3(.74, .70, .62), tone), uDark);
    float rim = min(p.y - top, bottom - p.y);
    yarn = mix(yarn, mix(GLAZE, vec3(1), .12 + .25 * uDark), (1. - smoothstep(EDGE - 3., EDGE + 1., rim)) * .8);
    over(color, alpha, yarn, best);
  }

  float row = floor((q.y - top) / STRAND), ragged = hash(row + 71.) * 2.2;
  float inside = smoothstep(-px, px, min(q.y - top, bottom - q.y)) * smoothstep(-px, px, front - ragged - p.x) * smoothstep(-px, px, p.x - left);
  if (inside > 0.) {
    float x = p.x - left, y = bottom - EDGE - (top + (row + .5) * STRAND), field = high - 2. * EDGE;
    vec3 c;
    if (q.y < top + EDGE) c = border(x, q.y - top, ivory);
    else if (q.y > bottom - EDGE) c = border(x, bottom - q.y, ivory);
    else c = dye(x, y, field, row, ivory);
    float round_ = abs(fract((q.y - top) / STRAND) - .5) * 2., streak = noise(x / 26. + hash(row) * 40., row) - .5;
    c *= 1. - .085 * round_ * round_ + .055 * streak;
    c *= 1. + .075 * f.y;
    float gloss = exp(-pow((f.y - .78 + (uLight.x - .5) * .5) * 3.6, 2.)) * (.62 + .76 * (streak + .5));
    c += gloss * (.075 - .03 * uDark) * (.55 + .45 * sin(PI * clamp((q.y - top) / high, 0., 1.)));
    c += (1. - smoothstep(0., 26., front - p.x)) * (1. - step(uDays, uWoven)) * .10;
    float roll = clamp((p.x - left) / 11., 0., 1.), bow = 1. - 2. * roll;
    if (roll < 1.) c *= .60 + .42 * sqrt(max(0., 1. - bow * bow));
    c *= 1. - .30 * exp(-pow(max(0., p.x - left - 11.) / 4.5, 2.)) * step(1., roll);
    over(color, alpha, c, inside);
  }

  const float WIDE = 5.;
  vec2 b = vec2(p.x - uBeam, p.y - (top + bottom) * .5);
  float tall = high * .5 + 9., d = length(vec2(b.x, max(abs(b.y) - tall + WIDE, 0.))) - WIDE;
  float s = exp(-pow(max(0., length(vec2(b.x - 3., max(abs(b.y - 5.) - tall + WIDE, 0.))) - WIDE) / 6., 2.)) * mix(.22, .5, uDark);
  color = color * alpha * (1. - s); alpha = s + alpha * (1. - s); color /= max(alpha, 1e-4);
  float n = b.x / WIDE;
  vec3 wood = GLAZE * (.42 + .60 * sqrt(max(0., 1. - n * n)) - .25 * n) + vec3(.20, .15, .16) * exp(-pow((n + .38) * 4.2, 2.));
  float ring = min(abs(abs(b.y) - (high * .5 + 2.)), abs(abs(b.y) - (high * .5 - 3.)));
  wood = mix(wood, ACCENT * (.75 + .5 * sqrt(max(0., 1. - n * n))), 1. - smoothstep(.7, 1.2, ring));
  over(color, alpha, wood, smoothstep(px, -px, d));
  result = vec4(clamp(color, 0., 1.) * alpha, alpha);
}`;

/** Bir marta toʻqiladi, keyin tinch turadi. Faqat pointer qimirlatadi. */
export class Ribbon {
  constructor(canvas) {
    this.canvas = canvas;
    this.gl = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false });
    if (!this.gl) throw new Error('webgl2');
    this.dark = this.still = this.visible = false;
    this.progress = 0; this.time = 0; this.sway = 0; this.light = this.lightGoal = .5;
    this.pick = 0; this.picked = 0; this.isPicked = false; this.lit = -1; this.hush = 0; this.isLit = false; this.frame = 0; this.woven = false;
    this.#build();
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.#build(); this.wake(); });
    new ResizeObserver(() => { this.measure(); this.wake(); }).observe(canvas);
    new IntersectionObserver(seen => { this.visible = seen.at(-1).isIntersecting; this.wake(); }).observe(canvas);
    document.addEventListener('visibilitychange', () => this.wake());
    this.measure();
  }
  #build() {
    const gl = this.gl, p = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, VS], [gl.FRAGMENT_SHADER, FS]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, source); gl.compileShader(s); gl.attachShader(p, s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
    }
    gl.linkProgram(p); gl.useProgram(p);
    this.at = name => gl.getUniformLocation(p, name);
    const cache = new Map();
    this.set = (name, ...v) => { if (!cache.has(name)) cache.set(name, this.at(name)); gl[`uniform${v.length}f`](cache.get(name), ...v); };
    gl.uniform3fv(this.at('uInks'), NAMES.flatMap(n => OWNERS[n][2]));
    gl.bindVertexArray(gl.createVertexArray());
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST);
    this.laid = -1;
  }
  /** Tor ekranda oxirgi kunlargina: har sarv barmoq bilan bosiladigan boʻlib qoladi. */
  measure() {
    const width = this.width = this.canvas.clientWidth, height = this.height = this.canvas.clientHeight;
    if (!width) return;
    this.days = width < 520 ? 14 : width < 860 ? 21 : DAYS;
    this.shown = month.slice(-this.days);
    this.pitch = (width - SIDE * 2) / (this.days + AHEAD);
    this.beam = width - SIDE;
    this.onmeasure?.();
  }
  x(i) { return SIDE + this.pitch * (i + .5); }
  column(x) { const i = floor((x - SIDE) / this.pitch); return i >= 0 && i < this.days ? i : null; }
  #lay() {
    if (this.laid === this.days) return;
    this.laid = this.days;
    const gl = this.gl, data = new Float32Array(this.days * MOST * 2 * 2), full = max(...this.shown.map(d => d.added + d.removed)) / .9;
    this.shown.forEach(({ all }, day) => [1, -1].forEach((way, w) => {
      let to = 0;
      Object.entries(all).filter(([, v]) => v * way > 0).sort((a, b) => abs(b[1]) - abs(a[1])).forEach(([who, v], k) => { to += abs(v) / full; data.set([to, NAMES.indexOf(who)], (day * MOST * 2 + w * MOST + k) * 2); });
    }));
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RG32F, MOST * 2, this.days, 0, gl.RG, gl.FLOAT, data);
  }
  weave() { if (this.woven) return; this.woven = true; if (this.still) this.progress = 1; this.wake(); }
  choose(i) { this.isPicked = i !== null; if (i !== null) this.pick = i; this.wake(); }
  show(who) { this.isLit = who !== null; if (who !== null) this.lit = NAMES.indexOf(who); this.wake(); }
  pointer(x, y) {
    if (this.still) return;
    if (x === null) { this.lightGoal = .5; this.old = null; } else {
      if (this.old) this.sway = min(1, this.sway + min(.12, Math.hypot(x - this.old[0], y - this.old[1]) / 260));
      this.old = [x, y]; this.lightGoal = x / this.width;
    }
    this.wake();
  }
  wake() { if (!this.frame && this.visible && !document.hidden) { this.last = 0; this.frame = requestAnimationFrame(t => this.#tick(t)); } }
  get resting() {
    return (this.progress >= 1 || !this.woven) && this.sway < .004 && abs(this.picked - this.isPicked) < .004 && abs(this.hush - this.isLit) < .004 && abs(this.light - this.lightGoal) < .002;
  }
  #tick(now) {
    this.frame = 0;
    if (this.lost || !this.visible || document.hidden || !this.width) return;
    const dt = min(.05, this.last ? (now - this.last) / 1000 : 1 / 60), ease = (v, goal, rate) => v + (goal - v) * (1 - exp(-dt * rate));
    this.last = now;
    if (this.woven && this.progress < 1) { this.progress = this.still ? 1 : min(1, this.progress + dt / SECONDS); this.sway = this.still ? 0 : max(this.sway, .55 * (1 - this.progress)); }
    this.time += dt * min(1, this.sway * 2);
    this.sway = ease(this.sway, 0, 1.5);
    this.picked = this.still ? +this.isPicked : ease(this.picked, +this.isPicked, 13);
    this.hush = this.still ? +this.isLit : ease(this.hush, +this.isLit, 13);
    this.light = ease(this.light, this.lightGoal, 4);
    this.draw();
    if (!this.resting) this.frame = requestAnimationFrame(t => this.#tick(t));
  }
  draw() {
    const { gl, canvas, width, height } = this, scale = min(devicePixelRatio || 1, 2), w = round(width * scale), h = round(height * scale);
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    this.#lay();
    gl.viewport(0, 0, w, h);
    const p = this.progress, eased = p < .5 ? 2 * p * p : 1 - (2 - 2 * p) ** 2 / 2, today = (new Date().getDay() + 6) % 7;
    const values = { uSize: [width, h / scale], uScale: [scale], uDark: [+this.dark], uCloth: [SIDE, ABOVE, SIDE + this.pitch * this.days, height - BELOW], uPitch: [this.pitch], uDays: [this.days], uWoven: [eased * (this.days + 5)],
      uBeam: [this.beam], uTime: [this.time], uSway: [this.sway], uPick: [this.pick], uPicked: [this.picked], uLit: [this.lit], uHush: [this.hush], uMonday: [this.days - 1 - today], uLight: [this.light, .5] };
    for (const [name, v] of Object.entries(values)) this.set(name, ...v);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}
