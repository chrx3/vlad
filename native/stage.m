// A picture of the screen carried back to the island is converted there as any
// file is, by the panel itself. But Blood does not run while something of Vlad's
// is carried: just before, it opens the panel unseen, with what files over it
// show, and every step of how it opens is kept here ("rehearse" in main.blood).
// While it is carried those steps are what is done, there and back.
#import "vlad.h"
#import <QuartzCore/QuartzCore.h>

typedef void (^Again)(void);
@interface VladStep : NSObject
@property NSMutableArray<Again> *all;
@property CGFloat w, h;
@end
@implementation VladStep
@end

// How far around the island counts, as in drop.m, and steps kept in a second.
static const CGFloat STAGE_REACH = 12;
static const double STAGE_RATE = 60;
// How long Blood has to answer, and to have what it opened drawn.
static const double STAGE_WAITS = 0.4, STAGE_DRAWS = 0.05;

static NSMutableArray<VladStep *> *stage_steps;
static BOOL stage_keeping, stage_playing, stage_on, stage_away, stage_out, stage_dropped, stage_ending;
static void (^stage_ready)(BOOL);
static double stage_at;
static int stage_shown;
static CFTimeInterval stage_last;
static CADisplayLink *stage_link;

BOOL vlad_staged(void) { return !stage_playing && (stage_keeping || stage_on); }

// While they are kept nothing is done, and while they are played nobody else does.
BOOL vlad_stage_keep(BOOL first, CGFloat w, CGFloat h, void (^again)(void)) {
    if (!vlad_staged()) return NO;
    if (!stage_keeping) return YES;
    if (first) {
        VladStep *one = [VladStep new];
        one.all = [NSMutableArray array];
        one.w = w;
        one.h = h;
        [stage_steps addObject:one];
    }
    [stage_steps.lastObject.all addObject:[again copy]];
    return YES;
}

// What Blood drew is as it ends: it is only seen as the glass gets there.
static void stage_words(CGFloat much) {
    for (NSView *view in vlad_panel().contentView.subviews) {
        if ([view.layer isKindOfClass:NSClassFromString(@"CAMetalLayer")]) { view.alphaValue = much; break; }
    }
}

// The first one as large as the last: what comes after is its bounce.
static int stage_full(void) {
    VladStep *last = stage_steps.lastObject;
    for (int i = 0; i < (int)stage_steps.count; i++) if (stage_steps[i].w >= last.w && stage_steps[i].h >= last.h) return i;
    return (int)stage_steps.count - 1;
}

static void stage_show(int i) {
    if (i < 0 || i >= (int)stage_steps.count) return;
    VladStep *one = stage_steps[i], *last = stage_steps.lastObject;
    stage_shown = i;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    stage_playing = YES;
    for (Again again in one.all) again();
    stage_playing = NO;
    CGFloat near = MIN(one.w / MAX(last.w, 1), one.h / MAX(last.h, 1)), k = MIN(MAX((near - 0.9) / 0.1, 0), 1);
    stage_words(i == (int)stage_steps.count - 1 ? 1 : k * k * (3 - 2 * k));
    [CATransaction commit];
}

// Where it goes from here in so many seconds, open or closed.
double vlad_stage_next(double at, double seconds, BOOL out, int full, int count) {
    if (out) return MIN(at + seconds * STAGE_RATE, count - 1);
    return MAX(MIN(at, full) - seconds * STAGE_RATE * 1.4, 0);
}

static void stage_answer(BOOL yes) {
    void (^ready)(BOOL) = stage_ready;
    stage_ready = nil;
    if (!yes) vlad_panel().alphaValue = 1;
    if (ready) vlad_later(^{ ready(yes); });
}

static void stage_done(void) {
    [stage_link invalidate];
    stage_link = nil;
    stage_on = stage_ending = NO;
    stage_steps = nil;
}

// Blood goes back to the closed island, which is what is seen already. What it
// had drawn stays unseen until it has drawn that.
static void stage_back(void) {
    stage_done();
    vlad_tell(VLAD_SHOT, VLAD_SHOT_BACK, 0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (stage_on || stage_ready) return;
        stage_words(1);
        vlad_panel().alphaValue = 1;
    });
}

@interface VladStage : NSObject
@end
@implementation VladStage
+ (void)tick:(CADisplayLink *)link {
    CFTimeInterval now = link.targetTimestamp;
    double dt = stage_last ? MIN(now - stage_last, 0.05) : 1 / STAGE_RATE;
    stage_last = now;
    BOOL over = vlad_over(NSEvent.mouseLocation, STAGE_REACH);
    // It hung right under it: it has to leave before it can come back.
    if (!over) stage_away = YES;
    stage_out = over && stage_away && !stage_ending;
    NSPanel *panel = vlad_panel();
    if (panel.ignoresMouseEvents == stage_out) panel.ignoresMouseEvents = !stage_out;
    stage_at = vlad_stage_next(stage_at, dt, stage_out, stage_full(), (int)stage_steps.count);
    if ((int)stage_at != stage_shown) stage_show((int)stage_at);
    if (stage_ending && stage_shown == 0) stage_back();
}
@end

void vlad_stage_ask(void (^ready)(BOOL)) {
    if (stage_on || stage_ready || !vlad_panel()) {
        vlad_later(^{ ready(NO); });
        return;
    }
    stage_ready = [ready copy];
    void (^mine)(BOOL) = stage_ready;
    vlad_panel().alphaValue = 0;
    vlad_tell(VLAD_SHOT, VLAD_SHOT_CARRIED, 0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(STAGE_WAITS * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (stage_ready == mine) stage_answer(NO); });
}

// From Blood: 0 it cannot be, 1 the steps come now, 2 that was all of them.
uint64_t vlad_stage(uint64_t what) {
    stage_keeping = what == 1;
    if (what == 0) {
        if (stage_ready) stage_answer(NO);
    } else if (what == 1) {
        stage_steps = [NSMutableArray array];
    } else {
        void (^mine)(BOOL) = stage_ready;
        // Too late, or there is nothing to do.
        if (!mine || !stage_steps.count) {
            if (mine) stage_answer(NO);
            stage_back();
            return 0;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(STAGE_DRAWS * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (stage_ready == mine) stage_answer(YES); });
    }
    return 1;
}

void vlad_stage_begin(void) {
    NSPanel *panel = vlad_panel();
    stage_on = YES;
    stage_away = stage_out = stage_dropped = stage_ending = NO;
    stage_at = stage_last = 0;
    stage_show(0);
    panel.ignoresMouseEvents = YES;
    panel.alphaValue = 1;
    stage_link = [panel.screen ?: NSScreen.mainScreen displayLinkWithTarget:VladStage.class selector:@selector(tick:)];
    [stage_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

BOOL vlad_stage_open(void) { return stage_on && stage_shown > 0; }
BOOL vlad_stage_takes(void) { return stage_on && stage_out; }
void vlad_stage_dropped(void) { stage_dropped = YES; }

void vlad_stage_end(void) {
    if (!stage_on) return;
    if (!stage_dropped) {
        stage_ending = YES;
        if (stage_shown == 0) stage_back();
        return;
    }
    // From here on it is Blood's, which has it open.
    stage_show((int)stage_steps.count - 1);
    stage_done();
}
