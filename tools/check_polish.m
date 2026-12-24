// Checks what improves an image, on images made here: first the tools by
// themselves, and then as asked from the menu of a card, against a private
// pasteboard and a temporary history. See tools/check.sh. With VLAD_LOOK, a folder,
// it leaves there what came out, to be looked at.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <mach/mach.h>
#include <stdint.h>

#import "convert.h"
#import "vlad.h"

uint64_t vlad_home(uint8_t *out, size_t cap);
int32_t vlad_watch(void);
uint64_t vlad_next(uint64_t *info, size_t n, uint8_t *app, size_t cap);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_put(uint64_t kind, const uint8_t *text, size_t n);
uint64_t vlad_pause(uint64_t on);
NSMenu *vlad_menu_of(NSString *lines, id target);
NSArray<NSPasteboardItem *> *vlad_items(uint64_t kind, NSString *what, NSString *named);

static int failures;

static void expect(BOOL ok, NSString *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failures += !ok;
}

static double ms_since(CFTimeInterval then) { return (CACurrentMediaTime() - then) * 1000; }

// ---- images ----

static CGImageRef draw(size_t w, size_t h, CFStringRef colours, BOOL clear, void (^how)(CGContextRef c)) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(colours);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)(clear ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast));
    CGColorSpaceRelease(space);
    NSGraphicsContext *was = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    how(c);
    NSGraphicsContext.currentContext = was;
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

static void fill(CGContextRef c, uint32_t rgb, CGRect r) {
    CGContextSetFillColorWithColor(c, [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1].CGColor);
    CGContextFillRect(c, r);
}

// Like a window with text and a chart.
static CGImageRef screenshot(size_t w, size_t h, BOOL dark) {
    return draw(w, h, kCGColorSpaceDisplayP3, NO, ^(CGContextRef c) {
        fill(c, dark ? 0x1E1E20 : 0xFFFFFF, CGRectMake(0, 0, w, h));
        fill(c, dark ? 0x2A2A2D : 0xF1F1F5, CGRectMake(0, 0, w * 0.16, h));
        CGFloat line = w / 90.0;
        NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:line], NSForegroundColorAttributeName: dark ? NSColor.whiteColor : NSColor.blackColor};
        for (int i = 0; i * line * 1.6 < h; i++) {
            if (i % 9 < 5) [@"The numbers of the third quarter came in above what we had planned, and the north kept its pace." drawAtPoint:NSMakePoint(w * 0.2, i * line * 1.6) withAttributes:look];
            else fill(c, 0xD90D21 + (uint32_t)i * 0x000801, CGRectMake(w * 0.2, i * line * 1.6, w * (0.2 + (i * 37 % 50) / 100.0), line));
        }
    });
}

// Grain all over, as a photo has: no two pixels the same.
static CGImageRef grain(size_t w, size_t h) {
    return draw(w, h, kCGColorSpaceSRGB, NO, ^(CGContextRef c) {
        uint8_t *px = CGBitmapContextGetData(c);
        size_t row = CGBitmapContextGetBytesPerRow(c);
        uint32_t seed = 7;
        for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) {
            uint8_t *p = px + y * row + x * 4;
            for (int i = 0; i < 3; i++) {
                seed = seed * 1664525 + 1013904223;
                p[i] = (uint8_t)(120 + 70 * sin(x / 190.0 + i) + 40 * cos(y / 130.0) + (seed >> 27));
            }
            p[3] = 255;
        }
    });
}

// A fox on a field: something that stands out.
static CGImageRef portrait(size_t side) {
    return draw(side, side, kCGColorSpaceDisplayP3, NO, ^(CGContextRef c) {
        NSGradient *sky = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:0.35 green:0.55 blue:0.35 alpha:1] endingColor:[NSColor colorWithSRGBRed:0.65 green:0.8 blue:0.95 alpha:1]];
        [sky drawInRect:NSMakeRect(0, 0, side, side) angle:90];
        [@"🦊" drawAtPoint:NSMakePoint(side * 0.2, side * 0.15) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:side * 0.5]}];
    });
}

// ---- looking at them ----

typedef struct { uint8_t r, g, b, a; } Dot;

// The colours it counts in: one with few of them has those of its list.
static CGColorSpaceRef space_of(CGImageRef image) {
    CGColorSpaceRef space = CGImageGetColorSpace(image);
    return CGColorSpaceGetModel(space) == kCGColorSpaceModelIndexed ? CGColorSpaceGetBaseColorSpace(space) : space;
}

static Dot dot_at(CGImageRef image, size_t x, size_t y) {
    Dot d = {0};
    CGContextRef c = CGBitmapContextCreate(&d, 1, 1, 8, 4, space_of(image), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    // As they are, from the top left.
    CGContextSetBlendMode(c, kCGBlendModeCopy);
    CGContextDrawImage(c, CGRectMake(-(CGFloat)x, -(CGFloat)(CGImageGetHeight(image) - 1 - y), CGImageGetWidth(image), CGImageGetHeight(image)), image);
    CGContextRelease(c);
    return d;
}

static BOOL is_near(Dot d, int r, int g, int b, int a, int by) { return abs(d.r - r) <= by && abs(d.g - g) <= by && abs(d.b - b) <= by && abs(d.a - a) <= by; }

static NSString *profile(CGImageRef image) {
    NSString *name = CFBridgingRelease(CGColorSpaceCopyName(space_of(image)));
    if (name) return name;
    NSData *own = CFBridgingRelease(CGColorSpaceCopyICCData(space_of(image)));
    return own.description;
}

static BOOL sized(CGImageRef image, size_t w, size_t h) { return image && CGImageGetWidth(image) == w && CGImageGetHeight(image) == h; }

static CGImageRef opened(NSData *data) {
    CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
    CGImageRef image = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
    if (from) CFRelease(from);
    return image;
}

static NSDictionary *about(NSData *data) {
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    NSDictionary *all = from ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL)) : nil;
    if (from) CFRelease(from);
    return all;
}

// Where, when and with what it was taken.
static BOOL says_too_much(NSData *data) {
    NSDictionary *all = about(data), *exif = all[(id)kCGImagePropertyExifDictionary], *tiff = all[(id)kCGImagePropertyTIFFDictionary];
    return all[(id)kCGImagePropertyGPSDictionary] || exif[(id)kCGImagePropertyExifDateTimeOriginal] || exif[(id)kCGImagePropertyExifUserComment]
        || tiff[(id)kCGImagePropertyTIFFMake] || tiff[(id)kCGImagePropertyTIFFModel]
        || [data rangeOfData:[@"Vladford" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, data.length)].length;
}

static NSData *written(CGImageRef image, UTType *type, NSDictionary *with) {
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)type.identifier, 1, NULL);
    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef)with);
    CGImageDestinationFinalize(to);
    CFRelease(to);
    return data;
}

static NSString *work;

static NSString *saved(NSData *data, NSString *name) {
    NSString *path = [work stringByAppendingPathComponent:name];
    [data writeToFile:path atomically:NO];
    return path;
}

// Left to be looked at, if someone wants to.
static void look(NSData *data, NSString *name) {
    NSString *folder = NSProcessInfo.processInfo.environment[@"VLAD_LOOK"];
    if (folder.length) [data writeToFile:[folder stringByAppendingPathComponent:name] atomically:NO];
}

static double in_use(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    return task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n) ? 0 : info.phys_footprint / 1e6;
}

// ---- the tools ----

static void check_opening(void) {
    CGImageRef p3 = draw(40, 20, kCGColorSpaceDisplayP3, NO, ^(CGContextRef c) {
        fill(c, 0x2040FF, CGRectMake(0, 0, 40, 20));
        fill(c, 0xD90D21, CGRectMake(0, 10, 20, 10));
    });
    NSDictionary *secrets = @{
        (id)kCGImagePropertyOrientation: @6, (id)kCGImagePropertyDPIWidth: @144, (id)kCGImagePropertyDPIHeight: @144,
        (id)kCGImagePropertyGPSDictionary: @{(id)kCGImagePropertyGPSLatitude: @33.4, (id)kCGImagePropertyGPSLatitudeRef: @"S", (id)kCGImagePropertyGPSLongitude: @70.6, (id)kCGImagePropertyGPSLongitudeRef: @"W"},
        (id)kCGImagePropertyExifDictionary: @{(id)kCGImagePropertyExifDateTimeOriginal: @"2026:12:24 10:00:00"},
        (id)kCGImagePropertyTIFFDictionary: @{(id)kCGImagePropertyTIFFMake: @"Vladford"},
    };
    NSData *jpeg = written(p3, UTTypeJPEG, secrets);
    expect(says_too_much(jpeg), @"the picture made for this does say where it was taken");
    double dpi = 0;
    CGImageRef image = vlad_picture_open(saved(jpeg, @"turned.jpg"), &dpi);
    // Orientation 6: its top left corner is at the top right.
    Dot red = dot_at(p3, 5, 3);
    expect(sized(image, 20, 40) && red.r > 150 && is_near(dot_at(image, 15, 5), red.r, red.g, red.b, 255, 12) && dot_at(image, 5, 35).b > 200, @"a picture turned on its side is opened upright");
    expect([profile(image) isEqualToString:(__bridge NSString *)kCGColorSpaceDisplayP3] && dpi == 144, @"with its colours and its pixels to the point");
    VladPolished how;
    CGImageRef made[] = {vlad_resize(image, 0.5, NO), vlad_backdrop(image, VLAD_BACKDROP_USUAL)};
    for (int i = 0; i < 2; i++) {
        NSData *data = vlad_picture_png(made[i], dpi);
        CGImageRef back = opened(data);
        expect(made[i] && [profile(back) isEqualToString:profile(p3)] && !says_too_much(data) && [about(data)[(id)kCGImagePropertyOrientation] ?: @1 intValue] == 1
            && lround([about(data)[(id)kCGImagePropertyDPIWidth] doubleValue]) == 144, i ? @"and so is it with a backdrop, without where it was taken" : @"and so is it in another size, without where it was taken");
        CGImageRelease(back);
        CGImageRelease(made[i]);
    }
    VladSqueezed got;
    NSData *small = vlad_compress(image, (VladSqueeze){.dpi = dpi}, &got);
    CGImageRef back = opened(small);
    expect(small && [profile(back) isEqualToString:profile(p3)] && !says_too_much(small), @"and as a smaller file");
    CGImageRelease(back);
    CGImageRelease(image);
    CGImageRelease(p3);

    expect(!vlad_picture_open(saved([@"this is not a picture" dataUsingEncoding:NSUTF8StringEncoding], @"broken.png"), &dpi), @"what is not a picture is not opened");
    CGImageRef whole = grain(300, 300);
    NSData *png = written(whole, UTTypePNG, @{});
    expect(!vlad_picture_open(saved([png subdataWithRange:NSMakeRange(0, png.length / 2)], @"half.png"), &dpi), @"nor is half of one");
    expect(!vlad_picture_open([work stringByAppendingPathComponent:@"none.png"], &dpi), @"nor one that is not there");
    CGImageRelease(whole);
    expect(!vlad_resize(NULL, 0.5, NO) && !vlad_backdrop(NULL, VLAD_BACKDROP_USUAL) && !vlad_cut_out(NULL, YES, &how) && !vlad_compress(NULL, (VladSqueeze){0}, NULL)
        && !vlad_picture_png(NULL, 72), @"and of nothing comes nothing");
}

static void check_size(void) {
    CGImageRef shot = screenshot(1441, 901, NO);
    struct { double part; size_t w, h; } parts[] = {{0.75, 1081, 676}, {0.5, 721, 451}, {0.25, 360, 225}, {1, 1441, 901}, {2, 1441, 901}, {0, 0, 0}};
    BOOL exact = YES;
    for (int i = 0; i < 5; i++) {
        CGImageRef out = vlad_resize(shot, parts[i].part, NO);
        exact = exact && sized(out, parts[i].w, parts[i].h) && [profile(out) isEqualToString:profile(shot)];
        CGImageRelease(out);
    }
    expect(exact, @"75, 50 and 25 % give the pixels that were said, and it is not made larger");
    CGImageRef out = vlad_resize(shot, 2, YES), longest = vlad_resize_to(shot, 1000, NO), same = vlad_resize_to(shot, 5000, NO);
    expect(sized(out, 2882, 1802), @"unless it is asked for");
    expect(sized(longest, 1000, 625) && sized(same, 1441, 901), @"by its longest side, the other follows");
    CGImageRelease(out);
    CGImageRelease(longest);
    CGImageRelease(same);
    CGImageRelease(shot);

    CGImageRef clear = draw(400, 400, kCGColorSpaceDisplayP3, YES, ^(CGContextRef c) {
        CGContextSetRGBFillColor(c, 1, 0, 0, 1);
        CGContextFillEllipseInRect(c, CGRectMake(50, 50, 300, 300));
    });
    CGImageRef half = vlad_resize(clear, 0.5, NO);
    Dot corner = dot_at(half, 3, 3), middle = dot_at(half, 100, 100);
    BOOL dirty = NO, soft = NO;
    for (size_t x = 20; x < 32; x++) {
        Dot d = dot_at(half, x, 100);
        if (d.a > 20 && d.a < 235) soft = YES;
        // Its edge is the red it was, only fainter: no black and no white in it.
        if (d.a > 20 && abs(d.r * 255 / d.a - middle.r) > 12) dirty = YES;
    }
    expect(corner.a == 0 && middle.a == 255 && soft && !dirty, @"what is see-through stays so, with a clean edge");
    CGImageRelease(half);
    CGImageRelease(clear);

    CGImageRef one = draw(1, 1, kCGColorSpaceSRGB, NO, ^(CGContextRef c) { fill(c, 0x336699, CGRectMake(0, 0, 1, 1)); });
    VladPolished how;
    VladSqueezed got;
    CGImageRef small = vlad_resize(one, 0.25, NO), dressed = vlad_backdrop(one, VLAD_BACKDROP_USUAL), cut = vlad_cut_out(one, YES, &how);
    NSData *squeezed = vlad_compress(one, (VladSqueeze){.before = 60}, &got);
    expect(sized(small, 1, 1) && dressed && !cut && how == VLAD_NO_SUBJECT && !squeezed && got.how == VLAD_NO_GAIN, @"an image of one pixel goes through all of it");
    CGImageRelease(small);
    CGImageRelease(dressed);
    CGImageRelease(one);
}

static void check_cutting(void) {
    CGImageRef fox = portrait(900);
    VladPolished how = VLAD_POLISH_FAILED;
    CGImageRef whole = vlad_cut_out(fox, NO, &how);
    look(vlad_picture_png(fox, 72), @"cut-before.png");
    look(vlad_picture_png(whole, 72), @"cut-after.png");
    expect(whole && how == VLAD_POLISH_DONE && sized(whole, 900, 900), @"a subject is found, and the picture keeps its size");
    expect(dot_at(whole, 5, 5).a == 0 && dot_at(whole, 895, 895).a == 0 && dot_at(whole, 450, 500).a == 255, @"nothing is left around it, and it is whole");
    expect([profile(whole) isEqualToString:profile(fox)], @"in the colours it had");
    size_t soft = 0, green = 0;
    for (size_t y = 0; y < 900; y += 3) for (size_t x = 0; x < 900; x += 3) {
        Dot d = dot_at(whole, x, y);
        if (d.a < 10 || d.a > 245) continue;
        soft++;
        // What was behind, showing in the edge.
        if (d.g * 255 / d.a > d.r * 255 / d.a + 40) green++;
    }
    expect(soft > 20 && green * 10 < soft, @"its edge is soft, and what was behind does not show in it");
    CGImageRef trimmed = vlad_cut_out(fox, YES, &how);
    BOOL tight = trimmed && CGImageGetWidth(trimmed) < 800 && CGImageGetHeight(trimmed) < 800;
    for (int side = 0; tight && side < 4; side++) {
        size_t w = CGImageGetWidth(trimmed), h = CGImageGetHeight(trimmed), found = 0;
        for (size_t i = 0; i < (side < 2 ? w : h); i++) found += (side == 0 ? dot_at(trimmed, i, 0) : side == 1 ? dot_at(trimmed, i, h - 1) : side == 2 ? dot_at(trimmed, 0, i) : dot_at(trimmed, w - 1, i)).a > 0;
        tight = found > 0;
    }
    expect(tight, @"trimmed, it touches the four sides");
    // Dressed, what shows around it is the backdrop, and its shadow is not a box.
    VladBackdrop none = VLAD_BACKDROP_USUAL;
    none.back = VLAD_BACK_NONE;
    CGImageRef dressed = vlad_backdrop(trimmed, none);
    size_t w = CGImageGetWidth(dressed), h = CGImageGetHeight(dressed), margin = (w - CGImageGetWidth(trimmed)) / 2;
    Dot corner = dot_at(dressed, margin + 4, margin + CGImageGetHeight(trimmed) - 4), chin = dot_at(dressed, w / 2, h - margin + 6), middle = dot_at(dressed, w / 2, h / 2);
    look(vlad_picture_png(dressed, 72), @"cut-dressed.png");
    expect(middle.a == 255 && corner.a < 60 && corner.r + corner.g + corner.b < 12 && chin.a > corner.a + 20, @"on a backdrop it keeps its shape, and throws its own shadow");
    CGImageRelease(dressed);
    CGImageRelease(whole);
    CGImageRelease(trimmed);
    CGImageRelease(fox);

    CGImageRef flat = draw(800, 600, kCGColorSpaceSRGB, NO, ^(CGContextRef c) { fill(c, 0x88AACC, CGRectMake(0, 0, 800, 600)); });
    how = VLAD_POLISH_DONE;
    expect(!vlad_cut_out(flat, YES, &how) && how == VLAD_NO_SUBJECT, @"with no subject it says so and gives nothing");
    CGImageRelease(flat);
}

static void check_backdrop(void) {
    for (int dark = 0; dark < 2; dark++) {
        CGImageRef shot = screenshot(1440, 900, dark), out = vlad_backdrop(shot, VLAD_BACKDROP_USUAL);
        size_t w = CGImageGetWidth(out), h = CGImageGetHeight(out), side = (w - 1440) / 2, above = (h - 900) / 2;
        look(vlad_picture_png(out, 144), dark ? @"backdrop-dark.png" : @"backdrop-light.png");
        expect(side == above && side > 60 && side < 200 && w == 1440 + side * 2 && h == 900 + above * 2, @"a backdrop leaves the same margin all around");
        BOOL same = YES;
        for (size_t i = 0; i < 40; i++) {
            size_t x = 60 + i * 33, y = 60 + i * 19;
            Dot a = dot_at(shot, x, y), b = dot_at(out, x + side, y + above);
            same = same && is_near(a, b.r, b.g, b.b, 255, 1);
        }
        Dot corner = dot_at(out, side, above), under = dot_at(out, w / 2, h - above + 6), far = dot_at(out, w / 2, h - 3);
        expect(same && [profile(out) isEqualToString:profile(shot)], @"not a pixel of the picture changes");
        expect(!is_near(corner, dot_at(shot, 0, 0).r, dot_at(shot, 0, 0).g, dot_at(shot, 0, 0).b, 255, 30), @"but its corners, that are round");
        expect(under.r + under.g + under.b < far.r + far.g + far.b, @"and it throws a shadow");
        CGImageRelease(out);
        CGImageRelease(shot);
    }
    CGImageRef shot = screenshot(1440, 900, NO);
    BOOL all = YES;
    for (int back = VLAD_BACK_NONE; back <= VLAD_BACK_SAND; back++) {
        VladBackdrop look = VLAD_BACKDROP_USUAL;
        look.back = back;
        look.colour = 0x2060C0;
        CGImageRef out = vlad_backdrop(shot, look);
        Dot d = dot_at(out, 2, 2);
        all = all && out && (back == VLAD_BACK_NONE ? d.a == 0 : d.a == 255) && (back != VLAD_BACK_PLAIN || d.b > d.r + 60);
        CGImageRelease(out);
    }
    expect(all, @"each background is there, and none is see-through");
    VladBackdrop none = {VLAD_BACK_VLAD, VLAD_RED, 0, 0, 0};
    CGImageRef out = vlad_backdrop(shot, none);
    expect(sized(out, 1440, 900) && is_near(dot_at(out, 0, 0), dot_at(shot, 0, 0).r, dot_at(shot, 0, 0).g, dot_at(shot, 0, 0).b, 255, 1), @"with no margin, no corners and no shadow it is the picture");
    CGImageRelease(out);
    // With each control at one end or the other.
    all = YES;
    for (int i = 0; i < 8; i++) {
        VladBackdrop end = {VLAD_BACK_OWN, 0, i & 1 ? 0.5 : 0.05, i & 2 ? 0.8 : 0, i & 4 ? 1 : 0};
        out = vlad_backdrop(shot, end);
        all = all && out;
        CGImageRelease(out);
    }
    expect(all, @"nor does it break with a control at its end");
    CGImageRelease(shot);
}

static void check_compressing(void) {
    VladSqueezed got;
    CGImageRef shot = screenshot(2880, 1800, NO);
    NSData *was = vlad_picture_png(shot, 144), *now = vlad_compress(shot, (VladSqueeze){.before = was.length, .dpi = 144}, &got);
    CGImageRef back = opened(now);
    expect(now && got.how == VLAD_POLISH_DONE && got.same && got.bytes == now.length && now.length * 2 < was.length && sized(back, 2880, 1800), @"a screenshot is left at less than half, as large as it was");
    expect([vlad_picture_kind(now) isEqualToString:@"png"], @"as a PNG with fewer colours, that keeps its letters sharp");
    expect([profile(back) isEqualToString:profile(shot)] && lround([about(now)[(id)kCGImagePropertyDPIWidth] doubleValue]) == 144, @"with its colours and its pixels to the point");
    size_t off = 0;
    for (size_t i = 0; i < 500; i++) {
        Dot a = dot_at(shot, i * 5 + 100, i * 3 + 20), b = dot_at(back, i * 5 + 100, i * 3 + 20);
        if (!is_near(a, b.r, b.g, b.b, 255, 12)) off++;
    }
    Dot paper = dot_at(back, 2870, 10);
    expect(off == 0 && is_near(paper, 255, 255, 255, 255, 0), @"nobody could tell, and white is still white");
    look(was, @"compress-before.png");
    look(now, @"compress-after.png");
    CGImageRelease(back);
    // Made small already, there is nothing to gain.
    CGImageRef again = opened(now);
    expect(!vlad_compress(again, (VladSqueeze){.before = now.length, .dpi = 144}, &got) && got.how == VLAD_NO_GAIN && got.bytes == 0, @"and once more, it says there is nothing to gain and makes nothing");
    CGImageRelease(again);
    CGImageRelease(shot);

    CGImageRef photo = grain(1600, 1200);
    was = vlad_picture_png(photo, 72);
    now = vlad_compress(photo, (VladSqueeze){.before = was.length}, &got);
    expect([vlad_picture_kind(now) isEqualToString:@"jpg"] && now.length * 2 < was.length, @"a photo becomes a JPEG");
    NSData *heic = vlad_compress(photo, (VladSqueeze){.before = was.length, .heic = YES}, &got);
    expect(heic.length <= now.length, @"or a HEIC if it is let, never larger");
    BOOL under = YES;
    for (size_t most = 400000; most >= 6000; most /= 4) {
        NSData *tight = vlad_compress(photo, (VladSqueeze){.before = was.length, .under = most}, &got);
        CGImageRef fits = opened(tight);
        under = under && tight.length && tight.length <= most && sized(fits, got.wide, got.high);
        CGImageRelease(fits);
    }
    expect(under && !got.same && got.wide < 1600, @"under a size that was asked for it always fits, smaller if it must");
    expect(!vlad_compress(photo, (VladSqueeze){.before = was.length, .under = 40}, &got) && got.how == VLAD_NO_GAIN, @"and if it cannot be, it says so");
    CGImageRelease(photo);

    // Thin lines of strong colours, too many of them for a list: a JPEG would blur them.
    CGImageRef wires = draw(600, 400, kCGColorSpaceSRGB, NO, ^(CGContextRef c) {
        for (int y = 0; y < 400; y++) for (int x = 0; x < 600; x += 2) {
            fill(c, y % 2 ? 0xFF0000 + (uint32_t)(x / 3) : 0x0000FF + (uint32_t)(x / 3 << 8), CGRectMake(x, y, 1, 1));
            fill(c, y % 2 ? 0x00FF00 + (uint32_t)(y / 2) : 0xFFFF00 + (uint32_t)(y / 2), CGRectMake(x + 1, y, 1, 1));
        }
    });
    now = vlad_compress(wires, (VladSqueeze){0}, &got);
    expect(![vlad_picture_kind(now) isEqualToString:@"jpg"], @"what a JPEG would spoil does not become one");
    CGImageRelease(wires);

    CGImageRef clear = draw(700, 500, kCGColorSpaceSRGB, YES, ^(CGContextRef c) {
        [@"🦊🌵" drawAtPoint:NSMakePoint(40, 80) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:240]}];
    });
    was = vlad_picture_png(clear, 72);
    now = vlad_compress(clear, (VladSqueeze){.before = was.length}, &got);
    back = opened(now);
    expect([vlad_picture_kind(now) isEqualToString:@"png"] && now.length < was.length, @"one that is see-through is still a PNG");
    BOOL kept = dot_at(back, 2, 2).a == 0;
    size_t soft = 0;
    for (size_t y = 0; y < 500; y += 4) for (size_t x = 0; x < 700; x += 4) {
        Dot a = dot_at(clear, x, y), b = dot_at(back, x, y);
        if (a.a > 20 && a.a < 235) soft++;
        kept = kept && abs(a.a - b.a) <= 40 && (a.a != 0 || b.a == 0);
    }
    expect(kept && soft > 20, @"and what could be seen through it still can");
    NSData *tight = vlad_compress(clear, (VladSqueeze){.before = was.length, .under = 20000}, &got);
    CGImageRef little = opened(tight);
    expect(tight.length && tight.length <= 20000 && dot_at(little, 1, 1).a == 0, @"under a size too");
    look(was, @"clear-before.png");
    look(now, @"clear-after.png");
    CGImageRelease(little);
    CGImageRelease(back);
    CGImageRelease(clear);
}

static void check_large(void) {
    CGImageRef shot = screenshot(6016, 3384, NO), common = screenshot(2880, 1800, NO);
    for (int large = 0; large < 2; large++) {
        CGImageRef image = large ? shot : common;
        CGImageRef small = vlad_resize_to(image, 1200, NO);
        double best[3] = {1e9, 1e9, 1e9};
        for (int i = 0; i < 5; i++) {
            CFTimeInterval at = CACurrentMediaTime();
            CGImageRef out = vlad_backdrop(small, VLAD_BACKDROP_USUAL);
            best[0] = MIN(best[0], ms_since(at));
            CGImageRelease(out);
            at = CACurrentMediaTime();
            out = vlad_backdrop(image, VLAD_BACKDROP_USUAL);
            best[1] = MIN(best[1], ms_since(at));
            CGImageRelease(out);
            at = CACurrentMediaTime();
            out = vlad_resize(image, 0.5, NO);
            best[2] = MIN(best[2], ms_since(at));
            CGImageRelease(out);
        }
        CFTimeInterval at = CACurrentMediaTime();
        VladSqueezed got;
        NSData *now = vlad_compress(image, (VladSqueeze){0}, &got);
        double squeezed = ms_since(at);
        VladPolished how;
        at = CACurrentMediaTime();
        CGImageRef cut = vlad_cut_out(image, YES, &how);
        printf("     %zu × %zu: backdrop %.0f ms (%.0f as it moves), half the size %.0f, a smaller file %.0f, its background %.0f\n",
            CGImageGetWidth(image), CGImageGetHeight(image), best[1], best[0], best[2], squeezed, ms_since(at));
        CGImageRelease(cut);
        CGImageRelease(small);
        // Generous: the machine may be busy with something else.
        expect(now && best[0] < 60 && best[1] < 800, large ? @"one of 6K goes through all of it" : @"a common screenshot follows a control that moves");
    }
    // The first round leaves what the system keeps for the next ones.
    double before = 0;
    for (int round = 0; round < 6; round++) {
        @autoreleasepool {
            VladPolished how;
            VladSqueezed got;
            CGImageRef a = vlad_backdrop(shot, VLAD_BACKDROP_USUAL), b = vlad_resize(shot, 0.5, NO), c = vlad_cut_out(b, YES, &how);
            NSData *d = vlad_compress(b, (VladSqueeze){0}, &got), *e = vlad_picture_png(b, 72);
            (void)d, (void)e;
            CGImageRelease(a);
            CGImageRelease(b);
            CGImageRelease(c);
        }
        if (round == 1) before = in_use();
    }
    double after = in_use();
    printf("     %.0f MB in use after two rounds, %.0f after six\n", before, after);
    // One 6K image alone takes 80, and one not let go of would be there four times.
    expect(after < before + 150, @"and it lets go of the memory");
    CGImageRelease(shot);
    CGImageRelease(common);
}

// ---- from the menu of a card ----

static NSPasteboard *board;
static NSString *home;

static void turn(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

typedef struct { uint64_t count, kind, w, h, stamp, print; char who[64]; } Taken;

static Taken take(void) {
    Taken t = {0};
    uint64_t info[7];
    uint8_t who[512] = {0};
    while (vlad_next(info, 7, who, sizeof who - 1)) {
        t = (Taken){t.count + 1, info[0], info[2], info[3], info[4], info[5], {0}};
        strlcpy(t.who, (char *)who, sizeof t.who);
    }
    return t;
}

// Waits for the news of an image. What it said, or -1.
static int64_t news(uint64_t id) {
    for (int i = 0; i < 600; i++) {
        uint64_t n[3];
        while (vlad_heard(n, 3)) if (n[0] == VLAD_POLISHED && n[1] == id) return (int64_t)n[2];
        turn(0.05);
    }
    return -1;
}

static NSString *file_of(uint64_t id) { return [home stringByAppendingFormat:@"/images/%llu.png", id]; }

static NSUInteger files_in(NSString *folder) { return [NSFileManager.defaultManager contentsOfDirectoryAtPath:[home stringByAppendingPathComponent:folder] error:nil].count; }

static uint64_t ask(uint64_t id, uint64_t what, uint64_t part) {
    const char *path = file_of(id).UTF8String;
    return vlad_polish(id, (const uint8_t *)path, strlen(path), what, part);
}

// Copies an image as another app would, and says its card.
static Taken copied(NSData *png) {
    [board clearContents];
    [board setData:png forType:NSPasteboardTypePNG];
    turn(1.0);
    return take();
}

static void check_cards(void) {
    enum { CUT = 1, BACKDROP = 2, RESIZE = 3, COMPRESS = 4 };
    // As polish.blood writes it, with the formats after it.
    NSMenu *menu = vlad_menu_of(@"1\tCopy\n30\tImprove Image\n31\tRemove Background\t>\n34\tResize to 50% (720 × 450)\t>\n36\tCompress\t>\n99\tConvert To\n100\tJPG\t>\n0\t\n6\tDelete\n", nil);
    NSMenuItem *improve = [menu itemAtIndex:1];
    expect(menu.numberOfItems == 5 && [improve.title isEqualToString:@"Improve Image"] && !improve.action && improve.submenu.numberOfItems == 3 && [improve.submenu itemAtIndex:1].tag == 34
        && [menu itemAtIndex:2].submenu.numberOfItems == 1, @"what improves an image hangs from one entry of the menu");

    CGImageRef shot = screenshot(1440, 900, NO), photo = grain(900, 700), fox = portrait(700);
    Taken t = copied(vlad_picture_png(shot, 144));
    NSData *original = [NSData dataWithContentsOfFile:file_of(t.stamp)];
    expect(t.count == 1 && t.w == 1440 && original.length, @"a screenshot is in the history");

    expect(ask(t.stamp, RESIZE, 50) == 1 && ask(t.stamp, COMPRESS, 0) == 0, @"one thing at a time is done to an image");
    expect(news(t.stamp) == 1 && take().count == 0 && files_in(@"images") == 1, @"it says when it is ready, and nothing is written yet");
    expect(vlad_polished(t.stamp, 1) == 1, @"wanted, it is kept");
    turn(0.6);
    Taken half = take();
    CGImageRef pasted = opened([board dataForType:NSPasteboardTypePNG]);
    expect(half.count == 1 && half.w == 720 && half.h == 450 && !strcmp(half.who, "Vlad\t") && files_in(@"images") == 2, @"as a new copy, made by Vlad");
    expect(sized(pasted, 720, 450) && [[NSData dataWithContentsOfFile:file_of(t.stamp)] isEqualToData:original], @"it is on the clipboard, and the original is as it was");
    CGImageRelease(pasted);

    ask(t.stamp, BACKDROP, 0);
    expect(news(t.stamp) == 1 && vlad_polished(t.stamp, 1), @"with a backdrop");
    turn(0.8);
    Taken dressed = take();
    expect(dressed.count == 1 && dressed.w > 1500, @"and it is another copy");

    // Screenshots stay PNG: nothing else changes for them.
    ask(t.stamp, COMPRESS, 0);
    int64_t said = news(t.stamp);
    vlad_polished(t.stamp, 1);
    turn(0.6);
    Taken few = take();
    NSData *file = [NSData dataWithContentsOfFile:file_of(few.stamp)];
    expect(said > 150 && said < 200 && file.length < original.length && said - 100 == (int64_t)((original.length - file.length) * 100 / original.length), @"it says by how much it is smaller, and it is true");
    expect([file isEqualToData:[board dataForType:NSPasteboardTypePNG]] && board.pasteboardItems.count == 1 && ![board availableTypeFromArray:@[NSPasteboardTypeFileURL]], @"what is pasted is that very file");
    ask(few.stamp, COMPRESS, 0);
    NSInteger changes = board.changeCount;
    expect(news(few.stamp) == VLAD_NO_GAIN && !vlad_polished(few.stamp, 0) && board.changeCount == changes, @"made smaller again it says it cannot be, and the clipboard is not touched");

    // A JPEG: under the name of always, it is what it is wherever it goes.
    Taken p = copied(vlad_picture_png(photo, 72));
    ask(p.stamp, COMPRESS, 0);
    said = news(p.stamp);
    vlad_polished(p.stamp, 1);
    turn(0.6);
    Taken small = take();
    file = [NSData dataWithContentsOfFile:file_of(small.stamp)];
    expect(said > 105 && [vlad_picture_kind(file) isEqualToString:@"jpg"] && small.w == 900 && small.h == 700, @"a photo is kept as the JPEG it became, not as a PNG of it");
    NSString *url = [board stringForType:NSPasteboardTypeFileURL], *out = [NSURL URLWithString:url].path;
    expect(board.pasteboardItems.count == 1 && [[board dataForType:UTTypeJPEG.identifier] isEqualToData:file] && ![board dataForType:NSPasteboardTypePNG], @"it is pasted as a JPEG");
    expect([out.pathExtension isEqualToString:@"jpg"] && [out hasPrefix:[home stringByAppendingFormat:@"/arrastre/%llu/", small.stamp]] && [[NSData dataWithContentsOfFile:out] isEqualToData:file],
        @"or as a file with a readable name, in the folder that goes with its card");
    NSImage *seen = [[NSImage alloc] initWithPasteboard:board];
    expect(seen.representations.firstObject.pixelsWide == 900, @"and any app can read it");

    [board clearContents];
    const char *path = file_of(small.stamp).UTF8String;
    expect(vlad_put(VLAD_IMAGE, (const uint8_t *)path, strlen(path)) == 1 && [[board dataForType:UTTypeJPEG.identifier] isEqualToData:file] && [[board stringForType:NSPasteboardTypeFileURL] isEqualToString:url],
        @"copied again from its card, the same");
    // As another start of Vlad finds it: the same print, so no second card.
    NSPasteboardItem *found = [NSPasteboardItem new];
    [found setData:file forType:UTTypeJPEG.identifier];
    [found setString:url forType:NSPasteboardTypeFileURL];
    [board clearContents];
    [board writeObjects:@[found]];
    turn(1.0);
    Taken twin = take();
    expect(twin.count == 1 && twin.print == small.print, @"found on the clipboard, it is known to be the same one");

    NSString *named = [work stringByAppendingPathComponent:@"arrastre/9/Image 2026-12-23 17.24.png"];
    NSPasteboardItem *item = vlad_items(VLAD_IMAGE, file_of(small.stamp), named).firstObject;
    expect([[item dataForType:UTTypeJPEG.identifier] isEqualToData:file] && [[NSURL URLWithString:[item stringForType:NSPasteboardTypeFileURL]].path.lastPathComponent isEqualToString:@"Image 2026-12-23 17.24.jpg"],
        @"dragged, it is a .jpg");
    item = vlad_items(VLAD_IMAGE, file_of(t.stamp), named).firstObject;
    expect([[item dataForType:NSPasteboardTypePNG] isEqualToData:original] && [[item stringForType:NSPasteboardTypeFileURL] hasSuffix:@".png"], @"and a PNG is still a .png");
    expect([vlad_format_of(file_of(small.stamp)) isEqualToString:@"jpg"] && [vlad_format_of(file_of(t.stamp)) isEqualToString:@"png"], @"the converter knows which one is which");
    ask(small.stamp, RESIZE, 50);
    expect(news(small.stamp) == 1 && vlad_polished(small.stamp, 1), @"a JPEG can be made smaller");
    turn(0.6);
    Taken less = take();
    NSData *lesser = [NSData dataWithContentsOfFile:file_of(less.stamp)];
    expect(less.w == 450 && [vlad_picture_kind(lesser) isEqualToString:@"jpg"] && lesser.length < file.length, @"and it is still one, and weighs less");

    // Without its background.
    Taken f = copied(vlad_picture_png(fox, 72));
    ask(f.stamp, CUT, 0);
    expect(news(f.stamp) == 1 && vlad_polished(f.stamp, 1), @"a background is removed");
    turn(0.6);
    Taken alone = take();
    CGImageRef cut = opened([board dataForType:NSPasteboardTypePNG]);
    expect(alone.count == 1 && cut && dot_at(cut, 1, 1).a == 0 && CGImageGetWidth(cut) < 700, @"and what is pasted has none");
    CGImageRelease(cut);

    // Deleted half way: Blood does not want it.
    NSUInteger images = files_in(@"images"), smalls = files_in(@"small"), left = files_in(@"arrastre");
    changes = board.changeCount;
    ask(p.stamp, COMPRESS, 0);
    [NSFileManager.defaultManager removeItemAtPath:file_of(p.stamp) error:nil];
    news(p.stamp);
    expect(vlad_polished(p.stamp, 0) == 0, @"an image deleted half way is not wanted any more");
    turn(0.6);
    expect(take().count == 0 && board.changeCount == changes && files_in(@"images") == images - 1 && files_in(@"small") == smalls && files_in(@"arrastre") == left, @"and nothing is left of it");
    expect(vlad_polished(p.stamp, 1) == 0, @"nor can it come back");
    ask(p.stamp, BACKDROP, 0);
    expect(news(p.stamp) == VLAD_POLISH_FAILED && vlad_polished(p.stamp, 0) == 0, @"one that is not there says it could not be opened");
    [[@"not a picture" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:file_of(p.stamp) atomically:NO];
    ask(p.stamp, COMPRESS, 0);
    expect(news(p.stamp) == VLAD_POLISH_FAILED && vlad_polished(p.stamp, 0) == 0, @"nor could a broken one");

    // Something else copied meanwhile is not written over, and two in a row both get there.
    ask(t.stamp, RESIZE, 25);
    ask(f.stamp, RESIZE, 25);
    expect(news(t.stamp) == 1, @"one after another");
    vlad_polished(t.stamp, 1);
    expect(news(f.stamp) == 1 && vlad_polished(f.stamp, 1), @"two images can wait their turn");
    turn(0.6);
    pasted = opened([board dataForType:NSPasteboardTypePNG]);
    expect(take().count == 2 && sized(pasted, 175, 175), @"and the last one is on the clipboard");
    CGImageRelease(pasted);
    ask(t.stamp, RESIZE, 75);
    [board clearContents];
    [board setString:@"something else" forType:NSPasteboardTypeString];
    news(t.stamp);
    vlad_polished(t.stamp, 1);
    turn(1.0);
    expect(take().count == 2 && [[board stringForType:NSPasteboardTypeString] isEqualToString:@"something else"], @"what was copied meanwhile stays on the clipboard, and both are in the history");

    vlad_pause(1);
    images = files_in(@"images");
    ask(t.stamp, RESIZE, 75);
    news(t.stamp);
    vlad_polished(t.stamp, 1);
    turn(0.6);
    pasted = opened([board dataForType:NSPasteboardTypePNG]);
    expect(take().count == 0 && files_in(@"images") == images && sized(pasted, 1080, 675), @"while paused, it only goes to the clipboard");
    CGImageRelease(pasted);
    vlad_pause(0);
    CGImageRelease(shot);
    CGImageRelease(photo);
    CGImageRelease(fox);
}

int main(void) {
    @autoreleasepool {
        NSDictionary *with = NSProcessInfo.processInfo.environment;
        NSString *name = with[@"VLAD_BOARD"];
        home = with[@"VLAD_HOME"];
        work = with[@"VLAD_WORK"];
        if (!name.length || !home.length || !work.length) {
            fprintf(stderr, "set VLAD_BOARD, VLAD_HOME and VLAD_WORK: see tools/check.sh\n");
            return 2;
        }
        board = [NSPasteboard pasteboardWithName:name];
        [board clearContents];
        check_opening();
        check_size();
        check_cutting();
        check_backdrop();
        check_compressing();
        check_large();
        uint8_t path[2048];
        vlad_home(path, sizeof path);
        vlad_watch();
        take();
        check_cards();
        [board releaseGlobally];
        printf(failures ? "%d failed\n" : "all good\n", failures);
        return failures != 0;
    }
}
