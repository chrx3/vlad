// The water of the page and the ink in it: the same fluid, colours and glass as in
// the welcome tour of the app (native/tour_ink.h), from Metal to WebGL2. It only
// paints what it is told; stage.js moves the glass.
//
// All in points, from the top left, and points per second.
// a[0] width, height, pixels per point, seconds
// a[1] how much of the first body hangs from the notch, how far the black of the
//      notch goes, how round it meets the edge, how much of the words is painted
// a[2] how deep the ink looks, how much two pieces run together, the same with
//      the notch, how much of the V there is
// a[3] the notch: center x, half its width, half its height, its roundness
// a[4] center y of the notch, the surface of the water, how long ago the drop
//      broke it (less than 0: not yet), how strongly all goes back to the notch
// a[5] the middle of the V (x, y), how wide the bend of the glass is, down to where
//      the water is still clear
// a[6…11] each piece: center, half its size; roundness, turn, whether it is there
//      and how much it is darkened for the words on it
// a[12…14] how each piece moves (x, y), the cosine and the sine of its turn
// a[15] the pointer (x, y) and how it moves (x, y)
// a[16…21] each jet: center, radius, ink per second; how it moves (x, y)
// a[22] seconds of this step, points per cell of the water, whether it is still,
//      seconds since the last step
// a[23] where the glass and its shadow end: left, top, right, bottom
// a[24] the pad of the chosen filter: center, half its size
// a[25] the colour of the glass, how much of the pad is glass
// a[26] where a voice speaks from (x, y), how far its waves get between two of its
//      levels (0: nobody speaks), and where in a wave it is
// a[27…30] how long ago the last level was taken, from 0 to 1, and how loud the
//      voice was, the newest first: fifteen of them
// a[31] the drops beside the bar of the launcher: center x of each, and y
// a[32] how big each is (0: not there), and how much they run together
export const LOOK = 33

const HEAD = `#version 300 es
precision highp float;
precision highp sampler2D;
layout(std140) uniform Look { vec4 a[${LOOK}]; };
float ramp(float from, float to, float x) { float t = clamp((x - from) / (to - from), 0., 1.); return t * t * (3. - 2. * t); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float clouds(vec2 p) { return noise(p) * .55 + noise(p * 2.1 + 9.2) * .29 + noise(p * 4.3 + 3.7) * .16; }
float box(vec2 p, vec4 b, float r, vec2 turn) {
  p -= b.xy;
  p = vec2(turn.x * p.x + turn.y * p.y, turn.x * p.y - turn.y * p.x);
  vec2 q = abs(p) - b.zw + r;
  return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r;
}
float join(float d, float b, float k) {
  if (k < .01) return min(d, b);
  float h = max(k - abs(d - b), 0.) / k;
  return min(d, b) - h * h * k * .25;
}
float piece(vec2 p, int i) {
  vec4 b = a[6 + 2 * i], m = a[7 + 2 * i];
  return m.z > .5 ? box(p, b, min(m.x, min(b.z, b.w)), a[12 + i].zw) : 1e5;
}
// The V of the icon, in the units of tools/icon.m and with the same numbers: its
// right half, and the drop where the wings cross.
vec2 drawn(vec2 p) {
  p = (p - a[5].xy) * 93. / a[7].x;
  return vec2(abs(p.x), p.y + 513.);
}
const vec2 WING[8] = vec2[8](vec2(0, 526), vec2(20, 526), vec2(56, 436), vec2(82, 512), vec2(196, 330), vec2(310, 262), vec2(68.5, 705.3), vec2(0, 668));
float wings(vec2 p) {
  p = drawn(p);
  float d = 1e9, side = 1.;
  for (int i = 0; i < 8; i++) {
    vec2 c = WING[i], e = WING[(i + 7) % 8] - c, w = p - c;
    // No edge where both halves meet, nor where the foot begins.
    if (i > 0 && i < 7) {
      vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0., 1.);
      d = min(d, dot(b, b));
    }
    bool over = p.y >= c.y, under = p.y < c.y + e.y, left = e.x * w.y > e.y * w.x;
    if (over == under && under == left) side = -side;
  }
  d = side * sqrt(d);
  // The foot, round from where the outer side touches it.
  vec2 c = p - vec2(0, 668);
  if (c.y * 68.5 > c.x * 37.3) d = length(c) - 78.;
  return d * a[7].x / 93.;
}
float tear(vec2 p) {
  p = drawn(p);
  float t = (p.y - 540.) / 106.9;
  float d = t < 0. ? length(p - vec2(0, 540)) : t < 1. ? (p.x - 47.5 * mix(t, t * t * (3. - 2. * t), .3)) * .92 : length(p - vec2(0, 668)) - 52.;
  return d * a[7].x / 93.;
}
// How high a wave of the voice stands here: it left when the voice was as loud as
// it is, and dies away as it goes.
float level(int i) { return a[27 + i / 4][i % 4]; }
float voice(vec2 p) {
  vec4 from = a[26];
  if (from.z <= 0.) return 0.;
  float far = length(p - from.xy) / from.z, n = max(far + 1. - a[27].x, 0.);
  if (n >= 14.) return 0.;
  int i = int(n) + 1;
  return mix(level(i), level(i + 1), fract(n)) * sin(far * 5.2 - from.w) / (1. + far * .22) * ramp(14., 9., n);
}
vec4 near(sampler2D t, ivec2 p) { return texelFetch(t, clamp(p, ivec2(0), textureSize(t, 0) - 1), 0); }
`

const PARTS = {
  // All the noise that is wider than a cell of it, for whoever reads it after.
  drift: `
layout(location = 0) out vec4 bent;
layout(location = 1) out vec4 mist;
uniform vec2 many;
void main() {
  vec2 p = gl_FragCoord.xy / many * a[0].xy;
  float t = a[0].w;
  bent = vec4((vec2(noise(p / 38. + t * .05), noise(p / 38. + 31. - t * .04)) - .5) * 26.,
              (vec2(noise(p / 74. + 11. - t * .04), noise(p / 74. + 53. + t * .03)) - .5) * 58.);
  float ray = noise(vec2((p.x + p.y * .32) / 130. + t * .05, t * .11)) + .5 * noise(vec2((p.x + p.y * .32) / 52. - t * .07, 4. + t * .13));
  mist = vec4(ray, noise(p / 300. + vec2(t * .02, t * .03)) * .8 + noise(p / 120. + vec2(5.1, t * .04)) * .2, clouds(p / 140. + vec2(-t * .02, 7.3)), voice(p));
}`,
  // Moves the water with itself, and with what falls, what floats and the pointer.
  flow: `
uniform sampler2D from, ink, curl;
uniform vec2 many;
out vec4 to;
void main() {
  vec2 uv = gl_FragCoord.xy / many, size = a[0].xy, p = uv * size, one = 1. / many;
  float dt = a[22].x, cell = a[22].y, t = a[0].w;
  vec2 v = texture(from, uv).xy;
  v = texture(from, uv - v * dt / size).xy;
  // Ink is heavier than water, and water holds it back: it sinks in threads. When
  // the notch drinks it, neither is in the way.
  float here = texture(ink, uv).x, free = 1. - clamp(a[4].w / 5200., 0., 1.);
  v.y += min(here, 1.6) * 2200. * free * dt;
  // What the grid smooths out, given back: the small curls are the ink.
  float l = abs(texture(curl, uv - vec2(one.x, 0)).x), r = abs(texture(curl, uv + vec2(one.x, 0)).x);
  float u = abs(texture(curl, uv - vec2(0, one.y)).x), b = abs(texture(curl, uv + vec2(0, one.y)).x);
  vec2 g = vec2(r - l, b - u);
  g /= length(g) + 1e-3;
  v += vec2(g.y, -g.x) * texture(curl, uv).x * cell * 3. * dt;
  // It never stays quite still.
  vec2 q = p / 150. + vec2(0, t * .05);
  float e = .05;
  vec2 idle = vec2(noise(q + vec2(0, e)) - noise(q - vec2(0, e)), noise(q - vec2(e, 0)) - noise(q + vec2(e, 0))) / e;
  v += idle * dt * (5. * ramp(0., .3, here) + 26. * ramp(0., .25, here) * ramp(1., .5, here));
  for (int i = 0; i < 3; i++) {
    vec4 j = a[16 + 2 * i], w = a[17 + 2 * i];
    if (j.w <= 0.) continue;
    vec2 away = p - j.xy;
    // Uneven, or it would fall like a drawing of itself.
    float rough = .55 + .9 * noise(vec2(away.x / (j.z * .42) + 3.1, t * 1.6));
    v = mix(v, w.xy * rough, ramp(j.z, j.z * .35, length(away)));
  }
  for (int i = 0; i < 3; i++) {
    float d = piece(p, i);
    v = mix(v, clamp(a[12 + i].xy, -900., 900.), ramp(14., -4., d) * min(1., dt * 9.));
  }
  // A voice pushes it away, more this way than that, and it curls.
  if (a[26].z > 0.) {
    vec2 away = p - a[26].xy;
    float gone = length(away);
    vec2 out_ = away / max(gone, 1.);
    v += out_ * a[27].y * 760. * exp(-gone / (a[26].z * 3.4)) * (noise(out_ * 2.6 + t * .8) - .3) * dt;
  }
  vec2 off = p - a[15].xy;
  v += a[15].zw * exp(-dot(off, off) / 2600.) * min(1., dt * 7.);
  // The notch drinks it.
  vec2 home = vec2(a[3].x, 0.) - p;
  v += home / (length(home) + 60.) * a[4].w * dt;
  v *= 1. - mix(.32, 3., free) * dt;
  vec2 at = floor(gl_FragCoord.xy);
  if (at.x < 1. || at.x > many.x - 2.) v.x = 0.;
  if (at.y < 1. || at.y > many.y - 2.) v.y = 0.;
  to = vec4(v, 0., 0.);
}`,
  turns: `
uniform sampler2D from;
layout(location = 0) out vec4 curl;
layout(location = 1) out vec4 gap;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  vec2 l = near(from, p - ivec2(1, 0)).xy, r = near(from, p + ivec2(1, 0)).xy, u = near(from, p - ivec2(0, 1)).xy, b = near(from, p + ivec2(0, 1)).xy;
  float per = .5 / a[22].y;
  curl = vec4((r.y - l.y - b.x + u.x) * per);
  gap = vec4((r.x - l.x + b.y - u.y) * per);
}`,
  press: `
uniform sampler2D from, gap;
out vec4 to;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  float all = near(from, p - ivec2(1, 0)).x + near(from, p + ivec2(1, 0)).x + near(from, p - ivec2(0, 1)).x + near(from, p + ivec2(0, 1)).x;
  to = vec4((all - near(gap, p).x * a[22].y * a[22].y) * .25);
}`,
  // Water is neither made nor lost.
  even: `
uniform sampler2D from, push;
out vec4 to;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  vec2 d = vec2(near(push, p + ivec2(1, 0)).x - near(push, p - ivec2(1, 0)).x, near(push, p + ivec2(0, 1)).x - near(push, p - ivec2(0, 1)).x);
  to = vec4(near(from, p).xy - d * .5 / a[22].y, 0., 0.);
}`,
  // The ink goes where the water takes it.
  carry: `
uniform sampler2D from, way, mist;
uniform vec2 many;
out vec4 to;
// Read between its cells without blurring it: the thin threads have to last.
float sharp(vec2 uv) {
  vec2 all = vec2(textureSize(from, 0)), p = uv * all - .5, i = floor(p), f = p - i;
  // Never out of what is around it; and where there is nothing, nothing to do.
  ivec2 c = ivec2(i);
  vec4 n = vec4(near(from, c).x, near(from, c + ivec2(1, 0)).x, near(from, c + ivec2(0, 1)).x, near(from, c + 1).x);
  float least = min(min(n.x, n.y), min(n.z, n.w)), most = max(max(n.x, n.y), max(n.z, n.w));
  if (most <= 0.) return 0.;
  vec2 w0 = f * (-.5 + f * (1. - .5 * f)), w1 = 1. + f * f * (-2.5 + 1.5 * f), w2 = f * (.5 + f * (2. - 1.5 * f)), w3 = f * f * (-.5 + .5 * f);
  vec2 w12 = w1 + w2, m = (i + .5 + w2 / w12) / all, u = (i - .5) / all, b = (i + 2.5) / all;
  float sum = texture(from, vec2(m.x, u.y)).x * w12.x * w0.y + texture(from, vec2(u.x, m.y)).x * w0.x * w12.y + texture(from, m).x * w12.x * w12.y
            + texture(from, vec2(b.x, m.y)).x * w3.x * w12.y + texture(from, vec2(m.x, b.y)).x * w12.x * w3.y;
  float whole = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
  return clamp(sum / whole, least, most);
}
void main() {
  vec2 uv = gl_FragCoord.xy / many, size = a[0].xy, p = uv * size;
  float dt = a[22].x, t = a[0].w, still = a[22].z;
  vec2 v = texture(way, uv).xy;
  v = texture(way, uv - v * dt * .5 / size).xy;
  // To and fro, as each wave goes by.
  if (a[26].z > 0.) v += (p - a[26].xy) / max(length(p - a[26].xy), 1.) * texture(mist, uv).w * 130.;
  float ink = still > .5 ? texture(from, uv).x : sharp(uv - v * dt / size);
  for (int i = 0; i < 3; i++) {
    vec4 j = a[16 + 2 * i];
    if (j.w <= 0.) continue;
    vec2 away = p - j.xy;
    if (dot(away, away) >= j.z * j.z) continue;
    ink += j.w * dt * ramp(j.z, j.z * .5, length(away)) * (.35 + 1.3 * noise(vec2(away.x / (j.z * .42) + 3.1, t * 1.6)));
  }
  // What has settled: it comes up with every step, with an edge of clouds.
  vec2 edge = texture(mist, uv).yz;
  // It gathers first under where the drop falls, and spreads to the sides.
  float y = p.y - a[5].w, side = (p.x - a[3].x) / size.x;
  float depth = y + (edge.x - .5) * size.y * .10 - ramp(size.y * .58, size.y * 1.05, a[5].w) * side * side * size.y * 2.2;
  float full = ramp(0., size.y * .030, depth) * (.95 + .25 * edge.y);
  ink += max(full - ink, 0.) * min(1., dt * (still > .5 ? 9. : 6.));
  // And over it, it thins out little by little.
  ink *= 1. - min(1., dt * .10) * ramp(0., -size.y * .12, y);
  // Drunk by the notch, it is gone.
  float drunk = a[4].w / 5200.;
  ink *= 1. - min(1., dt * drunk * (1.6 + 16. * exp(-length(p - vec2(a[3].x, 0.)) / (size.y * .14))));
  to = vec4(clamp(ink, 0., 3.5));
}`,
  // The water is as deep as the screen is wide, and the ink folds inside it: what
  // is seen is several sheets of the same cloud, one behind the other.
  veils: `
uniform sampler2D ink, way, bent;
uniform vec2 many;
out vec4 to;
void main() {
  vec2 uv = gl_FragCoord.xy / many, size = a[0].xy;
  vec4 far = texture(bent, uv);
  if (a[22].w > 0.) uv -= texture(way, uv).xy * a[22].w / size;
  to = vec4(texture(ink, uv).x * .50 + texture(ink, uv + far.xy / size).x * .30 + texture(ink, uv + far.zw / size).x * .26);
}`,
  dye: `
uniform sampler2D veils, mist;
uniform vec2 many;
out vec4 to;
void main() {
  vec2 size = a[0].xy, uv = gl_FragCoord.xy / many, p = uv * size;
  // Clear water, lit from above, with the light moving through it.
  vec2 c = (uv - vec2(.5, .30)) * vec2(size.x / size.y, 1);
  vec3 water = mix(vec3(.965, .957, .945), vec3(.800, .784, .772), ramp(.10, 1.10, length(c)));
  vec4 light = texture(mist, uv);
  water += (light.x - .75) * .045 * ramp(.95, .0, uv.y);
  // What is under a wave is seen out of its place.
  vec2 out_ = vec2(0.);
  if (a[26].z > 0.) {
    out_ = (p - a[26].xy) / max(length(p - a[26].xy), 1.);
    uv += out_ * light.w * 15. / size;
  }
  float d = texture(veils, uv).x;
  vec2 e = 4.6 / size;
  vec2 g = vec2(texture(veils, uv + vec2(e.x, 0)).x - texture(veils, uv - vec2(e.x, 0)).x, texture(veils, uv + vec2(0, e.y)).x - texture(veils, uv - vec2(0, e.y)).x);
  // The deeper it is, the more ink there is to look through.
  float down = ramp(0., size.y * .5, p.y - a[5].w);
  float thick = d * (1.20 + .22 * down + .10 * a[2].x);
  // Blood: one hue, dull where it is thin and next to black where it is thick.
  vec3 seen = water * exp(-thick * vec3(1.08, 3.5, 3.4));
  // Its folds catch the light from above, to the left, and shade each other.
  float fold = clamp(dot(g, vec2(.45, .89)) * 1.3, -.55, .55);
  seen *= 1. + fold * .16 * ramp(.04, .5, d);
  // And its crest catches it too, never so much that white is not read on it.
  float crest = light.w * (.72 - .28 * dot(out_, vec2(.45, .89)));
  seen = seen * (1. + .55 * crest) + max(crest, 0.) * vec3(.30, .012, .040);
  to = vec4(max(seen, 0.), 1.);
}`,
  water: `
uniform sampler2D scene, words;
uniform float tall;
out vec4 to;
float notch(vec2 p) { return box(p, vec4(a[3].x, a[4].x, a[3].yz), a[3].w, vec2(1, 0)); }
// The drops of the launcher, one beside the other.
float drops(vec2 p) {
  vec4 x = a[31], r = a[32];
  if (r.x < 1.) return 1e5;
  vec3 d = vec3(length(p - x.xw) - r.x, r.y < 1. ? 1e5 : length(p - x.yw) - r.y, r.z < 1. ? 1e5 : length(p - x.zw) - r.z);
  return join(join(d.x, d.y, r.w), d.z, r.w);
}
float pieces(vec2 p) {
  float d = join(piece(p, 0), piece(p, 1), a[2].y);
  if (a[2].w > .001) d = mix(d, wings(p), a[2].w);
  if (a[32].x >= 1.) d = join(d, drops(p), a[32].w);
  return join(d, piece(p, 2), a[2].z);
}
float solid(vec2 p) {
  float d = join(pieces(p), notch(p), a[2].z);
  return a[1].z > .5 ? join(d, p.y + 1.5, a[1].z) : d;
}
float light(vec3 c) { c = clamp(c, 0., 1.); return dot(c * c * (c * .305 + .695), vec3(.2126, .7152, .0722)); }
// Dark or white, whichever is read better over what is there: that is never under
// 4.5 to 1.
vec3 against(vec3 c, vec3 dark) { float l = light(c); return mix(dark, vec3(1.), ramp(.184, .174, l)); }
vec3 seen(vec2 p) {
  vec3 c = texture(scene, p / a[0].xy).xyz;
  if (a[1].w > .01) {
    // Words in one colour, and those on a button in the other.
    vec3 w = texture(words, p / a[0].xy).xyz * a[1].w, dark = vec3(.165, .024, .047) * ramp(.18, .4, light(c));
    if (w.x > .004) {
      vec3 pen = against(c, mix(dark, vec3(.553, .043, .078), w.z));
      c = mix(c, mix(pen, against(pen, vec3(.165, .024, .047)), w.y), w.x);
    }
  }
  return c;
}
void main() {
  float px = a[0].z, t = a[0].w;
  vec2 p = vec2(gl_FragCoord.x, tall - gl_FragCoord.y) / px, size = a[0].xy;
  vec3 c = vec3(0.);
  float cover = 0.;
  // Most of the screen is far from the glass, and what is in it hides the rest.
  float d = p.x > a[23].x && p.y > a[23].y && p.x < a[23].z && p.y < a[23].w ? solid(p) : 1e5;
  if (d * px > -.6) {
    // The surface: it rocks, and the drop leaves rings on it.
    float x = p.x - a[3].x, hit = a[4].z, under = p.y - a[4].y;
    if (under < 160.) {
      under -= sin(p.x / 97. + t * 2.3) * 2.6 + sin(p.x / 41. - t * 3.1) * 1.1;
      if (hit >= 0.) under -= sin(abs(x) / 17. - hit * 15.) * 13. * exp(-hit * 1.9 - max(abs(x) - hit * 430., 0.) / 26. - abs(x) / 420.);
    }
    float inside = ramp(-.7, .7, under);
    if (inside > 0.) {
      float skin = exp(-max(under, 0.) / 13.);
      c = seen(p + vec2(0, skin * 22.));
      // Seen from just under it: darker, with a bright line on top.
      c *= 1. - .20 * skin;
      c += ramp(2.2, .2, abs(under - 1.2)) * .16;
      if (hit >= 0.) {
        // Where the drop went through, as flat rings.
        for (int i = 0; i < 2; i++) {
          float n = float(i), wide = 34. + (hit - .13 * n) * (250. - 90. * n), flat_ = length(vec2(x, (under - 10. - 5. * n) * 12.)) - wide;
          c *= 1. - ramp(16., 2., abs(flat_)) * (.80 - .2 * n) * exp(-hit * 1.7) * step(.13 * n, hit);
        }
      }
      c *= inside;
      cover = inside;
    }
    if (d < 130.) {
      float shade = exp(-max(pieces(p - vec2(0, 20)), 0.) / 34.) * .30 * ramp(-2., 4., d) * ramp(20., 140., p.y - a[1].y);
      c *= 1. - shade;
      cover += (1. - cover) * shade;
    }
  }
  if (d < 1.) {
    float bend = a[5].z, rise = clamp(-d / bend, 0., 1.), edge = 1. - rise;
    vec2 n = vec2(0.);
    // Only its edge is bent.
    if (edge > 0.) {
      vec2 e = vec2(.8, 0);
      n = vec2(solid(p + e.xy) - solid(p - e.xy), solid(p + e.yx) - solid(p - e.yx));
      n /= max(length(n), 1e-4);
    }
    vec2 off = n * edge * edge * bend * 2.3;
    vec3 g = seen(p - off);
    // Glass with a colour: what goes through it comes out of that colour.
    // Red ink leaves next to no light for the others, which put some of their own.
    float other = ramp(.6, .1, a[25].x - max(a[25].y, a[25].z));
    g = g * a[25].xyz * mix(.52, .77, other) + a[25].xyz * mix(.09, .55, other);
    float ink = 0., all = 1e-4, deep = 0., hung = 0.;
    for (int i = 0; i < 3; i++) {
      float w = exp(-max(piece(p, i) + bend, 0.) / 8.);
      ink += w * a[7 + 2 * i].w;
      deep += w * min(bend * .62, .55 * min(a[6 + 2 * i].z, a[6 + 2 * i].w));
      hung += w * (i == 0 ? a[1].x : i == 2 ? 1. : 0.);
      all += w;
    }
    if (a[32].x >= 1.) {
      // As dark as the bar they come from.
      float w = exp(-max(drops(p) + bend, 0.) / 8.);
      ink += w * a[7].w; deep += w * min(bend * .62, .55 * a[32].x); all += w;
    }
    // Not all black: a trace of its colour stays in what is dark.
    g = mix(g, a[25].xyz * mix(.055, .20, other) + vec3(.012, .004, .006), ink / max(all, 1.) * ramp(0., max(deep / all, 1.), -d));
    // The light comes from above, to the left, and some goes out below.
    vec2 lit = normalize(vec2(-.45, -.9));
    float up = max(dot(n, lit), 0.), down = max(dot(n, -lit), 0.);
    g += pow(edge, 3.) * (.02 + .26 * up + .12 * down) * mix(vec3(1.), a[25].xyz, .4);
    g += ramp(1.5, .2, abs(d + 1.1)) * (.10 + .70 * up * up + .34 * down * down);
    // The pad of the chosen filter: on its way it is a drop of glass that bends the bar.
    if (a[24].z > 1.) {
      float pad = box(p, a[24], a[24].w, vec2(1, 0)), lift = a[25].w;
      if (pad < 1.) {
        float rim = clamp(1. + pad / 11., 0., 1.);
        vec2 m = (p - a[24].xy) / a[24].zw;
        vec3 clear = seen(p - m * rim * rim * 20.) * a[25].xyz * .9 + a[25].xyz * .16 + rim * rim * rim * .16 + ramp(1.5, .2, abs(pad + 1.)) * (.25 + .5 * max(-m.y, 0.));
        g = mix(g, mix(g + (1. - g) * .26, clear, lift), ramp(.6, -.6, pad * px));
      }
    }
    float v = a[2].w;
    if (v > .01) {
      // It is dark wine, and shines by itself where the ink leaves no light.
      g *= 1. - .38 * v;
      g += v * a[2].x * vec3(.50, .012, .045) * (.55 + .45 * rise);
      // Red gathers in the drop where the wings cross.
      float q = tear(p);
      g += v * vec3(.80, .03, .08) * ((.50 - .18 * a[2].x) * ramp(.7, -.7, q * px) + .12 * exp(-max(q, 0.) / 7.));
      g += v * ramp(1.2, .2, abs(q + .8)) * .22;
    }
    // Black as the notch, and what hangs from it as far as it goes.
    float hole = notch(p), mine = exp(-max(hole, 0.) / 5.);
    float black = clamp(max(max(mine, hung / all), ramp(12., 3., p.y)), 0., 1.);
    g *= mix(1., ramp(a[1].y, a[1].y + 54., p.y), black);
    float inside = ramp(.6, -.6, d * px);
    c = mix(c, g, inside);
    cover = mix(cover, 1., inside);
  }
  // Less than one step of colour: without it the water shows bands.
  c += (hash(p * px + fract(t)) - .5) / 255. * cover;
  to = vec4(clamp(c, 0., cover), cover);
}`,
}

// How well it is painted, the best first: how fine the picture is, how fine the
// ink, the rounds its pressure takes, times a second at most and what it costs
// the graphics card next to the first. As EASE in native/tour.m.
const EASE = [[1, 1, 22, 1000, 1], [.85, .9, 18, 1000, .8], [.85, .9, 18, 75, .8], [.7, .8, 16, 75, .64], [.55, .65, 14, 75, .5], [.55, .65, 14, 37, .75]]
  .map(([fine, ink, rounds, most, cost]) => ({ fine, ink, rounds, most, cost }))
const every = (level, refresh) => Math.max(1, Math.ceil(1 / refresh / EASE[level].most - .1))

// Chooses among them by what the graphics card really takes. It goes down at once
// and as far as it has to, and up slowly: a change should not be seen.
class Ease {
  level = 0
  known = false
  hot = 0
  full = 0
  cool = 0
  wait = 4
  risen = -1
  from(level, share, refresh) {
    while (level < EASE.length - 1 && this.full * EASE[level].cost > share * refresh * every(level, refresh)) level++
    return level
  }
  hear(seconds, refresh) {
    if (!(seconds > 0)) return
    if (!this.known) {
      this.known = true
      this.full = seconds
      this.level = this.from(0, .8, refresh)
      return
    }
    const now = seconds / EASE[this.level].cost, lasts = refresh * every(this.level, refresh)
    this.full += (now - this.full) * .25
    this.hot = seconds > .9 * lasts ? this.hot + (seconds > 2 * lasts ? 2 : 1) * lasts : Math.max(0, this.hot - lasts)
    if (this.risen >= 0) this.risen += lasts
    if (this.hot > .12 && this.level < EASE.length - 1) {
      this.full = Math.max(this.full, now)
      // It went up too soon: back to where it was, and it will think twice.
      const soon = this.risen >= 0 && this.risen < 6
      this.level = soon ? this.level + 1 : this.from(this.level + 1, .65, refresh)
      if (soon) this.wait *= 4
      this.risen = -1
      this.hot = this.cool = 0
    } else if (this.level && (seconds < .5 * lasts || this.full * EASE[this.level - 1].cost < .65 * refresh * every(this.level - 1, refresh))) {
      if ((this.cool += lasts) < this.wait) return
      this.level--
      this.risen = this.cool = 0
    } else this.cool = Math.max(0, this.cool - 8 * lasts)
  }
}

// Asked for apart, so that nobody waits for the card to understand them.
async function build(gl) {
  const later = gl.getExtension('KHR_parallel_shader_compile')
  const make = (kind, text) => {
    const shader = gl.createShader(kind)
    gl.shaderSource(shader, text)
    gl.compileShader(shader)
    return shader
  }
  const corners = make(gl.VERTEX_SHADER, '#version 300 es\nvoid main() { gl_Position = vec4(gl_VertexID == 1 ? 3. : -1., gl_VertexID == 2 ? 3. : -1., 0., 1.); }')
  const made = {}
  for (const [name, text] of Object.entries(PARTS)) {
    const program = gl.createProgram(), shader = make(gl.FRAGMENT_SHADER, HEAD + text)
    gl.attachShader(program, corners)
    gl.attachShader(program, shader)
    gl.linkProgram(program)
    made[name] = { program, shader }
  }
  if (later) while (!gl.isContextLost() && Object.values(made).some((m) => !gl.getProgramParameter(m.program, later.COMPLETION_STATUS_KHR))) await new Promise((r) => setTimeout(r, 8))
  for (const [name, m] of Object.entries(made)) {
    if (!gl.getProgramParameter(m.program, gl.LINK_STATUS)) throw new Error(name + ': ' + (gl.getShaderInfoLog(m.shader) || gl.getProgramInfoLog(m.program)))
    gl.useProgram(m.program)
    gl.uniformBlockBinding(m.program, gl.getUniformBlockIndex(m.program, 'Look'), 0)
    m.many = gl.getUniformLocation(m.program, 'many')
    m.tall = gl.getUniformLocation(m.program, 'tall')
    m.sheets = [...text_samplers(PARTS[name])].map((s, i) => { gl.uniform1i(gl.getUniformLocation(m.program, s), i); return s })
  }
  return made
}
const text_samplers = (text) => [...text.matchAll(/uniform sampler2D ([^;]+);/g)].flatMap((m) => m[1].split(',').map((s) => s.trim()))

// Nothing if this browser cannot paint it.
export async function pour(canvas) {
  const gl = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' })
  if (!gl) return null
  const wide = gl.getExtension('EXT_color_buffer_float'), half = wide || gl.getExtension('EXT_color_buffer_half_float')
  if (!half) return null
  const parts = await build(gl)
  if (gl.isContextLost()) return null
  const timer = gl.getExtension('EXT_disjoint_timer_query_webgl2')

  const R16 = [gl.R16F, gl.RED, gl.HALF_FLOAT], RG16 = [gl.RG16F, gl.RG, gl.HALF_FLOAT], RGBA16 = [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT], R32 = [gl.R32F, gl.RED, gl.FLOAT]
  const old = []
  const sheet = ([inner, format, type], w, h) => {
    w = Math.max(16, Math.round(w))
    h = Math.max(16, Math.round(h))
    const texture = gl.createTexture(), frame = gl.createFramebuffer(), fine = type === gl.FLOAT ? gl.NEAREST : gl.LINEAR
    gl.bindTexture(gl.TEXTURE_2D, texture)
    gl.texStorage2D(gl.TEXTURE_2D, 1, inner, w, h)
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, fine], [gl.TEXTURE_MAG_FILTER, fine], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v)
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0)
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('no ' + format)
    // Still, and with nothing in it.
    gl.clearColor(0, 0, 0, 0)
    gl.clear(gl.COLOR_BUFFER_BIT)
    return { texture, frame, w, h }
  }
  const both = (one, two) => {
    const frame = gl.createFramebuffer()
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, one.texture, 0)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT1, gl.TEXTURE_2D, two.texture, 0)
    gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1])
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('not two at once')
    return { frame, w: one.w, h: one.h }
  }
  const drop = (...all) => all.filter(Boolean).forEach((s) => { gl.deleteFramebuffer(s.frame); if (s.texture) gl.deleteTexture(s.texture) })

  gl.bindVertexArray(gl.createVertexArray())
  const block = gl.createBuffer()
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, block)
  gl.bufferData(gl.UNIFORM_BUFFER, LOOK * 16, gl.DYNAMIC_DRAW)
  const words = gl.createTexture()
  gl.bindTexture(gl.TEXTURE_2D, words)
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, null)

  const run = (name, from, to) => {
    const { program, many, tall } = parts[name]
    gl.useProgram(program)
    from.forEach((s, i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, s.texture) })
    gl.bindFramebuffer(gl.FRAMEBUFFER, to ? to.frame : null)
    gl.viewport(0, 0, to ? to.w : canvas.width, to ? to.h : canvas.height)
    if (many) gl.uniform2f(many, to.w, to.h)
    if (tall) gl.uniform1f(tall, canvas.height)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }

  const ease = new Ease()
  let W = 0, H = 0, finest = 1, level = 0, s = {}, owed = 0, turn = 0, asked = [], timed = null, shown = 0
  // As fine as the eye asks for, and no more: the ink is finer than its movement.
  const soak = () => {
    const dot = Math.max(1.15, W / 1500) / Math.min(1, finest) / EASE[level].ink
    s.ink = [0, 1].map(() => sheet(R16, W / dot, H / dot))
    s.veils = sheet(R16, W / dot, H / dot)
    s.scene = sheet(RGBA16, W / dot, H / dot)
  }
  const cut = () => {
    canvas.width = Math.round(W * finest * EASE[level].fine)
    canvas.height = Math.round(H * finest * EASE[level].fine)
  }
  const fill = () => {
    drop(...[s.way, s.push, s.ink].flat(), s.bent, s.mist, s.curl, s.gap, s.veils, s.scene, s.noise, s.spin)
    const cell = Math.max(W / 460, H / 460) / Math.max(Math.min(1, finest), .4), far = Math.max(4, W / 480)
    s = {
      way: [0, 1].map(() => sheet(RG16, W / cell, H / cell)),
      push: [0, 1].map(() => sheet(wide ? R32 : R16, W / cell, H / cell)),
      curl: sheet(R16, W / cell, H / cell), gap: sheet(R16, W / cell, H / cell),
      bent: sheet(RGBA16, W / far, H / far), mist: sheet(RGBA16, W / far, H / far),
    }
    s.noise = both(s.bent, s.mist)
    s.spin = both(s.curl, s.gap)
    soak()
    cut()
  }
  const tell = (a) => { gl.bindBuffer(gl.UNIFORM_BUFFER, block); gl.bufferSubData(gl.UNIFORM_BUFFER, 0, a) }
  // As this one can: the same picture, finer or less so. The ink stays as it was.
  const settle = (a) => {
    if (level === ease.level) return
    level = ease.level
    const was = [s.ink, s.veils, s.scene].flat()
    soak()
    a[88] = 0
    a[90] = 1
    tell(a)
    run('carry', [was[0], s.way[0], s.mist], s.ink[0])
    a[90] = 0
    drop(...was)
    cut()
  }
  const stir = (still) => {
    if (!still) {
      run('flow', [s.way[0], s.ink[0], s.curl], s.way[1])
      run('turns', [s.way[1]], s.spin)
      for (let i = 0; i < EASE[level].rounds; i++) {
        run('press', [s.push[0], s.gap], s.push[1])
        s.push.reverse()
      }
      run('even', [s.way[1], s.push[0]], s.way[0])
    }
    run('carry', [s.ink[0], s.way[0], s.mist], s.ink[1])
    s.ink.reverse()
  }

  return {
    gl,
    get level() { return level },
    get cell() { return W / s.way[0].w },
    size(w, h, dpr) {
      W = w
      H = h
      // Enough of them, and no more, on a very big screen: nothing in it is thin.
      finest = Math.min(dpr, 2, Math.sqrt(4.4e6 / (w * h)))
      fill()
    },
    // Whether to paint in this refresh: with little to paint with, not in all.
    due(refresh) {
      if (++turn < every(level, refresh)) return false
      turn = 0
      return true
    },
    // What the last picture took, from the card itself or, where it does not say,
    // from how late the next one came.
    hear(gap, refresh) {
      if (timer) {
        while (asked.length && gl.getQueryParameter(asked[0], gl.QUERY_RESULT_AVAILABLE)) {
          const q = asked.shift()
          if (!gl.getParameter(timer.GPU_DISJOINT_EXT)) ease.hear(timed = gl.getQueryParameter(q, gl.QUERY_RESULT) / 1e9, refresh)
          gl.deleteQuery(q)
        }
      } else {
        // The first ones come late whatever the card: everything is starting.
        if (++shown < 20) return
        const lasts = refresh * every(level, refresh)
        // In time: there may be room for more, and it is tried now and then.
        ease.hear(gap > 1.6 * lasts ? gap : lasts * .45, refresh)
      }
    },
    get took() { return timed },
    words(paper) {
      gl.activeTexture(gl.TEXTURE0)
      gl.bindTexture(gl.TEXTURE_2D, words)
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, paper)
      for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v)
    },
    // One picture. The water goes "dt" seconds on, or none if only the glass moved:
    // up to some 75 steps a second, and in between the ink goes on as it was going.
    draw(a, dt) {
      const query = timer && dt > 0 && asked.length < 4 ? gl.createQuery() : null
      if (query) gl.beginQuery(timer.TIME_ELAPSED_EXT, query)
      settle(a)
      const steps = EASE[level].most < 50 ? 2 : 1, most = steps / 48
      owed += dt
      const step = dt > 0 && owed > 1 / 95 ? Math.min(owed, most) : 0
      if (step > 0) owed = 0
      a[2] = canvas.width / W
      a[88] = step / steps
      a[89] = W / s.way[0].w
      a[90] = 0
      a[91] = Math.min(owed, most)
      tell(a)
      if (dt > 0) {
        run('drift', [], s.noise)
        for (let i = 0; i < steps && step > 0; i++) stir(false)
        run('veils', [s.ink[0], s.way[0], s.bent], s.veils)
        run('dye', [s.veils, s.mist], s.scene)
      }
      run('water', [s.scene, { texture: words }], null)
      if (query) {
        gl.endQuery(timer.TIME_ELAPSED_EXT)
        asked.push(query)
      }
    },
    // All of it settled at once, as if it had been flowing for a while.
    soak(a) {
      a[88] = .1
      a[89] = W / s.way[0].w
      a[90] = a[91] = 0
      tell(a)
      run('drift', [], s.noise)
      for (let i = 0; i < 14; i++) stir(true)
      const now = a[3]
      a[88] = 1 / 40
      for (let i = 1; i <= 72; i++) {
        a[3] = now + i / 40
        tell(a)
        if (i % 3 === 1) run('drift', [], s.noise)
        stir(false)
      }
      a[3] = now
      run('veils', [s.ink[0], s.way[0], s.bent], s.veils)
      run('dye', [s.veils, s.mist], s.scene)
    },
  }
}
