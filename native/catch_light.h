// How a picture of the screen flies to the notch and hangs from it, for the
// graphics card. All in points of its screen, from the top left.
//
// a[0] where this window is (x, y), pixels per point, how much of it is seen
// a[1] the black: center x, half its width, how far down it goes, its roundness
// a[2] the picture: center and half its size
// a[3] its roundness, how far the black goes around it, how much they run
//      together, how much of it is seen
// a[4] the colour of Vlad, and how much narrower the top of the picture is
// a[5] a flash, how strong the shadow is, how far down the notch itself goes,
//      where the black starts when it is a pill (under -999, from the edge)
#define LIGHT(...) #__VA_ARGS__
static const char *const VLAD_LIGHT = "#include <metal_stdlib>\nusing namespace metal;\n" LIGHT(
struct Look { float4 a[6]; };

static float box(float2 p, float2 h, float r) {
    r = min(r, min(h.x, h.y));
    float2 q = abs(p) - h + r;
    return length(max(q, 0.0f)) + min(max(q.x, q.y), 0.0f) - r;
}

static float join(float a, float b, float k) {
    if (k < 0.01f) return min(a, b);
    float h = max(k - abs(a - b), 0.0f) / k;
    return min(a, b) - h * h * k * 0.25f;
}

static float2 inside(float2 p, constant Look &u) {
    float2 q = p - u.a[2].xy;
    // Drawn in by its top, as it is swallowed.
    q.x /= max(1 - u.a[4].w * (.5f - .5f * clamp(q.y / u.a[2].w, -1.f, 1.f)), .1f);
    return q;
}

static float black(float2 p, constant Look &u, bool hung) {
    float4 n = u.a[1];
    float d = 1e4f;
    if (n.z > .5f) {
        bool loose = u.a[5].w > -999;
        float top = loose ? u.a[5].w : -n.z;
        d = box(p - float2(n.x, (n.z + top) * .5f), float2(n.y, max((n.z - top) * .5f, .5f)), n.w);
        // It comes out of the edge of the screen, with no corners there.
        if (hung && !loose && n.z > u.a[5].z + 4) d = join(d, p.y + 1, min(16.f, (n.z - u.a[5].z) * .5f));
    }
    if (u.a[3].y > -4) d = join(d, box(inside(p, u), u.a[2].zw + u.a[3].y, u.a[3].x + u.a[3].y), u.a[3].z);
    return d;
}

kernel void hang(texture2d<float, access::write> to [[texture(0)]], texture2d<float> picture [[texture(1)]], constant Look &u [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
    constexpr sampler fine(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float px = u.a[0].z;
    float2 p = (float2(at) + .5f) / px + u.a[0].xy;
    float d = black(p, u, true), all = max(u.a[3].w, 0.f);
    float2 q = inside(p, u), h = u.a[2].zw;
    float e = all > .01f ? box(q, h, u.a[3].x) : 1e4f;
    float3 c = 0;
    float away = min(black(p - float2(0, 7), u, false), all > .01f ? box(inside(p - float2(0, 7), u), h, u.a[3].x) : 1e4f);
    float a = exp(-max(away, 0.f) / 15) * .42f * u.a[5].y;
    float in = smoothstep(.6f, -.6f, d * px);
    if (in > 0) {
        // Black as the notch; only its lower edge has the colour of Vlad.
        float low = smoothstep(u.a[5].z, u.a[5].z + 26, p.y);
        float3 g = u.a[4].xyz * (exp(d / 3.2f) * .85f + exp(d / 11) * .30f) * low;
        g += smoothstep(1.4f, .2f, abs(d + .9f)) * .20f * low;
        c = g * in;
        a = mix(a, 1.f, in);
    }
    float shown = smoothstep(.6f, -.6f, e * px) * all;
    if (shown > 0) {
        // All of it, cut only if it is much longer than wide or the other way.
        float2 many = float2(picture.get_width(), picture.get_height());
        float wide = many.x / many.y, now = h.x / h.y;
        float2 part = now > wide ? float2(1, wide / now) : float2(now / wide, 1);
        float2 uv = q / (2 * h) * part + .5f;
        float small = max(0.f, log2(many.x * part.x / (2 * h.x * px)));
        float4 s = picture.sample(fine, uv, level(small));
        // Light on its edge, from above.
        s.rgb += smoothstep(1.3f, .2f, abs(e + .8f)) * (.12f + .22f * smoothstep(0.f, -h.y, q.y)) * s.a;
        s = mix(s, float4(1), u.a[5].x);
        c = c * (1 - s.a * shown) + s.rgb * shown;
        a = a + (1 - a) * s.a * shown;
    }
    to.write(float4(min(c, a), a) * u.a[0].w, at);
}
);
