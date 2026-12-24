// The icon: a V that is also a bat, with its wings cut to a point and a drop
// where they cross, in a foot as round as the drop. Flat, of bone on wine. Everything is measured on a canvas of
// 1024, with y growing downwards.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static const double SIDE = 824, EDGE = 100, ROUND = 186;

static id colour(unsigned rgb, double alpha) {
    return CFBridgingRelease(CGColorCreateSRGB((rgb >> 16) / 255.0, (rgb >> 8 & 255) / 255.0, (rgb & 255) / 255.0, alpha));
}

static CGGradientRef fade(NSArray *colours) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGGradientRef made = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colours, NULL);
    CGColorSpaceRelease(space);
    return made;
}

// From one height down to the other, inside "path".
static void fill(CGContextRef to, CGPathRef path, double y0, double y1, NSArray *colours) {
    CGContextSaveGState(to);
    CGContextAddPath(to, path);
    CGContextClip(to);
    CGGradientRef made = fade(colours);
    CGContextDrawLinearGradient(to, made, CGPointMake(0, y0), CGPointMake(0, y1), kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(made);
    CGContextRestoreGState(to);
}

// A square whose corners ease into its sides, as the system's do.
static CGPathRef squircle(CGRect r, double radius) {
    CGMutablePathRef path = CGPathCreateMutable();
    double a = MIN(radius * 1.32, r.size.width / 2), n = 2.75;
    double cx[4] = {CGRectGetMaxX(r) - a, CGRectGetMinX(r) + a, CGRectGetMinX(r) + a, CGRectGetMaxX(r) - a};
    double cy[4] = {CGRectGetMaxY(r) - a, CGRectGetMaxY(r) - a, CGRectGetMinY(r) + a, CGRectGetMinY(r) + a};
    for (int c = 0; c < 4; c++) {
        for (int i = 0; i <= 64; i++) {
            double t = (c + i / 64.0) * M_PI_2, x = cos(t), y = sin(t);
            double px = cx[c] + copysign(pow(fabs(x), 2 / n), x) * a, py = cy[c] + copysign(pow(fabs(y), 2 / n), y) * a;
            if (c == 0 && i == 0) CGPathMoveToPoint(path, NULL, px, py);
            else CGPathAddLineToPoint(path, NULL, px, py);
        }
    }
    CGPathCloseSubpath(path);
    return path;
}

// Its right half, from the middle of the head to the foot: the same numbers as
// in native/tour_ink.h and site/ink.js. The smallest one is wider and has no ears.
static CGPathRef vee(BOOL least) {
    static const double full[][2] = {{0, 526}, {20, 526}, {56, 436}, {82, 512}, {196, 330}, {310, 262}};
    static const double bare[][2] = {{0, 560}, {0, 560}, {0, 560}, {0, 560}, {176, 290}, {340, 220}};
    const double (*at)[2] = least ? bare : full;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 512, at[0][1]);
    for (int i = 1; i < 6; i++) CGPathAddLineToPoint(path, NULL, 512 + at[i][0], at[i][1]);
    // The outer sides run into the round of the foot.
    double y = least ? 690 : 668, r = 78, down = y - at[5][1], turn = acos(r / hypot(at[5][0], down)) - atan2(down, at[5][0]);
    CGPathAddArc(path, NULL, 512, y, r, turn, M_PI - turn, false);
    for (int i = 5; i > 0; i--) CGPathAddLineToPoint(path, NULL, 512 - at[i][0], at[i][1]);
    CGPathCloseSubpath(path);
    return path;
}

// A point on top and a round foot.
static CGPathRef drop(double top, double y, double r) {
    CGMutablePathRef path = CGPathCreateMutable();
    double h = y - top, x = r * sqrt(1 - r * r / h / h), up = r * r / h;
    CGPathMoveToPoint(path, NULL, 512, top);
    CGPathAddCurveToPoint(path, NULL, 512 + x * 0.24, top + (h - up) * 0.40, 512 + x - up * 0.34, y - up - x * 0.44, 512 + x, y - up);
    CGPathAddArc(path, NULL, 512, y, r, -asin(r / h), M_PI + asin(r / h), false);
    CGPathAddCurveToPoint(path, NULL, 512 - x + up * 0.34, y - up - x * 0.44, 512 - x * 0.24, top + (h - up) * 0.40, 512, top);
    CGPathCloseSubpath(path);
    return path;
}

static BOOL write_icon(int size, NSString *path) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, size, size, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    double k = size / 1024.0;
    CGContextTranslateCTM(to, 0, size);
    CGContextScaleCTM(to, k, -k);

    // The square, with its shadow on the desktop as in Apple's template.
    CGPathRef face = squircle(CGRectMake(EDGE, EDGE, SIDE, SIDE), ROUND);
    CGContextSaveGState(to);
    CGContextSetShadowWithColor(to, CGSizeMake(0, -12 * k), 28 * k, (__bridge CGColorRef)colour(0, 0.4));
    CGContextAddPath(to, face);
    CGContextSetFillColorWithColor(to, (__bridge CGColorRef)colour(0x33040B, 1));
    CGContextFillPath(to);
    CGContextRestoreGState(to);
    fill(to, face, EDGE, EDGE + SIDE, @[colour(0x5A0713, 1), colour(0x33040B, 1), colour(0x170205, 1)]);

    // Light from above, and a thread of it along the edge.
    CGContextSaveGState(to);
    CGContextAddPath(to, face);
    CGContextClip(to);
    CGGradientRef sheen = fade(@[colour(0xFFFFFF, 0.09), colour(0xFFFFFF, 0)]);
    CGContextDrawRadialGradient(to, sheen, CGPointMake(512, 80), 0, CGPointMake(512, 80), 620, 0);
    CGGradientRelease(sheen);
    double line = MAX(3.5, 0.85 / k);
    CGPathRef inner = squircle(CGRectInset(CGRectMake(EDGE, EDGE, SIDE, SIDE), line, line), ROUND - line);
    CGMutablePathRef ring = CGPathCreateMutableCopy(face);
    CGPathAddPath(ring, NULL, inner);
    CGContextAddPath(to, ring);
    CGContextEOClip(to);
    CGGradientRef rim = fade(@[colour(0xFFFFFF, 0.28), colour(0xFFFFFF, 0.05)]);
    CGContextDrawLinearGradient(to, rim, CGPointMake(0, EDGE), CGPointMake(0, EDGE + SIDE * 0.65), kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(rim);
    CGPathRelease(ring);
    CGPathRelease(inner);
    CGContextRestoreGState(to);
    CGPathRelease(face);

    // Under 24 pixels a drop is only a stain; at 32 it has to be bigger and redder.
    BOOL least = size < 24, small = size <= 32;
    CGPathRef v = vee(least);
    fill(to, v, 256, 776, @[colour(0xFAF3ED, 1), colour(0xD9CAC1, 1)]);
    CGPathRelease(v);
    if (!least) {
        CGPathRef d = small ? drop(530, 664, 58) : drop(540, 668, 52);
        fill(to, d, 540, 720, small ? @[colour(0xC4102A, 1), colour(0xA00A20, 1)] : @[colour(0xB80F26, 1), colour(0x6E0716, 1)]);
        CGPathRelease(d);
    }

    CGImageRef image = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], CFSTR("public.png"), 1, NULL);
    BOOL done = NO;
    if (file) {
        CGImageDestinationAddImage(file, image, NULL);
        done = CGImageDestinationFinalize(file);
        CFRelease(file);
    }
    CGImageRelease(image);
    return done;
}

// "icon FOLDER.iconset" writes what iconutil wants.
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2) {
            fprintf(stderr, "usage: %s FOLDER.iconset\n", argv[0]);
            return 2;
        }
        NSString *folder = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSNumber *points in @[@16, @32, @128, @256, @512]) {
            for (int twice = 1; twice <= 2; twice++) {
                NSString *file = [NSString stringWithFormat:@"icon_%@x%@%@.png", points, points, twice == 2 ? @"@2x" : @""];
                if (!write_icon(points.intValue * twice, [folder stringByAppendingPathComponent:file])) return 1;
            }
        }
        return 0;
    }
}
