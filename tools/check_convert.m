// Checks the converter without opening anything: see tools/check.sh. It makes
// its own files in a temporary folder, converts every pair that is offered and
// opens each result. Nothing is written outside VLAD_WORK.
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <PDFKit/PDFKit.h>
#import <objc/runtime.h>
#include <arpa/inet.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

#import "convert.h"
#import "vlad.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

uint64_t vlad_select(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m);
uint64_t vlad_offer(uint8_t *out, size_t cap);
uint64_t vlad_targets(uint64_t kind, const uint8_t *what, size_t n, uint8_t *out, size_t cap);
uint64_t vlad_convert(const uint8_t *format, size_t n);
uint64_t vlad_convert_result(uint64_t job, uint8_t *out, size_t cap);
uint64_t vlad_convert_record(uint64_t job, uint8_t *out, size_t cap);
uint64_t vlad_convert_quit(void);
uint64_t vlad_heard(uint64_t *out, size_t cap);
extern BOOL (*vlad_land_inside)(NSPoint, CGFloat);

static int failures, checks;
static NSString *work, *downloads;
static NSFileManager *disk;

static void expect(BOOL ok, NSString *what) {
    checks++;
    if (ok) printf("ok   %s\n", what.UTF8String);
    else { printf("FAIL %s\n", what.UTF8String); failures++; }
    fflush(stdout);
}

static NSString *folder(NSString *name) {
    NSString *path = [work stringByAppendingPathComponent:name];
    [disk createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    return path;
}

static void pump(BOOL (^until)(void), NSTimeInterval most) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:most];
    while (!until() && limit.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
}

static VladJob *convert(NSArray<NSString *> *sources, NSString *format, NSString *hint) {
    __block BOOL done = NO;
    VladJob *job = vlad_start(sources, format, hint, nil, ^(VladJob *j) { done = YES; });
    pump(^{ return done; }, 90);
    if (!done) { expect(NO, @"a job never ended"); [job cancel]; }
    return job;
}

// No hidden folder of a job is left behind anywhere.
static BOOL tidy(NSString *where) {
    for (NSString *name in [disk enumeratorAtPath:where]) {
        if ([name.lastPathComponent hasPrefix:@".vlad-convertir-"]) return NO;
    }
    return YES;
}

static NSData *bytes_of(NSString *path) { return [NSData dataWithContentsOfFile:path]; }
static NSString *text_of(NSString *path) { return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil]; }

static void put(NSString *path, NSString *text) { [text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil]; }

// ---- pictures ----

static CGImageRef a_picture(size_t w, size_t h, BOOL clear, CFStringRef space_name) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(space_name);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, space,
        (CGBitmapInfo)(clear ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast));
    CGColorSpaceRelease(space);
    // Red on the left half; the right half is left empty, or blue.
    CGContextSetRGBFillColor(to, 1, 0, 0, 1);
    CGContextFillRect(to, CGRectMake(0, 0, w / 2, h));
    if (!clear) {
        CGContextSetRGBFillColor(to, 0, 0, 1, 1);
        CGContextFillRect(to, CGRectMake(w / 2, 0, w - w / 2, h));
    }
    CGImageRef image = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return image;
}

static BOOL save_picture(NSString *path, NSString *type, NSArray *images, NSDictionary *about) {
    CGImageDestinationRef to = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path],
        (__bridge CFStringRef)type, images.count, NULL);
    if (!to) return NO;
    for (id image in images) CGImageDestinationAddImage(to, (__bridge CGImageRef)image, (__bridge CFDictionaryRef)about);
    BOOL done = CGImageDestinationFinalize(to);
    CFRelease(to);
    return done;
}

typedef struct { size_t w, h, count; int r, g, b, a; NSString *__unsafe_unretained space; } Seen;

// Size, and the colour a quarter from the right edge, in the middle.
static Seen look(NSString *path) {
    Seen s = {0};
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!from) return s;
    s.count = CGImageSourceGetCount(from);
    size_t largest = 0, widest = 0;
    for (size_t i = 0; i < s.count; i++) {
        CGImageRef one = CGImageSourceCreateImageAtIndex(from, i, NULL);
        if (one && CGImageGetWidth(one) > widest) { widest = CGImageGetWidth(one); largest = i; }
        if (one) CGImageRelease(one);
    }
    CGImageRef image = CGImageSourceCreateImageAtIndex(from, largest, NULL);
    CFRelease(from);
    if (!image) return s;
    s.w = CGImageGetWidth(image);
    s.h = CGImageGetHeight(image);
    static NSString *held;
    held = CFBridgingRelease(CGColorSpaceCopyName(CGImageGetColorSpace(image)));
    s.space = held;
    uint8_t pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextDrawImage(to, CGRectMake(-(CGFloat)(s.w * 3 / 4), -(CGFloat)(s.h / 2), s.w, s.h), image);
    CGContextRelease(to);
    CGImageRelease(image);
    s.r = pixel[0]; s.g = pixel[1]; s.b = pixel[2]; s.a = pixel[3];
    return s;
}

// ---- sound and film ----

static void put_wav(NSString *path, double seconds) {
    uint32_t rate = 44100, n = (uint32_t)(seconds * rate), size = n * 4, chunk = 16, total = size + 36, per_second = rate * 4;
    uint16_t pcm = 1, channels = 2, block = 4, bits = 16;
    NSMutableData *d = [NSMutableData data];
    [d appendBytes:"RIFF" length:4]; [d appendBytes:&total length:4]; [d appendBytes:"WAVEfmt " length:8];
    [d appendBytes:&chunk length:4]; [d appendBytes:&pcm length:2]; [d appendBytes:&channels length:2];
    [d appendBytes:&rate length:4]; [d appendBytes:&per_second length:4]; [d appendBytes:&block length:2];
    [d appendBytes:&bits length:2]; [d appendBytes:"data" length:4]; [d appendBytes:&size length:4];
    for (uint32_t i = 0; i < n; i++) {
        int16_t v = (int16_t)(8000 * sin(i * 2 * M_PI * 440 / rate));
        [d appendBytes:&v length:2];
        [d appendBytes:&v length:2];
    }
    [d writeToFile:path atomically:NO];
}

static void tool(NSString *path, NSArray<NSString *> *arguments) {
    NSTask *task = [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:path] arguments:arguments error:nil
        terminationHandler:nil];
    [task waitUntilExit];
}

// A second of film without sound, 64 by 48.
static void put_film(NSString *path) {
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:path] fileType:AVFileTypeQuickTimeMovie error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
        outputSettings:@{AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @64, AVVideoHeightKey: @48}];
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor
        assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input sourcePixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32ARGB), (id)kCVPixelBufferWidthKey: @64,
        (id)kCVPixelBufferHeightKey: @48}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int i = 0; i < 24; i++) {
        while (!input.isReadyForMoreMediaData) usleep(2000);
        CVPixelBufferRef frame = NULL;
        CVPixelBufferCreate(NULL, 64, 48, kCVPixelFormatType_32ARGB, NULL, &frame);
        CVPixelBufferLockBaseAddress(frame, 0);
        memset(CVPixelBufferGetBaseAddress(frame), i * 10, CVPixelBufferGetBytesPerRow(frame) * 48);
        CVPixelBufferUnlockBaseAddress(frame, 0);
        [adaptor appendPixelBuffer:frame withPresentationTime:CMTimeMake(i, 24)];
        CVPixelBufferRelease(frame);
    }
    [input markAsFinished];
    __block BOOL done = NO;
    [writer finishWritingWithCompletionHandler:^{ done = YES; }];
    pump(^{ return done; }, 20);
}

// The same film with a second of sound.
static void put_film_with_sound(NSString *film, NSString *sound, NSString *path) {
    AVMutableComposition *both = [AVMutableComposition composition];
    for (NSArray *one in @[@[film, AVMediaTypeVideo], @[sound, AVMediaTypeAudio]]) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:one[0]] options:nil];
        AVAssetTrack *track = [asset tracksWithMediaType:one[1]].firstObject;
        [[both addMutableTrackWithMediaType:one[1] preferredTrackID:kCMPersistentTrackID_Invalid]
            insertTimeRange:CMTimeRangeMake(kCMTimeZero, CMTimeMake(1, 1)) ofTrack:track atTime:kCMTimeZero error:nil];
    }
    AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:both presetName:AVAssetExportPresetHighestQuality];
    session.outputURL = [NSURL fileURLWithPath:path];
    session.outputFileType = AVFileTypeQuickTimeMovie;
    __block BOOL done = NO;
    [session exportAsynchronouslyWithCompletionHandler:^{ done = YES; }];
    pump(^{ return done; }, 30);
}

static double seconds_of(NSString *path, AVMediaType type) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    return [asset tracksWithMediaType:type].count ? CMTimeGetSeconds(asset.duration) : -1;
}

// ---- the text every document carries ----

static NSString *const SAID = @"Canción del ñandú: ¿qué tal, Ángela? 🎉";
static NSString *const TILDES = @"Canción del ñandú: ¿qué tal, Ángela?";

static NSAttributedString *a_document(void) {
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:@"Título grande\n"
        attributes:@{NSFontAttributeName: [NSFont fontWithName:@"Helvetica-Bold" size:24]}];
    NSDictionary *plain = @{NSFontAttributeName: [NSFont fontWithName:@"Helvetica" size:12]};
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:[SAID stringByAppendingString:@"\n"] attributes:plain]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"negrita" attributes:
        @{NSFontAttributeName: [NSFont fontWithName:@"Helvetica-Bold" size:12]}]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:@" y un " attributes:plain]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"enlace" attributes:
        @{NSFontAttributeName: [NSFont fontWithName:@"Helvetica" size:12], NSLinkAttributeName: [NSURL URLWithString:@"https://ejemplo.cl/"]}]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:@".\n" attributes:plain]];
    return s;
}

static void put_document(NSString *path, NSAttributedStringDocumentType type) {
    NSAttributedString *s = a_document();
    NSData *data = [s dataFromRange:NSMakeRange(0, s.length) documentAttributes:@{NSDocumentTypeDocumentAttribute: type} error:nil];
    [data writeToFile:path atomically:NO];
}

// What a result says, read back the way the system reads it.
static NSString *words_of(NSString *path) {
    NSString *e = path.pathExtension;
    if ([e isEqualToString:@"pdf"]) return [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]].string;
    if ([@[@"txt", @"md", @"csv", @"tsv", @"json"] containsObject:e]) return text_of(path);
    return [[NSAttributedString alloc] initWithURL:[NSURL fileURLWithPath:path] options:@{} documentAttributes:nil error:nil].string;
}

// Composed and decomposed accents count as the same.
static BOOL says(NSString *all, NSString *words) {
    return all && [all.precomposedStringWithCanonicalMapping rangeOfString:words].location != NSNotFound;
}

static NSString *flat(NSString *s) {
    NSArray *parts = [s componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return [[parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
}

// ---- samples ----

static NSString *const WEBP = @"UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA";

static NSMutableArray<NSString *> *make_samples(void) {
    NSMutableArray *all = [NSMutableArray array];
    NSString *(^at)(NSString *) = ^(NSString *name) {
        NSString *path = [folder([@"de-" stringByAppendingString:name.pathExtension]) stringByAppendingPathComponent:name];
        [all addObject:path];
        return path;
    };
    // Pictures: 40 by 30, red on the left and clear on the right.
    CGImageRef clear = a_picture(40, 30, YES, kCGColorSpaceSRGB), solid = a_picture(40, 30, NO, kCGColorSpaceSRGB);
    NSArray *kinds = @[
        @[@"foto.png", @"public.png"], @[@"foto.tiff", @"public.tiff"], @[@"foto.gif", @"com.compuserve.gif"],
        @[@"foto.heic", @"public.heic"], @[@"foto.avif", @"public.avif"], @[@"foto.psd", @"com.adobe.photoshop-image"],
        @[@"foto.tga", @"com.truevision.tga-image"], @[@"foto.jp2", @"public.jpeg-2000"], @[@"foto.exr", @"com.ilm.openexr-image"],
    ];
    for (NSArray *k in kinds) save_picture(at(k[0]), k[1], @[(__bridge id)clear], @{});
    save_picture(at(@"foto.bmp"), @"com.microsoft.bmp", @[(__bridge id)solid], @{});
    // On its side: 40 by 30 stored, 30 by 40 seen.
    save_picture(at(@"girada.jpg"), @"public.jpeg", @[(__bridge id)solid], @{(id)kCGImagePropertyOrientation: @6});
    CGImageRef square = a_picture(64, 64, YES, kCGColorSpaceSRGB), small = a_picture(32, 32, YES, kCGColorSpaceSRGB);
    save_picture(at(@"icono.icns"), @"com.apple.icns", @[(__bridge id)small], nil);
    save_picture(at(@"icono.ico"), @"com.microsoft.ico", @[(__bridge id)square], nil);
    [[[NSData alloc] initWithBase64EncodedString:WEBP options:0] writeToFile:at(@"punto.webp") atomically:NO];
    put(at(@"dibujo.svg"), @"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"600\" height=\"400\"><rect width=\"300\" height=\"400\" fill=\"#ff0000\"/></svg>");
    CGImageRelease(clear); CGImageRelease(solid); CGImageRelease(square); CGImageRelease(small);

    // Documents.
    put(at(@"nota.txt"), [NSString stringWithFormat:@"Título grande\n%@\nnegrita y un enlace.\n", SAID]);
    put(at(@"nota.md"), [NSString stringWithFormat:
        @"# Título grande\n\n%@\n\n**negrita** y un [enlace](https://ejemplo.cl/).\n\n## Lista\n\n- uno\n- dos\n    1. tres\n\n"
        "| Año | Total |\n|---|---|\n| 2026 | 12 |\n| | 13 |\n\n```sh\nls -la\n```\n", SAID]);
    put_document(at(@"carta.rtf"), NSRTFTextDocumentType);
    NSAttributedString *s = a_document();
    NSString *rtfd = at(@"carta.rtfd");
    NSMutableAttributedString *pictured = [s mutableCopy];
    NSFileWrapper *image = [[NSFileWrapper alloc] initRegularFileWithContents:bytes_of([work stringByAppendingPathComponent:@"de-png/foto.png"])];
    image.preferredFilename = @"foto.png";
    [pictured appendAttributedString:[NSAttributedString attributedStringWithAttachment:[[NSTextAttachment alloc] initWithFileWrapper:image]]];
    [[pictured fileWrapperFromRange:NSMakeRange(0, pictured.length) documentAttributes:@{NSDocumentTypeDocumentAttribute: NSRTFDTextDocumentType} error:nil]
        writeToURL:[NSURL fileURLWithPath:rtfd] options:0 originalContentsURL:nil error:nil];
    put_document(at(@"carta.doc"), NSDocFormatTextDocumentType);
    put_document(at(@"carta.docx"), NSOfficeOpenXMLTextDocumentType);
    put_document(at(@"carta.odt"), NSOpenDocumentTextDocumentType);
    put_document(at(@"carta.webarchive"), NSWebArchiveTextDocumentType);
    // No charset said: the accents must survive all the same.
    put(at(@"pagina.html"), [NSString stringWithFormat:
        @"<html><body><h1>Título grande</h1><p>%@</p><p><b>negrita</b> y un <a href=\"https://ejemplo.cl/\">enlace</a>.</p></body></html>", SAID]);
    put([folder(@"de-py") stringByAppendingPathComponent:@"guion.py"], @"# Título grande\nprint('Canción del ñandú: ¿qué tal, Ángela? 🎉')\n# negrita enlace\n");
    [all addObject:[work stringByAppendingPathComponent:@"de-py/guion.py"]];

    // Data.
    put(at(@"datos.csv"), @"nombre,nota,código\n\"Pérez, Ángela\",\"dijo \"\"sí\"\"\nde nuevo\",007\nÑandú,🎉,\n");
    put(at(@"datos.tsv"), @"nombre\tnota\tcódigo\nPérez, Ángela\tsí\t007\nÑandú\t🎉\t\n");
    put(at(@"datos.json"), @"[{\"nombre\":\"Pérez, Ángela\",\"nota\":\"sí\",\"código\":12345678901234567890},"
        "{\"nombre\":\"Ñandú\",\"extra\":{\"z\":1,\"a\":[true,null]},\"nota\":\"🎉\"}]");

    // Sound, then films.
    NSString *wav = at(@"tono.wav");
    put_wav(wav, 1.0);
    for (NSArray *k in @[@[@"tono.m4a", @"m4af", @"aac"], @[@"tono.aiff", @"AIFF", @"BEI16"], @[@"tono.caf", @"caff", @"LEI16"],
            @[@"tono.aac", @"adts", @"aac"], @[@"tono.flac", @"flac", @"flac"]]) {
        tool(@"/usr/bin/afconvert", @[@"-f", k[1], @"-d", k[2], wav, at(k[0])]);
    }
    NSString *ffmpeg = vlad_tool(@"ffmpeg");
    if (ffmpeg) tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-i", wav, at(@"tono.mp3")]);
    NSString *silent = [folder(@"film") stringByAppendingPathComponent:@"mudo.mov"];
    put_film(silent);
    NSString *film = at(@"clip.mov");
    put_film_with_sound(silent, wav, film);
    for (NSArray *k in @[@[@"clip.mp4", AVFileTypeMPEG4], @[@"clip.m4v", AVFileTypeAppleM4V]]) {
        AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:
            [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:film] options:nil] presetName:AVAssetExportPresetPassthrough];
        session.outputURL = [NSURL fileURLWithPath:at(k[0])];
        session.outputFileType = k[1];
        __block BOOL done = NO;
        [session exportAsynchronouslyWithCompletionHandler:^{ done = YES; }];
        pump(^{ return done; }, 30);
    }
    if (ffmpeg) {
        tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-i", film, at(@"ajeno.mkv")]);
        tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-i", wav, at(@"ajeno.ogg")]);
    }

    // PDF: two pages with words, made by the converter from a long text, below.
    return all;
}

// ---- what every pair must give ----

static BOOL sound(NSString *path);
static NSString *piece(NSString *path, NSString *name);

static BOOL holds(NSString *source, NSString *format, NSString *out, NSString **said) {
    VladKind kind = vlad_kind(source);
    BOOL directory = NO;
    if (![disk fileExistsAtPath:out isDirectory:&directory]) { *said = @"no result"; return NO; }
    BOOL drawn = kind == VladPicture || kind == VladDrawing || kind == VladRawPhoto;
    if (drawn) {
        NSString *own = vlad_format_of(source);
        size_t w = 40, h = 30;
        if ([source.lastPathComponent isEqualToString:@"girada.jpg"]) { w = 30; h = 40; }
        if ([own isEqualToString:@"svg"]) { w = 600; h = 400; }
        if ([own isEqualToString:@"webp"]) { w = 1; h = 1; }
        if ([own isEqualToString:@"icns"]) { w = h = 32; }
        if ([own isEqualToString:@"ico"]) { w = h = 64; }
        if ([format isEqualToString:@"pptx1"]) {
            *said = @"una lámina";
            return sound(out) && piece(out, @"ppt/slides/slide1.xml") && !piece(out, @"ppt/slides/slide2.xml");
        }
        if ([format isEqualToString:@"pdf"]) {
            PDFDocument *pdf = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:out]];
            CGRect box = [[pdf pageAtIndex:0] boundsForBox:kPDFDisplayBoxMediaBox];
            *said = [NSString stringWithFormat:@"%.0f×%.0f pt", box.size.width, box.size.height];
            return pdf.pageCount == 1 && box.size.width > 0 && fabs(box.size.width / box.size.height - (double)w / h) < 0.02;
        }
        Seen s = look(out);
        *said = [NSString stringWithFormat:@"%zu×%zu", s.w, s.h];
        if ([format isEqualToString:@"icns"] || [format isEqualToString:@"ico"]) {
            return s.w == s.h && s.w >= MIN(MAX(w, h), 16u);
        }
        BOOL right = s.w == w && s.h == h;
        // Clear turns white where there is no transparency to be had.
        BOOL clearness = [@[@"png", @"tiff", @"gif", @"heic", @"avif", @"psd", @"tga", @"jp2", @"exr", @"svg"] containsObject:own];
        if (([format isEqualToString:@"jpg"] || [format isEqualToString:@"bmp"]) && clearness) {
            *said = [*said stringByAppendingFormat:@", fondo %d,%d,%d", s.r, s.g, s.b];
            right = right && s.r > 235 && s.g > 235 && s.b > 235;
        }
        // And stays clear where it can.
        if (([format isEqualToString:@"png"] || [format isEqualToString:@"tiff"]) && [@[@"tiff", @"gif", @"psd", @"svg"] containsObject:own]) {
            right = right && s.a < 20;
        }
        return right;
    }
    if (kind == VladPDF) {
        if ([format isEqualToString:@"png"] || [format isEqualToString:@"jpg"]) {
            NSArray *pages = [disk contentsOfDirectoryAtPath:out error:nil];
            Seen s = look([out stringByAppendingPathComponent:[pages sortedArrayUsingSelector:@selector(compare:)].firstObject]);
            *said = [NSString stringWithFormat:@"%lu páginas de %zu×%zu", pages.count, s.w, s.h];
            CGSize paper = vlad_paper(NSLocale.currentLocale.countryCode);
            return directory && pages.count == 2 && fabs(s.w - paper.width * 2) <= 1 && fabs(s.h - paper.height * 2) <= 1;
        }
        if ([format isEqualToString:@"pptx"]) {
            *said = @"dos láminas";
            return sound(out) && piece(out, @"ppt/slides/slide2.xml") && !piece(out, @"ppt/slides/slide3.xml");
        }
        NSString *all = words_of(out);
        *said = @"texto";
        return says(flat(all), TILDES) && says(flat(all), @"Renglón número 90");
    }
    if (kind == VladCSV || kind == VladTSV || kind == VladJSON) {
        BOOL book = [format isEqualToString:@"xlsx"];
        if (book && !sound(out)) { *said = @"no es un libro sano"; return NO; }
        NSString *all = book ? piece(out, @"xl/worksheets/sheet1.xml") : text_of(out);
        *said = [NSString stringWithFormat:@"%lu bytes", all.length];
        BOOL right = says(all, @"Pérez, Ángela") && says(all, @"Ñandú") && says(all, @"🎉") && says(all, @"código");
        if ([format isEqualToString:@"json"]) {
            NSArray *back = [NSJSONSerialization JSONObjectWithData:bytes_of(out) options:0 error:nil];
            right = right && back.count == 2 && [back[0][@"nombre"] isEqualToString:@"Pérez, Ángela"]
                && (kind != VladCSV || [back[0][@"código"] isEqualToString:@"007"]);
        }
        if ([format isEqualToString:@"html"]) right = right && says(all, @"<table>") && says(all, @"<th>código</th>");
        if (kind == VladCSV && ![format isEqualToString:@"json"]) right = right && says(all, @"007") && says(all, @"de nuevo");
        if (kind == VladJSON && ![format isEqualToString:@"json"]) right = right && says(all, @"12345678901234567890") && says(all, @"extra");
        if (kind == VladJSON && [format isEqualToString:@"csv"]) right = right && says(all, @"\"{\"\"z\"\":1,\"\"a\"\":[true,null]}\"");
        return right;
    }
    if (kind == VladAudio || kind == VladOtherAudio) {
        double t = seconds_of(out, AVMediaTypeAudio);
        *said = [NSString stringWithFormat:@"%.2f s", t];
        if ([@[@"flac", @"mp3", @"opus"] containsObject:format]) {
            if (t < 0) { *said = [NSString stringWithFormat:@"%llu bytes", [disk attributesOfItemAtPath:out error:nil].fileSize];
                return [disk attributesOfItemAtPath:out error:nil].fileSize > 4000; }
        }
        return t > 0.9 && t < 1.2;
    }
    if (kind == VladVideo || kind == VladOtherVideo) {
        if ([@[@"m4a", @"wav", @"aiff", @"caf", @"mp3"] containsObject:format]) {
            double t = seconds_of(out, AVMediaTypeAudio);
            *said = [NSString stringWithFormat:@"audio %.2f s", t];
            return t > 0.9 && t < 1.2 && seconds_of(out, AVMediaTypeVideo) < 0;
        }
        if ([format isEqualToString:@"gif"]) {
            Seen s = look(out);
            *said = [NSString stringWithFormat:@"%zu cuadros de %zu×%zu", s.count, s.w, s.h];
            return s.count > 5 && s.w == 64 && s.h == 48;
        }
        if ([format isEqualToString:@"webm"]) {
            *said = [NSString stringWithFormat:@"%llu bytes", [disk attributesOfItemAtPath:out error:nil].fileSize];
            NSData *head = bytes_of(out);
            return head.length > 500 && !memcmp(head.bytes, "\x1a\x45\xdf\xa3", 4);
        }
        double t = seconds_of(out, AVMediaTypeVideo);
        AVAssetTrack *track = [[AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:out] options:nil] tracksWithMediaType:AVMediaTypeVideo].firstObject;
        *said = [NSString stringWithFormat:@"%.0f×%.0f, %.2f s", track.naturalSize.width, track.naturalSize.height, t];
        return t > 0.9 && t < 1.2 && track.naturalSize.width == 64 && seconds_of(out, AVMediaTypeAudio) > 0.9;
    }
    // Documents.
    if ([format isEqualToString:@"epub"]) { *said = @"epub"; return bytes_of(out).length > 0; }
    NSString *all = words_of(out);
    if ([format isEqualToString:@"rtfd"] && !directory) { *said = @"no es paquete"; return NO; }
    if ([format isEqualToString:@"webarchive"]) {
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:bytes_of(out) options:0 format:NULL error:nil];
        all = [[NSString alloc] initWithData:plist[@"WebMainResource"][@"WebResourceData"] ?: NSData.data encoding:NSUTF8StringEncoding];
    }
    if ([format isEqualToString:@"html"]) all = text_of(out);
    BOOL right = says(flat(all), TILDES);
    // PDF draws emoji as pictures; whether their code comes back is up to the font.
    BOOL emoji = says(all, @"🎉");
    *said = [NSString stringWithFormat:@"tildes%@", emoji ? @" y emoji" : @""];
    return right && (emoji || [format isEqualToString:@"pdf"]);
}

// What a piece of an Office file says, as another program unpacks it.
static NSString *piece(NSString *path, NSString *name) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/unzip"];
    task.arguments = @[@"-p", path, name];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil]) return nil;
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return task.terminationStatus ? nil : [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

// Whether another program finds it whole, and every XML in it well written.
static BOOL sound(NSString *path) {
    NSTask *task = [NSTask launchedTaskWithLaunchPath:@"/usr/bin/unzip" arguments:@[@"-tqq", path]];
    [task waitUntilExit];
    if (task.terminationStatus) return NO;
    for (NSString *name in @[@"\\[Content_Types\\].xml", @"_rels/.rels", @"xl/workbook.xml", @"xl/styles.xml", @"xl/worksheets/sheet1.xml",
            @"ppt/presentation.xml", @"ppt/theme/theme1.xml", @"ppt/slideMasters/slideMaster1.xml", @"ppt/slideLayouts/slideLayout1.xml",
            @"ppt/slides/slide1.xml", @"ppt/_rels/presentation.xml.rels", @"ppt/slides/_rels/slide1.xml.rels"]) {
        if ([name hasPrefix:[path.pathExtension isEqualToString:@"xlsx"] ? @"ppt" : @"xl"]) continue;
        NSString *said = piece(path, name);
        if (!said || ![[NSXMLDocument alloc] initWithXMLString:said options:0 error:nil]) return NO;
    }
    return YES;
}

static NSUInteger times(NSString *all, NSString *words) { return [all componentsSeparatedByString:words].count - 1; }

static void every_pair(NSArray<NSString *> *samples) {
    printf("\nPAIRS\n");
    for (NSString *source in samples) {
        @autoreleasepool {
            if (![disk fileExistsAtPath:source]) { expect(NO, [@"sample was not made: " stringByAppendingString:source.lastPathComponent]); continue; }
            NSData *before = bytes_of(source);
            NSArray<VladOffer *> *offers = vlad_offers(@[source], vlad_tools());
            if (!offers.count) expect(NO, [@"nothing offered for " stringByAppendingString:source.lastPathComponent]);
            for (VladOffer *o in offers) {
                VladJob *job = convert(@[source], o.format, nil);
                NSString *out = job.outputs.firstObject, *said = job.failures.firstObject ?: @"";
                // A film this short may come out larger, and then it says so.
                if ([o.format isEqualToString:@"mp4+light"] && !out && says(said, @"Ya es liviano")) {
                    expect(YES, [NSString stringWithFormat:@"%-18s → %-10s %@", source.lastPathComponent.UTF8String, o.format.UTF8String, said]);
                    continue;
                }
                BOOL ok = job.status == VLAD_DONE_ALL && out && !job.moved
                    && [out.stringByDeletingLastPathComponent isEqualToString:source.stringByDeletingLastPathComponent]
                    && holds(source, o.format, out, &said);
                expect(ok, [NSString stringWithFormat:@"%-18s → %-10s %@%@", source.lastPathComponent.UTF8String, o.format.UTF8String,
                    said, o.note.length ? [NSString stringWithFormat:@"  «%@»", o.note] : @""]);
            }
            if (before && ![before isEqualToData:bytes_of(source)]) expect(NO, [@"the original changed: " stringByAppendingString:source.lastPathComponent]);
        }
    }
    expect(tidy(work), @"no half-made folders are left");
}

// ---- the rest ----

static void check_pdfs(NSMutableString *long_text) {
    printf("\nPDF\n");
    NSString *home = folder(@"pdf");
    NSString *text = [home stringByAppendingPathComponent:@"largo.txt"];
    put(text, long_text);
    VladJob *job = convert(@[text], @"pdf", nil);
    NSString *made = job.outputs.firstObject;
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:made]];
    CGRect box = [[pdf pageAtIndex:0] boundsForBox:kPDFDisplayBoxMediaBox];
    CGSize paper = vlad_paper(NSLocale.currentLocale.countryCode);
    expect(pdf.pageCount == 2 && fabs(box.size.width - paper.width) < 1 && fabs(box.size.height - paper.height) < 1,
        [NSString stringWithFormat:@"a long text is %lu pages of %.0f×%.0f (%@)", pdf.pageCount, box.size.width, box.size.height,
            NSLocale.currentLocale.countryCode]);
    PDFSelection *first = [pdf findString:@"Renglón número 1" withOptions:0].firstObject;
    CGRect at = [first boundsForPage:first.pages.firstObject];
    expect(at.origin.x > 60 && at.origin.x < 80 && NSMaxY(at) < paper.height - 60, @"inside its margins");
    expect(vlad_paper(@"CL").width == 612 && vlad_paper(@"US").height == 792 && vlad_paper(@"ES").width < 600, @"letter or A4 by region");
    expect(says(pdf.string, @"Renglón número 90") && says(pdf.string, TILDES), @"all of it is there, accents too");
    NSString *linked = [home stringByAppendingPathComponent:@"enlace.md"];
    put(linked, @"# Hola\n\nUn [enlace](https://ejemplo.cl/) aquí.\n");
    VladJob *link = convert(@[linked], @"pdf", nil);
    PDFDocument *with = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:link.outputs.firstObject]];
    BOOL found = NO;
    for (PDFAnnotation *a in [with pageAtIndex:0].annotations) found = found || [a.URL.absoluteString isEqualToString:@"https://ejemplo.cl/"];
    expect(found, @"a link stays a link in the PDF");

    // The samples of PDF input are made from that one.
    NSString *source = [folder(@"de-pdf") stringByAppendingPathComponent:@"informe.pdf"];
    [disk copyItemAtPath:made toPath:source error:nil];
    every_pair(@[source]);

    // No words, a password and a turned page.
    NSString *scanned = [home stringByAppendingPathComponent:@"escaneado.pdf"];
    CGContextRef to = CGPDFContextCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:scanned], NULL, NULL);
    CGImageRef image = a_picture(40, 30, NO, kCGColorSpaceSRGB);
    CGRect page = CGRectMake(0, 0, 200, 100);
    CGPDFContextBeginPage(to, (__bridge CFDictionaryRef)@{(id)kCGPDFContextMediaBox: [NSData dataWithBytes:&page length:sizeof page]});
    CGContextDrawImage(to, CGRectMake(0, 0, 40, 30), image);
    CGPDFContextEndPage(to);
    CGPDFContextClose(to);
    CGContextRelease(to);
    CGImageRelease(image);
    VladJob *none = convert(@[scanned], @"txt", nil);
    expect(none.status == VLAD_DONE_NONE && says(none.failures.firstObject, @"no tiene texto") && !none.outputs.count,
        [@"a scanned PDF says so: " stringByAppendingString:none.failures.firstObject ?: @""]);
    NSString *turned = [home stringByAppendingPathComponent:@"girado.pdf"];
    PDFDocument *spin = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:scanned]];
    [spin pageAtIndex:0].rotation = 90;
    [spin writeToFile:turned];
    VladJob *one = convert(@[turned], @"png", nil);
    Seen s = look(one.outputs.firstObject);
    expect(s.w == 200 && s.h == 400, [NSString stringWithFormat:@"a turned page comes out turned: %zu×%zu, a single file", s.w, s.h]);
    NSString *locked = [home stringByAppendingPathComponent:@"secreto.pdf"];
    [spin writeToFile:locked withOptions:@{PDFDocumentUserPasswordOption: @"x", PDFDocumentOwnerPasswordOption: @"y"}];
    VladJob *closed = convert(@[locked], @"txt", nil);
    expect(says(closed.failures.firstObject, @"contraseña"), @"a PDF with a password says so");

    // Several pictures into one PDF, and each to its own.
    NSString *several = folder(@"varias");
    NSMutableArray *three = [NSMutableArray array];
    for (NSString *name in @[@"de-png/foto.png", @"de-jpg/girada.jpg", @"de-svg/dibujo.svg"]) {
        NSString *to_path = [several stringByAppendingPathComponent:name.lastPathComponent];
        [disk copyItemAtPath:[work stringByAppendingPathComponent:name] toPath:to_path error:nil];
        [three addObject:to_path];
    }
    NSArray *ids = [vlad_offers(three, 0) valueForKey:@"format"];
    expect([ids containsObject:@"pdf1"] && [ids containsObject:@"pdf"] && [ids containsObject:@"png"] && [ids containsObject:@"jpg"],
        @"three pictures are offered one PDF, and the formats of all");
    VladJob *bound = convert(three, @"pdf1", nil);
    PDFDocument *book = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:bound.outputs.firstObject]];
    expect(bound.status == VLAD_DONE_ALL && book.pageCount == 3
        && [bound.outputs.firstObject.lastPathComponent isEqualToString:@"foto y 2 más.pdf"], @"three pictures in one PDF of three pages");
    VladJob *each = convert(three, @"png", nil);
    expect(each.status == VLAD_DONE_ALL && each.outputs.count == 2, @"to PNG, the one that is already PNG is left alone");
    put([several stringByAppendingPathComponent:@"rota.png"], @"no soy una imagen");
    VladJob *part = convert([three arrayByAddingObject:[several stringByAppendingPathComponent:@"rota.png"]], @"jpg", nil);
    expect(part.status == VLAD_DONE_SOME && part.outputs.count == 2 && part.failures.count == 1
        && says(part.failures.firstObject, @"rota.png"), [NSString stringWithFormat:@"one broken of four: %lu done, «%@»",
            part.outputs.count, part.failures.firstObject ?: @""]);
}

// Three pages of their own size: red, then one stored on its side, then another.
static void save_scan(NSString *path, int compression) {
    CGImageDestinationRef to = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path],
        CFSTR("public.tiff"), 3, NULL);
    size_t sizes[3][2] = {{40, 30}, {40, 30}, {60, 20}};
    for (int i = 0; i < 3; i++) {
        CGImageRef page = a_picture(sizes[i][0], sizes[i][1], NO, kCGColorSpaceSRGB);
        CGImageDestinationAddImage(to, page, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyOrientation: @(i == 1 ? 6 : 1),
            (id)kCGImagePropertyTIFFDictionary: @{(id)kCGImagePropertyTIFFCompression: @(compression)}});
        CGImageRelease(page);
    }
    CGImageDestinationFinalize(to);
    CFRelease(to);
}

// ---- Office ----

// An Office file as another program would pack it.
static NSString *pack(NSString *path, NSDictionary<NSString *, NSString *> *pieces) {
    NSString *box = [work stringByAppendingPathComponent:[@"caja-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    for (NSString *name in pieces) {
        NSString *to = [box stringByAppendingPathComponent:name];
        [disk createDirectoryAtPath:to.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        put(to, pieces[name]);
    }
    [disk removeItemAtPath:path error:nil];
    tool(@"/usr/bin/ditto", @[@"-c", @"-k", @"--norsrc", box, path]);
    [disk removeItemAtPath:box error:nil];
    return path;
}

#define LINK(id, type, target) @"<Relationship Id=\"" id @"\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/" type @"\" Target=\"" target @"\"/>"
#define LINKS(all) @"<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" all @"</Relationships>"
#define NAMES @"xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\""

static NSString *a_book(NSString *path, BOOL several) {
    NSString *sheet = @"<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>"
        "<row r=\"1\"><c r=\"A1\" t=\"s\"><v>0</v></c><c r=\"B1\" t=\"s\"><v>1</v></c><c r=\"C1\" t=\"inlineStr\"><is><t>pagado</t></is></c><c r=\"E1\" t=\"str\"><f>1</f><v>total</v></c></row>"
        "<row r=\"2\"><c r=\"A2\" s=\"1\"><v>46379</v></c><c r=\"B2\"><v>0.10000000000000001</v></c><c r=\"C2\" t=\"b\"><v>1</v></c><c r=\"E2\" s=\"2\"><v>46379.5</v></c></row>"
        "<row r=\"3\"/><row r=\"9\"><c r=\"B9\" s=\"3\"><v>1.0625</v></c><c r=\"E9\" s=\"4\"><v>1234.5</v></c></row></sheetData></worksheet>";
    return pack(path, @{
        @"[Content_Types].xml": @"<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>",
        @"_rels/.rels": LINKS(LINK(@"a", @"officeDocument", @"/xl/workbook.xml")),
        @"xl/workbook.xml": [NSString stringWithFormat:@"<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" " NAMES @"><sheets>"
            "<sheet name=\"Año/1\" sheetId=\"1\" r:id=\"r1\"/>%@</sheets></workbook>", several ? @"<sheet name=\"Vacía\" sheetId=\"2\" r:id=\"r2\"/><sheet name=\"Otra\" sheetId=\"3\" r:id=\"r3\"/>" : @""],
        @"xl/_rels/workbook.xml.rels": LINKS(LINK(@"r1", @"worksheet", @"worksheets/uno.xml") LINK(@"r2", @"worksheet", @"worksheets/dos.xml")
            LINK(@"r3", @"worksheet", @"worksheets/uno.xml") LINK(@"s", @"sharedStrings", @"sharedStrings.xml") LINK(@"t", @"styles", @"styles.xml")),
        @"xl/worksheets/uno.xml": sheet,
        @"xl/worksheets/dos.xml": @"<worksheet><sheetData/></worksheet>",
        @"xl/sharedStrings.xml": @"<sst><si><t>día</t></si><si><r><t>Pérez, </t></r><r><t>Ángela</t></r><rPh><t>no</t></rPh></si></sst>",
        @"xl/styles.xml": @"<styleSheet><numFmts><numFmt numFmtId=\"170\" formatCode=\"[$-340A]dd\\-mm\\-yyyy hh:mm;@\"/><numFmt numFmtId=\"171\" formatCode=\"[h]:mm\"/>"
            "<numFmt numFmtId=\"172\" formatCode=\"&quot;días&quot; #,##0.00\"/></numFmts><cellStyleXfs><xf numFmtId=\"9\"/></cellStyleXfs>"
            "<cellXfs><xf numFmtId=\"0\"/><xf numFmtId=\"14\"/><xf numFmtId=\"170\"/><xf numFmtId=\"171\"/><xf numFmtId=\"172\"/></cellXfs></styleSheet>",
    });
}

static NSString *a_deck(NSString *path, NSString *second) {
    NSString *(^slide)(NSString *) = ^(NSString *tree) {
        return [NSString stringWithFormat:@"<p:sld xmlns:p=\"p\" xmlns:a=\"a\" xmlns:mc=\"mc\"><p:cSld><p:spTree>%@</p:spTree></p:cSld></p:sld>", tree];
    };
    return pack(path, @{
        @"_rels/.rels": LINKS(LINK(@"a", @"officeDocument", @"ppt/presentation.xml")),
        // Against the order of their names, and named again by a section.
        @"ppt/presentation.xml": @"<p:presentation xmlns:p=\"p\" xmlns:s=\"s\" " NAMES @"><p:sldIdLst><p:sldId id=\"256\" r:id=\"r2\"/><p:sldId id=\"257\" r:id=\"r1\"/></p:sldIdLst>"
            "<p:extLst><s:sldIdLst><s:sldId id=\"256\"/></s:sldIdLst></p:extLst></p:presentation>",
        @"ppt/_rels/presentation.xml.rels": LINKS(LINK(@"r1", @"slide", @"slides/slide1.xml") LINK(@"r2", @"slide", @"slides/slide2.xml")
            LINK(@"m", @"slideMaster", @"slideMasters/slideMaster1.xml")),
        @"ppt/slides/slide1.xml": slide(second),
        @"ppt/slides/slide2.xml": slide(@"<p:sp><p:nvPr><p:ph type=\"ctrTitle\"/></p:nvPr><p:txBody><a:p><a:r><a:t>Canción </a:t></a:r><a:r><a:t>del ñandú 🎉</a:t></a:r></a:p></p:txBody></p:sp>"
            "<p:sp><p:nvPr><p:ph idx=\"1\"/></p:nvPr><p:txBody><a:p><a:r><a:t>uno</a:t></a:r></a:p><a:p><a:pPr lvl=\"1\"/><a:r><a:t>dos *</a:t></a:r></a:p><a:p/></p:txBody></p:sp>"
            "<mc:AlternateContent><mc:Choice><p:sp><p:txBody><a:p><a:r><a:t>suelto</a:t></a:r></a:p></p:txBody></p:sp></mc:Choice>"
            "<mc:Fallback><p:sp><p:txBody><a:p><a:r><a:t>suelto</a:t></a:r></a:p></p:txBody></p:sp></mc:Fallback></mc:AlternateContent>"
            "<p:sp><p:nvPr><p:ph type=\"sldNum\"/></p:nvPr><p:txBody><a:p><a:fld><a:t>7</a:t></a:fld></a:p></p:txBody></p:sp>"),
    });
}

static NSString *const A_TABLE = @"<p:graphicFrame><a:tbl><a:tr><a:tc><a:p><a:r><a:t>Año</a:t></a:r></a:p></a:tc><a:tc><a:p><a:r><a:t>a|b</a:t></a:r></a:p></a:tc></a:tr>"
    "<a:tr><a:tc><a:p><a:r><a:t>2026</a:t></a:r></a:p></a:tc><a:tc/></a:tr></a:tbl></p:graphicFrame>";

static void check_office(void) {
    printf("\nEXCEL AND POWERPOINT\n");
    NSString *home = folder(@"oficina");
    NSString *(^at)(NSString *) = ^(NSString *name) { return [home stringByAppendingPathComponent:name]; };
    NSString *said = @"día,\"Pérez, Ángela\",pagado,,total\n2026-12-23,0.1,TRUE,,2026-12-23 12:00:00\n,25:30:00,,,1234.5\n";
    NSString *lone = a_book(at(@"libro.xlsx"), NO);
    VladJob *csv = convert(@[lone], @"csv", nil);
    NSString *got = text_of(csv.outputs.firstObject);
    if ([got hasPrefix:@"\uFEFF"]) got = [got substringFromIndex:1];
    expect([got isEqualToString:said], [NSString stringWithFormat:@"a workbook to CSV, dates and all: %@", csv.failures.firstObject ?: got]);
    NSArray *rows = [NSJSONSerialization JSONObjectWithData:bytes_of(convert(@[lone], @"json", nil).outputs.firstObject) ?: NSData.data options:0 error:nil];
    expect(rows.count == 2 && [rows[0][@"Pérez, Ángela"] isEqualToString:@"0.1"] && [rows[0][@"columna 4"] isEqualToString:@""], @"and to JSON");
    NSString *many = a_book(at(@"varias.xlsx"), YES);
    NSArray *notes = [vlad_offers(@[many], 0) valueForKey:@"note"];
    VladJob *sheets = convert(@[many], @"csv", nil);
    NSArray *files = [[disk contentsOfDirectoryAtPath:sheets.outputs.firstObject ?: @"" error:nil] sortedArrayUsingSelector:@selector(compare:)];
    expect([notes isEqual:@[@"Por hoja", @"Por hoja"]] && [sheets.outputs.firstObject.lastPathComponent isEqualToString:@"varias hojas"]
        && files.count == 2 && [files[0] hasPrefix:@"01 - A"] && [files[1] isEqualToString:@"02 - Otra.csv"],
        [@"one of several sheets says so, and gives a folder: " stringByAppendingString:[files componentsJoinedByString:@", "] ?: @""]);

    // What a table holds comes back the same, and only what is a number is one.
    NSString *table = at(@"tabla.csv"), *all = @"código,n,largo,coma,texto\n007,-12.50,123456789012,\"1,5\",\" <a> & \"\"b\"\"\n=1+1\"\n+56,0,1e5,.5,ñ🎉\n";
    put(table, all);
    NSString *book = convert(@[table], @"xlsx", nil).outputs.firstObject, *inside = piece(book, @"xl/worksheets/sheet1.xml");
    NSString *back = text_of(convert(@[book ?: @""], @"csv", nil).outputs.firstObject);
    if ([back hasPrefix:@"\uFEFF"]) back = [back substringFromIndex:1];
    expect([back isEqualToString:all], [@"a CSV goes to a workbook and back: " stringByAppendingString:back ?: @"nothing"]);
    expect(times(inside, @"<v>") == 2 && says(inside, @"<v>-12.50</v>") && says(inside, @"<v>0</v>") && !says(inside, @"<f>"),
        @"007, 1,5 and long numbers stay as they are written, and no text is a formula");
    put(at(@"celda.csv"), [NSString stringWithFormat:@"a,b\n%@,1\n", [@"" stringByPaddingToLength:40000 withString:@"x" startingAtIndex:0]]);
    VladJob *wide = convert(@[at(@"celda.csv")], @"xlsx", nil);
    expect(wide.status == VLAD_DONE_NONE && says(wide.failures.firstObject, @"demasiado larga"), @"what Excel cannot hold is not cut in silence");
    put(at(@"raro.csv"), @"a,b\n\x01x\x0b,2\n");
    expect(sound(convert(@[at(@"raro.csv")], @"xlsx", nil).outputs.firstObject ?: @"/x.xlsx"), @"nor does an odd character break the workbook");

    NSString *deck = a_deck(at(@"charla.pptx"), A_TABLE);
    VladJob *txt = convert(@[deck], @"txt", nil), *md = convert(@[deck], @"md", nil);
    expect([text_of(txt.outputs.firstObject) isEqualToString:@"Canción del ñandú 🎉\nuno\ndos *\nsuelto\n\nAño\ta|b\n2026\t\n"],
        [@"the text of each slide, in order and once: " stringByAppendingString:text_of(txt.outputs.firstObject) ?: txt.failures.firstObject ?: @""]);
    expect([text_of(md.outputs.firstObject) isEqualToString:@"## Canción del ñandú 🎉\n\n- uno\n    - dos \\*\n\nsuelto\n\n## Diapositiva 2\n\n| Año | a\\|b |\n|---|---|\n| 2026 |  |\n"],
        [@"and as Markdown: " stringByAppendingString:text_of(md.outputs.firstObject) ?: md.failures.firstObject ?: @""]);
    NSString *mute = at(@"muda.pptx");
    pack(mute, @{@"_rels/.rels": LINKS(LINK(@"a", @"officeDocument", @"ppt/presentation.xml")), @"ppt/presentation.xml": @"<p:presentation xmlns:p=\"p\"/>"});
    VladJob *none = convert(@[mute], @"txt", nil);
    expect(none.status == VLAD_DONE_NONE && says(none.failures.firstObject, @"no tiene texto"), @"a presentation without text says so");

    // Broken in every way: none may end the app, nor leave anything.
    NSData *whole = bytes_of(lone);
    NSUInteger fell = 0, tried = 0;
    for (NSUInteger i = 0; i < 60; i++) {
        NSMutableData *hurt = [whole mutableCopy];
        if (i % 3 == 0) hurt.length = whole.length * (i + 1) / 61;
        else for (int k = 0; k < 8; k++) ((uint8_t *)hurt.mutableBytes)[(i * 7919 + k * 104729) % (i % 3 == 1 ? 400 : whole.length)] ^= 0x5A + k;
        // The index, where a wrong number would read past the end.
        if (i % 3 == 2) memset((uint8_t *)hurt.mutableBytes + whole.length - 12 - i % 8, 0xFF, 4);
        NSString *path = at(@"herido.xlsx");
        [hurt writeToFile:path atomically:NO];
        vlad_offers(@[path], 0);
        VladJob *job = convert(@[path], @"csv", nil);
        tried++;
        fell += job.status == VLAD_DONE_NONE && job.failures.firstObject.length;
        for (NSString *made in job.outputs) [disk removeItemAtPath:made error:nil];
    }
    expect(fell >= 40, [NSString stringWithFormat:@"%lu damaged workbooks, %lu say so", tried, fell]);
    for (NSArray *k in @[@[@"rota.xlsx", @"csv", @"dañado"], @[@"rota.pptx", @"txt", @"dañado"]]) {
        put(at(k[0]), @"esto no es un zip, ni se le parece");
        VladJob *job = convert(@[at(k[0])], k[1], nil);
        expect(job.status == VLAD_DONE_NONE && says(job.failures.firstObject, k[2]), [NSString stringWithFormat:@"%@: «%@»", k[0], job.failures.firstObject]);
    }
    uint8_t old[600] = {0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1};
    [[NSData dataWithBytes:old length:sizeof old] writeToFile:at(@"clave.xlsx") atomically:NO];
    expect(says(convert(@[at(@"clave.xlsx")], @"csv", nil).failures.firstObject, @"contraseña"), @"a workbook with a password says so");

    // Pictures and pages into slides.
    NSString *scan = at(@"escaneo.tiff"), *photo = at(@"foto.png"), *turned = at(@"girada.jpg"), *drawing = at(@"dibujo.svg");
    save_scan(scan, 5);
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-png/foto.png"] toPath:photo error:nil];
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-jpg/girada.jpg"] toPath:turned error:nil];
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-svg/dibujo.svg"] toPath:drawing error:nil];
    NSArray *chosen = @[photo, scan, turned, drawing];
    expect([[vlad_offers(chosen, 0) valueForKey:@"format"] containsObject:@"pptx1"], @"pictures are offered a presentation");
    VladJob *show = convert(chosen, @"pptx1", nil);
    NSString *made = show.outputs.firstObject;
    NSString *one = piece(made, @"ppt/slides/slide1.xml"), *five = piece(made, @"ppt/slides/slide5.xml");
    expect(show.status == VLAD_DONE_ALL && show.outputs.count == 1 && [made.lastPathComponent isEqualToString:@"foto y 3 más.pptx"] && sound(made)
        && piece(made, @"ppt/slides/slide6.xml") && !piece(made, @"ppt/slides/slide7.xml"), @"four pictures, one of three pages: six slides");
    // 40 by 30 in 12192000 by 6858000, and 30 by 40 stored on its side.
    expect(says(one, @"<a:off x=\"1524000\" y=\"0\"/><a:ext cx=\"9144000\" cy=\"6858000\"/>")
        && says(five, @"<a:ext cx=\"5143500\" cy=\"6858000\"/>") && piece(made, @"ppt/media/image1.png") == nil && says(one, @"descr=\"foto\""),
        @"each one whole, upright and in the middle");
    put(at(@"rota.png"), @"no soy una imagen");
    VladJob *hurt = convert(@[photo, at(@"rota.png")], @"pptx1", nil);
    expect(hurt.status == VLAD_DONE_NONE && !hurt.outputs.count && says(hurt.failures.firstObject, @"rota.png"), @"one that is broken fails it, by its name");

    // PDFs into one.
    NSString *report = at(@"informe.pdf"), *sheet = at(@"hoja.pdf");
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-pdf/informe.pdf"] toPath:report error:nil];
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"pdf/girado.pdf"] toPath:sheet error:nil];
    VladOffer *join = vlad_offers(@[report, sheet], 0).firstObject;
    VladJob *joined = convert(@[report, sheet], @"pdf1", nil);
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:joined.outputs.firstObject ?: @"/x"]];
    expect([join.format isEqualToString:@"pdf1"] && [join.note isEqualToString:@"Todos juntos"] && vlad_offers(@[report], 0).count == 6, @"several PDFs are offered one, and one is not");
    expect(joined.status == VLAD_DONE_ALL && pdf.pageCount == 3 && says(pdf.string, @"Renglón número 90") && [pdf pageAtIndex:2].rotation == 90
        && [joined.outputs.firstObject.lastPathComponent isEqualToString:@"informe y 1 más.pdf"], @"two PDFs in one: their pages, in order, with their words");
    VladJob *shut = convert(@[report, [work stringByAppendingPathComponent:@"pdf/secreto.pdf"]], @"pdf1", nil);
    expect(shut.status == VLAD_DONE_NONE && says(shut.failures.firstObject, @"secreto.pdf") && says(shut.failures.firstObject, @"contraseña"), @"one with a password says which");
    // All of them fit: see "every format fits on the smallest panel".
    NSUInteger most = 0;
    NSArray *names = @[@"a.png", @"a.gif", @"a.webp", @"a.svg", @"a.dng", @"a.txt", @"a.md", @"a.docx", @"a.rtf", @"a.html", @"a.pdf", @"a.csv", @"a.json", @"a.wav", @"a.mov", @"a.mkv", @"a.ogg", @"a.xlsx", @"a.pptx"];
    for (NSString *name in names) for (int k = 1; k <= 2; k++) {
        NSString *path = [@"/x" stringByAppendingPathComponent:name];
        most = MAX(most, vlad_offers(k == 1 ? @[path] : @[path, [@"/y" stringByAppendingPathComponent:name]], 0xFF).count);
    }
    // One less room is left for a GIF that moves.
    expect(most <= 15, [NSString stringWithFormat:@"%lu formats at most, and 16 fit", most]);

    NSString *ffmpeg = vlad_tool(@"ffmpeg");
    if (ffmpeg) {
        NSString *gif = at(@"mueve.gif"), *film = at(@"pesado.mov");
        CGImageRef clear = a_picture(41, 31, YES, kCGColorSpaceSRGB);
        save_picture(gif, @"com.compuserve.gif", @[(__bridge id)clear, (__bridge id)clear, (__bridge id)clear],
            @{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFDelayTime: @0.5}});
        CGImageRelease(clear);
        BOOL offered = [[vlad_offers(@[gif], VLAD_FFMPEG) valueForKey:@"format"] containsObject:@"mp4"]
            && ![[vlad_offers(@[gif], 0) valueForKey:@"format"] containsObject:@"mp4"]
            && ![[vlad_offers(@[[work stringByAppendingPathComponent:@"de-gif/foto.gif"]], VLAD_FFMPEG) valueForKey:@"format"] containsObject:@"mp4"];
        VladJob *moving = convert(@[gif], @"mp4", nil);
        NSString *still = at(@"cuadro.png");
        if (moving.outputs.count) tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-i", moving.outputs[0], @"-frames:v", @"1", still]);
        Seen s = look(still);
        expect(offered && moving.status == VLAD_DONE_ALL && s.w == 40 && s.h == 30 && s.r > 235 && s.g > 235 && s.b > 235,
            [NSString stringWithFormat:@"a GIF that moves to MP4, white where it was clear: %zu×%zu, %d,%d,%d %@", s.w, s.h, s.r, s.g, s.b, moving.failures.firstObject ?: @""]);
        tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-f", @"lavfi", @"-i", @"testsrc2=s=640x360:r=30:d=2", @"-codec:v", @"libx264", @"-qp", @"8", @"-pix_fmt", @"yuv420p", film]);
        VladJob *light = convert(@[film], @"mp4+light", nil);
        NSString *thin = light.outputs.firstObject;
        AVAssetTrack *track = thin ? [[AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:thin] options:nil] tracksWithMediaType:AVMediaTypeVideo].firstObject : nil;
        FourCharCode codec = track ? CMFormatDescriptionGetMediaSubType((__bridge CMFormatDescriptionRef)track.formatDescriptions[0]) : 0;
        expect([thin.lastPathComponent isEqualToString:@"pesado.mp4"] && codec == 'hvc1' && track.naturalSize.width == 640
            && fabs(seconds_of(thin, AVMediaTypeVideo) - 2) < 0.1, [NSString stringWithFormat:@"a lighter film: %lu KB from %lu KB %@", bytes_of(thin).length / 1024, bytes_of(film).length / 1024, light.failures.firstObject ?: @""]);
        NSString *least = at(@"minimo.mp4");
        tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-i", film, @"-codec:v", @"libx264", @"-crf", @"51", @"-pix_fmt", @"yuv420p", least]);
        VladJob *again = convert(@[least], @"mp4+light", nil);
        expect(again.status == VLAD_DONE_NONE && says(again.failures.firstObject, @"Ya es liviano"), @"and one that would not shrink says so, and leaves nothing");
    }
    expect(tidy(work), @"no half-made folders are left");
}

static void check_looks(void) {
    printf("\nCOLOUR AND MARKDOWN\n");
    NSString *home = folder(@"color");
    NSString *wide = [home stringByAppendingPathComponent:@"p3.png"];
    CGImageRef image = a_picture(40, 30, YES, kCGColorSpaceDisplayP3);
    save_picture(wide, @"public.png", @[(__bridge id)image], @{});
    CGImageRelease(image);
    for (NSString *format in @[@"jpg", @"heic", @"tiff", @"psd"]) {
        VladJob *job = convert(@[wide], format, nil);
        Seen s = look(job.outputs.firstObject);
        expect([s.space containsString:@"P3"], [NSString stringWithFormat:@"a Display P3 picture keeps its profile in %@", format]);
    }
    NSString *md = [work stringByAppendingPathComponent:@"de-md/nota.md"];
    NSString *html = text_of([convert(@[md], @"html", nil).outputs firstObject]);
    for (NSString *tag in @[@"<h1>Título grande</h1>", @"<strong>negrita</strong>", @"<a href=\"https://ejemplo.cl/\">enlace</a>",
            @"<h2>Lista</h2>", @"<ul>", @"<li>uno</li>", @"<ol>", @"<th>Año</th>", @"<td></td><td>13</td>", @"<pre>ls -la</pre>"]) {
        expect(says(html, tag), [@"Markdown to HTML has " stringByAppendingString:tag]);
    }
    NSString *docx = [convert(@[md], @"docx", nil).outputs firstObject];
    NSAttributedString *back = [[NSAttributedString alloc] initWithURL:[NSURL fileURLWithPath:docx] options:@{} documentAttributes:nil error:nil];
    NSRange bold = [back.string rangeOfString:@"negrita"], head = [back.string rangeOfString:@"Título"];
    NSFont *heavy = [back attribute:NSFontAttributeName atIndex:bold.location effectiveRange:NULL];
    NSFont *big = [back attribute:NSFontAttributeName atIndex:head.location effectiveRange:NULL];
    expect((heavy.fontDescriptor.symbolicTraits & NSFontDescriptorTraitBold) && big.pointSize > heavy.pointSize * 1.3,
        @"Markdown to DOCX keeps its heading and its bold");
    // And back to Markdown, from a format that only has looks.
    VladJob *md_job = convert(@[docx], @"md", nil);
    NSString *again = text_of([md_job.outputs firstObject]);
    // A Word document only spells lists, addresses and rows out.
    expect(says(again, @"# Título grande") && says(again, @"**negrita**") && says(again, @"enlace (https://ejemplo.cl/)")
        && says(again, @"- uno") && says(again, @"    1. tres") && says(again, @"2026\t12"),
        [@"DOCX keeps what a list, a link and a table said: " stringByAppendingString:again ?: @""]);
    for (NSString *format in @[@"rtf", @"odt", @"webarchive"]) {
        NSString *made = [convert(@[md], format, nil).outputs firstObject];
        NSString *round = text_of([convert(@[made], @"md", nil).outputs firstObject]);
        expect(says(round, @"# Título grande") && says(round, @"[enlace](https://ejemplo.cl/)") && says(round, @"- uno")
            && says(round, @"| **Año** | **Total** |") && says(round, @"|  | 13 |"), [NSString stringWithFormat:@"%@ keeps headings, links, lists and tables: %@", format, round]);
    }
    NSString *doc = [convert(@[md], @"doc", nil).outputs firstObject];
    NSString *old = text_of([convert(@[doc], @"txt", nil).outputs firstObject]);
    expect(says(old, @"•\tuno") && says(old, @"(https://ejemplo.cl/)"), [@"and so does DOC: " stringByAppendingString:old ?: @""]);
    NSString *from_rtf = text_of([convert(@[[work stringByAppendingPathComponent:@"de-rtf/carta.rtf"]], @"md", nil).outputs firstObject]);
    expect(says(from_rtf, @"# Título grande") && says(from_rtf, @"**negrita**"), @"and RTF too");
}

static void check_privacy(void) {
    printf("\nNOTHING LEAVES THE MAC\n");
    int door = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in me = {.sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t size = sizeof me;
    bind(door, (struct sockaddr *)&me, sizeof me);
    listen(door, 8);
    getsockname(door, (struct sockaddr *)&me, &size);
    fcntl(door, F_SETFL, O_NONBLOCK);
    NSString *url = [NSString stringWithFormat:@"http://127.0.0.1:%d", ntohs(me.sin_port)];
    NSString *home = folder(@"red");
    NSString *page = [home stringByAppendingPathComponent:@"espia.html"];
    put(page, [NSString stringWithFormat:@"<html><head><link rel=\"stylesheet\" href=\"%@/a.css\">"
        "<style>@import url(%@/b.css); body{background:url(%@/c.png)}</style><script src=\"%@/d.js\"></script></head>"
        "<body>hola <img src=\"%@/e.png\" alt=\"una foto\"><iframe src=\"%@/f.html\"></iframe>"
        "<picture><source srcset=\"%@/g.png\"></picture></body></html>", url, url, url, url, url, url, url]);
    NSString *md = [home stringByAppendingPathComponent:@"espia.md"];
    put(md, [NSString stringWithFormat:@"hola ![una foto](%@/h.png)\n\n<img src=\"%@/i.png\">\n", url, url]);
    for (NSString *format in @[@"pdf", @"docx", @"txt", @"rtfd", @"webarchive", @"md"]) convert(@[page], format, nil);
    for (NSString *format in @[@"pdf", @"docx", @"txt", @"rtfd", @"webarchive"]) convert(@[md], format, nil);
    pump(^{ return NO; }, 1);
    int knocked = accept(door, NULL, NULL);
    expect(knocked < 0, @"converting a page with remote things asks for none of them");
    if (knocked >= 0) close(knocked);
    close(door);
    NSString *txt = text_of([convert(@[page], @"txt", nil).outputs firstObject]);
    expect(says(txt, @"hola una foto"), @"the words of a picture that is not loaded stay");
}

static void check_bad(void) {
    printf("\nBROKEN, EMPTY, FORBIDDEN\n");
    NSString *home = folder(@"malos");
    NSArray *broken = @[
        @[@"rota.png", @"nada de imagen", @"jpg"], @[@"rota.jpg", @"basura, no un JPEG", @"png"], @[@"rota.svg", @"<svg", @"png"],
        @[@"rota.docx", @"esto no es un zip", @"pdf"], @[@"cortada.docx", @"PK\x03\x04 cortado aquí", @"pdf"], @[@"cortada.odt", @"PK\x03\x04 x", @"txt"],
        @[@"rota.doc", @"texto suelto", @"pdf"], @[@"rota.rtf", @"sin llaves", @"docx"], @[@"rota.webarchive", @"nada", @"pdf"],
        @[@"rota.pdf", @"%PDF-1.7 basura", @"txt"], @[@"binario.txt", @"a\0b", @"pdf"], @[@"comillas.csv", @"a,b\n\"sin cerrar,1\n", @"json"],
        @[@"mal.json", @"{\"a\":", @"csv"], @[@"suelto.json", @"42", @"csv"], @[@"mezcla.json", @"[1,{\"a\":2}]", @"csv"],
        @[@"rota.wav", @"RIFF basura", @"m4a"], @[@"roto.mov", @"nada de video", @"mp4"], @[@"roto.mp4", @"nada de video", @"m4a"],
    ];
    for (NSArray *b in broken) {
        NSString *path = [home stringByAppendingPathComponent:b[0]];
        // With its own zero byte.
        NSString *content = b[1];
        [[content dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:NO];
        VladJob *job = convert(@[path], b[2], nil);
        expect(job.status == VLAD_DONE_NONE && !job.outputs.count && job.failures.firstObject.length,
            [NSString stringWithFormat:@"%@ → %@: «%@»", b[0], b[2], job.failures.firstObject ?: @"(converted!)"]);
    }
    // Cut halfway, as a download that stopped: it must not come out blank.
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:300
        bitsPerSample:8 samplesPerPixel:3 hasAlpha:NO isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    arc4random_buf(rep.bitmapData, rep.bytesPerRow * 300);
    for (NSArray *k in @[@[@"media.png", @(NSBitmapImageFileTypePNG)], @[@"media.heic", @0]]) {
        NSString *path = [home stringByAppendingPathComponent:k[0]];
        if ([k[0] hasSuffix:@"png"]) [[rep representationUsingType:[k[1] unsignedIntegerValue] properties:@{}] writeToFile:path atomically:NO];
        else save_picture(path, @"public.heic", @[(__bridge id)rep.CGImage], @{});
        NSData *whole = bytes_of(path);
        [[whole subdataWithRange:NSMakeRange(0, whole.length / 2)] writeToFile:path atomically:NO];
        for (NSString *format in @[@"jpg", @"pdf"]) {
            VladJob *job = convert(@[path], format, nil);
            expect(job.status == VLAD_DONE_NONE && !job.outputs.count && says(job.failures.firstObject, @"dañada"),
                [NSString stringWithFormat:@"%@ → %@: «%@»", k[0], format, job.failures.firstObject ?: @"(converted!)"]);
        }
    }
    for (NSString *name in @[@"v.png", @"v.svg", @"v.txt", @"v.md", @"v.rtf", @"v.docx", @"v.html", @"v.pdf", @"v.csv", @"v.json", @"v.wav", @"v.mov"]) {
        NSString *path = [home stringByAppendingPathComponent:name];
        put(path, @"");
        NSString *format = [vlad_offers(@[path], 0).firstObject format];
        VladJob *job = convert(@[path], format, nil);
        expect(job.status == VLAD_DONE_NONE && !job.outputs.count && says(job.failures.firstObject, @"vacío"),
            [NSString stringWithFormat:@"empty %@: «%@»", name, job.failures.firstObject ?: @""]);
    }
    // A film file that holds only sound.
    NSString *voice = [home stringByAppendingPathComponent:@"voz.mp4"];
    put_wav([home stringByAppendingPathComponent:@"voz.wav"], 1);
    tool(@"/usr/bin/afconvert", @[@"-f", @"mp4f", @"-d", @"aac", [home stringByAppendingPathComponent:@"voz.wav"], voice]);
    VladJob *blind = convert(@[voice], @"mov", nil);
    expect(blind.status == VLAD_DONE_NONE && says(blind.failures.firstObject, @"No tiene video"),
        [@"voz.mp4 → mov: " stringByAppendingString:blind.failures.firstObject ?: @"(converted!)"]);
    VladJob *gone = convert(@[[home stringByAppendingPathComponent:@"no-existe.txt"]], @"pdf", nil);
    expect(says(gone.failures.firstObject, @"ya no está"), @"a file that is gone says so");
    NSString *secret = [home stringByAppendingPathComponent:@"secreto.txt"];
    put(secret, @"hola");
    chmod(secret.fileSystemRepresentation, 0000);
    VladJob *denied = convert(@[secret], @"pdf", nil);
    chmod(secret.fileSystemRepresentation, 0600);
    expect(says(denied.failures.firstObject, @"permiso"), [@"a file that cannot be read: " stringByAppendingString:denied.failures.firstObject ?: @""]);
    VladJob *directory = convert(@[folder(@"malos/carpeta.txt")], @"pdf", nil);
    expect(says(directory.failures.firstObject, @"carpetas"), @"a folder is not a file");
    expect(vlad_offers(@[@"/x/sin-extension"], 7).count == 0 && vlad_offers(@[@"/x/a.zip"], 7).count == 0, @"nothing is offered for what cannot be");
    expect(vlad_offers(@[@"/x/a.png", @"/x/b.txt"], 0).count == 1, @"a picture and a text share only PDF");
    expect(vlad_offers(@[@"/x/a.csv", @"/x/b.wav"], 0).count == 0, @"a table and a sound share nothing");
    expect(!vlad_offers(@[@"/x/a.mkv"], 0).count && vlad_offers(@[@"/x/a.mkv"], VLAD_FFMPEG).count, @"mkv only with ffmpeg");
    BOOL marked = YES;
    for (NSString *name in @[@"/x/a.wav", @"/x/a.mov", @"/x/a.docx", @"/x/a.csv", @"/x/a.md", @"/x/a.png"]) {
        NSArray *without = [vlad_offers(@[name], 0) valueForKey:@"format"];
        for (VladOffer *o in vlad_offers(@[name], VLAD_FFMPEG | VLAD_PANDOC | VLAD_OFFICE)) {
            if (![without containsObject:o.format]) marked = marked && ([o.note containsString:@"ffmpeg"]
                || [o.note containsString:@"pandoc"] || [o.note containsString:@"LibreOffice"]);
        }
    }
    expect(marked, @"every format that takes another program says which");
    // With no program of its own for it, one that opens on the screen; it says so.
    NSString *(^exact)(NSString *, NSUInteger) = ^NSString *(NSString *name, NSUInteger tools) {
        for (VladOffer *o in vlad_offers(@[name], tools)) if ([o.format hasPrefix:@"pdf+"]) return [NSString stringWithFormat:@"%@ %@", o.format, o.note];
        return @"";
    };
    NSUInteger apps = VLAD_PAGES | VLAD_KEYNOTE;
    expect([exact(@"/x/a.docx", apps) isEqualToString:@"pdf+app Abre Pages"] && [exact(@"/x/a.pptx", apps) isEqualToString:@"pdf+app Abre Keynote"]
        && [exact(@"/x/a.docx", apps | VLAD_OFFICE) isEqualToString:@"pdf+lo Con LibreOffice"] && ![exact(@"/x/a.docx", VLAD_KEYNOTE) length]
        && ![exact(@"/x/a.pptx", 0) length], @"an exact PDF with LibreOffice, or with Pages and Keynote");
    put([home stringByAppendingPathComponent:@"rota.pptx"], @"nada");
    if (vlad_apps() & VLAD_KEYNOTE) {
        VladJob *shut = convert(@[[home stringByAppendingPathComponent:@"rota.pptx"]], @"pdf+app", nil);
        expect(shut.status == VLAD_DONE_NONE && says(shut.failures.firstObject, @"dañado"), @"one that is damaged never gets to open them");
    }
    expect(tidy(work), @"no half-made folders are left");
}

// Where a number of a big-endian TIFF is: the "tag" of its page "page", or with
// no tag, the link to the next page.
static size_t tiff_at(NSData *file, int page, int tag) {
    const uint8_t *b = file.bytes;
    size_t at = (size_t)b[4] << 24 | b[5] << 16 | b[6] << 8 | b[7];
    for (int i = 0;; i++) {
        int count = b[at] << 8 | b[at + 1];
        size_t link = at + 2 + 12 * count;
        if (i == page) {
            if (!tag) return link;
            for (int k = 0; k < count; k++) if ((b[at + 2 + 12 * k] << 8 | b[at + 3 + 12 * k]) == tag) return at + 10 + 12 * k;
            return 0;
        }
        at = (size_t)b[link] << 24 | b[link + 1] << 16 | b[link + 2] << 8 | b[link + 3];
    }
}

static NSArray *inside(NSString *where) {
    return [[disk contentsOfDirectoryAtPath:where error:nil] sortedArrayUsingSelector:@selector(compare:)];
}

// The pages of a scan: a folder of images, or all of them in one PDF.
static void check_pages(void) {
    printf("\nTIFF OF SEVERAL PAGES\n");
    NSString *home = folder(@"paginas-tiff"), *scan = [home stringByAppendingPathComponent:@"escaneo.tiff"];
    NSString *photo = [home stringByAppendingPathComponent:@"foto.png"];
    save_scan(scan, 5);
    CGImageRef page = a_picture(40, 30, YES, kCGColorSpaceSRGB);
    save_picture(photo, @"public.png", @[(__bridge id)page], @{});
    CGImageRelease(page);
    NSArray *offers = vlad_offers(@[scan], 0);
    BOOL said = YES;
    for (VladOffer *o in offers) {
        NSString *note = [@[@"icns", @"ico"] containsObject:o.format] ? @"Solo la 1.ª página"
            : [o.format isEqualToString:@"pptx1"] ? @"Una por lámina" : @"Por página";
        said = said && ([o.format isEqualToString:@"pdf"] ? !o.note.length : [o.note isEqualToString:note]);
    }
    expect(said && offers.count > 6, @"a TIFF of several pages says which formats give one each");
    // Of several, what one loses is said first, whichever comes first.
    BOOL mixed = YES;
    for (NSArray *chosen in @[@[photo, scan], @[scan, photo]]) {
        for (VladOffer *o in vlad_offers(chosen, 0)) {
            if ([o.format isEqualToString:@"jpg"]) mixed = mixed && [o.note isEqualToString:@"Fondo blanco"];
            if ([o.format isEqualToString:@"ico"]) mixed = mixed && [o.note isEqualToString:@"Solo la 1.ª página"];
            if ([o.format isEqualToString:@"heic"]) mixed = mixed && [o.note isEqualToString:@"Por página"];
        }
    }
    expect(mixed, @"and along with another picture");

    for (VladOffer *o in offers) {
        VladJob *job = convert(@[scan], o.format, nil);
        NSString *out = job.outputs.firstObject;
        BOOL ok = job.status == VLAD_DONE_ALL && job.outputs.count == 1;
        NSString *got = job.failures.firstObject ?: @"";
        if ([o.format isEqualToString:@"pdf"]) {
            ok = ok && [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:out]].pageCount == 3;
        } else if ([o.format isEqualToString:@"pptx1"]) {
            ok = ok && sound(out) && piece(out, @"ppt/slides/slide3.xml") && !piece(out, @"ppt/slides/slide4.xml");
        } else if ([@[@"icns", @"ico"] containsObject:o.format]) {
            ok = ok && [out.lastPathComponent isEqualToString:[@"escaneo." stringByAppendingString:o.format]];
        } else {
            NSArray *files = inside(out);
            NSString *first = [@"escaneo - 001." stringByAppendingString:o.format];
            ok = ok && [out.lastPathComponent isEqualToString:@"escaneo páginas"] && files.count == 3 && [files[0] isEqualToString:first];
            if (ok) {
                Seen one = look([out stringByAppendingPathComponent:files[0]]), two = look([out stringByAppendingPathComponent:files[1]]),
                    three = look([out stringByAppendingPathComponent:files[2]]);
                got = [NSString stringWithFormat:@"%zu×%zu, %zu×%zu, %zu×%zu", one.w, one.h, two.w, two.h, three.w, three.h];
                ok = one.w == 40 && one.h == 30 && two.w == 30 && two.h == 40 && three.w == 60 && three.h == 20;
            }
            // Out of the way of the next one.
            [disk removeItemAtPath:out error:nil];
        }
        expect(ok, [NSString stringWithFormat:@"three pages → %@ %@", o.format, got]);
    }
    NSString *taken = convert(@[scan], @"png", nil).outputs.firstObject, *again = convert(@[scan], @"png", nil).outputs.firstObject;
    expect([taken.lastPathComponent isEqualToString:@"escaneo páginas"] && [again.lastPathComponent isEqualToString:@"escaneo páginas 2"]
        && inside(taken).count == 3, @"a taken folder gets a number, and nothing goes into it");
    VladJob *both = convert(@[photo, scan], @"jpg", nil);
    expect(both.status == VLAD_DONE_ALL && both.outputs.count == 2 && [both.outputs[0].lastPathComponent isEqualToString:@"foto.jpg"]
        && inside(both.outputs[1]).count == 3, @"with another picture, each comes out as it should");

    // The same picture for two screens is not two pages: the larger one is taken.
    NSString *screens = [folder(@"retina") stringByAppendingPathComponent:@"boton.tiff"];
    CGImageDestinationRef two = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:screens], CFSTR("public.tiff"), 2, NULL);
    for (int k = 1; k <= 2; k++) {
        CGImageRef one = a_picture(40 * k, 30 * k, NO, kCGColorSpaceSRGB);
        CGImageDestinationAddImage(two, one, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyDPIWidth: @(72 * k), (id)kCGImagePropertyDPIHeight: @(72 * k)});
        CGImageRelease(one);
    }
    CGImageDestinationFinalize(two);
    CFRelease(two);
    BOOL plain = YES;
    for (VladOffer *o in vlad_offers(@[screens], 0)) if ([o.format isEqualToString:@"png"]) plain = !o.note.length;
    NSString *button = convert(@[screens], @"png", nil).outputs.firstObject, *sheet = convert(@[screens], @"pdf", nil).outputs.firstObject;
    Seen b = look(button);
    PDFDocument *paper = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:sheet]];
    expect(plain && [button.lastPathComponent isEqualToString:@"boton.png"] && b.w == 80 && b.h == 60 && paper.pageCount == 1
        && NSWidth(NSRectFromCGRect([[paper pageAtIndex:0] boundsForBox:kPDFDisplayBoxMediaBox])) == 40, @"one picture at two sizes gives one, the larger");

    // Damaged: the whole file fails, and nothing of it stays.
    NSString *broken = folder(@"paginas-rotas");
    NSString *sound = [broken stringByAppendingPathComponent:@"sano.tiff"];
    save_scan(sound, 5);
    NSData *whole = bytes_of(sound);
    [disk removeItemAtPath:sound error:nil];
    uint8_t far[4] = {0, 0xff, 0xff, 0};
    NSMutableData *lost = [whole mutableCopy], *chain = [whole mutableCopy];
    // The second page says its picture, or the third one, is past the end.
    [lost replaceBytesInRange:NSMakeRange(tiff_at(whole, 1, 273), 4) withBytes:far];
    [chain replaceBytesInRange:NSMakeRange(tiff_at(whole, 1, 0), 4) withBytes:far];
    // And cut short, wherever it was.
    NSMutableArray *cases = [NSMutableArray arrayWithArray:@[@[@"perdida.tiff", lost], @[@"suelta.tiff", chain]]];
    for (NSUInteger tenth = 4; tenth < 10; tenth++) {
        [cases addObject:@[[NSString stringWithFormat:@"cortada-%lu.tiff", tenth], [whole subdataWithRange:NSMakeRange(0, whole.length * tenth / 10)]]];
    }
    for (NSArray *k in cases) {
        NSString *path = [broken stringByAppendingPathComponent:k[0]];
        [k[1] writeToFile:path atomically:NO];
        VladJob *job = convert(@[path], @"png", nil);
        // Cut early, not even a page can be read.
        expect(job.status == VLAD_DONE_NONE && !job.outputs.count && (says(job.failures.firstObject, @"dañada")
                || ([k[0] hasPrefix:@"cortada"] && says(job.failures.firstObject, @"No se pudo leer"))),
            [NSString stringWithFormat:@"%@ → png: «%@»", k[0], job.failures.firstObject ?: @"(converted!)"]);
    }
    expect(inside(broken).count == cases.count, @"and nothing was left of them");

    // Stopped with some pages made.
    NSString *halfway = folder(@"paginas-paradas"), *thick = [halfway stringByAppendingPathComponent:@"gordo.tiff"];
    CGImageRef big = a_picture(2000, 2000, NO, kCGColorSpaceSRGB);
    NSMutableArray *many = [NSMutableArray array];
    for (int i = 0; i < 20; i++) [many addObject:(__bridge id)big];
    save_picture(thick, @"public.tiff", many, @{});
    CGImageRelease(big);
    __block BOOL over = NO;
    __block double part = 0;
    VladJob *stopped = vlad_start(@[thick], @"png", nil, ^(VladJob *j, double p) { part = p; }, ^(VladJob *j) { over = YES; });
    pump(^{ return (BOOL)(part > 0 || over); }, 30);
    double reached = part;
    [stopped cancel];
    pump(^{ return over; }, 30);
    expect(reached > 0 && reached < 1 && stopped.status == VLAD_DONE_CANCELLED && !stopped.outputs.count && inside(halfway).count == 1,
        [NSString stringWithFormat:@"cancelled at %.0f%%, nothing of it stays", reached * 100]);
    expect(tidy(work), @"no half-made folders are left");
}

static void check_names(void) {
    printf("\nNAMES, PLACES, NEVER OVER\n");
    NSString *home = folder(@"nombres");
    NSArray *names = @[@"Informe «año» 100% 'final' #1 ñ 🎉.txt", @"-rf.txt", @".oculto.txt", @"con\nsalto.txt",
        @"; touch PWNED; $(touch PWNED) `x`.txt", @"dos..puntos a:b.txt", [[@"" stringByPaddingToLength:120 withString:@"ñ" startingAtIndex:0] stringByAppendingString:@".txt"]];
    for (NSString *name in names) {
        NSString *path = [home stringByAppendingPathComponent:name];
        put(path, SAID);
        VladJob *job = convert(@[path], @"docx", nil);
        expect(job.status == VLAD_DONE_ALL && says(words_of(job.outputs.firstObject), TILDES),
            [NSString stringWithFormat:@"odd name: %@ → %@ %@", [name substringToIndex:MIN(name.length, 40u)],
                [job.outputs.firstObject.lastPathComponent substringToIndex:MIN([job.outputs.firstObject.lastPathComponent length], 40u)] ?: @"", job.failures.firstObject ?: @""]);
    }
    expect(![disk fileExistsAtPath:[home stringByAppendingPathComponent:@"PWNED"]], @"no name was ever run");

    NSString *source = [home stringByAppendingPathComponent:@"nota.txt"], *taken = [home stringByAppendingPathComponent:@"nota.pdf"];
    put(source, SAID);
    put(taken, @"lo que ya estaba");
    VladJob *first = convert(@[source], @"pdf", nil), *second = convert(@[source], @"pdf", nil);
    expect([first.outputs.firstObject.lastPathComponent isEqualToString:@"nota 2.pdf"]
        && [second.outputs.firstObject.lastPathComponent isEqualToString:@"nota 3.pdf"], @"a taken name gets a number");
    expect([text_of(taken) isEqualToString:@"lo que ya estaba"] && [text_of(source) isEqualToString:SAID], @"and nothing was touched");
    // A link that points nowhere is a name taken too.
    symlink("/nowhere", [home stringByAppendingPathComponent:@"nota.docx"].fileSystemRepresentation);
    expect([convert(@[source], @"docx", nil).outputs.firstObject.lastPathComponent isEqualToString:@"nota 2.docx"], @"nor is a dangling link written through");

    NSString *closed = folder(@"solo-lectura");
    NSString *inside = [closed stringByAppendingPathComponent:@"leer.txt"];
    put(inside, SAID);
    chmod(closed.fileSystemRepresentation, 0500);
    VladJob *away = convert(@[inside], @"pdf", nil);
    chmod(closed.fileSystemRepresentation, 0700);
    expect(away.status == VLAD_DONE_ALL && away.moved && [away.outputs.firstObject.stringByDeletingLastPathComponent isEqualToString:downloads],
        @"where nothing can be written, it goes to Downloads");
    VladJob *own = convert(@[inside], @"docx", @"Texto 2026-12-23 17.24");
    expect(own.moved && [own.outputs.firstObject.lastPathComponent isEqualToString:@"Texto 2026-12-23 17.24.docx"],
        @"what has no place of its own goes to Downloads under its own name");
}

static void check_together(void) {
    printf("\nAT ONCE, AND STOPPED\n");
    NSString *home = folder(@"juntas");
    NSString *png = [home stringByAppendingPathComponent:@"a.png"], *wav = [home stringByAppendingPathComponent:@"a.wav"];
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-png/foto.png"] toPath:png error:nil];
    put_wav(wav, 3);
    __block int done = 0;
    NSMutableArray<VladJob *> *jobs = [NSMutableArray array];
    for (int i = 0; i < 12; i++) [jobs addObject:vlad_start(@[png], @"jpg", nil, nil, ^(VladJob *j) { done++; })];
    [jobs addObject:vlad_start(@[wav], @"m4a", nil, nil, ^(VladJob *j) { done++; })];
    [jobs addObject:vlad_start(@[png], @"pdf", nil, nil, ^(VladJob *j) { done++; })];
    pump(^{ return (BOOL)(done == 14); }, 60);
    NSMutableSet *made = [NSMutableSet set];
    BOOL all = YES;
    for (VladJob *job in jobs) {
        all = all && job.status == VLAD_DONE_ALL && job.outputs.count == 1;
        if (job.outputs.count) [made addObject:job.outputs.firstObject];
    }
    expect(done == 14 && all && made.count == 14, @"14 jobs at once, 12 after the same name: 14 different results");

    // Cancelled before it could end.
    NSString *big = [home stringByAppendingPathComponent:@"grande.txt"];
    NSMutableString *text = [NSMutableString string];
    for (int i = 0; i < 20000; i++) [text appendFormat:@"Renglón %d de un texto muy largo que da muchas páginas.\n", i];
    put(big, text);
    __block BOOL over = NO;
    VladJob *stopped = vlad_start(@[big], @"pdf", nil, nil, ^(VladJob *j) { over = YES; });
    pump(^{ return NO; }, 0.05);
    NSDate *asked = NSDate.date;
    [stopped cancel];
    pump(^{ return over; }, 30);
    expect(over && stopped.status == VLAD_DONE_CANCELLED && !stopped.outputs.count
        && ![disk fileExistsAtPath:[home stringByAppendingPathComponent:@"grande.pdf"]] && tidy(home),
        [NSString stringWithFormat:@"a cancelled job leaves nothing (stopped in %.2f s)", -asked.timeIntervalSinceNow]);
    NSString *song = [home stringByAppendingPathComponent:@"larga.wav"];
    put_wav(song, 240);
    over = NO;
    VladJob *sound = vlad_start(@[song], @"m4a", nil, nil, ^(VladJob *j) { over = YES; });
    pump(^{ return NO; }, 0.15);
    [sound cancel];
    pump(^{ return over; }, 30);
    expect(over && sound.status == VLAD_DONE_CANCELLED && tidy(home) && ![disk fileExistsAtPath:[home stringByAppendingPathComponent:@"larga.m4a"]],
        @"a cancelled sound leaves nothing");
    // Progress is told, and in few steps.
    __block int told = 0;
    __block double last = 0;
    __block BOOL rising = YES;
    over = NO;
    VladJob *whole = vlad_start(@[song], @"caf", nil, ^(VladJob *j, double part) {
        told++;
        rising = rising && part >= last;
        last = part;
    }, ^(VladJob *j) { over = YES; });
    pump(^{ return over; }, 60);
    expect(whole.status == VLAD_DONE_ALL && told >= 2 && told <= 40 && rising, [NSString stringWithFormat:@"progress came %d times, rising", told]);

    NSString *ffmpeg = vlad_tool(@"ffmpeg");
    if (!ffmpeg) return;
    // Long enough to be seen halfway, in both of its steps.
    NSString *film = [folder(@"avance") stringByAppendingPathComponent:@"largo.mkv"];
    tool(ffmpeg, @[@"-nostdin", @"-loglevel", @"error", @"-f", @"lavfi", @"-i", @"testsrc2=s=1280x720:r=30:d=40", @"-pix_fmt", @"yuv420p", film]);
    over = NO;
    last = 0;
    rising = YES;
    __block int colours = 0, frames = 0;
    VladJob *gif = vlad_start(@[film], @"gif", nil, ^(VladJob *j, double part) {
        if (part > 0 && part < 0.35) colours++;
        if (part > 0.36 && part < 1) frames++;
        rising = rising && part >= last;
        last = part;
    }, ^(VladJob *j) { over = YES; });
    pump(^{ return over; }, 90);
    expect(gif.status == VLAD_DONE_ALL && colours && frames && rising,
        [NSString stringWithFormat:@"a film to GIF says how it goes: %d times choosing colors, %d painting", colours, frames]);
}

// Stand-ins for the programs, to see how they are run without needing them.
static void check_programs(void) {
    printf("\nPROGRAMS ALREADY INSTALLED\n");
    NSString *bin = folder(@"bin"), *home = folder(@"programas");
    NSString *script = [NSString stringWithFormat:@"#!/bin/sh\nfor a in \"$@\"; do printf '%%s\\n' \"$a\"; done > '%@/args'\n"
        "out=''; dir=''; prev=''; src=''\nfor a in \"$@\"; do\n  [ \"$prev\" = -o ] && out=$a; [ \"$prev\" = --outdir ] && dir=$a; prev=$a; last=$a\ndone\n"
        "case \"$(basename \"$0\")\" in\n  pandoc) echo epub > \"$out\";;\n  soffice) mkdir -p \"$dir\"; b=$(basename \"$last\"); echo pdf > \"$dir/${b%%.*}.pdf\";;\n"
        "  ffmpeg) case \"$last\" in *.flac) exit 3;; *.m4a) echo \"Stream map '' matches no streams.\" >&2; exit 1;; *.webm) sleep 30;; esac; echo sound > \"$last\";;\nesac\n", home];
    for (NSString *name in @[@"ffmpeg", @"pandoc", @"soffice"]) {
        NSString *path = [bin stringByAppendingPathComponent:name];
        put(path, script);
        chmod(path.fileSystemRepresentation, 0700);
    }
    vlad_tool_dirs(@[bin]);
    expect(vlad_tools() == (VLAD_FFMPEG | VLAD_PANDOC | VLAD_OFFICE), @"found where they are looked for");
    NSString *wav = [home stringByAppendingPathComponent:@"$(touch PWNED) 'x' \"y\".wav"];
    put_wav(wav, 0.1);
    VladJob *mp3 = convert(@[wav], @"mp3", nil);
    NSArray *args = [text_of([home stringByAppendingPathComponent:@"args"]) componentsSeparatedByString:@"\n"];
    expect(mp3.status == VLAD_DONE_ALL && [args containsObject:wav] && [args containsObject:@"-protocol_whitelist"]
        && ![disk fileExistsAtPath:[home stringByAppendingPathComponent:@"PWNED"]], @"the file arrives as one argument, through no shell");
    VladJob *bad = convert(@[wav], @"flac", nil);
    expect(bad.status == VLAD_DONE_NONE && says(bad.failures.firstObject, @"ffmpeg no pudo") && tidy(home), @"a program that fails is told");
    NSString *mute = [home stringByAppendingPathComponent:@"mudo.mkv"];
    put(mute, @"x");
    VladJob *none = convert(@[mute], @"m4a", nil);
    expect(none.status == VLAD_DONE_NONE && says(none.failures.firstObject, @"No tiene audio"),
        [@"a film without sound says so: " stringByAppendingString:none.failures.firstObject ?: @""]);
    NSString *film = [home stringByAppendingPathComponent:@"f.mov"];
    [disk copyItemAtPath:[work stringByAppendingPathComponent:@"de-mov/clip.mov"] toPath:film error:nil];
    __block BOOL over = NO;
    VladJob *slow = vlad_start(@[film], @"webm", nil, nil, ^(VladJob *j) { over = YES; });
    pump(^{ return NO; }, 0.5);
    NSDate *asked = NSDate.date;
    [slow cancel];
    pump(^{ return over; }, 20);
    expect(over && slow.status == VLAD_DONE_CANCELLED && -asked.timeIntervalSinceNow < 5 && tidy(home),
        [NSString stringWithFormat:@"a program is stopped on cancel (%.2f s)", -asked.timeIntervalSinceNow]);
    VladJob *probe = [VladJob new];
    __block NSString *why = nil;
    over = NO;
    asked = NSDate.date;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        why = vlad_run(probe, @"/bin/sleep", @[@"30"], home, 1);
        over = YES;
    });
    pump(^{ return over; }, 20);
    expect(says(why, @"Tardó demasiado") && -asked.timeIntervalSinceNow < 5, @"and after its time is up");
    NSString *md = [home stringByAppendingPathComponent:@"libro.md"];
    put(md, @"# Hola\n");
    VladJob *epub = convert(@[md], @"epub", nil);
    args = [text_of([home stringByAppendingPathComponent:@"args"]) componentsSeparatedByString:@"\n"];
    expect(epub.status == VLAD_DONE_ALL && [args containsObject:@"--sandbox"] && [args containsObject:md], @"EPUB runs pandoc sandboxed");
    NSString *sheet = [home stringByAppendingPathComponent:@"hoja.pptx"];
    put(sheet, @"x");
    VladJob *office = convert(@[sheet], @"pdf+lo", nil);
    expect(office.status == VLAD_DONE_ALL && [office.outputs.firstObject.lastPathComponent isEqualToString:@"hoja.pdf"],
        @"LibreOffice's result lands under its name");
    vlad_tool_dirs(nil);
}

// A tiny disk of its own, to fill it. Never shown in the Finder.
static NSString *mount(NSString *kind, NSString *name) {
    NSString *image = [work stringByAppendingPathComponent:[name stringByAppendingString:@".dmg"]];
    NSString *at = folder(name);
    tool(@"/usr/bin/hdiutil", @[@"create", @"-quiet", @"-size", @"12m", @"-fs", kind, @"-volname", name, image]);
    tool(@"/usr/bin/hdiutil", @[@"attach", @"-quiet", @"-nobrowse", @"-noautoopen", @"-mountpoint", at, image]);
    struct stat inside, outside;
    stat(at.fileSystemRepresentation, &inside);
    stat(work.fileSystemRepresentation, &outside);
    return inside.st_dev != outside.st_dev ? at : nil;
}

static void check_disks(void) {
    printf("\nDISKS\n");
    NSString *volume = mount(@"HFS+", @"lleno");
    if (!volume) { printf("skip no disk image could be attached\n"); return; }
    NSString *picture = [volume stringByAppendingPathComponent:@"ruido.png"];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:700 pixelsHigh:700
        bitsPerSample:8 samplesPerPixel:3 hasAlpha:NO isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    arc4random_buf(rep.bitmapData, rep.bytesPerRow * 700);
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:picture atomically:NO];
    NSString *note = [volume stringByAppendingPathComponent:@"nota.txt"];
    put(note, SAID);
    NSString *wav = [volume stringByAppendingPathComponent:@"tono.wav"];
    put_wav(wav, 3);
    NSString *book = [volume stringByAppendingPathComponent:@"largo.txt"];
    // Words that do not repeat, so that no format can pack them small.
    NSMutableString *words = [NSMutableString string];
    while (words.length < 300000) [words appendFormat:@"%08x %08x\n", arc4random(), arc4random()];
    put(book, words);
    NSString *scan = [volume stringByAppendingPathComponent:@"hojas.tiff"];
    save_picture(scan, @"public.tiff", @[(__bridge id)rep.CGImage, (__bridge id)rep.CGImage], @{});
    // Filled to the brim, then a little given back.
    NSString *ballast = [volume stringByAppendingPathComponent:@"lastre"];
    int fd = open(ballast.fileSystemRepresentation, O_WRONLY | O_CREAT, 0600);
    static char zeros[1 << 16];
    while (write(fd, zeros, sizeof zeros) > 0) {}
    while (write(fd, zeros, 512) > 0) {}
    off_t length = lseek(fd, 0, SEEK_END);
    ftruncate(fd, length - 48 * 1024);
    close(fd);
    NSUInteger before = [disk contentsOfDirectoryAtPath:volume error:nil].count;
    for (NSArray *c in @[@[picture, @"bmp"], @[picture, @"tiff"], @[picture, @"jpg"], @[picture, @"pdf"], @[wav, @"caf"],
            @[scan, @"png"],
            @[book, @"pdf"], @[book, @"docx"], @[book, @"rtf"], @[book, @"html"], @[book, @"odt"], @[book, @"doc"], @[book, @"webarchive"], @[book, @"rtfd"]]) {
        VladJob *job = convert(@[c[0]], c[1], nil);
        expect(job.status == VLAD_DONE_NONE && says(job.failures.firstObject, @"espacio") && !job.outputs.count,
            [NSString stringWithFormat:@"full disk, %@ → %@: «%@»", [c[0] lastPathComponent], c[1], job.failures.firstObject ?: @"(converted!)"]);
    }
    int filler = open([volume stringByAppendingPathComponent:@"resto"].fileSystemRepresentation, O_WRONLY | O_CREAT, 0600);
    while (write(filler, zeros, 512) > 0) {}
    close(filler);
    VladJob *text = convert(@[note], @"docx", nil);
    expect(text.status == VLAD_DONE_NONE && says(text.failures.firstObject, @"espacio"),
        [NSString stringWithFormat:@"not a byte left, a document: «%@»", text.failures.firstObject ?: @"(converted!)"]);
    [disk removeItemAtPath:[volume stringByAppendingPathComponent:@"resto"] error:nil];
    // The system keeps a folder of its own on a volume it saved to.
    NSMutableArray *after = [[disk contentsOfDirectoryAtPath:volume error:nil] mutableCopy];
    [after removeObject:@".TemporaryItems"];
    expect(after.count == before && tidy(volume), [@"and no half file was left " stringByAppendingString:[after componentsJoinedByString:@" "]]);
    tool(@"/usr/bin/hdiutil", @[@"detach", @"-quiet", @"-force", volume]);

    // A disk that cannot move a file "only if the name is free".
    NSString *card = mount(@"ExFAT", @"tarjeta");
    if (!card) { printf("skip no ExFAT image could be attached\n"); return; }
    NSString *source = [card stringByAppendingPathComponent:@"nota.txt"];
    put(source, SAID);
    put([card stringByAppendingPathComponent:@"nota.pdf"], @"antes");
    VladJob *job = convert(@[source], @"pdf", nil);
    expect(job.status == VLAD_DONE_ALL && [job.outputs.firstObject.lastPathComponent isEqualToString:@"nota 2.pdf"]
        && [text_of([card stringByAppendingPathComponent:@"nota.pdf"]) isEqualToString:@"antes"],
        [@"on an ExFAT card, never over either " stringByAppendingString:job.failures.firstObject ?: @""]);
    tool(@"/usr/bin/hdiutil", @[@"detach", @"-quiet", @"-force", card]);
}

// What Blood does: choose, ask, convert and hear how it went.
NSMenu *vlad_menu_of(NSString *lines, id target);

static void check_bridge(void) {
    printf("\nTHE SIDE BLOOD TALKS TO\n");
    NSMenu *card = vlad_menu_of(@"1\tCopiar\n99\tConvertir a\n100\tPDF\t>\n101\tDOCX\t>\n0\t\n6\tBorrar\n", nil);
    NSMenuItem *to = card.numberOfItems == 4 ? card.itemArray[1] : nil;
    expect([to.title isEqualToString:@"Convertir a"] && to.submenu.numberOfItems == 2 && !to.action
        && to.submenu.itemArray[1].tag == 101 && card.itemArray[3].tag == 6, @"the formats hang from Convertir a in a card's menu");
    uint8_t out[4096];
    uint64_t n = vlad_targets(VLAD_FROM_TEXT, (const uint8_t *)"hola", 4, out, sizeof out);
    NSString *menu = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    expect([menu hasPrefix:@"pdf\tPDF\t"] && [menu containsString:@"\ndocx\tDOCX\t"] && ![menu containsString:@"txt\t"], @"a card of text is offered documents");
    NSString *words = @"## Canción\n\n**ñandú**";
    NSData *w = [words dataUsingEncoding:NSUTF8StringEncoding];
    NSData *named = [@"Texto 2026-12-23 09.05" dataUsingEncoding:NSUTF8StringEncoding];
    expect(vlad_select(VLAD_FROM_MARKDOWN, w.bytes, w.length, named.bytes, named.length) == 1, @"copied text is chosen");
    n = vlad_offer(out, sizeof out);
    NSString *offer = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    expect([offer hasPrefix:@"1\tTexto 2026-12-23 09.05\npdf\t"], @"it says what was chosen and what it can become");
    uint64_t news[3];
    while (vlad_heard(news, 3)) {}
    uint64_t job = vlad_convert((const uint8_t *)"docx", 4);
    __block uint64_t ended = 99;
    pump(^{
        uint64_t got[3];
        while (vlad_heard(got, 3)) if (got[0] == VLAD_CONVERTED && got[1] == job) ended = got[2];
        return (BOOL)(ended != 99);
    }, 60);
    n = vlad_convert_result(job, out, sizeof out);
    NSString *result = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    expect(ended == VLAD_DONE_ALL && [result isEqualToString:@"1\t1\tTexto 2026-12-23 09.05.docx\n\n"], [@"it ends in Downloads: " stringByAppendingString:result ?: @""]);
    NSString *made = [downloads stringByAppendingPathComponent:@"Texto 2026-12-23 09.05.docx"];
    n = vlad_convert_record(job, out, sizeof out);
    NSString *record = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    NSString *kept = [NSString stringWithFormat:@"MD\tDOCX\t1\tTexto 2026-12-23 09.05\t%@\n", made];
    expect([record isEqualToString:kept], [@"it is written down with its formats and where it is: " stringByAppendingString:record ?: @""]);
    out[0] = 7;
    expect(vlad_convert_record(job, out, 5) == n && out[0] == 7, @"without room for it, it says how much it takes and writes nothing");
    expect(says(words_of(made), @"Canción") && ![words_of(made) containsString:@"##"], @"Markdown of a card arrives formatted");

    // Quitting halfway: the copied text does not stay behind.
    NSSet *(^texts)(void) = ^{
        NSArray *all = [disk contentsOfDirectoryAtPath:NSTemporaryDirectory() error:nil];
        return [NSSet setWithArray:[all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH 'vlad-texto-'"]]];
    };
    NSSet *before = texts();
    NSMutableData *long_copy = [NSMutableData data];
    for (int i = 0; i < 20000; i++) [long_copy appendData:[@"Renglón de un texto copiado.\n" dataUsingEncoding:NSUTF8StringEncoding]];
    vlad_select(VLAD_FROM_TEXT, long_copy.bytes, long_copy.length, named.bytes, named.length);
    vlad_convert((const uint8_t *)"pdf", 3);
    vlad_convert_quit();
    NSMutableSet *left = [texts() mutableCopy];
    [left minusSet:before];
    expect(!left.count, @"quitting halfway leaves no copied text in temporary files");

    // Dropping files on the island.
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    NSView *other = [[NSView alloc] initWithFrame:view.frame];
    vlad_land_on(view);
    expect(object_getClass(view) != NSView.class && object_getClass(other) == NSView.class && !other.registeredDraggedTypes.count
        && [view.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL], @"only that view takes files");
}

@interface Drag : NSObject
@property id draggingSource;
@property NSPasteboard *draggingPasteboard;
@property NSPoint draggingLocation;
@end
@implementation Drag
@end

static BOOL island_yes(NSPoint p, CGFloat m) { return p.x < 50; }

static void check_drop(void) {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    vlad_land_on(view);
    vlad_land_inside = island_yes;
    NSPasteboard *board = [NSPasteboard pasteboardWithName:[@"vlad-drop-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    [board clearContents];
    [board writeObjects:@[[NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"de-png/foto.png"]],
        [NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"de-jpg/girada.jpg"]]]];
    Drag *drag = [Drag new];
    drag.draggingPasteboard = board;
    drag.draggingLocation = NSMakePoint(10, 10);
    uint64_t news[3];
    while (vlad_heard(news, 3)) {}
    id<NSDraggingDestination> to = (id)view;
    id<NSDraggingInfo> info = (id)drag;
    expect([to draggingEntered:info] == NSDragOperationCopy && vlad_heard(news, 3) && news[0] == VLAD_DROP_OVER && news[1] == 1,
        @"files over the island are welcomed, and Blood is told");
    expect([to draggingUpdated:info] == NSDragOperationCopy && !vlad_heard(news, 3), @"told once");
    drag.draggingLocation = NSMakePoint(80, 10);
    expect([to draggingUpdated:info] == NSDragOperationNone && vlad_heard(news, 3) && news[1] == 0 && ![to performDragOperation:info],
        @"the empty part of the window takes nothing");
    drag.draggingLocation = NSMakePoint(10, 10);
    drag.draggingSource = view;
    expect([to draggingEntered:info] == NSDragOperationNone && ![to performDragOperation:info] && !vlad_heard(news, 3),
        @"a card of Vlad's own dropped on the island does nothing");

    // How the island opens is kept, and nothing of it is done meanwhile.
    __block int done = 0;
    expect(!vlad_stage_keep(YES, 100, 30, ^{ done++; }), @"what lays the panel out is done as it comes");
    vlad_stage(1);
    expect(vlad_staged() && vlad_stage_keep(YES, 100, 30, ^{ done++; }) && vlad_stage_keep(NO, 0, 0, ^{ done++; }) && !done, @"or kept for when a picture is carried");
    vlad_stage(2);
    expect(!vlad_staged() && vlad_heard(news, 3) && news[0] == VLAD_SHOT && news[1] == VLAD_SHOT_BACK, @"if nobody waits for it any more, it is left as it was");
    double at = 0;
    for (int i = 0; i < 30; i++) at = vlad_stage_next(at, 1.0 / 60, YES, 24, 40);
    expect(fabs(at - 30) < 0.01 && vlad_stage_next(39, 1, YES, 24, 40) == 39, @"it opens at its pace and stays open");
    expect(vlad_stage_next(39, 1.0 / 60, NO, 24, 40) < 24 && vlad_stage_next(1, 1, NO, 24, 40) == 0, @"and closes without going over its bounce");

    // While it is carried, there is a place for it.
    NSString *shot = [work stringByAppendingPathComponent:@"de-png/foto.png"];
    NSPasteboardItem *card = [NSPasteboardItem new], *words = [NSPasteboardItem new];
    [card setString:[NSURL fileURLWithPath:shot].absoluteString forType:NSPasteboardTypeFileURL];
    [words setString:@"hola" forType:NSPasteboardTypeString];
    NSSize room = NSMakeSize(236, 46);
    expect(!vlad_landing_new(@[words], NO, room, 0, NO), @"a text of Vlad's has nowhere to land");
    NSView *landing = vlad_landing_new(@[card], YES, room, 0, NO);
    id<NSDraggingDestination> land = (id)landing;
    expect([land draggingEntered:info] == NSDragOperationNone && ![land performDragOperation:info] && !vlad_landing_take(landing),
        @"a card pulled from right under it is not dropped at once");
    [land draggingExited:info];
    expect([land draggingEntered:info] == NSDragOperationCopy && [land performDragOperation:info] && !vlad_heard(news, 3),
        @"an image of Vlad's is taken there, and told when the drag is over");
    expect(vlad_landing_take(landing) && vlad_heard(news, 3) && news[0] == VLAD_DROPPED && news[1] == 1, @"and it arrives as a drop");
    uint8_t mine[4096];
    uint64_t much = vlad_offer(mine, sizeof mine);
    NSString *can = [[NSString alloc] initWithBytes:mine length:much encoding:NSUTF8StringEncoding];
    expect([can hasPrefix:@"1\tfoto\n"] && [can containsString:@"\njpg\t"], @"and can be converted");
    drag.draggingSource = nil;
    expect([land draggingEntered:info] == NSDragOperationNone, @"what comes from other apps goes to the island");
    expect([to performDragOperation:info] && vlad_heard(news, 3) && news[0] == VLAD_DROPPED && news[1] == 2, @"a drop arrives");
    uint8_t out[4096];
    uint64_t n = vlad_offer(out, sizeof out);
    NSString *offer = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    expect([offer hasPrefix:@"2\tfoto.png\n"] && [offer containsString:@"\npdf1\tUn PDF\t"], @"and what was dropped is chosen");
    [board clearContents];
    [board setString:@"hola" forType:NSPasteboardTypeString];
    expect([to draggingEntered:info] == NSDragOperationNone, @"text dragged over it is not files");

    NSData *photo = [NSData dataWithContentsOfFile:[work stringByAppendingPathComponent:@"de-png/foto.png"]];
    [board setData:photo forType:NSPasteboardTypePNG];
    expect([to draggingEntered:info] == NSDragOperationNone, @"nor is the picture a spreadsheet adds to its text");
    [board clearContents];
    [board setData:photo forType:NSPasteboardTypePNG];
    [board setString:@"https://ejemplo.cl/foto.png" forType:NSPasteboardTypeString];
    while (vlad_heard(news, 3)) {}
    expect([to draggingEntered:info] == NSDragOperationCopy && [to performDragOperation:info], @"a photo of a web page, with no file, is taken");
    BOOL told = NO;
    while (vlad_heard(news, 3)) if (news[0] == VLAD_DROPPED && news[1] == 1) told = YES;
    n = vlad_offer(out, sizeof out);
    offer = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    expect(told && [offer hasPrefix:@"1\tIma"] && [offer containsString:@"\njpg\t"], @"and can be converted");

    // Vlad hears late of the press that began it, or before it is written down.
    NSInteger settled = board.changeCount;
    expect(!vlad_carries(board, settled), @"a window dragged carries nothing");
    [board clearContents];
    expect(!vlad_carries(board, settled), @"nothing is carried until it is written down");
    [board setString:[NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"de-png/foto.png"]].absoluteString forType:NSPasteboardTypeFileURL];
    expect(vlad_carries(board, settled), @"and then it is seen, in the same drag");
    [board releaseGlobally];
    vlad_land_inside = vlad_over;
}

// English is what Vlad speaks unless told otherwise; what a job said is read in
// the language of the moment.
static void check_tongues(void) {
    printf("\nBOTH LANGUAGES\n");
    NSString *home = folder(@"idiomas");
    vlad_tongue(0);
    NSString *note = [home stringByAppendingPathComponent:@"note.md"];
    put(note, @"# Hello\n");
    NSArray *said = [vlad_offers(@[note], 0) valueForKey:@"note"];
    expect([said containsObject:@"Basic formatting"] && [said containsObject:@"Text only"] && ![said containsObject:@"Solo el texto"],
        @"the notes of the formats are in English");
    NSArray *gone = @[[home stringByAppendingPathComponent:@"gone.txt"]];
    VladJob *missing = convert(gone, @"pdf", nil);
    expect(says(missing.failures.firstObject, @"The file is gone"), @"why it failed, in English");
    NSString *empty = [home stringByAppendingPathComponent:@"empty.txt"];
    put(empty, @"");
    VladJob *both = convert(@[gone[0], empty], @"pdf", nil);
    expect(both.failures.count == 2 && [both.failures[1] isEqualToString:@"empty.txt: The file is empty"],
        @"and with the name of the file when there are several");
    vlad_tongue(1);
    expect(says(missing.failures.firstObject, @"ya no está") && [both.failures[1] isEqualToString:@"empty.txt: El archivo está vacío"],
        @"the same job says it in Spanish after the change");
}

int main(void) {
    @autoreleasepool {
        disk = NSFileManager.defaultManager;
        // Its samples and what it looks for are in Spanish: see "check_tongues".
        vlad_tongue(1);
        work = NSProcessInfo.processInfo.environment[@"VLAD_WORK"];
        downloads = NSProcessInfo.processInfo.environment[@"VLAD_DOWNLOADS"];
        if (!work.length || !downloads.length) {
            fprintf(stderr, "set VLAD_WORK and VLAD_DOWNLOADS: see tools/check.sh\n");
            return 2;
        }
        work = work.stringByResolvingSymlinksInPath;
        downloads = folder(downloads.lastPathComponent);
        setenv("VLAD_DOWNLOADS", downloads.fileSystemRepresentation, 1);
        NSArray *samples = make_samples();
        every_pair(samples);
        NSMutableString *long_text = [NSMutableString stringWithFormat:@"%@\n", SAID];
        for (int i = 1; i <= 90; i++) [long_text appendFormat:@"Renglón número %d\n", i];
        check_pdfs(long_text);
        check_office();
        check_looks();
        check_privacy();
        check_bad();
        check_pages();
        check_names();
        check_together();
        check_programs();
        check_disks();
        check_bridge();
        check_drop();
        check_tongues();
        vlad_convert_quit();
    }
    printf("\n%d checks, %d failed\n", checks, failures);
    return failures != 0;
}
