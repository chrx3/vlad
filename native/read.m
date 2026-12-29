// What is written in an image: its words, each with its place, and its codes
// (QR and bars). All of it is read on this Mac.
//
// The first part only looks at an image: it keeps nothing and works on any
// thread. The rest is who does the looking for the history: a second Vlad with
// no window, "the reader", started when there is something to read and gone when
// there is not. Readying the model can leave a process unable to read ever
// again, and it takes over 100 MB: neither is left in the Vlad that stays.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <Vision/Vision.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

#import "vlad.h"

@implementation VladWordBox
@end
@implementation VladCodeBox
@end

// ---- looking at an image ----

typedef NSMutableArray<VladWordBox *> VladReadLine;

static VladWordBox *read_word(NSString *text, CGRect box) {
    VladWordBox *word = [VladWordBox new];
    word.text = text;
    word.box = box;
    return word;
}

// The lines in a piece of an image, nil if the model fails. "rough" is a simpler
// reader that is always ready and gets more letters wrong.
static NSArray<VladReadLine *> *read_piece(CGImageRef image, CGRect piece, BOOL spanish, BOOL rough) {
    CGImageRef cut = CGImageCreateWithImageInRect(image, piece);
    if (!cut) return nil;
    VNRecognizeTextRequest *read = [[VNRecognizeTextRequest alloc] init];
    read.recognitionLevel = rough ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
    // Both are read, and with them the rest of those written in our letters or in
    // Russian; the first one wins where they disagree. Chinese, Japanese, Korean
    // and Arabic have to be noticed. Measured: noticing them leaves these two as
    // they were, and takes no longer.
    read.recognitionLanguages = spanish ? @[@"es-ES", @"en-US"] : @[@"en-US", @"es-ES"];
    read.automaticallyDetectsLanguage = !rough;
    read.usesLanguageCorrection = YES;
    BOOL done = [[[VNImageRequestHandler alloc] initWithCGImage:cut options:@{}] performRequests:@[read] error:nil];
    CGImageRelease(cut);
    if (!done) return nil;
    NSCharacterSet *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    NSMutableArray<VladReadLine *> *lines = [NSMutableArray array];
    for (VNRecognizedTextObservation *seen in read.results) {
        VNRecognizedText *said = [seen topCandidates:1].firstObject;
        NSString *all = said.string;
        VladReadLine *line = [NSMutableArray array];
        for (NSUInteger at = 0; at < all.length;) {
            NSUInteger end = at;
            while (end < all.length && ![blank characterIsMember:[all characterAtIndex:end]]) end++;
            if (end > at) {
                NSRange range = NSMakeRange(at, end - at);
                CGRect b = ([said boundingBoxForRange:range error:nil] ?: seen).boundingBox;
                // From fractions of the piece that count upwards to fractions of
                // the whole image that count from its top.
                CGRect box = CGRectMake((piece.origin.x + b.origin.x * piece.size.width) / w,
                    (piece.origin.y + (1 - CGRectGetMaxY(b)) * piece.size.height) / h,
                    b.size.width * piece.size.width / w, b.size.height * piece.size.height / h);
                [line addObject:read_word([all substringWithRange:range], box)];
            }
            at = end + 1;
        }
        if (line.count) [lines addObject:line];
    }
    return lines;
}

// The system looks at an image as if it were small: past some 1,400 pixels a
// side it misses part of the text of a window, and all of it on a long page.
// Larger ones are read in pieces that share a border, and each word is kept by
// the piece its middle falls in.
typedef struct { size_t all, piece, border, count; } ReadSide;

static ReadSide read_side(size_t all, size_t piece, size_t border) {
    size_t step = piece - border;
    return (ReadSide){all, MIN(all, piece), border, all <= piece ? 1 : (all - border + step - 1) / step};
}

static CGFloat read_start(ReadSide s, size_t i) { return s.count < 2 ? 0 : floor((CGFloat)(s.all - s.piece) * i / (s.count - 1)); }

// Where a piece gives way to the next one: the middle of what they share.
static CGFloat read_seam(ReadSide s, size_t i) {
    if (i >= s.count) return s.all;
    return i ? (read_start(s, i) + read_start(s, i - 1) + s.piece) / 2 : 0;
}

static CGFloat read_shared(CGFloat a, CGFloat b, CGFloat c, CGFloat d) { return MIN(b, d) - MAX(a, c); }

// Whether a line goes on from another that a seam cut: at its height, and right
// after it. In pixels, as the sides of the image differ.
static BOOL read_follows(VladReadLine *first, VladReadLine *next, CGFloat w, CGFloat h) {
    CGRect a = first.lastObject.box, b = next.firstObject.box;
    CGFloat low = MIN(a.size.height, b.size.height) * h, gap = (b.origin.x - CGRectGetMaxX(a)) * w;
    return read_shared(CGRectGetMinY(a), CGRectGetMaxY(a), CGRectGetMinY(b), CGRectGetMaxY(b)) * h > low * 0.6
        && gap > -low && gap < low * 1.2;
}

// Whether most of a word is under another.
static BOOL read_covered(CGRect word, CGRect by) {
    CGRect both = CGRectIntersection(word, by);
    return !CGRectIsNull(both) && both.size.width * both.size.height > word.size.width * word.size.height * 0.5;
}

static CGRect read_around(VladReadLine *line) {
    CGRect all = CGRectNull;
    for (VladWordBox *word in line) all = CGRectUnion(all, word.box);
    return all;
}

// Adds the lines of one piece that are its own. Those of the pieces beside it
// start at "row": a line cut between them is made one again.
static void read_join(NSMutableArray<VladReadLine *> *lines, NSUInteger row, NSArray<VladReadLine *> *piece, CGRect own, CGFloat w, CGFloat h) {
    NSUInteger before = lines.count;
    // The middle of a word is not found twice at the same pixel: both pieces may
    // take one that is on a seam, and then the second gives way.
    CGRect takes = CGRectInset(own, -6, -4);
    for (VladReadLine *line in piece) {
        VladReadLine *kept = [NSMutableArray array];
        for (VladWordBox *word in line) {
            CGPoint middle = CGPointMake(CGRectGetMidX(word.box) * w, CGRectGetMidY(word.box) * h);
            if (!CGRectContainsPoint(takes, middle)) continue;
            BOOL had = NO;
            if (!CGRectContainsPoint(CGRectInset(own, 6, 4), middle)) {
                for (NSUInteger i = before; i-- > 0 && !had;) for (VladWordBox *other in lines[i]) had = had || read_covered(word.box, other.box);
            }
            if (!had) [kept addObject:word];
        }
        if (!kept.count) continue;
        VladReadLine *from = nil;
        for (NSUInteger i = row; i < before && !from; i++) if (read_follows(lines[i], kept, w, h)) from = lines[i];
        if (from) [from addObjectsFromArray:kept];
        else [lines addObject:kept];
    }
}

// A piece full of small text can come out as if it were blank. The simpler
// reader, which misses none and is quick to see that there is nothing, says
// whether that is so; if not, it is read again in two halves.
static NSArray<VladReadLine *> *read_surely(CGImageRef image, CGRect piece, BOOL spanish, BOOL rough) {
    NSArray<VladReadLine *> *lines = read_piece(image, piece, spanish, rough);
    if (!lines || lines.count || rough || piece.size.height < 600) return lines;
    NSArray<VladReadLine *> *simple = read_piece(image, piece, spanish, YES);
    if (simple.count < 3) return lines;
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image), half = floor(piece.size.height / 2);
    NSMutableArray<VladReadLine *> *both = [NSMutableArray array];
    for (int i = 0; i < 2; i++) {
        CGRect own = CGRectMake(piece.origin.x, piece.origin.y + i * half, piece.size.width, i ? piece.size.height - half : half);
        NSArray<VladReadLine *> *part = read_piece(image, CGRectIntersection(CGRectInset(own, 0, -65), piece), spanish, NO);
        if (!part) return nil;
        read_join(both, both.count, part, own, w, h);
    }
    return both.count ? both : simple;
}

// A line of the image read as a whole. What is taller than a border can be cut by
// every piece, so there it wins; the rest only counts where no piece saw a thing.
static void read_mend(NSMutableArray<VladReadLine *> *lines, VladReadLine *line, BOOL large) {
    CGRect box = read_around(line);
    if (!large) {
        // The boxes of two lines written close touch.
        CGRect middle = CGRectInset(box, 0, box.size.height * 0.35);
        for (VladReadLine *other in lines) for (VladWordBox *word in other) if (CGRectIntersectsRect(word.box, middle)) return;
    }
    NSUInteger place = NSNotFound;
    for (NSUInteger i = lines.count; i-- > 0;) {
        for (NSUInteger k = lines[i].count; k-- > 0;) if (read_covered(lines[i][k].box, box)) [lines[i] removeObjectAtIndex:k];
        if (!lines[i].count) {
            [lines removeObjectAtIndex:i];
            if (place != NSNotFound) place--;
        } else if (read_around(lines[i]).origin.y > box.origin.y) {
            place = i;
        }
    }
    [lines insertObject:line atIndex:MIN(place, lines.count)];
}

static NSArray<VladReadLine *> *read_lines(CGImageRef image, BOOL spanish, BOOL rough) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    ReadSide x = read_side(w, 1400, 240), y = read_side(h, 1200, 130);
    // The last one is the whole image, or the only one.
    size_t pieces = x.count * y.count, all = pieces > 1 ? pieces + 1 : 1;
    NSMutableArray *seen = [NSMutableArray array];
    for (size_t i = 0; i < all; i++) [seen addObject:NSNull.null];
    dispatch_apply(all, DISPATCH_APPLY_AUTO, ^(size_t i) {
        @autoreleasepool {
            CGRect piece = CGRectMake(0, 0, w, h);
            if (i < pieces) piece = CGRectMake(read_start(x, i % x.count), read_start(y, i / x.count), x.piece, y.piece);
            NSArray *lines = i < pieces ? read_surely(image, piece, spanish, rough) : read_piece(image, piece, spanish, rough);
            @synchronized (seen) { if (lines) seen[i] = lines; }
        }
    });
    if ([seen containsObject:NSNull.null]) return nil;
    if (pieces == 1) return seen[0];
    NSMutableArray<VladReadLine *> *lines = [NSMutableArray array];
    for (size_t j = 0; j < y.count; j++) {
        NSUInteger row = lines.count;
        for (size_t i = 0; i < x.count; i++) {
            CGFloat left = read_seam(x, i), top = read_seam(y, j);
            read_join(lines, row, seen[j * x.count + i], CGRectMake(left, top, read_seam(x, i + 1) - left, read_seam(y, j + 1) - top), w, h);
        }
    }
    for (VladReadLine *line in seen[pieces]) read_mend(lines, line, read_around(line).size.height * h > y.border * 0.8);
    return lines;
}

// A band of the screen is low and wide, and someone waits for it: it is read in
// one go. Measured: it gets as many words right as in pieces, two in a hundred up
// or down, in less than half the time. Past some 3,840 pixels across it misses
// much of it, and those are still read in pieces.
// If next to nothing comes out, the simpler reader says whether that is so.
static NSArray<VladReadLine *> *read_band(CGImageRef image, BOOL spanish) {
    CGRect all = CGRectMake(0, 0, CGImageGetWidth(image), CGImageGetHeight(image));
    if (all.size.width > 3840) return read_lines(image, spanish, NO);
    NSArray<VladReadLine *> *lines = read_piece(image, all, spanish, NO);
    if (!lines || lines.count > 3 || read_piece(image, all, spanish, YES).count < lines.count + 3) return lines;
    return read_lines(image, spanish, NO);
}

static NSArray<VladWordBox *> *read_words(NSArray<VladReadLine *> *lines) {
    if (!lines) return nil;
    NSMutableArray<VladWordBox *> *words = [NSMutableArray array];
    for (NSUInteger i = 0; i < lines.count; i++) {
        for (VladWordBox *word in lines[i]) {
            word.line = (NSInteger)i;
            [words addObject:word];
        }
    }
    return words;
}

// With less there is no letter, and the system takes it for a failure.
static BOOL read_tiny(CGImageRef image) { return CGImageGetWidth(image) < 8 || CGImageGetHeight(image) < 8; }

NSArray<VladWordBox *> *vlad_words_in(CGImageRef image, BOOL spanish, BOOL *rough) {
    if (rough) *rough = NO;
    if (!image || read_tiny(image)) return @[];
    NSArray<VladReadLine *> *lines = read_lines(image, spanish, NO);
    if (!lines && rough) {
        *rough = YES;
        lines = read_lines(image, spanish, YES);
    }
    return read_words(lines);
}

NSArray<VladCodeBox *> *vlad_codes_in(CGImageRef image) {
    if (!image || read_tiny(image)) return @[];
    VNDetectBarcodesRequest *look = [[VNDetectBarcodesRequest alloc] init];
    // Those people meet. The simplest kinds of bars are left out: they have no
    // check of their own, and the grain of a photo passes for one.
    NSMutableArray *known = [NSMutableArray arrayWithArray:@[
        VNBarcodeSymbologyQR, VNBarcodeSymbologyMicroQR, VNBarcodeSymbologyAztec, VNBarcodeSymbologyDataMatrix, VNBarcodeSymbologyPDF417,
        VNBarcodeSymbologyEAN13, VNBarcodeSymbologyEAN8, VNBarcodeSymbologyUPCE, VNBarcodeSymbologyCode128, VNBarcodeSymbologyITF14,
    ]];
    NSArray *can = [look supportedSymbologiesAndReturnError:nil];
    if (can) [known filterUsingPredicate:[NSPredicate predicateWithFormat:@"SELF IN %@", can]];
    look.symbologies = known;
    if (![[[VNImageRequestHandler alloc] initWithCGImage:image options:@{}] performRequests:@[look] error:nil]) return @[];
    NSMutableArray<VladCodeBox *> *codes = [NSMutableArray array];
    NSMutableSet *had = [NSMutableSet set];
    for (VNBarcodeObservation *seen in look.results) {
        NSString *text = seen.payloadStringValue;
        if (!text.length || [had containsObject:text]) continue;
        [had addObject:text];
        VladCodeBox *code = [VladCodeBox new];
        code.text = text;
        CGRect b = seen.boundingBox;
        code.box = CGRectMake(b.origin.x, 1 - CGRectGetMaxY(b), b.size.width, b.size.height);
        [codes addObject:code];
    }
    [codes sortUsingComparator:^(VladCodeBox *a, VladCodeBox *b) {
        return a.box.origin.y == b.box.origin.y ? [@(a.box.origin.x) compare:@(b.box.origin.x)] : [@(a.box.origin.y) compare:@(b.box.origin.y)];
    }];
    return codes;
}

NSString *vlad_text_of(NSArray<VladWordBox *> *words) {
    NSMutableString *text = [NSMutableString string];
    NSInteger line = -1;
    for (VladWordBox *word in words) {
        if (line >= 0) [text appendString:word.line == line ? @" " : @"\n"];
        [text appendString:word.text];
        line = word.line;
    }
    return text;
}

// ---- what goes between the reader and Vlad ----

@interface VladSeen : NSObject
@property(copy) NSArray<VladWordBox *> *words;
@property(copy) NSArray<VladCodeBox *> *codes;
@end
@implementation VladSeen
@end

static CGImageRef read_open(NSString *file) CF_RETURNS_RETAINED {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], NULL);
    if (!from) return NULL;
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    // One that says it is turned is read as it is seen.
    BOOL turned = [about[(id)kCGImagePropertyOrientation] intValue] > 1;
    NSUInteger longest = MAX([about[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue], [about[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue]);
    CGImageRef image = turned ? CGImageSourceCreateThumbnailAtIndex(from, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(longest),
    }) : CGImageSourceCreateImageAtIndex(from, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES});
    CFRelease(from);
    return image;
}

// A few words to read when there is nothing else: it readies the model, which
// after a new build takes the system a minute or two.
static CGImageRef read_sample(void) CF_RETURNS_RETAINED {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:320 pixelsHigh:80 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSColor.whiteColor set];
    NSRectFill(NSMakeRect(0, 0, 320, 80));
    [@"Vlad 2026" drawAtPoint:NSMakePoint(20, 20) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:30]}];
    [NSGraphicsContext restoreGraphicsState];
    return CGImageRetain(rep.CGImage);
}

static BOOL read_works(void) {
    CGImageRef sample = read_sample();
    BOOL works = vlad_words_in(sample, NO, NULL) != nil;
    CGImageRelease(sample);
    return works;
}

// What is in a file, and how it went: see VLAD_NOTHING and the rest. An empty
// name is the sample. With "simply" only the simpler reader is used; a "band" is
// a part of the screen, of a size to be read in one go, and only for its words.
static VladSeen *read_file(NSString *file, BOOL spanish, BOOL simply, BOOL band, uint64_t *how) {
    if (!file.length) {
        *how = read_works() ? VLAD_FOUND : VLAD_NOT_NOW;
        return nil;
    }
    CGImageRef image = read_open(file);
    if (!image) {
        *how = VLAD_UNREADABLE;
        return nil;
    }
    VladSeen *seen = [VladSeen new];
    if (read_tiny(image) || !(simply || band)) seen.words = vlad_words_in(image, spanish, NULL);
    else seen.words = read_words(simply ? read_lines(image, spanish, YES) : read_band(image, spanish));
    // Either the model or this image: the sample tells which.
    if (!seen.words) *how = !simply && read_works() ? VLAD_UNREADABLE : VLAD_NOT_NOW;
    else if (!band) seen.codes = vlad_codes_in(image);
    CGImageRelease(image);
    if (!seen.words) return nil;
    *how = seen.words.count || seen.codes.count ? VLAD_FOUND : VLAD_NOTHING;
    return seen;
}

static NSArray *read_flat(CGRect box) { return @[@(box.origin.x), @(box.origin.y), @(box.size.width), @(box.size.height)]; }
static CGRect read_box(NSArray<NSNumber *> *four) {
    return four.count == 4 ? CGRectMake(four[0].doubleValue, four[1].doubleValue, four[2].doubleValue, four[3].doubleValue) : CGRectZero;
}

static NSData *read_packed(uint64_t job, uint64_t how, VladSeen *seen) {
    NSMutableArray *words = [NSMutableArray array], *codes = [NSMutableArray array];
    for (VladWordBox *word in seen.words) [words addObject:@[word.text, @(word.line), read_flat(word.box)]];
    for (VladCodeBox *code in seen.codes) [codes addObject:@[code.text, read_flat(code.box)]];
    NSDictionary *all = @{@"job": @(job), @"how": @(how), @"seen": @(seen != nil), @"words": words, @"codes": codes};
    return [NSPropertyListSerialization dataWithPropertyList:all format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
}

static VladSeen *read_unpacked(NSData *data, uint64_t *job, uint64_t *how) {
    NSDictionary *all = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
    if (![all isKindOfClass:NSDictionary.class]) return nil;
    *job = [all[@"job"] unsignedLongLongValue];
    *how = [all[@"how"] unsignedLongLongValue];
    if (![all[@"seen"] boolValue]) return nil;
    NSMutableArray *words = [NSMutableArray array], *codes = [NSMutableArray array];
    for (NSArray *each in all[@"words"]) {
        VladWordBox *word = read_word(each[0], read_box(each[2]));
        word.line = [each[1] integerValue];
        [words addObject:word];
    }
    for (NSArray *each in all[@"codes"]) {
        VladCodeBox *code = [VladCodeBox new];
        code.text = each[0];
        code.box = read_box(each[1]);
        [codes addObject:code];
    }
    VladSeen *seen = [VladSeen new];
    seen.words = words;
    seen.codes = codes;
    return seen;
}

static BOOL read_write(int to, const void *bytes, size_t n) {
    for (const char *at = bytes; n;) {
        ssize_t wrote = write(to, at, n);
        if (wrote < 0 && errno == EINTR) continue;
        if (wrote <= 0) return NO;
        at += wrote;
        n -= (size_t)wrote;
    }
    return YES;
}

// ---- the reader ----

// What it does instead of being Vlad: a line for each image comes in, "job, in a
// hurry, in Spanish, a band, file" with tabs in between, and what is in it goes
// out. It ends when nobody is on the other side.
uint64_t vlad_reader(void) {
    // Whatever the system writes by itself would get into the answers.
    int out = dup(STDOUT_FILENO), none = open("/dev/null", O_WRONLY);
    dup2(none, STDOUT_FILENO);
    signal(SIGPIPE, SIG_IGN);
    dispatch_queue_t calm = dispatch_queue_create("vlad.reader.calm",
        dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_BACKGROUND, 0));
    dispatch_queue_t door = dispatch_queue_create("vlad.reader.door", DISPATCH_QUEUE_SERIAL);
    char *line = NULL;
    size_t room = 0;
    for (ssize_t n; (n = getline(&line, &room, stdin)) > 0;) {
        @autoreleasepool {
            if (line[n - 1] == '\n') n--;
            NSArray<NSString *> *part = [vlad_string((const uint8_t *)line, (size_t)n) componentsSeparatedByString:@"\t"];
            if (part.count != 5) continue;
            uint64_t job = strtoull(part[0].UTF8String, NULL, 10);
            BOOL hurry = part[1].boolValue, spanish = part[2].boolValue, band = part[3].boolValue;
            // What someone waits for does not queue behind what nobody does.
            dispatch_async(hurry ? dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0) : calm, ^{
                @autoreleasepool {
                    uint64_t how = VLAD_NOT_NOW;
                    VladSeen *seen = read_file(part[4], spanish, NO, band, &how);
                    NSData *answer = read_packed(job, how, seen);
                    uint32_t size = (uint32_t)answer.length;
                    dispatch_sync(door, ^{
                        if (!read_write(out, &size, sizeof size) || !read_write(out, answer.bytes, size)) _exit(0);
                    });
                }
            });
        }
    }
    // Even halfway through one.
    _exit(0);
}

// ---- who asks it ----

@interface VladReadJob : NSObject
@property(copy) NSString *file;
@property BOOL hurry, band;
@property int goes;
@property(copy) void (^done)(VladSeen *seen, uint64_t how);
@end
@implementation VladReadJob
@end

// All of this is only touched in "read_desk".
static NSTask *read_child;
static int read_in = -1;
static dispatch_source_t read_out;
static NSMutableDictionary<NSNumber *, VladReadJob *> *read_jobs;
static uint64_t read_last;
// Vlad itself can be the reader; what checks it, or paints its pictures, reads
// for itself.
static _Atomic BOOL read_apart;

// In seconds: how long it stays with nothing to read, and the most that a
// reading takes. Readying the model on a very busy Mac has taken over five
// minutes, and seeing off the reader halfway starts all over again.
static const double READ_LINGER = 20, READ_MOST = 900;

static dispatch_queue_t read_desk(void) {
    static dispatch_queue_t desk;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        desk = dispatch_queue_create("vlad.reading", DISPATCH_QUEUE_SERIAL);
        read_jobs = [NSMutableDictionary dictionary];
    });
    return desk;
}

static void read_send(NSNumber *number);

static void read_finish(NSNumber *number, VladSeen *seen, uint64_t how) {
    VladReadJob *job = read_jobs[number];
    if (!job) return;
    [read_jobs removeObjectForKey:number];
    if (how != VLAD_NOT_NOW || !job.hurry) {
        job.done(seen, how);
        return;
    }
    // Someone is waiting: better with some letter wrong than nothing at all.
    BOOL spanish = vlad_in_spanish();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            uint64_t again = VLAD_NOT_NOW;
            VladSeen *simple = read_file(job.file, spanish, YES, job.band, &again);
            job.done(simple, again == VLAD_FOUND ? VLAD_ROUGHLY : again);
        }
    });
}

static void read_let_go(void) {
    if (read_out) dispatch_source_cancel(read_out);
    read_out = nil;
    if (read_in >= 0) close(read_in);
    read_in = -1;
    read_child = nil;
}

// The reader is gone, or it can no longer read: another one gets a second go at
// what was left. "fault" is that the image itself brought it down.
static void read_over(BOOL fault) {
    if (read_child.running) kill(read_child.processIdentifier, SIGKILL);
    read_let_go();
    for (NSNumber *number in [read_jobs.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (read_jobs[number].goes < 2) read_send(number);
        else read_finish(number, nil, fault ? VLAD_UNREADABLE : VLAD_NOT_NOW);
    }
}

static void read_answer(NSData *data) {
    uint64_t job = 0, how = VLAD_NOT_NOW;
    VladSeen *seen = read_unpacked(data, &job, &how);
    if (!read_jobs[@(job)]) return;
    // From here on it would say the same of everything.
    if (how == VLAD_NOT_NOW) read_over(NO);
    else read_finish(@(job), seen, how);
    if (read_jobs.count) return;
    uint64_t last = read_last;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(READ_LINGER * NSEC_PER_SEC)), read_desk(), ^{
        // With its door closed it leaves by itself.
        if (!read_jobs.count && read_last == last) read_let_go();
    });
}

static BOOL read_start_child(void) {
    NSPipe *in = [NSPipe pipe], *out = [NSPipe pipe];
    NSTask *child = [NSTask new];
    child.executableURL = NSBundle.mainBundle.executableURL;
    NSMutableDictionary *with = [NSProcessInfo.processInfo.environment mutableCopy];
    with[@"VLAD_READER"] = @"1";
    child.environment = with;
    child.standardInput = in;
    child.standardOutput = out;
    child.standardError = NSFileHandle.fileHandleWithNullDevice;
    // It is over when it has nothing more to say and is gone, in any order.
    // Waiting for it here instead can last forever.
    __block BOOL quiet = NO, gone = NO;
    __block int why = 0;
    void (^over)(void) = ^{
        // Those are asked for from outside, as when there is no memory left.
        if (quiet && gone && read_child == child) read_over(why && why != SIGKILL && why != SIGTERM);
    };
    child.terminationHandler = ^(NSTask *it) {
        int signal = it.terminationReason == NSTaskTerminationReasonUncaughtSignal ? it.terminationStatus : 0;
        it.terminationHandler = nil;
        dispatch_async(read_desk(), ^{
            gone = YES;
            why = signal;
            over();
        });
    };
    if (!in || !out || ![child launchAndReturnError:nil]) return NO;
    read_child = child;
    read_in = dup(in.fileHandleForWriting.fileDescriptor);
    fcntl(read_in, F_SETFD, FD_CLOEXEC);
    fcntl(read_in, F_SETNOSIGPIPE, 1);
    [in.fileHandleForWriting closeFile];
    int from = dup(out.fileHandleForReading.fileDescriptor);
    fcntl(from, F_SETFD, FD_CLOEXEC);
    fcntl(from, F_SETFL, O_NONBLOCK);
    NSMutableData *had = [NSMutableData data];
    read_out = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)from, 0, read_desk());
    dispatch_source_set_cancel_handler(read_out, ^{ close(from); });
    dispatch_source_set_event_handler(read_out, ^{
        @autoreleasepool {
            char some[65536];
            ssize_t n;
            while ((n = read(from, some, sizeof some)) > 0) [had appendBytes:some length:(NSUInteger)n];
            BOOL end = !n;
            uint32_t size;
            while (read_child == child && had.length >= sizeof size) {
                [had getBytes:&size length:sizeof size];
                if (had.length < sizeof size + size) break;
                NSData *answer = [had subdataWithRange:NSMakeRange(sizeof size, size)];
                [had replaceBytesInRange:NSMakeRange(0, sizeof size + size) withBytes:NULL length:0];
                read_answer(answer);
            }
            if (!end || read_child != child) return;
            dispatch_source_cancel(read_out);
            quiet = YES;
            over();
        }
    });
    dispatch_resume(read_out);
    return YES;
}

static void read_send(NSNumber *number) {
    VladReadJob *job = read_jobs[number];
    int go = ++job.goes;
    if (!read_child && !read_start_child()) {
        read_finish(number, nil, VLAD_NOT_NOW);
        return;
    }
    NSString *line = [NSString stringWithFormat:@"%@\t%d\t%d\t%d\t%@\n", number, job.hurry, vlad_in_spanish(), job.band, job.file];
    NSData *bytes = [line dataUsingEncoding:NSUTF8StringEncoding];
    // If nobody takes it, the end of the reader is about to be told.
    (void)read_write(read_in, bytes.bytes, bytes.length);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(READ_MOST * NSEC_PER_SEC)), read_desk(), ^{
        if (read_jobs[number] && read_jobs[number].goes == go) read_over(NO);
    });
}

// Looks at a file away from here and says what is in it, on any thread. In a
// hurry there is always an answer, if only a rough one.
static void read_look(NSString *file, BOOL hurry, BOOL band, void (^done)(VladSeen *seen, uint64_t how)) {
    if (!read_apart) {
        BOOL spanish = vlad_in_spanish();
        dispatch_async(dispatch_get_global_queue(hurry ? QOS_CLASS_USER_INITIATED : QOS_CLASS_BACKGROUND, 0), ^{
            @autoreleasepool {
                uint64_t how = VLAD_NOT_NOW;
                VladSeen *seen = read_file(file, spanish, NO, band, &how);
                if (how == VLAD_NOT_NOW && hurry) {
                    seen = read_file(file, spanish, YES, band, &how);
                    if (how == VLAD_FOUND) how = VLAD_ROUGHLY;
                }
                done(seen, how);
            }
        });
        return;
    }
    dispatch_async(read_desk(), ^{
        VladReadJob *job = [VladReadJob new];
        job.file = file;
        job.hurry = hurry;
        job.band = band;
        job.done = done;
        NSNumber *number = @(++read_last);
        read_jobs[number] = job;
        read_send(number);
    });
}

// The same, waiting for it.
static VladSeen *read_now(NSString *file, BOOL band) {
    __block VladSeen *found = nil;
    dispatch_semaphore_t wait = dispatch_semaphore_create(0);
    read_look(file, YES, band, ^(VladSeen *seen, uint64_t how) {
        (void)how;
        found = seen;
        dispatch_semaphore_signal(wait);
    });
    dispatch_semaphore_wait(wait, DISPATCH_TIME_FOREVER);
    return found;
}

NSString *vlad_ocr(NSString *path) {
    VladSeen *seen = read_now(path, NO);
    return seen ? vlad_text_of(seen.words) : nil;
}

static NSString *const READ_NAME = @"vlad-read-";

static VladSeen *read_picture(CGImageRef image, BOOL band) {
    if (!image) return nil;
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@%d-%@", READ_NAME, getpid(), NSUUID.UUID.UUIDString]];
    NSData *tiff = [[[NSBitmapImageRep alloc] initWithCGImage:image] TIFFRepresentation];
    // For nobody else, and gone as soon as it is read.
    if (![NSFileManager.defaultManager createFileAtPath:file contents:tiff attributes:@{NSFilePosixPermissions: @0600}]) return nil;
    VladSeen *seen = read_now(file, band);
    unlink(file.fileSystemRepresentation);
    return seen;
}

NSArray<VladWordBox *> *vlad_words_soon(CGImageRef image) { return read_picture(image, NO).words; }
NSArray<VladWordBox *> *vlad_words_of_band(CGImageRef image) { return read_picture(image, YES).words; }

// The same, with what its codes say: the reader reads both at once.
NSArray<VladWordBox *> *vlad_seen_soon(CGImageRef image, NSArray<VladCodeBox *> *__autoreleasing *codes) {
    VladSeen *seen = read_picture(image, NO);
    if (codes) *codes = seen.codes;
    return seen.words;
}

// ---- for Blood ----

// When the next one of those nobody waits for may be read, and how many times in
// a row it could not be.
static CFTimeInterval read_from;
static int read_failed;

// What was read and not yet taken, by the id of its copy.
static NSMutableDictionary<NSNumber *, VladSeen *> *read_ready;

// Blood asks again when it is woken.
static void read_rest(double seconds) {
    read_from = CACurrentMediaTime() + seconds;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ vlad_poke(); });
}

// Called once, when Vlad starts: from here on it can be its own reader. Nothing
// is read in the first seconds, which are for whoever is waiting for the island.
uint64_t vlad_read_start(void) {
    read_apart = YES;
    read_rest(6);
    // What was being read when Vlad was last cut short.
    NSString *folder = NSTemporaryDirectory();
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
        if ([name hasPrefix:READ_NAME]) unlink([folder stringByAppendingPathComponent:name].fileSystemRepresentation);
    }
    for (NSNotificationName name in @[NSProcessInfoPowerStateDidChangeNotification, NSProcessInfoThermalStateDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { (void)note; vlad_poke(); }];
    }
    return 1;
}

static BOOL read_may(void) {
    NSProcessInfo *mac = NSProcessInfo.processInfo;
    return CACurrentMediaTime() >= read_from && !mac.lowPowerModeEnabled && mac.thermalState < NSProcessInfoThermalStateSerious;
}

// Asks for what is in the image of a copy; VLAD_SEEN says when it is there. With
// no path, only readies the model. Unless someone waits for it ("hurry") it can
// say no: too soon, no battery to spare, or a Mac that is too hot.
uint64_t vlad_read_ask(uint64_t id, const uint8_t *path, size_t n, uint64_t hurry) {
    @autoreleasepool {
        if (!hurry && !read_may()) return 0;
        read_look(vlad_string(path, n), hurry != 0, NO, ^(VladSeen *seen, uint64_t how) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!read_ready) read_ready = [NSMutableDictionary dictionary];
                if (seen) read_ready[@(id)] = seen;
                // One at a time and with air in between; and if the model fails,
                // longer and longer.
                read_failed = how == VLAD_NOT_NOW ? read_failed + 1 : how == VLAD_ROUGHLY ? read_failed : 0;
                if (!hurry) read_rest(read_failed ? 120 * pow(5, MIN(read_failed, 3) - 1) : 0.4);
                vlad_tell(VLAD_SEEN, id, how);
            });
        });
        return 1;
    }
}

// What was read, a line for each thing: "w, line, x, y, width, height, word" in
// ten-thousandths of the image, and "c, what a code says" with its tabs and line
// breaks escaped as in the log. Says how much it takes; whole, it is let go of.
uint64_t vlad_read_take(uint64_t id, uint8_t *out, size_t cap) {
    @autoreleasepool {
        VladSeen *seen = read_ready[@(id)];
        NSMutableString *all = [NSMutableString string];
        for (VladWordBox *word in seen.words) {
            CGRect b = word.box;
            int four[4] = {(int)round(b.origin.x * 10000), (int)round(b.origin.y * 10000), (int)round(b.size.width * 10000), (int)round(b.size.height * 10000)};
            for (int i = 0; i < 4; i++) four[i] = MAX(0, MIN(10000, four[i]));
            [all appendFormat:@"w\t%ld\t%d\t%d\t%d\t%d\t%@\n", (long)word.line, four[0], four[1], four[2], four[3], word.text];
        }
        for (VladCodeBox *code in seen.codes) {
            NSString *text = code.text;
            for (NSArray *pair in @[@[@"\\", @"\\\\"], @[@"\t", @"\\t"], @[@"\n", @"\\n"], @[@"\r", @"\\r"]]) {
                text = [text stringByReplacingOccurrencesOfString:pair[0] withString:pair[1]];
            }
            [all appendFormat:@"c\t%@\n", text];
        }
        NSData *bytes = [all dataUsingEncoding:NSUTF8StringEncoding];
        if (out && cap >= bytes.length) {
            memcpy(out, bytes.bytes, bytes.length);
            [read_ready removeObjectForKey:@(id)];
        }
        return bytes.length;
    }
}

// Puts a text on the clipboard that came out of an image: like any other copy,
// it goes to the history as well.
uint64_t vlad_give(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *what = vlad_string(text, n);
        if (!what.length) return 0;
        vlad_keep_text(what, vlad_changes());
        return 1;
    }
}
