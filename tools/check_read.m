// Checks what is read in the images (native/read.m): the words and where they
// are, the codes, and the reader that does it away from Vlad, which here is this
// same program. The images are drawn here, in a folder of its own; nothing is
// opened nor copied. Right after building it, the system takes a minute or two
// to ready the model.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#include <libproc.h>
#include <signal.h>
#include <stdint.h>
#include <sys/resource.h>

#import "vlad.h"

uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_read_start(void);
uint64_t vlad_read_ask(uint64_t id, const uint8_t *path, size_t n, uint64_t hurry);
uint64_t vlad_read_take(uint64_t id, uint8_t *out, size_t cap);
NSURL *vlad_address(NSString *text);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    fflush(stdout);
    if (!ok) failed++;
}

static double now_ms(void) { return NSProcessInfo.processInfo.systemUptime * 1000; }
static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }
static double cpu_ms(int who) {
    struct rusage u;
    getrusage(who, &u);
    return (u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1000.0 + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1000.0;
}

// ---- images ----

static CGImageRef draw(CGFloat w, CGFloat h, void (^ink)(CGContextRef c)) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, (size_t)w, (size_t)h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    // From the top left, as it is read.
    CGContextTranslateCTM(c, 0, h);
    CGContextScaleCTM(c, 1, -1);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
    [NSColor.whiteColor set];
    NSRectFill(NSMakeRect(0, 0, w, h));
    ink(c);
    [NSGraphicsContext restoreGraphicsState];
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

static void put(NSString *text, CGFloat x, CGFloat y, CGFloat wide, CGFloat size) {
    [text drawInRect:NSMakeRect(x, y, wide, 10000) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:size], NSForegroundColorAttributeName: NSColor.blackColor}];
}

static void put_code(CGContextRef c, NSString *kind, NSString *says, CGRect at) {
    CIFilter *made = [CIFilter filterWithName:kind];
    [made setValue:[says dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    CIImage *small = made.outputImage;
    CGImageRef image = [[CIContext context] createCGImage:small fromRect:small.extent];
    CGContextSaveGState(c);
    CGContextSetInterpolationQuality(c, kCGInterpolationNone);
    // Upright: the page counts from the top.
    CGContextTranslateCTM(c, 0, CGRectGetMaxY(at) + CGRectGetMinY(at));
    CGContextScaleCTM(c, 1, -1);
    CGContextDrawImage(c, at, image);
    CGContextRestoreGState(c);
    CGImageRelease(image);
}

static NSString *work;

static NSString *save(CGImageRef image, NSString *name, CFStringRef kind, int turned) {
    NSString *file = [work stringByAppendingPathComponent:name];
    CGImageDestinationRef to = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], kind, 1, NULL);
    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyOrientation: @(turned)});
    CGImageDestinationFinalize(to);
    CFRelease(to);
    return file;
}

// ---- the words ----

static VladWordBox *word_in(NSArray<VladWordBox *> *words, NSString *text) {
    for (VladWordBox *word in words) if ([word.text isEqualToString:text]) return word;
    return nil;
}

static NSUInteger place_of(NSArray<VladWordBox *> *words, NSString *text) {
    VladWordBox *word = word_in(words, text);
    return word ? [words indexOfObject:word] : NSNotFound;
}

static void words(void) {
    CGImageRef page = draw(1200, 700, ^(CGContextRef c) {
        (void)c;
        put(@"Noticias del domingo", 40, 20, 800, 34);
        put(@"La primera columna habla del clima de mañana en la costa, con lluvias débiles y viento del sur que no pasará de treinta kilómetros.", 40, 90, 480, 22);
        put(@"The second column is about the football match, which ended in a draw after ninety minutes without a single goal.", 640, 90, 480, 22);
    });
    BOOL rough = YES;
    NSArray<VladWordBox *> *seen = vlad_words_in(page, YES, &rough);
    check(seen && !rough, "the good reader can be used");
    VladWordBox *first = word_in(seen, @"Noticias"), *last = word_in(seen, @"domingo");
    check(first && last && first.line == last.line, "the words of a line are on the same one");
    check(first && fabs(first.box.origin.x * 1200 - 41) < 8 && first.box.origin.y * 700 > 14 && CGRectGetMaxY(first.box) * 700 < 70
        && fabs(first.box.size.width * 1200 - 140) < 25, "each one is where it is written");
    check(first && last && CGRectGetMaxX(first.box) < last.box.origin.x, "and none is on another");
    NSUInteger here = place_of(seen, @"kilómetros."), there = place_of(seen, @"second");
    check(here != NSNotFound && there != NSNotFound && here < there, "a column is read whole before the next one");
    check(word_in(seen, @"mañana") && word_in(seen, @"débiles") && word_in(seen, @"football"), "accents are read, and both languages");
    NSString *text = vlad_text_of(seen);
    check([text hasPrefix:@"Noticias del domingo\nLa primera columna"], "as a text, each line is on its own");
    CGImageRelease(page);

    // Neither of them: noticed, with the interface in either language.
    for (NSArray<NSString *> *one in @[@[@"隐私与安全性设置", @"会议将于明天上午九点开始"], @[@"プライバシーの設定", @"会議は明日の午前九時に始まります"],
             @[@"개인정보 보호 및 보안", @"오늘은 날씨가 좋아서"], @[@"Настройки", @"Встреча начнётся завтра"], @[@"Configurações", @"A reunião começará amanhã"]]) {
        page = draw(700, 200, ^(CGContextRef c) {
            (void)c;
            put(one[0], 40, 30, 600, 30);
            put(one[1], 40, 100, 600, 30);
        });
        for (int spanish = 0; spanish < 2; spanish++) {
            NSString *said = vlad_text_of(vlad_words_in(page, spanish, NULL));
            check([said containsString:one[0]], [NSString stringWithFormat:@"other languages are read: %@", one[0]].UTF8String);
        }
        CGImageRelease(page);
    }

    page = draw(400, 300, ^(CGContextRef c) { (void)c; });
    check(vlad_words_in(page, NO, NULL).count == 0 && vlad_words_in(page, NO, NULL), "a blank image has no text, and is no failure");
    check(vlad_codes_in(page).count == 0, "nor codes");
    CGImageRelease(page);
    page = draw(3, 3, ^(CGContextRef c) { (void)c; });
    check(vlad_words_in(page, NO, NULL) && !vlad_words_in(page, NO, NULL).count, "nor has one of three pixels");
    CGImageRelease(page);
    check(vlad_words_in(NULL, NO, NULL).count == 0 && vlad_codes_in(NULL).count == 0, "none at all is no problem");
}

// The system alone misses most of these: they are read in pieces.
static void large(void) {
    const int rows = 150;
    CGImageRef page = draw(2600, 5000, ^(CGContextRef c) {
        (void)c;
        for (int i = 0; i < rows; i++) {
            put([NSString stringWithFormat:@"Fila %d: el pedido número %d quedó listo para despacho en la bodega del puerto, según consta en la guía %d firmada por la persona a cargo", 100 + i, 10007 * (i + 1) % 89991 + 10000, 5003 * (i + 1) % 8999 + 1000],
                40, 20 + i * 33, 2500, 24);
        }
    });
    double from = now_ms();
    NSArray<VladWordBox *> *seen = vlad_words_in(page, YES, NULL);
    printf("     2600x5000, %d lines: %.0f ms\n", rows, now_ms() - from);
    int whole = 0, ordered = 0, twice = 0;
    NSInteger before = -1;
    for (int i = 0; i < rows; i++) {
        NSString *order = [NSString stringWithFormat:@"%d", 10007 * (i + 1) % 89991 + 10000], *guide = [NSString stringWithFormat:@"%d", 5003 * (i + 1) % 8999 + 1000];
        VladWordBox *a = word_in(seen, order), *b = nil;
        int times = 0;
        for (VladWordBox *word in seen) {
            if ([word.text isEqualToString:order]) times++;
            if (a && word.line == a.line && [word.text isEqualToString:guide]) b = word;
        }
        whole += a && b;
        twice += times > 1;
        if (a && a.line > before) ordered++;
        if (a) before = a.line;
    }
    printf("     %d whole, %d in order, %d twice\n", whole, ordered, twice);
    check(whole >= rows - 3, "a large image is read to the end, with its lines in one piece");
    check(ordered >= rows - 3, "from top to bottom");
    check(!twice, "and nothing is read twice where two pieces meet");
    CGImageRelease(page);

    // Taller than what two pieces share: only the whole image has it complete.
    page = draw(3000, 2600, ^(CGContextRef c) {
        (void)c;
        put(@"ENORME", 300, 700, 2600, 520);
        put(@"una nota chica debajo", 320, 2300, 1500, 30);
    });
    seen = vlad_words_in(page, YES, NULL);
    check(word_in(seen, @"ENORME") && word_in(seen, @"chica"), "a huge word and a tiny one are both read");
    CGImageRelease(page);
}

static void codes(NSString *file) {
    CGImageRef page = draw(1000, 900, ^(CGContextRef c) {
        put_code(c, @"CIQRCodeGenerator", @"https://ejemplo.cl/menu?mesa=4", CGRectMake(40, 60, 300, 300));
        put_code(c, @"CIQRCodeGenerator", @"WIFI:S:Casa;T:WPA;P:se\tcreta;;", CGRectMake(560, 60, 300, 300));
        put_code(c, @"CICode128BarcodeGenerator", @"AB-1234567", CGRectMake(40, 520, 500, 120));
        put_code(c, @"CIQRCodeGenerator", @"https://ejemplo.cl/menu?mesa=4", CGRectMake(620, 520, 250, 250));
    });
    NSArray<VladCodeBox *> *seen = vlad_codes_in(page);
    check(seen.count == 3, "each code is found, and a repeated one counts once");
    NSMutableSet *all = [NSMutableSet set];
    for (VladCodeBox *code in seen) [all addObject:code.text];
    check([all isEqualToSet:[NSSet setWithArray:@[@"https://ejemplo.cl/menu?mesa=4", @"WIFI:S:Casa;T:WPA;P:se\tcreta;;", @"AB-1234567"]]], "it says what each one says");
    for (VladCodeBox *code in seen) {
        if ([code.text hasPrefix:@"AB"]) check(CGRectIntersectsRect(code.box, CGRectMake(0.04, 520 / 900.0, 0.5, 120 / 900.0)) && code.box.origin.y > 0.5, "and where it is");
    }
    save(page, file, CFSTR("public.png"), 1);
    CGImageRelease(page);
    for (NSString *no in @[@"javascript:alert(1)", @"JavaScript:alert(1)", @"file:///etc/passwd", @"vbscript:x", @"data:text/html,x", @"ftp://x.cl", @"vlad://x", @"tel:123", @"smb://x", @"x", @""]) {
        if (vlad_address(no)) check(NO, no.UTF8String);
    }
    check(vlad_address(@"https://ejemplo.cl") && vlad_address(@"HTTP://ejemplo.cl") && vlad_address(@"mailto:a@b.cl"), "only the web and the mail can be opened");
}

// ---- the reader ----

static uint64_t ask(uint64_t id, NSString *file, BOOL hurry) {
    NSData *path = [file dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_read_ask(id, path.bytes, path.length, hurry);
}

// Until the news about a copy, and how it went; 99 if there is none.
static uint64_t wait_for(uint64_t id, double seconds) {
    double until = now_ms() + seconds * 1000;
    while (now_ms() < until) {
        uint64_t news[3];
        while (vlad_heard(news, 3)) if (news[0] == VLAD_SEEN && news[1] == id) return news[2];
        pump(0.01);
    }
    return 99;
}

static NSString *take(uint64_t id) {
    size_t n = vlad_read_take(id, NULL, 0);
    NSMutableData *data = [NSMutableData dataWithLength:n];
    vlad_read_take(id, data.mutableBytes, n);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

// The readers that are running, or were not seen off.
static NSArray<NSNumber *> *readers(void) {
    pid_t pids[256];
    int n = proc_listchildpids(getpid(), pids, sizeof pids);
    NSMutableArray *all = [NSMutableArray array];
    for (int i = 0; i < n; i++) [all addObject:@(pids[i])];
    return all;
}

static double wait_ready(void) {
    double from = now_ms();
    // It lets the first seconds go by; then the model takes what it takes.
    check(!ask(0, @"", NO), "in the first seconds nothing is read");
    while (now_ms() - from < 20000 && !ask(0, @"", NO)) pump(0.1);
    uint64_t how = wait_for(0, 600);
    check(how == VLAD_FOUND, "the model is readied with nothing to read");
    return now_ms() - from;
}

static void reading(NSString *file) {
    double from = now_ms();
    check(ask(7, file, YES) && wait_for(7, 60) == VLAD_FOUND, "the reader reads an image");
    printf("     through the reader, warm: %.0f ms\n", now_ms() - from);
    NSString *all = take(7);
    check([all containsString:@"c\thttps://ejemplo.cl/menu?mesa=4\n"] && [all containsString:@"P:se\\tcreta"], "and its codes arrive, with their tabs written apart");
    check(!take(7).length, "taken once, it is let go of");
    check(readers().count == 1, "it is a single process");

    CGImageRef page = draw(500, 160, ^(CGContextRef c) { (void)c; put(@"Hola ñandú\nAdiós", 30, 20, 460, 40); });
    NSString *hello = save(page, @"hola.png", CFSTR("public.png"), 1);
    // As a phone keeps it: lying down, with a note that says which way is up.
    CGImageRef lying = draw(160, 500, ^(CGContextRef c) {
        CGContextTranslateCTM(c, 0, 500);
        CGContextRotateCTM(c, -M_PI_2);
        put(@"Hola ñandú\nAdiós", 30, 20, 460, 40);
    });
    NSString *turned = save(lying, @"turned.png", CFSTR("public.png"), 6);
    // Pictures of the screen come as TIFF, and a name can be wrong.
    NSString *shot = save(page, @"shot.tiff", CFSTR("public.tiff"), 1), *misnamed = save(page, @"misnamed.png", CFSTR("public.jpeg"), 1);
    check([vlad_text_of(vlad_words_soon(page)) isEqualToString:@"Hola ñandú\nAdiós"] && !vlad_words_soon(NULL), "a picture that is in no file is read as well");
    NSString *mine = [NSString stringWithFormat:@"vlad-read-%d-", getpid()];
    BOOL left = NO;
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:NSTemporaryDirectory() error:nil]) left = left || [name hasPrefix:mine];
    check(!left, "and nothing of it is left");
    CGImageRelease(page);
    CGImageRelease(lying);
    check(ask(8, hello, YES) && wait_for(8, 60) == VLAD_FOUND, "another one");
    NSArray<NSString *> *lines = [take(8) componentsSeparatedByString:@"\n"];
    NSArray<NSString *> *second = lines.count > 2 ? [lines[1] componentsSeparatedByString:@"\t"] : nil, *third = lines.count > 2 ? [lines[2] componentsSeparatedByString:@"\t"] : nil;
    check(second.count == 7 && [second[0] isEqualToString:@"w"] && [second[1] isEqualToString:@"0"] && [second[6] isEqualToString:@"ñandú"] && [third[1] isEqualToString:@"1"], "a word is a line with its place");
    check([vlad_ocr(hello) isEqualToString:@"Hola ñandú\nAdiós"], "its text comes whole, line by line");
    check([vlad_ocr(turned) isEqualToString:@"Hola ñandú\nAdiós"], "and that of an image kept on its side");
    check([vlad_ocr(shot) isEqualToString:@"Hola ñandú\nAdiós"] && [vlad_ocr(misnamed) isEqualToString:@"Hola ñandú\nAdiós"],
        "an image is known by what it holds, not by its name");

    NSString *broken = [work stringByAppendingPathComponent:@"broken.png"];
    [@"this is no image" writeToFile:broken atomically:NO encoding:NSUTF8StringEncoding error:nil];
    check(ask(9, broken, YES) && wait_for(9, 60) == VLAD_UNREADABLE, "what is not an image is told apart, not tried forever");
    check(ask(9, [work stringByAppendingPathComponent:@"none.png"], YES) && wait_for(9, 60) == VLAD_UNREADABLE, "nor what is gone");
    check(!vlad_ocr(broken), "and has no text");

    // One in the background, then the next: one at a time, with air in between.
    pump(0.6);
    check(ask(10, hello, NO) && wait_for(10, 120) == VLAD_FOUND, "one is read in the background");
    check(!ask(11, hello, NO), "the next waits a moment");
    pump(0.6);
    check(ask(11, hello, NO) && wait_for(11, 120) == VLAD_FOUND, "and then goes");
}

// What the next reader does wrong, once; or every one, with "always" and "leaves".
static void spoil(NSString *how) { [how writeToFile:[work stringByAppendingPathComponent:@"spoil"] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }

static void mishaps(void) {
    NSString *hello = [work stringByAppendingPathComponent:@"hola.png"];
    for (NSString *how in @[@"dies", @"sick"]) {
        for (NSNumber *one in readers()) kill(one.intValue, SIGKILL);
        pump(0.5);
        check(!readers().count, "a reader that is gone leaves nothing behind");
        spoil(how);
        check(ask(20, hello, YES) && wait_for(20, 120) == VLAD_FOUND && [take(20) containsString:@"ñandú"],
            [how isEqualToString:@"dies"] ? "if the reader dies, another one finishes its work" : "and if it can no longer read, too");
    }
    for (NSNumber *one in readers()) kill(one.intValue, SIGKILL);
    pump(0.5);
    // It brings down every reader that looks at it.
    spoil(@"always");
    check(ask(21, hello, YES) && wait_for(21, 120) == VLAD_UNREADABLE, "an image that brings the reader down twice is left alone");
    // None of them stays long enough: several times, as the end of one could be missed.
    spoil(@"leaves");
    int heard = 0;
    for (int i = 0; i < 40; i++) if (ask(23, hello, YES) && wait_for(23, 30) == VLAD_ROUGHLY) heard++;
    check(heard == 40, "with no reader that lasts, whoever waits always gets a simpler reading");
    [NSFileManager.defaultManager removeItemAtPath:[work stringByAppendingPathComponent:@"spoil"] error:nil];
    check(ask(22, hello, YES) && wait_for(22, 120) == VLAD_FOUND, "and the rest are still read");
}

// Instead of the reader, as asked for by "spoil".
static void misbehave(void) {
    NSString *mark = [NSProcessInfo.processInfo.environment[@"CHECK_WORK"] stringByAppendingPathComponent:@"spoil"];
    NSString *how = [NSString stringWithContentsOfFile:mark encoding:NSUTF8StringEncoding error:nil];
    if (!how) return;
    if (![@[@"always", @"leaves"] containsObject:how]) [NSFileManager.defaultManager removeItemAtPath:mark error:nil];
    char line[4096];
    if (!fgets(line, sizeof line, stdin)) _exit(0);
    if ([how isEqualToString:@"leaves"]) raise(SIGKILL);
    if (![how isEqualToString:@"sick"]) raise(SIGABRT);
    NSData *no = [NSPropertyListSerialization dataWithPropertyList:@{@"job": @(strtoull(line, NULL, 10)), @"how": @(VLAD_NOT_NOW)} format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    uint32_t size = (uint32_t)no.length;
    fwrite(&size, sizeof size, 1, stdout);
    fwrite(no.bytes, 1, size, stdout);
    fflush(stdout);
    // It stays: it is Vlad who has to see it off.
    while (fgets(line, sizeof line, stdin)) {}
    _exit(0);
}

int main(void) {
    @autoreleasepool {
        if (getenv("VLAD_READER")) {
            misbehave();
            return (int)vlad_reader();
        }
        work = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        [NSFileManager.defaultManager createDirectoryAtPath:work withIntermediateDirectories:YES attributes:nil error:nil];
        setenv("CHECK_WORK", work.fileSystemRepresentation, 1);
        vlad_tongue(1);
        vlad_read_start();
        printf("     the model, from the start: %.1f s\n", wait_ready() / 1000);
        words();
        large();
        NSString *file = [work stringByAppendingPathComponent:@"codes.png"];
        codes(@"codes.png");
        reading(file);
        mishaps();
        // Idle: with nothing to read the reader goes, and nothing else runs.
        double mine = cpu_ms(RUSAGE_SELF);
        pump(23);
        double spent = cpu_ms(RUSAGE_SELF) - mine;
        printf("     idle: %.1f ms of CPU in 23 s\n", spent);
        check(!readers().count, "with nothing to read the reader leaves");
        check(spent < 60, "and at rest nothing runs");
        [NSFileManager.defaultManager removeItemAtPath:work error:nil];
    }
    printf("%s\n", failed ? "read: FAILED" : "read: ok");
    return failed ? 1 : 0;
}
