/// Every solid thing in the cube is a box with rounded edges, so one mesh and one pair of functions draw them all.
let cubeShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Scene {
    float4x4 view;        // world to clip
    float4x4 sunView;     // world to shadow map
    float4x4 toRoot, toInside; // world to the cube's own frame, where all boxes stand straight, and to that of the opened piece
    float4 eye;           // xyz
    float4 sun;           // xyz direction, w strength
    float4 sunColor;      // rgb, w strength of the room
    float4 rim;           // colour of polished edges and shells
    float4 paint;         // free part of the disk, w how full it is
    float4 deep, hot;     // light: edge and middle; deep.w pulse, hot.w dark look
    float4 sky[9];        // the room as it falls on dull surfaces
    float4 lampAt[4], lampX[4], lampY[4], lampInk[4]; // the room as polished surfaces mirror it
    float4 stage;         // part of the window that holds the cube: origin and size in pixels
    float4 window;        // size in pixels, z glow strength, w seed
    float4 skyTop, skyLow, skyGlow; // background, sRGB
};
struct Box {
    float4x4 place;
    float4 half_;         // xyz, w radius
    float4 ink;           // rgb, w kind: 0 shell, 1 disk, 2 tile, 3 ice, 4 layer
    float4 more;          // x faces that look inwards (bits), y light on the edge of the slit, z which side it comes from, w own light
    float4 mark;          // x which sign or -1, yzw its colour
    float4 cut;           // x how large the sign is, y how far from the middle; z first of the boxes near it, w how many
    float4 frame;         // x 1 when it belongs to the opened piece
};
struct Near { float4 at, half_; }; // what stands near, for contact shade
struct Lamp {
    float4x4 place;
    float4 size;          // xyz, w kind
    float4 at;            // xyz place in the slit, w height of the slit
    float4 act;           // x
};
struct Corner { packed_float3 side; packed_float3 n; float face; };

struct Solid {
    float4 pos [[position]];
    float3 p, n, w, wn;
    float3 r, rn;
    float4 s;
    uint face [[flat]];
    uint id [[flat]];
};

vertex Solid boxVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Corner* c [[buffer(0)]], constant Box* b [[buffer(1)]], constant Scene& s [[buffer(2)]]) {
    Corner k = c[v]; Box o = b[i]; Solid out;
    float r = o.half_.w; float3 n = float3(k.n), p = float3(k.side) * (o.half_.xyz - r) + n * r;
    float4 w = o.place * float4(p, 1);
    out.p = p; out.n = n; out.w = w.xyz; out.wn = (o.place * float4(n, 0)).xyz;
    out.pos = s.view * w; out.face = uint(k.face); out.id = i;
    float4x4 home = o.frame.x > 0.5 ? s.toInside : s.toRoot; float4 q = home * w; out.r = q.xyz; out.rn = (home * float4(out.wn, 0)).xyz;
    out.s = s.sunView * float4(w.xyz + normalize(out.wn) * 0.016, 1);
    return out;
}
struct Dark { float4 pos [[position]]; };
vertex Dark shadeVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Corner* c [[buffer(0)]], constant Box* b [[buffer(1)]], constant Scene& s [[buffer(2)]]) {
    Corner k = c[v]; Box o = b[i]; float r = o.half_.w;
    return { s.sunView * (o.place * float4(float3(k.side) * (o.half_.xyz - r) + float3(k.n) * r, 1)) };
}

static float smith(float nl, float nv, float a) { float a2 = a * a; return 0.5 / max(1e-5, nl * sqrt(a2 + (1 - a2) * nv * nv) + nv * sqrt(a2 + (1 - a2) * nl * nl)); }
static float ggx(float nh, float a) { float a2 = a * a, d = nh * nh * (a2 - 1) + 1; return a2 / (M_PI_F * d * d); }
static float3 fresnel(float3 f0, float vh) { return f0 + (1 - f0) * pow(1 - vh, 5); }
static float2 split(float rough, float nv) { const float4 c0 = float4(-1, -0.0275, -0.572, 0.022), c1 = float4(1, 0.0425, 1.04, -0.04); float4 r = rough * c0 + c1; float a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y; return float2(-1.04, 1.04) * a + r.zw; }
static float3 dull(constant Scene& s, float3 n) {
    return max(0, s.sky[0].rgb + s.sky[1].rgb * n.y + s.sky[2].rgb * n.z + s.sky[3].rgb * n.x + s.sky[4].rgb * n.x * n.y + s.sky[5].rgb * n.y * n.z + s.sky[6].rgb * (3 * n.z * n.z - 1) + s.sky[7].rgb * n.x * n.z + s.sky[8].rgb * (n.x * n.x - n.y * n.y));
}
// Soft lamps in the room, mirrored: the duller the surface, the softer their edges.
static float3 mirror(constant Scene& s, float3 r, float rough) {
    float3 c = s.lampInk[0].www * float3(0.397, 0.497, 0.737); float a = rough * rough;
    for (int i = 0; i < 4; i++) {
        float3 at = s.lampAt[i].xyz; float far = length(at), f = dot(r, at / far); if (f <= 0.05) continue;
        float3 hit = r * (far / f); float b = far * (0.015 + 1.9 * a), u = abs(dot(hit, s.lampX[i].xyz)), v = abs(dot(hit, s.lampY[i].xyz));
        float2 e = smoothstep(-b, b, float2(s.lampX[i].w - u, s.lampY[i].w - v));
        c = mix(c, s.lampInk[i].rgb, e.x * e.y);
    }
    return c;
}
// How much of the room a point sees past the other boxes.
static float contact(constant Near* b, int from, int count, float3 p, float3 n) {
    float lost = 0, share = 0.5;
    for (float h : { 0.05, 0.12, 0.24 }) {
        float3 q = p + n * h; float d = h;
        for (int i = from; i < from + count; i++) { float3 a = abs(q - b[i].at.xyz) - b[i].half_.xyz; d = min(d, length(max(a, 0)) + min(max(a.x, max(a.y, a.z)), 0.0)); }
        lost += share * (1 - max(0.0, d) / h); share *= 0.62;
    }
    return clamp(1 - lost, 0.0, 1.0);
}
static float lit(depth2d<float> map, float4 at) {
    constexpr sampler z(filter::linear, compare_func::less_equal, address::clamp_to_edge);
    float3 p = float3(at.x * 0.5 + 0.5, 0.5 - at.y * 0.5, at.z - 0.0012); float t = 1.7 / float(map.get_width()), sum = 0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) sum += (3 - abs(x)) * (3 - abs(y)) * map.sample_compare(z, p.xy + float2(x, y) * t, p.z);
    return sum / 81;
}
struct Skin { float3 base; float rough, metal, coat, coatRough; float3 own; };

static float3 shade(constant Scene& s, Skin k, float3 n, float3 v, float sunlit, float seen) {
    float nv = clamp(dot(n, v), 0.02, 1.0), nl = saturate(dot(n, s.sun.xyz)); float3 h = normalize(s.sun.xyz + v); float nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
    float rough = max(k.rough, 0.0525), a = rough * rough, ca = k.coatRough * k.coatRough; float3 f0 = mix(float3(0.04), k.base, k.metal), dif = k.base * (1 - k.metal), sun = s.sunColor.rgb * s.sun.w * nl * sunlit;
    float3 c = sun * (dif / M_PI_F + fresnel(f0, vh) * smith(nl, nv, a) * ggx(nh, a));
    float3 r = reflect(-v, n); float2 e = split(rough, nv);
    c += s.sunColor.w * (dull(s, n) * dif + mirror(s, r, rough) * (f0 * e.x + e.y));
    if (k.coat > 0) {
        float2 ce = split(k.coatRough, nv);
        float3 top = sun * fresnel(float3(0.04), vh) * smith(nl, nv, ca) * ggx(nh, ca) + s.sunColor.w * mirror(s, r, k.coatRough) * (0.04 * ce.x + ce.y);
        c = c * (1 - k.coat * fresnel(float3(0.04), nv).x) + top * k.coat;
    }
    return c * mix(1.0, seen, 0.78);
}

fragment float4 boxFragment(Solid in [[stage_in]], constant Box* b [[buffer(1)]], constant Scene& s [[buffer(2)]], constant Near* near [[buffer(3)]], depth2d<float> map [[texture(0)]], texture2d_array<float> signs [[texture(1)]]) {
    constant Box& o = b[in.id]; int kind = int(o.ink.w); float3 n = normalize(in.wn), v = normalize(s.eye.xyz - in.w);
    // fine polished edges, as on a machined part
    float3 e = smoothstep(0.038, 0.030, o.half_.xyz - abs(in.p)); float edge = kind == 2 || kind == 4 ? 0 : saturate(e.x + e.y + e.z - 1);
    bool inner = (uint(o.more.x) >> in.face) & 1;
    Skin k { o.ink.rgb, 0.42, 0, 0.35, 0.2, float3(0) };
    if (kind == 0 && inner) { k.base = mix(float3(0.0232, 0.1144, 0.7454), s.rim.rgb, edge); k.rough = 0.2; k.metal = 0.55; k.coat = 0.6; k.coatRough = 0; k.own = float3(0.737, 0.823, 1) * o.more.w * (1 - edge); }
    if (kind == 1) {
        float y = in.p.y / (2 * o.half_.y) + 0.5, full = s.paint.w; k.base = mix(k.base, s.paint.rgb, smoothstep(full - 0.004, full + 0.004, y)); k.rough = 0.26; k.coat = 0.8; k.coatRough = 0.1;
        k.own = float3(0.25, 0.75, 1.6) * smoothstep(0.012, 0.003, abs(y - full) * 2 * o.half_.y);
    }
    if (kind == 2) { k.rough = 0.38; k.coat = 0.5; k.coatRough = 0; k.own = float3(0.0284, 0.1746, 1) * o.more.w; }
    if (kind == 4) { k.rough = 0.26; k.coat = 0.8; k.coatRough = 0.1; k.own = float3(0.0284, 0.1746, 1) * o.more.w; }
    if (kind == 3) { k.rough = 0.15; k.coat = 1; k.coatRough = 0.06; }
    k.rough = mix(k.rough, 0.10, edge); k.metal = mix(k.metal, 0.55, edge);
    // what the light in the slit falls on
    if (o.more.y > 0) {
        float d = o.half_.y + (o.more.z > 0 ? in.p.y : -in.p.y), g = o.more.y * (0.75 * exp(-d * 20) + 0.4 * exp(-d * 6));
        k.base *= mix(float3(1), float3(0.10, 0.30, 1), min(1.0, g * 1.1)); k.own += float3(0.02, 0.16, 0.95) * g;
    }
    // A tight curve seen from afar would sparkle in single points: there the surface counts as duller.
    float3 du = dfdx(n), dv = dfdy(n); float bend = min(0.25, 0.5 * (dot(du, du) + dot(dv, dv)));
    k.rough = pow(pow(k.rough, 4) + bend, 0.25); if (k.coat > 0) k.coatRough = pow(pow(k.coatRough, 4) + bend, 0.25);
    float seen = contact(near, int(o.cut.z), int(o.cut.w), in.r, normalize(in.rn)), sun = dot(n, s.sun.xyz) > 0 ? lit(map, in.s) : 0;
    float3 c = shade(s, k, n, v, sun, seen) + k.own;
    // The sign of the section, cut into its outer faces. How fast it runs is asked before the edge of the sign, or a thin line would show there.
    if (o.mark.x >= 0 && !inner) {
        bool side = in.face < 2; float2 q = in.face == 4 ? in.p.xy : in.face == 0 ? float2(-in.p.z, in.p.y) : in.face == 1 ? float2(in.p.z, in.p.y) : in.face == 5 ? float2(-in.p.x, in.p.y) : float2(in.p.x, -in.p.z);
        float size = o.cut.x; if (kind == 3) { size = 0.6; if (in.face == 2) { q = float2(q.x - q.y, q.x + q.y) * 0.70711; size = 0.62; } } else q.x -= side ? o.cut.y : -o.cut.y;
        q = q / size; float2 dx = dfdx(q), dy = dfdy(q); if (all(abs(q) < 0.5) && (kind == 3 || in.face != 2)) {
            constexpr sampler t(filter::linear, mip_filter::linear, max_anisotropy(8)); float m = signs.sample(t, float2(q.x + 0.5, 0.5 - q.y), uint(o.mark.x), gradient2d(dx, dy)).r;
            c = mix(c, o.mark.yzw, m);
        }
    }
    float a = kind == 3 ? 0.8 : 1; return float4(c * a, a);
}

struct Glow { float4 pos [[position]]; float3 l, q, n; uint id [[flat]]; };
vertex Glow lampVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Corner* c [[buffer(0)]], constant Lamp* b [[buffer(1)]], constant Scene& s [[buffer(2)]]) {
    Corner k = c[v]; Lamp o = b[i]; Glow out; float3 l = float3(k.side) * 0.5; l.y += 0.5;
    out.l = l; out.q = o.at.xyz + l * o.size.xyz; out.n = float3(k.face < 2, k.face == 2 || k.face == 3, k.face > 3); out.pos = s.view * (o.place * float4(out.q, 1)); out.id = i; return out;
}
static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
fragment float4 lampFragment(Glow in [[stage_in]], constant Lamp* b [[buffer(1)]], constant Scene& s [[buffer(2)]]) {
    constant Lamp& o = b[in.id]; float kind = o.size.w, a = o.act.x, v = kind < 1.5 ? saturate(in.q.y / max(o.at.w, 0.001)) : in.l.y, h = 1 - abs(2 * v - 1);
    float3 c = mix(s.deep.rgb, s.hot.rgb, smoothstep(0.0, 0.8, h) * min(1.0, 0.25 + a * 0.75));
    if (kind > 0.5 && kind < 1.5) { float2 g = (in.n.y > 0.5 ? in.q.xz : float2(in.n.x > 0.5 ? in.q.z : in.q.x, in.q.y)) / 0.08, q = floor(g), f = abs(fract(g) - 0.5); c *= mix(0.5, 1.35, hash(q + floor(in.n.xy * 3))) * (1 - smoothstep(0.34, 0.48, max(f.x, f.y)) * 0.5); }
    return float4(c * a * s.deep.w, 1);
}

// ---------- the room behind, the glow and the last touch ----------
struct Page { float4 pos [[position]]; float2 uv; };
vertex Page pageVertex(uint v [[vertex_id]]) { float2 p = float2(v == 1 ? 3 : -1, v == 2 ? 3 : -1); return { float4(p, 1, 1), float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5) }; }
static float3 linear(float3 c) { return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045); }
static float3 coded(float3 c) { return select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308); }
static float3 room(constant Scene& s, float2 at) {
    float2 u = at / s.window.xy; float3 c = mix(s.skyTop.rgb, s.skyLow.rgb, u.y); float d = length((u - float2(0.5 + s.window.w, 0.485)) * float2(512, 340)) / 250;
    return linear(mix(c, s.skyGlow.rgb, s.skyGlow.w * saturate(1 - d)));
}
constexpr sampler smooth_(filter::linear, address::clamp_to_edge);
static float3 wide(texture2d<float> t, float2 uv) {
    float2 d = 1 / float2(t.get_width(), t.get_height()); float3 c = t.sample(smooth_, uv).rgb * 0.125;
    for (float x : { -1.0, 1.0 }) for (float y : { -1.0, 1.0 }) c += t.sample(smooth_, uv + float2(x, y) * d).rgb * 0.125 + t.sample(smooth_, uv + float2(x, y) * 2 * d).rgb * 0.03125;
    for (float x : { -2.0, 2.0 }) c += (t.sample(smooth_, uv + float2(x, 0) * d).rgb + t.sample(smooth_, uv + float2(0, x) * d).rgb) * 0.0625; return c;
}
fragment float4 smallFragment(Page in [[stage_in]], texture2d<float> t [[texture(0)]]) { return float4(wide(t, in.uv), 1); }
fragment float4 largeFragment(Page in [[stage_in]], texture2d<float> t [[texture(0)]]) {
    float2 d = 1 / float2(t.get_width(), t.get_height()); float3 c = t.sample(smooth_, in.uv).rgb * 4;
    for (float x : { -1.0, 1.0 }) { c += (t.sample(smooth_, in.uv + float2(x, 0) * d).rgb + t.sample(smooth_, in.uv + float2(0, x) * d).rgb) * 2; for (float y : { -1.0, 1.0 }) c += t.sample(smooth_, in.uv + float2(x, y) * d).rgb; }
    return float4(c / 16, 1);
}
static float3 neutral(float3 c) {
    const float s = 0.76, w = 0.15; float x = min(c.r, min(c.g, c.b)), o = x < 0.08 ? x - 6.25 * x * x : 0.04; c -= o; float p = max(c.r, max(c.g, c.b)); if (p < s) return c;
    float d = 1 - s, q = 1 - d * d / (p + d - s); c *= q / p; return mix(c, float3(q), 1 - 1 / (w * (p - q) + 1));
}
static float3 finish(float3 c) { return coded(saturate(neutral(c))); }
static float grain(float2 p) { return (hash(p) + hash(p.yx + 7.3) - 1) / 255; }
// The room with the glow on it, at half the size and in ten bits: drawn again only when something moves.
fragment float4 roomFragment(Page in [[stage_in]], constant Scene& s [[buffer(2)]], texture2d<float> glow [[texture(1)]]) { return float4(finish(room(s, in.uv * s.window.xy) + glow.sample(smooth_, in.uv).rgb * s.window.z), 1); }
// The part of the glow picture that the cube lies on.
fragment float4 brightFragment(Page in [[stage_in]], constant Scene& s [[buffer(2)]], texture2d<float> t [[texture(0)]]) {
    float2 uv = (in.uv * s.window.xy - s.stage.xy) / s.stage.zw; if (any(uv < 0) || any(uv > 1)) return float4(0, 0, 0, 1);
    float3 c = wide(t, uv); return float4(min(c, 8.0) * smoothstep(1.05, 1.30, dot(c, float3(0.299, 0.587, 0.114))), 1);
}
fragment float4 aroundFragment(Page in [[stage_in]], texture2d<float> around [[texture(2)]]) { return float4(around.sample(smooth_, in.uv).rgb + grain(in.pos.xy), 1); }
// In the panel of the menu bar the cube stands on what is there already: what it hides, and the light it adds. Towards the edges of the picture that light fades.
fragment float4 looseFragment(Page in [[stage_in]], constant Scene& s [[buffer(2)]], texture2d<float> t [[texture(0)]], texture2d<float> glow [[texture(1)]]) {
    float2 uv = in.pos.xy / s.window.xy, e = smoothstep(0.0, 0.16, min(uv, 1 - uv)); float4 c = t.read(uint2(in.pos.xy)); float3 ground = room(s, in.pos.xy);
    float3 all = finish(c.rgb + ground * (1 - c.a) + glow.sample(smooth_, uv).rgb * (s.window.z * s.deep.w * e.x * e.y));
    return float4(max(0, all - finish(ground) * (1 - c.a)), c.a);
}
fragment float4 lastFragment(Page in [[stage_in]], constant Scene& s [[buffer(2)]], texture2d<float> t [[texture(0)]], texture2d<float> glow [[texture(1)]], texture2d<float> around [[texture(2)]]) {
    float2 uv = in.pos.xy / s.window.xy; float4 c = t.read(uint2(in.pos.xy - s.stage.xy)); if (c.a == 0) return float4(around.sample(smooth_, uv).rgb + grain(in.pos.xy), 1);
    return float4(finish(c.rgb + room(s, in.pos.xy) * (1 - c.a) + glow.sample(smooth_, uv).rgb * (s.window.z * s.deep.w)) + grain(in.pos.xy), 1);
}
"""
