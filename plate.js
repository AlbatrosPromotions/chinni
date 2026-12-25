// Ilovadagi laganning oʻzi: Sources/Chinni/PlateShader.swift ning WebGL2 dagi nusxasi.
// Hamma lagan bitta GL kontekstda chiziladi va oʻz <canvas> iga koʻchiriladi, shunda sahifa siljiganda titramaydi.

export const STYLES = {
  home:      { motif: 0, glaze: [0.070, 0.190, 0.560], accent: [0.120, 0.560, 0.620] },
  worktrees: { motif: 1, glaze: [0.020, 0.400, 0.440], accent: [0.080, 0.190, 0.500] },
  junk:      { motif: 2, glaze: [0.560, 0.290, 0.070], accent: [0.100, 0.400, 0.380] },
  large:     { motif: 3, glaze: [0.330, 0.110, 0.270], accent: [0.780, 0.480, 0.140] },
  apps:      { motif: 4, glaze: [0.110, 0.360, 0.230], accent: [0.120, 0.250, 0.560] },
  search:    { motif: 5, glaze: [0.215, 0.125, 0.115], accent: [0.640, 0.170, 0.090] },
  developer: { motif: 6, glaze: [0.225, 0.170, 0.470], accent: [0.760, 0.380, 0.150] },
  copies:    { motif: 7, glaze: [0.500, 0.120, 0.170], accent: [0.130, 0.330, 0.420] },
  map:       { motif: 8, glaze: [0.030, 0.300, 0.480], accent: [0.780, 0.500, 0.120] },
};

/** Canvas laganning oʻzidan shuncha marta katta: soya va uchgan changga joy. CSS dagi --spread bilan bir xil. */
const SPREAD = 1.5;
const DUSTY = 0.6;
const FREE_GRAINS = 420;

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
uniform sampler2D uMask, uPainting;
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

vec2 ornament(float r, float a, int motif, float aa) {
  float n = motif == 0 ? 8.0 : motif == 1 ? 12.0 : motif == 2 ? 10.0 : motif == 3 ? 9.0 : motif == 4 ? 16.0 : motif == 6 ? 11.0 : motif == 7 ? 14.0 : motif == 8 ? 6.0 : 7.0;
  float main_ = 0.0, second = 0.0;
  if (r < 0.48) {
    vec2 p = r * vec2(cos(a), sin(a));
    float skip = motif == 0 || motif == 8 ? 2.0 : motif == 4 || motif == 7 ? 5.0 : motif == 1 || motif == 6 ? 4.0 : 3.0;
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
  float lobes = 1.0 - 0.010 * (0.5 - 0.5 * cos((ang + uSpin) * 32.0));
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
    vec2 o = uMotif != 8 ? ornament(r, a, uMotif, aa)
      : r < 0.288 ? ornament(r / 0.60, a, uMotif, aa / 0.60) * uHeart
      : vec2(max(ringLine(r, 0.302, 0.0016, aa), max(ringLine(r, 0.950, 0.0022, aa), smoothstep(0.968 - aa, 0.968 + aa, r))), 0.0);
    float wash = 0.80 + 0.34 * fbm(local * 7.0) - 0.10 * noise(local * 60.0);
    vec3 body = vec3(0.968, 0.958, 0.932) * (0.985 + 0.03 * noise(local * 9.0));
    vec3 paint = mix(uGlaze * 1.35 + 0.05, uGlaze * 0.62, saturate(wash));
    vec3 albedo = mix(body, paint, o.x * 0.96);
    albedo = mix(albedo, uAccent * (0.85 + 0.25 * wash), o.y * 0.94);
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

    // Sir: deraza aksi va bitta oʻtkir yaltirash.
    float shine = 1.0 - 0.95 * cover;
    vec3 V = vec3(0.0, 0.0, 1.0), R = reflect(-V, N), H = normalize(L + V);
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
    if (wipe) this.#makeMask();
  }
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
      && this.dust.resting && this.scan.resting && this.tiltX.resting && this.tiltY.resting;
  }
  advance(dt) {
    this.dirty = false;
    this.time += dt;
    if (this.shown === 'map') this.scene?.advance(dt);
    for (const s of [this.dust, this.scan, this.tiltX, this.tiltY]) s.step(dt);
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
    this.plates = []; this.quality = 1; this.slow = 0;
    this.dark = false; this.still = false; this.frame = 0; this.last = 0;
    this.canvas = document.createElement('canvas');
    this.gl = this.canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, powerPreference: 'high-performance' });
    if (!this.gl) throw new Error('webgl2');
    this.#build();
    this.canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    this.canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.#build(); this.plates.forEach(p => { p.dirty = true; p.texture = p.painting = null; p.maskDirty = true; }); this.wake(); });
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
    this.plateProgram = this.#program(PLATE_VS, PLATE_FS);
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
    const style = STYLES[p.shown], map = p.shown === 'map' ? p.scene : null;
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
      if (at.uGlaze) gl.uniform3fv(at.uGlaze, style.glaze);
      if (at.uAccent) gl.uniform3fv(at.uAccent, style.accent);
    };
    gl.bindVertexArray(this.empty);
    if (p.mask) this.#upload(p);
    use(this.plateProgram);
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
