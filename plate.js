// Ilovadagi laganning oʻzi: Sources/Chinni/PlateShader.swift ning WebGL2 dagi nusxasi.
// Hamma lagan bitta GL kontekstda chiziladi va oʻz <canvas> iga koʻchiriladi, shunda sahifa siljiganda titramaydi.

import { RISHTON, OWN, ownStyle, paintNaqsh } from './naqsh.js';
import { growFrost, FROST_SIDE } from './frost.js';

export const STYLES = {
  home:      ownStyle(RISHTON),
  worktrees: { motif: 1, glaze: [0.020, 0.400, 0.440], accent: [0.080, 0.190, 0.500] },
  junk:      { motif: 2, glaze: [0.560, 0.290, 0.070], accent: [0.100, 0.400, 0.380] },
  large:     { motif: 3, glaze: [0.330, 0.110, 0.270], accent: [0.780, 0.480, 0.140] },
  apps:      { motif: 4, glaze: [0.110, 0.360, 0.230], accent: [0.120, 0.250, 0.560] },
  search:    { motif: 5, glaze: [0.215, 0.125, 0.115], accent: [0.640, 0.170, 0.090] },
  developer: { motif: 6, glaze: [0.225, 0.170, 0.470], accent: [0.760, 0.380, 0.150] },
  copies:    { motif: 7, glaze: [0.500, 0.120, 0.170], accent: [0.130, 0.330, 0.420] },
  map:       { motif: 8, glaze: [0.030, 0.300, 0.480], accent: [0.780, 0.500, 0.120] },
  assistant: { motif: 9, glaze: [0.265, 0.315, 0.085], accent: [0.105, 0.215, 0.560] },
  history:   { motif: 11, glaze: [0.560, 0.095, 0.330], accent: [0.830, 0.540, 0.130] },
  freezer:   { motif: 12, glaze: [0.165, 0.330, 0.480], accent: [0.660, 0.130, 0.170] },
};
/** Uslub nomi yoki oʻzi: har Macʼning lagani roʻyxatda yoʻq. */
const styleOf = s => typeof s === 'string' ? STYLES[s] : s;

/** Canvas laganning oʻzidan shuncha marta katta: soya va uchgan changga joy. CSS dagi --spread bilan bir xil. */
const SPREAD = 1.5;
const DUSTY = 0.6;
const FREE_GRAINS = 420;
/** Gullash toʻlqini eng uzoq ochiladigan guldan shuncha oʻtib ketadi. */
const LONGEST = 0.33;

const COMMON = `#version 300 es
precision highp float;
precision highp int;
#define PI 3.14159265359
#define saturate(x) clamp(x, 0.0, 1.0)
uniform vec2 uSize;      // piksel
uniform vec2 uTilt;
uniform float uRadius;   // piksel
uniform float uScale;    // 1 CSS px = necha piksel
uniform float uTime, uDust, uSweep, uScan, uSpin, uFlip, uGleam, uDark, uWiped;
uniform int uMotif;
uniform vec3 uGlaze, uAccent;
float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
`;

const PLATE_VS = `#version 300 es
void main() {
  vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}`;

const PLATE_FS = COMMON + `
precision highp sampler2D;
uniform sampler2D uMask, uPainting;
uniform vec3 uBody;
#ifdef OWN
uniform sampler2D uBase, uLeaves, uFlowers, uLeafBirth, uFlowerBirth;
uniform vec3 uFlower;
uniform vec2 uWind, uFocus, uGrown;
uniform float uFront, uBreeze, uHush, uLobes, uPainted, uDetail;
// birth: oʻsish shu yerga qachon yetadi va shu barg yoki gul qachon boshlanadi.
float hasGrown(vec2 birth) {
  return max(step(birth.y, uGrown.x), step(birth.y, uGrown.y) * smoothstep(birth.x - 0.028, birth.x + 0.028, uFront));
}
// Zarhal tepadan ikki yonga yuguradi, boʻlaklari navbat bilan.
float goldBegins(float r, float side) {
  return r < 0.10 ? 0.80 : r < 0.42 ? 0.87 : r < 0.60 ? 0.90 : r < 0.72 ? 0.93 : r > 0.945 ? 0.965 : r < 0.90 ? 0.73 + 0.09 * side : 0.83 + 0.06 * side;
}
#endif
#ifdef FROST
uniform sampler2D uIce;
uniform float uFrost, uDetail;
#endif
uniform float uHeart;    // xarita oʻrtasidagi yulduz, yozuv chiqsa yoʻqoladi
out vec4 outColor;

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
             mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) { v += a * noise(p); p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.3; a *= 0.5; }
  return v;
}
float wedge(float a, float n) { float s = 2.0 * PI / n; return a - s * round(a / s); }
float ink(float d, float aa) { return smoothstep(aa, -aa, d); }
float ringLine(float r, float at, float w, float aa) { return ink(abs(r - at) - w, aa); }
float leaf(float r, float a, float n, float rc, float len, float wid) {
  float y = r * wedge(a, n), x = (r - rc) / len;
  return abs(y) - wid * (1.0 - x * x) * (1.0 + 0.45 * clamp(x, -1.0, 1.0));
}

// Ikki nuqta orasidagi chiziqqacha masofa.
float stroke(vec2 p, vec2 a, vec2 b, float w) { vec2 d = b - a; return length(p - a - d * saturate(dot(p - a, d) / dot(d, d))) - w; }
// Qor uchqunining bir novdasi x boʻylab, y allaqachon buklangan.
float crystal(vec2 p, float len, float w) {
  float d = stroke(p, vec2(0.0), vec2(len, 0.0), w);
  for (int i = 0; i < 4; i++) {
    float at = len * (0.30 + 0.18 * float(i)), twig = len * (i == 0 ? 0.17 : i == 1 ? 0.27 : i == 2 ? 0.20 : 0.11);
    d = min(d, stroke(p, vec2(at, 0.0), vec2(at, 0.0) + twig * vec2(0.5, 0.866), w * 0.82));
  }
  return d;
}

vec2 ornament(float r, float a, int motif, float aa) {
  float n = motif == 0 ? 8.0 : motif == 1 ? 12.0 : motif == 2 ? 10.0 : motif == 3 ? 9.0 : motif == 4 ? 16.0 : motif == 6 ? 11.0 : motif == 7 ? 14.0 : motif == 8 ? 6.0 : motif == 9 ? 10.0 : motif == 11 ? 15.0 : 7.0;
  float main_ = 0.0, second = 0.0;
#ifdef FROST
  // Muzlatgich: oʻrtada qor uchquni, chetda qor bosgan archalar.
  float w6 = wedge(a, 6.0);
  vec2 q = r * vec2(cos(w6), abs(sin(w6)));
  main_ = max(main_, ink(crystal(q, 0.430, 0.0062), aa));
  main_ = max(main_, ink(abs(r * cos(wedge(a + PI / 6.0, 6.0)) - 0.088) - 0.0034, aa));
  float w12 = wedge(a + PI / 6.0, 6.0);
  vec2 b = r * vec2(cos(w12), abs(sin(w12)));
  main_ = max(main_, ink(stroke(b, vec2(0.270, 0.0), vec2(0.405, 0.0), 0.0026), aa));
  main_ = max(main_, ink(stroke(b, vec2(0.330, 0.0), vec2(0.372, 0.030), 0.0022), aa));
  second = max(second, ink(length(b - vec2(0.418, 0.0)) - 0.0150, aa));
  second = max(second, ink(length(b - vec2(0.384, 0.036)) - 0.0130, aa));
  main_ = max(main_, ringLine(r, 0.487, 0.0060, aa));
  main_ = max(main_, ringLine(r, 0.503, 0.0018, aa));
  main_ = max(main_, ringLine(r, 0.700, 0.0018, aa));
  main_ = max(main_, ringLine(r, 0.715, 0.0055, aa));
  float w24 = wedge(a, 24.0);
  vec2 f = vec2(r - 0.602, r * w24);
  float fr = length(f), fw = wedge(atan(f.y, f.x), 6.0);
  bool isBig = mod(round(a / (2.0 * PI / 24.0)) + 24.0, 2.0) < 0.5;
  if (isBig) main_ = max(main_, ink(crystal(fr * vec2(cos(fw), abs(sin(fw))), 0.052, 0.0024), aa * 1.2));
  else second = max(second, ink(fr - 0.0085, aa));
  main_ = max(main_, ringLine(r, 0.950, 0.0022, aa));
  main_ = max(main_, smoothstep(0.968 - aa, 0.968 + aa, r));
  vec2 t = vec2(r - 0.752, abs(r * wedge(a, 18.0)));
  main_ = max(main_, ink(stroke(t, vec2(0.0), vec2(0.172, 0.0), 0.0030), aa));
  for (int i = 0; i < 5; i++) {
    float at = 0.040 + 0.028 * float(i), wide = 0.062 - 0.0105 * float(i);
    main_ = max(main_, ink(stroke(t, vec2(at, 0.0), vec2(at - wide * 0.42, wide), 0.0046 - 0.0004 * float(i)), aa));
  }
  float gap = r * wedge(a + PI / 18.0, 18.0);
  second = max(second, ink(length(vec2(r - 0.898, gap)) - 0.0120, aa));
  main_ = max(main_, ink(stroke(vec2(r, gap), vec2(0.850, 0.0), vec2(0.884, 0.0), 0.0020), aa));
  second = max(second, ink(length(vec2(r - 0.842, gap)) - 0.0062, aa));
  return vec2(main_, second);
#endif
  if (r < 0.48) {
    vec2 p = r * vec2(cos(a), sin(a));
    float skip = motif == 0 || motif == 8 ? 2.0 : motif == 4 || motif == 7 || motif == 11 ? 5.0 : motif == 1 || motif == 6 || motif == 9 ? 4.0 : 3.0;
    float c = 0.476 * cos(PI * skip / n), strands = 1e3;
    for (float j = 0.0; j < n; j++) {
      float b = 2.0 * PI * j / n + PI * skip / n;
      strands = min(strands, abs(dot(p, vec2(cos(b), sin(b))) - c));
    }
    main_ = max(main_, ink(strands - 0.0034, aa));
  }
  float inner = max(leaf(r, a, n, 0.108, 0.095, min(0.029, 0.255 / n)), -(r - 0.02));
  main_ = max(main_, ink(inner, aa));
  second = max(second, ink(leaf(r, a + PI / n, n, 0.178, 0.040, min(0.012, 0.13 / n)), aa));
  second = max(second, ink(r - 0.017, aa));
  main_ = max(main_, ink(leaf(r, a + PI / n, n, 0.432, 0.030, 0.015), aa));

  main_ = max(main_, ringLine(r, 0.487, 0.0060, aa));
  main_ = max(main_, ringLine(r, 0.503, 0.0018, aa));
  main_ = max(main_, ringLine(r, 0.700, 0.0018, aa));
  main_ = max(main_, ringLine(r, 0.715, 0.0055, aa));

  float m = n * 1.5;
  if (fract(m) > 0.1) m = n * 2.0;
  float vine = 0.602 + 0.036 * sin(m * a);
  main_ = max(main_, ink(abs(r - vine) - 0.0030, aa * 1.2));
  float side = 0.584;
  main_ = max(main_, ink(leaf(r, a - PI / (2.0 * m) * 3.0, m, side + 0.030, 0.034, 0.013), aa));
  second = max(second, ink(leaf(r, a - PI / (2.0 * m), m, side + 0.008, 0.030, 0.012), aa));

  main_ = max(main_, ringLine(r, 0.950, 0.0022, aa));
  main_ = max(main_, smoothstep(0.968 - aa, 0.968 + aa, r));
  if (motif == 5) {
    const float stems[14] = float[14](1.0, 0.0, 0.36, 0.36, 0.0, 1.0, 0.92, 0.0, 0.55, 0.0, 0.36, 1.0, 0.0, 0.0);
    const float loops[14] = float[14](0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0);
    float t = fract(a / (2.0 * PI) + 1.0) * 56.0, slot = floor(t), x = (t - slot - 0.5) * r * 2.0 * PI / 56.0;
    int k = int(slot) % 14;
    main_ = max(main_, ink(abs(r - 0.772) - 0.0085, aa));
    if (stems[k] > 0.0) {
      float up = (r - 0.772) / 0.150;
      float width = 0.0075 + 0.0105 * smoothstep(0.35, 1.0, up);
      main_ = max(main_, ink(max(abs(x) - width, max(0.772 - r, r - (0.772 + 0.150 * stems[k] + x * 0.9))), aa));
    }
    if (loops[k] > 0.0) main_ = max(main_, ink(abs(length(vec2(r - 0.806, x)) - 0.0250) - 0.0080, aa));
    if (stems[k] == 0.0 && loops[k] == 0.0) second = max(second, ink(length(vec2(r - 0.880, x)) - 0.0125, aa));
    return vec2(main_, second);
  }

  if (motif == 9) {
    // AI yordamchi: juft qalampir barglar, biri soʻraydi, biri javob beradi.
    float pairs = 12.0, s = 2.0 * PI / pairs, w = wedge(a, pairs);
    vec2 p = vec2(r * (abs(w) - s * 0.25), r - 0.836);
    float turnabout = fract(round(a / s) * 0.5 + 0.25) < 0.5 ? 1.0 : -1.0;
    p.y *= turnabout;
    float t = clamp(p.y / 0.088, -1.0, 1.0);
    float bend = -0.034 * t * t * sign(t) - 0.010 * t;
    float width = 0.040 * sqrt(max(0.0, 1.0 - t * t)) * (1.0 - 0.42 * t);
    float d = max(abs(p.x - bend) - width, abs(p.y) - 0.088);
    main_ = max(main_, ink(abs(d) - 0.0034, aa));
    main_ = max(main_, ink(max(d + 0.0145, -(abs(p.x - bend) - 0.0024)), aa));
    second = max(second, ink(length(vec2(r * w, r - 0.836 - 0.058 * turnabout)) - 0.0105, aa));
    second = max(second, ink(length(vec2(r * w, r - 0.836 + 0.004 * turnabout)) - 0.0062, aa));
    float gap = r * (s * 0.5 - abs(w)), up = (r - 0.836) / 0.082;
    main_ = max(main_, ink(abs(gap) - 0.0110 * (1.0 - up * up), aa) * step(abs(r - 0.836), 0.082));
    second = max(second, ink(length(vec2(gap, r - 0.836 + 0.100 * turnabout)) - 0.0075, aa));
    return vec2(main_, second);
  }
  if (motif == 11) {
    // Disk tarixi: oʻttiz kunga oʻttiz sarv, boʻyi har xil.
    float days = 30.0, s = 2.0 * PI / days, w = wedge(a, days);
    float k = mod(round(a / s) + 60.0, days);
    float tall = 0.052 + 0.082 * fract(sin(k * 12.9898 + 4.1) * 4375.8545);
    float up = (r - 0.752) / tall, body = sqrt(max(0.0, 1.0 - up)) * (0.80 + 0.34 * up) * 0.034;
    float d = max(abs(r * w) - body, max(0.752 - r, up - 1.0));
    if (mod(k, 5.0) == 2.0) main_ = max(main_, ink(abs(d + 0.004) - 0.0032, aa)); else main_ = max(main_, ink(d, aa));
    second = max(second, ink(leaf(r, a, days, 0.752 + tall + 0.016, 0.010, 0.0055), aa) * step(0.0, 0.146 - tall));
    float hem = abs(wedge(a, days * 2.0)) * r;
    main_ = max(main_, ink(abs(r - 0.738 - 0.35 * hem) - 0.0024, aa));
    second = max(second, ink(length(vec2(r - 0.932, r * wedge(a + s * 0.5, days))) - 0.0060, aa));
    return vec2(main_, second);
  }

  float rn = n >= 12.0 ? n : n * 2.0;
  float almond = leaf(r, a, rn, 0.835, 0.092, 0.050);
  main_ = max(main_, ink(abs(almond) - 0.0034, aa));
  float heart = leaf(r, a, rn, 0.822, 0.060, 0.028);
  float midrib = abs(r * wedge(a, rn)) - 0.0022;
  main_ = max(main_, ink(max(heart, -midrib), aa));
  second = max(second, ink(leaf(r, a, rn, 0.904, 0.013, 0.008), aa));
  float between = wedge(a + PI / rn, rn);
  main_ = max(main_, ink(leaf(r, a + PI / rn, rn, 0.893, 0.034, 0.018), aa));
  second = max(second, ink(length(vec2(r - 0.775, r * between)) - 0.0085, aa));
  return vec2(main_, second);
}

float turn(vec2 q) { return fract(atan(q.x, q.y) / (2.0 * PI) + 1.0); }

void main() {
  vec2 q = (gl_FragCoord.xy - 0.5 * uSize) / uRadius;
  float cosf_ = cos(uFlip), sinf_ = sin(uFlip);
  float squeeze = max(abs(cosf_), 0.015);

  // Soya. Fon CSS da, shuning uchun qorongʻilik alfa bilan beriladi.
  vec2 sh = (q - vec2(0.03, -0.16)) / vec2(mix(0.35, 1.0, squeeze), 1.0);
  float sd = max(0.0, length(sh) - 0.72);
  float shadow = exp(-sd * sd * 16.0) * mix(0.30, 0.62, uDark);
  vec4 color = vec4(shadow * mix(vec3(0.0, 0.14, 0.31), vec3(0.0), uDark), shadow * mix(0.95, 1.0, uDark));

  vec2 s = q;
  s.x /= squeeze;
  s *= 1.0 + 0.10 * dot(q, uTilt);
  s /= max(0.6, cos(length(uTilt) * 0.8));
  float ang = atan(s.y, s.x);
#ifdef OWN
  float lobes = 1.0 - (uLobes < 1.0 ? 0.0 : 0.010 * 32.0 / max(uLobes, 24.0)) * (0.5 - 0.5 * cos((ang + uSpin) * uLobes));
#else
  float lobes = 1.0 - 0.010 * (0.5 - 0.5 * cos((ang + uSpin) * 32.0));
#endif
  float r = length(s) / mix(1.0, lobes, smoothstep(0.80, 0.99, length(s)));
  float aa = 1.1 / uRadius / max(squeeze, 0.12);

  if (r < 1.0 + 2.0 * aa) {
    float a = ang + uSpin;
    // Xarita yassiroq va kamroq yaltiraydi: boʻlaklar va yozuvlar bir tekis oʻqilsin.
    float calm = uMotif == 8 ? mix(0.34, 1.0, uHeart) : 1.0;
    float slope = 0.13 * r
      + 0.62 * calm * smoothstep(0.49, 0.58, r) * (1.0 - smoothstep(0.64, 0.73, r))
      + 0.10 * smoothstep(0.70, 0.80, r)
      - 1.35 * smoothstep(0.962, 1.0, r);
    vec2 dir = s / max(length(s), 1e-4);
    vec2 hand = vec2(noise(s * 5.0 + 3.0), noise(s * 5.0 + 19.0)) - 0.5;
    vec3 N = normalize(vec3(-dir * slope + hand * 0.045 + uTilt * 0.9 + vec2(sinf_ * 0.9, 0.0), 1.0));

    vec2 local = r * vec2(cos(a), sin(a));
#ifdef OWN
    vec2 o = vec2(0.0);
#else
    vec2 o = uMotif != 8 ? ornament(r, a, uMotif, aa)
      : r < 0.288 ? ornament(r / 0.60, a, uMotif, aa / 0.60) * uHeart
      : vec2(max(ringLine(r, 0.302, 0.0016, aa), max(ringLine(r, 0.950, 0.0022, aa), smoothstep(0.968 - aa, 0.968 + aa, r))), 0.0);
#endif
    float wash = 0.80 + 0.34 * fbm(local * 7.0) - 0.10 * noise(local * 60.0);
    vec3 body = uBody * (0.985 + 0.03 * noise(local * 9.0));
    vec3 paint = mix(uGlaze * 1.35 + 0.05, uGlaze * 0.62, saturate(wash));
    vec3 albedo = mix(body, paint, o.x * 0.96);
    albedo = mix(albedo, uAccent * (0.85 + 0.25 * wash), o.y * 0.94);
    float gold = 0.0;
#ifdef OWN
    vec2 at = vec2(local.x, -local.y) * 0.5 + 0.5;
    vec3 inks = textureLod(uBase, at, uDetail).rgb;
    gold = textureLod(uLeafBirth, at, uDetail).b;
    // Oʻsgan qismi qoʻl tekkan joyda biroz qimirlaydi.
    float near = exp(-dot(s - uWind, s - uWind) * 5.5) * uBreeze;
    vec2 stir = vec2(noise(local * 7.0 + uTime * 2.2), noise(local * 7.0 + 31.0 - uTime * 1.9)) - 0.5;
    at += stir * near * 0.017;
    vec3 leaves = textureLod(uLeaves, at, uDetail).rgb, flowers = textureLod(uFlowers, at, uDetail).rgb, first = textureLod(uLeafBirth, at, uDetail).rgb, then = textureLod(uFlowerBirth, at, uDetail).rgb;
    inks = mix(inks, vec3(leaves.xy, 0.0), leaves.z * hasGrown(first.xy));
    inks = mix(inks, flowers, then.z * hasGrown(then.xy));
    float sides = abs(atan(local.x, local.y)) / PI, begins = goldBegins(r, sides);
    gold *= hasGrown(vec2(begins + 0.22 * sides, begins));
    inks *= 1.0 - gold;
    // Faqat soʻz yurayotgan halqa toʻliq rangida qoladi.
    float inside = smoothstep(uFocus.x - 0.012, uFocus.x + 0.004, r) * (1.0 - smoothstep(uFocus.y - 0.004, uFocus.y + 0.012, r));
    float loud = (1.0 - 0.80 * uHush * (1.0 - inside)) * uPainted;
    inks *= loud; gold *= loud;
    // Boʻyoq har chiziqning chetida quyuqroq.
    vec3 pool = 1.0 - 0.55 * inks * (1.0 - inks);
    albedo = mix(body, paint, inks.x * 0.96);
    albedo = mix(albedo, uAccent * (0.80 + 0.32 * wash), inks.y * 0.95);
    albedo = mix(albedo, uFlower * (0.82 + 0.26 * wash), inks.z * 0.95);
    albedo *= min(pool.x, min(pool.y, pool.z));
    albedo = mix(albedo, paint, smoothstep(0.968 - aa, 0.968 + aa, r) * 0.96 * (0.4 + 0.6 * loud));
#endif
    if (uMotif == 8) {
      vec4 tile = texture(uPainting, length(s) * vec2(cos(ang), sin(ang)) * 0.5 + 0.5);
      albedo = mix(albedo, tile.rgb / max(tile.a, 0.001) * mix(1.12, 0.86, saturate(wash)), tile.a * 0.97);
    }
    albedo = mix(albedo, albedo * mix(vec3(1.0), uGlaze, 0.22), smoothstep(0.48, 0.60, r) * (1.0 - smoothstep(0.62, 0.72, r)) * 0.55);

    float drift = uTime * 0.25;
    vec3 L = normalize(vec3(-0.52 + 0.08 * sin(drift), 0.70 + 0.05 * cos(drift * 0.8), 0.78));
    float diffuse = saturate(dot(N, L));
    float occlusion = 1.0 - 0.20 * calm * smoothstep(0.44, 0.53, r) * (1.0 - smoothstep(0.55, 0.70, r));
    vec3 lit = albedo * (mix(0.42, 0.40, uDark) + 0.74 * diffuse) * occlusion;

    // Chang.
    float t01 = turn(q);
    float grain = fbm(local * 2.6 + 11.0);
    float speck = noise(local * 190.0) * 0.55 + noise(local * 85.0) * 0.45;
    float cover = smoothstep(0.86 - uDust * 0.84, 1.18 - uDust * 0.72, grain + 0.20 * speck + 0.12 * smoothstep(0.4, 0.7, r));
    cover = saturate(cover) * smoothstep(0.0, 0.08, uDust);
    if (uWiped > 0.5) {
      // Qoʻl bilan artilgan joy: chetida chang uyulib qoladi, mato izi notekis.
      float m = texture(uMask, local * 0.5 + 0.5).r;
      float rough = m + (grain - 0.5) * 0.30 + (speck - 0.5) * 0.30;
      float wiped = smoothstep(0.34, 0.66, rough) * smoothstep(0.02, 0.20, m);
      float pile = smoothstep(0.02, 0.22, m) * (1.0 - smoothstep(0.26, 0.55, m));
      cover = min(1.0, cover * (1.0 + 0.45 * pile)) * (1.0 - wiped);
    }
    float edge = t01 + 0.035 * (fbm(local * 9.0) - 0.5);
    float front = uSweep * 1.10 - 0.04;
    float swept = smoothstep(edge - 0.012, edge + 0.022, front) * step(0.0001, uSweep);
    swept = max(swept, smoothstep(0.965, 1.0, t01 + 0.03 * (grain - 0.5)) * smoothstep(0.0, 0.08, uSweep));
    float before = cover;
    cover *= 1.0 - swept;
    float behind = fract(uTime * 0.36 - t01);
    float beam = exp(-behind * 5.0) * smoothstep(0.0, 0.012, behind) * uScan;
    cover *= 1.0 - 0.72 * beam;
    vec3 dustColor = mix(vec3(0.70, 0.655, 0.585), vec3(0.56, 0.515, 0.455), grain) * (0.84 + 0.30 * speck);
    lit = mix(lit, dustColor * (0.46 + 0.62 * diffuse), cover * 0.90);

    float hoar = 0.0;
#ifdef FROST
    // Muz: ninalar chetdan ichkariga yuradi, orqasidan qirov qalinlashadi.
    if (uFrost > 0.0005) {
      vec2 at = length(s) * vec2(cos(a), -sin(a)) * 0.5 + 0.5;
      float e1 = 1.4 / 1024.0 * exp2(uDetail);
      vec2 here = textureLod(uIce, at, uDetail).xy;
      vec2 rise = vec2(textureLod(uIce, at + vec2(e1, 0.0), uDetail).x - textureLod(uIce, at - vec2(e1, 0.0), uDetail).x,
                       textureLod(uIce, at + vec2(0.0, e1), uDetail).x - textureLod(uIce, at - vec2(0.0, e1), uDetail).x);
      float at01 = uFrost * 1.16;
      float needle = here.x * smoothstep(here.y - 0.004, here.y + 0.030, at01 - 0.012);
      float young = needle * exp(-max(0.0, at01 - here.y) * 22.0) * smoothstep(1.0, 0.86, uFrost);
      float veil = fbm(local * 5.5 + 40.0), fine = noise(local * 120.0) * 0.6 + noise(local * 260.0) * 0.4;
      vec2 blur = textureLod(uIce, at, 3.6).xy, wide = textureLod(uIce, at, 5.0).xy;
      float body2 = smoothstep(0.05, 0.42, blur.x) * smoothstep(blur.y - 0.02, blur.y + 0.10, at01 - 0.03);
      float film = smoothstep(wide.y - 0.06, wide.y + 0.16, at01 - 0.05) * (0.52 + 0.44 * veil);
      hoar = saturate(max(film, body2 * 0.8));
      float relief = saturate(0.5 + 1.3 * dot(vec2(rise.x, -rise.y) * needle, L.xy));
      float light = 0.50 + 0.56 * diffuse;
      lit = mix(lit, vec3(0.60, 0.755, 0.895) * light * (0.94 + 0.12 * fine), film * 0.62);
      lit = mix(lit, vec3(0.845, 0.925, 0.985) * light * (0.92 + 0.16 * fine), body2 * (0.34 + 0.22 * veil));
      lit = mix(lit, vec3(0.52, 0.68, 0.84) * light, needle * 0.36 * (1.0 - relief));
      lit = mix(lit, vec3(0.985, 0.995, 1.0) * (0.70 + 0.40 * relief), needle * (0.46 + 0.50 * relief));
      lit += young * vec3(0.55, 0.75, 0.95) * 0.55;
      vec2 grid = local * 92.0, id = floor(grid), jitter = vec2(hash(id + 3.1), hash(id + 8.7)) - 0.5;
      float facet = hash(id + 17.3), glint = pow(0.5 + 0.5 * sin(facet * 40.0 + dot(uTilt, vec2(38.0, 53.0)) + uSpin * 9.0), 14.0);
      lit += smoothstep(0.16, 0.0, length(fract(grid) - 0.5 - jitter * 0.6)) * glint * step(0.72, facet) * max(hoar, needle) * 0.95;
    }
#endif

    // Sir: deraza aksi va bitta oʻtkir yaltirash.
    float shine = (1.0 - 0.95 * cover) * (1.0 - 0.80 * hoar);
    vec3 V = vec3(0.0, 0.0, 1.0), R = reflect(-V, N), H = normalize(L + V);
#ifdef OWN
    if (gold > 0.001) {
      // Zarhal sir ustida yotadi va xonani aks ettiradi.
      float facing = saturate(dot(N, H));
      float room = 0.5 + 0.5 * dot(dir, normalize(vec2(-0.62, 0.78) + uTilt * 5.0));
      float rub = 0.86 + 0.28 * noise(local * 46.0);
      vec3 metal = mix(vec3(0.40, 0.235, 0.060), vec3(0.965, 0.745, 0.340), saturate(room * 0.86 + 0.22 * diffuse) * rub);
      metal += vec3(1.0, 0.90, 0.62) * (pow(facing, 60.0) * 0.75 + pow(room, 9.0) * 0.30);
      lit = mix(lit, metal, gold * (1.0 - cover * 0.92));
    }
#endif
    vec2 e = R.xy - vec2(-0.40 + 0.05 * sin(drift), 0.50);
    float pane = smoothstep(0.17, 0.12, abs(e.x)) * smoothstep(0.23, 0.17, abs(e.y));
    pane *= 0.35 + 0.65 * smoothstep(0.006, 0.020, abs(e.x + 0.01)) * smoothstep(0.006, 0.020, abs(e.y));
    float fresnel = 0.045 + 0.60 * pow(1.0 - saturate(N.z), 3.0);
    lit += pane * 0.40 * calm * calm * shine;
    lit += pow(saturate(dot(N, H)), 420.0) * 0.55 * shine;
    lit += fresnel * mix(vec3(0.80, 0.88, 1.0), uGlaze * 0.5 + 0.28, uDark) * 0.45 * shine;

    float lipAt = (edge - front) * 34.0;
    float lip = exp(-lipAt * lipAt) * smoothstep(0.0, 0.07, t01) * step(0.0001, uSweep) * (1.0 - smoothstep(0.93, 1.0, uSweep)) * (0.25 + 0.75 * before);
    lit += lip * vec3(1.0, 0.93, 0.78) * 0.34;
    lit += beam * mix(uGlaze, vec3(1.0), 0.55) * 0.24;
    float g = (s.x + s.y) * 0.7071 - mix(-1.7, 1.7, uGleam);
    float g2 = g - 0.26;
    lit += (exp(-g * g * 26.0) * 0.50 + exp(-g2 * g2 * 240.0) * 0.26) * step(0.001, uGleam) * step(uGleam, 0.999);

    lit += (hash(gl_FragCoord.xy) - 0.5) / 255.0 * 1.6;
    float cover2 = smoothstep(1.0 + aa, 1.0 - aa, r);
    color = color * (1.0 - cover2) + vec4(saturate(lit) * cover2, cover2);
  }
  outColor = color;
}`;

const GRAIN_FS = COMMON + `
in vec2 vUv; in float vAlpha; in float vShade;
out vec4 outColor;
void main() {
  // Canvas chetiga yetmasdan soʻnadi, kesilgan joyi koʻrinmaydi.
  vec2 e = abs(gl_FragCoord.xy / uSize * 2.0 - 1.0);
  float a = smoothstep(1.0, 0.1, length(vUv)) * vAlpha * smoothstep(1.0, 0.78, max(e.x, e.y));
  vec3 c = mix(vec3(0.60, 0.54, 0.46), vec3(0.80, 0.74, 0.65), vShade);
  c = mix(c * 0.82, c * 1.1, uDark);
  outColor = vec4(c * a, a);
}`;

// Supurilganda koʻtarilgan chang: oʻrni faqat supurish qancha yurganiga bogʻliq.
const SWEEP_VS = COMMON + `
out vec2 vUv; out float vAlpha; out float vShade;
void main() {
  vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0;
  float id = float(gl_InstanceID);
  float h1 = hash(vec2(id, 1.7)), h2 = hash(vec2(id, 9.1)), h3 = hash(vec2(id, 23.5)), h4 = hash(vec2(id, 41.9));
  float born = h1 * 0.92;
  float age = (uSweep * 1.10 - 0.04 - born) / min(0.10 + 0.22 * h3, 1.055 - born);
  float alpha = 0.0, grow = 1.0;
  vec2 q = vec2(-10.0);
  if (age > 0.0 && age < 1.0 && uSweep > 0.0001) {
    float a = h1 * 0.92 * 2.0 * PI;
    float r = sqrt(h2) * 0.97;
    q = r * vec2(sin(a), cos(a));
    vec2 tangent = vec2(cos(a), -sin(a)), outward = vec2(sin(a), cos(a));
    float ease = 1.0 - pow(1.0 - age, 2.2);
    q += (tangent * (0.40 + 0.75 * h3) + outward * (0.12 + 0.70 * h4)) * ease;
    q += 0.06 * vec2(sin(age * 9.0 + h2 * 40.0), cos(age * 7.0 + h4 * 40.0)) * age;
    q.y += 0.16 * age * age;
    alpha = smoothstep(0.0, 0.10, age) * pow(1.0 - age, 1.6) * (0.35 + 0.5 * h4);
    grow = 1.0 + age * 1.5;
  }
  float px = (0.7 + 2.3 * h3 * h3) * grow * clamp(uRadius / uScale / 200.0, 0.5, 1.5) * uScale;
  gl_Position = vec4((q * uRadius + corner * px) / uSize * 2.0, 0.0, 1.0);
  vUv = corner; vAlpha = alpha; vShade = h2;
}`;

// Qoʻl bilan artilganda uchgan chang: x, y, kattaligi, xiraligi.
const FREE_VS = COMMON + `
layout(location = 0) in vec4 aGrain;
out vec2 vUv; out float vAlpha; out float vShade;
void main() {
  vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0;
  gl_Position = vec4((aGrain.xy * uRadius + corner * aGrain.z * uScale) / uSize * 2.0, 0.0, 1.0);
  vUv = corner; vAlpha = aGrain.w; vShade = hash(vec2(float(gl_InstanceID), 3.3));
}`;

// Disk xaritasining boʻlaklari: MapPaint.swift dagi bilan bir xil. Avval teksturaga, keyin sir ostiga tushadi.
const TILE_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec4 aSpan;   // qayerdan, qayergacha (radian, tepadan soat yoʻnalishida); ichki, tashqi radius
layout(location = 1) in vec4 aColor;
layout(location = 2) in float aGlow;
uniform float uPixel;
out vec2 vP; flat out vec4 vSpan; flat out vec4 vColor; flat out float vGlow;
void main() {
  float along = float(gl_VertexID / 2) / 64.0, pad = 3.0 * uPixel;
  float a = mix(aSpan.x - pad / aSpan.z, aSpan.y + pad / aSpan.z, along);
  float bulge = 1.0 / cos((aSpan.y - aSpan.x + 2.0 * pad) / 128.0);
  float r = (gl_VertexID & 1) == 1 ? (aSpan.w + pad) * bulge : aSpan.z - pad;
  vP = r * vec2(sin(a), cos(a)); vSpan = aSpan; vColor = aColor; vGlow = aGlow;
  gl_Position = vec4(vP, 0.0, 1.0);
}`;
const TILE_FS = `#version 300 es
precision highp float;
in vec2 vP; flat in vec4 vSpan; flat in vec4 vColor; flat in float vGlow;
uniform float uPixel;
out vec4 outColor;
void main() {
  float r = length(vP), mid = (vSpan.x + vSpan.y) * 0.5, half_ = (vSpan.y - vSpan.x) * 0.5;
  float a = atan(vP.x, vP.y) - mid;
  a -= 6.28318530718 * round(a / 6.28318530718);
  float gap = half_ > 3.1405 ? -1.0 : min(0.0036, half_ * r * 0.30);
  vec2 size = vec2(half_ * r - gap, (vSpan.w - vSpan.z) * 0.5);
  float round_ = min(0.011, min(size.x, size.y) * 0.8);
  vec2 d = abs(vec2(a * r, r - (vSpan.z + vSpan.w) * 0.5)) - size + round_;
  float edge = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - round_;
  float cover = smoothstep(uPixel * 0.9, -uPixel * 0.9, edge) * vColor.a;
  vec3 c = vColor.rgb * (1.0 - 0.16 * smoothstep(-0.016, 0.0, edge) * (1.0 - vGlow));
  c = mix(c, min(vec3(1.0), c * 1.22 + 0.075), vGlow);
  outColor = vec4(c * cover, cover);
}`;
const TILE_FLOATS = 9;

/** Ilovadagi bilan bir xil prujina: tez, oshib ketmaydi. */
class Spring {
  constructor(v, response) { this.value = this.target = v; this.velocity = 0; this.response = response; }
  step(dt) {
    const w = 2 * Math.PI / this.response, x = this.value - this.target, c = this.velocity + w * x, e = Math.exp(-w * dt);
    this.value = this.target + (x + c * dt) * e;
    this.velocity = (this.velocity - w * c * dt) * e;
  }
  set(v) { this.value = this.target = v; this.velocity = 0; }
  get resting() { return Math.abs(this.value - this.target) < 0.0005 && Math.abs(this.velocity) < 0.002; }
}

const smooth = t => t * t * (3 - 2 * t);
const MILK = [0.968, 0.958, 0.932];
/** Ikki boshlanish oʻrtasiga suriladi: hech narsa chiqish chegarasida turib qolmaydi. */
function settled(starts, bloom) {
  let before = 0, after = 1.2;
  for (const s of starts) if (s <= bloom) before = s; else { after = s; break; }
  return (before + after) / 2;
}
const MASK = 256, CELLS = 18;

class Plate {
  constructor(stage, canvas, { style = 'home', dust = DUSTY, dark = null, wipe = false } = {}) {
    this.stage = stage; this.canvas = canvas; this.ctx = canvas.getContext('2d');
    this.shown = this.next = style; this.fixedDark = dark;
    this.dust = new Spring(dust, 1.1); this.scan = new Spring(0, 0.6);
    this.tiltX = new Spring(0, 0.7); this.tiltY = new Spring(0, 0.7);
    this.sweep = 0; this.sweeping = null; this.gleam = 1; this.gleamAfter = false;
    this.flip = 0; this.flipping = false; this.time = Math.random() * 6;
    this.visible = false; this.dirty = true; this.grains = [];
    // Oʻz naqshi: kept gacha boshlangan barg va gullar butun, goal gacha boʻlganlari front oʻtganda ochiladi.
    this.front = new Spring(0, 3.4); this.bloom = this.kept = this.goal = 0;
    this.breeze = new Spring(0, 2.2); this.hush = new Spring(0, 0.45); this.painted = new Spring(1, 0.9);
    this.frost = new Spring(0, 1.1);
    this.wind = [0, 0]; this.focus = [0, 1];
    if (wipe) this.#makeMask();
  }
  get art() { const n = styleOf(this.shown).naqsh; return n ? this.stage.art(n, this.canvas) : null; }

  /** Naqsh oʻsadi yoki yumiladi: 0 kurtaksiz, 1 zarhal bilan. */
  grow(end, instantly = false) {
    if (instantly || this.stage.still || !this.visible) this.#settle(end);
    else if (Math.abs(end - this.bloom) > 0.0005) {
      this.bloom = end;
      if (this.kept === this.goal) {
        const isOpening = end > this.kept;
        [this.kept, this.goal] = [Math.min(this.kept, end), Math.max(this.kept, end)];
        this.front.set(isOpening ? this.kept - 0.03 : this.goal + LONGEST);
      } else if (end >= this.kept) this.goal = end; else this.kept = end;
      this.front.target = end >= this.goal ? end + LONGEST : end - 0.03;
    }
    this.dirty = true; this.stage.wake();
  }
  #settle(end) { this.bloom = this.kept = this.goal = end; this.front.set(end); }
  /** Bitta halqa rangida qoladi, qolgani oqaradi. */
  look(span) { if (span) this.focus = span; this.hush.target = span ? 1 : 0; if (this.stage.still) this.hush.set(this.hush.target); this.dirty = true; this.stage.wake(); }
  /** Barglar shu yerda qimirlaydi. */
  stir(x, y) {
    const step = Math.hypot(x - this.wind[0], y - this.wind[1]);
    this.wind = [x, y];
    if (this.stage.still || step < 0.004) return;
    this.breeze.value = Math.min(1, this.breeze.value + Math.min(0.25, step * 1.6)); this.breeze.velocity = 0;
    this.stage.wake();
  }
  freeze(on) { this.frost.target = on ? 1 : 0; if (this.stage.still) this.frost.set(this.frost.target); this.dirty = true; this.stage.wake(); }
  get dark() { return this.fixedDark ?? this.stage.dark; }
  get clean() { return this.dust.target === 0 || this.sweep >= 1; }

  /** Boshqa naqshli laganga agʻdariladi. Yangisi chang bosgan holda keladi. */
  turnTo(style, dust = DUSTY) {
    if (style === this.next) return;
    this.next = style; this.arriving = dust;
    if (this.stage.still || !this.visible) this.#change(); else this.flipping = true;
    this.stage.wake();
  }
  #change() {
    this.shown = this.next; this.dust.set(this.arriving); this.sweep = 0; this.sweeping = null;
    if (styleOf(this.shown).naqsh) this.#settle(0);
    this.frost.set(0);
    this.onturn?.(this.shown);
    if (this.autoSweep || this.stage.still) this.sweepClean(this.autoSweep?.delay ?? 0);
    if (this.shown === 'map') this.scene?.unfold(this.stage.still);
    this.dirty = true;
  }
  sweepClean(delay = 0, seconds = 2.1) {
    if (this.stage.still) { this.sweep = 1; this.dirty = true; this.stage.wake(); return; }
    if (this.sweeping || this.sweep >= 1) return;
    this.sweeping = { delay, seconds, from: this.sweep, t: 0 };
    this.stage.wake();
  }
  soil(dust = DUSTY) {
    this.sweeping = null; this.sweep = 0;
    if (this.stage.still) this.dust.set(dust); else { this.dust.set(0); this.dust.target = dust; }
    this.dirty = true; this.stage.wake();
  }
  shine() { if (!this.stage.still) { this.gleam = 0; this.stage.wake(); } }
  lean(x, y) { if (!this.stage.still) { this.tiltX.target = x; this.tiltY.target = y; this.stage.wake(); } }

  // Artish
  #makeMask() {
    const c = this.mask = document.createElement('canvas');
    c.width = c.height = MASK;
    const m = this.maskCtx = c.getContext('2d');
    m.fillStyle = '#000'; m.fillRect(0, 0, MASK, MASK);
    this.cells = new Uint8Array(CELLS * CELLS); this.cleaned = 0; this.maskDirty = true;
    this.total = 0;
    for (let i = 0; i < CELLS * CELLS; i++) if (this.#inPlate(i)) this.total++;
  }
  #inPlate(i) { return Math.hypot((i % CELLS + 0.5) / CELLS * 2 - 1, (Math.floor(i / CELLS) + 0.5) / CELLS * 2 - 1) < 0.96; }

  /** a dan b gacha artadi. Birlik: lagan radiusi, y yuqoriga. Artilgan ulushni qaytaradi. */
  wipe(a, b, width = 0.19) {
    const m = this.maskCtx, d = Math.hypot(b[0] - a[0], b[1] - a[1]), steps = Math.max(1, Math.ceil(d / (width * 0.22)));
    const px = v => (v * 0.5 + 0.5) * MASK;
    let fresh = 0;
    for (let i = 1; i <= steps; i++) {
      const x = a[0] + (b[0] - a[0]) * i / steps, y = a[1] + (b[1] - a[1]) * i / steps;
      this.rubbed = (this.rubbed ?? 0) + d / steps;
      const rad = width * 0.5 * MASK * (1 + 0.10 * Math.sin(this.rubbed * 11) + 0.07 * Math.sin(this.rubbed * 27)); // qoʻl bir tekis bosmaydi
      const g = m.createRadialGradient(px(x), px(y), 0, px(x), px(y), rad);
      g.addColorStop(0, 'rgba(255,255,255,.62)'); g.addColorStop(0.55, 'rgba(255,255,255,.34)'); g.addColorStop(1, 'rgba(255,255,255,0)');
      m.fillStyle = g; m.fillRect(px(x) - rad, px(y) - rad, rad * 2, rad * 2);
      const c = 2 / CELLS;
      for (let cy = Math.floor((y - width * .7 + 1) / c); cy <= (y + width * .7 + 1) / c; cy++)
        for (let cx = Math.floor((x - width * .7 + 1) / c); cx <= (x + width * .7 + 1) / c; cx++) {
          const k = cy * CELLS + cx;
          if (cx < 0 || cy < 0 || cx >= CELLS || cy >= CELLS || this.cells[k] || !this.#inPlate(k)) continue;
          this.cells[k] = 1; this.cleaned++; fresh++;
        }
    }
    this.maskDirty = true; this.dirty = true;
    if (!this.stage.still && this.sweep < 1 && Math.hypot(b[0], b[1]) < 1) this.#puff(a, b, Math.min(26, 2 + fresh * 5), width);
    this.stage.wake();
    return this.cleaned / this.total;
  }
  #puff(a, b, n, width) {
    const dx = b[0] - a[0], dy = b[1] - a[1], d = Math.hypot(dx, dy) || 1, ux = dx / d, uy = dy / d;
    for (let i = 0; i < n && this.grains.length < FREE_GRAINS; i++) {
      const s = Math.random(), side = (Math.random() - 0.5) * 2, v = 0.35 + Math.random() * 0.95;
      this.grains.push({
        x: a[0] + dx * s - uy * side * width * 0.7, y: a[1] + dy * s + ux * side * width * 0.7,
        vx: ux * v - uy * side * 0.55, vy: uy * v + ux * side * 0.55 + 0.12,
        age: 0, life: 0.55 + Math.random() * 0.95, size: 0.6 + 2.1 * Math.random() ** 2.4, alpha: 0.30 + Math.random() * 0.5,
      });
    }
  }

  get resting() {
    return !this.dirty && !(this.shown === 'map' && this.scene && !this.scene.resting) && !this.sweeping && !this.flipping && this.gleam >= 1 && !this.grains.length
      && this.dust.resting && this.scan.resting && this.tiltX.resting && this.tiltY.resting && this.kept === this.goal && this.breeze.resting && this.hush.resting && this.frost.resting;
  }
  advance(dt) {
    this.dirty = false;
    this.time += dt;
    if (this.shown === 'map') this.scene?.advance(dt);
    for (const s of [this.dust, this.scan, this.tiltX, this.tiltY, this.breeze, this.hush, this.frost]) s.step(dt);
    if (this.kept !== this.goal && !this.flipping) { this.front.step(dt); if (this.front.resting) this.#settle(this.bloom); }
    if (this.gleam < 1) this.gleam = Math.min(1, this.gleam + dt / 1.5);
    const w = this.sweeping;
    if (w && !this.flipping) {
      if (w.delay > 0) w.delay -= dt; else {
        w.t = Math.min(1, w.t + dt / w.seconds);
        this.sweep = w.from + (1 - w.from) * smooth(w.t);
        if (w.t >= 1) { this.sweeping = null; this.shine(); this.onclean?.(); }
      }
    }
    if (this.flipping) {
      const before = this.flip;
      this.flip += dt * (5.4 - 3.2 * Math.abs(Math.cos(this.flip)));
      if (before < Math.PI / 2 && this.flip >= Math.PI / 2) { this.#change(); this.flip += Math.PI; }
      if (this.flip >= 2 * Math.PI) { this.flip = 0; this.flipping = this.shown !== this.next; }
    }
    if (this.grains.length) {
      const drag = Math.exp(-2.6 * dt);
      for (const g of this.grains) { g.age += dt / g.life; g.x += g.vx * dt; g.y += g.vy * dt; g.vx *= drag; g.vy = g.vy * drag - 0.10 * dt; }
      this.grains = this.grains.filter(g => g.age < 1);
      this.dirty = true;
    }
  }
}

class Stage {
  constructor() {
    this.plates = []; this.quality = 1; this.slow = 0; this.arts = new Map();
    this.dark = false; this.still = false; this.frame = 0; this.last = 0;
    this.canvas = document.createElement('canvas');
    this.gl = this.canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, powerPreference: 'high-performance' });
    if (!this.gl) throw new Error('webgl2');
    this.#build();
    this.canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    this.canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.arts.clear(); this.ice = null; this.#build(); this.plates.forEach(p => { p.dirty = true; p.texture = p.painting = null; p.maskDirty = true; }); this.wake(); });
    this.seen = new IntersectionObserver(entries => {
      for (const e of entries) { const p = this.plates.find(p => p.canvas === e.target); p.visible = e.isIntersecting; if (p.visible) { p.dirty = true; } }
      this.wake();
    });
    this.sized = new ResizeObserver(() => { this.plates.forEach(p => { p.dirty = true; }); this.wake(); });
    document.addEventListener('visibilitychange', () => this.wake());
  }
  #program(vs, fs) {
    const gl = this.gl, p = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, source); gl.compileShader(s); gl.attachShader(p, s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
    const at = {};
    for (let i = 0, n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i < n; i++) { const { name } = gl.getActiveUniform(p, i); at[name] = gl.getUniformLocation(p, name); }
    return { p, at };
  }
  #build() {
    const gl = this.gl;
    this.plateProgram = {};
    this.sweepProgram = this.#program(SWEEP_VS, GRAIN_FS);
    this.freeProgram = this.#program(FREE_VS, GRAIN_FS);
    this.tileProgram = this.#program(TILE_VS, TILE_FS);
    this.tiles = gl.createVertexArray(); this.tileBuffer = gl.createBuffer(); this.target = gl.createFramebuffer();
    gl.bindVertexArray(this.tiles);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.tileBuffer);
    for (const [i, n, at] of [[0, 4, 0], [1, 4, 4], [2, 1, 8]]) { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, TILE_FLOATS * 4, at * 4); gl.vertexAttribDivisor(i, 1); }
    this.empty = gl.createVertexArray();
    this.free = gl.createVertexArray(); this.buffer = gl.createBuffer(); this.data = new Float32Array(FREE_GRAINS * 4);
    gl.bindVertexArray(this.free);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
    gl.bufferData(gl.ARRAY_BUFFER, this.data.byteLength, gl.DYNAMIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 0, 0); gl.vertexAttribDivisor(0, 1);
    gl.bindVertexArray(this.empty);
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }
  /** Uch xil lagan: oddiy, oʻz naqshi bor, muzlaydigan. Har biri kerak boʻlganda yigʻiladi. */
  #plateFor(kind) { return this.plateProgram[kind] ??= this.#program(PLATE_VS, kind ? PLATE_FS.replace('\n', `\n#define ${kind}\n`) : PLATE_FS); }
  /** Boʻsh vaqtda tayyorlab qoʻyiladi: siljitganda toʻxtab qolmasin. */
  warm(style) {
    const s = styleOf(style);
    if (this.lost) return;
    this.#plateFor(s.naqsh ? 'OWN' : s.motif === 12 ? 'FROST' : '');
    if (s.naqsh) this.art(s.naqsh, this.plates[0]?.canvas);
    if (s.motif === 12) this.#frost();
  }
  /** Bir naqshning rasmlari videokartada turadi. Oxirgi toʻrttasi saqlanadi. */
  art(n, canvas) {
    let art = this.arts.get(n);
    if (art) return art;
    const px = (canvas?.clientWidth || 700) / SPREAD * Math.min(devicePixelRatio || 1, 2), side = px > 1050 ? 1280 : px > 640 ? 1024 : 768;
    const { sheets, starts } = paintNaqsh(n, side);
    art = { side, starts, textures: sheets.map(c => this.#picture(c)) };
    this.arts.set(n, art);
    for (const [old, { textures }] of this.arts) {
      if (this.arts.size <= 4) break;
      if (this.plates.some(p => styleOf(p.shown).naqsh === old || styleOf(p.next).naqsh === old)) continue;
      textures.forEach(t => this.gl.deleteTexture(t)); this.arts.delete(old);
    }
    return art;
  }
  #picture(canvas) {
    const gl = this.gl, t = gl.createTexture();
    gl.activeTexture(gl.TEXTURE2);
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, canvas);
    gl.generateMipmap(gl.TEXTURE_2D);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.activeTexture(gl.TEXTURE0);
    return t;
  }
  #frost() {
    if (this.ice) return;
    this.ice = { texture: null };
    const ice = this.ice;
    growFrost(this.still).then(canvas => { if (this.ice !== ice || this.lost) return; ice.texture = this.#picture(canvas); this.redraw(); });
  }
  add(canvas, options) {
    const p = new Plate(this, canvas, options);
    this.plates.push(p); this.seen.observe(canvas); this.sized.observe(canvas);
    return p;
  }
  wake() { if (!this.frame && !document.hidden) { this.last = 0; this.frame = requestAnimationFrame(t => this.#tick(t)); } }
  redraw() { this.plates.forEach(p => { p.dirty = true; }); this.wake(); }
  #tick(now) {
    this.frame = 0;
    if (this.lost || document.hidden) return;
    const gap = this.last ? (now - this.last) / 1000 : 1 / 60;
    this.last = now;
    // Sekin qurilmada aniqlik biroz pasayadi, harakat silliq qoladi.
    if (gap > 0.026) { if (++this.slow > 14 && this.quality > 0.5) { this.quality *= 0.82; this.slow = 0; } } else this.slow = Math.max(0, this.slow - 0.5);
    let busy = false;
    for (const p of this.plates) {
      if (!p.visible || p.resting) continue;
      p.advance(Math.min(0.05, gap));
      this.draw(p);
      busy ||= !p.resting;
    }
    if (busy) this.frame = requestAnimationFrame(t => this.#tick(t));
  }
  draw(p) {
    const gl = this.gl, css = p.canvas.clientWidth;
    if (!css) return;
    const scale = Math.min(Math.min(devicePixelRatio || 1, 2) * this.quality, 1900 / css), size = Math.round(css * scale);
    if (p.canvas.width !== size) p.canvas.width = p.canvas.height = size;
    if (this.canvas.width < size) this.canvas.width = this.canvas.height = size;
    const style = styleOf(p.shown), art = p.art, map = p.shown === 'map' ? p.scene : null;
    if (map) this.#paint(p, Math.round(size / SPREAD));
    gl.viewport(0, 0, size, size);
    gl.enable(gl.SCISSOR_TEST); gl.scissor(0, 0, size, size);
    gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    const use = ({ p: program, at }) => {
      gl.useProgram(program);
      const f = (name, v) => { if (at[name]) gl.uniform1f(at[name], v); };
      gl.uniform2f(at.uSize, size, size);
      if (at.uTilt) gl.uniform2f(at.uTilt, p.tiltX.value, p.tiltY.value);
      f('uRadius', size / 2 / SPREAD); f('uScale', scale); f('uTime', p.time % 3600); f('uDust', p.dust.value); f('uSweep', p.sweep);
      f('uScan', p.scan.value); f('uSpin', 0); f('uFlip', p.flip); f('uGleam', p.gleam); f('uDark', p.dark ? 1 : 0); f('uWiped', p.mask ? 1 : 0);
      f('uHeart', map ? 0 : 1);
      if (at.uPainting) gl.uniform1i(at.uPainting, 1);
      if (at.uMotif) gl.uniform1i(at.uMotif, style.motif);
      if (at.uBody) gl.uniform3fv(at.uBody, style.body ?? MILK);
      if (art && at.uBase) {
        ['uBase', 'uLeaves', 'uFlowers', 'uLeafBirth', 'uFlowerBirth'].forEach((name, i) => { gl.uniform1i(at[name], 2 + i); gl.activeTexture(gl.TEXTURE2 + i); gl.bindTexture(gl.TEXTURE_2D, art.textures[i]); });
        gl.activeTexture(gl.TEXTURE0);
        gl.uniform3fv(at.uFlower, style.flower); gl.uniform2fv(at.uWind, p.wind); gl.uniform2fv(at.uFocus, p.focus);
        gl.uniform2f(at.uGrown, settled(art.starts, p.kept), settled(art.starts, p.goal));
        f('uFront', p.front.value); f('uBreeze', p.breeze.value); f('uHush', p.hush.value); f('uLobes', style.lobes); f('uPainted', p.painted.value);
        f('uDetail', Math.max(0, Math.log2(art.side / (size / SPREAD))));
      }
      if (at.uIce) {
        gl.uniform1i(at.uIce, 7); gl.activeTexture(gl.TEXTURE7); gl.bindTexture(gl.TEXTURE_2D, this.ice?.texture ?? null); gl.activeTexture(gl.TEXTURE0);
        f('uFrost', this.ice?.texture ? Math.max(0, p.frost.value) : 0); f('uDetail', Math.max(0, Math.log2(FROST_SIDE / (size / SPREAD))));
      }
      if (at.uGlaze) gl.uniform3fv(at.uGlaze, style.glaze);
      if (at.uAccent) gl.uniform3fv(at.uAccent, style.accent);
    };
    gl.bindVertexArray(this.empty);
    if (p.mask) this.#upload(p);
    if (style.motif === 12) this.#frost();
    use(this.#plateFor(art ? 'OWN' : style.motif === 12 ? 'FROST' : ''));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    if (p.sweep > 0.0001 && p.sweep < 1) { use(this.sweepProgram); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, 1500); }
    if (p.grains.length) {
      p.grains.forEach((g, i) => {
        const fade = Math.min(1, g.age * 10) * (1 - g.age) ** 1.6;
        this.data.set([g.x, g.y, g.size * (1 + g.age * 1.5), g.alpha * fade], i * 4);
      });
      use(this.freeProgram);
      gl.bindVertexArray(this.free); gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.data, 0, p.grains.length * 4);
      gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, p.grains.length);
    }
    p.ctx.globalCompositeOperation = 'copy';
    p.ctx.drawImage(this.canvas, 0, this.canvas.height - size, size, size, 0, 0, size, size);
    if (map && !p.flipping) { p.ctx.globalCompositeOperation = 'source-over'; map.letter(p.ctx, size / 2, size / 2 / SPREAD, scale, p.dust.value < 0.05 ? 1 : Math.min(1, Math.max(0, p.sweep * 4 - 3))); }
    if (!p.drawn) { p.drawn = true; p.canvas.parentNode.classList.add('drawn'); }
  }
  #paint(p, side) {
    const gl = this.gl;
    if (p.painting?.side === side && p.painting.version === p.scene.version) { gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, p.painting.texture); gl.activeTexture(gl.TEXTURE0); return; }
    gl.activeTexture(gl.TEXTURE1);
    if (p.painting?.side !== side) {
      if (p.painting) gl.deleteTexture(p.painting.texture);
      p.painting = { side, texture: gl.createTexture() };
      gl.bindTexture(gl.TEXTURE_2D, p.painting.texture);
      for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, side, side, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
    }
    p.painting.version = p.scene.version;
    const tiles = p.scene.tiles();
    // Oʻzi chizilayotgan tekstura bir vaqtda oʻqilmasin.
    gl.bindTexture(gl.TEXTURE_2D, null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.target);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, p.painting.texture, 0);
    gl.viewport(0, 0, side, side); gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    gl.useProgram(this.tileProgram.p); gl.uniform1f(this.tileProgram.at.uPixel, 2 / side);
    gl.bindVertexArray(this.tiles); gl.bindBuffer(gl.ARRAY_BUFFER, this.tileBuffer);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(tiles.flat()), gl.DYNAMIC_DRAW);
    gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 130, tiles.length);
    gl.bindVertexArray(this.empty);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.bindTexture(gl.TEXTURE_2D, p.painting.texture);
    gl.activeTexture(gl.TEXTURE0);
  }
  #upload(p) {
    const gl = this.gl;
    if (!p.texture) {
      p.texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, p.texture);
      for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    }
    gl.bindTexture(gl.TEXTURE_2D, p.texture);
    // Niqobning y oʻqi ham yuqoriga, shuning uchun agʻdarilmaydi.
    if (p.maskDirty) { gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, p.mask); p.maskDirty = false; }
  }
}

export function openStage() { try { return new Stage(); } catch (e) { console.warn('Lagan chizilmadi:', e.message); return null; } }
