// Images: whatever ImageIO reads (and SVG) to what it writes, upright, keeping
// its colour profile, on white where the format has no transparency.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <math.h>

#import "convert.h"

// Longer sides than this would take gigabytes to redraw.
enum { MOST_SIDE = 30000 };
static const double MOST_PIXELS = 200e6;

static NSDictionary *vlad_types(void) {
    return @{@"png": @"public.png", @"jpg": @"public.jpeg", @"heic": @"public.heic", @"tiff": @"public.tiff",
        @"gif": @"com.compuserve.gif", @"bmp": @"com.microsoft.bmp", @"icns": @"com.apple.icns", @"avif": @"public.avif",
        @"jp2": @"public.jpeg-2000", @"psd": @"com.adobe.photoshop-image", @"ico": @"com.microsoft.ico",
        @"tga": @"com.truevision.tga-image", @"exr": @"com.ilm.openexr-image"};
}

BOOL vlad_has_alpha(CGImageRef image) {
    CGImageAlphaInfo a = CGImageGetAlphaInfo(image);
    return a != kCGImageAlphaNone && a != kCGImageAlphaNoneSkipLast && a != kCGImageAlphaNoneSkipFirst;
}

// A canvas in the image's own colour space when a bitmap can have it, and in
// sRGB when it cannot (indexed, CMYK, grey with transparency).
static CGContextRef vlad_canvas(CGImageRef like, size_t w, size_t h, BOOL opaque, BOOL standard) CF_RETURNS_RETAINED {
    if (!w || !h || w > MOST_SIDE || h > MOST_SIDE || (double)w * h > MOST_PIXELS) return NULL;
    CGColorSpaceRef own = like ? CGImageGetColorSpace(like) : NULL;
    BOOL grey = !standard && own && CGColorSpaceGetModel(own) == kCGColorSpaceModelMonochrome
        && !vlad_has_alpha(like) && opaque;
    BOOL rgb = !standard && own && CGColorSpaceGetModel(own) == kCGColorSpaceModelRGB && CGColorSpaceSupportsOutput(own);
    CGColorSpaceRef space = grey || rgb ? CGColorSpaceRetain(own) : CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGBitmapInfo info = (CGBitmapInfo)(grey ? kCGImageAlphaNone : opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast);
    size_t bits = !standard && like && CGImageGetBitsPerComponent(like) > 8 ? 16 : 8;
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, bits, 0, space, info);
    // An HDR space takes no plain integers.
    if (!to) {
        CGColorSpaceRelease(space);
        space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        to = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)(opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast));
    }
    CGColorSpaceRelease(space);
    return to;
}

// The pixels as the orientation in the file says they are seen.
static void vlad_turn(CGContextRef to, int orientation, CGFloat w, CGFloat h) {
    switch (orientation) {
        case 2: CGContextTranslateCTM(to, w, 0); CGContextScaleCTM(to, -1, 1); break;
        case 3: CGContextTranslateCTM(to, w, h); CGContextRotateCTM(to, M_PI); break;
        case 4: CGContextTranslateCTM(to, 0, h); CGContextScaleCTM(to, 1, -1); break;
        case 5: CGContextTranslateCTM(to, w, h); CGContextScaleCTM(to, -1, 1); CGContextRotateCTM(to, M_PI_2); break;
        case 6: CGContextTranslateCTM(to, 0, h); CGContextRotateCTM(to, -M_PI_2); break;
        case 7: CGContextScaleCTM(to, -1, 1); CGContextRotateCTM(to, -M_PI_2); break;
        case 8: CGContextTranslateCTM(to, w, 0); CGContextRotateCTM(to, M_PI_2); break;
    }
}

// The image upright, and over white if "opaque". The same one when there is
// nothing to do, with all it carries.
CGImageRef vlad_upright(CGImageRef image, int orientation, BOOL opaque, BOOL standard) CF_RETURNS_RETAINED {
    if (orientation < 2 && !(opaque && vlad_has_alpha(image)) && !standard) return CGImageRetain(image);
    size_t iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    BOOL side = orientation >= 5 && orientation <= 8;
    size_t w = side ? ih : iw, h = side ? iw : ih;
    BOOL solid = opaque || !vlad_has_alpha(image);
    CGContextRef to = vlad_canvas(image, w, h, solid, standard);
    if (!to) return NULL;
    if (solid) {
        CGContextSetRGBFillColor(to, 1, 1, 1, 1);
        CGContextFillRect(to, CGRectMake(0, 0, w, h));
    }
    vlad_turn(to, orientation, w, h);
    CGContextDrawImage(to, CGRectMake(0, 0, iw, ih), image);
    CGImageRef done = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return done;
}

// Fitted whole in the middle of a square, transparent around.
static CGImageRef vlad_square(CGImageRef image, size_t side) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, side, side, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!to) return NULL;
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image), k = MIN(side / w, side / h);
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextDrawImage(to, CGRectMake(round((side - w * k) / 2), round((side - h * k) / 2), round(w * k), round(h * k)), image);
    CGImageRef done = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return done;
}

// A PNG whose picture data says it goes on past the end of the file.
static BOOL vlad_cut_png(NSString *path) {
    NSData *file = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    const uint8_t *b = file.bytes;
    if (file.length < 8 || memcmp(b, "\x89PNG", 4)) return NO;
    for (uint64_t at = 8; at + 8 <= file.length;) {
        uint64_t n = (uint64_t)b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3];
        if (!memcmp(b + at + 4, "IDAT", 4) && at + 8 + n > file.length) return YES;
        at += n + 12;
    }
    return NO;
}

// A TIFF of several pages that says they go on past the end of the file.
// ImageIO draws such a page blank and calls it complete, or counts fewer pages.
static BOOL vlad_cut_tiff(NSString *path) {
    NSData *file = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    const uint8_t *b = file.bytes;
    uint64_t length = file.length;
    if (length < 16 || (memcmp(b, "II", 2) && memcmp(b, "MM", 2))) return NO;
    BOOL motorola = b[0] == 'M';
    uint64_t (^number)(uint64_t, uint64_t) = ^(uint64_t at, uint64_t size) {
        uint64_t v = 0;
        for (uint64_t i = 0; i < size; i++) v = v << 8 | b[at + (motorola ? i : size - 1 - i)];
        return v;
    };
    uint64_t magic = number(2, 2);
    if (magic != 42 && magic != 43) return NO;
    // BigTIFF has longer numbers.
    BOOL big = magic == 43;
    uint64_t word = big ? 8 : 4, entry = big ? 20 : 12, head = big ? 8 : 2;
    uint64_t at = number(big ? 8 : 4, word);
    // The pages are a chain: one that goes round is broken too.
    for (int pages = 0; at; pages++) {
        if (pages == 100000 || at > length || length - at < head) return YES;
        uint64_t count = number(at, head);
        if (count > (length - at - head) / entry || length - at - head - count * entry < word) return pages > 0;
        uint64_t next = number(at + head + count * entry, word);
        // One page alone is left to ImageIO.
        BOOL several = pages > 0 || next;
        // Where the strips or tiles of the picture are, and how long each.
        uint64_t where[2] = {0}, size[2] = {0}, many[2] = {0};
        for (uint64_t i = 0; i < count; i++) {
            uint64_t e = at + head + i * entry, tag = number(e, 2), type = number(e + 2, 2);
            // Bytes to a value, by its type. What does not fit here is elsewhere.
            uint64_t each = type < 19 ? (uint64_t []){0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8, 4, 0, 0, 8, 8, 8}[type] : 0;
            if (!each) continue;
            uint64_t n = number(e + 4, word), values = e + 4 + word;
            if (n > length / each) return several;
            if (n * each > word) values = number(values, word);
            if (values > length || length - values < n * each) return several;
            int which = tag == 273 || tag == 324 ? 0 : tag == 279 || tag == 325 ? 1 : -1;
            if (which < 0 || (type != 3 && type != 4 && type != 16)) continue;
            where[which] = values, size[which] = each, many[which] = n;
        }
        for (uint64_t i = 0; i < MIN(many[0], many[1]); i++) {
            uint64_t from = number(where[0] + i * size[0], size[0]), n = number(where[1] + i * size[1], size[1]);
            if (from > length || n > length - from) return several;
        }
        at = next;
    }
    return NO;
}

// ImageIO makes an image of a cut PNG or HEIC, calls it complete and draws
// nothing: the file and the pixels are asked.
CGImageRef vlad_decoded(CGImageSourceRef from, size_t at, NSString *source) CF_RETURNS_RETAINED {
    NSString *format = vlad_format_of(source);
    if ([format isEqualToString:@"png"] && vlad_cut_png(source)) return NULL;
    CGImageRef image = CGImageSourceCreateImageAtIndex(from, at, NULL);
    if (!image || ![@[@"png", @"heic"] containsObject:format]
        || (double)CGImageGetWidth(image) * CGImageGetHeight(image) > MOST_PIXELS) return image;
    CFDataRef pixels = CGDataProviderCopyData(CGImageGetDataProvider(image));
    if (pixels) {
        CFRelease(pixels);
        return image;
    }
    CGImageRelease(image);
    return NULL;
}

// ---- SVG ----

static NSImage *vlad_drawing(NSString *path) {
    NSImage *image = [[NSImage alloc] initWithContentsOfFile:path];
    return image.isValid && image.size.width >= 1 && image.size.height >= 1 ? image : nil;
}

// Its own size; one that is tiny, as icons are, is drawn at 1024.
static CGSize vlad_drawing_pixels(NSImage *image) {
    CGSize s = image.size;
    CGFloat longest = MAX(s.width, s.height), k = longest < 512 ? 1024 / longest : MIN(1, 8192 / longest);
    return CGSizeMake(MAX(1, round(s.width * k)), MAX(1, round(s.height * k)));
}

static void vlad_draw(NSImage *image, CGContextRef to, CGRect where) {
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:to flipped:NO];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = context;
    [image drawInRect:where fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [NSGraphicsContext restoreGraphicsState];
}

static CGImageRef vlad_drawn(NSImage *image, BOOL opaque) CF_RETURNS_RETAINED {
    CGSize s = vlad_drawing_pixels(image);
    CGContextRef to = vlad_canvas(NULL, s.width, s.height, opaque, YES);
    if (!to) return NULL;
    if (opaque) {
        CGContextSetRGBFillColor(to, 1, 1, 1, 1);
        CGContextFillRect(to, CGRectMake(0, 0, s.width, s.height));
    }
    vlad_draw(image, to, CGRectMake(0, 0, s.width, s.height));
    CGImageRef done = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return done;
}

// ---- PDF ----

BOOL vlad_retina(CGImageSourceRef from, size_t *larger) {
    if (CGImageSourceGetCount(from) != 2) return NO;
    double seen[2][3];
    for (size_t i = 0; i < 2; i++) {
        NSDictionary *one = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, i, NULL));
        seen[i][0] = [one[(id)kCGImagePropertyPixelWidth] doubleValue];
        seen[i][1] = [one[(id)kCGImagePropertyPixelHeight] doubleValue];
        seen[i][2] = [one[(id)kCGImagePropertyDPIWidth] doubleValue];
    }
    size_t big = seen[1][0] > seen[0][0];
    if (larger) *larger = big;
    for (int n = 0; n < 3; n++) if (!seen[!big][n] || seen[big][n] != seen[!big][n] * 2) return NO;
    return YES;
}

NSString *vlad_each_picture(NSString *source, VladJob *job, BOOL standard, NSString *(^take)(CGImageRef image, double k)) {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:source], NULL);
    size_t count = from ? CGImageSourceGetCount(from) : 0;
    // The frames of a GIF are one picture moving; the pages of a TIFF are pages.
    if (count && ![vlad_format_of(source) isEqualToString:@"tiff"]) count = 1;
    NSString *why = count ? nil : vlad_both(@"Couldn't read the image", @"No se pudo leer la imagen");
    size_t first = 0;
    if (count == 2 && vlad_retina(from, &first)) count = first + 1;
    else first = 0;
    for (size_t i = first; i < count && !why && !job.cancelled; i++) {
        @autoreleasepool {
            NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, i, NULL));
            CGImageRef image = vlad_decoded(from, i, source);
            CGImageRef seen = image ? vlad_upright(image, [about[(id)kCGImagePropertyOrientation] intValue], NO, standard) : NULL;
            if (image) CGImageRelease(image);
            if (!seen) { why = vlad_both(@"The image is damaged", @"La imagen está dañada"); break; }
            double dpi = [about[(id)kCGImagePropertyDPIWidth] doubleValue];
            why = take(seen, dpi >= 36 && dpi <= 2400 ? 72 / dpi : 1);
            CGImageRelease(seen);
        }
    }
    if (from) CFRelease(from);
    return why;
}

// Adds every page of an image file to a PDF. A point for each pixel at 72 dpi.
static NSString *vlad_pages(VladJob *job, NSString *source, CGContextRef pdf) {
    void (^page)(CGRect, void (^)(CGRect)) = ^(CGRect box, void (^draw)(CGRect)) {
        CGPDFContextBeginPage(pdf, (__bridge CFDictionaryRef)@{(id)kCGPDFContextMediaBox: [NSData dataWithBytes:&box length:sizeof box]});
        draw(box);
        CGPDFContextEndPage(pdf);
    };
    if ([vlad_format_of(source) isEqualToString:@"svg"]) {
        NSImage *drawing = vlad_drawing(source);
        if (!drawing) return vlad_both(@"Couldn't read the SVG", @"No se pudo leer el SVG");
        page(CGRectMake(0, 0, drawing.size.width, drawing.size.height), ^(CGRect box) { vlad_draw(drawing, pdf, box); });
        return nil;
    }
    return vlad_each_picture(source, job, NO, ^NSString *(CGImageRef image, double k) {
        page(CGRectMake(0, 0, CGImageGetWidth(image) * k, CGImageGetHeight(image) * k), ^(CGRect box) { CGContextDrawImage(pdf, box, image); });
        return nil;
    });
}

// Wide slides, as PowerPoint makes them, with each picture whole in the middle.
NSString *vlad_pictures_slides(VladJob *job, NSArray<NSString *> *sources, NSString *out) {
    VladDeck *deck = [VladDeck to:out size:CGSizeMake(960, 540)];
    NSString *why = nil;
    for (NSUInteger i = 0; i < sources.count && !why && !job.cancelled; i++) {
        @autoreleasepool {
            NSString *source = sources[i], *name = source.lastPathComponent.stringByDeletingPathExtension;
            NSString *(^take)(CGImageRef, double) = ^NSString *(CGImageRef image, double k) {
                // Only a PNG keeps what is clear.
                BOOL png = vlad_has_alpha(image);
                NSData *data = vlad_encoded(@[(__bridge id)image], png ? @"public.png" : @"public.jpeg",
                    @{(id)kCGImageDestinationLossyCompressionQuality: @0.92});
                if (!data) return vlad_both(@"Couldn't save the image", @"No se pudo guardar la imagen");
                [deck add:data png:png size:CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image)) named:name];
                return nil;
            };
            if ([vlad_format_of(source) isEqualToString:@"svg"]) {
                NSImage *drawing = vlad_drawing(source);
                CGImageRef drawn = drawing ? vlad_drawn(drawing, NO) : NULL;
                why = drawn ? take(drawn, 1) : vlad_both(@"Couldn't read the SVG", @"No se pudo leer el SVG");
                if (drawn) CGImageRelease(drawn);
            } else if ([vlad_format_of(source) isEqualToString:@"tiff"] && vlad_cut_tiff(source)) {
                why = vlad_both(@"The image is damaged", @"La imagen está dañada");
            } else {
                why = vlad_each_picture(source, job, YES, take);
            }
            if (why && sources.count > 1) why = vlad_about(source.lastPathComponent, why);
            [job report:(i + 1.0) / sources.count];
        }
    }
    NSString *unsaved = [deck finish];
    return why ?: unsaved;
}

NSString *vlad_pictures_pdf(VladJob *job, NSArray<NSString *> *sources, NSString *out) {
    NSMutableData *made = [NSMutableData data];
    CGDataConsumerRef into = CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)made);
    CGContextRef pdf = into ? CGPDFContextCreate(into, NULL, NULL) : NULL;
    if (into) CGDataConsumerRelease(into);
    if (!pdf) return vlad_both(@"Couldn't create the PDF", @"No se pudo crear el PDF");
    NSString *why = nil;
    for (NSUInteger i = 0; i < sources.count && !why && !job.cancelled; i++) {
        @autoreleasepool {
            why = vlad_pages(job, sources[i], pdf);
            if (why && sources.count > 1) why = vlad_about(sources[i].lastPathComponent, why);
            [job report:(i + 1.0) / sources.count];
        }
    }
    CGPDFContextClose(pdf);
    CGContextRelease(pdf);
    return why || job.cancelled ? why : vlad_store(made, out);
}

// ---- one image to another ----

NSData *vlad_encoded(NSArray *images, NSString *type, NSDictionary *about) {
    NSMutableData *made = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)made,
        (__bridge CFStringRef)type, images.count, NULL);
    if (!to) return nil;
    for (id image in images) CGImageDestinationAddImage(to, (__bridge CGImageRef)image, (__bridge CFDictionaryRef)about);
    BOOL done = CGImageDestinationFinalize(to);
    CFRelease(to);
    return done ? made : nil;
}

// The page "page" of a picture, or the only one there is to take, as "format".
// "alone" when it is all there is to do, and says how far it is.
static NSString *vlad_image(VladJob *job, NSString *source, size_t page, BOOL alone, NSString *format, NSString *out) {
    NSString *type = vlad_types()[format];
    if (!type) return vlad_both(@"That format isn't available", @"Ese formato no está disponible");
    BOOL opaque = [format isEqualToString:@"jpg"] || [format isEqualToString:@"bmp"];
    NSDictionary *about = @{};
    CGImageRef seen = NULL;
    if ([vlad_format_of(source) isEqualToString:@"svg"]) {
        NSImage *drawing = vlad_drawing(source);
        if (!drawing) return vlad_both(@"Couldn't read the SVG", @"No se pudo leer el SVG");
        seen = vlad_drawn(drawing, opaque);
    } else {
        CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:source], NULL);
        if (!from || !CGImageSourceGetCount(from)) {
            if (from) CFRelease(from);
            return vlad_both(@"Couldn't read the image", @"No se pudo leer la imagen");
        }
        // The largest of an icon's sizes; the first frame or the page asked of the rest.
        size_t at = page;
        if ([@[@"icns", @"ico"] containsObject:vlad_format_of(source)]) {
            long widest = 0;
            for (size_t i = 0; i < CGImageSourceGetCount(from); i++) {
                NSDictionary *one = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, i, NULL));
                long w = [one[(id)kCGImagePropertyPixelWidth] longValue];
                if (w > widest) { widest = w; at = i; }
            }
        }
        size_t larger = 0;
        if ([vlad_format_of(source) isEqualToString:@"tiff"] && vlad_retina(from, &larger)) at = larger;
        about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, at, NULL)) ?: @{};
        CGImageRef image = vlad_decoded(from, at, source);
        BOOL whole = image && CGImageSourceGetStatusAtIndex(from, at) == kCGImageStatusComplete;
        CFRelease(from);
        if (!whole) {
            if (image) CGImageRelease(image);
            return vlad_both(@"The image is damaged", @"La imagen está dañada");
        }
        CGColorSpaceModel model = CGColorSpaceGetModel(CGImageGetColorSpace(image));
        // Only TIFF, JPEG and PSD take CMYK; an indexed image is spread out.
        BOOL standard = model == kCGColorSpaceModelIndexed
            || (model != kCGColorSpaceModelRGB && model != kCGColorSpaceModelMonochrome
                && ![@[@"tiff", @"jpg", @"psd"] containsObject:format]);
        seen = vlad_upright(image, [about[(id)kCGImagePropertyOrientation] intValue], opaque, standard);
        CGImageRelease(image);
    }
    if (!seen) return vlad_both(@"The image is too large or damaged", @"La imagen es demasiado grande o está dañada");
    if (job.cancelled) {
        CGImageRelease(seen);
        return vlad_both(@"Canceled", @"Cancelado");
    }
    if (alone) [job report:0.4];

    // What the file said of itself goes along, but it is upright now.
    NSMutableDictionary *keep = [about mutableCopy];
    keep[(id)kCGImagePropertyOrientation] = @1;
    if (keep[(id)kCGImagePropertyTIFFDictionary]) {
        NSMutableDictionary *tiff = [keep[(id)kCGImagePropertyTIFFDictionary] mutableCopy];
        tiff[(id)kCGImagePropertyTIFFOrientation] = @1;
        keep[(id)kCGImagePropertyTIFFDictionary] = tiff;
    }
    if ([@[@"jpg", @"heic", @"avif", @"jp2"] containsObject:format]) keep[(id)kCGImageDestinationLossyCompressionQuality] = @0.92;
    if ([format isEqualToString:@"tiff"]) {
        NSMutableDictionary *tiff = [keep[(id)kCGImagePropertyTIFFDictionary] mutableCopy] ?: [NSMutableDictionary dictionary];
        tiff[(id)kCGImagePropertyTIFFCompression] = @5;
        keep[(id)kCGImagePropertyTIFFDictionary] = tiff;
    }

    NSMutableArray *images = [NSMutableArray array];
    size_t longest = MAX(CGImageGetWidth(seen), CGImageGetHeight(seen));
    if ([format isEqualToString:@"icns"]) {
        keep = nil;
        for (size_t side = 16; side <= 1024; side *= 2) {
            CGImageRef one = vlad_square(seen, side);
            if (one) [images addObject:CFBridgingRelease(one)];
            if (side >= longest) break;
        }
    } else if ([format isEqualToString:@"ico"]) {
        keep = nil;
        size_t side = 16;
        for (NSNumber *n in @[@32, @48, @64, @128, @256]) if (side < longest) side = n.unsignedLongValue;
        CGImageRef one = vlad_square(seen, side);
        if (one) [images addObject:CFBridgingRelease(one)];
    } else {
        [images addObject:(__bridge id)seen];
    }
    NSData *made = images.count ? vlad_encoded(images, type, keep) : nil;
    CGImageRelease(seen);
    return made ? vlad_store(made, out) : vlad_both(@"Couldn't save the image", @"No se pudo guardar la imagen");
}

// How many images a picture comes to: a TIFF has pages, but an icon takes one.
static size_t vlad_page_count(NSString *source, NSString *format) {
    if (![vlad_format_of(source) isEqualToString:@"tiff"] || [@[@"icns", @"ico"] containsObject:format]) return 1;
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:source], NULL);
    size_t count = from && !vlad_retina(from, NULL) ? CGImageSourceGetCount(from) : 1;
    if (from) CFRelease(from);
    return MAX(count, 1);
}

NSString *vlad_picture(VladJob *job, NSString *source, NSString *format, NSString *out) {
    if ([format isEqualToString:@"pdf"]) return vlad_pictures_pdf(job, @[source], out);
    // Asked before counting: of a cut file fewer pages may be counted.
    if ([vlad_format_of(source) isEqualToString:@"tiff"] && ![@[@"icns", @"ico"] containsObject:format]
        && vlad_cut_tiff(source)) return vlad_both(@"The image is damaged", @"La imagen está dañada");
    size_t count = vlad_page_count(source, format);
    if (count == 1) return vlad_image(job, source, 0, YES, format, out);
    return vlad_each_page(job, source, format, out, count, ^NSString *(NSUInteger i, NSString *to) {
        NSString *why = vlad_image(job, source, i, NO, format, to);
        if (!why) return nil;
        return vlad_both([NSString stringWithFormat:@"Page %lu: %@", i + 1, vlad_in(why, NO)],
            [NSString stringWithFormat:@"Página %lu: %@", i + 1, vlad_in(why, YES)]);
    });
}
