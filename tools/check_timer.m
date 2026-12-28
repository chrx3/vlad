// Checks what wakes the timers (native/timer.m): once for what is armed, never
// after, and again after sleep. Waits of a fraction of a second; the notices of
// sleep are posted to this process only.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>

#import "vlad.h"

uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_zone(const uint8_t *name, size_t n, uint64_t when, uint64_t wall);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// How many times the timer woke Blood since it was last asked.
static int woke(void) {
    uint64_t news[3];
    int times = 0;
    while (vlad_heard(news, 3))
        if (news[0] == VLAD_TIMER) times++;
    return times;
}

static void post(NSNotificationName name) {
    [NSWorkspace.sharedWorkspace.notificationCenter postNotificationName:name object:nil];
    pump(0.05);
}

int main(void) {
    @autoreleasepool {
        uint64_t now = vlad_timer_now();
        check(llabs((long long)now - (long long)(NSDate.date.timeIntervalSince1970 * 1000)) < 50, "the clock is the one on the wall");

        // A reminder is placed by what the clock of its zone will read then:
        // in Santiago the clocks go forward on 6 September 2026. Both are 09:00.
        const uint8_t *zone = (const uint8_t *)"America/Santiago";
        check(vlad_zone(zone, 16, 1788598800000ULL, 1) == 1440 - 240, "09:00 before the change of hour is four hours behind");
        check(vlad_zone(zone, 16, 1788771600000ULL, 1) == 1440 - 180, "and three after it");

        vlad_timer_arm(0, 0);
        post(NSWorkspaceDidWakeNotification);
        check(woke() == 0, "with no timer nothing wakes, not even on waking");

        vlad_timer_arm(0, vlad_timer_now() + 200);
        pump(0.1);
        check(woke() == 0, "nothing before its time");
        pump(0.4);
        check(woke() == 1, "once at the end");
        pump(0.4);
        check(woke() == 0, "and never again");

        now = vlad_timer_now();
        vlad_timer_arm(now + 200, now + 5000);
        vlad_timer_arm(now + 200, now + 5000);
        pump(0.5);
        check(woke() == 1, "the same armed twice wakes once, at the earlier");

        vlad_timer_arm(vlad_timer_now() + 200, 0);
        vlad_timer_arm(0, 0);
        pump(0.5);
        check(woke() == 0, "disarmed, nothing wakes");

        now = vlad_timer_now();
        vlad_timer_arm(now + 200, now + 900);
        post(NSWorkspaceScreensDidSleepNotification);
        woke();
        pump(0.45);
        check(woke() == 0, "with the screens off no figure is redrawn");
        pump(0.8);
        check(woke() == 1, "the end still is");

        vlad_timer_arm(0, vlad_timer_now() + 60000);
        post(NSWorkspaceScreensDidWakeNotification);
        check(woke() == 1, "screens that come back are looked at");
        post(NSWorkspaceDidWakeNotification);
        check(woke() == 1, "and so is waking");

        // One that ends with the screens off, which come back with none running.
        post(NSWorkspaceScreensDidSleepNotification);
        vlad_timer_arm(0, 0);
        post(NSWorkspaceScreensDidWakeNotification);
        woke();
        now = vlad_timer_now();
        vlad_timer_arm(now + 200, now + 60000);
        pump(0.5);
        check(woke() == 1, "the figure of the next one moves again");
        vlad_timer_arm(0, 0);
    }
    printf(failed ? "%d failed\n" : "all good\n", failed);
    return failed ? 1 : 0;
}
