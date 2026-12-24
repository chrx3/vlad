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
// a[5] the foot of the V (x, y), how wide the bend of the glass is, down to
//      where the water is still clear
// a[6…11] each piece: center, half its size; roundness, turn, whether it is
//      there and how much it is darkened for the words on it
// a[12…14] how each piece moves (x, y)
// a[15] the pointer (x, y) and how it moves (x, y)
// a[16…21] each jet: center, radius, ink per second; how it moves (x, y)
// a[22] seconds of this step, points per cell of the water, whether it is still
#define INK(...) #__VA_ARGS__
static const char *const VLAD_INK = "#include <metal_stdlib>\nusing namespace metal;\n" INK(
struct Look { float4 a[23]; };

constexpr sampler soft(coord::normalized, address::clamp_to_edge, filter::linear);

static float box(float2 p, float4 b, float r, float turn) {
    p -= b.xy;
    float c = cos(turn), s = sin(turn);
    p = float2(c * p.x + s * p.y, c * p.y - s * p.x);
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
    return m.z > 0.5f ? box(p, b, min(m.x, min(b.z, b.w)), m.y) : 1e5f;
}

static float pieces(float2 p, constant Look &u) {
    return join(join(piece(p, u, 0), piece(p, u, 1), u.a[2].y), piece(p, u, 2), u.a[2].z);
}

static float solid(float2 p, constant Look &u) {
    float4 n = u.a[3];
    return join(pieces(p, u), box(p, float4(n.x, 0, n.y, n.z), n.w, 0), u.a[2].z);
}

static float hash(float2 p) { return fract(sin(dot(p, float2(127.1f, 311.7f))) * 43758.5453f); }

static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}

static float clouds(float2 p) { return noise(p) * .55f + noise(p * 2.1f + 9.2f) * .29f + noise(p * 4.3f + 3.7f) * .16f; }

// ---- the fluid ----

// Moves the water with itself, and with what falls, what floats and the pointer.
kernel void flow(texture2d<float> from [[texture(0)]], texture2d<float> ink [[texture(1)]], texture2d<float> curl [[texture(2)]],
                 texture2d<float, access::write> to [[texture(3)]], constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 many = float2(to.get_width(), to.get_height()), uv = (float2(at) + .5f) / many, size = u.a[0].xy, p = uv * size, one = 1 / many;
    float dt = u.a[22].x, cell = u.a[22].y, t = u.a[0].w;
    float2 v = from.sample(soft, uv).xy;
    v = from.sample(soft, uv - v * dt / size).xy;
    // Ink is heavier than water.
    float here = ink.sample(soft, uv).x;
    v.y += min(here, 2.f) * 430 * dt;
    // What the grid smooths out, given back: the small curls are the ink.
    float l = abs(curl.sample(soft, uv - float2(one.x, 0)).x), r = abs(curl.sample(soft, uv + float2(one.x, 0)).x);
    float a = abs(curl.sample(soft, uv - float2(0, one.y)).x), b = abs(curl.sample(soft, uv + float2(0, one.y)).x);
    float2 g = float2(r - l, b - a);
    g /= length(g) + 1e-3f;
    v += float2(g.y, -g.x) * curl.sample(soft, uv).x * cell * 9.f * dt;
    // It never stays quite still.
    float2 q = p / 120 + float2(0, t * .13f);
    float e = .05f;
    float2 idle = float2(noise(q + float2(0, e)) - noise(q - float2(0, e)), noise(q - float2(e, 0)) - noise(q + float2(e, 0))) / e;
    v += idle * dt * (24 * smoothstep(0.f, .3f, here) + 110 * smoothstep(0.f, .25f, here) * smoothstep(1.f, .5f, here));
    for (int i = 0; i < 3; i++) {
        float4 j = u.a[16 + 2 * i], w = u.a[17 + 2 * i];
        if (j.w <= 0) continue;
        float2 away = p - j.xy;
        // Uneven, or it would fall like a drawing of itself.
        float rough = .45f + 1.1f * noise(float2(away.x / (j.z * .22f), away.y / (j.z * .9f) + t * 7));
        v = mix(v, w.xy * rough, smoothstep(j.z, j.z * .35f, length(away)));
    }
    for (int i = 0; i < 3; i++) {
        float d = piece(p, u, i);
        v = mix(v, clamp(u.a[12 + i].xy, -900.f, 900.f), smoothstep(14.f, -4.f, d) * min(1.f, dt * 9));
    }
    float2 hand = u.a[15].zw, off = p - u.a[15].xy;
    v += hand * exp(-dot(off, off) / 2600) * min(1.f, dt * 7);
    // At the end the notch drinks it.
    float2 home = u.a[1].xy - p;
    v += home / (length(home) + 60) * u.a[4].w * dt;
    v *= 1 - .32f * dt;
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
    float2 w0 = f * (-.5f + f * (1 - .5f * f)), w1 = 1 + f * f * (-2.5f + 1.5f * f), w2 = f * (.5f + f * (2 - 1.5f * f)), w3 = f * f * (-.5f + .5f * f);
    float2 w12 = w1 + w2, c = (i + .5f + w2 / w12) / many, a = (i - .5f) / many, b = (i + 2.5f) / many;
    float sum = t.sample(soft, float2(c.x, a.y)).x * w12.x * w0.y + t.sample(soft, float2(a.x, c.y)).x * w0.x * w12.y + t.sample(soft, c).x * w12.x * w12.y
              + t.sample(soft, float2(b.x, c.y)).x * w3.x * w12.y + t.sample(soft, float2(c.x, b.y)).x * w12.x * w3.y;
    float all = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    float2 q = (i + .5f) / many, one = 1 / many;
    float x = t.sample(soft, q).x, y = t.sample(soft, q + float2(one.x, 0)).x, z = t.sample(soft, q + float2(0, one.y)).x, w = t.sample(soft, q + one).x;
    return clamp(sum / all, min(min(x, y), min(z, w)), max(max(x, y), max(z, w)));
}

// The ink goes where the water takes it.
kernel void carry(texture2d<float> from [[texture(0)]], texture2d<float> v [[texture(1)]], texture2d<float, access::write> to [[texture(2)]],
                  constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float2 uv = (float2(at) + .5f) / float2(to.get_width(), to.get_height()), size = u.a[0].xy, p = uv * size;
    float dt = u.a[22].x, t = u.a[0].w, still = u.a[22].z;
    float2 way = v.sample(soft, uv).xy;
    way = v.sample(soft, uv - way * dt * .5f / size).xy;
    float ink = still > .5f ? from.sample(soft, uv).x : sharp(from, uv - way * dt / size);
    for (int i = 0; i < 3; i++) {
        float4 j = u.a[16 + 2 * i];
        if (j.w <= 0) continue;
        float2 away = p - j.xy;
        ink += j.w * dt * smoothstep(j.z, j.z * .5f, length(away)) * (.15f + 1.7f * noise(float2(away.x / (j.z * .2f), away.y / (j.z * .8f) + t * 8)));
    }
    // What has settled: it comes up with every step, with an edge of clouds.
    float y = p.y - u.a[5].w, rough = still > .5f ? .5f : clouds(p / 150 + float2(t * .05f, t * .11f));
    float depth = y + (rough - .5f) * size.y * .22f;
    float full = smoothstep(0.f, size.y * .075f, depth) * (.70f + .80f * (still > .5f ? .5f : clouds(p / 95 + float2(-t * .06f, 7.3f))));
    ink += max(full - ink, 0.f) * min(1.f, dt * (still > .5f ? 9.f : 2.6f));
    // And over it, it thins out little by little.
    ink *= 1 - min(1.f, dt * .10f) * smoothstep(0.f, -size.y * .12f, y);
    to.write(float4(clamp(ink, 0.f, 3.5f)), at);
}

// ---- what is seen ----

// The water is as deep as the screen is wide, and the ink folds inside it: what
// is seen is several sheets of the same cloud, one behind the other.
static float cloud(float2 p, texture2d<float> ink, constant Look &u) {
    float2 size = u.a[0].xy;
    float t = u.a[0].w, k = 1 - u.a[22].z;
    float2 w = (float2(noise(p / 38 + t * .22f), noise(p / 38 + 31 - t * .19f)) - .5f) * 26 * k;
    float2 z = (float2(noise(p / 74 + 11 - t * .15f), noise(p / 74 + 53 + t * .13f)) - .5f) * 58 * k;
    return ink.sample(soft, p / size).x * .50f + ink.sample(soft, (p + w) / size).x * .30f + ink.sample(soft, (p + z) / size).x * .26f;
}

static float3 scene(float2 p, texture2d<float> ink, constant Look &u) {
    float2 size = u.a[0].xy, uv = p / size;
    float t = u.a[0].w, late = u.a[2].x;
    // Clear water, lit from above, with the light moving through it.
    float2 c = (uv - float2(.5f, .30f)) * float2(size.x / size.y, 1);
    float3 water = mix(float3(.965f, .957f, .945f), float3(.800f, .784f, .772f), smoothstep(.10f, 1.10f, length(c)));
    float ray = noise(float2((p.x + p.y * .32f) / 130 + t * .05f, t * .11f)) + .5f * noise(float2((p.x + p.y * .32f) / 52 - t * .07f, 4 + t * .13f));
    water += (ray - .75f) * .045f * smoothstep(.95f, .0f, uv.y);
    float d = cloud(p, ink, u);
    float2 e = float2(4.6f, 0);
    float2 g = float2(cloud(p + e.xy, ink, u) - cloud(p - e.xy, ink, u), cloud(p + e.yx, ink, u) - cloud(p - e.yx, ink, u));
    // The deeper it is, the more ink there is to look through.
    float down = smoothstep(0.f, size.y * .5f, p.y - u.a[5].w);
    float thick = d * (1.20f + .22f * down + .10f * late);
    // Thin, it lets red through and even some yellow; thick, next to nothing.
    float3 seen = water * exp(-thick * float3(.42f, 3.0f, 3.2f)) * exp(-thick * thick * float3(.065f, .1f, .1f));
    // Its folds catch the light from above, to the left, and shade each other.
    float fold = clamp(dot(g, float2(.45f, .89f)) * 1.3f, -.55f, .55f);
    seen *= 1 + fold * .50f * smoothstep(.04f, .5f, d);
    seen += max(fold, 0.f) * float3(.09f, .006f, .009f) * smoothstep(.2f, .9f, d);
    return max(seen, 0.f);
}

kernel void water(texture2d<float, access::write> to [[texture(0)]], texture2d<float> ink [[texture(1)]], constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    float px = u.a[0].z, t = u.a[0].w;
    float2 p = (float2(at) + .5f) / px;
    float dim = u.a[1].w, far = u.a[1].z;
    float3 c = 0;
    float a = dim;
    // The surface: it rocks, and the drop leaves rings on it.
    float cx = u.a[3].x, x = p.x - cx, hit = u.a[4].z, rock = (sin(p.x / 97 + t * 2.3f) * 2.6f + sin(p.x / 41 - t * 3.1f) * 1.1f);
    float ring = hit < 0 ? 0 : sin(abs(x) / 17 - hit * 15) * 13 * exp(-hit * 1.9f) * exp(-max(abs(x) - hit * 430, 0.f) / 26) * exp(-abs(x) / 420);
    float top = u.a[4].y + (rock + ring) * step(.5f, 1 - u.a[22].z), under = p.y - top;
    // How much of it is seen: all, but for the end.
    float2 away = p - u.a[1].xy;
    float gone = length(away), angle = atan2(away.y, away.x);
    float brim = gone - far * (1 + .030f * sin(angle * 7 + t * 2.6f) + .018f * sin(angle * 13 - t * 3.7f));
    float in = smoothstep(-.7f, .7f, under) * smoothstep(1.f, -1.f, brim);
    if (in > 0) {
        float rim = exp(min(brim, 0.f) / 46);
        float skin = exp(-max(under, 0.f) / 13);
        c = scene(p - away / max(gone, 1.f) * rim * rim * 90 + float2(0, skin * 22), ink, u);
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
    float d = solid(p, u);
    if (d < 130) {
        float cast = exp(-max(pieces(p - float2(0, 20), u), 0.f) / 34) * .30f * smoothstep(-2.f, 4.f, d) * smoothstep(20.f, 140.f, p.y - u.a[4].x);
        c *= 1 - cast;
        a = a + (1 - a) * cast;
    }
    if (d < 1) {
        float2 e = float2(.8f, 0);
        float2 n = float2(solid(p + e.xy, u) - solid(p - e.xy, u), solid(p + e.yx, u) - solid(p - e.yx, u));
        n /= max(length(n), 1e-4f);
        float bend = u.a[5].z, rise = clamp(-d / bend, 0.f, 1.f), edge = 1 - rise;
        float2 off = n * edge * edge * bend * 2.3f;
        float3 g = scene(p - off, ink, u);
        // Red glass: what goes through it comes out of its colour.
        g = g * float3(.66f, .040f, .070f) + float3(.095f, .004f, .012f);
        float ink = 0, all = 1e-4f, deep = 0;
        for (int i = 0; i < 3; i++) {
            float w = exp(-max(piece(p, u, i) + bend, 0.f) / 8);
            ink += w * u.a[7 + 2 * i].w;
            deep += w * min(bend * .62f, .55f * min(u.a[6 + 2 * i].z, u.a[6 + 2 * i].w));
            all += w;
        }
        g = mix(g, float3(.060f, .008f, .016f), ink / max(all, 1.f) * smoothstep(0.f, max(deep / all, 1.f), -d));
        // The light comes from above, to the left, and some goes out below.
        float2 lit = normalize(float2(-.45f, -.9f));
        float up = max(dot(n, lit), 0.f), down = max(dot(n, -lit), 0.f);
        g += pow(edge, 3.f) * (.02f + .26f * up + .12f * down) * float3(1.f, .62f, .64f);
        g += smoothstep(1.5f, .2f, abs(d + 1.1f)) * (.10f + .70f * up * up + .34f * down * down);
        float v = u.a[2].w;
        if (v > .01f) {
            // It shines by itself where the ink leaves no light.
            g += v * u.a[2].x * float3(.42f, .014f, .050f) * (.45f + .55f * rise);
            // One piece crosses over the other, and red gathers at the foot.
            float one = piece(p, u, 0), over = piece(p, u, 1);
            g += v * smoothstep(1.4f, .2f, abs(over)) * smoothstep(0.f, -10.f, one) * .34f;
            g *= 1 - v * .26f * smoothstep(0.f, -2.f, max(one, over));
            float2 foot = p - u.a[5].xy;
            g += v * float3(.80f, .06f, .16f) * exp(-dot(foot, foot) / (bend * bend * 4.5f)) * .5f;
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
