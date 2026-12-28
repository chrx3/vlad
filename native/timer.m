// What wakes Blood for the timers: one timer by the clock of the wall, which
// goes on while the Mac sleeps, and what may have changed without it. See
// "timers.blood".
#import "vlad.h"

static dispatch_source_t armed;
static uint64_t tick_at, end_at, armed_at;
static BOOL dark;

// Milliseconds since 1970: a change of zone or of summer time moves no end.
uint64_t vlad_timer_now(void) { return (uint64_t)(NSDate.date.timeIntervalSince1970 * 1000); }

static void vlad_timer_stop(void) {
    if (!armed) return;
    dispatch_source_cancel(armed);
    armed = nil;
    armed_at = 0;
}

static void vlad_timer_set(void) {
    // With the screens off nobody sees a figure change: only the end is waited for.
    uint64_t at = tick_at && !dark && (!end_at || tick_at < end_at) ? tick_at : end_at;
    if (at == armed_at) return;
    vlad_timer_stop();
    if (!at) return;
    armed_at = at;
    struct timespec when = {(time_t)(at / 1000), (long)(at % 1000) * 1000000};
    armed = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(armed, dispatch_walltime(&when, 0), DISPATCH_TIME_FOREVER, 50 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(armed, ^{
        vlad_timer_stop();
        vlad_tell(VLAD_TIMER, 0, 0);
    });
    dispatch_resume(armed);
}

// After sleep, a change of the clock or screens that come back: look again.
static void vlad_timer_watch(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void (^again)(NSNotification *) = ^(NSNotification *note) {
            // Kept up to date with none running too: the next one goes by it.
            if ([note.name isEqualToString:NSWorkspaceScreensDidSleepNotification]) dark = YES;
            else if (![note.name isEqualToString:NSSystemClockDidChangeNotification]) dark = NO;
            if (!end_at) return;
            vlad_timer_stop();
            vlad_timer_set();
            vlad_tell(VLAD_TIMER, 0, 0);
        };
        NSNotificationCenter *mac = NSWorkspace.sharedWorkspace.notificationCenter;
        for (NSNotificationName name in @[NSWorkspaceDidWakeNotification, NSWorkspaceScreensDidSleepNotification, NSWorkspaceScreensDidWakeNotification])
            [mac addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:again];
        [NSNotificationCenter.defaultCenter addObserverForName:NSSystemClockDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:again];
    });
}

// Wakes Blood once, at the earlier of the two; 0 is never.
uint64_t vlad_timer_arm(uint64_t tick, uint64_t end) {
    @autoreleasepool {
        if (end) vlad_timer_watch();
        tick_at = tick;
        end_at = end;
        vlad_timer_set();
        return 1;
    }
}
