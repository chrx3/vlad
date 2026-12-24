// Checks the native side of the history against a private pasteboard, without
// opening anything: see tools/check.sh. It never touches the general one.
#import <AppKit/AppKit.h>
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

static NSUInteger files_in(NSString *home, NSString *folder) {
    return [NSFileManager.defaultManager contentsOfDirectoryAtPath:[home stringByAppendingPathComponent:folder] error:nil].count;
}

static NSData *a_png(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:30
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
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
        expect(vlad_watch() >= 0, "watching the private pasteboard");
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
        NSArray *area = vlad_shot_args(NSMakeRect(10, tall - 220, 300, 200), 0, @"/x.png"), *one = vlad_shot_args(NSZeroRect, 77, @"/x.png");
        expect([area isEqual:(@[@"-x", @"-R", @"10,20,300,200", @"/x.png"])], "an area is taken from the top left, without a sound");
        expect([one isEqual:(@[@"-x", @"-o", @"-l77", @"/x.png"])], "a window goes alone, without its shadow");
        expect(!vlad_shoot(@"lock") && !vlad_shoot(@""), "nothing else is a picture");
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

        [board releaseGlobally];
    }
    printf("%d failed\n", failures);
    return failures != 0;
}
