// Draws the picture behind the icons of the disk image, at 1x and 2x, as one TIFF.
// See tools/dmg/make.sh.
#import <AppKit/AppKit.h>

static const CGFloat W = 660, H = 420;

static CGColorRef rgb(uint32_t c, CGFloat a) {
    return CGColorCreateSRGB((c >> 16 & 255) / 255.0, (c >> 8 & 255) / 255.0, (c & 255) / 255.0, a);
}

static void words(NSString *text, CGFloat y, CGFloat size, NSFontWeight weight, CGFloat alpha) {
    NSMutableParagraphStyle *middle = [NSMutableParagraphStyle new];
    middle.alignment = NSTextAlignmentCenter;
    [text drawInRect:NSMakeRect(0, H - y - size * 1.4, W, size * 1.4) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1 alpha:alpha],
        NSParagraphStyleAttributeName: middle,
    }];
}

static void hill(CGContextRef c, CGFloat top, CGFloat swell, CGFloat seed, uint32_t from, uint32_t to) {
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 0, 0);
    for (CGFloat x = 0; x <= W; x += 1) {
        CGPathAddLineToPoint(path, NULL, x, H - top + swell * (sin(x / 190 + seed) * 0.7 + sin(x / 83 + seed * 2) * 0.3));
    }
    CGPathAddLineToPoint(path, NULL, W, 0);
    CGPathCloseSubpath(path);
    CGContextSaveGState(c);
    CGContextAddPath(c, path);
    CGContextClip(c);
    NSArray *shades = @[(__bridge_transfer id)rgb(from, 1), (__bridge_transfer id)rgb(to, 1)];
    CGGradientRef g = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)shades, NULL);
    CGContextDrawLinearGradient(c, g, CGPointMake(0, H - top + swell), CGPointMake(0, H - top - 120), 3);
    CGGradientRelease(g);
    CGContextRestoreGState(c);
    CGPathRelease(path);
}

static void draw(CGContextRef c) {
    NSArray *sky = @[(__bridge_transfer id)rgb(0x0E1A33, 1), (__bridge_transfer id)rgb(0x1E4468, 1), (__bridge_transfer id)rgb(0x477A98, 1)];
    CGGradientRef g = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)sky, NULL);
    CGContextDrawLinearGradient(c, g, CGPointMake(0, H), CGPointMake(0, H - 250), 3);
    CGGradientRelease(g);
    CGPoint moon = CGPointMake(596, H - 62);
    NSArray *halo = @[(__bridge_transfer id)rgb(0xF3EFDD, 0.30), (__bridge_transfer id)rgb(0xF3EFDD, 0.08), (__bridge_transfer id)rgb(0xF3EFDD, 0)];
    g = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)halo, NULL);
    CGContextDrawRadialGradient(c, g, moon, 0, moon, 90, 0);
    CGGradientRelease(g);
    CGColorRef pale = rgb(0xF3EFDD, 1);
    CGContextSetFillColorWithColor(c, pale);
    CGColorRelease(pale);
    CGContextFillEllipseInRect(c, CGRectMake(moon.x - 17, moon.y - 17, 34, 34));
    // The names of the icons fall on this one: Finder writes them in black or in
    // white, and both read on it.
    hill(c, 222, 12, 0.6, 0x5C8191, 0x587C8C);
    hill(c, 318, 9, 2.4, 0x37586B, 0x2A485B);
    hill(c, 372, 8, 4.4, 0x1D3A4C, 0x142C3C);

    // The way from one icon to the other.
    CGFloat y = H - 186;
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    for (int i = 0; i < 5; i++) {
        CGContextSetRGBFillColor(c, 1, 1, 1, 0.28 + 0.14 * i);
        CGFloat r = 2 + 0.45 * i;
        CGContextFillEllipseInRect(c, CGRectMake(276 + 19 * i - r, y - r, 2 * r, 2 * r));
    }
    CGContextSetRGBStrokeColor(c, 1, 1, 1, 0.95);
    CGContextSetLineWidth(c, 5);
    CGContextMoveToPoint(c, 372, y + 12);
    CGContextAddLineToPoint(c, 385, y);
    CGContextAddLineToPoint(c, 372, y - 12);
    CGContextStrokePath(c);

    words(@"Drag Vlad into Applications", 38, 21, NSFontWeightSemibold, 1);
    words(@"The first time, macOS asks you to allow it:", 340, 12.5, NSFontWeightRegular, 0.92);
    words(@"System Settings  ›  Privacy & Security  ›  Open Anyway", 360, 12.5, NSFontWeightSemibold, 1);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 1;
        NSMutableArray *sizes = [NSMutableArray array];
        for (int scale = 1; scale <= 2; scale++) {
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:W * scale pixelsHigh:H * scale
                bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            rep = [rep bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
            rep.size = NSMakeSize(W, H);
            NSGraphicsContext *to = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            NSGraphicsContext.currentContext = to;
            draw(to.CGContext);
            [to flushGraphics];
            [sizes addObject:rep];
        }
        NSData *tiff = [NSBitmapImageRep TIFFRepresentationOfImageRepsInArray:sizes usingCompression:NSTIFFCompressionLZW factor:1];
        return [tiff writeToFile:@(argv[1]) atomically:YES] ? 0 : 1;
    }
}
