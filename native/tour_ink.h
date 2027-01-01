// What the tour is painted with, for the graphics card: clear water, the ink
// that falls into it and the glass that floats in front. The ink is a real
// fluid: it carries itself along, is heavier than the water, curls and settles.
// All in points, from the top left, and points per second.
//
// a[0] width, height, pixels per point, seconds
// a[1] where everything goes back to (x, y), how far it is seen from there, how
//      dark the desktop is
// a[2] how deep the ink looks, how much two pieces run together, the same with
//      the notch, how much of the V there is
// a[3] the notch: center x, half its width, its height, its roundness
// a[4] where the black of the notch ends, the surface of the water, how long ago
//      the drop broke it (less than 0: not yet), how strongly all goes back
// a[5] the middle of the V (x, y), how wide the bend of the glass is, down to
//      where the water is still clear
// a[6…11] each piece: center, half its size; roundness, turn, whether it is
//      there and how much it is darkened for the words on it
// a[12…14] how each piece moves (x, y), the cosine and the sine of its turn
// a[15] the pointer (x, y) and how it moves (x, y)
// a[16…21] each jet: center, radius, ink per second; how it moves (x, y)
// a[22] seconds of this step, points per cell of the water, whether it is still,
//      seconds since the last step
// a[23] where the glass and its shadow end: left, top, right, bottom
// a[24] where a voice speaks from (x, y), how far its waves get between two of
//      its levels (0: nobody speaks), and where in a wave it is
// a[25…28] how long ago the last level was taken, from 0 to 1, and how loud the
//      voice was, the newest first: fifteen of them
// a[29] the drops beside the bar of the launcher: center x of each, and y
// a[30] how big each is (0: not there), and how much they run together
//
// What is wide is worked out once, on few cells, and what is thin at every
// pixel: "drift" the noises, "veils" and "dye" the ink as it is seen, and
// "water" only the surface and the glass, reading the rest.
#define INK(...) #__VA_ARGS__
static const char *const VLAD_INK = "#include <metal_stdlib>\nusing namespace metal;\n" INK(
struct Look { float4 a[31]; };

constexpr sampler soft(coord::normalized, address::clamp_to_edge, filter::linear);

static float box(float2 p, float4 b, float r, float2 turn) {
    p -= b.xy;
    p = float2(turn.x * p.x + turn.y * p.y, turn.x * p.y - turn.y * p.x);
    float2 q = abs(p) - b.zw + r;
    return length(max(q, 0.0f)) + min(max(q.x, q.y), 0.0f) - r;
}

static float join(float a, float b, float k) {
    if (k < 0.01f) return min(a, b);
    float h = max(k - abs(a - b), 0.0f) / k;
    return min(a, b) - h * h * k * 0.25f;
}

static float piece(float2 p, constant Look &u, int i) {
    float4 b = u.a[6 + 2 * i], m = u.a[7 + 2 * i];
    return m.z > 0.5f ? box(p, b, min(m.x, min(b.z, b.w)), u.a[12 + i].zw) : 1e5f;
}

// The V of the icon, in the units of tools/icon.m and with the same numbers: its
// right half, and the drop where the wings cross.
static float2 drawn(float2 p, constant Look &u) {
    p = (p - u.a[5].xy) * 93 / u.a[7].x;
    return float2(abs(p.x), p.y + 513);
}

static float wings(float2 p, constant Look &u) {
    const float2 to[8] = {float2(0, 526), float2(20, 526), float2(56, 436), float2(82, 512), float2(196, 330), float2(310, 262), float2(68.5f, 705.3f), float2(0, 668)};
    p = drawn(p, u);
    float d = 1e9f, side = 1;
    for (int i = 0; i < 8; i++) {
        float2 a = to[i], e = to[(i + 7) % 8] - a, w = p - a;
        // No edge where both halves meet, nor where the foot begins.
        if (i > 0 && i < 7) {
            float2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.f, 1.f);
            d = min(d, dot(b, b));
        }
        bool over = p.y >= a.y, under = p.y < a.y + e.y, left = e.x * w.y > e.y * w.x;
        if (over == under && under == left) side = -side;
    }
    d = side * sqrt(d);
    // The foot, round from where the outer side touches it.
    float2 c = p - float2(0, 668);
    if (c.y * 68.5f > c.x * 37.3f) d = length(c) - 78;
    return d * u.a[7].x / 93;
}

static float tear(float2 p, constant Look &u) {
    p = drawn(p, u);
    float t = (p.y - 540) / 106.9f;
    float d = t < 0 ? length(p - float2(0, 540)) : t < 1 ? (p.x - 47.5f * mix(t, t * t * (3 - 2 * t), .3f)) * .92f : length(p - float2(0, 668)) - 52;
    return d * u.a[7].x / 93;
}

// The drops of the launcher, one beside the other.
static float drops(float2 p, constant Look &u) {
    float4 x = u.a[29], r = u.a[30];
    if (r.x < 1) return 1e5f;
    float3 d = float3(length(p - x.xw) - r.x, r.y < 1 ? 1e5f : length(p - x.yw) - r.y, r.z < 1 ? 1e5f : length(p - x.zw) - r.z);
    return join(join(d.x, d.y, r.w), d.z, r.w);
}

static float pieces(float2 p, constant Look &u) {
    float d = join(piece(p, u, 0), piece(p, u, 1), u.a[2].y);
    if (u.a[2].w > .001f) d = mix(d, wings(p, u), u.a[2].w);
    if (u.a[30].x >= 1) d = join(d, drops(p, u), u.a[30].w);
    return join(d, piece(p, u, 2), u.a[2].z);
}

static float solid(float2 p, constant Look &u) {
    float4 n = u.a[3];
    return join(pieces(p, u), box(p, float4(n.x, 0, n.y, n.z), n.w, float2(1, 0)), u.a[2].z);
}

static float hash(float2 p) { return fract(sin(dot(p, float2(127.1f, 311.7f))) * 43758.5453f); }

static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}

static float clouds(float2 p) { return noise(p) * .55f + noise(p * 2.1f + 9.2f) * .29f + noise(p * 4.3f + 3.7f) * .16f; }

// How high a wave of the voice stands here: it left when the voice was as loud as
// it is, and dies away as it goes.
static float voice(float2 p, constant Look &u) {
    float4 from = u.a[24];
    if (from.z <= 0) return 0;
    float far = length(p - from.xy) / from.z, n = far + 1 - u.a[25].x;
    if (n >= 14) return 0;
    int i = int(max(n, 0.f)) + 1;
    float loud = mix(u.a[25 + i / 4][i % 4], u.a[25 + (i + 1) / 4][(i + 1) % 4], fract(max(n, 0.f)));
    return loud * sin(far * 5.2f - from.w) / (1 + far * .22f) * smoothstep(14.f, 9.f, n);
}

// All the noise that is wider than a cell of it, for whoever reads it after: how
// the veils of ink are bent, and the light in the water and the clouds of what
// has settled.
kernel void drift(texture2d<float, access::write> bent [[texture(0)]], texture2d<float, access::write> mist [[texture(1)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 p = (float2(at) + .5f) / float2(bent.get_width(), bent.get_height()) * u.a[0].xy;
    float t = u.a[0].w;
    bent.write(float4((float2(noise(p / 38 + t * .05f), noise(p / 38 + 31 - t * .04f)) - .5f) * 26,
                      (float2(noise(p / 74 + 11 - t * .04f), noise(p / 74 + 53 + t * .03f)) - .5f) * 58), at);
    float ray = noise(float2((p.x + p.y * .32f) / 130 + t * .05f, t * .11f)) + .5f * noise(float2((p.x + p.y * .32f) / 52 - t * .07f, 4 + t * .13f));
    mist.write(float4(ray, noise(p / 300 + float2(t * .02f, t * .03f)) * .8f + noise(p / 120 + float2(5.1f, t * .04f)) * .2f, clouds(p / 140 + float2(-t * .02f, 7.3f)), voice(p, u)), at);
}

// ---- the fluid ----

// Moves the water with itself, and with what falls, what floats and the pointer.
kernel void flow(texture2d<float> from [[texture(0)]], texture2d<float> ink [[texture(1)]], texture2d<float> curl [[texture(2)]],
                 texture2d<float, access::write> to [[texture(3)]], constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 many = float2(to.get_width(), to.get_height()), uv = (float2(at) + .5f) / many, size = u.a[0].xy, p = uv * size, one = 1 / many;
    float dt = u.a[22].x, cell = u.a[22].y, t = u.a[0].w;
    float2 v = from.sample(soft, uv).xy;
    v = from.sample(soft, uv - v * dt / size).xy;
    // Ink is heavier than water, and water holds it back: it sinks in threads. When
    // the notch drinks it, neither is in the way.
    float here = ink.sample(soft, uv).x, free = 1 - saturate(u.a[4].w / 5200);
    v.y += min(here, 1.6f) * 2200 * free * dt;
    // What the grid smooths out, given back: the small curls are the ink.
    float l = abs(curl.sample(soft, uv - float2(one.x, 0)).x), r = abs(curl.sample(soft, uv + float2(one.x, 0)).x);
    float a = abs(curl.sample(soft, uv - float2(0, one.y)).x), b = abs(curl.sample(soft, uv + float2(0, one.y)).x);
    float2 g = float2(r - l, b - a);
    g /= length(g) + 1e-3f;
    v += float2(g.y, -g.x) * curl.sample(soft, uv).x * cell * 3 * dt;
    // It never stays quite still.
    float2 q = p / 150 + float2(0, t * .05f);
    float e = .05f;
    float2 idle = float2(noise(q + float2(0, e)) - noise(q - float2(0, e)), noise(q - float2(e, 0)) - noise(q + float2(e, 0))) / e;
    v += idle * dt * (5 * smoothstep(0.f, .3f, here) + 26 * smoothstep(0.f, .25f, here) * smoothstep(1.f, .5f, here));
    for (int i = 0; i < 3; i++) {
        float4 j = u.a[16 + 2 * i], w = u.a[17 + 2 * i];
        if (j.w <= 0) continue;
        float2 away = p - j.xy;
        // Uneven, or it would fall like a drawing of itself.
        float rough = .55f + .9f * noise(float2(away.x / (j.z * .42f) + 3.1f, t * 1.6f));
        v = mix(v, w.xy * rough, smoothstep(j.z, j.z * .35f, length(away)));
    }
    for (int i = 0; i < 3; i++) {
        float d = piece(p, u, i);
        v = mix(v, clamp(u.a[12 + i].xy, -900.f, 900.f), smoothstep(14.f, -4.f, d) * min(1.f, dt * 9));
    }
    // A voice pushes it away, more this way than that, and it curls.
    if (u.a[24].z > 0) {
        float2 away = p - u.a[24].xy;
        float gone = length(away);
        float2 to = away / max(gone, 1.f);
        v += to * u.a[25].y * 760 * exp(-gone / (u.a[24].z * 3.4f)) * (noise(to * 2.6f + t * .8f) - .3f) * dt;
    }
    float2 hand = u.a[15].zw, off = p - u.a[15].xy;
    v += hand * exp(-dot(off, off) / 2600) * min(1.f, dt * 7);
    // At the end the notch drinks it.
    float2 home = u.a[1].xy - p;
    v += home / (length(home) + 60) * u.a[4].w * dt;
    v *= 1 - mix(.32f, 3.0f, free) * dt;
    if (at.x == 0 || at.x == uint(many.x) - 1) v.x = 0;
    if (at.y == 0 || at.y == uint(many.y) - 1) v.y = 0;
    to.write(float4(v, 0, 0), at);
}

static float2 near(texture2d<float> t, int2 p) { return t.read(uint2(clamp(p, int2(0), int2(t.get_width(), t.get_height()) - 1))).xy; }

kernel void turns(texture2d<float> v [[texture(0)]], texture2d<float, access::write> curl [[texture(1)]], texture2d<float, access::write> gap [[texture(2)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    int2 p = int2(at);
    float2 l = near(v, p - int2(1, 0)), r = near(v, p + int2(1, 0)), a = near(v, p - int2(0, 1)), b = near(v, p + int2(0, 1));
    float per = .5f / u.a[22].y;
    curl.write(float4((r.y - l.y - b.x + a.x) * per), at);
    gap.write(float4((r.x - l.x + b.y - a.y) * per), at);
}

kernel void press(texture2d<float> from [[texture(0)]], texture2d<float> gap [[texture(1)]], texture2d<float, access::write> to [[texture(2)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    int2 p = int2(at);
    float all = near(from, p - int2(1, 0)).x + near(from, p + int2(1, 0)).x + near(from, p - int2(0, 1)).x + near(from, p + int2(0, 1)).x;
    to.write(float4((all - gap.read(at).x * u.a[22].y * u.a[22].y) * .25f), at);
}

// Water is neither made nor lost.
kernel void even(texture2d<float> v [[texture(0)]], texture2d<float> push [[texture(1)]], texture2d<float, access::write> to [[texture(2)]],
                 constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    int2 p = int2(at);
    float2 d = float2(near(push, p + int2(1, 0)).x - near(push, p - int2(1, 0)).x, near(push, p + int2(0, 1)).x - near(push, p - int2(0, 1)).x);
    to.write(float4(v.read(at).xy - d * .5f / u.a[22].y, 0, 0), at);
}

// Read between its cells without blurring it: the thin threads have to last.
static float sharp(texture2d<float> t, float2 uv) {
    float2 many = float2(t.get_width(), t.get_height()), p = uv * many - .5f, i = floor(p), f = p - i;
    // Never out of what is around it; and where there is nothing, nothing to do.
    float4 near = t.gather(soft, (i + 1) / many);
    float least = min(min(near.x, near.y), min(near.z, near.w)), most = max(max(near.x, near.y), max(near.z, near.w));
    if (most <= 0) return 0;
    float2 w0 = f * (-.5f + f * (1 - .5f * f)), w1 = 1 + f * f * (-2.5f + 1.5f * f), w2 = f * (.5f + f * (2 - 1.5f * f)), w3 = f * f * (-.5f + .5f * f);
    float2 w12 = w1 + w2, c = (i + .5f + w2 / w12) / many, a = (i - .5f) / many, b = (i + 2.5f) / many;
    float sum = t.sample(soft, float2(c.x, a.y)).x * w12.x * w0.y + t.sample(soft, float2(a.x, c.y)).x * w0.x * w12.y + t.sample(soft, c).x * w12.x * w12.y
              + t.sample(soft, float2(b.x, c.y)).x * w3.x * w12.y + t.sample(soft, float2(c.x, b.y)).x * w12.x * w3.y;
    float all = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return clamp(sum / all, least, most);
}

// The ink goes where the water takes it.
kernel void carry(texture2d<float> from [[texture(0)]], texture2d<float> v [[texture(1)]], texture2d<float> mist [[texture(2)]], texture2d<float, access::write> to [[texture(3)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 uv = (float2(at) + .5f) / float2(to.get_width(), to.get_height()), size = u.a[0].xy, p = uv * size;
    float dt = u.a[22].x, t = u.a[0].w, still = u.a[22].z;
    float2 way = v.sample(soft, uv).xy;
    way = v.sample(soft, uv - way * dt * .5f / size).xy;
    // To and fro, as each wave goes by.
    if (u.a[24].z > 0) way += (p - u.a[24].xy) / max(length(p - u.a[24].xy), 1.f) * mist.sample(soft, uv).w * 130;
    float ink = still > .5f ? from.sample(soft, uv).x : sharp(from, uv - way * dt / size);
    for (int i = 0; i < 3; i++) {
        float4 j = u.a[16 + 2 * i];
        if (j.w <= 0) continue;
        float2 away = p - j.xy;
        if (dot(away, away) >= j.z * j.z) continue;
        ink += j.w * dt * smoothstep(j.z, j.z * .5f, length(away)) * (.35f + 1.3f * noise(float2(away.x / (j.z * .42f) + 3.1f, t * 1.6f)));
    }
    // What has settled: it comes up with every step, with an edge of clouds.
    float2 edge = still > .5f ? float2(.5f) : mist.sample(soft, uv).yz;
    float y = p.y - u.a[5].w, rough = edge.x;
    // It gathers first under where the drop falls, and spreads to the sides.
    float side = (p.x - u.a[1].x) / size.x;
    float depth = y + (rough - .5f) * size.y * .10f - smoothstep(size.y * .58f, size.y * 1.05f, u.a[5].w) * side * side * size.y * 2.2f;
    float full = smoothstep(0.f, size.y * .030f, depth) * (.95f + .25f * edge.y);
    ink += max(full - ink, 0.f) * min(1.f, dt * (still > .5f ? 9.f : 6.f));
    // And over it, it thins out little by little.
    ink *= 1 - min(1.f, dt * .10f) * smoothstep(0.f, -size.y * .12f, y);
    to.write(float4(clamp(ink, 0.f, 3.5f)), at);
}

// ---- what is seen ----

// The water is as deep as the screen is wide, and the ink folds inside it: what
// is seen is several sheets of the same cloud, one behind the other.
// Between two steps of the water, it is as far as it will have gone.
kernel void veils(texture2d<float> ink [[texture(0)]], texture2d<float> v [[texture(1)]], texture2d<float> bent [[texture(2)]], texture2d<float, access::write> to [[texture(3)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 uv = (float2(at) + .5f) / float2(to.get_width(), to.get_height()), size = u.a[0].xy;
    float4 far = bent.sample(soft, uv) * (1 - u.a[22].z);
    if (u.a[22].w > 0) uv -= v.sample(soft, uv).xy * u.a[22].w / size;
    to.write(float4(ink.sample(soft, uv).x * .50f + ink.sample(soft, uv + far.xy / size).x * .30f + ink.sample(soft, uv + far.zw / size).x * .26f), at);
}

kernel void dye(texture2d<float> veils [[texture(0)]], texture2d<float> mist [[texture(1)]], texture2d<float, access::write> to [[texture(2)]],
                constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 size = u.a[0].xy, uv = (float2(at) + .5f) / float2(to.get_width(), to.get_height()), p = uv * size;
    // Clear water, lit from above, with the light moving through it.
    float2 c = (uv - float2(.5f, .30f)) * float2(size.x / size.y, 1);
    float3 water = mix(float3(.965f, .957f, .945f), float3(.800f, .784f, .772f), smoothstep(.10f, 1.10f, length(c)));
    float4 light = mist.sample(soft, uv);
    water += (light.x - .75f) * .045f * smoothstep(.95f, .0f, uv.y);
    // What is under a wave is seen out of its place.
    float2 out = 0;
    if (u.a[24].z > 0) {
        out = (p - u.a[24].xy) / max(length(p - u.a[24].xy), 1.f);
        uv += out * light.w * 15 / size;
    }
    float d = veils.sample(soft, uv).x;
    float2 e = 4.6f / size;
    float2 g = float2(veils.sample(soft, uv + float2(e.x, 0)).x - veils.sample(soft, uv - float2(e.x, 0)).x,
                      veils.sample(soft, uv + float2(0, e.y)).x - veils.sample(soft, uv - float2(0, e.y)).x);
    // The deeper it is, the more ink there is to look through.
    float down = smoothstep(0.f, size.y * .5f, p.y - u.a[5].w);
    float thick = d * (1.20f + .22f * down + .10f * u.a[2].x);
    // Blood: one hue, dull where it is thin and next to black where it is thick.
    float3 seen = water * exp(-thick * float3(1.08f, 3.5f, 3.4f));
    // Its folds catch the light from above, to the left, and shade each other.
    float fold = clamp(dot(g, float2(.45f, .89f)) * 1.3f, -.55f, .55f);
    seen *= 1 + fold * .16f * smoothstep(.04f, .5f, d);
    // And its crest catches it too, never so much that white is not read on it.
    float crest = light.w * (.72f - .28f * dot(out, float2(.45f, .89f)));
    seen = seen * (1 + .55f * crest) + max(crest, 0.f) * float3(.30f, .012f, .040f);
    to.write(float4(max(seen, 0.f), 1), at);
}

kernel void water(texture2d<float, access::write> to [[texture(0)]], texture2d<float> scene [[texture(1)]], constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float px = u.a[0].z, t = u.a[0].w;
    float2 p = (float2(at) + .5f) / px, size = u.a[0].xy;
    float dim = u.a[1].w, far = u.a[1].z;
    float3 c = 0;
    float a = dim;
    // Most of the screen is far from the glass, and what is in it hides the rest.
    float d = all(p > u.a[23].xy && p < u.a[23].zw) ? solid(p, u) : 1e5f;
    if (d * px > -.6f) {
        // The surface: it rocks, and the drop leaves rings on it.
        float x = p.x - u.a[3].x, hit = u.a[4].z, under = p.y - u.a[4].y;
        if (under < 160 && u.a[22].z < .5f) {
            under -= sin(p.x / 97 + t * 2.3f) * 2.6f + sin(p.x / 41 - t * 3.1f) * 1.1f;
            if (hit >= 0) under -= sin(abs(x) / 17 - hit * 15) * 13 * exp(-hit * 1.9f - max(abs(x) - hit * 430, 0.f) / 26 - abs(x) / 420);
        }
        // How much of it is seen: all, but for the end.
        float2 away = p - u.a[1].xy;
        float gone = length(away), brim = gone - far * .952f;
        if (brim > -300) {
            float angle = atan2(away.y, away.x);
            brim = gone - far * (1 + .030f * sin(angle * 7 + t * 2.6f) + .018f * sin(angle * 13 - t * 3.7f));
        }
        float in = smoothstep(-.7f, .7f, under) * smoothstep(1.f, -1.f, brim);
        if (in > 0) {
            float rim = exp(min(brim, 0.f) / 46);
            float skin = exp(-max(under, 0.f) / 13);
            c = scene.sample(soft, (p - away / max(gone, 1.f) * rim * rim * 90 + float2(0, skin * 22)) / size).xyz;
            // Seen from just under it: darker, with a bright line on top.
            c *= 1 - .20f * skin;
            c += smoothstep(2.2f, .2f, abs(under - 1.2f)) * .16f;
            c += rim * rim * .10f;
            if (hit >= 0) {
                // Where the drop went through, as flat rings.
                for (int i = 0; i < 2; i++) {
                    float wide = 34 + (hit - .13f * i) * (250 - 90 * i), flat = length(float2(x, (under - 10 - 5 * i) * 12)) - wide;
                    c *= 1 - smoothstep(16.f, 2.f, abs(flat)) * (.80f - .2f * i) * exp(-hit * 1.7f) * step(.13f * i, hit);
                }
            }
            c *= in;
            a = mix(dim, 1.f, in);
        }
        if (d < 130) {
            float cast = exp(-max(pieces(p - float2(0, 20), u), 0.f) / 34) * .30f * smoothstep(-2.f, 4.f, d) * smoothstep(20.f, 140.f, p.y - u.a[4].x);
            c *= 1 - cast;
            a = a + (1 - a) * cast;
        }
    }
    if (d < 1) {
        float bend = u.a[5].z, rise = clamp(-d / bend, 0.f, 1.f), edge = 1 - rise;
        float2 n = 0;
        // Only its edge is bent.
        if (edge > 0) {
            float2 e = float2(.8f, 0);
            n = float2(solid(p + e.xy, u) - solid(p - e.xy, u), solid(p + e.yx, u) - solid(p - e.yx, u));
            n /= max(length(n), 1e-4f);
        }
        float2 off = n * edge * edge * bend * 2.3f;
        float3 g = scene.sample(soft, (p - off) / size).xyz;
        // Red glass: what goes through it comes out of its colour.
        g = g * float3(.44f, .020f, .036f) + float3(.075f, .003f, .009f);
        float ink = 0, all = 1e-4f, deep = 0;
        for (int i = 0; i < 3; i++) {
            float w = exp(-max(piece(p, u, i) + bend, 0.f) / 8);
            ink += w * u.a[7 + 2 * i].w;
            deep += w * min(bend * .62f, .55f * min(u.a[6 + 2 * i].z, u.a[6 + 2 * i].w));
            all += w;
        }
        if (u.a[30].x >= 1) {
            // As dark as the bar they come from.
            float w = exp(-max(drops(p, u) + bend, 0.f) / 8);
            ink += w * u.a[7].w, deep += w * min(bend * .62f, .55f * u.a[30].x), all += w;
        }
        g = mix(g, float3(.060f, .008f, .016f), ink / max(all, 1.f) * smoothstep(0.f, max(deep / all, 1.f), -d));
        // The light comes from above, to the left, and some goes out below.
        float2 lit = normalize(float2(-.45f, -.9f));
        float up = max(dot(n, lit), 0.f), down = max(dot(n, -lit), 0.f);
        g += pow(edge, 3.f) * (.02f + .26f * up + .12f * down) * float3(1.f, .62f, .64f);
        g += smoothstep(1.5f, .2f, abs(d + 1.1f)) * (.10f + .70f * up * up + .34f * down * down);
        float v = u.a[2].w;
        if (v > .01f) {
            // It is dark wine, and shines by itself where the ink leaves no light.
            g *= 1 - .38f * v;
            g += v * u.a[2].x * float3(.50f, .012f, .045f) * (.55f + .45f * rise);
            // Red gathers in the drop where the wings cross.
            float q = tear(p, u);
            g += v * float3(.80f, .03f, .08f) * ((.50f - .18f * u.a[2].x) * smoothstep(.7f, -.7f, q * px) + .12f * exp(-max(q, 0.f) / 7));
            g += v * smoothstep(1.2f, .2f, abs(q + .8f)) * .22f;
        }
        g *= smoothstep(u.a[4].x, u.a[4].x + 54, p.y);
        float inside = smoothstep(.6f, -.6f, d * px);
        c = mix(c, g, inside);
        a = mix(a, 1.f, inside);
    }
    // Less than one step of colour: without it the water shows bands.
    c += (hash(p * px + fract(t)) - .5f) / 255 * a;
    to.write(float4(clamp(c, 0.f, a), a), at);
}
);
