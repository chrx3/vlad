// Checks moving windows (native/place.m): the arithmetic of the frames, what is
// remembered and the closed list of commands, with a block in their place. If
// this process already has Accessibility it also moves a window of its own, see
// through; it never asks for it and never touches a window of another app.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>

#import "vlad.h"

uint64_t vlad_mac_run(const uint8_t *what, size_t n);
uint64_t vlad_mac_icon(const uint8_t *path, size_t n, uint64_t side, uint8_t *out, size_t cap);
uint64_t vlad_heard(uint64_t *out, size_t cap);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

static BOOL same(CGRect a, CGRect b) { return CGRectEqualToRect(a, b); }

static NSArray<NSString *> *commands(void) {
    return @[@"window.left", @"window.right", @"window.top", @"window.bottom", @"window.topleft", @"window.topright",
        @"window.bottomleft", @"window.bottomright", @"window.third.left", @"window.third.centre", @"window.third.right",
        @"window.two.left", @"window.two.right", @"window.max", @"window.almost", @"window.centre", @"window.next", @"window.restore"];
}

static BOOL within(CGRect r, CGRect area) { return CGRectContainsRect(area, r); }

static void frames(void) {
    CGRect area = CGRectMake(0, 25, 1440, 875), window = CGRectMake(100, 100, 600, 400);
    NSDictionary<NSString *, NSValue *> *want = @{
        @"window.left": [NSValue valueWithRect:NSMakeRect(0, 25, 720, 875)],
        @"window.right": [NSValue valueWithRect:NSMakeRect(720, 25, 720, 875)],
        @"window.top": [NSValue valueWithRect:NSMakeRect(0, 25, 1440, 438)],
        @"window.bottom": [NSValue valueWithRect:NSMakeRect(0, 463, 1440, 437)],
        @"window.topleft": [NSValue valueWithRect:NSMakeRect(0, 25, 720, 438)],
        @"window.topright": [NSValue valueWithRect:NSMakeRect(720, 25, 720, 438)],
        @"window.bottomleft": [NSValue valueWithRect:NSMakeRect(0, 463, 720, 437)],
        @"window.bottomright": [NSValue valueWithRect:NSMakeRect(720, 463, 720, 437)],
        @"window.third.left": [NSValue valueWithRect:NSMakeRect(0, 25, 480, 875)],
        @"window.third.centre": [NSValue valueWithRect:NSMakeRect(480, 25, 480, 875)],
        @"window.third.right": [NSValue valueWithRect:NSMakeRect(960, 25, 480, 875)],
        @"window.two.left": [NSValue valueWithRect:NSMakeRect(0, 25, 960, 875)],
        @"window.two.right": [NSValue valueWithRect:NSMakeRect(480, 25, 960, 875)],
        @"window.max": [NSValue valueWithRect:NSMakeRect(0, 25, 1440, 875)],
        @"window.almost": [NSValue valueWithRect:NSMakeRect(72, 69, 1296, 787)],
        @"window.centre": [NSValue valueWithRect:NSMakeRect(420, 263, 600, 400)],
    };
    int wrong = 0;
    for (NSString *what in want) {
        CGRect got = vlad_place_frame(what, window, area);
        if (same(got, want[what].rectValue)) continue;
        wrong++;
        printf("     %s: %s\n", what.UTF8String, NSStringFromRect(got).UTF8String);
    }
    check(!wrong && want.count == commands().count - 2, "each command has its frame");
    check(CGRectIsNull(vlad_place_frame(@"window.next", window, area)) && CGRectIsNull(vlad_place_frame(@"window", window, area)),
        "and what is not of one screen has none");

    // Screens of odd sizes, at the left of the first and above it: all inside,
    // and the parts meet.
    int out = 0, apart = 0;
    CGRect screens[] = {area, {{-1921, -200}, {1921, 1055}}, {{-3, -1081}, {1367, 743}}, {{1440, 300}, {3440, 1415}}, {{0, 0}, {1, 1}}};
    for (int i = 0; i < 5; i++) {
        CGRect a = screens[i];
        for (NSString *what in want) out += !within(vlad_place_frame(what, CGRectMake(a.origin.x, a.origin.y, 1, 1), a), a);
        #define F(name) vlad_place_frame(@"window." name, window, a)
        apart += CGRectGetMaxX(F("left")) != F("right").origin.x || CGRectGetMaxX(F("right")) != CGRectGetMaxX(a);
        apart += CGRectGetMaxY(F("top")) != F("bottom").origin.y || CGRectGetMaxY(F("bottom")) != CGRectGetMaxY(a);
        apart += CGRectGetMaxX(F("third.left")) != F("third.centre").origin.x
            || CGRectGetMaxX(F("third.centre")) != F("third.right").origin.x || CGRectGetMaxX(F("third.right")) != CGRectGetMaxX(a);
        apart += CGRectGetMaxX(F("two.left")) != F("third.right").origin.x || F("two.right").origin.x != F("third.centre").origin.x;
        #undef F
    }
    check(!out && !apart, "on any screen they are inside and side by side ones meet");

    CGRect large = CGRectMake(5, 5, 2000, 1000);
    check(same(vlad_place_frame(@"window.centre", large, area), CGRectMake(0, 25, 2000, 1000)),
        "one too large to centre starts where the screen does");

    check(same(vlad_place_inside(CGRectMake(1000, 25, 800, 500), area), CGRectMake(640, 25, 800, 500))
        && same(vlad_place_inside(CGRectMake(-50, -80, 300, 300), area), CGRectMake(0, 25, 300, 300))
        && same(vlad_place_inside(CGRectMake(100, 800, 300, 300), area), CGRectMake(100, 600, 300, 300))
        && same(vlad_place_inside(CGRectMake(200, 200, 300, 300), area), CGRectMake(200, 200, 300, 300)),
        "one with a least size stays inside the screen");

    // AppKit counts from the bottom left of the first screen.
    check(same(vlad_place_flip(CGRectMake(0, 0, 1440, 875), 900), CGRectMake(0, 25, 1440, 875))
        && same(vlad_place_flip(CGRectMake(0, 900, 1920, 1055), 900), CGRectMake(0, -1055, 1920, 1055))
        && same(vlad_place_flip(CGRectMake(-1920, -180, 1920, 1080), 900), CGRectMake(-1920, 0, 1920, 1080))
        && same(vlad_place_flip(vlad_place_flip(window, 900), 900), window), "the two ways of counting, and back");
}

static void screens(void) {
    // In the middle, at the left and above.
    CGRect three[] = {{{0, 25}, {1440, 875}}, {{-1920, 0}, {1920, 1080}}, {{0, -1080}, {1440, 1080}}};
    check(vlad_place_screen(CGRectMake(100, 100, 500, 500), three, 3) == 0
        && vlad_place_screen(CGRectMake(-1000, 100, 500, 500), three, 3) == 1
        && vlad_place_screen(CGRectMake(100, -900, 500, 500), three, 3) == 2
        && vlad_place_screen(CGRectMake(-200, 100, 500, 500), three, 3) == 0
        && vlad_place_screen(CGRectMake(-400, 100, 500, 500), three, 3) == 1
        && vlad_place_screen(CGRectMake(100, -300, 500, 500), three, 3) == 2,
        "the screen with most of a window is its own");
    check(vlad_place_screen(CGRectMake(-4000, 100, 500, 500), three, 3) == 1
        && vlad_place_screen(CGRectMake(100, -3000, 500, 500), three, 3) == 2
        && vlad_place_screen(CGRectMake(3000, 100, 500, 500), three, 3) == 0, "one out of all goes to the nearest");
    // Left, above and then the first one, which is further down.
    check(vlad_place_next(1, three, 3) == 2 && vlad_place_next(2, three, 3) == 0 && vlad_place_next(0, three, 3) == 1
        && vlad_place_next(0, three, 1) == 0, "the next display goes from left to right and round");

    CGRect from = three[0], to = three[1];
    check(same(vlad_place_moved(CGRectMake(720, 25, 720, 875), from, to), CGRectMake(-960, 0, 960, 1080))
        && same(vlad_place_moved(CGRectMake(-960, 0, 960, 1080), to, from), CGRectMake(720, 25, 720, 875))
        && same(vlad_place_moved(from, from, three[2]), three[2]), "there it keeps its relative place and size");
    int out = 0;
    for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) {
        out += !within(vlad_place_moved(CGRectMake(three[i].origin.x - 500, three[i].origin.y - 500, 9000, 9000), three[i], three[j]), three[j]);
        out += !within(vlad_place_moved(CGRectMake(CGRectGetMaxX(three[i]) - 10, three[i].origin.y, 300, 300), three[i], three[j]), three[j]);
    }
    check(!out, "and never leaves it");
}

static void memory(void) {
    VladPlaces *kept = [[VladPlaces alloc] initWithRoom:3];
    CGRect got;
    CGRect a = CGRectMake(1, 2, 3, 4), b = CGRectMake(5, 6, 7, 8);
    [kept keep:a of:@"one"];
    [kept keep:b of:@"one"];
    check(kept.count == 1 && [kept frame:&got of:@"one"] && same(got, a), "the frame before the first move is the one kept");
    check(![kept frame:&got of:@"two"], "a window never moved has none");
    [kept keep:b of:@"two"];
    [kept keep:b of:@"three"];
    [kept keep:b of:@"four"];
    check(kept.count == 3 && ![kept frame:&got of:@"one"] && [kept frame:&got of:@"four"], "there is room for so many: the oldest goes");
    [kept prune:^BOOL(id window) { return [window isEqual:@"three"]; }];
    check(kept.count == 2 && ![kept frame:&got of:@"three"] && [kept frame:&got of:@"two"] && same(got, b),
        "those that are gone are forgotten");
    [kept forget:@"two"];
    [kept forget:@"nobody"];
    check(kept.count == 1, "and one put back");
}

static uint64_t run(NSString *name) {
    NSData *data = [name dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_mac_run(data.bytes, data.length);
}

// Nothing is moved: a block takes the place of the commands.
static void list(void) {
    NSMutableArray<NSString *> *asked = [NSMutableArray array];
    vlad_place_pretend(^BOOL(NSString *what) {
        [asked addObject:what];
        return YES;
    });
    NSUInteger known = 0;
    for (NSString *name in commands()) known += run(name) == 1;
    check(known == commands().count && [asked isEqualToArray:commands()], "every command of the list is known");
    NSUInteger strangers = 0;
    for (NSString *name in @[@"", @"window", @"window.", @"window.Left", @"window.left ", @"window.third", @"window.next;rm"]) {
        strangers += vlad_place_run(name) != 0;
    }
    check(!strangers && asked.count == commands().count, "and nothing else is");
    vlad_place_pretend(nil);
}

static void symbols(void) {
    int blank = 0;
    for (NSString *name in @[@"rectangle.lefthalf.filled", @"rectangle.righthalf.filled", @"rectangle.tophalf.filled",
             @"rectangle.bottomhalf.filled", @"rectangle.inset.topleft.filled", @"rectangle.inset.topright.filled",
             @"rectangle.inset.bottomleft.filled", @"rectangle.inset.bottomright.filled", @"rectangle.leftthird.inset.filled",
             @"rectangle.center.inset.filled", @"rectangle.rightthird.inset.filled", @"rectangle.inset.filled",
             @"rectangle.on.rectangle", @"arrow.uturn.backward"]) {
        if ([NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]) continue;
        blank++;
        printf("     no symbol %s\n", name.UTF8String);
    }
    check(!blank, "every command has its symbol");
}

// The frame of a window of this process, as Accessibility counts.
static CGRect frame_of(NSWindow *window) {
    return vlad_place_flip(window.frame, NSScreen.screens.firstObject.frame.size.height);
}

// Accessibility answers for its own process on the thread that asks, so this one
// is on the main thread. Vlad never moves its own windows.
static uint64_t place(NSString *what, VladPlaces *kept, const CGRect *areas, NSInteger n) {
    AXUIElementRef app = AXUIElementCreateApplication(getpid());
    CFTypeRef all = NULL;
    AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, &all);
    id window = [(NSArray *)CFBridgingRelease(all) firstObject];
    uint64_t why = vlad_place_window(app, window, what, areas, n, kept);
    CFRelease(app);
    pump(0.1);
    return why;
}

// A window takes what AppKit lets it, which may be a point short.
static BOOL near(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) <= 1 && fabs(a.origin.y - b.origin.y) <= 1
        && fabs(a.size.width - b.size.width) <= 1 && fabs(a.size.height - b.size.height) <= 1;
}

// A window of this process that cannot be seen nor pressed.
static void own_window(void) {
    if (!vlad_reaches()) {
        printf("     no Accessibility here: moving a real window is NOT checked\n");
        return;
    }
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSRect room = NSScreen.screens.firstObject.visibleFrame;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(NSMinX(room) + 100, NSMinY(room) + 100, 500, 400)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    window.alphaValue = 0;
    window.ignoresMouseEvents = YES;
    window.releasedWhenClosed = NO;
    [window orderFrontRegardless];
    [NSApp finishLaunching];
    pump(0.5);
    CGRect areas[] = {vlad_place_flip(room, NSScreen.screens.firstObject.frame.size.height)};
    VladPlaces *kept = [[VladPlaces alloc] initWithRoom:4];
    CGRect before = frame_of(window);
    uint64_t why = place(@"window.restore", kept, areas, 1);
    // Some sessions have no screen to show it on.
    if (why == VLAD_DEED_NO_WINDOW) {
        printf("     Accessibility gives no window of this process: moving a real window is NOT checked\n");
        [window close];
        return;
    }
    check(why == VLAD_DEED_NOTHING_TO_RESTORE, "nothing to restore before a move");
    check(place(@"window.next", kept, areas, 1) == VLAD_DEED_ONE_DISPLAY && same(frame_of(window), before), "one display has no next");
    check(!place(@"window.left", kept, areas, 1) && near(frame_of(window), vlad_place_frame(@"window.left", before, areas[0])),
        "a window goes to the left half");
    check(!place(@"window.right", kept, areas, 1) && near(frame_of(window), vlad_place_frame(@"window.right", before, areas[0])),
        "and to the right one");
    check(!place(@"window.restore", kept, areas, 1) && same(frame_of(window), before) && !kept.count, "and back as it was");
    window.contentMinSize = NSMakeSize(areas[0].size.width * 0.7, 300);
    pump(0.2);
    check(!place(@"window.right", kept, areas, 1) && within(frame_of(window), areas[0]), "one with a least size stays inside");
    [window close];
}

int main(void) {
    @autoreleasepool {
        frames();
        screens();
        memory();
        list();
        symbols();
        own_window();
    }
    printf("%s\n", failed ? "place: FAILED" : "place: ok");
    return failed ? 1 : 0;
}
