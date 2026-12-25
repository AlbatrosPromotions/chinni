/// Compiled at launch, so the package builds without Xcode's Metal toolchain.
/// Everything on screen is drawn procedurally: a glazed plate, its painted ornament and the dust on it.
let plateShaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 size;      // points
    float2 center;    // points, y down
    float2 tilt;
    float radius;
    float scale;      // pixels per point
    float time;
    float dust;
    float sweep;
    float scan;
    float spin;
    float flip;
    float gleam;
    float motif;
    float dark;
    float fade;
    float turn;       // how far the disk map is turned
    float heart;      // the star in the middle of the map, gone once there is text
    float4 glaze;
    float4 accent;
    // The plate of this Mac only.
    float4 flower;
    float4 body;
    float2 wind;      // where the pointer is, in plate radii
    float2 focus;     // the ring being spoken of
    float front;      // how far growing has come
    float breeze;     // how much the pointer stirs it
    float hush;       // how far the other rings step back
    float lobes;      // waves of the lip
    float detail;     // which size of the painting to read
    float painted;    // the ornament appears on the bare plate
    float2 grown;     // what has begun before the first is whole, what begins before the second is growing
    float frost;      // how much of the plate is under ice
    float frostDetail;
};

static float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}
static float fbm(float2 p) {
    float v = 0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * noise(p); p = float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.3; a *= 0.5; }
    return v;
}
// `birth`: when growth reaches this spot, and when the leaf or flower it belongs to begins.
static float hasGrown(float2 birth, float2 grown, float front) {
    return max(step(birth.y, grown.x), step(birth.y, grown.y) * smoothstep(birth.x - 0.028, birth.x + 0.028, front));
}
// Folds an angle into one of n equal wedges, centred on zero.
static float wedge(float a, float n) {
    float s = 2 * M_PI_F / n;
    return a - s * round(a / s);
}
static float ink(float d, float aa) { return smoothstep(aa, -aa, d); }
static float ringLine(float r, float at, float w, float aa) { return ink(abs(r - at) - w, aa); }
// A leaf lying along the radius, centred at rc.
static float leaf(float r, float a, float n, float rc, float len, float wid) {
    float y = r * wedge(a, n), x = (r - rc) / len;
    return abs(y) - wid * (1 - x * x) * (1 + 0.45 * clamp(x, -1.0, 1.0));
}

// Distance to a stroke between two points.
static float stroke(float2 p, float2 a, float2 b, float w) {
    float2 d = b - a;
    return length(p - a - d * saturate(dot(p - a, d) / dot(d, d))) - w;
}
// One arm of a snow crystal along x, `y` already folded: twigs at sixty degrees, longest in the middle.
static float crystal(float2 p, float len, float w) {
    float d = stroke(p, float2(0), float2(len, 0), w);
    for (int i = 0; i < 4; i++) {
        float at = len * (0.30 + 0.18 * i), twig = len * (i == 0 ? 0.17 : i == 1 ? 0.27 : i == 2 ? 0.20 : 0.11);
        d = min(d, stroke(p, float2(at, 0), float2(at, 0) + twig * float2(0.5, 0.866), w * 0.82));
    }
    return d;
}

// Returns main paint in x and accent paint in y.
static float2 ornament(float r, float a, int motif, float aa) {
    float n = motif == 0 ? 8 : motif == 1 ? 12 : motif == 2 ? 10 : motif == 3 ? 9 : motif == 4 ? 16 : motif == 6 ? 11 : motif == 7 ? 14 : motif == 8 ? 6 : motif == 9 ? 10 : motif == 11 ? 15 : 7;
    float main = 0, second = 0;

    if (motif == 12) {
        // The well: one great snow crystal. Between its arms, sprigs of rowan.
        float w6 = wedge(a, 6);
        float2 p = r * float2(cos(w6), abs(sin(w6)));
        main = max(main, ink(crystal(p, 0.430, 0.0062), aa));
        main = max(main, ink(abs(r * cos(wedge(a + M_PI_F / 6, 6)) - 0.088) - 0.0034, aa));
        float w12 = wedge(a + M_PI_F / 6, 6);
        float2 b = r * float2(cos(w12), abs(sin(w12)));
        main = max(main, ink(stroke(b, float2(0.270, 0), float2(0.405, 0), 0.0026), aa));
        main = max(main, ink(stroke(b, float2(0.330, 0), float2(0.372, 0.030), 0.0022), aa));
        second = max(second, ink(length(b - float2(0.418, 0)) - 0.0150, aa));
        second = max(second, ink(length(b - float2(0.384, 0.036)) - 0.0130, aa));
        // Bands, and a row of drifting flakes on the wall.
        main = max(main, ringLine(r, 0.487, 0.0060, aa));
        main = max(main, ringLine(r, 0.503, 0.0018, aa));
        main = max(main, ringLine(r, 0.700, 0.0018, aa));
        main = max(main, ringLine(r, 0.715, 0.0055, aa));
        float w24 = wedge(a, 24);
        float2 f = float2(r - 0.602, r * w24);
        float turnIn = atan2(f.y, f.x), fr = length(f), fw = wedge(turnIn, 6);
        bool isBig = fmod(round(a / (2 * M_PI_F / 24)) + 24, 2.0) < 0.5;
        if (isBig) main = max(main, ink(crystal(fr * float2(cos(fw), abs(sin(fw))), 0.052, 0.0024), aa * 1.2));
        else second = max(second, ink(fr - 0.0085, aa));
        main = max(main, ringLine(r, 0.950, 0.0022, aa));
        main = max(main, smoothstep(0.968 - aa, 0.968 + aa, r));
        // Rim: firs under snow, standing with their feet to the well, berries between them.
        float w18 = wedge(a, 18);
        float2 t = float2(r - 0.752, abs(r * w18));
        main = max(main, ink(stroke(t, float2(0), float2(0.172, 0), 0.0030), aa));
        for (int i = 0; i < 5; i++) {
            float at = 0.040 + 0.028 * i, wide = 0.062 - 0.0105 * i;
            main = max(main, ink(stroke(t, float2(at, 0), float2(at - wide * 0.42, wide), 0.0046 - 0.0004 * i), aa));
        }
        float between = r * wedge(a + M_PI_F / 18, 18);
        second = max(second, ink(length(float2(r - 0.898, between)) - 0.0120, aa));
        main = max(main, ink(stroke(float2(r, between), float2(0.850, 0), float2(0.884, 0), 0.0020), aa));
        second = max(second, ink(length(float2(r - 0.842, between)) - 0.0062, aa));
        return float2(main, second);
    }

    // Girih star in the well: chords of one circle, each tangent to an inner one.
    if (r < 0.48) {
        float2 p = r * float2(cos(a), sin(a));
        float skip = motif == 0 || motif == 8 ? 2 : motif == 4 || motif == 7 || motif == 11 ? 5 : motif == 1 || motif == 6 || motif == 9 ? 4 : 3;
        float c = 0.476 * cos(M_PI_F * skip / n), strands = 1e3;
        for (float j = 0; j < n; j++) {
            float b = 2 * M_PI_F * j / n + M_PI_F * skip / n;
            strands = min(strands, abs(dot(p, float2(cos(b), sin(b))) - c));
        }
        main = max(main, ink(strands - 0.0034, aa));
    }
    // Solid star in the middle with a light heart.
    float inner = max(leaf(r, a, n, 0.108, 0.095, min(0.029, 0.255 / n)), -(r - 0.02));
    main = max(main, ink(inner, aa));
    second = max(second, ink(leaf(r, a + M_PI_F / n, n, 0.178, 0.040, min(0.012, 0.13 / n)), aa));
    second = max(second, ink(r - 0.017, aa));
    // Leaves closing the well.
    main = max(main, ink(leaf(r, a + M_PI_F / n, n, 0.432, 0.030, 0.015), aa));

    // Bands.
    main = max(main, ringLine(r, 0.487, 0.0060, aa));
    main = max(main, ringLine(r, 0.503, 0.0018, aa));
    main = max(main, ringLine(r, 0.700, 0.0018, aa));
    main = max(main, ringLine(r, 0.715, 0.0055, aa));

    // A vine climbing the wall of the plate.
    float m = n * 1.5;
    if (fract(m) > 0.1) m = n * 2;
    float vine = 0.602 + 0.036 * sin(m * a);
    main = max(main, ink(abs(r - vine) - 0.0030, aa * 1.2));
    float side = 0.584;
    main = max(main, ink(leaf(r, a - M_PI_F / (2 * m) * 3, m, side + 0.030, 0.034, 0.013), aa));
    second = max(second, ink(leaf(r, a - M_PI_F / (2 * m), m, side + 0.008, 0.030, 0.012), aa));

    main = max(main, ringLine(r, 0.950, 0.0022, aa));
    main = max(main, smoothstep(0.968 - aa, 0.968 + aa, r));
    if (motif == 5) {
        // Rim: an inscription in the manner of Kufic, one phrase going round four times.
        const float stems[14] = { 1, 0, 0.36, 0.36, 0, 1, 0.92, 0, 0.55, 0, 0.36, 1, 0, 0 };
        const float loops[14] = { 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0 };
        float t = fract(a / (2 * M_PI_F) + 1) * 56, slot = floor(t), x = (t - slot - 0.5) * r * 2 * M_PI_F / 56;
        int k = int(slot) % 14;
        main = max(main, ink(abs(r - 0.772) - 0.0085, aa));
        if (stems[k] > 0) {
            float up = (r - 0.772) / 0.150;
            float width = 0.0075 + 0.0105 * smoothstep(0.35, 1.0, up);
            main = max(main, ink(max(abs(x) - width, max(0.772 - r, r - (0.772 + 0.150 * stems[k] + x * 0.9))), aa));
        }
        if (loops[k] > 0) main = max(main, ink(abs(length(float2(r - 0.806, x)) - 0.0250) - 0.0080, aa));
        if (stems[k] == 0 && loops[k] == 0) second = max(second, ink(length(float2(r - 0.880, x)) - 0.0125, aa));
        return float2(main, second);
    }

    if (motif == 9) {
        // Rim: pairs of curved pepper leaves, one asking and one answering, with a drop passed between them.
        float pairs = 12, s = 2 * M_PI_F / pairs, w = wedge(a, pairs);
        float2 p = float2(r * (abs(w) - s * 0.25), r - 0.836);
        // Bent like a comma: the tip leans towards the partner, on the other side for every second pair.
        float turnabout = fract(round(a / s) * 0.5 + 0.25) < 0.5 ? 1 : -1;
        p.y *= turnabout;
        float t = clamp(p.y / 0.088, -1.0, 1.0);
        float bend = -0.034 * t * t * sign(t) - 0.010 * t;
        float width = 0.040 * sqrt(max(0.0, 1 - t * t)) * (1 - 0.42 * t);
        float d = max(abs(p.x - bend) - width, abs(p.y) - 0.088);
        main = max(main, ink(abs(d) - 0.0034, aa));
        main = max(main, ink(max(d + 0.0145, -(abs(p.x - bend) - 0.0024)), aa));
        second = max(second, ink(length(float2(r * w, r - 0.836 - 0.058 * turnabout)) - 0.0105, aa));
        second = max(second, ink(length(float2(r * w, r - 0.836 + 0.004 * turnabout)) - 0.0062, aa));
        float gap = r * (s * 0.5 - abs(w));
        main = max(main, ink(abs(gap) - 0.0110 * (1 - pow((r - 0.836) / 0.082, 2.0)), aa) * step(abs(r - 0.836), 0.082));
        second = max(second, ink(length(float2(gap, r - 0.836 + 0.100 * turnabout)) - 0.0075, aa));
        return float2(main, second);
    }

    if (motif == 11) {
        // Rim: thirty cypresses for thirty days, no two neighbours equally tall, over a stitched hem like that of the ribbon.
        float days = 30, s = 2 * M_PI_F / days, w = wedge(a, days);
        float k = fmod(round(a / s) + 60, days);
        float tall = 0.052 + 0.082 * fract(sin(k * 12.9898 + 4.1) * 4375.8545);
        float up = (r - 0.752) / tall, body = sqrt(max(0.0, 1 - up)) * (0.80 + 0.34 * up) * 0.034;
        float d = max(abs(r * w) - body, max(0.752 - r, up - 1.0));
        bool isBare = fmod(k, 5.0) == 2;
        if (isBare) main = max(main, ink(abs(d + 0.004) - 0.0032, aa)); else main = max(main, ink(d, aa));
        second = max(second, ink(leaf(r, a, days, 0.752 + tall + 0.016, 0.010, 0.0055), aa) * step(0.0, 0.146 - tall));
        float hem = abs(wedge(a, days * 2)) * r;
        main = max(main, ink(abs(r - 0.738 - 0.35 * hem) - 0.0024, aa));
        second = max(second, ink(length(float2(r - 0.932, r * wedge(a + s * 0.5, days))) - 0.0060, aa));
        return float2(main, second);
    }

    // Rim: almonds between solid tiles, the way Rishton plates carry them.
    float rn = n >= 12 ? n : n * 2;
    float almond = leaf(r, a, rn, 0.835, 0.092, 0.050);
    main = max(main, ink(abs(almond) - 0.0034, aa));
    // Inside: a smaller leaf with a bare midrib, an accent bud above it.
    float heart = leaf(r, a, rn, 0.822, 0.060, 0.028);
    float midrib = abs(r * wedge(a, rn)) - 0.0022;
    main = max(main, ink(max(heart, -midrib), aa));
    second = max(second, ink(leaf(r, a, rn, 0.904, 0.013, 0.008), aa));
    float between = wedge(a + M_PI_F / rn, rn);
    main = max(main, ink(leaf(r, a + M_PI_F / rn, rn, 0.893, 0.034, 0.018), aa));
    second = max(second, ink(length(float2(r - 0.775, r * between)) - 0.0085, aa));
    return float2(main, second);
}

struct Full { float4 position [[position]]; };
vertex Full plateVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2 - 1, 0, 1) };
}

// Clockwise position from the top, 0...1.
static float turn(float2 q) { return fract(atan2(q.x, q.y) / (2 * M_PI_F) + 1); }

fragment float4 plateFragment(Full in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> painting [[texture(0)]],
                              texture2d<float> ownBase [[texture(1)]], texture2d<float> ownLeaves [[texture(2)]], texture2d<float> ownFlowers [[texture(3)]], texture2d<float> ownBirth [[texture(4)]], texture2d<float> frostArt [[texture(5)]]) {
    float2 pt = in.position.xy / u.scale;
    float2 uv = pt / u.size;
    float2 q = (pt - u.center) / u.radius;
    q.y = -q.y;

    // Room: calm, tinted by the plate's own glaze.
    float3 lightRoom = mix(float3(0.972, 0.970, 0.962), float3(0.880, 0.902, 0.930), smoothstep(0.0, 1.15, uv.y * 0.75 + uv.x * 0.4));
    float3 darkRoom = mix(float3(0.066, 0.085, 0.150), float3(0.022, 0.030, 0.062), smoothstep(0.0, 1.1, uv.y * 0.8 + uv.x * 0.25));
    float halo = exp(-dot(q, q) * 0.33);
    lightRoom = mix(lightRoom, mix(float3(1), u.glaze.rgb, 0.10), halo * 0.55);
    darkRoom += u.glaze.rgb * halo * 0.30;
    float3 color = mix(lightRoom, darkRoom, u.dark);

    float cosf_ = cos(u.flip), sinf_ = sin(u.flip);
    float squeeze = max(abs(cosf_), 0.015);

    // Contact and cast shadow.
    float2 sh = (q - float2(0.03, -0.16)) / float2(mix(0.35, 1.0, squeeze), 1);
    float sd = max(0.0, length(sh) - 0.72);
    float shadow = exp(-sd * sd * 16) * mix(0.30, 0.62, u.dark) * u.fade;
    color *= 1 - shadow * mix(float3(0.95, 0.80, 0.62), float3(1), u.dark);

    float2 s = q;
    s.x /= squeeze;
    s *= 1 + 0.10 * dot(q, u.tilt);
    s /= max(0.6, cos(length(u.tilt) * 0.8));
    float ang = atan2(s.y, s.x);
    bool isOwn = int(u.motif + 0.5) == 10;
    float waves = isOwn ? u.lobes : 32;
    float lobes = 1 - (waves < 1 ? 0.0 : 0.010 * 32 / max(waves, 24.0)) * (0.5 - 0.5 * cos((ang + u.spin) * waves));
    float r = length(s) / mix(1.0, lobes, smoothstep(0.80, 0.99, length(s)));
    float aa = 1.1 / (u.radius * u.scale) / max(squeeze, 0.12);

    if (r < 1 + 2 * aa && u.fade > 0.001) {
        float a = ang + u.spin;
        int motif = int(u.motif + 0.5);
        // The map lies flatter and shines less, so that its tiles and lettering read evenly.
        float calm = motif == 8 ? mix(0.34, 1.0, u.heart) : 1;
        // Slope of the thrown profile: shallow well, wall, broad rim, rolled lip.
        float slope = 0.13 * r
            + 0.62 * calm * smoothstep(0.49, 0.58, r) * (1 - smoothstep(0.64, 0.73, r))
            + 0.10 * smoothstep(0.70, 0.80, r)
            - 1.35 * smoothstep(0.962, 1.0, r);
        float2 dir = s / max(length(s), 1e-4);
        float2 hand = float2(noise(s * 5 + 3), noise(s * 5 + 19)) - 0.5; // not machine-perfect
        float3 N = normalize(float3(-dir * slope + hand * 0.045 + u.tilt * 0.9 + float2(sinf_ * 0.9, 0), 1));

        // Under-glaze paint, slightly uneven like a brush.
        float2 local = r * float2(cos(a), sin(a));
        // The disk map leaves its rings to the folders: only a small star, a fine line and the lip are fixed.
        float2 o = isOwn ? float2(0) : motif != 8 ? ornament(r, a, motif, aa)
            : r < 0.288 ? ornament(r / 0.60, a, motif, aa / 0.60) * u.heart
            : float2(max(ringLine(r, 0.302, 0.0016, aa), max(ringLine(r, 0.950, 0.0022, aa), smoothstep(0.968 - aa, 0.968 + aa, r))), 0);
        float wash = 0.80 + 0.34 * fbm(local * 7) - 0.10 * noise(local * 60);
        float3 body = u.body.rgb * (0.985 + 0.03 * noise(local * 9));
        float3 paint = mix(u.glaze.rgb * 1.35 + 0.05, u.glaze.rgb * 0.62, saturate(wash));
        float3 albedo = mix(body, paint, o.x * 0.96);
        albedo = mix(albedo, u.accent.rgb * (0.85 + 0.25 * wash), o.y * 0.94);
        float gold = 0;
        if (isOwn) {
            constexpr sampler fine(filter::linear, mip_filter::linear, address::clamp_to_edge);
            float2 at = float2(local.x, -local.y) * 0.5 + 0.5;
            float4 inks = ownBase.sample(fine, at, level(u.detail));
            // What has grown stirs a little where the pointer passes.
            float near = exp(-dot(s - u.wind, s - u.wind) * 5.5) * u.breeze;
            float2 stir = float2(noise(local * 7 + u.time * 2.2), noise(local * 7 + 31 - u.time * 1.9)) - 0.5;
            at += stir * near * 0.017;
            float4 leaves = ownLeaves.sample(fine, at, level(u.detail)), flowers = ownFlowers.sample(fine, at, level(u.detail)), birth = ownBirth.sample(fine, at, level(u.detail));
            inks.xyz = mix(inks.xyz, float3(leaves.xy, 0), leaves.z * hasGrown(birth.xy, u.grown, u.front));
            inks.xyz = mix(inks.xyz, flowers.xyz, flowers.w * hasGrown(birth.zw, u.grown, u.front));
            // Gold runs down both sides of the plate from the top.
            inks.w *= hasGrown(float2(leaves.w + 0.22 * abs(atan2(local.x, local.y)) / M_PI_F, leaves.w), u.grown, u.front);
            inks.xyz *= 1 - inks.w;
            // Only the ring being spoken of keeps its full colour.
            float inside = smoothstep(u.focus.x - 0.012, u.focus.x + 0.004, r) * (1 - smoothstep(u.focus.y - 0.004, u.focus.y + 0.012, r));
            float loud = (1 - 0.80 * u.hush * (1 - inside)) * u.painted;
            inks *= loud;
            // Paint gathers along the edge of every stroke.
            float4 pool = 1 - 0.55 * inks * (1 - inks);
            albedo = mix(body, paint, inks.x * 0.96);
            albedo = mix(albedo, u.accent.rgb * (0.80 + 0.32 * wash), inks.y * 0.95);
            albedo = mix(albedo, u.flower.rgb * (0.82 + 0.26 * wash), inks.z * 0.95);
            albedo *= min(pool.x, min(pool.y, pool.z));
            gold = inks.w;
            // The lip.
            albedo = mix(albedo, paint, smoothstep(0.968 - aa, 0.968 + aa, r) * 0.96 * (0.4 + 0.6 * loud));
        }
        if (motif == 8) {
            constexpr sampler smooth(filter::linear, address::clamp_to_edge);
            // Not `r`: the waves of the lip would bend the outer tiles.
            float2 m = length(s) * float2(cos(ang + u.turn), sin(ang + u.turn));
            float4 tile = painting.sample(smooth, float2(m.x, -m.y) * 0.5 + 0.5);
            albedo = mix(albedo, tile.rgb / max(tile.a, 0.001) * mix(1.12, 0.86, saturate(wash)), tile.a * 0.97);
        }
        // Colour bleeds faintly into the glaze.
        albedo = mix(albedo, albedo * mix(float3(1), u.glaze.rgb, 0.22), smoothstep(0.48, 0.60, r) * (1 - smoothstep(0.62, 0.72, r)) * 0.55);

        float drift = u.time * 0.25;
        float3 L = normalize(float3(-0.52 + 0.08 * sin(drift), 0.70 + 0.05 * cos(drift * 0.8), 0.78));
        float diffuse = saturate(dot(N, L));
        float occlusion = 1 - 0.20 * calm * smoothstep(0.44, 0.53, r) * (1 - smoothstep(0.55, 0.70, r));
        float3 lit = albedo * (mix(0.42, 0.40, u.dark) + 0.74 * diffuse) * occlusion;

        // Dust.
        float t01 = turn(q);
        float grain = fbm(local * 2.6 + 11);
        float speck = noise(local * 190) * 0.55 + noise(local * 85) * 0.45;
        float cover = smoothstep(0.86 - u.dust * 0.84, 1.18 - u.dust * 0.72, grain + 0.20 * speck + 0.12 * smoothstep(0.4, 0.7, r));
        cover = saturate(cover) * smoothstep(0.0, 0.08, u.dust);
        float edge = t01 + 0.035 * (fbm(local * 9) - 0.5);
        float front = u.sweep * 1.10 - 0.04;
        float swept = smoothstep(edge - 0.012, edge + 0.022, front) * step(0.0001, u.sweep);
        // The first stroke starts softly instead of along a ruled line.
        swept = max(swept, smoothstep(0.965, 1.0, t01 + 0.03 * (grain - 0.5)) * smoothstep(0.0, 0.08, u.sweep));
        cover *= 1 - swept;
        // While scanning, a beam lets you see the ornament under the dust.
        float behind = fract(u.time * 0.36 - t01);
        float beam = exp(-behind * 5.0) * smoothstep(0.0, 0.012, behind) * u.scan;
        cover *= 1 - 0.72 * beam;
        float3 dustColor = mix(float3(0.70, 0.655, 0.585), float3(0.56, 0.515, 0.455), grain) * (0.84 + 0.30 * speck);
        lit = mix(lit, dustColor * (0.46 + 0.62 * diffuse), cover * 0.90);

        // Ice: needles run in from the lip, and hoar thickens behind them.
        float hoar = 0;
        if (u.frost > 0.0005) {
            constexpr sampler ice(filter::linear, mip_filter::linear, address::clamp_to_edge);
            float2 at = length(s) * float2(cos(a), -sin(a)) * 0.5 + 0.5;
            float d = 1.4 / 1024 * exp2(u.frostDetail);
            float2 here = frostArt.sample(ice, at, level(u.frostDetail)).xy;
            float2 rise = float2(frostArt.sample(ice, at + float2(d, 0), level(u.frostDetail)).x - frostArt.sample(ice, at - float2(d, 0), level(u.frostDetail)).x,
                                 frostArt.sample(ice, at + float2(0, d), level(u.frostDetail)).x - frostArt.sample(ice, at - float2(0, d), level(u.frostDetail)).x);
            float at01 = u.frost * 1.16;
            float needle = here.x * smoothstep(here.y - 0.004, here.y + 0.030, at01 - 0.012);
            // Freshly frozen ends are the brightest.
            float young = needle * exp(-max(0.0, at01 - here.y) * 22) * smoothstep(1.0, 0.86, u.frost);
            float veil = fbm(local * 5.5 + 40), fine = noise(local * 120) * 0.6 + noise(local * 260) * 0.4;
            // The body of a plume is the same picture out of focus; between the plumes lies only a thin film.
            float2 blur = frostArt.sample(ice, at, level(3.6)).xy, wide = frostArt.sample(ice, at, level(5.0)).xy;
            float body2 = smoothstep(0.05, 0.42, blur.x) * smoothstep(blur.y - 0.02, blur.y + 0.10, at01 - 0.03);
            float film = smoothstep(wide.y - 0.06, wide.y + 0.16, at01 - 0.05) * (0.52 + 0.44 * veil);
            hoar = saturate(max(film, body2 * 0.8));
            float2 tip = float2(rise.x, -rise.y) * needle;
            float spinBack = -u.spin;
            tip = float2(tip.x * cos(spinBack) - tip.y * sin(spinBack), tip.x * sin(spinBack) + tip.y * cos(spinBack));
            float relief = saturate(0.5 + 1.3 * dot(tip, L.xy));
            // Clear ice is blue and lets the painting through; the plumes on it are white.
            float light = 0.50 + 0.56 * diffuse;
            lit = mix(lit, float3(0.60, 0.755, 0.895) * light * (0.94 + 0.12 * fine), film * 0.62);
            lit = mix(lit, float3(0.845, 0.925, 0.985) * light * (0.92 + 0.16 * fine), body2 * (0.34 + 0.22 * veil));
            lit = mix(lit, float3(0.52, 0.68, 0.84) * light, needle * 0.36 * (1 - relief));
            lit = mix(lit, float3(0.985, 0.995, 1.0) * (0.70 + 0.40 * relief), needle * (0.46 + 0.50 * relief));
            lit += young * float3(0.55, 0.75, 0.95) * 0.55;
            // Single crystals catch the light as the plate leans.
            float2 grid = local * 92, id = floor(grid), jitter = float2(hash(id + 3.1), hash(id + 8.7)) - 0.5;
            float facet = hash(id + 17.3), glint = pow(0.5 + 0.5 * sin(facet * 40 + dot(u.tilt, float2(38, 53)) + u.spin * 9), 14.0);
            lit += smoothstep(0.16, 0.0, length(fract(grid) - 0.5 - jitter * 0.6)) * glint * step(0.72, facet) * max(hoar, needle) * 0.95;
        }

        // Glaze: soft window reflections and one tight highlight.
        float shine = (1 - 0.95 * cover) * (1 - 0.80 * hoar);
        float3 V = float3(0, 0, 1), R = reflect(-V, N), H = normalize(L + V);
        if (gold > 0.001) {
            // Burnished gold lies on top of the glaze and mirrors the room, bright on one side and brown on the other.
            float facing = saturate(dot(N, H));
            float room = 0.5 + 0.5 * dot(dir, normalize(float2(-0.62, 0.78) + u.tilt * 5));
            float rub = 0.86 + 0.28 * noise(local * 46);
            float3 metal = mix(float3(0.40, 0.235, 0.060), float3(0.965, 0.745, 0.340), saturate(room * 0.86 + 0.22 * diffuse) * rub);
            metal += float3(1.0, 0.90, 0.62) * (pow(facing, 60) * 0.75 + pow(room, 9.0) * 0.30);
            lit = mix(lit, metal, gold * (1 - cover * 0.92));
        }
        float2 e = R.xy - float2(-0.40 + 0.05 * sin(drift), 0.50);
        float pane = smoothstep(0.17, 0.12, abs(e.x)) * smoothstep(0.23, 0.17, abs(e.y));
        pane *= 0.35 + 0.65 * smoothstep(0.006, 0.020, abs(e.x + 0.01)) * smoothstep(0.006, 0.020, abs(e.y));
        float fresnel = 0.045 + 0.60 * pow(1 - saturate(N.z), 3.0);
        lit += pane * 0.40 * calm * calm * shine;
        lit += pow(saturate(dot(N, H)), 420) * 0.55 * shine;
        lit += fresnel * mix(float3(0.80, 0.88, 1.0), u.glaze.rgb * 0.5 + 0.28, u.dark) * 0.45 * shine;

        // Leading edge of the broom, scan beam, and the final gleam.
        float lip = exp(-pow((edge - front) * 34, 2)) * step(0.0001, u.sweep) * (1 - smoothstep(0.93, 1.0, u.sweep));
        lit += lip * float3(1.0, 0.93, 0.78) * 0.34;
        lit += beam * mix(u.glaze.rgb, float3(1), 0.55) * 0.24;
        float g = (s.x + s.y) * 0.7071 - mix(-1.7, 1.7, u.gleam);
        lit += (exp(-g * g * 26) * 0.50 + exp(-pow(g - 0.26, 2.0) * 240) * 0.26) * step(0.001, u.gleam) * step(u.gleam, 0.999);

        float cover2 = smoothstep(1 + aa, 1 - aa, r) * u.fade;
        color = mix(color, lit, cover2);
    }
    // Dither against banding on the long gradients.
    color += (hash(in.position.xy + fract(u.time)) - 0.5) / 255.0 * 1.6;
    return float4(saturate(color), 1);
}

struct Grain { float4 position [[position]]; float2 uv; float alpha; float shade; };

// Dust leaving the plate. Position depends only on sweep progress, so nothing is stored per grain.
vertex Grain grainVertex(uint vid [[vertex_id]], uint id [[instance_id]], constant Uniforms &u [[buffer(0)]]) {
    float2 corner = float2(vid & 1, vid >> 1) * 2 - 1;
    float h1 = hash(float2(id, 1.7)), h2 = hash(float2(id, 9.1)), h3 = hash(float2(id, 23.5)), h4 = hash(float2(id, 41.9));
    float born = h1 * 0.92;
    float age = (u.sweep * 1.10 - 0.04 - born) / min(0.10 + 0.22 * h3, 1.055 - born); // all gone by the end
    float alpha = 0;
    float2 pos = float2(-10);
    float grow = 1;
    if (age > 0 && age < 1 && u.sweep > 0.0001) {
        float a = h1 * 0.92 * 2 * M_PI_F;
        float r = sqrt(h2) * 0.97;
        float2 q = r * float2(sin(a), cos(a));
        float2 tangent = float2(cos(a), -sin(a)), outward = float2(sin(a), cos(a));
        float ease = 1 - pow(1 - age, 2.2);
        q += (tangent * (0.40 + 0.75 * h3) + outward * (0.12 + 0.70 * h4)) * ease;
        q += 0.06 * float2(sin(age * 9 + h2 * 40), cos(age * 7 + h4 * 40)) * age;
        q.y += 0.16 * age * age;
        pos = u.center + float2(q.x, -q.y) * u.radius;
        alpha = smoothstep(0.0, 0.10, age) * pow(1 - age, 1.6) * (0.35 + 0.5 * h4);
        grow = 1 + age * 1.5;
    }
    float px = (0.7 + 2.3 * h3 * h3) * grow * clamp(u.radius / 200, 0.5, 1.5);
    float2 p = (pos + corner * px) / u.size * 2 - 1;
    return { float4(p.x, -p.y, 0, 1), corner, alpha * u.fade, h2 };
}
fragment float4 grainFragment(Grain in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float a = smoothstep(1.0, 0.1, length(in.uv)) * in.alpha;
    float3 c = mix(float3(0.60, 0.54, 0.46), float3(0.80, 0.74, 0.65), in.shade);
    c = mix(c * 0.82, c * 1.1, u.dark);
    return float4(c * a, a);
}
"""#
