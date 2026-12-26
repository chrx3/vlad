// Checks when Vlad draws and what it lets go of after each turn: see
// "native/beat.m" and tools/check.sh. It puts a clear panel of two points on the
// screen for a second: only a window that is on one gets its beats.
#import <AppKit/AppKit.h>
#include <poll.h>
#include <stdint.h>

#import "vlad.h"

int32_t vlad_beat_ready(void);
uint64_t vlad_beat(uint64_t on);
uint64_t vlad_beat_taken(void);
uint64_t vlad_turn(void);

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

static void look(double seconds) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static BOOL heard(int32_t fd) {
    struct pollfd p = {fd, POLLIN, 0};
    return poll(&p, 1, 0) == 1;
}

// As the loop of Blood calls: from outside any pool.
__attribute__((noinline)) static void leave_one(__weak id *kept) {
    __autoreleasing NSObject *one = [NSObject new];
    *kept = one;
}

int main(void) {
    vlad_turn();
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    expect(vlad_beat_ready() == -1 && !vlad_beat(1) && !vlad_beating(), "with no panel there are no beats, and Blood keeps its own time");

    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 2, 2)
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.ignoresMouseEvents = YES;
    [panel setFrameOrigin:NSScreen.mainScreen.visibleFrame.origin];
    [panel orderFrontRegardless];
    int32_t fd = vlad_beat_ready();
    expect(fd >= 0 && vlad_beat_ready() == fd, "a panel has them, always in the same place");
    look(0.2);
    expect(!heard(fd) && !vlad_beat_taken() && !vlad_beating(), "none until something moves");

    vlad_beat(1);
    expect(vlad_beating(), "it says that it beats");
    double refresh = 1.0 / MAX(panel.screen.maximumFramesPerSecond, 1);
    uint64_t last = 0, count = 0, even = 0, back = 0;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.6];
    while (until.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:until];
        if (!heard(fd)) continue;
        uint64_t seen = vlad_beat_taken();
        if (last) {
            // Late or not, a whole number of refreshes after the one before.
            double passed = seen > last ? (seen - last) / 1e9 / refresh : 0;
            count++;
            back += seen <= last;
            even += fabs(passed - round(passed)) < 0.1;
        }
        last = seen;
    }
    expect(count * refresh > 0.2, "they come at the pace of the screen");
    expect(!back && even * 10 >= count * 9, "each says when its frame will be seen, whole refreshes apart");
    expect(!heard(fd) || vlad_beat_taken(), "one that is taken is gone");

    look(0.1);
    uint64_t late = vlad_beat_taken();
    expect(late > last && !vlad_beat_taken() && !heard(fd), "after a long turn only the latest is left");

    vlad_beat(0);
    vlad_beat_taken();
    look(0.1);
    expect(!heard(fd) && !vlad_beating(), "and they stop when nothing moves");

    __weak id kept;
    vlad_turn();
    leave_one(&kept);
    BOOL during = kept != nil;
    vlad_turn();
    expect(during && !kept, "a turn lets go of what the one before left");
    printf("%d failed\n", failures);
    return failures != 0;
}
