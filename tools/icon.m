// The icon: a V of two capsules of glass that cross and run together at the
// foot.
#include "glass.h"

static void capsule(CGContextRef to, double x0, double y0, double x1, double y1, double w) {
    CGContextSetLineCap(to, kCGLineCapRound);
    CGContextSetLineWidth(to, w);
    CGContextMoveToPoint(to, x0, y0);
    CGContextAddLineToPoint(to, x1, y1);
    CGContextStrokePath(to);
}

static void scene(Img *img) {
    BOOL small = img->target <= 64, tiny = img->target <= 32;
    double w = tiny ? 196 : 186;
    double top = tiny ? 306 : 318, foot = 708;
    double out = tiny ? 218 : 196;  // from the middle, at the top

    Painter left = ^(CGContextRef to) { capsule(to, 512 - out, top, 512, foot, w); };
    Painter right = ^(CGContextRef to) { capsule(to, 512 + out, top, 512, foot, w); };

    // First the left piece, then the right one over it: they share the foot,
    // so the two run into a single round end.
    Painter both[2] = {left, right};
    for (int i = 0; i < 2; i++) {
        Glass g = clearGlass(img);
        g.bevel = 74; g.bend = 62; g.frost = 2;
        // The upper piece bends less, so that the crossing reads as one.
        if (i) { g.bevel = 40; g.bend = 8; g.frost = 14; } g.glowWidth = 20;
        g.tintBottom = rgb(255, 128, 154);
        g.fillTop = i ? 0.30 : 0.28; g.fillBottom = i ? 0.18 : 0.24; g.pool = 0.6;
        if (small) { g.fillTop += 0.20; g.fillBottom += 0.24; }
        if (tiny) {
            g.fillTop = i ? 0.90 : 0.68;
            g.fillBottom = i ? 0.74 : 0.54;
            g.pool = 0.2; g.bend = 24;
        }
        Shape s = shape(img, g.bevel, both[i]);
        castShadow(img, s, i ? -6 : 0, i ? 20 : 34, i ? 22 : 32, i ? 0.50 : 0.60, 0.0);
        glass(img, s, g);
        if (!tiny) light(img, 512, foot + 80, 175, 190, rgb(255, 34, 76), i ? 0.62 : 0.30, &s);
        freeShape(s);
    }

    // The left piece's edge, followed under the upper one so the crossing
    // stays clear: a fine line of light from the crotch to the foot.
    if (!tiny) {
        double dx = 512 - (512 - out), dy = foot - top, len = hypot(dx, dy);
        double ox = dy / len * w / 2, oy = -dx / len * w / 2;   // to its right side
        Shape front = shape(img, 40, right);
        float *edge = coverage(img, ^(CGContextRef to) {
            CGContextSetLineWidth(to, MAX(3.5, 0.8 * 1024 / img->target));
            CGContextMoveToPoint(to, 512 - out + ox, top + oy);
            CGContextAddLineToPoint(to, 512 + ox, foot + oy);
            CGContextStrokePath(to);
        });
        for (int y = 0; y < img->side; y++) {
            // Gone before the edge turns into the round foot.
            double a = 0.66 * (1 - smooth(520, 664, y / img->k));
            for (int x = 0; x < img->side; x++) {
                size_t i = (size_t)y * img->side + x;
                double m = a * edge[i] * front.cover[i] * smooth(2, 10, front.dist[i]);
                for (int n = 0; n < 3; n++) img->px[i * 3 + n] = (float)mixd(img->px[i * 3 + n], 1, m);
            }
        }
        free(edge);
        freeShape(front);
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        return run(argc, argv, "icon", scene);
    }
}
