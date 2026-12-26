// Checks the native side of the history against a private pasteboard, without
// opening anything: see tools/check.sh. It never touches the general one.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#include <poll.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/stat.h>

#import "vlad.h"

uint64_t vlad_home(uint8_t *out, size_t cap);
int32_t vlad_watch(void);
uint64_t vlad_next(uint64_t *info, size_t n, uint8_t *app, size_t cap);
uint64_t vlad_text(uint8_t *out, size_t cap);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_ignore(const uint8_t *list, size_t n);
uint64_t vlad_since(uint64_t stamp);
uint64_t vlad_now(void);
uint64_t vlad_pause(uint64_t on);
uint64_t vlad_put(uint64_t kind, const uint8_t *text, size_t n);
uint64_t vlad_drag_ready(const uint8_t *folder, size_t n);
void vlad_free_keys(NSMenu *bar);
uint64_t vlad_thumb_ask(const uint8_t *small, size_t n, const uint8_t *whole, size_t m, uint64_t needed, uint64_t w, uint64_t h, float scale);
uint64_t vlad_thumb_take(const uint8_t *small, size_t n, uint64_t w, uint64_t h, float scale, uint8_t *out, size_t cap);
uint64_t vlad_thumb_forget(void);

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

// Long enough for the timer that looks at the pasteboard, and the image queue.
static void wait_a_look(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
}

typedef struct { uint64_t count, kind, bytes, stamp; char who[512]; } Taken;

// Takes everything that is waiting; keeps the last one.
static Taken take(void) {
    Taken t = {0};
    uint64_t info[7];
    uint8_t who[512] = {0};
    while (vlad_next(info, 7, who, sizeof who - 1)) {
        t.count++;
        t.kind = info[0];
        t.bytes = info[1];
        t.stamp = info[4];
        memset(t.who, 0, sizeof t.who);
        memcpy(t.who, who, info[6]);
    }
    return t;
}

static NSPasteboard *board;

static void put_text(NSString *text) {
    [board clearContents];
    [board setString:text forType:NSPasteboardTypeString];
}

static void put_data(NSData *data, NSPasteboardType type) {
    [board clearContents];
    [board setData:data forType:type];
}

// A plain image, this wide and half as tall.
static void paint(NSString *file, size_t wide, NSColor *colour) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, wide, wide / 2, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextSetFillColorWithColor(to, colour.CGColor);
    CGContextFillRect(to, CGRectMake(0, 0, wide, wide / 2));
    CGImageRef image = CGBitmapContextCreateImage(to);
    [[[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:NO];
    CGImageRelease(image);
    CGContextRelease(to);
    CGColorSpaceRelease(space);
}

static uint64_t ask(NSString *small, NSString *whole, uint64_t needed, uint64_t side) {
    return vlad_thumb_ask((const uint8_t *)small.UTF8String, strlen(small.UTF8String), (const uint8_t *)whole.UTF8String,
        strlen(whole.UTF8String), needed, side, side, 1);
}

static uint64_t take_thumb(NSString *small, uint64_t side, uint8_t *out, size_t cap) {
    return vlad_thumb_take((const uint8_t *)small.UTF8String, strlen(small.UTF8String), side, side, 1, out, cap);
}

static NSUInteger files_in(NSString *home, NSString *folder) {
    return [NSFileManager.defaultManager contentsOfDirectoryAtPath:[home stringByAppendingPathComponent:folder] error:nil].count;
}

static NSData *a_png(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:30
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

// The pixels of an image in the colours of another, from the top.
static NSData *pixels(CGImageRef image, CGColorSpaceRef space) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    NSMutableData *out = [NSMutableData dataWithLength:w * h * 4];
    CGContextRef to = CGBitmapContextCreate(out.mutableBytes, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(to, CGRectMake(0, 0, w, h), image);
    CGContextRelease(to);
    return out;
}

// A file as the system's tool leaves it, of a whole Retina screen. Nothing of the
// real one is taken.
static void reads_a_shot(void) {
    size_t w = 3456, h = 2234;
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    for (size_t y = 0; y < h; y += 31) for (size_t x = 0; x < w; x += 47) {
        CGContextSetRGBFillColor(to, (x * 7 % 255) / 255.0, (y * 5 % 255) / 255.0, ((x + y) % 255) / 255.0, 1);
        CGContextFillRect(to, CGRectMake(x, y, 47, 31));
    }
    CGImageRef screen = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".tiff"]];
    CGImageDestinationRef out = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], CFSTR("public.tiff"), 1, NULL);
    CGImageDestinationAddImage(out, screen, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyDPIWidth: @144, (id)kCGImagePropertyDPIHeight: @144});
    CGImageDestinationFinalize(out);
    CFRelease(out);
    __block NSData *kept;
    __block BOOL first = NO, light = NO;
    __block double flies = 0;
    CFTimeInterval began = CACurrentMediaTime();
    BOOL there = vlad_shot_read(file, ^(CGImageRef seen) {
        flies = CACurrentMediaTime() - began;
        first = !kept;
        light = seen && CGImageGetWidth(seen) == VLAD_FLIES && CGImageGetHeight(seen) == 1939;
    }, ^(NSData *png) { kept = png; });
    printf("     a whole screen flies %.0f ms after it is taken, and its copy is there after %.0f ms\n", flies * 1000, (CACurrentMediaTime() - began) * 1000);
    expect(there && first && light, "a picture of the screen flies before its copy is made, with no more pixels than it takes");
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)(kept ?: NSData.data), NULL);
    CGImageRef back = CGImageSourceCreateImageAtIndex(from, 0, NULL);
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    expect([(__bridge NSString *)CGImageSourceGetType(from) isEqualToString:@"public.png"] && back && [pixels(back, space) isEqual:pixels(screen, space)], "its copy is a PNG with every pixel as it was");
    NSString *colours = back ? CFBridgingRelease(CGColorSpaceCopyName(CGImageGetColorSpace(back))) : nil;
    expect([colours isEqualToString:(__bridge NSString *)kCGColorSpaceDisplayP3] && fabs([about[(id)kCGImagePropertyDPIWidth] doubleValue] - 144) < 1, "in the colours of its screen, and as large as it was seen on it");
    CFRelease(from);
    CGImageRelease(back);
    CGImageRelease(screen);
    CGColorSpaceRelease(space);
    [@"nothing" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    __block int called = 0;
    BOOL broken = vlad_shot_read(file, ^(CGImageRef seen) { called++; }, ^(NSData *png) { called++; });
    [NSFileManager.defaultManager removeItemAtPath:file error:nil];
    expect(!broken && !vlad_shot_read(file, ^(CGImageRef seen) { called++; }, ^(NSData *png) { called++; }) && !called, "with no picture in it, or no file, it says so");
}

int main(void) {
    @autoreleasepool {
        NSString *name = NSProcessInfo.processInfo.environment[@"VLAD_BOARD"];
        NSString *home = NSProcessInfo.processInfo.environment[@"VLAD_HOME"];
        if (!name.length || !home.length) {
            fprintf(stderr, "set VLAD_BOARD and VLAD_HOME: see tools/check.sh\n");
            return 2;
        }
        board = [NSPasteboard pasteboardWithName:name];
        put_text(@"already there");
        uint8_t path[2048];
        expect(vlad_home(path, sizeof path) > 0, "the history has a folder");
        int32_t copies = vlad_watch();
        expect(copies >= 0, "watching the private pasteboard");
        // And so before the welcome can be answered: see "first_step".
        expect(take().count == 1, "what was already on the clipboard arrives at once");

        put_text(@"");
        wait_a_look();
        expect(take().count == 0, "an empty text is not kept");
        put_text(@" \n\t  ");
        wait_a_look();
        expect(take().count == 0, "blanks are not kept");

        put_text(@"hola");
        wait_a_look();
        Taken t = take();
        NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
        NSString *bundle = front.bundleIdentifier ?: @"";
        expect(t.count == 1 && t.kind == VLAD_TEXT && t.bytes == 4, "a text is kept");
        expect(bundle.length && [[@(t.who) componentsSeparatedByString:@"\t"].lastObject isEqualToString:bundle],
            "it says which app it came from");

        NSData *list = [[bundle stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        vlad_ignore(list.bytes, list.length);
        put_text(@"una clave muy secreta");
        wait_a_look();
        expect(take().count == 0, "nothing of an ignored app is kept: text");
        put_data(a_png(), NSPasteboardTypePNG);
        wait_a_look();
        expect(take().count == 0 && files_in(home, @"images") == 0 && files_in(home, @"small") == 0
            && files_in(home, @"texts") == 0, "nor an image, and no file is left behind");
        vlad_ignore(NULL, 0);
        wait_a_look();
        expect(take().count == 0, "taking it off the list does not bring back what was skipped");

        [board clearContents];
        [board setString:@"clave" forType:NSPasteboardTypeString];
        [board setData:NSData.data forType:@"org.nspasteboard.ConcealedType"];
        wait_a_look();
        expect(take().count == 0, "what is marked as secret is not kept");

        put_data([@"this is not a picture" dataUsingEncoding:NSUTF8StringEncoding], NSPasteboardTypePNG);
        wait_a_look();
        expect(take().count == 0 && files_in(home, @"images") == 0, "a broken image is not kept, and nothing is left");

        put_data(a_png(), NSPasteboardTypePNG);
        wait_a_look();
        t = take();
        expect(t.count == 1 && t.kind == VLAD_IMAGE && files_in(home, @"images") == 1, "a good image is kept");

        // Pictures of the screen. None is taken here: only what comes of one.
        CGFloat tall = NSMaxY(NSScreen.screens.firstObject.frame);
        NSArray *area = vlad_shot_args(NSMakeRect(10, tall - 220, 300, 200), 0, @"/x.tiff"), *one = vlad_shot_args(NSZeroRect, 77, @"/x.tiff");
        expect([area isEqual:(@[@"-x", @"-t", @"tiff", @"-R", @"10,20,300,200", @"/x.tiff"])], "an area is taken from the top left, without a sound");
        expect([one isEqual:(@[@"-x", @"-t", @"tiff", @"-o", @"-l77", @"/x.tiff"])], "a window goes alone, without its shadow");
        expect(!vlad_shoot(@"lock") && !vlad_shoot(@""), "nothing else is a picture");
        reads_a_shot();
        NSPasteboardItem *held = vlad_shot_item(a_png(), 1766600000000);
        NSString *file = [NSURL URLWithString:[held stringForType:NSPasteboardTypeFileURL]].path;
        expect([[NSData dataWithContentsOfFile:file] isEqual:a_png()] && [file hasPrefix:[home stringByAppendingPathComponent:@"arrastre/1766600000000/"]],
            "dragged from the notch, it has a file where its card would leave it");
        expect([file.lastPathComponent hasSuffix:@" 2025-12-24 18.13.png"], "with a name that can be read");
        vlad_keep_shot(a_png());
        wait_a_look();
        t = take();
        expect(t.count == 1 && t.kind == VLAD_IMAGE, "a picture of the screen is kept, once");
        expect([@(t.who) hasSuffix:@"\tcom.apple.screenshot.launcher"], "and it says it is one");
        expect([board dataForType:NSPasteboardTypePNG].length > 0, "it is on the clipboard too");

        // 200 at once: many of them share their millisecond.
        uint64_t info[7], last = 0, seen = 0;
        uint8_t who[512];
        BOOL rising = YES;
        uint64_t before = vlad_now();
        for (int i = 0; i < 200; i++) vlad_keep_text([NSString stringWithFormat:@"copia %d", i], -1);
        uint64_t took = vlad_now() - before;
        while (vlad_next(info, 7, who, sizeof who)) {
            rising = rising && info[4] > last;
            last = info[4];
            seen++;
        }
        expect(seen == 200 && rising && took < 1000, "200 copies within a second, each with its own stamp");

        // The history already has a later stamp: the clock went back.
        uint64_t ahead = vlad_now() + 3600000;
        vlad_since(ahead);
        put_text(@"after the clock went back");
        wait_a_look();
        t = take();
        expect(t.count == 1 && t.stamp > ahead, "a clock gone back does not reuse a name");

        NSMutableString *huge = [NSMutableString stringWithString:@"0123456789"];
        while (huge.length < 50000000) [huge appendString:huge];
        put_text(huge);
        wait_a_look();
        t = take();
        expect(t.count == 1 && t.bytes == huge.length, "a text of tens of megabytes arrives whole");

        uint64_t news[3] = {0};
        while (vlad_heard(news, 3)) {}
        NSString *images = [home stringByAppendingPathComponent:@"images"];
        chmod(images.fileSystemRepresentation, 0500);
        NSBitmapImageRep *other = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:12 pixelsHigh:12
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        put_data([other representationUsingType:NSBitmapImageFileTypePNG properties:@{}], NSPasteboardTypePNG);
        wait_a_look();
        chmod(images.fileSystemRepresentation, 0700);
        expect(take().count == 0 && vlad_heard(news, 3) && news[0] == VLAD_UNSAVED,
            "an image that cannot be saved is told, not kept");

        // Copied while paused and not looked at yet when listening starts again.
        take();
        vlad_pause(1);
        put_text(@"copied while paused");
        vlad_pause(0);
        wait_a_look();
        expect(take().count == 0, "what was copied while paused is not taken afterwards");

        NSData *files = [@"/bin/ls\n\n/bin/no-such-file" dataUsingEncoding:NSUTF8StringEncoding];
        expect(vlad_put(VLAD_FILES, files.bytes, files.length), "files with a line break in a name do not kill it");
        expect([board readObjectsForClasses:@[NSURL.class] options:nil].count == 1, "and the one that is gone is left out");
        NSData *gone = [@"/bin/no-such-file" dataUsingEncoding:NSUTF8StringEncoding];
        NSInteger count = board.changeCount;
        expect(!vlad_put(VLAD_FILES, gone.bytes, gone.length) && board.changeCount == count, "files that are gone are not copied, and leave the clipboard as it was");

        // A path dropped a week ago and dragged again today.
        NSFileManager *disk = NSFileManager.defaultManager;
        NSString *source = [home stringByAppendingPathComponent:@"images/source.png"];
        NSString *named = [home stringByAppendingPathComponent:@"arrastre/1/a.png"];
        [a_png() writeToFile:source atomically:NO];
        vlad_named(source, named);
        [disk setAttributes:@{NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:-8 * 86400]}
            ofItemAtPath:named.stringByDeletingLastPathComponent error:nil];
        vlad_named(source, named);
        NSData *folder = [[home stringByAppendingPathComponent:@"arrastre"] dataUsingEncoding:NSUTF8StringEncoding];
        vlad_drag_ready(folder.bytes, folder.length);
        expect([disk fileExistsAtPath:named], "a copy dragged today stays");

        // The menu as Blood builds it: ⌘W must get past it.
        NSMenu *bar = [NSMenu new];
        NSMenuItem *top = [bar addItemWithTitle:@"" action:nil keyEquivalent:@""];
        top.submenu = [[NSMenu alloc] initWithTitle:@"Window"];
        NSMenuItem *close = [top.submenu addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
        NSMenuItem *quit = [top.submenu addItemWithTitle:@"Quit" action:NSSelectorFromString(@"cmdQuit:") keyEquivalent:@"q"];
        NSMenuItem *copy = [top.submenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
        vlad_free_keys(bar);
        expect(!close.keyEquivalent.length && !quit.keyEquivalent.length, "the menu leaves ⌘W and ⌘Q to Vlad");
        while (vlad_heard(news, 3)) {}
        [[NSClassFromString(@"VladDoor") new] performSelector:NSSelectorFromString(@"quit:reply:") withObject:nil withObject:nil];
        expect(vlad_heard(news, 3) && news[0] == VLAD_LEAVE, "asked to quit from outside, it tells Blood to leave");
        expect(copy.keyEquivalent.length, "and keeps the rest");

        // A screen unplugged or with another resolution: Blood has to hear it, or
        // the island stays where the old one was.
        while (vlad_heard(news, 3)) {}
        [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidChangeScreenParametersNotification object:nil];
        wait_a_look();
        expect(vlad_heard(news, 3) && news[0] == VLAD_NEAR && news[1] == 3, "a change of screens is told");

        // The images of the cards, read while Blood goes on drawing.
        enum { SIDE = 40 };
        static uint8_t rgba[SIDE * SIDE * 4];
        NSString *small = [home stringByAppendingPathComponent:@"small/thumb.png"], *whole = [home stringByAppendingPathComponent:@"images/thumb.png"];
        paint(small, 100, NSColor.redColor);
        paint(whole, 400, NSColor.blueColor);
        expect(ask(small, whole, 90, SIDE) == 2 && ask(small, whole, 90, SIDE) == 2, "an image is read elsewhere, once");
        expect(!take_thumb(small, SIDE, rgba, sizeof rgba), "nothing to take before it is ready");
        while (vlad_heard(news, 3)) {}
        take();
        wait_a_look();
        struct pollfd woken = {copies, POLLIN, 0};
        expect(poll(&woken, 1, 0) == 1, "it wakes Blood when it is");
        expect(ask(small, whole, 90, SIDE) == 1 && !take_thumb(small, SIDE, rgba, 100), "and never writes past what it is given");
        expect(take_thumb(small, SIDE, rgba, sizeof rgba) && rgba[0] > 200 && rgba[2] < 90, "the small copy serves when it is wide enough");
        expect(!take_thumb(small, SIDE, rgba, sizeof rgba), "taken, it is not kept");
        ask(small, whole, 101, SIDE);
        wait_a_look();
        expect(take_thumb(small, SIDE, rgba, sizeof rgba) && rgba[2] > 200 && rgba[0] < 90, "and the whole image when it is not");
        NSString *missing = [home stringByAppendingPathComponent:@"small/missing.png"];
        ask(missing, missing, 90, SIDE);
        for (uint64_t side = 1; side <= 9; side++) ask(small, whole, 90, side);
        wait_a_look();
        uint64_t left = 0;
        for (uint64_t side = 1; side <= 9; side++) left += take_thumb(small, side, rgba, sizeof rgba) == 1;
        expect(left > 0 && left <= 6, "only a few wait to be taken");
        ask(missing, missing, 90, SIDE);
        wait_a_look();
        expect(ask(missing, missing, 90, SIDE) == 0, "one that is not there says so");
        ask(small, whole, 90, SIDE);
        wait_a_look();
        vlad_thumb_forget();
        expect(ask(small, whole, 90, SIDE) == 2, "and closed, none is left");
        wait_a_look();

        [board releaseGlobally];
    }
    printf("%d failed\n", failures);
    return failures != 0;
}
