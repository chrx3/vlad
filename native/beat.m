// When Vlad draws: once for each refresh of the screen its panel is on, and
// never while nothing moves. A timer of its own drifts against the screen, and
// then every few frames one of them is seen for twice as long.
#import <AppKit/AppKit.h>
#include <fcntl.h>
#include <unistd.h>

#import "vlad.h"

static int beat_pipe[2] = {-1, -1};
static CADisplayLink *beat_link;
// A beat that Blood has not taken, and when the frame it is for will be seen.
static BOOL beat_waits;
static CFTimeInterval beat_seen;

@interface VladBeat : NSObject
@end

@implementation VladBeat
- (void)beat:(CADisplayLink *)link {
    beat_seen = link.targetTimestamp;
    // Blood is still busy with the one before: this one takes its place.
    if (beat_waits) return;
    char one = 1;
    beat_waits = write(beat_pipe[1], &one, 1) == 1;
}
@end

// Where Blood hears the beats, or -1 if there are none to be had: then it keeps
// its own time.
int32_t vlad_beat_ready(void) {
    if (beat_link) return beat_pipe[0];
    NSPanel *panel = vlad_panel();
    if (!panel || pipe(beat_pipe) != 0) return -1;
    for (int i = 0; i < 2; i++) {
        fcntl(beat_pipe[i], F_SETFL, O_NONBLOCK);
        fcntl(beat_pipe[i], F_SETFD, FD_CLOEXEC);
    }
    beat_link = [panel displayLinkWithTarget:[VladBeat new] selector:@selector(beat:)];
    beat_link.paused = YES;
    [beat_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    return beat_link ? beat_pipe[0] : -1;
}

// Beats while something moves.
uint64_t vlad_beat(uint64_t on) {
    if (beat_link && beat_link.paused == (on != 0)) beat_link.paused = on == 0;
    return beat_link != nil;
}

BOOL vlad_beating(void) { return beat_link && !beat_link.paused; }

// Takes the beat that waits. Says when its frame will be seen, in nanoseconds,
// or 0 if there was none.
uint64_t vlad_beat_taken(void) {
    if (!beat_waits) return 0;
    char some[8];
    while (read(beat_pipe[0], some, sizeof some) > 0) {}
    beat_waits = NO;
    return (uint64_t)(beat_seen * 1e9);
}

extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

// Lets go of what AppKit left for later in the last turn of the loop. Blood calls
// from outside any pool, and there it would pile up until Vlad quits. Only the
// loop may call this, never what runs inside of it.
uint64_t vlad_turn(void) {
    static void *pool;
    if (pool) objc_autoreleasePoolPop(pool);
    pool = objc_autoreleasePoolPush();
    return 1;
}
