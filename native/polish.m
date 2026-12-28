// What can be done to a picture: taking its background away, changing its size,
// making its file smaller and dressing it with a backdrop. The tools come first,
// from one image to another and with nothing kept between calls: what each one
// promises is in vlad.h. At the end, how the menu of a card asks for them.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Vision/Vision.h>
#include <math.h>

#import "convert.h"

// More pixels than this would take gigabytes: the largest photos of a phone are
// half of it, and a 6K screen a fifth.
static const double POLISH_MOST = 100e6;

// ---- shared ----

// The colours a picture is drawn in without changing them: its own, those of its
// palette, or sRGB when it is grey, CMYK or HDR, which no such canvas takes.
static CGColorSpaceRef polish_space(CGImageRef image) CF_RETURNS_RETAINED {
    CGColorSpaceRef own = CGImageGetColorSpace(image);
    if (own && CGColorSpaceGetModel(own) == kCGColorSpaceModelIndexed) own = CGColorSpaceGetBaseColorSpace(own);
    if (own && CGColorSpaceGetModel(own) == kCGColorSpaceModelRGB && CGColorSpaceSupportsOutput(own)
        && !CGColorSpaceUsesExtendedRange(own) && !CGColorSpaceUsesITUR_2100TF(own)) return CGColorSpaceRetain(own);
    return CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
}

static CGContextRef polish_canvas(CGColorSpaceRef space, size_t w, size_t h, size_t bits, BOOL clear) CF_RETURNS_RETAINED {
    if (!w || !h || (double)w * h > POLISH_MOST) return NULL;
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, bits, 0, space,
        (CGBitmapInfo)(clear ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast));
    if (to) CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    return to;
}

static size_t polish_bits(CGImageRef image) { return CGImageGetBitsPerComponent(image) > 8 ? 16 : 8; }

static CGImageRef polish_taken(CGContextRef from) CF_RETURNS_RETAINED {
    CGImageRef image = CGBitmapContextCreateImage(from);
    CGContextRelease(from);
    return image;
}

CGImageRef vlad_picture_open(NSString *path, double *dpi) {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!from) return NULL;
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    double pixels = [about[(id)kCGImagePropertyPixelWidth] doubleValue] * [about[(id)kCGImagePropertyPixelHeight] doubleValue];
    if (dpi) *dpi = [about[(id)kCGImagePropertyDPIWidth] doubleValue];
    CGImageRef image = pixels > 0 && pixels <= POLISH_MOST ? vlad_decoded(from, 0, path) : NULL;
    BOOL whole = image && CGImageSourceGetStatusAtIndex(from, 0) == kCGImageStatusComplete;
    CFRelease(from);
    CGImageRef seen = whole ? vlad_upright(image, [about[(id)kCGImagePropertyOrientation] intValue], NO, NO) : NULL;
    if (image) CGImageRelease(image);
    return seen;
}

// What goes with a picture in its file: how many pixels to a point, so that one of
// a Retina screen is not pasted at twice its size, and nothing else.
static NSMutableDictionary *polish_about(double dpi) {
    NSMutableDictionary *about = [NSMutableDictionary dictionary];
    if (dpi >= 1) about[(id)kCGImagePropertyDPIWidth] = about[(id)kCGImagePropertyDPIHeight] = @(dpi);
    return about;
}

NSData *vlad_picture_png(CGImageRef image, double dpi) {
    return image ? vlad_encoded(@[(__bridge id)image], UTTypePNG.identifier, polish_about(dpi)) : nil;
}

// ---- its size ----

CGImageRef vlad_resize(CGImageRef image, double part, BOOL larger) {
    if (!image || !(part > 0)) return NULL;
    size_t iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    if (part > 1 && !larger) part = 1;
    double w = MAX(1, floor(iw * part + 0.5)), h = MAX(1, floor(ih * part + 0.5));
    if (w == iw && h == ih) return CGImageRetain(image);
    if (w * h > POLISH_MOST) return NULL;
    CGColorSpaceRef space = polish_space(image);
    CGContextRef to = polish_canvas(space, w, h, polish_bits(image), vlad_has_alpha(image));
    CGColorSpaceRelease(space);
    if (!to) return NULL;
    CGContextSetBlendMode(to, kCGBlendModeCopy);
    CGContextDrawImage(to, CGRectMake(0, 0, w, h), image);
    return polish_taken(to);
}

CGImageRef vlad_resize_to(CGImageRef image, size_t longest, BOOL larger) {
    if (!image || !longest) return NULL;
    return vlad_resize(image, (double)longest / MAX(CGImageGetWidth(image), CGImageGetHeight(image)), larger);
}

// ---- without its background ----

// What is less seen than this is taken for nothing, and more, for whole.
static const float FAINT = 0.02f, SOLID = 0.98f;

VNInstanceMaskObservation *vlad_subjects(CGImageRef image, VNImageRequestHandler **used, VladPolished *how) {
    VNGenerateForegroundInstanceMaskRequest *look = [[VNGenerateForegroundInstanceMaskRequest alloc] init];
    VNImageRequestHandler *in = [[VNImageRequestHandler alloc] initWithCGImage:image orientation:kCGImagePropertyOrientationUp options:@{}];
    *how = VLAD_POLISH_FAILED;
    if (![in performRequests:@[look] error:nil]) return nil;
    VNInstanceMaskObservation *seen = look.results.firstObject;
    if (!seen.allInstances.count) {
        *how = VLAD_NO_SUBJECT;
        return nil;
    }
    if (used) *used = in;
    *how = VLAD_POLISH_DONE;
    return seen;
}

CVPixelBufferRef vlad_subject_mask(VNInstanceMaskObservation *seen, VNImageRequestHandler *in, NSIndexSet *which, CGImageRef image) {
    CVPixelBufferRef mask = [seen generateScaledMaskForImageForInstances:which fromRequestHandler:in error:nil];
    if (mask && CVPixelBufferGetWidth(mask) == CGImageGetWidth(image) && CVPixelBufferGetHeight(mask) == CGImageGetHeight(image)
        && CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float) return mask;
    if (mask) CVPixelBufferRelease(mask);
    return NULL;
}

// The edge of a subject still has the old background mixed in, which shows as a
// halo over another one. The less a pixel is seen, the more of its colour is taken
// from the solid ones around it. "row" counts the floats of a row of the mask.
static void polish_edges(const uint8_t *from, uint8_t *to, size_t bytes, const float *mask, size_t row, long w, long h) {
    long reach = MAX(3, MAX(w, h) / 600);
    dispatch_apply((size_t)h, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t line) {
        long y = (long)line;
        for (long x = 0; x < w; x++) {
            float seen = mask[y * row + x];
            const uint8_t *was = from + y * bytes + x * 4;
            uint8_t *now = to + y * bytes + x * 4;
            if (seen < FAINT) continue;
            if (seen > SOLID) {
                memcpy(now, was, 4);
                continue;
            }
            float sum[3] = {0}, all = 0;
            for (long v = MAX(0, y - reach); v <= MIN(h - 1, y + reach); v++) {
                for (long u = MAX(0, x - reach); u <= MIN(w - 1, x + reach); u++) {
                    if (mask[v * row + u] <= SOLID) continue;
                    const uint8_t *near = from + v * bytes + u * 4;
                    float k = 1.0f / ((u - x) * (u - x) + (v - y) * (v - y));
                    for (int c = 0; c < 3; c++) sum[c] += near[c] * k;
                    all += k;
                }
            }
            for (int c = 0; c < 3; c++) {
                float colour = all > 0 ? was[c] * seen + sum[c] / all * (1 - seen) : was[c];
                now[c] = (uint8_t)(MIN(colour, was[3]) * seen + 0.5f);
            }
            now[3] = (uint8_t)(was[3] * seen + 0.5f);
        }
    });
}

CGImageRef vlad_cut_mask(CGImageRef image, CVPixelBufferRef mask, BOOL trim, CGRect *box, VladPolished *how) {
    VladPolished went = VLAD_POLISH_FAILED;
    if (!how) how = &went;
    *how = VLAD_POLISH_FAILED;
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGColorSpaceRef space = polish_space(image);
    CGContextRef whole = polish_canvas(space, w, h, 8, YES);
    CGContextRef out = whole ? polish_canvas(space, w, h, 8, YES) : NULL;
    CGColorSpaceRelease(space);
    CGImageRef done = NULL;
    if (out) {
        CGContextDrawImage(whole, CGRectMake(0, 0, w, h), image);
        CVPixelBufferLockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
        size_t bytes = CGBitmapContextGetBytesPerRow(out);
        const uint8_t *made = CGBitmapContextGetData(out);
        polish_edges(CGBitmapContextGetData(whole), CGBitmapContextGetData(out), bytes, CVPixelBufferGetBaseAddress(mask),
            CVPixelBufferGetBytesPerRow(mask) / sizeof(float), (long)w, (long)h);
        CVPixelBufferUnlockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
        // What is left, and the box it takes.
        double all = 0;
        size_t left = w, right = 0, top = h, bottom = 0;
        for (size_t y = 0; y < h; y++) {
            for (size_t x = 0; x < w; x++) {
                uint8_t a = made[y * bytes + x * 4 + 3];
                if (a < 5) continue;
                all += a;
                left = MIN(left, x), right = MAX(right, x), top = MIN(top, y), bottom = y;
            }
        }
        all /= 255.0 * w * h;
        // Next to nothing, or next to all of it, is no subject with a background.
        if (all < 0.0005 || all > 0.998) *how = VLAD_NO_SUBJECT;
        else done = CGBitmapContextCreateImage(out);
        CGRect taken = done ? CGRectMake(left, top, right - left + 1, bottom - top + 1) : CGRectZero;
        if (box) *box = taken;
        if (done && trim) {
            CGImageRef cut = CGImageCreateWithImageInRect(done, taken);
            CGImageRelease(done);
            done = cut;
        }
        if (done) *how = VLAD_POLISH_DONE;
    }
    if (whole) CGContextRelease(whole);
    if (out) CGContextRelease(out);
    return done;
}

CGImageRef vlad_cut_out(CGImageRef image, BOOL trim, VladPolished *how) {
    VladPolished went = VLAD_POLISH_FAILED;
    if (!how) how = &went;
    *how = VLAD_POLISH_FAILED;
    // A picture too large for a canvas is not even looked at.
    if (!image || (double)CGImageGetWidth(image) * CGImageGetHeight(image) > POLISH_MOST) return NULL;
    VNImageRequestHandler *in = nil;
    VNInstanceMaskObservation *seen = vlad_subjects(image, &in, how);
    if (!seen) return NULL;
    CVPixelBufferRef mask = vlad_subject_mask(seen, in, seen.allInstances, image);
    *how = VLAD_POLISH_FAILED;
    if (!mask) return NULL;
    CGImageRef done = vlad_cut_mask(image, mask, trim, NULL, how);
    CVPixelBufferRelease(mask);
    return done;
}

// ---- dressed with a backdrop ----

// Colours are mixed in Oklab, where halfway between two is never muddy, and a
// lighter or darker one keeps its hue.
typedef struct { float l, a, b; } Lab;

static float polish_linear(float v) { return v <= 0.04045f ? v / 12.92f : powf((v + 0.055f) / 1.055f, 2.4f); }
static float polish_curved(float v) { return v <= 0.0031308f ? v * 12.92f : 1.055f * powf(v, 1 / 2.4f) - 0.055f; }

static Lab polish_lab(float r, float g, float b) {
    r = polish_linear(r), g = polish_linear(g), b = polish_linear(b);
    float l = cbrtf(0.4122214708f * r + 0.5363325363f * g + 0.0514459929f * b);
    float m = cbrtf(0.2119034982f * r + 0.6806995451f * g + 0.1073969566f * b);
    float s = cbrtf(0.0883024619f * r + 0.2817188376f * g + 0.6299787005f * b);
    return (Lab){0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s,
        1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s, 0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s};
}

static Lab polish_hex(uint32_t c) { return polish_lab((c >> 16 & 255) / 255.0f, (c >> 8 & 255) / 255.0f, (c & 255) / 255.0f); }

static void polish_rgb(Lab c, float *out) {
    float l = c.l + 0.3963377774f * c.a + 0.2158037573f * c.b, m = c.l - 0.1055613458f * c.a - 0.0638541728f * c.b,
        s = c.l - 0.0894841775f * c.a - 1.2914855480f * c.b;
    l *= l * l, m *= m * m, s *= s * s;
    float v[3] = {4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s,
        -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s, -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s};
    for (int i = 0; i < 3; i++) out[i] = polish_curved(MIN(MAX(v[i], 0), 1));
}

// By its lightness, its strength and its hue, in turns.
static Lab polish_hue(float l, float strength, float turn) {
    return (Lab){l, strength * cosf(turn * 2 * (float)M_PI), strength * sinf(turn * 2 * (float)M_PI)};
}

// The four corners of each one: top left, top right, bottom left, bottom right.
static const uint32_t DUSK[4] = {0x46216F, 0xB03A86, 0xE8606A, 0xFFB877}, SEA[4] = {0x0A3A6B, 0x1577B5, 0x17A2A6, 0x8CE0C4},
    NIGHT[4] = {0x2A3160, 0x161B3A, 0x3A3F7A, 0x0B0D1C}, SAND[4] = {0xFAF6F0, 0xEFE6DA, 0xE9DFD2, 0xD6C8B8};

// What a picture is like, seen from afar: how light it is, and its own colours.
typedef struct { float light; Lab corners[4]; } Look;

enum { AFAR = 40 };

static Look polish_look(CGImageRef image) {
    uint8_t px[AFAR * AFAR * 4] = {0};
    CGColorSpaceRef own = polish_space(image), space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    // Made small first: only then is there little to turn into sRGB.
    CGContextRef small = polish_canvas(own, AFAR, AFAR, 8, YES);
    CGContextRef to = CGBitmapContextCreate(px, AFAR, AFAR, 8, AFAR * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(own);
    CGColorSpaceRelease(space);
    CGContextSetInterpolationQuality(small, kCGInterpolationLow);
    CGContextDrawImage(small, CGRectMake(0, 0, AFAR, AFAR), image);
    CGImageRef afar = polish_taken(small);
    CGContextDrawImage(to, CGRectMake(0, 0, AFAR, AFAR), afar);
    CGImageRelease(afar);
    CGContextRelease(to);
    Look look = {0};
    // What there is of each hue, the strong colours counting for more.
    enum { HUES = 24 };
    float much[HUES] = {0}, strong[HUES] = {0}, all = 0, light = 0;
    for (size_t i = 0; i < sizeof px; i += 4) {
        float a = px[i + 3] / 255.0f;
        if (a < 0.5f) continue;
        Lab c = polish_lab(px[i] / 255.0f / a, px[i + 1] / 255.0f / a, px[i + 2] / 255.0f / a);
        float s = hypotf(c.a, c.b), turn = atan2f(c.b, c.a) / (2 * (float)M_PI);
        light += c.l, all++;
        if (s < 0.03f) continue;
        int at = (int)((turn < 0 ? turn + 1 : turn) * HUES) % HUES;
        much[at] += s, strong[at] += s * s;
    }
    if (all) look.light = light / all;
    int first = 0;
    float sum = 0;
    // A hue and its neighbours: one may fall between two.
    #define AROUND(v, i) (v[i] + (v[((i) + 1) % HUES] + v[((i) + HUES - 1) % HUES]) / 2)
    for (int i = 0; i < HUES; i++) {
        sum += much[i];
        if (AROUND(much, i) > AROUND(much, first)) first = i;
    }
    // Next to no colour: greys, a little cold.
    if (sum < all * 0.004f) {
        for (int i = 0; i < 4; i++) look.corners[i] = polish_hue((float[]){0.80f, 0.68f, 0.62f, 0.46f}[i], 0.018f, 0.72f);
        return look;
    }
    // Another hue goes with it if there is enough of one; if not, one close by.
    int second = -1;
    for (int i = 0; i < HUES; i++) {
        int apart = abs(i - first);
        if (MIN(apart, HUES - apart) < 3 || AROUND(much, i) < AROUND(much, first) * 0.25f) continue;
        if (second < 0 || AROUND(much, i) > AROUND(much, second)) second = i;
    }
    float strength = MIN(MAX(AROUND(strong, first) / AROUND(much, first), 0.07f), 0.15f);
    #undef AROUND
    float one = (first + 0.5f) / HUES, other = second < 0 ? one - 0.06f : (second + 0.5f) / HUES;
    look.corners[0] = polish_hue(0.72f, strength, one);
    look.corners[1] = polish_hue(0.60f, strength, one);
    look.corners[2] = polish_hue(0.55f, strength * 0.9f, other);
    look.corners[3] = polish_hue(0.38f, strength * 0.8f, other);
    return look;
}

// The colours of the corners of a backdrop. A plain one has the same in all.
static void polish_corners(VladBackdrop look, Look seen, Lab *out) {
    Lab c = polish_hex(look.colour);
    const uint32_t *set = look.back == VLAD_BACK_DUSK ? DUSK : look.back == VLAD_BACK_SEA ? SEA : look.back == VLAD_BACK_NIGHT ? NIGHT
        : look.back == VLAD_BACK_SAND ? SAND : NULL;
    for (int i = 0; i < 4; i++) {
        if (set) out[i] = polish_hex(set[i]);
        else if (look.back == VLAD_BACK_OWN) out[i] = seen.corners[i];
        else out[i] = c;
    }
    if (look.back != VLAD_BACK_VLAD) return;
    // Lit from the top left, where it turns a little warmer.
    float s = hypotf(c.a, c.b), turn = atan2f(c.b, c.a) / (2 * (float)M_PI);
    out[0] = polish_hue(MIN(c.l + 0.09f, 0.92f), s * 0.88f, turn + 0.01f);
    out[2] = polish_hue(c.l * 0.68f, s * 0.80f, turn);
    out[3] = polish_hue(c.l * 0.40f, s * 0.48f, turn - 0.01f);
}

// Three passes of an average are as soft as light is.
static void polish_blur(float *v, size_t w, size_t h, double sigma) {
    long reach = (long)(sigma * 1.0 + 0.5);
    if (reach < 1) return;
    float *line = malloc(MAX(w, h) * sizeof(float));
    for (int pass = 0; pass < 6; pass++) {
        BOOL across = pass % 2 == 0;
        size_t lines = across ? h : w, n = across ? w : h, step = across ? 1 : w;
        for (size_t i = 0; i < lines; i++) {
            float *at = v + (across ? i * w : i);
            double sum = 0;
            for (long k = -reach; k <= reach; k++) sum += k >= 0 && k < (long)n ? at[k * step] : 0;
            for (long k = 0; k < (long)n; k++) {
                line[k] = (float)(sum / (2 * reach + 1));
                if (k + reach + 1 < (long)n) sum += at[(k + reach + 1) * step];
                if (k - reach >= 0) sum -= at[(k - reach) * step];
            }
            for (size_t k = 0; k < n; k++) at[k * step] = line[k];
        }
    }
    free(line);
}

static void polish_round(CGContextRef to, CGRect r, CGFloat corner) {
    corner = MAX(0, MIN(corner, MIN(r.size.width, r.size.height) / 2));
    CGPathRef path = CGPathCreateWithRoundedRect(r, corner, corner, NULL);
    CGContextAddPath(to, path);
    CGPathRelease(path);
}

// Everything behind the picture is soft, so it is worked out on few points and
// spread: this many on the longest side for the shadow, and for the colours on both.
enum { FEW = 320, FEWER = 49 };

// The colours of a backdrop, from 0 to 255, in the space it is painted in. Says how
// light it is.
static float polish_colours(VladBackdrop look, Look seen, CGColorSpaceRef space, float *out) {
    Lab ends[4];
    polish_corners(look, seen, ends);
    uint16_t sent[FEWER * FEWER * 4], got[FEWER * FEWER * 4];
    memset(got, 0, sizeof got);
    float back = 0;
    for (size_t i = 0; i < FEWER * FEWER; i++) {
        float x = (i % FEWER) / (FEWER - 1.0f), y = (i / FEWER) / (FEWER - 1.0f), rgb[3];
        // Eased, and leaning on each other, so that it does not look like four corners.
        float u = MIN(x + 0.10f * sinf(y * (float)M_PI), 1), v = MIN(y + 0.10f * sinf(x * (float)M_PI), 1);
        u = u * u * (3 - 2 * u), v = v * v * (3 - 2 * v);
        float part[4] = {(1 - u) * (1 - v), u * (1 - v), (1 - u) * v, u * v};
        Lab c = {0};
        for (int n = 0; n < 4; n++) c.l += ends[n].l * part[n], c.a += ends[n].a * part[n], c.b += ends[n].b * part[n];
        back += c.l / (FEWER * FEWER);
        polish_rgb(c, rgb);
        for (int n = 0; n < 3; n++) sent[i * 4 + n] = (uint16_t)(rgb[n] * 65535 + 0.5f);
        sent[i * 4 + 3] = 65535;
    }
    CGBitmapInfo sixteen = (CGBitmapInfo)kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder16Host;
    CGColorSpaceRef standard = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef from = CGBitmapContextCreate(sent, FEWER, FEWER, 16, FEWER * 8, standard, sixteen);
    CGContextRef into = CGBitmapContextCreate(got, FEWER, FEWER, 16, FEWER * 8, space, sixteen);
    CGColorSpaceRelease(standard);
    CGImageRef mixed = from ? CGBitmapContextCreateImage(from) : NULL;
    if (mixed && into) CGContextDrawImage(into, CGRectMake(0, 0, FEWER, FEWER), mixed);
    if (mixed) CGImageRelease(mixed);
    if (from) CGContextRelease(from);
    if (into) CGContextRelease(into);
    for (size_t i = 0; i < FEWER * FEWER; i++) for (int n = 0; n < 3; n++) out[i * 3 + n] = got[i * 4 + n] / 257.0f;
    return back;
}

CGImageRef vlad_backdrop(CGImageRef image, VladBackdrop look) { return vlad_backdrop_as(image, image, look); }

CGImageRef vlad_backdrop_as(CGImageRef image, CGImageRef as, VladBackdrop look) {
    if (!image || !as) return NULL;
    size_t iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    // What the measures are a part of. A very long picture has a side that counts more.
    double unit = MIN(sqrt((double)iw * ih), 1.6 * MIN(iw, ih));
    size_t margin = (size_t)(MAX(look.margin, 0) * unit + 0.5), w = iw + margin * 2, h = ih + margin * 2;
    if ((double)w * h > POLISH_MOST) return NULL;
    BOOL bare = look.back == VLAD_BACK_NONE;
    double corner = MAX(look.corner, 0) * unit;

    // Its shape from afar, which is what throws the shadow.
    double k = MIN(1, (double)FEW / MAX(w, h));
    size_t gw = MAX(2, (size_t)ceil(w * k)), gh = MAX(2, (size_t)ceil(h * k));
    double kx = (double)gw / w, ky = (double)gh / h;
    uint8_t *shape = calloc(gw * gh, 1);
    CGContextRef far = CGBitmapContextCreate(shape, gw, gh, 8, gw, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    CGRect there = CGRectMake(margin * kx, margin * ky, iw * kx, ih * ky);
    CGContextSetInterpolationQuality(far, kCGInterpolationLow);
    BOOL solid = !vlad_has_alpha(image);
    if (!solid) {
        CGContextDrawImage(far, there, image);
        // A subject cut out keeps its own shape; a window, its own corners.
        size_t gone = 0, all = 0;
        for (size_t y = (size_t)ceil(there.origin.y); y < (size_t)CGRectGetMaxY(there); y++) {
            for (size_t x = (size_t)ceil(there.origin.x); x < (size_t)CGRectGetMaxX(there); x++) all++, gone += shape[y * gw + x] < 128;
        }
        if (gone > all / 50) corner = 0;
        solid = !gone;
        memset(shape, 0, gw * gh);
    }
    CGContextSaveGState(far);
    polish_round(far, there, corner * kx);
    CGContextClip(far);
    if (solid) CGContextFillRect(far, there);
    else CGContextDrawImage(far, there, image);
    CGContextRestoreGState(far);
    CGContextRelease(far);

    // Two shadows: a wide one from above and a close one, that sets it down.
    size_t few = gw * gh;
    float *shade = calloc(few, sizeof(float)), *near = malloc(few * sizeof(float));
    double wide = unit * 0.034 * k, close = unit * 0.006 * k;
    long down = (long)(unit * 0.020 * ky + 0.5), little = (long)(unit * 0.004 * ky + 0.5);
    float strength = (float)MIN(MAX(look.shadow, 0), 1);
    if (strength > 0) {
        for (size_t i = 0; i < few; i++) {
            shade[i] = i / gw >= (size_t)down ? shape[i - down * gw] / 255.0f : 0;
            near[i] = i / gw >= (size_t)little ? shape[i - little * gw] / 255.0f : 0;
        }
        polish_blur(shade, gw, gh, wide);
        polish_blur(near, gw, gh, close);
        for (size_t i = 0; i < few; i++) shade[i] = 1 - (1 - shade[i] * 0.55f * strength) * (1 - near[i] * 0.30f * strength);
    }
    free(near);
    free(shape);

    // The colours, on fewer points still, in the space of the picture.
    CGColorSpaceRef space = polish_space(image);
    Look seen = polish_look(as);
    float colours[FEWER * FEWER * 3];
    float back = bare ? 0 : polish_colours(look, seen, space, colours);
    float *behind = malloc(few * 4 * sizeof(float));
    for (size_t i = 0; i < few; i++) {
        float x = (i % gw) * (FEWER - 1.001f) / (gw - 1), y = (i / gw) * (FEWER - 1.001f) / (gh - 1);
        size_t cx = (size_t)x, cy = (size_t)y;
        const float *c = colours + (cy * FEWER + cx) * 3, *d = c + FEWER * 3;
        x -= cx, y -= cy;
        for (int n = 0; n < 3; n++) {
            float mixed = bare ? 0 : (c[n] * (1 - x) + c[n + 3] * x) * (1 - y) + (d[n] * (1 - x) + d[n + 3] * x) * y;
            behind[i * 4 + n] = mixed * (1 - shade[i]);
        }
        behind[i * 4 + 3] = bare ? shade[i] * 255 : 255;
    }
    free(shade);

    CGContextRef to = polish_canvas(space, w, h, 8, bare);
    if (to) {
        uint8_t *px = CGBitmapContextGetData(to);
        size_t bytes = CGBitmapContextGetBytesPerRow(to);
        // Where the picture covers it all there is nothing to paint.
        size_t inset = margin + (size_t)ceil(corner);
        dispatch_apply(h, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t y) {
            // Up or down by less than a step, in a pattern: eight bits alone show as
            // bands. A finer pattern looks no better and makes a larger file.
            static const float STEPS[2][2] = {{0.125f, 0.625f}, {0.875f, 0.375f}};
            float line[FEW * 4 + 4];
            float v = MAX(0, MIN((y + 0.5f) * gh / h - 0.5f, gh - 1.001f));
            size_t row = (size_t)v;
            const float *above = behind + row * gw * 4, *below = above + gw * 4;
            for (size_t i = 0; i < gw * 4; i++) line[i] = above[i] + (below[i] - above[i]) * (v - row);
            BOOL covered = solid && y >= inset && y + inset < h;
            for (size_t x = 0; x < w; x++) {
                if (covered && x == margin + 1 && iw > 2) x = margin + iw - 1;
                float u = MAX(0, MIN((x + 0.5f) * gw / w - 0.5f, gw - 1.001f));
                size_t at = (size_t)u;
                float step = STEPS[y % 2][x % 2];
                for (int n = 0; n < 4; n++) {
                    float a = line[at * 4 + n], b = line[at * 4 + 4 + n];
                    px[y * bytes + x * 4 + n] = (uint8_t)MIN(a + (b - a) * (u - at) + step, 255);
                }
            }
        });
        if (polish_bits(image) == 16) {
            // A picture with more than eight bits goes on a canvas that keeps them.
            CGImageRef under = polish_taken(to);
            to = polish_canvas(space, w, h, 16, bare);
            if (to) CGContextDrawImage(to, CGRectMake(0, 0, w, h), under);
            CGImageRelease(under);
        }
    }
    free(behind);
    CGColorSpaceRelease(space);
    if (!to) return NULL;
    CGRect place = CGRectMake(margin, margin, iw, ih);
    CGContextSaveGState(to);
    if (corner > 0) {
        polish_round(to, place, corner);
        CGContextClip(to);
    }
    CGContextDrawImage(to, place, image);
    CGContextRestoreGState(to);
    // A thin line where the picture ends and what is behind looks like it.
    if (solid && !bare && margin && fabsf(back - seen.light) < 0.35f) {
        double thin = MAX(1, round(unit * 0.0007));
        polish_round(to, CGRectInset(place, thin / 2, thin / 2), corner - thin / 2);
        CGContextSetLineWidth(to, thin);
        CGFloat white = seen.light < 0.6f;
        CGContextSetRGBStrokeColor(to, white, white, white, white ? 0.16 : 0.10);
        CGContextStrokePath(to);
    }
    return polish_taken(to);
}

// ---- a smaller file ----

// The pixels of a picture as they are, not dimmed by how see-through they are:
// four bytes each, one row after another.
typedef struct { size_t w, h; uint8_t *px; BOOL clear; } Flat;

static Flat polish_flat(CGImageRef image, CGColorSpaceRef space) {
    Flat f = {CGImageGetWidth(image), CGImageGetHeight(image), NULL, NO};
    f.px = calloc(f.w * f.h, 4);
    BOOL alpha = vlad_has_alpha(image);
    CGContextRef to = f.px ? CGBitmapContextCreate(f.px, f.w, f.h, 8, f.w * 4, space,
        (CGBitmapInfo)(alpha ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast)) : NULL;
    if (!to) {
        free(f.px);
        f.px = NULL;
        return f;
    }
    CGContextSetBlendMode(to, kCGBlendModeCopy);
    CGContextDrawImage(to, CGRectMake(0, 0, f.w, f.h), image);
    CGContextRelease(to);
    for (size_t i = 0; i < f.w * f.h * 4; i += 4) {
        uint8_t *p = f.px + i;
        unsigned a = p[3];
        if (!alpha) p[3] = 255;
        else if (a < 255) {
            f.clear = YES;
            for (int c = 0; c < 3; c++) p[c] = a ? (uint8_t)MIN(255u, (p[c] * 255u + a / 2) / a) : 0;
        }
    }
    return f;
}

// How much of a picture is lost in another, block by block: what is seen is a dot
// or an edge that changes, not the average. The better of the two is 1.
typedef struct { double mean, worst; } Alike;

static Alike polish_alike(const uint8_t *was, const uint8_t *now, size_t w, size_t h, BOOL clear) {
    enum { SIDE = 8, STEPS = 1000 };
    size_t across = MAX(1, w / SIDE), down = MAX(1, h / SIDE);
    uint32_t *many = calloc(STEPS + 1, sizeof(uint32_t));
    double *sums = calloc(down, sizeof(double));
    uint32_t *lines = calloc(down * (STEPS + 1), sizeof(uint32_t));
    dispatch_apply(down, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t by) {
        for (size_t bx = 0; bx < across; bx++) {
            double least = 1;
            // What is see-through is judged over white and over black.
            for (int over = 0; over < (clear ? 2 : 1); over++) {
                float a = 0, b = 0, aa = 0, bb = 0, ab = 0, n = 0, tint[3] = {0};
                for (size_t y = by * SIDE; y < MIN(h, by * SIDE + SIDE); y++) {
                    for (size_t x = bx * SIDE; x < MIN(w, bx * SIDE + SIDE); x++) {
                        const uint8_t *p = was + (y * w + x) * 4, *q = now + (y * w + x) * 4;
                        float v[3], u[3];
                        for (int c = 0; c < 3; c++) {
                            v[c] = p[c], u[c] = q[c];
                            if (clear) v[c] = v[c] * p[3] / 255 + over * (255 - p[3]), u[c] = u[c] * q[3] / 255 + over * (255 - q[3]);
                            tint[c] += v[c] - u[c];
                        }
                        float i = 0.299f * v[0] + 0.587f * v[1] + 0.114f * v[2], j = 0.299f * u[0] + 0.587f * u[1] + 0.114f * u[2];
                        a += i, b += j, aa += i * i, bb += j * j, ab += i * j, n++;
                    }
                }
                a /= n, b /= n;
                float va = aa / n - a * a, vb = bb / n - b * b, both = ab / n - a * b;
                double s = ((2 * a * b + 6.5) * (2 * both + 58.5)) / ((a * a + b * b + 6.5) * (va + vb + 58.5));
                // A block of another colour is seen from further than one less sharp.
                float off = MAX(MAX(fabsf(tint[0]), fabsf(tint[1])), fabsf(tint[2])) / n;
                least = MIN(least, s - off * 0.006);
            }
            least = MAX(0, least);
            sums[by] += least;
            lines[by * (STEPS + 1) + (size_t)(least * STEPS)]++;
        }
    });
    Alike like = {0, 1};
    for (size_t y = 0; y < down; y++) {
        like.mean += sums[y] / (across * down);
        for (size_t i = 0; i <= STEPS; i++) many[i] += lines[y * (STEPS + 1) + i];
    }
    // The worst but for one block in a thousand.
    size_t seen = 0;
    for (size_t i = 0; i <= STEPS; i++) {
        seen += many[i];
        if (seen * 1000 > across * down) {
            like.worst = (double)i / STEPS;
            break;
        }
    }
    free(many);
    free(sums);
    free(lines);
    return like;
}

// ---- with fewer colours ----

// A colour of the picture, dimmed by how see-through it is, and how many pixels
// have it. "plain" is the commonest of those it stands for.
typedef struct { float v[4]; uint32_t many, plain, most; } Tone;

// Every colour there is, by its four bytes as one number.
typedef struct { uint32_t *key, *many; uint16_t *to; size_t room, count; } Colours;
// More than this is a photo, and 256 of them would not do.
enum { COLOURS = 1 << 20, TONES = 1 << 14, PALETTE = 256 };

static inline size_t polish_slot(const Colours *all, uint32_t key) {
    size_t at = (key * 2654435761u >> 7) & (all->room - 1);
    while (all->many[at] && all->key[at] != key) at = (at + 1) & (all->room - 1);
    return at;
}

static void polish_drop(Colours *all) {
    free(all->key);
    free(all->many);
    free(all->to);
}

static BOOL polish_count(Flat f, Colours *all) {
    all->room = COLOURS * 2;
    all->count = 0;
    all->key = malloc(all->room * 4);
    all->many = calloc(all->room, 4);
    all->to = malloc(all->room * 2);
    const uint32_t *px = (const uint32_t *)(const void *)f.px;
    size_t n = f.w * f.h, at = 0;
    uint32_t last = ~px[0];
    for (size_t i = 0; i < n; i++) {
        if (px[i] != last) {
            last = px[i];
            at = polish_slot(all, last);
            if (!all->many[at]) {
                if (++all->count > COLOURS) {
                    polish_drop(all);
                    return NO;
                }
                all->key[at] = last;
            }
        }
        all->many[at]++;
    }
    return YES;
}

static void polish_dimmed(uint32_t key, float *v) {
    const uint8_t *p = (const uint8_t *)&key;
    float a = p[3] / 255.0f;
    v[0] = p[0] * a, v[1] = p[1] * a, v[2] = p[2] * a, v[3] = p[3];
}

// How far apart two are, over black or over white: where it shows more.
static inline float polish_apart(const float *a, const float *b) {
    static const float WEIGHT[3] = {0.6f, 1.0f, 0.4f};
    float more = b[3] - a[3], sum = 0;
    for (int c = 0; c < 3; c++) {
        float black = a[c] - b[c], white = black + more;
        sum += WEIGHT[c] * MAX(black * black, white * white);
    }
    return sum;
}

static int polish_nearest(const float (*palette)[4], int count, const float *v) {
    int best = 0;
    float least = INFINITY;
    for (int i = 0; i < count; i++) {
        float d = polish_apart(palette[i], v);
        if (d < least) least = d, best = i;
    }
    return best;
}

// The colours of the picture as few enough tones to work with: those that are
// nearly the same, together.
static Tone *polish_tones(const Colours *all, size_t *count) {
    uint32_t mask = 0xFFFFFFFF;
    Tone *tones = malloc(MAX(all->count, 1) * sizeof(Tone));
    // Coarser and coarser, until they fit.
    for (int step = 0;; step++) {
        Colours seen = {calloc(all->room, 4), calloc(all->room, 4), NULL, all->room, 0};
        *count = 0;
        for (size_t i = 0; i < all->room; i++) {
            if (!all->many[i]) continue;
            uint32_t key = all->key[i] & mask;
            size_t at = polish_slot(&seen, key);
            if (!seen.many[at]) {
                seen.key[at] = key;
                seen.many[at] = (uint32_t)++*count;
                memset(&tones[*count - 1], 0, sizeof(Tone));
            }
            Tone *t = &tones[seen.many[at] - 1];
            float v[4], n = all->many[i];
            polish_dimmed(all->key[i], v);
            for (int c = 0; c < 4; c++) t->v[c] += (v[c] - t->v[c]) * n / (t->many + n);
            t->many += all->many[i];
            if (all->many[i] > t->most) t->most = all->many[i], t->plain = all->key[i];
        }
        polish_drop(&seen);
        if (*count <= TONES || step == 5) return tones;
        mask = ((uint32_t[]){0xFEFEFEFE, 0xFCFCFCFC, 0xF8F8F8F8, 0xF0F0F0F0, 0xE0E0E0E0})[step];
    }
}

// The colours that stand for all: the box of colours with most lost in it is cut in
// two until there are enough, and then each one settles in the middle of its own.
static int polish_palette(Tone *tones, size_t count, int most, float (*palette)[4], uint32_t *plain) {
    typedef struct { size_t from, to; float mean[4], lost, wide[4]; } Box;
    Box boxes[PALETTE];
    // A small thing counts too, if less than a wide one.
    float (^weight)(const Tone *) = ^(const Tone *t) { return powf(t->many, 0.55f); };
    void (^measure)(Box *) = ^(Box *b) {
        double sum[4] = {0}, square[4] = {0}, n = 0;
        for (size_t i = b->from; i < b->to; i++) {
            double k = weight(&tones[i]);
            for (int c = 0; c < 4; c++) sum[c] += tones[i].v[c] * k, square[c] += tones[i].v[c] * tones[i].v[c] * k;
            n += k;
        }
        b->lost = 0;
        for (int c = 0; c < 4; c++) {
            b->mean[c] = (float)(sum[c] / n);
            b->wide[c] = (float)MAX(0, square[c] - sum[c] * sum[c] / n) * (float[]){0.6f, 1, 0.4f, 1}[c];
            b->lost += b->wide[c];
        }
    };
    boxes[0] = (Box){0, count, {0}, 0, {0}};
    measure(&boxes[0]);
    int have = 1;
    while (have < most) {
        int widest = 0;
        for (int i = 1; i < have; i++) if (boxes[i].lost > boxes[widest].lost) widest = i;
        Box *b = &boxes[widest];
        if (b->lost < 0.01f) break;
        int c = 0;
        for (int i = 1; i < 4; i++) if (b->wide[i] > b->wide[c]) c = i;
        size_t i = b->from, j = b->to;
        while (i < j) {
            if (tones[i].v[c] < b->mean[c]) i++;
            else {
                Tone t = tones[--j];
                tones[j] = tones[i];
                tones[i] = t;
            }
        }
        if (i == b->from || i == b->to) {
            b->lost = 0;
            continue;
        }
        boxes[have] = (Box){i, b->to, {0}, 0, {0}};
        b->to = i;
        measure(b);
        measure(&boxes[have++]);
    }
    for (int i = 0; i < have; i++) memcpy(palette[i], boxes[i].mean, sizeof palette[i]);
    uint8_t *mine = malloc(count);
    for (int pass = 0; pass < 6; pass++) {
        dispatch_apply(count / 1024 + 1, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t part) {
            for (size_t i = part * 1024; i < MIN(count, part * 1024 + 1024); i++) mine[i] = (uint8_t)polish_nearest((const float (*)[4])palette, have, tones[i].v);
        });
        double sum[PALETTE][4] = {0}, n[PALETTE] = {0};
        for (size_t i = 0; i < count; i++) {
            double k = weight(&tones[i]);
            for (int c = 0; c < 4; c++) sum[mine[i]][c] += tones[i].v[c] * k;
            n[mine[i]] += k;
        }
        for (int i = 0; i < have; i++) if (n[i] > 0) for (int c = 0; c < 4; c++) palette[i][c] = (float)(sum[i][c] / n[i]);
    }
    // A flat background keeps its exact colour: one that most of its own have.
    uint32_t most_of[PALETTE] = {0};
    uint64_t all[PALETTE] = {0};
    for (size_t i = 0; i < count; i++) {
        int p = mine[i];
        all[p] += tones[i].many;
        if (tones[i].most > most_of[p]) most_of[p] = tones[i].most, plain[p] = tones[i].plain;
    }
    for (int i = 0; i < have; i++) {
        uint8_t *p = (uint8_t *)&plain[i];
        if (most_of[i] * 5ull < all[i] * 2) {
            float a = MIN(MAX(roundf(palette[i][3]), 0), 255);
            for (int c = 0; c < 3; c++) p[c] = a > 0 ? (uint8_t)MIN(MAX(roundf(palette[i][c] * 255 / a), 0), 255) : 0;
            p[3] = (uint8_t)a;
        }
        polish_dimmed(plain[i], palette[i]);
    }
    free(mine);
    return have;
}

static void polish_chunk(NSMutableData *to, const char *name, const void *bytes, size_t n) {
    static uint32_t table[256];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
            table[i] = c;
        }
    });
    uint32_t size = CFSwapInt32HostToBig((uint32_t)n), sum = 0xFFFFFFFF;
    for (int i = 0; i < 4; i++) sum = table[(sum ^ (uint8_t)name[i]) & 255] ^ (sum >> 8);
    for (size_t i = 0; i < n; i++) sum = table[(sum ^ ((const uint8_t *)bytes)[i]) & 255] ^ (sum >> 8);
    sum = CFSwapInt32HostToBig(~sum);
    [to appendBytes:&size length:4];
    [to appendBytes:name length:4];
    [to appendBytes:bytes length:n];
    [to appendBytes:&sum length:4];
}

// What a PNG takes: the system packs without the two ends that go around it.
static NSData *polish_packed(NSData *raw) {
    NSData *bare = [raw compressedDataUsingAlgorithm:NSDataCompressionAlgorithmZlib error:nil];
    if (!bare) return nil;
    uint32_t a = 1, b = 0;
    const uint8_t *at = raw.bytes;
    for (size_t left = raw.length; left;) {
        size_t some = MIN(left, (size_t)5552);
        left -= some;
        while (some--) a += *at++, b += a;
        a %= 65521, b %= 65521;
    }
    NSMutableData *out = [NSMutableData dataWithBytes:"\x78\x9c" length:2];
    uint32_t sum = CFSwapInt32HostToBig(b << 16 | a);
    [out appendData:bare];
    [out appendBytes:&sum length:4];
    return out;
}

// ImageIO writes no PNG with a palette that has see-through colours, so this does.
static NSData *polish_indexed(const uint8_t *index, size_t w, size_t h, const uint32_t *palette, int count, CGColorSpaceRef space, double dpi) {
    // Few enough colours go two, four or eight to a byte.
    int bits = count <= 2 ? 1 : count <= 4 ? 2 : count <= 16 ? 4 : 8;
    size_t row = (w * bits + 7) / 8 + 1;
    NSMutableData *raw = [NSMutableData dataWithLength:row * h];
    uint8_t *to = raw.mutableBytes;
    for (size_t y = 0; y < h; y++) {
        uint8_t *line = to + y * row + 1;
        if (bits == 8) memcpy(line, index + y * w, w);
        else for (size_t x = 0; x < w; x++) line[x * bits / 8] |= index[y * w + x] << (8 - bits - x * bits % 8);
    }
    NSData *packed = polish_packed(raw);
    if (!packed) return nil;
    NSMutableData *out = [NSMutableData dataWithBytes:"\x89PNG\r\n\x1a\n" length:8];
    uint32_t size[2] = {CFSwapInt32HostToBig((uint32_t)w), CFSwapInt32HostToBig((uint32_t)h)};
    uint8_t head[13] = {0};
    memcpy(head, size, 8);
    head[8] = (uint8_t)bits, head[9] = 3;
    polish_chunk(out, "IHDR", head, 13);
    NSString *name = CFBridgingRelease(CGColorSpaceCopyName(space));
    NSData *profile = CFBridgingRelease(CGColorSpaceCopyICCData(space));
    if ([name isEqualToString:(__bridge NSString *)kCGColorSpaceSRGB]) polish_chunk(out, "sRGB", "\0", 1);
    else if (profile) {
        NSMutableData *about = [NSMutableData dataWithBytes:"Profile\0\0" length:9];
        [about appendData:polish_packed(profile)];
        polish_chunk(out, "iCCP", about.bytes, about.length);
    }
    if (dpi >= 1) {
        uint32_t metre = CFSwapInt32HostToBig((uint32_t)lround(dpi / 0.0254));
        uint8_t dots[9] = {0};
        memcpy(dots, &metre, 4);
        memcpy(dots + 4, &metre, 4);
        dots[8] = 1;
        polish_chunk(out, "pHYs", dots, 9);
    }
    uint8_t colours[PALETTE * 3], clear[PALETTE];
    int last = 0;
    for (int i = 0; i < count; i++) {
        const uint8_t *p = (const uint8_t *)&palette[i];
        memcpy(colours + i * 3, p, 3);
        clear[i] = p[3];
        if (p[3] < 255) last = i + 1;
    }
    polish_chunk(out, "PLTE", colours, (size_t)count * 3);
    if (last) polish_chunk(out, "tRNS", clear, (size_t)last);
    polish_chunk(out, "IDAT", packed.bytes, packed.length);
    polish_chunk(out, "IEND", NULL, 0);
    return out;
}

// Which colour of the palette each pixel takes. "spread": what one is off by goes to
// its neighbours, so that a soft change does not turn into steps.
static uint8_t *polish_mapped(Flat f, Colours *all, const float (*palette)[4], int count, BOOL spread) {
    uint8_t *index = malloc(f.w * f.h);
    const uint32_t *px = (const uint32_t *)(const void *)f.px;
    if (!spread) {
        dispatch_apply(f.h, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t y) {
            uint32_t last = ~px[y * f.w];
            uint8_t to = 0;
            for (size_t i = y * f.w; i < (y + 1) * f.w; i++) {
                if (px[i] != last) last = px[i], to = (uint8_t)all->to[polish_slot(all, last)];
                index[i] = to;
            }
        });
        return index;
    }
    // The nearest to a colour that is not in the picture, found the first time.
    enum { CELLS = 1 << 19 };
    uint16_t *near = calloc(CELLS, 2);
    float *lines = calloc((f.w + 2) * 8, sizeof(float)), *here = lines + 4, *below = here + (f.w + 2) * 4;
    for (size_t y = 0; y < f.h; y++) {
        for (size_t x = 0; x < f.w; x++) {
            size_t i = y * f.w + x;
            float want[4], off = 0;
            polish_dimmed(px[i], want);
            for (int c = 0; c < 4; c++) off += fabsf(here[x * 4 + c]);
            int to;
            // A flat colour stays flat.
            if (off < 1.5f || !f.px[i * 4 + 3]) to = all->to[polish_slot(all, px[i])];
            else {
                for (int c = 0; c < 4; c++) want[c] = MIN(MAX(want[c] + here[x * 4 + c], 0), 255);
                for (int c = 0; c < 3; c++) want[c] = MIN(want[c], want[3]);
                size_t cell = f.clear ? ((size_t)want[0] >> 3) << 14 | ((size_t)want[1] >> 3) << 9 | ((size_t)want[2] >> 3) << 4 | (size_t)want[3] >> 4
                    : ((size_t)want[0] >> 2) << 12 | ((size_t)want[1] >> 2) << 6 | (size_t)want[2] >> 2;
                if (!near[cell]) near[cell] = (uint16_t)(polish_nearest(palette, count, want) + 1);
                to = near[cell] - 1;
            }
            index[i] = (uint8_t)to;
            for (int c = 0; c < 4; c++) {
                float e = f.px[i * 4 + 3] ? MIN(MAX((want[c] - palette[to][c]) * 0.85f, -24), 24) / 16 : 0;
                here[(x + 1) * 4 + c] += e * 7;
                if (x) below[(x - 1) * 4 + c] += e * 3;
                below[x * 4 + c] += e * 5;
                below[(x + 1) * 4 + c] += e;
            }
        }
        float *was = here;
        here = below, below = was;
        memset(below, 0, (f.w + 1) * 4 * sizeof(float));
    }
    free(near);
    free(lines);
    return index;
}

// Half the size, each pixel the average of four: what the dots of a spread colour
// look like from a step back.
static uint8_t *polish_half(const uint8_t *px, size_t w, size_t h) {
    size_t hw = w / 2, hh = h / 2;
    uint8_t *out = malloc(MAX(hw * hh, 1) * 4);
    for (size_t y = 0; y < hh; y++) {
        for (size_t x = 0; x < hw; x++) {
            const uint8_t *p = px + (y * 2 * w + x * 2) * 4, *four[4] = {p, p + 4, p + w * 4, p + w * 4 + 4};
            unsigned sum[3] = {0}, a = 0;
            for (int i = 0; i < 4; i++) {
                a += four[i][3];
                for (int c = 0; c < 3; c++) sum[c] += four[i][c] * four[i][3];
            }
            uint8_t *to = out + (y * hw + x) * 4;
            for (int c = 0; c < 3; c++) to[c] = a ? (uint8_t)((sum[c] + a / 2) / a) : 0;
            to[3] = (uint8_t)((a + 2) / 4);
        }
    }
    return out;
}

// The picture with at most so many colours, if that holds up; whatever it looks
// like if "anyhow".
static NSData *polish_few(Flat f, CGColorSpaceRef space, double dpi, int most, BOOL anyhow) {
    Colours all;
    if (!polish_count(f, &all)) return nil;
    size_t count;
    float palette[PALETTE][4];
    uint32_t plain[PALETTE] = {0};
    BOOL exact = all.count <= (size_t)most;
    int have = 0;
    if (exact) {
        for (size_t i = 0; i < all.room; i++) {
            if (!all.many[i]) continue;
            all.to[i] = (uint16_t)have;
            plain[have++] = all.key[i];
        }
    } else {
        Tone *tones = polish_tones(&all, &count);
        have = polish_palette(tones, count, most, palette, plain);
        free(tones);
        const float (*to)[4] = (const float (*)[4])palette;
        const Colours *from = &all;
        dispatch_apply(all.room / 4096, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t part) {
            for (size_t i = part * 4096; i < part * 4096 + 4096; i++) {
                if (!from->many[i]) continue;
                float v[4];
                polish_dimmed(from->key[i], v);
                from->to[i] = (uint16_t)polish_nearest(to, have, v);
            }
        });
    }
    NSData *made = nil;
    // Plain first. Spread, it is larger, and only worth it where there is no JPEG.
    for (int spread = 0; spread < (f.clear || anyhow ? 2 : 1) && !made; spread++) {
        if (anyhow && !spread && !exact) continue;
        uint8_t *index = polish_mapped(f, &all, (const float (*)[4])palette, have, spread);
        BOOL holds = exact || anyhow;
        if (!holds) {
            uint32_t *now = malloc(f.w * f.h * 4);
            for (size_t i = 0; i < f.w * f.h; i++) now[i] = plain[index[i]];
            if (!spread) {
                Alike like = polish_alike(f.px, (uint8_t *)now, f.w, f.h, f.clear);
                holds = like.mean >= 0.996 && like.worst >= 0.95;
            } else if (f.w > 1 && f.h > 1) {
                uint8_t *a = polish_half(f.px, f.w, f.h), *b = polish_half((uint8_t *)now, f.w, f.h);
                Alike like = polish_alike(a, b, f.w / 2, f.h / 2, f.clear);
                holds = like.mean >= 0.97 && like.worst >= 0.40;
                free(a);
                free(b);
            }
            free(now);
        }
        if (holds) made = polish_indexed(index, f.w, f.h, plain, have, space, dpi);
        free(index);
    }
    polish_drop(&all);
    return made;
}

// ---- and the smallest of all ----

static CGImageRef polish_image(Flat f, CGColorSpaceRef space) CF_RETURNS_RETAINED {
    CGContextRef from = CGBitmapContextCreate(f.px, f.w, f.h, 8, f.w * 4, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    return from ? polish_taken(from) : NULL;
}

static NSData *polish_lossy(CGImageRef image, UTType *type, double quality, double dpi) {
    NSMutableDictionary *about = polish_about(dpi);
    about[(id)kCGImageDestinationLossyCompressionQuality] = @(quality);
    return vlad_encoded(@[(__bridge id)image], type.identifier, about);
}

// The least that still looks the same. At the top of the scale nobody can tell, and
// the grain of a photo is never quite the same; but if something in it is another
// thing altogether, such as thin lines of strong colours, it is not for this.
static NSData *polish_alike_lossy(Flat f, CGImageRef image, CGColorSpaceRef space, UTType *type, double dpi) {
    NSData *made = nil;
    Alike like = {0, 0};
    for (double quality = 0.60; quality < 0.86; quality += 0.05) {
        @autoreleasepool {
            made = polish_lossy(image, type, quality, dpi);
            CGImageSourceRef from = made ? CGImageSourceCreateWithData((__bridge CFDataRef)made, NULL) : NULL;
            CGImageRef back = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
            if (from) CFRelease(from);
            if (!back) return nil;
            Flat now = polish_flat(back, space);
            CGImageRelease(back);
            if (!now.px) return nil;
            like = polish_alike(f.px, now.px, f.w, f.h, NO);
            free(now.px);
            if (like.mean >= 0.988 && like.worst >= 0.94) break;
        }
    }
    return like.worst >= 0.80 ? made : nil;
}

// Under so many bytes whatever it takes: first less quality, and then less size.
static NSData *polish_under(CGImageRef image, CGColorSpaceRef space, VladSqueeze want, size_t *w, size_t *h) {
    for (double part = 1; part > 0;) {
        @autoreleasepool {
            CGImageRef small = vlad_resize(image, part, NO);
            Flat f = small ? polish_flat(small, space) : (Flat){0};
            CGImageRef solid = f.px && !f.clear ? polish_image(f, space) : NULL;
            NSData *made = nil;
            BOOL fits = NO;
            size_t least = SIZE_MAX;
            // A drawing keeps its edges with a few colours better than as a JPEG.
            for (int few = PALETTE / 2; solid && few >= 16 && !fits; few /= 2) {
                made = polish_few(f, space, want.dpi, few, NO);
                if (!made) break;
                least = MIN(least, made.length);
                fits = made.length <= want.under;
            }
            for (int step = 0; f.px && step < 4 && !fits; step++) {
                if (solid) made = polish_lossy(solid, want.heic ? UTTypeHEIC : UTTypeJPEG, 0.75 - step * 0.12, want.dpi);
                else made = polish_few(f, space, want.dpi, PALETTE >> step, YES);
                // Too many colours to count.
                if (!made) made = vlad_picture_png(small, want.dpi), step = 4;
                if (!made) break;
                least = MIN(least, made.length);
                fits = made.length <= want.under;
                // Not even the last step would do.
                if (made.length * 0.4 > want.under) break;
            }
            if (small) CGImageRelease(small);
            if (solid) CGImageRelease(solid);
            free(f.px);
            *w = f.w, *h = f.h;
            if (!made || fits) return made;
            // Next to a dot, and still over: it cannot be.
            if (MAX(f.w, f.h) <= 16) return nil;
            part *= MIN(MAX(sqrt((double)want.under / least), 0.4), 0.9);
        }
    }
    return nil;
}

NSData *vlad_compress(CGImageRef image, VladSqueeze want, VladSqueezed *got) {
    VladSqueezed spare;
    if (!got) got = &spare;
    *got = (VladSqueezed){VLAD_POLISH_FAILED, 0, 0, 0, YES};
    if (!image || (double)CGImageGetWidth(image) * CGImageGetHeight(image) > POLISH_MOST) return nil;
    CGColorSpaceRef space = polish_space(image);
    Flat f = polish_flat(image, space);
    if (!f.px) {
        CGColorSpaceRelease(space);
        return nil;
    }
    got->wide = f.w, got->high = f.h;
    NSMutableArray<NSData *> *all = [NSMutableArray array];
    void (^add)(NSData *) = ^(NSData *one) { if (one) [all addObject:one]; };
    CGImageRef solid = f.clear ? NULL : polish_image(f, space);
    add(polish_few(f, space, want.dpi, PALETTE, NO));
    if (solid) {
        add(polish_alike_lossy(f, solid, space, UTTypeJPEG, want.dpi));
        if (want.heic) add(polish_alike_lossy(f, solid, space, UTTypeHEIC, want.dpi));
    }
    // The same, dot by dot, only better packed.
    if (!all.count) add(vlad_picture_png(solid ?: image, want.dpi));
    if (solid) CGImageRelease(solid);
    free(f.px);
    NSData *best = nil;
    for (NSData *one in all) if (!best || one.length < best.length) best = one;
    if (best && want.under && best.length > want.under) {
        best = polish_under(image, space, want, &got->wide, &got->high);
        got->same = NO;
        if (!best) got->how = VLAD_NO_GAIN;
    }
    CGColorSpaceRelease(space);
    if (!best) return nil;
    // So little that it is not worth another copy.
    if (want.before && best.length * 100.0 > want.before * 95.0) {
        got->how = VLAD_NO_GAIN;
        return nil;
    }
    got->how = VLAD_POLISH_DONE;
    got->bytes = best.length;
    return best;
}

// ---- what an image of the history really is ----

NSString *vlad_picture_kind(NSData *data) {
    const uint8_t *b = data.bytes;
    if (data.length < 12) return nil;
    if (!memcmp(b, "\x89PNG", 4)) return @"png";
    if (!memcmp(b, "\xff\xd8\xff", 3)) return @"jpg";
    if (!memcmp(b + 4, "ftyphei", 7) || !memcmp(b + 4, "ftypmif1", 8)) return @"heic";
    return nil;
}

NSPasteboardType vlad_picture_type(NSString *kind) {
    if ([kind isEqualToString:@"jpg"]) return UTTypeJPEG.identifier;
    return [kind isEqualToString:@"heic"] ? UTTypeHEIC.identifier : NSPasteboardTypePNG;
}

NSString *vlad_picture_named(NSString *name, NSData *data) {
    NSString *kind = vlad_picture_kind(data), *now = name.pathExtension;
    if (!kind || !now.length || [now.lowercaseString isEqualToString:kind]) return name;
    return [name.stringByDeletingPathExtension stringByAppendingPathExtension:kind];
}

// ---- asked from the menu of a card ----

// What is asked for, as in polish.blood.
enum { POLISH_CUT = 1, POLISH_BACKDROP = 2, POLISH_RESIZE = 3, POLISH_COMPRESS = 4 };

// By the copy they are made of: how many changes the clipboard had when it was
// asked for, and what came of it, until Blood says whether it is still wanted.
// Nothing is written before that: deleting the card or quitting leaves nothing.
static NSMutableDictionary<NSNumber *, NSNumber *> *polish_asked;
static NSMutableDictionary<NSNumber *, NSData *> *polish_made;

// What came as a JPEG goes on as one: as a PNG it would be larger than it was.
static NSData *polish_file(CGImageRef image, double dpi, BOOL lossy) {
    if (lossy && !vlad_has_alpha(image)) return polish_lossy(image, UTTypeJPEG, 0.9, dpi);
    return vlad_picture_png(image, dpi);
}

// "said" goes to Blood: how it ended or, of a smaller file, 100 and by how much.
static NSData *polish_job(NSString *path, uint64_t what, uint64_t percent, uint32_t colour, uint64_t *said) {
    *said = VLAD_POLISH_FAILED;
    double dpi = 0;
    CGImageRef image = vlad_picture_open(path, &dpi), out = NULL;
    if (!image) return nil;
    NSData *was = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil], *made = nil;
    if (what == POLISH_COMPRESS) {
        VladSqueezed got;
        made = vlad_compress(image, (VladSqueeze){.before = was.length, .dpi = dpi}, &got);
        *said = made ? 100 + (was.length - made.length) * 100 / was.length : got.how;
    } else {
        VladPolished how = VLAD_POLISH_DONE;
        VladBackdrop look = VLAD_BACKDROP_USUAL;
        look.colour = colour;
        if (what == POLISH_CUT) out = vlad_cut_out(image, YES, &how);
        else if (what == POLISH_BACKDROP) out = vlad_backdrop(image, look);
        else if (what == POLISH_RESIZE) out = vlad_resize(image, percent / 100.0, NO);
        made = out ? polish_file(out, dpi, ![vlad_picture_kind(was) ?: @"png" isEqualToString:@"png"]) : nil;
        *said = made ? VLAD_POLISH_DONE : how == VLAD_NO_SUBJECT ? how : VLAD_POLISH_FAILED;
    }
    if (out) CGImageRelease(out);
    CGImageRelease(image);
    return made;
}

uint64_t vlad_polish(uint64_t id, const uint8_t *path, size_t n, uint64_t what, uint64_t percent) {
    // One after another: two large ones at once would take the memory of both.
    static dispatch_queue_t queue;
    @autoreleasepool {
        if (!queue) {
            queue = dispatch_queue_create("vlad.polish", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
            polish_asked = [NSMutableDictionary dictionary];
            polish_made = [NSMutableDictionary dictionary];
        }
        if (polish_asked[@(id)]) return 0;
        polish_asked[@(id)] = @(vlad_changes());
        NSString *file = vlad_string(path, n);
        VladSkin skin = vlad_skin_now();
        uint32_t colour = (uint32_t)lround(skin.red * 255) << 16 | (uint32_t)lround(skin.green * 255) << 8 | (uint32_t)lround(skin.blue * 255);
        dispatch_async(queue, ^{
            @autoreleasepool {
                uint64_t said;
                NSData *made = polish_job(file, what, percent, colour, &said);
                dispatch_async(dispatch_get_main_queue(), ^{
                    polish_made[@(id)] = made;
                    vlad_tell(VLAD_POLISHED, id, said);
                });
            }
        });
        return 1;
    }
}

uint64_t vlad_polished(uint64_t id, uint64_t keep) {
    @autoreleasepool {
        NSData *made = polish_made[@(id)];
        NSNumber *asked = polish_asked[@(id)];
        [polish_made removeObjectForKey:@(id)];
        [polish_asked removeObjectForKey:@(id)];
        if (!keep || !made || !asked) return 0;
        NSInteger before = vlad_changes();
        vlad_keep_picture(made, asked.integerValue);
        // What Vlad put there itself does not count as something copied since.
        for (NSNumber *other in polish_asked.allKeys) {
            if (polish_asked[other].integerValue == before) polish_asked[other] = @(vlad_changes());
        }
        return 1;
    }
}
