/// The history of the disk as abr silk, the way it is really made: warp threads are dyed before weaving, and because no thread lies
/// quite where it should, every motif gets a feathered edge along the thread. Time runs along the warp, so what is not woven yet
/// is bare thread, stretched to the beam where the disk is full.
let ribbonShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 size;
    float scale, dark;
    float4 cloth;      // left, top, right, bottom of the finished cloth
    float pitch;       // width of a day
    float days;
    float woven;       // days woven so far
    float beam;        // where the disk is full; below zero there is none
    float reach;       // where the threads end without one
    float time, sway;
    float pick, picked;
    float lit, hush;
    float seam;        // days before this one were traced from the dates of files
    float4 glaze, accent;
    float2 light;      // where the pointer is, shares of the view
    float edge;        // width of the woven border
    float count;       // stitches kept for a day, each way
};
struct Stitch { float from, to, color, flag; };

struct Full { float4 position [[position]]; };
vertex Full ribbonVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2 - 1, 0, 1) };
}

static float hash(float n) { return fract(sin(n * 127.1 + 11.7) * 43758.5453); }
static float noise(float x, float seed) {
    float i = floor(x), f = fract(x);
    f = f * f * (3 - 2 * f);
    return mix(hash(i + seed * 57.0), hash(i + 1 + seed * 57.0), f);
}
// Cloth hangs in soft folds. x is the lift, y the slope.
static float2 fold(float x, constant Uniforms &u) {
    float a = x * 0.0125 + 0.6 + u.time * 0.9, b = x * 0.0047 + 2.1 - u.time * 0.5;
    return float2(2.2 * sin(a) + 2.6 * sin(b), 0.62 * cos(a) + 0.38 * cos(b));
}
// Half the width of a motif at a share of its height: a cypress, full below and drawn out to a tip.
static float cypress(float t) {
    if (t >= 1) return -1;
    float body = sqrt(max(0.0, 1 - t)) * (0.80 + 0.34 * t);
    float foot = smoothstep(-0.10, 0.10, t);
    return body * mix(0.72, 1.0, foot);
}

// The dyed colour at a place of the cloth, in points from its lower left corner of the field.
static float3 dye(float x, float y, float high, float row, constant Uniforms &u, constant Stitch *came, constant Stitch *went, constant float4 *colors, constant float4 *marks, float3 ivory) {
    // A thread is displaced as a whole, and threads tied in one bundle move together.
    float slip = (hash(floor(row / 4) + 3) - 0.5) * 2.6 + (hash(row) - 0.5) * 2.2;
    float at = (x + slip) / u.pitch;
    int day = int(floor(at));
    float3 ground = ivory;
    if (day < 0 || day >= int(u.days)) return ground;
    float4 mark = marks[day];
    float side = abs(fract(at) - 0.5) * u.pitch, wide = u.pitch * 0.5;
    // Weeks: a pale line on every Monday, and between two of them a tone-on-tone medallion, only as strong as damask.
    float week = (float(day) - mark.y + fract(at)) * u.pitch / (7 * u.pitch), rise = y / high - 0.5;
    float ring = abs(week - 0.5) * 2 + abs(rise) * 2 * (1 - 0.25 * cos(rise * 6.283));
    float weave = max(smoothstep(0.05, 0.0, abs(ring - 0.80) - 0.030), max(smoothstep(0.05, 0.0, abs(ring - 0.60) - 0.012), smoothstep(0.06, 0.0, ring - 0.34) * smoothstep(0.0, 0.05, ring - 0.16)));
    ground = mix(ground, ground * float3(0.948, 0.930, 0.896), weave);
    float line = fract(at) * u.pitch;
    if (mark.x > 0.5) ground = mix(ground, ground * float3(0.93, 0.905, 0.86), 1 - smoothstep(0.5, 1.4, abs(line - 0.4)));

    // Motifs open just behind the weaver.
    float grown = smoothstep(0.0, 1.0, (u.woven - float(day) - 0.4) / 4.0);
    grown = 1 - pow(1 - grown, 2.2);
    float3 c = ground;
    float soft = 0.75 + 0.5 * hash(row + float(day) * 7);
    int n = int(u.count);
    for (int way = 0; way < 2; way++) {
        constant Stitch *all = way == 0 ? came : went;
        float h = way == 0 ? y : high - y;
        for (int k = n - 1; k >= 0; k--) {
            Stitch s = all[day * n + k];
            if (s.to <= s.from) continue;
            float tall = max(2.0, s.to * high * grown);
            float half_ = cypress(h / tall) * wide * 0.94;
            if (half_ <= 0) continue;
            float cover = smoothstep(-soft, soft, half_ - side);
            float3 ink = colors[int(s.color)].rgb;
            float quiet = u.hush * (abs(s.color - u.lit) < 0.5 ? 0.0 : 0.80);
            if (way == 1) {
                // What is gone leaves only its outline and a tint.
                float rim = 1 - smoothstep(0.7, 1.9, abs(half_ - side - 0.9));
                float3 pale = mix(ivory, ink, 0.20 + 0.62 * rim);
                c = mix(c, mix(pale, ivory, quiet), cover);
            } else {
                // Dye runs thinner towards the tip and along the edge.
                float3 tone = mix(ink, ink * 1.10 + 0.03, h / tall);
                tone = mix(tone, mix(ivory, ink, 0.72), (1 - smoothstep(0.6, 2.6, half_ - side)) * 0.45);
                c = mix(c, mix(tone, ivory, quiet), cover);
            }
        }
    }
    // Days known only from the dates of files are woven thinner.
    if (float(day) < u.seam) c = mix(c, ground, step(2.5, fmod(row, 4.0)) * 0.34);
    // The other days step back from the one that is picked.
    float away = u.picked * (abs(float(day) - u.pick) < 0.5 ? 0.0 : 1.0);
    return mix(c, mix(c, ivory, 0.60), away);
}

// Border woven on small squares, like stitched jiyak.
static float3 border(float x, float y, float edge, constant Uniforms &u, float3 ivory) {
    float2 cell = float2(floor(x / 1.5), floor(y / 1.5));
    float rows = floor(edge / 1.5);
    float k = fmod(cell.x, 12.0), up = abs(k - 6);
    float3 c = u.glaze.rgb;
    float v = cell.y;
    if (v == 0 || v == rows - 1) return u.glaze.rgb * 0.72;
    float tooth = floor((rows - 2) * (1 - up / 6.0));
    if (v <= tooth) c = ivory * 0.97;
    if (v <= tooth - 2) c = u.accent.rgb;
    return c;
}

fragment float4 ribbonFragment(Full in [[stage_in]], constant Uniforms &u [[buffer(0)]], constant Stitch *came [[buffer(1)]], constant Stitch *went [[buffer(2)]],
                               constant float4 *colors [[buffer(3)]], constant float4 *marks [[buffer(4)]]) {
    float2 p = in.position.xy / u.scale;
    float px = 1 / u.scale;
    float2 f = fold(p.x, u);
    float left = u.cloth.x, right = u.cloth.z, front = left + min(u.woven, u.days) * u.pitch;
    front = min(front, right);
    float3 ivory = mix(float3(0.955, 0.950, 0.938), float3(0.905, 0.900, 0.890), u.dark);
    float2 q = float2(p.x, p.y - f.x);
    float top = u.cloth.y, bottom = u.cloth.w, high = bottom - top;
    const float strand = 2;

    float3 color = 0;
    float alpha = 0;

    // Soft shadow under the cloth.
    float2 away = float2(max(max(left + 3 - p.x, p.x - (front - 5)), 0.0), max(max(top + 14 - q.y, q.y - (bottom + 7)), 0.0));
    float shade = exp(-dot(away, away) / 70) * mix(0.20, 0.55, u.dark);
    alpha = shade;

    // Loose warp: every thread that is not woven yet.
    float end = u.beam > 0 ? u.beam : u.reach;
    if (p.x > front - 6 && p.x < end) {
        float t = clamp((p.x - front) / max(1.0, end - front), 0.0, 1.0);
        float slack = sin(M_PI_F * t);
        float lift = f.x * (1 - smoothstep(0.0, 0.9, t));
        const float gap = 4;
        float y0 = p.y - lift, best = 0, tone = 0;
        float base = floor((y0 - top) / gap);
        for (float j = base - 2; j <= base + 2; j++) {
            float rest = top + (j + 0.5) * gap;
            if (rest < top || rest > bottom) continue;
            float hang = slack * (1.6 * (hash(j + 40) - 0.35) + u.sway * 3.2 * sin(u.time * (5 + 3 * hash(j)) + j * 1.7 + p.x * 0.02));
            float d = abs(y0 - rest - hang);
            float cover = 1 - smoothstep(0.42 - px * 0.5, 0.42 + px * 0.6, d);
            if (cover > best) { best = cover; tone = hash(j + 9); }
        }
        if (u.beam <= 0) best *= 1 - smoothstep(0.15, 1.0, t);
        float3 yarn = mix(mix(float3(0.66, 0.59, 0.47), float3(0.78, 0.71, 0.58), tone), mix(float3(0.58, 0.54, 0.48), float3(0.74, 0.70, 0.62), tone), u.dark);
        // Near the cloth the threads carry the colours of its border.
        float rim = min(p.y - top, bottom - p.y);
        yarn = mix(yarn, mix(u.glaze.rgb, float3(1), 0.12 + 0.25 * u.dark), (1 - smoothstep(u.edge - 3, u.edge + 1, rim)) * 0.8);
        color = mix(color * alpha, yarn, best);
        alpha = best + alpha * (1 - best);
        color /= max(alpha, 1e-4);
    }

    // The cloth.
    float row = floor((q.y - top) / strand);
    float ragged = hash(row + 71) * 2.2;
    float inside = smoothstep(-px, px, min(q.y - top, bottom - q.y)) * smoothstep(-px, px, front - ragged - p.x) * smoothstep(-px, px, p.x - left);
    if (inside > 0) {
        float x = p.x - left, y = bottom - u.edge - (top + (row + 0.5) * strand), field = high - 2 * u.edge;
        float3 c;
        if (q.y < top + u.edge) c = border(x, q.y - top, u.edge, u, ivory);
        else if (q.y > bottom - u.edge) c = border(x, bottom - q.y, u.edge, u, ivory);
        else c = dye(x, y, field, row, u, came, went, colors, marks, ivory);
        // Silk: round threads, streaks along them, folds and a light that follows the pointer.
        float round_ = abs(fract((q.y - top) / strand) - 0.5) * 2;
        float streak = noise(x / 26 + hash(row) * 40, row) - 0.5;
        c *= 1 - 0.085 * round_ * round_ + 0.055 * streak;
        float slope = f.y;
        c *= 1 + 0.075 * slope;
        float gloss = exp(-pow((slope - 0.78 + (u.light.x - 0.5) * 0.5) * 3.6, 2.0)) * (0.62 + 0.76 * (streak + 0.5));
        c += gloss * (0.075 - 0.03 * u.dark) * (0.55 + 0.45 * sin(3.14159 * clamp((q.y - top) / high, 0.0, 1.0)));
        // The newest wefts still catch the light.
        float fresh = (1 - smoothstep(0.0, 26.0, front - p.x)) * (1 - step(u.days, u.woven));
        c += fresh * 0.10;
        // The left end is wound on a roller.
        float roll = clamp((p.x - left) / 11, 0.0, 1.0), bow = 1 - 2 * roll;
        if (roll < 1) c *= 0.60 + 0.42 * sqrt(max(0.0, 1 - bow * bow));
        c *= 1 - 0.30 * exp(-pow(max(0.0, p.x - left - 11) / 4.5, 2.0)) * step(1.0, roll);
        color = mix(color * alpha, c, inside);
        alpha = inside + alpha * (1 - inside);
        color /= max(alpha, 1e-4);
    }

    // The beam, where the thread runs out.
    if (u.beam > 0) {
        const float wide = 5;
        float2 b = float2(p.x - u.beam, p.y - (top + bottom) * 0.5);
        float tall = high * 0.5 + 9;
        float2 cap = abs(b) - float2(0, tall - wide);
        float d = length(float2(b.x, max(cap.y, 0.0))) - wide;
        float s = exp(-pow(max(0.0, length(float2(b.x - 3, max(abs(b.y - 5) - tall + wide, 0.0))) - wide) / 6, 2.0)) * mix(0.22, 0.5, u.dark);
        color = color * alpha * (1 - s);
        alpha = s + alpha * (1 - s);
        color /= max(alpha, 1e-4);
        float body = smoothstep(px, -px, d);
        float n = b.x / wide;
        float3 wood = u.glaze.rgb * (0.42 + 0.60 * sqrt(max(0.0, 1 - n * n)) - 0.25 * n);
        wood += float3(0.20, 0.15, 0.16) * exp(-pow((n + 0.38) * 4.2, 2.0));
        // Turned rings near both ends.
        float ring = min(abs(abs(b.y) - (high * 0.5 + 2)), abs(abs(b.y) - (high * 0.5 - 3)));
        wood = mix(wood, u.accent.rgb * (0.75 + 0.5 * sqrt(max(0.0, 1 - n * n))), 1 - smoothstep(0.7, 1.2, ring));
        color = mix(color * alpha, wood, body);
        alpha = body + alpha * (1 - body);
        color /= max(alpha, 1e-4);
    }
    return float4(saturate(color) * alpha, alpha);
}
"""
