// Text with emoji as a picture. Blood keeps only how much of each pixel a glyph
// covers, so it draws emoji as flat white shapes. This draws the lines of a card
// the way pkg/ui/mac/metal_mac.m draws the rest: same faces, glyphs on the same
// quarter pixels and baselines, and the same weight, so that nothing changes but
// the colour of the emoji.
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

// The numbers of ui.FACE_MONO, and of the fields of each line.
enum { MONO = 4, FIELDS = 6 };

static CTFontRef vlad_face(CGFloat size, int face) CF_RETURNS_RETAINED {
    // Blood's mono is SF Mono; the fixed-pitch UI font of CoreText is Menlo.
    CTFontRef font = face == MONO
        ? (CTFontRef)CFBridgingRetain([NSFont monospacedSystemFontOfSize:size weight:NSFontWeightRegular])
        : CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, size, NULL);
    if (face > 0 && face < MONO) {
        CGFloat weight = face == 1 ? 0.23 : face == 2 ? 0.30 : 0.40;
        CTFontDescriptorRef heavier = CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef)@{
            (id)kCTFontTraitsAttribute: @{(id)kCTFontWeightTrait: @(weight)},
        });
        CTFontRef made = CTFontCreateCopyWithAttributes(font, size, NULL, heavier);
        CFRelease(heavier);
        if (made) { CFRelease(font); font = made; }
    }
    CTFontDescriptorRef was = CTFontCopyFontDescriptor(font);
    CTFontDescriptorRef sized = CTFontDescriptorCreateCopyWithAttributes(was,
        (__bridge CFDictionaryRef)@{(id)kCTFontOpticalSizeAttribute: @(size)});
    CTFontRef made = CTFontCreateWithFontDescriptor(sized, size, NULL);
    CFRelease(sized);
    CFRelease(was);
    if (made) { CFRelease(font); font = made; }
    return font;
}

// Draws either the letters or the emoji of a line, glyph by glyph.
static void vlad_glyphs(CGContextRef to, CTLineRef line, BOOL colour, CGFloat x, CGFloat base, CGFloat scale, size_t high) {
    for (id each in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef run = (__bridge CTRunRef)each;
        CTFontRef font = (__bridge CTFontRef)((__bridge NSDictionary *)CTRunGetAttributes(run))[(id)kCTFontAttributeName];
        if (!font || colour != ((CTFontGetSymbolicTraits(font) & kCTFontColorGlyphsTrait) != 0)) continue;
        for (CFIndex i = 0, n = CTRunGetGlyphCount(run); i < n; i++) {
            CGGlyph glyph;
            CGPoint at;
            CTRunGetGlyphs(run, CFRangeMake(i, 1), &glyph);
            CTRunGetPositions(run, CFRangeMake(i, 1), &at);
            CGFloat across = floor((x + at.x) * scale * 4) / 4, down = round((base - at.y) * scale);
            CGPoint place = CGPointMake(across / scale, (high - down) / scale);
            CTFontDrawGlyphs(font, &glyph, &place, 1, to);
        }
    }
}

static void vlad_ready_context(CGContextRef to, CGFloat scale) {
    CGContextSetShouldAntialias(to, true);
    CGContextSetAllowsFontSmoothing(to, false);
    CGContextSetAllowsFontSubpixelPositioning(to, true);
    CGContextSetShouldSubpixelPositionFonts(to, true);
    CGContextScaleCTM(to, scale, scale);
}

// Puts one straight-alpha pixel over another.
static void vlad_over(uint8_t *under, const uint8_t *colour, float alpha) {
    if (alpha <= 0) return;
    float kept = under[3] / 255.0f * (1 - alpha), all = alpha + kept;
    for (int c = 0; c < 3; c++) under[c] = (uint8_t)lroundf((colour[c] * alpha + under[c] * kept) / all);
    under[3] = (uint8_t)lroundf(all * 255);
}

static float vlad_linear(float c) { return c <= 0.04045f ? c / 12.92f : powf((c + 0.055f) / 1.055f, 2.4f); }

// text: the lines, one after the other, split by newlines. lines: for each, x,
// top and height of its box in points, font size, face and opacity. out: w by h
// pixels of straight-alpha sRGB, white where nothing shows.
uint64_t vlad_letters(const uint8_t *text, size_t n, const float *lines, size_t m,
                      uint64_t w, uint64_t h, float scale, uint8_t *out, size_t cap) {
    if (!text || !lines || !out || !w || !h || w > 4096 || h > 4096 || scale <= 0 || cap < w * h * 4) return 0;
    @autoreleasepool {
        NSString *all = [[NSString alloc] initWithBytes:text length:n encoding:NSUTF8StringEncoding];
        if (!all) return 0;
        NSArray<NSString *> *each = [all componentsSeparatedByString:@"\n"];
        for (size_t i = 0; i < w * h; i++) memcpy(out + i * 4, (const uint8_t[]){255, 255, 255, 0}, 4);

        // Letters as Blood rasterizes them, in gray; emoji apart, in colour.
        NSMutableData *cover = [NSMutableData dataWithLength:w * h], *paint = [NSMutableData dataWithLength:w * h * 4];
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray(), srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef letters = CGBitmapContextCreate(cover.mutableBytes, w, h, 8, w, gray, (CGBitmapInfo)kCGImageAlphaNone);
        CGContextRef emoji = CGBitmapContextCreate(paint.mutableBytes, w, h, 8, w * 4, srgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(gray);
        CGColorSpaceRelease(srgb);
        BOOL done = letters && emoji;
        if (done) {
            vlad_ready_context(letters, scale);
            vlad_ready_context(emoji, scale);
            CGContextSetGrayFillColor(letters, 1, 1);
            CGContextSetRGBFillColor(emoji, 1, 1, 1, 1);
        }
        for (NSUInteger l = 0; done && l < each.count && (l + 1) * FIELDS <= m; l++) {
            const float *f = lines + l * FIELDS;
            CTFontRef font = vlad_face(f[3], (int)f[4]);
            NSAttributedString *styled = [[NSAttributedString alloc] initWithString:each[l]
                attributes:@{(id)kCTFontAttributeName: (__bridge id)font}];
            CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)styled);
            // Centred in its box, as Blood does with a single line.
            CGFloat base = f[1] + (f[2] + CTFontGetAscent(font) - CTFontGetDescent(font)) * 0.5;
            memset(cover.mutableBytes, 0, cover.length);
            memset(paint.mutableBytes, 0, paint.length);
            vlad_glyphs(letters, line, NO, f[0], base, scale, h);
            vlad_glyphs(emoji, line, YES, f[0], base, scale, h);
            CFRelease(line);
            CFRelease(font);

            // Blood thickens light letters so that blending them in linear light
            // looks as it does in sRGB: the same curve, for a dark backdrop.
            float opacity = f[5], dark = vlad_linear(0.06f), weighed[256];
            for (int a = 0; a < 256; a++) weighed[a] = (vlad_linear(0.06f + 0.94f * a / 255) - dark) / (1 - dark);
            const uint8_t *mask = cover.bytes, *colour = paint.bytes;
            for (size_t i = 0; i < w * h; i++) {
                if (mask[i]) vlad_over(out + i * 4, (const uint8_t[]){255, 255, 255}, opacity * weighed[mask[i]]);
                unsigned a = colour[i * 4 + 3];
                if (!a) continue;
                uint8_t plain[3];
                for (int c = 0; c < 3; c++) plain[c] = (uint8_t)MIN(255u, (colour[i * 4 + c] * 255u + a / 2) / a);
                vlad_over(out + i * 4, plain, opacity * a / 255);
            }
        }
        if (letters) CGContextRelease(letters);
        if (emoji) CGContextRelease(emoji);
        return done;
    }
}
