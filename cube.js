// Nurli kubni chizadi. Ilovaning oʻz chizgichi (CubeShader.swift, CubeRenderer.swift) WebGL2 ga oʻgirilgan: oʻsha xona, oʻsha nur, oʻsha belgilar.
// Bitta GL hamma joyga yetadi: har bir kub oʻz <canvas> iga koʻchiriladi.

const { sqrt, cos, sin, tan, min, max, abs, round, PI, exp } = Math;

// MARK: Hisob

export const v = {
  add: (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], sub: (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]],
  mul: (a, k) => [a[0] * k, a[1] * k, a[2] * k], dot: (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2],
  cross: (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]],
  mix: (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t],
  norm: a => { const l = Math.hypot(...a); return [a[0] / l, a[1] / l, a[2] / l]; },
};
/** Matritsalar ustun boʻyicha, GL dagidek. */
export const m4 = {
  one: () => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
  rows: (a, b, c, d) => [a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1], a[2], b[2], c[2], d[2], a[3], b[3], c[3], d[3]],
  mul(a, b) { const o = new Array(16); for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]; return o; },
  at: (p, k = 1) => [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, p[0], p[1], p[2], 1],
  turn(angle, axis) {
    const [x, y, z] = axis, c = cos(angle), s = sin(angle), t = 1 - c;
    return [t * x * x + c, t * x * y + s * z, t * x * z - s * y, 0, t * x * y - s * z, t * y * y + c, t * y * z + s * x, 0, t * x * z + s * y, t * y * z - s * x, t * z * z + c, 0, 0, 0, 0, 1];
  },
  /** Burilish, bir xil kattalashtirish va siljitish uchun. */
  back(m) {
    const k = 1 / (m[0] * m[0] + m[1] * m[1] + m[2] * m[2]), r = [m[0] * k, m[4] * k, m[8] * k, 0, m[1] * k, m[5] * k, m[9] * k, 0, m[2] * k, m[6] * k, m[10] * k, 0, 0, 0, 0, 1], p = [m[12], m[13], m[14]];
    for (let i = 0; i < 3; i++) r[12 + i] = -(r[i] * p[0] + r[4 + i] * p[1] + r[8 + i] * p[2]);
    return r;
  },
  point: (m, p, w = 1) => [0, 1, 2, 3].map(i => m[i] * p[0] + m[4 + i] * p[1] + m[8 + i] * p[2] + m[12 + i] * w),
};
const coded = hex => [hex >> 16 & 255, hex >> 8 & 255, hex & 255].map(c => c / 255);
export const line = c => c.map(x => x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4);
/** 0xrrggbb dan, nur qoʻshiladigan koʻrinishda. */
export const ink = hex => line(coded(hex));

export const STUFF = { shell: 0, disk: 1, tile: 2, ice: 3, layer: 4 }, LIGHT = { even: 0, points: 1, layer: 2 };
export const SIGHT = v.norm([1, 0.8, 1]), RIGHT = v.norm([1, 0, -1]), UP = v.cross(SIGHT, RIGHT);

// MARK: Boʻlaklarga oʻyilgan belgilar, 24 ga 24 maydonda. Roʻyxatlarda ham shular turadi.

const ring = (x, y, r) => `M${x - r} ${y}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0z`;
const box = (x, y, w, h, r) => `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${2 * r - w}a${r} ${r} 0 0 1 ${-r} ${-r}v${2 * r - h}a${r} ${r} 0 0 1 ${r} ${-r}z`;
const flake = [0, 1, 2, 3, 4, 5].map(k => { const at = (x, y) => { const a = k * PI / 3; return `${(12 + x * cos(a) - y * sin(a)).toFixed(2)} ${(12 + x * sin(a) + y * cos(a)).toFixed(2)}`; }; return `M12 12L${at(0, -10.5)}M${at(-3.4, -9.4)}L${at(0, -6)}L${at(3.4, -9.4)}`; }).join('');
export const SIGNS = {
  crossed: 'M11.5 21.5H6.5a2 2 0 0 1-2-2V4.5a2 2 0 0 1 2-2H14L19.5 8V12M14 2.5V8H19.5M16 16.5L21 21.5M21 16.5L16 21.5',
  spark: 'M11 4Q12.9 11.1 20 13 12.9 14.9 11 22 9.1 14.9 2 13 9.1 11.1 11 4zM19.5 1.5V6.5M17 4H22' + ring(4, 20, 1.2),
  large: 'M14 10L21 3M15 3H21V9M10 14L3 21M9 21H3V15',
  code: 'M7.5 7L2.5 12 7.5 17M16.5 7L21.5 12 16.5 17M14 4L10 20',
  flake,
  sand: 'M6.5 2.8H17.5M6.5 21.2H17.5M7.8 2.8V6.4C7.8 9 12 10.2 12 12 12 13.8 7.8 15 7.8 17.6V21.2M16.2 2.8V6.4C16.2 9 12 10.2 12 12 12 13.8 16.2 15 16.2 17.6V21.2',
  again: 'M18.55 6.57A8.5 8.5 0 1 1 15.62 4.3M19.6 2.8L19.2 7.2 14.8 6.8',
  lines: 'M4 5H20M4 9.7H15M4 14.4H18M4 19H11',
  check: ring(12, 12, 9) + 'M7.8 12.4L10.8 15.3 16.3 9',
  talk: 'M5 21V17A2.2 2.2 0 0 1 3 14.8V6A2.5 2.5 0 0 1 5.5 3.5H18.5A2.5 2.5 0 0 1 21 6V14.5A2.5 2.5 0 0 1 18.5 17H9.4z',
  stack: 'M12 2.5L21.5 7.5 12 12.5 2.5 7.5zM2.5 12L12 17 21.5 12M2.5 16.5L12 21.5 21.5 16.5',
  build: 'M12 2.5L20.5 7.2V16.8L12 21.5 3.5 16.8V7.2zM3.5 7.2L12 12 20.5 7.2M12 12V21.5',
  pack: 'M12 3V15M7 10.2L12 15.2 17 10.2M4 16.5V20.5H20V16.5',
  dead: box(6, 2, 12, 20, 2.8) + 'M9.6 9.6L14.4 14.4M14.4 9.6L9.6 14.4',
  clock: ring(12, 12, 9) + 'M12 6.6V12.2L15.8 14.4',
  record: box(2.5, 3.5, 19, 13.5, 2.2) + ring(12, 10.2, 2.9) + 'M8 21H16M12 17V21',
  copies: box(8.5, 8.5, 12.5, 12.5, 2.2) + 'M5.5 15.5H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2H13.5a2 2 0 0 1 2 2V5.5',
  tray: 'M12 2.5V11M8.4 7.6L12 11.2 15.6 7.6M6.5 8L3 14V20.5H21V14L17.5 8M3 14H8.5L10 16.8H14L15.5 14H21',
  month: box(3, 4.5, 18, 16.5, 2.2) + 'M3 10H21M8 2.5V6.5M16 2.5V6.5',
};
const SIGN = Object.keys(SIGNS);
export const signAt = name => SIGN.indexOf(name);

// MARK: Shader. Har bir qattiq narsa qirrasi yumaloq quti, shuning uchun bitta juft hammasini chizadi.

const SCENE = `#version 300 es
precision highp float; precision highp int; precision highp sampler2DShadow; precision highp sampler2DArray;
uniform mat4 view, sunView, toRoot, toInside; uniform vec4 eye, sun, sunColor, rim, paint, deep, hot, sky[9], lampAt[4], lampX[4], lampY[4], lampInk[4], room, skyTop, skyLow, skyGlow;
const float PI = 3.14159265;
`;
const BOX = `layout(location = 0) in vec3 side; layout(location = 1) in vec3 slope; layout(location = 2) in float face;
layout(location = 3) in mat4 place; layout(location = 7) in vec4 half_; layout(location = 8) in vec4 ink; layout(location = 9) in vec4 more; layout(location = 10) in vec4 mark; layout(location = 11) in vec4 cut; layout(location = 12) in float own;`;
const BOX_VS = `${SCENE}${BOX}
out vec3 vp, vw, vn, vr, vrn; out vec4 vs; flat out vec4 fHalf, fInk, fMore, fMark, fCut; flat out int fFace;
void main() {
  float r = half_.w; vec3 p = side * (half_.xyz - r) + slope * r; vec4 w = place * vec4(p, 1.);
  vp = p; vw = w.xyz; vn = (place * vec4(slope, 0.)).xyz; fFace = int(face); fHalf = half_; fInk = ink; fMore = more; fMark = mark; fCut = cut;
  if (own > .5) { vr = (toInside * w).xyz; vrn = (toInside * vec4(vn, 0.)).xyz; } else { vr = (toRoot * w).xyz; vrn = (toRoot * vec4(vn, 0.)).xyz; }
  vs = sunView * vec4(w.xyz + normalize(vn) * .016, 1.); gl_Position = view * w;
}`;
const SHADE_VS = `${SCENE}${BOX}
void main() { float r = half_.w; gl_Position = sunView * (place * vec4(side * (half_.xyz - r) + slope * r, 1.)); }`;
const SHADE_FS = `#version 300 es
precision mediump float; void main() {}`;
const BOX_FS = many => `${SCENE}
uniform sampler2DShadow map; uniform sampler2DArray signs; uniform vec4 near[${many * 2}];
in vec3 vp, vw, vn, vr, vrn; in vec4 vs; flat in vec4 fHalf, fInk, fMore, fMark, fCut; flat in int fFace; out vec4 color;
struct Skin { vec3 base; float rough, metal, coat, coatRough; vec3 own; };
float sat(float x) { return clamp(x, 0., 1.); }
float smith(float nl, float nv, float a) { float a2 = a * a; return .5 / max(1e-5, nl * sqrt(a2 + (1. - a2) * nv * nv) + nv * sqrt(a2 + (1. - a2) * nl * nl)); }
float ggx(float nh, float a) { float a2 = a * a, d = nh * nh * (a2 - 1.) + 1.; return a2 / (PI * d * d); }
vec3 fresnel(vec3 f0, float vh) { return f0 + (1. - f0) * pow(1. - vh, 5.); }
vec2 parts(float rough, float nv) { vec4 r = rough * vec4(-1., -.0275, -.572, .022) + vec4(1., .0425, 1.04, -.04); float a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y; return vec2(-1.04, 1.04) * a + r.zw; }
vec3 dull(vec3 n) {
  return max(vec3(0.), sky[0].rgb + sky[1].rgb * n.y + sky[2].rgb * n.z + sky[3].rgb * n.x + sky[4].rgb * n.x * n.y + sky[5].rgb * n.y * n.z + sky[6].rgb * (3. * n.z * n.z - 1.) + sky[7].rgb * n.x * n.z + sky[8].rgb * (n.x * n.x - n.y * n.y));
}
// Xonadagi yumshoq chiroqlar aksi: yuza qancha xira boʻlsa, cheti shuncha yumshoq.
vec3 mirror(vec3 r, float rough) {
  vec3 c = vec3(.397, .497, .737); float a = rough * rough;
  for (int i = 0; i < 4; i++) {
    vec3 at = lampAt[i].xyz; float far = length(at), f = dot(r, at / far); if (f <= .05) continue;
    vec3 hit = r * (far / f); float b = far * (.015 + 1.9 * a), u = abs(dot(hit, lampX[i].xyz)), w = abs(dot(hit, lampY[i].xyz));
    vec2 e = smoothstep(vec2(-b), vec2(b), vec2(lampX[i].w - u, lampY[i].w - w)); c = mix(c, lampInk[i].rgb, e.x * e.y);
  }
  return c;
}
// Nuqta xonaning qancha qismini boshqa qutilar orasidan koʻradi.
float contact(int from, int count, vec3 p, vec3 n) {
  float lost = 0., share = .5, h = .05;
  for (int k = 0; k < 3; k++) {
    vec3 q = p + n * h; float d = h;
    for (int i = from; i < from + count; i++) { vec3 a = abs(q - near[2 * i].xyz) - near[2 * i + 1].xyz; d = min(d, length(max(a, 0.)) + min(max(a.x, max(a.y, a.z)), 0.)); }
    lost += share * (1. - max(0., d) / h); share *= .62; h = k == 0 ? .12 : .24;
  }
  return clamp(1. - lost, 0., 1.);
}
float lit(vec4 at) {
  vec3 p = at.xyz * .5 + .5; p.z -= .0012; float t = 1.7 / float(textureSize(map, 0).x), sum = 0.;
  for (int y = -TAPS; y <= TAPS; y++) for (int x = -TAPS; x <= TAPS; x++) sum += float((TAPS + 1 - abs(x)) * (TAPS + 1 - abs(y))) * texture(map, vec3(p.xy + vec2(x, y) * t, p.z));
  return sum / float((TAPS + 1) * (TAPS + 1) * (TAPS + 1) * (TAPS + 1));
}
vec3 shade(Skin k, vec3 n, vec3 v, float sunlit, float seen) {
  float nv = clamp(dot(n, v), .02, 1.), nl = sat(dot(n, sun.xyz)); vec3 h = normalize(sun.xyz + v); float nh = sat(dot(n, h)), vh = sat(dot(v, h));
  float rough = max(k.rough, .0525), a = rough * rough, ca = k.coatRough * k.coatRough; vec3 f0 = mix(vec3(.04), k.base, k.metal), dif = k.base * (1. - k.metal), light = sunColor.rgb * sun.w * nl * sunlit;
  vec3 c = light * (dif / PI + fresnel(f0, vh) * smith(nl, nv, a) * ggx(nh, a)), r = reflect(-v, n); vec2 e = parts(rough, nv);
  c += sunColor.w * (dull(n) * dif + mirror(r, rough) * (f0 * e.x + e.y));
  if (k.coat > 0.) {
    vec2 ce = parts(k.coatRough, nv); vec3 top = light * fresnel(vec3(.04), vh) * smith(nl, nv, ca) * ggx(nh, ca) + sunColor.w * mirror(r, k.coatRough) * (.04 * ce.x + ce.y);
    c = c * (1. - k.coat * fresnel(vec3(.04), nv).x) + top * k.coat;
  }
  return c * mix(1., seen, .78);
}
void main() {
  int kind = int(fInk.w + .5); vec3 n = normalize(vn), v = normalize(eye.xyz - vw);
  // Ishlov berilgan detaldagidek ingichka silliq qirra.
  vec3 e = smoothstep(vec3(.038), vec3(.030), fHalf.xyz - abs(vp)); float edge = kind == 2 || kind == 4 ? 0. : sat(e.x + e.y + e.z - 1.);
  bool inner = ((int(fMore.x + .5) >> fFace) & 1) == 1;
  Skin k = Skin(fInk.rgb, .42, 0., .35, .2, vec3(0.));
  if (kind == 0 && inner) k = Skin(mix(vec3(.0232, .1144, .7454), rim.rgb, edge), .2, .55, .6, 0., vec3(.737, .823, 1.) * fMore.w * (1. - edge));
  if (kind == 1) { float y = vp.y / (2. * fHalf.y) + .5, full = paint.w; k.base = mix(k.base, paint.rgb, smoothstep(full - .004, full + .004, y)); k.rough = .26; k.coat = .8; k.coatRough = .1; k.own = vec3(.25, .75, 1.6) * smoothstep(.012, .003, abs(y - full) * 2. * fHalf.y); }
  if (kind == 2) { k.rough = .38; k.coat = .5; k.coatRough = 0.; k.own = vec3(.0284, .1746, 1.) * fMore.w; }
  if (kind == 4) { k.rough = .26; k.coat = .8; k.coatRough = .1; k.own = vec3(.0284, .1746, 1.) * fMore.w; }
  if (kind == 3) { k.rough = .3; k.coat = 1.; k.coatRough = .32; }
  k.rough = mix(k.rough, .10, edge); k.metal = mix(k.metal, .55, edge);
  // Tirqishdagi nur tushgan joy.
  if (fMore.y > 0.) { float d = fHalf.y + (fMore.z > 0. ? vp.y : -vp.y), g = fMore.y * (.75 * exp(-d * 20.) + .4 * exp(-d * 6.)); k.base *= mix(vec3(1.), vec3(.10, .30, 1.), min(1., g * 1.1)); k.own += vec3(.02, .16, .95) * g; }
  vec3 du = dFdx(n), dv = dFdy(n); float bend = min(.25, .5 * (dot(du, du) + dot(dv, dv)));
  k.rough = pow(pow(k.rough, 4.) + bend, .25); k.coatRough = pow(pow(k.coatRough, 4.) + bend, .25);
  float seen = contact(int(fCut.z + .5), int(fCut.w + .5), vr, normalize(vrn)), sunlit = dot(n, sun.xyz) > 0. ? lit(vs) : 0.;
  vec3 c = shade(k, n, v, sunlit, seen) + k.own;
  // Boʻlim belgisi tashqi yuzlariga oʻyilgan.
  vec2 q = fFace == 4 ? vp.xy : fFace == 0 ? vec2(-vp.z, vp.y) : fFace == 1 ? vec2(vp.z, vp.y) : fFace == 5 ? vec2(-vp.x, vp.y) : vec2(vp.x, -vp.z);
  float size = max(fCut.x, .01); if (kind == 3) { size = .6; if (fFace == 2) { q = vec2(q.x - q.y, q.x + q.y) * .70711; size = .62; } } else q.x -= fFace < 2 ? fCut.y : -fCut.y;
  q /= size; vec2 dx = dFdx(q), dy = dFdy(q);
  if (fMark.x >= 0. && !inner && abs(q.x) < .5 && abs(q.y) < .5 && (kind == 3 || fFace != 2)) c = mix(c, fMark.yzw, textureGrad(signs, vec3(q.x + .5, .5 - q.y, fMark.x), dx, dy).r);
  float a = kind == 3 ? .8 : 1.; color = vec4(c * a, a);
}`;
const LAMP_VS = `${SCENE}
layout(location = 0) in vec3 side; layout(location = 2) in float face; layout(location = 3) in mat4 place; layout(location = 7) in vec4 size; layout(location = 8) in vec4 at; layout(location = 9) in vec4 act;
out vec3 vl, vq; flat out vec3 fn; flat out vec4 fSize, fAt, fAct;
void main() { vec3 l = side * .5; l.y += .5; vl = l; vq = at.xyz + l * size.xyz; int f = int(face); fn = vec3(f < 2, f == 2 || f == 3, f > 3); fSize = size; fAt = at; fAct = act; gl_Position = view * (place * vec4(vq, 1.)); }`;
const LAMP_FS = `${SCENE}
in vec3 vl, vq; flat in vec3 fn; flat in vec4 fSize, fAt, fAct; out vec4 color;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void main() {
  float kind = fSize.w, a = fAct.x, y = kind < 1.5 ? clamp(vq.y / max(fAt.w, .001), 0., 1.) : vl.y, h = 1. - abs(2. * y - 1.);
  vec3 c = mix(deep.rgb, hot.rgb, smoothstep(0., .8, h) * min(1., .25 + a * .75));
  if (kind > .5 && kind < 1.5) { vec2 g = (fn.y > .5 ? vq.xz : vec2(fn.x > .5 ? vq.z : vq.x, vq.y)) / .08, q = floor(g), f = abs(fract(g) - .5); c *= mix(.5, 1.35, hash(q + floor(fn.xy * 3.))) * (1. - smoothstep(.34, .48, max(f.x, f.y)) * .5); }
  color = vec4(c * a * deep.w, 1.);
}`;
const PAGE_VS = `#version 300 es
out vec2 uv; void main() { vec2 p = vec2(gl_VertexID == 1 ? 3. : -1., gl_VertexID == 2 ? 3. : -1.); uv = p * .5 + .5; gl_Position = vec4(p, 0., 1.); }`;
const PAGE = `#version 300 es
precision highp float; in vec2 uv; out vec4 color; uniform sampler2D from, glow; uniform vec4 part; uniform vec2 whole;
vec3 at(sampler2D t, vec2 p) { return texture(t, p).rgb; }
vec3 wide(vec2 uv) {
  vec2 d = 1. / vec2(textureSize(from, 0)); vec3 c = at(from, uv) * .125;
  for (float x = -1.; x < 2.; x += 2.) for (float y = -1.; y < 2.; y += 2.) c += at(from, uv + vec2(x, y) * d) * .125 + at(from, uv + vec2(x, y) * 2. * d) * .03125;
  for (float x = -2.; x < 3.; x += 4.) c += (at(from, uv + vec2(x, 0.) * d) + at(from, uv + vec2(0., x) * d)) * .0625; return c;
}
`;
const BRIGHT_FS = `${PAGE}void main() { vec3 c = wide(uv); color = vec4(min(c, vec3(8.)) * smoothstep(1.05, 1.30, dot(c, vec3(.299, .587, .114))), 1.); }`;
const SMALL_FS = `${PAGE}void main() { color = vec4(wide(uv), 1.); }`;
const LARGE_FS = `${PAGE}void main() {
  vec2 d = 1. / vec2(textureSize(from, 0)); vec3 c = at(from, uv) * 4.;
  for (float x = -1.; x < 2.; x += 2.) { c += (at(from, uv + vec2(x, 0.) * d) + at(from, uv + vec2(0., x) * d)) * 2.; for (float y = -1.; y < 2.; y += 2.) c += at(from, uv + vec2(x, y) * d); }
  color = vec4(c / 16. * part.x, 1.);
}`;
// Kub sahifa ustida turadi: nimani yopsa oʻsha, qancha nur qoʻshsa shuncha. Rasm chetiga borib nur soʻnadi.
const LAST_FS = `${PAGE}uniform vec4 room, ground, shine;
vec3 coded(vec3 c) { return mix(1.055 * pow(c, vec3(1. / 2.4)) - .055, c * 12.92, vec3(lessThanEqual(c, vec3(.0031308)))); }
vec3 linear(vec3 c) { return mix(pow((c + .055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThanEqual(c, vec3(.04045)))); }
vec3 neutral(vec3 c) {
  const float s = .76, w = .15; float x = min(c.r, min(c.g, c.b)), o = x < .08 ? x - 6.25 * x * x : .04; c -= o; float p = max(c.r, max(c.g, c.b)); if (p < s) return c;
  float d = 1. - s, q = 1. - d * d / (p + d - s); c *= q / p; return mix(c, vec3(q), 1. - 1. / (w * (p - q) + 1.));
}
vec3 finish(vec3 c) { return coded(clamp(neutral(c), 0., 1.)); }
void main() {
  vec2 e = smoothstep(vec2(0.), vec2(.16), min(uv, 1. - uv)); vec4 c = texture(from, uv); vec3 g = linear(ground.rgb), all = finish(c.rgb + g * (1. - c.a) + at(glow, uv) * (shine.x * e.x * e.y)), under = finish(g);
  vec3 more = all - under; float a = max(c.a, max(0., max(more.r, max(more.g, more.b)) / max(.02, 1. - max(under.r, max(under.g, under.b))))); a = min(1., a);
  color = vec4(clamp(all - under * (1. - a), 0., a), a);
}`;

// MARK: Chizgich

const NEAR = 64, MAP = 1024;
/** Qirrasi yumaloq quti: burchaklari hajmidan alohida, shuning uchun har qanday quti bir xil qirrali. */
function roundBox() {
  const corners = [], index = [], steps = [0, 1, 2, 3, 4].map(i => tan(i / 4 * PI / 4)), all = [...[...steps].reverse().map(s => [-1, -s]), ...steps.map(s => [1, s])];
  for (let face = 0; face < 6; face++) {
    const axis = face >> 1, sign = face % 2 ? -1 : 1, from = corners.length / 7, w = all.length;
    for (const a of all) for (const b of all) {
      const side = [0, 0, 0], n = [0, 0, 0];
      side[axis] = n[axis] = sign; [side[(axis + 1) % 3], n[(axis + 1) % 3]] = a; [side[(axis + 2) % 3], n[(axis + 2) % 3]] = b;
      corners.push(...side, ...v.norm(n), face);
    }
    for (let i = 0; i < w - 1; i++) for (let j = 0; j < w - 1; j++) { const p = from + i * w + j, quad = [p, p + w, p + 1, p + 1, p + w, p + w + 1]; index.push(...(sign > 0 ? quad : quad.reverse())); }
  }
  return [new Float32Array(corners), new Uint16Array(index)];
}
/** Kub atrofidagi toʻrtta katta yumshoq chiroq. Silliq qirra ularni aks ettiradi, xira yuzaga nuri bir marta hisoblab qoʻyiladi. */
function furnish() {
  const pane = (at, w, h, hex, k) => { const z = v.norm(v.mul(at, -1)), x = abs(z[1]) > 0.999 ? [0, 0, -1] : v.norm(v.cross([0, 1, 0], z)); return { at, x, y: v.cross(z, x), w, h, ink: v.mul(ink(hex), k) }; };
  const panes = [pane([4, 9, 3], 9, 6, 0xffffff, 5), pane([-9, 3, 4], 5, 9, 0xfff3e4, 3.4), pane([9, 1, -3], 4, 9, 0xb9d2ff, 2.6), pane([0, -8, 0], 14, 14, 0x7f9bd8, 0.8)];
  const sums = Array.from({ length: 9 }, () => [0, 0, 0]), count = 4000, ground = ink(0xa9bbdf);
  for (let i = 0; i < count; i++) {
    const y = 1 - 2 * (i + 0.5) / count, r = sqrt(1 - y * y), a = i * 2.39996, d = [cos(a) * r, y, sin(a) * r];
    let c = ground;
    for (const p of panes) { const f = v.dot(d, v.norm(p.at)); if (f <= 0) continue; const hit = v.mul(d, Math.hypot(...p.at) / f); if (abs(v.dot(hit, p.x)) < p.w / 2 && abs(v.dot(hit, p.y)) < p.h / 2) c = p.ink; }
    [0.282095, 0.488603 * d[1], 0.488603 * d[2], 0.488603 * d[0], 1.092548 * d[0] * d[1], 1.092548 * d[1] * d[2], 0.315392 * (3 * d[2] * d[2] - 1), 1.092548 * d[0] * d[2], 0.546274 * (d[0] * d[0] - d[1] * d[1])]
      .forEach((b, k) => { for (let j = 0; j < 3; j++) sums[k][j] += c[j] * b * 4 * PI / count; });
  }
  const shares = [0.282095, 0.325735, 0.325735, 0.325735, 0.273137, 0.273137, 0.078848, 0.273137, 0.136569];
  return { sky: sums.flatMap((s, i) => [...v.mul(s, shares[i]), 0]), lampAt: panes.flatMap(p => [...p.at, 0]), lampX: panes.flatMap(p => [...p.x, p.w / 2]), lampY: panes.flatMap(p => [...p.y, p.h / 2]), lampInk: panes.flatMap(p => [...p.ink, 1]) };
}
const SUN = v.norm([2.4, 10.5, 6.3]);
/** Quyosh koʻzi bilan koʻrish: kub turgan joydan, yoki uzun qator boʻylab. */
export const sunOver = middle => { const x = v.norm(v.cross([0, 1, 0], SUN)), y = v.cross(SUN, x), s = 1 / 2.3; return m4.mul(m4.rows([...v.mul(x, s), 0], [...v.mul(y, s), 0], [...v.mul(SUN, -2 / 7), 0], [0, 0, 0, 1]), m4.at(v.mul(middle, -1))); };
export const sunAlong = half => { const x = v.norm(v.sub(RIGHT, v.mul(SUN, v.dot(RIGHT, SUN)))), y = v.cross(SUN, x); return m4.rows([...v.mul(x, 1 / half), 0], [...v.mul(y, 1 / 2.2), 0], [...v.mul(SUN, -2 / 10), 0], [0, 0, 0, 1]); };

/** Kunduzi nur toʻq moviy, aks holda oqda yoʻqoladi. Kechasi deyarli oq va yogʻdu sochadi. */
const WEAR = {
  false: { rim: [...ink(0xeef2fb), 1], sunColor: [...ink(0xfff6ea), 0.54], sun: 2.1, free: ink(0xdbe5fb), deep: [0.02, 0.24, 1.7], hot: [1.1, 1.75, 2.7, 0], ground: [0.70, 0.77, 0.92, 1], shine: 0.27 },
  true: { rim: [...ink(0x3a4767), 1], sunColor: [...ink(0xfff6ea), 0.55], sun: 2.0, free: ink(0x8ea4d6), deep: [0.05, 0.3, 1.9], hot: [1.5, 2.3, 3.6, 1], ground: [0.09, 0.14, 0.27, 1], shine: 0.36 },
};
const BOX_SIZE = 37, LAMP_SIZE = 28;

export class Painter {
  constructor(isLight) {
    const canvas = this.canvas = document.createElement('canvas'), gl = this.gl = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, powerPreference: 'high-performance' });
    if (!gl || !(gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'))) throw new Error('WebGL2');
    this.sharp = gl.getExtension('EXT_texture_filter_anisotropic');
    const taps = isLight ? 1 : 2;
    this.solid = this.program(BOX_VS, BOX_FS(NEAR).replaceAll('TAPS', taps)); this.shadow = this.program(SHADE_VS, SHADE_FS); this.lamp = this.program(LAMP_VS, LAMP_FS);
    [this.bright, this.small, this.large, this.last] = [BRIGHT_FS, SMALL_FS, LARGE_FS, LAST_FS].map(f => this.program(PAGE_VS, f));
    const [corners, index] = roundBox();
    this.count = index.length;
    const mesh = gl.createBuffer(), order = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh); gl.bufferData(gl.ARRAY_BUFFER, corners, gl.STATIC_DRAW);
    const array = sizes => {
      const a = gl.createVertexArray(), b = gl.createBuffer(), all = sizes.reduce((n, s) => n + s, 0);
      gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, mesh);
      [[0, 3, 0], [1, 3, 12], [2, 1, 24]].forEach(([at, n, from]) => { gl.enableVertexAttribArray(at); gl.vertexAttribPointer(at, n, gl.FLOAT, false, 28, from); });
      gl.bindBuffer(gl.ARRAY_BUFFER, b); let from = 0;
      sizes.forEach((n, i) => { gl.enableVertexAttribArray(3 + i); gl.vertexAttribPointer(3 + i, n, gl.FLOAT, false, all * 4, from); gl.vertexAttribDivisor(3 + i, 1); from += n * 4; });
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, order);
      return { a, b };
    };
    this.boxes = array([4, 4, 4, 4, 4, 4, 4, 4, 4, 1]); this.lamps = array([4, 4, 4, 4, 4, 4, 4]);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, index, gl.STATIC_DRAW);
    this.empty = gl.createVertexArray(); gl.bindVertexArray(null);
    this.map = this.shade(); this.signs = this.engrave(); this.sizes = new Map();
    const fixed = furnish();
    for (const p of [this.solid]) { gl.useProgram(p.id); for (const [k, a] of Object.entries(fixed)) gl.uniform4fv(p.at(`${k}[0]`), a); gl.uniform1i(p.at('map'), 0); gl.uniform1i(p.at('signs'), 1); }
    for (const p of [this.bright, this.small, this.large, this.last]) { gl.useProgram(p.id); gl.uniform1i(p.at('from'), 0); gl.uniform1i(p.at('glow'), 1); }
  }
  program(vs, fs) {
    const gl = this.gl, id = gl.createProgram(), cache = new Map();
    for (const [type, source] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) { const s = gl.createShader(type); gl.shaderSource(s, source); gl.compileShader(s); gl.attachShader(id, s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s)); }
    gl.linkProgram(id);
    if (!gl.getProgramParameter(id, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(id));
    return { id, at: name => { if (!cache.has(name)) cache.set(name, gl.getUniformLocation(id, name)); return cache.get(name); } };
  }
  shade() {
    const gl = this.gl, t = gl.createTexture(), f = gl.createFramebuffer();
    gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, MAP, MAP);
    for (const [k, x] of [[gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL], [gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, x);
    gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, t, 0); gl.drawBuffers([gl.NONE]);
    return { t, f };
  }
  engrave() {
    const gl = this.gl, t = gl.createTexture(), side = 256, c = Object.assign(document.createElement('canvas'), { width: side, height: side }).getContext('2d', { willReadFrequently: true });
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, t); gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 9, gl.R8, side, side, SIGN.length); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    SIGN.forEach((name, i) => {
      c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = '#000'; c.fillRect(0, 0, side, side); c.setTransform(9.5, 0, 0, 9.5, 14, 14);
      c.strokeStyle = '#fff'; c.lineWidth = name === 'flake' ? 1.9 : 1.5; c.lineCap = c.lineJoin = 'round'; c.stroke(new Path2D(SIGNS[name]));
      const all = c.getImageData(0, 0, side, side).data, one = new Uint8Array(side * side); for (let p = 0; p < one.length; p++) one[p] = all[p * 4];
      gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, 0, 0, i, side, side, 1, gl.RED, gl.UNSIGNED_BYTE, one);
    });
    gl.generateMipmap(gl.TEXTURE_2D_ARRAY);
    for (const [k, x] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D_ARRAY, k, x);
    if (this.sharp) gl.texParameteri(gl.TEXTURE_2D_ARRAY, this.sharp.TEXTURE_MAX_ANISOTROPY_EXT, 8);
    return t;
  }
  /** Bitta oʻlchamdagi rasm uchun joylar. Koʻpi bilan uchtasi saqlanadi. */
  room(w, h) {
    const key = `${w}x${h}`, gl = this.gl, had = this.sizes.get(key);
    if (had) { this.sizes.delete(key); this.sizes.set(key, had); return had; }
    const picture = (w, h) => {
      const t = gl.createTexture(), f = gl.createFramebuffer();
      gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA16F, w, h);
      for (const [k, x] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, x);
      gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0);
      return { t, f, w, h };
    };
    const color = gl.createRenderbuffer(), depth = gl.createRenderbuffer(), many = gl.createFramebuffer(), samples = min(4, gl.getParameter(gl.MAX_SAMPLES));
    gl.bindRenderbuffer(gl.RENDERBUFFER, color); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.RGBA16F, w, h);
    gl.bindRenderbuffer(gl.RENDERBUFFER, depth); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.DEPTH_COMPONENT24, w, h);
    gl.bindFramebuffer(gl.FRAMEBUFFER, many); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, color); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth);
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('framebuffer');
    const out = { many, color, depth, whole: picture(w, h), glow: [1, 2, 3, 4, 5].map(i => picture(max(1, w >> i), max(1, h >> i))) };
    this.sizes.set(key, out);
    if (this.sizes.size > 3) { const [old, r] = this.sizes.entries().next().value; this.sizes.delete(old); for (const p of [r.whole, ...r.glow]) { gl.deleteTexture(p.t); gl.deleteFramebuffer(p.f); } gl.deleteRenderbuffer(r.color); gl.deleteRenderbuffer(r.depth); gl.deleteFramebuffer(r.many); }
    return out;
  }
  /** `scene`: view, eye, sunView, toRoot, toInside, full, breath. `things`: boxes, clear, lamps, near. */
  draw(target, w, h, scene, things, dark) {
    const gl = this.gl, wear = WEAR[dark], r = this.room(w, h), canvas = this.canvas;
    if (canvas.width < w || canvas.height < h) { canvas.width = max(canvas.width, w); canvas.height = max(canvas.height, h); }
    const all = [...things.boxes, ...things.clear], data = new Float32Array(all.length * BOX_SIZE), lamps = new Float32Array(things.lamps.length * LAMP_SIZE), near = new Float32Array(NEAR * 8);
    all.forEach((b, i) => { const at = i * BOX_SIZE; data.set(b.place, at); data.set(b.half, at + 16); data.set(b.ink, at + 20); data.set(b.more ?? [0, 0, 0, 0], at + 24); data.set(b.mark ?? [-1, 0, 0, 0], at + 28); data.set(b.cut ?? [0.4, 0.13, 0, 0], at + 32); data[at + 36] = b.own ? 1 : 0; });
    things.lamps.forEach((l, i) => { const at = i * LAMP_SIZE; lamps.set(l.place, at); lamps.set(l.size, at + 16); lamps.set(l.at, at + 20); lamps[at + 24] = l.act; });
    things.near.slice(0, NEAR).forEach((n, i) => { near.set(n.at, i * 8); near.set(n.half, i * 8 + 4); });
    gl.bindBuffer(gl.ARRAY_BUFFER, this.boxes.b); gl.bufferData(gl.ARRAY_BUFFER, data, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.lamps.b); gl.bufferData(gl.ARRAY_BUFFER, lamps, gl.DYNAMIC_DRAW);
    const own = b => { gl.bindBuffer(gl.ARRAY_BUFFER, this.boxes.b); [4, 4, 4, 4, 4, 4, 4, 4, 4, 1].reduce((from, n, i) => { gl.vertexAttribPointer(3 + i, n, gl.FLOAT, false, BOX_SIZE * 4, from + b * BOX_SIZE * 4); return from + n * 4; }, 0); };
    const box = n => gl.drawElementsInstanced(gl.TRIANGLES, this.count, gl.UNSIGNED_SHORT, 0, n);

    gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LESS); gl.depthMask(true); gl.disable(gl.BLEND); gl.disable(gl.SCISSOR_TEST); gl.enable(gl.CULL_FACE); gl.cullFace(gl.BACK);
    gl.bindVertexArray(this.boxes.a); own(0);
    // Soya
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.map.f); gl.viewport(0, 0, MAP, MAP); gl.clear(gl.DEPTH_BUFFER_BIT); gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(1.5, 1); gl.disable(gl.CULL_FACE);
    gl.useProgram(this.shadow.id); gl.uniformMatrix4fv(this.shadow.at('sunView'), false, scene.sunView); box(things.boxes.length);
    gl.disable(gl.POLYGON_OFFSET_FILL); gl.enable(gl.CULL_FACE);
    // Kub
    gl.bindFramebuffer(gl.FRAMEBUFFER, r.many); gl.viewport(0, 0, w, h); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    const pulse = 1 + 0.024 * (scene.breath ?? 0), p = this.solid;
    gl.useProgram(p.id);
    for (const k of ['view', 'sunView', 'toRoot', 'toInside']) gl.uniformMatrix4fv(p.at(k), false, scene[k]);
    gl.uniform4fv(p.at('eye'), [...scene.eye, 1]); gl.uniform4fv(p.at('sun'), [...SUN, wear.sun]); gl.uniform4fv(p.at('sunColor'), wear.sunColor); gl.uniform4fv(p.at('rim'), wear.rim); gl.uniform4fv(p.at('paint'), [...wear.free, scene.full ?? 0.5]); gl.uniform4fv(p.at('near[0]'), near);
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.signs); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.map.t);
    box(things.boxes.length);
    if (things.lamps.length) {
      const l = this.lamp; gl.useProgram(l.id); gl.uniformMatrix4fv(l.at('view'), false, scene.view); gl.uniform4fv(l.at('deep'), [...wear.deep, pulse]); gl.uniform4fv(l.at('hot'), wear.hot);
      gl.bindVertexArray(this.lamps.a); box(things.lamps.length);
    }
    if (things.clear.length) {
      gl.useProgram(p.id); gl.bindVertexArray(this.boxes.a); own(things.boxes.length); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
      box(things.clear.length); gl.depthMask(true); gl.disable(gl.BLEND);
    }
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, r.many); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, r.whole.f); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST);
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, r.many); gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.COLOR_ATTACHMENT0, gl.DEPTH_ATTACHMENT]);
    // Yogʻdu: nur yonida tor, xonaga keng va yupqa.
    gl.disable(gl.DEPTH_TEST); gl.disable(gl.CULL_FACE); gl.bindVertexArray(this.empty);
    const pass = (prog, from, to, k) => { gl.useProgram(prog.id); gl.bindFramebuffer(gl.FRAMEBUFFER, to.f); gl.viewport(0, 0, to.w, to.h); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, from.t); if (k) gl.uniform4f(prog.at('part'), k, 0, 0, 0); gl.drawArrays(gl.TRIANGLES, 0, 3); };
    pass(this.bright, r.whole, r.glow[0]);
    for (let i = 1; i < 5; i++) pass(this.small, r.glow[i - 1], r.glow[i]);
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE);
    [1, 0.5, 0.5, 0.7].forEach((_, n, shares) => { const i = 4 - n; pass(this.large, r.glow[i], r.glow[i - 1], shares[i - 1]); });
    gl.disable(gl.BLEND);
    gl.useProgram(this.last.id); gl.uniform4fv(this.last.at('ground'), wear.ground); gl.uniform4f(this.last.at('shine'), wear.shine * pulse, 0, 0, 0);
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, r.glow[0].t); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, r.whole.t);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, w, h); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.bindVertexArray(null);
    // GL da nol pastda: rasm katta boʻlsa, kerakli qismi uning pastki chap burchagida turadi.
    const c = target.getContext('2d');
    if (target.width !== w || target.height !== h) { target.width = w; target.height = h; } else c.clearRect(0, 0, w, h);
    c.drawImage(canvas, 0, canvas.height - h, w, h, 0, 0, w, h);
  }
}

// MARK: Qayerdan qaraladi

const LENS = 12 * PI / 180;
export class Camera {
  /** `tall`: rasm balandligiga necha birlik sigʻadi. Kubning oʻzi yopiq turganda 2. */
  constructor(w, h, tall = 4.7) {
    Object.assign(this, { w, h });
    const far = tall / 2 / tan(LENS), at = v.mul(SIGHT, far), n = max(1, far - 5), f = far + 5, k = 1 / tan(LENS);
    const look = m4.rows([...RIGHT, -v.dot(RIGHT, at)], [...UP, -v.dot(UP, at)], [...SIGHT, -v.dot(SIGHT, at)], [0, 0, 0, 1]);
    const lens = m4.rows([k * h / w, 0, 0, 0], [0, k, 0, 0], [0, 0, (f + n) / (n - f), 2 * f * n / (n - f)], [0, 0, -1, 0]);
    this.view = m4.mul(lens, look); this.eye = at; this.tall = tall;
  }
  point(p) { const c = m4.point(this.view, p); return [(c[0] / c[3] * 0.5 + 0.5) * this.w, (0.5 - c[1] / c[3] * 0.5) * this.h]; }
  ray(x, y) { const t = tan(LENS), a = (x / this.w * 2 - 1) * t * this.w / this.h, b = (1 - y / this.h * 2) * t; return v.norm(v.add(v.add(v.mul(RIGHT, a), v.mul(UP, b)), v.mul(SIGHT, -1))); }
}
/** Kunlar qatori uzoqdan qaraladi: hamma ustunni koʻz bilan solishtirsa boʻladi. */
export const flatView = (w, h, unit) => m4.rows([...v.mul(RIGHT, 2 * unit / w), 0], [...v.mul(UP, 2 * unit / h), 0], [...v.mul(SIGHT, -1 / 12), 0], [0, 0, 0, 1]);
export const flatPlace = (x, y, w, h, unit) => v.add(v.mul(RIGHT, (x - w / 2) / unit), v.mul(UP, (h / 2 - y) / unit));
export const clamp = (x, a = 0, b = 1) => min(b, max(a, x));
export { round, exp };
