// How the marks are painted. The screen and the result go through here, at
// another scale and nothing else, so what is seen is what comes out.
#import "mark.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// ---- what they are made of ----

static double mark_light(uint32_t rgb) {
    double sum = 0, share[] = {0.2126, 0.7152, 0.0722};
    for (int i = 0; i < 3; i++) {
        double c = (rgb >> (16 - 8 * i) & 255) / 255.0;
        sum += share[i] * (c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4));
    }
    return sum;
}

// A thin edge that stands out from the mark, so that it does from the image too:
// white around the dark ones and black around the light ones.
static NSColor *mark_edge(uint32_t rgb) { return mark_light(rgb) > 0.45 ? [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.72] : vlad_white(0.94); }
static double mark_edge_wide(VladMark *m) { return m.unit * (m.kind == VLAD_WORDS ? MAX(1.25, m.size / m.unit * 0.055) : 1.4); }

// ---- lines ----

static void mark_stroke(CGContextRef to, CGPathRef path, VladMark *m, double wide) {
    CGContextSetLineCap(to, kCGLineCapRound);
    CGContextSetLineJoin(to, kCGLineJoinRound);
    CGContextSetStrokeColorWithColor(to, mark_edge(m.colour).CGColor);
    CGContextSetLineWidth(to, wide + 2 * mark_edge_wide(m));
    CGContextAddPath(to, path);
    CGContextStrokePath(to);
    CGContextSetStrokeColorWithColor(to, vlad_rgb(m.colour, 1).CGColor);
    CGContextSetLineWidth(to, wide);
    CGContextAddPath(to, path);
    CGContextStrokePath(to);
}

// Thin at its tail and wider up to the head.
static void mark_arrow(CGContextRef to, VladMark *m) {
    NSPoint a = [m at:0], b = [m at:1];
    double thick = m.line, far = hypot(b.x - a.x, b.y - a.y), soft = thick * 0.3;
    if (far < 0.01) return;
    double dx = (b.x - a.x) / far, dy = (b.y - a.y) / far;
    // One that is short is all head.
    double head = MIN(thick * 4.1, far * 0.72), half = head * 0.5, neck = head * 0.84, tail = thick * 0.16, body = MIN(thick * 0.5, half * 0.5);
    double along[] = {0, far - neck, far - head, far - soft, far - head, far - neck, 0}, across[] = {tail, body, half, 0, -half, -body, -tail};
    CGMutablePathRef path = CGPathCreateMutable();
    for (int i = 0; i < 7; i++) {
        double x = a.x + dx * along[i] - dy * across[i], y = a.y + dy * along[i] + dx * across[i];
        if (i) CGPathAddLineToPoint(path, NULL, x, y);
        else CGPathMoveToPoint(path, NULL, x, y);
    }
    CGPathCloseSubpath(path);
    // Its corners are round by a line around it.
    mark_stroke(to, path, m, soft * 2);
    CGContextSetFillColorWithColor(to, vlad_rgb(m.colour, 1).CGColor);
    CGContextAddPath(to, path);
    CGContextFillPath(to);
    CGPathRelease(path);
}

static void mark_box(CGContextRef to, VladMark *m) {
    NSRect r = m.box;
    double round = MIN(m.line * 1.6, MIN(r.size.width, r.size.height) / 2);
    CGPathRef path = CGPathCreateWithRoundedRect(r, round, round, NULL);
    mark_stroke(to, path, m, m.line);
    CGPathRelease(path);
}

// Through the middle of each two points, so that the hand leaves no corners.
static CGPathRef mark_trail(VladMark *m) CF_RETURNS_RETAINED {
    CGMutablePathRef path = CGPathCreateMutable();
    NSPoint was = [m at:0];
    CGPathMoveToPoint(path, NULL, was.x, was.y);
    for (NSUInteger i = 1; i < m.count; i++) {
        NSPoint p = [m at:i];
        if (i == 1) CGPathAddLineToPoint(path, NULL, (was.x + p.x) / 2, (was.y + p.y) / 2);
        else CGPathAddQuadCurveToPoint(path, NULL, was.x, was.y, (was.x + p.x) / 2, (was.y + p.y) / 2);
        was = p;
    }
    CGPathAddLineToPoint(path, NULL, was.x, was.y);
    return path;
}

// It lets through what it is over, dark or light, and does not get darker where
// it goes over itself.
static void mark_glow(CGContextRef to, VladMark *m, CGPathRef path) {
    CGContextSetLineCap(to, kCGLineCapRound);
    CGContextSetLineJoin(to, kCGLineJoinRound);
    CGContextSetStrokeColorWithColor(to, vlad_rgb(m.colour, 0.42).CGColor);
    CGContextSetLineWidth(to, m.line);
    CGContextAddPath(to, path);
    CGContextStrokePath(to);
}

// Solid, of whole pixels and with no soft edge: nothing of what was there takes
// part in what comes out.
static void mark_cover(CGContextRef to, VladMark *m) {
    CGContextSetBlendMode(to, kCGBlendModeCopy);
    CGContextSetShouldAntialias(to, false);
    CGContextSetFillColorWithColor(to, vlad_rgb(m.colour, 1).CGColor);
    CGContextFillRect(to, m.box);
}

// ---- letters ----

static NSFont *mark_font(double size) { return [NSFont systemFontOfSize:size weight:NSFontWeightSemibold]; }

NSDictionary *vlad_text_look(VladMark *m) { return @{NSFontAttributeName: mark_font(m.size), NSForegroundColorAttributeName: vlad_rgb(m.colour, 1)}; }

// The same layout as the field it is written in, or the caret would not be where
// the letters are.
static void mark_lines(VladMark *m, NSDictionary *look, void (^use)(NSLayoutManager *lines, NSTextContainer *in)) {
    NSTextStorage *text = [[NSTextStorage alloc] initWithString:m.text.length ? m.text : @" " attributes:look];
    NSLayoutManager *lines = [NSLayoutManager new];
    NSTextContainer *in = [[NSTextContainer alloc] initWithSize:NSMakeSize(m.wide > 0 ? m.wide : 1e6, 1e6)];
    in.lineFragmentPadding = 0;
    [lines addTextContainer:in];
    [text addLayoutManager:lines];
    [lines ensureLayoutForTextContainer:in];
    use(lines, in);
}

NSSize vlad_text_size(VladMark *m) {
    __block NSSize size;
    mark_lines(m, vlad_text_look(m), ^(NSLayoutManager *lines, NSTextContainer *in) {
        NSRect used = [lines usedRectForTextContainer:in];
        // A last line with nothing yet.
        used = NSUnionRect(used, lines.extraLineFragmentUsedRect);
        size = NSMakeSize(ceil(NSMaxX(used)), ceil(NSMaxY(used)));
    });
    return size;
}

// What AppKit draws goes by a context of its own that counts from the top.
static void mark_appkit(CGContextRef to, void (^draw)(void)) {
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:YES];
    draw();
    [NSGraphicsContext restoreGraphicsState];
}

static void mark_text(CGContextRef to, VladMark *m) {
    if (!m.text.length) return;
    NSMutableDictionary *edge = [vlad_text_look(m) mutableCopy];
    edge[NSStrokeColorAttributeName] = mark_edge(m.colour);
    edge[NSStrokeWidthAttributeName] = @(200 * mark_edge_wide(m) / m.size);
    mark_appkit(to, ^{
        CGContextSetLineJoin(to, kCGLineJoinRound);
        for (NSDictionary *look in @[edge, vlad_text_look(m)]) {
            mark_lines(m, look, ^(NSLayoutManager *lines, NSTextContainer *in) { [lines drawGlyphsForGlyphRange:[lines glyphRangeForTextContainer:in] atPoint:[m at:0]]; });
        }
    });
}

static void mark_step(CGContextRef to, VladMark *m, NSUInteger number) {
    NSRect r = m.box;
    double edge = mark_edge_wide(m) * 1.2;
    CGContextSetFillColorWithColor(to, mark_edge(m.colour).CGColor);
    CGContextFillEllipseInRect(to, NSInsetRect(r, -edge, -edge));
    CGContextSetFillColorWithColor(to, vlad_rgb(m.colour, 1).CGColor);
    CGContextFillEllipseInRect(to, r);
    NSString *said = [NSString stringWithFormat:@"%lu", number];
    NSFont *font = [NSFont systemFontOfSize:m.size * (said.length < 2 ? 1.18 : said.length < 3 ? 1 : 0.74) weight:NSFontWeightBold];
    NSColor *ink = mark_light(m.colour) > 0.45 ? [NSColor colorWithSRGBRed:0.08 green:0.08 blue:0.09 alpha:1] : NSColor.whiteColor;
    NSDictionary *look = @{NSFontAttributeName: font, NSForegroundColorAttributeName: ink};
    double wide = [said sizeWithAttributes:look].width;
    // The figure itself in the middle, not its line.
    mark_appkit(to, ^{ [said drawAtPoint:NSMakePoint(NSMidX(r) - wide / 2, NSMidY(r) + font.capHeight / 2 - font.ascender) withAttributes:look]; });
}

// ---- all of them ----

void vlad_marks_draw(CGContextRef to, NSArray<VladMark *> *marks, NSRange which, NSRect dirty) {
    for (NSUInteger i = which.location; i < NSMaxRange(which) && i < marks.count; i++) {
        VladMark *m = marks[i];
        if (!NSIntersectsRect(m.ink, dirty)) continue;
        CGContextSaveGState(to);
        switch (m.kind) {
            case VLAD_ARROW: mark_arrow(to, m); break;
            case VLAD_BOX: mark_box(to, m); break;
            case VLAD_PEN: case VLAD_GLOW: {
                CGPathRef path = mark_trail(m);
                if (m.kind == VLAD_PEN) mark_stroke(to, path, m, m.line);
                else mark_glow(to, m, path);
                CGPathRelease(path);
                break;
            }
            case VLAD_WORDS: mark_text(to, m); break;
            case VLAD_STEP: mark_step(to, m, vlad_step_number(marks, m)); break;
            case VLAD_COVER: mark_cover(to, m); break;
            default: break;
        }
        CGContextRestoreGState(to);
    }
}

// ---- images ----

static NSDictionary *mark_about(NSData *data) {
    CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
    if (!from) return nil;
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    CFRelease(from);
    return about;
}

NSSize vlad_image_size(NSData *data) {
    NSDictionary *about = mark_about(data);
    double w = [about[(id)kCGImagePropertyPixelWidth] doubleValue], h = [about[(id)kCGImagePropertyPixelHeight] doubleValue];
    // Turned on its side by its orientation.
    return [about[(id)kCGImagePropertyOrientation] intValue] >= 5 ? NSMakeSize(h, w) : NSMakeSize(w, h);
}

// Pixels per point: what is taken on a Retina screen says 2, and without it, it
// would be pasted twice as large.
double vlad_image_scale(NSData *data) { return MIN(MAX(round([mark_about(data)[(id)kCGImagePropertyDPIWidth] doubleValue] / 72), 1), 3); }

CGImageRef vlad_image_read(NSData *data) {
    CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
    if (!from) return NULL;
    NSSize size = vlad_image_size(data);
    BOOL turned = [mark_about(data)[(id)kCGImagePropertyOrientation] intValue] > 1;
    CGImageRef image = turned ? CGImageSourceCreateThumbnailAtIndex(from, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(MAX(size.width, size.height)),
    }) : CGImageSourceCreateImageAtIndex(from, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES});
    CFRelease(from);
    return image;
}

CGImageRef vlad_image_shown(CGImageRef image, NSRect part, NSSize size) {
    size_t w = MAX(1, round(size.width)), h = MAX(1, round(size.height));
    CGBitmapInfo how = kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst;
    // In its own colours: those of the screen may be fewer.
    CGColorSpaceRef own = CGImageGetColorSpace(image);
    CGContextRef to = own && CGColorSpaceGetModel(own) == kCGColorSpaceModelRGB ? CGBitmapContextCreate(NULL, w, h, 8, 0, own, how) : NULL;
    if (!to) {
        CGColorSpaceRef usual = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        to = CGBitmapContextCreate(NULL, w, h, 8, 0, usual, how);
        CGColorSpaceRelease(usual);
    }
    CGImageRef cut = to ? CGImageCreateWithImageInRect(image, part) : NULL;
    if (cut) {
        // Twice as large on a Retina screen, its pixels are shown as they are.
        double k = w / part.size.width;
        CGContextSetInterpolationQuality(to, k >= 1 && fabs(k - round(k)) < 0.01 ? kCGInterpolationNone : kCGInterpolationHigh);
        CGContextDrawImage(to, CGRectMake(0, 0, w, h), cut);
        CGImageRelease(cut);
    }
    CGImageRef out = to ? CGBitmapContextCreateImage(to) : NULL;
    CGContextRelease(to);
    return out;
}

// Where the result is painted: the colours and the depth of the original, or
// the usual ones if they cannot be painted on, as with greys or a palette.
static CGContextRef mark_paper(CGImageRef image, size_t w, size_t h) CF_RETURNS_RETAINED {
    CGColorSpaceRef own = CGImageGetColorSpace(image);
    if (own && CGColorSpaceGetModel(own) == kCGColorSpaceModelIndexed) own = CGColorSpaceGetBaseColorSpace(own);
    CGImageAlphaInfo has = CGImageGetAlphaInfo(image);
    BOOL clear = has != kCGImageAlphaNone && has != kCGImageAlphaNoneSkipFirst && has != kCGImageAlphaNoneSkipLast;
    CGBitmapInfo small = kCGBitmapByteOrder32Little | (CGBitmapInfo)(clear ? kCGImageAlphaPremultipliedFirst : kCGImageAlphaNoneSkipFirst);
    CGBitmapInfo deep = kCGBitmapByteOrder16Little | (CGBitmapInfo)(clear ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast);
    CGContextRef to = NULL;
    if (own && CGColorSpaceGetModel(own) == kCGColorSpaceModelRGB) {
        if (CGImageGetBitsPerComponent(image) > 8) to = CGBitmapContextCreate(NULL, w, h, 16, 0, own, deep);
        if (!to) to = CGBitmapContextCreate(NULL, w, h, 8, 0, own, small);
    }
    if (to) return to;
    CGColorSpaceRef usual = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    to = CGBitmapContextCreate(NULL, w, h, 8, 0, usual, small);
    CGColorSpaceRelease(usual);
    return to;
}

CGImageRef vlad_image_marked(CGImageRef image, NSArray<VladMark *> *marks, NSRect crop) {
    size_t w = crop.size.width, h = crop.size.height;
    CGContextRef to = image && w && h ? mark_paper(image, w, h) : NULL;
    if (!to) return NULL;
    // Pixel by pixel: none of them takes anything from the one beside it.
    CGContextSetInterpolationQuality(to, kCGInterpolationNone);
    size_t tall = CGImageGetHeight(image);
    CGContextDrawImage(to, CGRectMake(-crop.origin.x, NSMaxY(crop) - tall, CGImageGetWidth(image), tall), image);
    CGContextTranslateCTM(to, -crop.origin.x, NSMaxY(crop));
    CGContextScaleCTM(to, 1, -1);
    vlad_marks_draw(to, marks, NSMakeRange(0, marks.count), crop);
    CGImageRef out = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return out;
}

// The file with only what it takes to see it: its size, its colours, how large it
// is on paper and its pixels. The system adds notes of its own.
static NSData *mark_bare(NSData *png) {
    NSArray *kept = @[@"IDAT", @"IHDR", @"PLTE", @"tRNS", @"sRGB", @"iCCP", @"cICP", @"gAMA", @"cHRM", @"sBIT", @"pHYs", @"IEND"];
    const uint8_t *p = png.bytes;
    NSMutableData *out = [NSMutableData dataWithCapacity:png.length];
    [out appendBytes:p length:MIN(8, png.length)];
    for (size_t at = 8; at + 12 <= png.length;) {
        size_t n = 12 + ((size_t)p[at] << 24 | p[at + 1] << 16 | p[at + 2] << 8 | p[at + 3]);
        NSString *name = [[NSString alloc] initWithBytes:p + at + 4 length:4 encoding:NSASCIIStringEncoding];
        if (at + n > png.length) return nil;
        if ([kept containsObject:name]) [out appendBytes:p + at length:n];
        at += n;
    }
    return out;
}

NSData *vlad_image_png(CGImageRef image, double scale) {
    if (!image) return nil;
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypePNG.identifier, 1, NULL);
    if (!to) return nil;
    NSDictionary *about = scale > 1 ? @{(id)kCGImagePropertyDPIWidth: @(72 * scale), (id)kCGImagePropertyDPIHeight: @(72 * scale)} : nil;
    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef)about);
    BOOL done = CGImageDestinationFinalize(to);
    CFRelease(to);
    return done ? mark_bare(data) : nil;
}
