// Common to a.m, b.m and c.m: a tiny software renderer for Liquid Glass, with
// no window and no GPU. Shapes are CGPaths; their thickness comes from a
// distance field, and each piece of glass bends what is already drawn below it.
// Everything is measured on a canvas of 1024, with y growing downwards.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

static const double SIDE = 824, EDGE = 100, ROUND = 186;

typedef struct { double r, g, b; } RGB;
static inline RGB rgb(double r, double g, double b) { return (RGB){r / 255, g / 255, b / 255}; }
static inline double clamp01(double v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
static inline double mixd(double a, double b, double t) { return a + (b - a) * t; }
static inline double smooth(double a, double b, double v) {
    double t = clamp01((v - a) / (b - a));
    return t * t * (3 - 2 * t);
}

// The buffer being drawn: side x side pixels of opaque colour.
typedef struct {
    int side;      // pixels rendered
    int target;    // pixels of the icon being made
    double k;      // pixels per canvas unit
    float *px;     // rgb
} Img;

// ---------------------------------------------------------------- filters

static void box1(float *src, float *dst, int n, int stride, int r) {
    float sum = 0, w = 1.0f / (2 * r + 1);
    for (int i = -r; i <= r; i++) sum += src[(i < 0 ? 0 : i >= n ? n - 1 : i) * stride];
    for (int i = 0; i < n; i++) {
        dst[i * stride] = sum * w;
        int a = i + r + 1, b = i - r;
        sum += src[(a >= n ? n - 1 : a) * stride] - src[(b < 0 ? 0 : b) * stride];
    }
}

// Three box passes, close to a Gaussian of the given sigma in pixels.
static void blurPlane(float *p, int side, double sigma, int step) {
    int r = (int)lround(sigma);
    if (r < 1) return;
    float *tmp = malloc(sizeof(float) * (size_t)side * side * step);
    for (int pass = 0; pass < 3; pass++) {
        for (int c = 0; c < step; c++) {
            for (int y = 0; y < side; y++) box1(p + (size_t)y * side * step + c, tmp + (size_t)y * side * step + c, side, step, r);
            for (int x = 0; x < side; x++) box1(tmp + (size_t)x * step + c, p + (size_t)x * step + c, side, side * step, r);
        }
    }
    free(tmp);
}

// ---------------------------------------------------------------- distances

static void edt1(const double *f, double *d, int *v, double *z, int n) {
    int k = 0;
    v[0] = 0; z[0] = -1e20; z[1] = 1e20;
    for (int q = 1; q < n; q++) {
        double s = ((f[q] + (double)q * q) - (f[v[k]] + (double)v[k] * v[k])) / (2.0 * q - 2.0 * v[k]);
        while (s <= z[k]) {
            k--;
            s = ((f[q] + (double)q * q) - (f[v[k]] + (double)v[k] * v[k])) / (2.0 * q - 2.0 * v[k]);
        }
        k++; v[k] = q; z[k] = s; z[k + 1] = 1e20;
    }
    k = 0;
    for (int q = 0; q < n; q++) {
        while (z[k + 1] < q) k++;
        d[q] = (double)(q - v[k]) * (q - v[k]) + f[v[k]];
    }
}

// For each pixel where the coverage says "want", its distance to the nearest
// pixel where it does not.
static void edt(const float *cover, int side, int want, float *out) {
    double *g = malloc(sizeof(double) * (size_t)side * side);
    double *f = malloc(sizeof(double) * side), *d = malloc(sizeof(double) * side), *z = malloc(sizeof(double) * (side + 1));
    int *v = malloc(sizeof(int) * side);
    for (size_t i = 0; i < (size_t)side * side; i++) g[i] = ((cover[i] >= 0.5f) == want) ? 1e12 : 0;
    for (int x = 0; x < side; x++) {
        for (int y = 0; y < side; y++) f[y] = g[(size_t)y * side + x];
        edt1(f, d, v, z, side);
        for (int y = 0; y < side; y++) g[(size_t)y * side + x] = d[y];
    }
    for (int y = 0; y < side; y++) {
        edt1(g + (size_t)y * side, d, v, z, side);
        for (int x = 0; x < side; x++) out[(size_t)y * side + x] = (float)sqrt(d[x]);
    }
    free(g); free(f); free(d); free(z); free(v);
}

typedef struct {
    float *cover;  // 0..1
    float *dist;   // canvas units, positive inside
    float *soft;   // the same, smoothed: where the surface leans to
    double minX, minY, maxX, maxY;  // canvas units
} Shape;

typedef void (^Painter)(CGContextRef);

static float *coverage(const Img *img, Painter paint) {
    int side = img->side;
    uint8_t *bytes = calloc((size_t)side * side, 1);
    CGColorSpaceRef grey = CGColorSpaceCreateDeviceGray();
    CGContextRef to = CGBitmapContextCreate(bytes, side, side, 8, side, grey, (CGBitmapInfo)kCGImageAlphaNone);
    CGColorSpaceRelease(grey);
    CGContextTranslateCTM(to, 0, side);
    CGContextScaleCTM(to, img->k, -img->k);
    CGContextSetGrayFillColor(to, 1, 1);
    CGContextSetGrayStrokeColor(to, 1, 1);
    paint(to);
    CGContextRelease(to);
    float *c = malloc(sizeof(float) * (size_t)side * side);
    for (size_t i = 0; i < (size_t)side * side; i++) c[i] = bytes[i] / 255.0f;
    free(bytes);
    return c;
}

static Shape shape(const Img *img, double bevel, Painter paint) {
    int side = img->side;
    size_t n = (size_t)side * side;
    Shape s;
    s.cover = coverage(img, paint);
    float *in = malloc(sizeof(float) * n), *out = malloc(sizeof(float) * n);
    edt(s.cover, side, 1, in);
    edt(s.cover, side, 0, out);
    s.dist = malloc(sizeof(float) * n);
    s.soft = malloc(sizeof(float) * n);
    int x0 = side, y0 = side, x1 = 0, y1 = 0;
    for (size_t i = 0; i < n; i++) {
        double d = s.cover[i] >= 0.5f ? in[i] - 0.5 : -(out[i] - 0.5);
        if (s.cover[i] > 0.02f && s.cover[i] < 0.98f) d = s.cover[i] - 0.5;
        s.dist[i] = (float)(d / img->k);
        s.soft[i] = s.dist[i];
        if (s.cover[i] > 0) {
            int x = (int)(i % side), y = (int)(i / side);
            if (x < x0) x0 = x;
            if (x > x1) x1 = x;
            if (y < y0) y0 = y;
            if (y > y1) y1 = y;
        }
    }
    s.minX = x0 / img->k; s.maxX = x1 / img->k; s.minY = y0 / img->k; s.maxY = y1 / img->k;
    blurPlane(s.dist, side, 1.2 * img->k, 1);
    blurPlane(s.soft, side, MAX(3, bevel * 0.3) * img->k, 1);
    free(in); free(out);
    return s;
}

static void freeShape(Shape s) { free(s.cover); free(s.dist); free(s.soft); }

// ---------------------------------------------------------------- paths

__attribute__((unused)) static void addRound(CGContextRef to, double x, double y, double w, double h, double r) {
    r = MIN(r, MIN(w, h) / 2);
    CGPathRef p = CGPathCreateWithRoundedRect(CGRectMake(x, y, w, h), r, r, NULL);
    CGContextAddPath(to, p);
    CGPathRelease(p);
}

// A square whose corners ease into its sides, as the system's do.
static void addSquircle(CGContextRef to, CGRect r, double radius) {
    double a = MIN(radius * 1.32, MIN(r.size.width, r.size.height) / 2), n = 2.75;
    double cx[4] = {CGRectGetMaxX(r) - a, CGRectGetMinX(r) + a, CGRectGetMinX(r) + a, CGRectGetMaxX(r) - a};
    double cy[4] = {CGRectGetMaxY(r) - a, CGRectGetMaxY(r) - a, CGRectGetMinY(r) + a, CGRectGetMinY(r) + a};
    for (int c = 0; c < 4; c++) {
        for (int i = 0; i <= 64; i++) {
            double t = (c + i / 64.0) * M_PI_2, x = cos(t), y = sin(t);
            double px = cx[c] + copysign(pow(fabs(x), 2 / n), x) * a;
            double py = cy[c] + copysign(pow(fabs(y), 2 / n), y) * a;
            if (c == 0 && i == 0) CGContextMoveToPoint(to, px, py);
            else CGContextAddLineToPoint(to, px, py);
        }
    }
    CGContextClosePath(to);
}

// ---------------------------------------------------------------- background

// The same for the three: deep red falling from the top into near black.
static RGB backdrop(double x, double y) {
    static const double at[] = {0, 0.24, 0.50, 0.75, 1};
    static const double c[][3] = {{158, 13, 38}, {108, 9, 29}, {49, 6, 17}, {20, 7, 11}, {10, 6, 8}};
    double t = clamp01((y - EDGE) / SIDE);
    int i = 0;
    while (i < 3 && t > at[i + 1]) i++;
    double f = (t - at[i]) / (at[i + 1] - at[i]);
    f = clamp01(f);
    RGB o = rgb(mixd(c[i][0], c[i + 1][0], f), mixd(c[i][1], c[i + 1][1], f), mixd(c[i][2], c[i + 1][2], f));
    double glow = 0.36 * clamp01(1 - hypot(x - 512, (y - 60) * 1.1) / 560);
    o.r = mixd(o.r, 1.0, glow);
    o.g = mixd(o.g, 46 / 255.0, glow);
    o.b = mixd(o.b, 76 / 255.0, glow);
    return o;
}

static void sample(const float *p, int side, double x, double y, double out[3]) {
    x = x < 0 ? 0 : x > side - 1.001 ? side - 1.001 : x;
    y = y < 0 ? 0 : y > side - 1.001 ? side - 1.001 : y;
    int xi = (int)x, yi = (int)y;
    double fx = x - xi, fy = y - yi;
    const float *a = p + ((size_t)yi * side + xi) * 3, *b = a + 3, *c = a + (size_t)side * 3, *d = c + 3;
    for (int n = 0; n < 3; n++) out[n] = mixd(mixd(a[n], b[n], fx), mixd(c[n], d[n], fx), fy);
}

// ---------------------------------------------------------------- shadow

// Darkens what lies around a shape (not under its glass).
__attribute__((unused)) static void castShadow(Img *img, Shape s, double dx, double dy, double sigma, double alpha, double under) {
    int side = img->side;
    float *m = malloc(sizeof(float) * (size_t)side * side);
    int ox = (int)lround(dx * img->k), oy = (int)lround(dy * img->k);
    for (int y = 0; y < side; y++) {
        for (int x = 0; x < side; x++) {
            int u = x - ox, v = y - oy;
            m[(size_t)y * side + x] = (u >= 0 && v >= 0 && u < side && v < side) ? s.cover[(size_t)v * side + u] : 0;
        }
    }
    blurPlane(m, side, sigma * img->k, 1);
    for (size_t i = 0; i < (size_t)side * side; i++) {
        double a = alpha * m[i] * (1 - s.cover[i] * (1 - under));
        for (int n = 0; n < 3; n++) img->px[i * 3 + n] *= (float)(1 - a);
    }
    free(m);
}

// ---------------------------------------------------------------- glass

typedef struct {
    double bevel;                 // width of the curved border
    double bend;                  // how far the border bends what is below
    double frost;                 // blur of what is seen through
    RGB tintTop, tintBottom;      // body colour, from the top of the piece down
    double fillTop, fillBottom;   // how much of it
    double lift;                  // brightens what is seen through
    double rim;                   // width of the bright edge
    double rimLit, rimBack, rimBase;
    double glow, glowWidth;       // light held inside the border, on the lit side
    double pool;                  // red light gathered at the far side
    RGB poolColour;
    double fade;                  // 0..1, a piece further back
} Glass;

static Glass clearGlass(const Img *img) {
    Glass g = {
        .bevel = 56, .bend = 46, .frost = 3,
        .tintTop = rgb(255, 255, 255), .tintBottom = rgb(255, 214, 220),
        .fillTop = 0.24, .fillBottom = 0.10, .lift = 0.04,
        .rim = 5, .rimLit = 0.98, .rimBack = 0.72, .rimBase = 0.26,
        .glow = 0.34, .glowWidth = 18, .pool = 0.42, .poolColour = rgb(255, 92, 122),
        .fade = 0,
    };
    // Lines never get thinner than a pixel can show.
    g.rim = MAX(g.rim, 1.05 * 1024 / img->target);
    return g;
}

static void glass(Img *img, Shape s, Glass g) {
    int side = img->side;
    size_t n = (size_t)side * side;
    float *below = malloc(sizeof(float) * n * 3);
    memcpy(below, img->px, sizeof(float) * n * 3);
    blurPlane(below, side, g.frost * img->k, 3);
    // Light from above, a little to the left.
    const double lx = -0.42, ly = -0.907;
    double h = MAX(1, s.maxY - s.minY);
    for (int y = 1; y < side - 1; y++) {
        for (int x = 1; x < side - 1; x++) {
            size_t i = (size_t)y * side + x;
            double a = s.cover[i];
            if (a <= 0) continue;
            double d = MAX(0, s.dist[i]);
            // The lean of the surface. It fades to nothing along the middle of
            // a piece instead of flipping there, so no crease shows.
            double nx = -(s.soft[i + 1] - s.soft[i - 1]) * img->k / 2, ny = -(s.soft[i + side] - s.soft[i - side]) * img->k / 2;
            double len = hypot(nx, ny);
            if (len > 1) { nx /= len; ny /= len; }
            double ex = s.dist[i + 1] - s.dist[i - 1], ey = s.dist[i + side] - s.dist[i - side];
            double el = hypot(ex, ey);
            double rx = nx, ry = ny;
            if (el > 1e-6) { rx = -ex / el; ry = -ey / el; }

            // How steep the surface is here: flat inside, rounded at the border.
            double t = clamp01(d / g.bevel), steep = (1 - t) * (1 - t);
            double off = g.bend * steep * img->k;
            double seen[3], one[3];
            for (int c = 0; c < 3; c++) {
                double k = 1 + (c - 1) * 0.12;  // a whisper of colour splitting
                sample(below, side, x - nx * off * k, y - ny * off * k, one);
                seen[c] = one[c];
            }
            double v = clamp01((y / img->k - s.minY) / h);
            double fill = mixd(g.fillTop, g.fillBottom, smooth(0, 1, v));
            double tint[3] = {mixd(g.tintTop.r, g.tintBottom.r, v), mixd(g.tintTop.g, g.tintBottom.g, v), mixd(g.tintTop.b, g.tintBottom.b, v)};
            double col[3];
            for (int c = 0; c < 3; c++) col[c] = mixd(seen[c] + g.lift * (1 - seen[c]), tint[c], fill);

            // Red light gathers on the side away from the source.
            double away = clamp01(-(rx * lx + ry * ly)), deep = clamp01(-(nx * lx + ny * ly));
            double pool = g.pool * pow(deep, 1.5) * exp(-d / (g.bevel * 0.75));
            double pc[3] = {g.poolColour.r, g.poolColour.g, g.poolColour.b};
            for (int c = 0; c < 3; c++) col[c] = 1 - (1 - col[c]) * (1 - pool * pc[c]);

            double lit = clamp01(rx * lx + ry * ly);
            double glow = g.glow * (pow(clamp01(nx * lx + ny * ly), 1.6) + 0.35 * pow(deep, 3) + 0.08) * exp(-d / g.glowWidth);
            for (int c = 0; c < 3; c++) col[c] = mixd(col[c], 1, clamp01(glow));

            // The fine bright edge, strongest where light enters and leaves.
            double line = 1 - smooth(g.rim * 0.45, g.rim * 1.15, d);
            double bright = g.rimBase + g.rimLit * pow(lit, 1.7) + g.rimBack * pow(away, 3.2);
            double edge = clamp01(line * bright);
            double ec[3] = {1, mixd(1, 0.88, away), mixd(1, 0.9, away)};
            for (int c = 0; c < 3; c++) col[c] = mixd(col[c], ec[c], edge);

            for (int c = 0; c < 3; c++) {
                double was = img->px[i * 3 + c];
                img->px[i * 3 + c] = (float)mixd(was, col[c], a * (1 - g.fade));
            }
        }
    }
    free(below);
}

// Flat translucent ink on top of a piece (kept inside "within").
__attribute__((unused)) static void ink(Img *img, Painter paint, Shape *within, RGB colour, double alpha) {
    float *c = coverage(img, paint);
    double col[3] = {colour.r, colour.g, colour.b};
    for (size_t i = 0; i < (size_t)img->side * img->side; i++) {
        double a = c[i] * alpha * (within ? within->cover[i] : 1);
        if (a <= 0) continue;
        for (int n = 0; n < 3; n++) img->px[i * 3 + n] = (float)mixd(img->px[i * 3 + n], col[n], a);
    }
    free(c);
}

// A soft ellipse of light, added as light is (kept inside "within").
__attribute__((unused)) static void light(Img *img, double cx, double cy, double rx, double ry, RGB colour, double alpha, Shape *within) {
    double col[3] = {colour.r, colour.g, colour.b};
    for (int y = 0; y < img->side; y++) {
        for (int x = 0; x < img->side; x++) {
            size_t i = (size_t)y * img->side + x;
            double u = ((x + 0.5) / img->k - cx) / rx, v = ((y + 0.5) / img->k - cy) / ry, q = 1 - (u * u + v * v);
            if (q <= 0) continue;
            double a = alpha * q * q * (within ? within->cover[i] : 1);
            for (int n = 0; n < 3; n++) img->px[i * 3 + n] = (float)(1 - (1 - img->px[i * 3 + n]) * (1 - a * col[n]));
        }
    }
}

// ---------------------------------------------------------------- output

typedef void (*Scene)(Img *);

static BOOL writeIcon(Scene scene, int target, NSString *path) {
    int side = target > 256 ? 2048 : 1024;
    Img img = {side, target, side / 1024.0, malloc(sizeof(float) * (size_t)side * side * 3)};
    for (int y = 0; y < side; y++) {
        for (int x = 0; x < side; x++) {
            RGB c = backdrop((x + 0.5) / img.k, (y + 0.5) / img.k);
            float *p = img.px + ((size_t)y * side + x) * 3;
            p[0] = c.r; p[1] = c.g; p[2] = c.b;
        }
    }
    scene(&img);

    Img *ip = &img;
    float *face = coverage(ip, ^(CGContextRef to) {
        addSquircle(to, CGRectMake(EDGE, EDGE, SIDE, SIDE), ROUND);
        CGContextFillPath(to);
    });
    // A thread of light along the upper edge of the square.
    double line = MAX(3.5, 0.85 * 1024 / target);
    float *within = coverage(ip, ^(CGContextRef to) {
        addSquircle(to, CGRectInset(CGRectMake(EDGE, EDGE, SIDE, SIDE), line, line), ROUND - line);
        CGContextFillPath(to);
    });
    for (int y = 0; y < side; y++) {
        double v = (y / img.k - EDGE) / SIDE;
        double a = mixd(0.30, 0.05, clamp01(v / 0.65));
        for (int x = 0; x < side; x++) {
            size_t i = (size_t)y * side + x;
            double m = clamp01(face[i] - within[i]) * a;
            for (int n = 0; n < 3; n++) img.px[i * 3 + n] = (float)mixd(img.px[i * 3 + n], 1, m);
        }
    }
    free(within);

    // Its shadow on the desktop, as in Apple's template.
    float *cast = calloc((size_t)side * side, sizeof(float));
    int drop = (int)lround(12 * img.k);
    for (int y = drop; y < side; y++) memcpy(cast + (size_t)y * side, face + (size_t)(y - drop) * side, sizeof(float) * side);
    blurPlane(cast, side, 12 * img.k, 1);

    int f = side / target;
    uint8_t *out = malloc((size_t)target * target * 4);
    uint32_t seed = 12345;
    for (int y = 0; y < target; y++) {
        for (int x = 0; x < target; x++) {
            double sum[4] = {0};
            for (int v = 0; v < f; v++) {
                for (int u = 0; u < f; u++) {
                    size_t i = (size_t)(y * f + v) * side + x * f + u;
                    double a = face[i], under = 0.40 * cast[i] * (1 - a);
                    for (int n = 0; n < 3; n++) sum[n] += img.px[i * 3 + n] * a;
                    sum[3] += a + under;
                }
            }
            // Dithered, so the dark fall of red does not band.
            seed = seed * 1103515245u + 12345u;
            double noise = ((seed >> 16) & 1023) / 1024.0 - 0.5;
            double alpha = floor(clamp01(sum[3] / (f * f)) * 255 + 0.5);
            uint8_t *p = out + ((size_t)y * target + x) * 4;
            for (int n = 0; n < 3; n++) p[n] = (uint8_t)MAX(0, MIN(alpha, floor(sum[n] / (f * f) * 255 + 0.5 + noise * 0.9)));
            p[3] = (uint8_t)alpha;
        }
    }
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(out, target, target, 8, target * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGImageRef image = CGBitmapContextCreateImage(to);
    CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], CFSTR("public.png"), 1, NULL);
    BOOL done = NO;
    if (file) {
        CGImageDestinationAddImage(file, image, NULL);
        done = CGImageDestinationFinalize(file);
        CFRelease(file);
    }
    CGImageRelease(image);
    CGContextRelease(to);
    free(out); free(cast); free(face); free(img.px);
    return done;
}

// "prog FOLDER.iconset" writes what iconutil wants; "prog FOLDER" writes
// NAME-SIZE.png for looking at.
static int run(int argc, char **argv, const char *name, Scene scene) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s FOLDER[.iconset]\n", argv[0]);
        return 2;
    }
    NSString *folder = @(argv[1]);
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    if ([folder hasSuffix:@".iconset"]) {
        for (NSNumber *points in @[@16, @32, @128, @256, @512]) {
            for (int twice = 1; twice <= 2; twice++) {
                NSString *file = [NSString stringWithFormat:@"icon_%@x%@%@.png", points, points, twice == 2 ? @"@2x" : @""];
                if (!writeIcon(scene, points.intValue * twice, [folder stringByAppendingPathComponent:file])) return 1;
            }
        }
    } else {
        for (NSNumber *px in @[@1024, @256, @128, @64, @32, @16]) {
            NSString *file = [NSString stringWithFormat:@"%s-%@.png", name, px];
            if (!writeIcon(scene, px.intValue, [folder stringByAppendingPathComponent:file])) return 1;
        }
    }
    return 0;
}
