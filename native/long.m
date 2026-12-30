// A picture longer than the screen: a part of a window is taken again and again
// while one scrolls it, and each time only what is new goes under what there was.
// Where one follows the other is told by what they look like, so it does not matter
// by how much. What stays still, as a bar on top or at the foot, is
// there once. The window is taken by itself: what is over it is not in the picture.
#import "vlad.h"
#import <QuartzCore/QuartzCore.h>

#import "mark.h"

// ---- joining: see tools/check_long.m ----

// Each row is told by how light it is along this many parts of it, and two are the
// same if nearly all of them are: a bar or a cursor that moves does not count.
enum { PARTS = 64, SAME = 3 };
static const double MOST_PARTS = 0.9, MOST_ROWS = 0.92;
// No taller than what the Mac draws in one piece.
enum { TALLEST = 16000 };
// So much of what was there is put again: the round corners of the window, at the
// foot of the one before, go under it.
enum { CORNERS = 64 };

@implementation VladJoin {
    size_t _w, _h, _at;
    uint8_t *_was;
    NSMutableArray *_strips;
    NSMutableArray<NSNumber *> *_tops;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _strips = [NSMutableArray array];
    _tops = [NSMutableArray array];
    return self;
}
- (void)dealloc { free(_was); }
- (size_t)width { return _w; }
- (NSArray *)strips { return _strips; }
- (NSArray<NSNumber *> *)tops { return _tops; }
- (BOOL)full { return _height >= TALLEST; }

static uint8_t *join_rows(CGImageRef image, size_t w, size_t h) {
    uint8_t *px = calloc(w * h, 1), *rows = calloc(h, PARTS);
    CGColorSpaceRef grey = CGColorSpaceCreateDeviceGray();
    CGContextRef to = px ? CGBitmapContextCreate(px, w, h, 8, w, grey, (CGBitmapInfo)kCGImageAlphaNone) : NULL;
    CGColorSpaceRelease(grey);
    if (!to || !rows) {
        if (to) CGContextRelease(to);
        free(px), free(rows);
        return NULL;
    }
    CGContextDrawImage(to, CGRectMake(0, 0, w, h), image);
    CGContextRelease(to);
    for (size_t y = 0; y < h; y++) for (size_t i = 0; i < PARTS; i++) {
        size_t from = i * w / PARTS, end = MAX(from + 1, (i + 1) * w / PARTS), sum = 0;
        for (size_t x = from; x < end; x++) sum += px[y * w + x];
        rows[y * PARTS + i] = (uint8_t)(sum / (end - from));
    }
    free(px);
    return rows;
}

// How many of the parts that count are the same in two rows.
static int join_alike(const uint8_t *a, const uint8_t *b, const uint8_t *counts) {
    int same = 0;
    for (int i = 0; i < PARTS; i++) same += (abs(a[i] - b[i]) <= SAME) & counts[i];
    return same;
}

// By how many rows "b" is further down than "a", between two rows of both; 0 if it
// cannot be told.
static size_t join_shift(const uint8_t *a, const uint8_t *b, size_t from, size_t to, const uint8_t *counts) {
    int all = 0;
    for (int i = 0; i < PARTS; i++) all += counts[i];
    int need = MAX(1, (int)ceil(all * MOST_PARTS));
    size_t zone = to - from, least = MAX((size_t)24, zone / 10), best = 0;
    if (!all || zone <= least) return 0;
    // Only rows that say something: plain ones are like any other.
    uint8_t *says = calloc(zone, 1);
    for (size_t y = 1; y < zone; y++) says[y] = join_alike(b + (from + y) * PARTS, b + (from + y - 1) * PARTS, counts) < all;
    double most = MOST_ROWS;
    for (size_t d = 1; d + least <= zone; d++) {
        size_t rows = zone - d, said = 0, fits = 0, wrong = 0;
        // Past this many that do not, it is not this one.
        size_t allowed = (size_t)(rows * (1 - MOST_ROWS));
        for (size_t y = 0; y < rows && wrong <= allowed; y++) {
            BOOL same = join_alike(a + (from + y + d) * PARTS, b + (from + y) * PARTS, counts) >= need;
            wrong += !same;
            if (says[y]) said++, fits += same;
        }
        if (wrong > allowed || said < 6) continue;
        double how = (double)fits / said;
        if (how > most) most = how, best = d;
    }
    free(says);
    return best;
}

// Takes the next one. Says how many rows are new, 0 if none, and -1 if it does not
// follow from the one before, which stays the last.
- (NSInteger)add:(CGImageRef)image {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    if (!w || !h || (_was && (w != _w || h != _h))) return -1;
    uint8_t *now = join_rows(image, w, h);
    if (!now) return -1;
    if (!_was) {
        _w = w, _h = h, _was = now, _height = h, _at = 0;
        [_strips addObject:(__bridge id)image];
        [_tops addObject:@0];
        return (NSInteger)h;
    }
    // What changed: from which row to which, and which of its parts.
    uint8_t every[PARTS], counts[PARTS] = {0};
    memset(every, 1, sizeof every);
    size_t first = h, last = 0, changed = 0, each[PARTS] = {0};
    for (size_t y = 0; y < h; y++) {
        const uint8_t *a = _was + y * PARTS, *b = now + y * PARTS;
        int parts = 0;
        for (int i = 0; i < PARTS; i++) if (abs(a[i] - b[i]) > SAME) parts++, each[i]++;
        // One alone is the bar of the scroll, or something that blinks.
        if (parts < 2) continue;
        first = MIN(first, y), last = y, changed++;
    }
    if (changed < 4) {
        free(now);
        return 0;
    }
    for (int i = 0; i < PARTS; i++) counts[i] = each[i] * 50 >= changed;
    size_t down = join_shift(_was, now, first, last + 1, counts), up = down ? 0 : join_shift(now, _was, first, last + 1, counts);
    if (!down && !up) {
        free(now);
        return -1;
    }
    free(_was);
    _was = now;
    // Back up there is nothing new, nor until it is past where it had got to.
    if (up) {
        _at = _at > up ? _at - up : 0;
        return 0;
    }
    _at += down;
    if (_at + h <= _height) return 0;
    size_t fresh = _at + h - _height, foot = h - (last + 1);
    // What stays at the foot goes down with it: it covers where it was.
    size_t again = MIN((size_t)CORNERS, last + 1 - first > fresh ? last + 1 - first - fresh : 0);
    CGImageRef part = CGImageCreateWithImageInRect(image, CGRectMake(0, h - foot - fresh - again, w, foot + fresh + again));
    if (!part) return -1;
    [_strips addObject:(__bridge_transfer id)part];
    [_tops addObject:@(_height - foot - again)];
    _height += fresh;
    return (NSInteger)fresh;
}

- (CGImageRef)image {
    if (!_w) return NULL;
    size_t tall = MIN(_height, (size_t)TALLEST);
    CGImageRef first = (__bridge CGImageRef)_strips.firstObject;
    CGColorSpaceRef colours = CGImageGetColorSpace(first);
    if (!colours || CGColorSpaceGetModel(colours) != kCGColorSpaceModelRGB) colours = NSColorSpace.sRGBColorSpace.CGColorSpace;
    CGContextRef to = CGBitmapContextCreate(NULL, _w, tall, 8, 0, colours, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return NULL;
    for (NSUInteger i = 0; i < _strips.count; i++) {
        CGImageRef one = (__bridge CGImageRef)_strips[i];
        CGFloat h = CGImageGetHeight(one);
        CGRect r = CGRectMake(0, (CGFloat)tall - _tops[i].doubleValue - h, _w, h);
        CGContextClearRect(to, r);
        CGContextDrawImage(to, r, one);
    }
    CGImageRef whole = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return whole;
}
@end

// ---- taking it ----

static const CGFloat SIDE = 120, DONE = 30;
// Each picture takes its time, so while it moves several are on their way at once:
// what goes by between two of them could not be joined. In seconds: from one to the
// next, the same with nothing moving, and how long it goes on as if it were.
enum { AT_ONCE = 3, LOST = 3, BLIND = 5 };
static const double SOON = 0.03, LATER = 0.3, MOVING = 1;
// Forgotten, it ends by itself with what there is.
static const double PATIENCE = 180;

@interface VladLongView : NSView
@end

static VladAside *long_panel, *long_button;
static VladJoin *long_join;
static NSRect long_part, long_window_at;
static uint32_t long_window;
static int long_lost, long_blind;
// The pictures by their number: the next one, the one to be joined, those that came
// before their turn, and the one that ends it, 0 while it goes on.
static uint64_t long_asked, long_due, long_last;
static int long_under;
static NSMutableDictionary<NSNumber *, id> *long_came;
static CFTimeInterval long_moved, long_fresh;
static uint64_t long_turn;
static id long_wheel;
static NSArray *long_watch;
static CGImageRef long_first;
static CGFloat long_scale;
static void (^long_over)(CGImageRef whole, CGImageRef first, CGFloat scale);
static CGImageRef (^long_instead)(void);

// For tools/check_long.m: what there is to be taken.
void vlad_long_pretend(CGImageRef (^take)(void)) { long_instead = [take copy]; }

BOOL vlad_long_on(void) { return long_over != nil; }

static dispatch_queue_t long_line(void) {
    static dispatch_queue_t line;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ line = dispatch_queue_create("vlad.long", dispatch_queue_attr_make_with_qos_class(NULL, QOS_CLASS_USER_INITIATED, 0)); });
    return line;
}

@implementation VladLongView {
    NSView *_hint;
    NSString *_said;
    CALayer *_shelf, *_page;
    NSUInteger _shown;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

// Where the button that ends it goes: beside what is taken, or on it if there is no
// room. What there is goes under it.
- (NSRect)done {
    NSRect part = [self convertRect:[self.window convertRectFromScreen:long_part] fromView:nil];
    CGFloat x = NSMaxX(part) + 16 + SIDE < NSWidth(self.bounds) ? NSMaxX(part) + 16 : NSMinX(part) - 16 - SIDE > 0 ? NSMinX(part) - 16 - SIDE : NSMaxX(part) - 16 - SIDE;
    return NSMakeRect(x, MAX(40, NSMinY(part)), SIDE, DONE);
}

// What there is so far, small, beside what is being taken; and how tall it is.
- (void)show:(VladJoin *)join tall:(CGFloat)tall lost:(BOOL)lost {
    NSString *said = lost ? vlad_say(@"That was too fast: scroll back up a little  ·  ↩: done  ·  Esc: cancel", @"Eso fue muy rápido: vuelve un poco hacia arriba  ·  ↩: listo  ·  Esc: cancelar")
        : [NSString stringWithFormat:vlad_say(@"Scroll down to where you want  ·  %.0f points  ·  ↩: done  ·  Esc: cancel", @"Desplázate hasta donde quieras  ·  %.0f puntos  ·  ↩: listo  ·  Esc: cancelar"), tall];
    if (![said isEqualToString:_said]) {
        _said = said;
        [_hint removeFromSuperview];
        _hint = vlad_foot_hint(said, self.bounds.size);
        [self addSubview:_hint];
    }
    if (!join.width) return;
    CGFloat k = SIDE / join.width, high = join.height * k, most = NSHeight(self.bounds) * 0.6;
    [CATransaction begin];
    [CATransaction setDisableActions:!_page];
    [CATransaction setAnimationDuration:0.2];
    if (!_page) {
        self.wantsLayer = YES;
        NSRect done = self.done;
        _shelf = [CALayer layer];
        _shelf.anchorPoint = CGPointZero;
        _shelf.position = CGPointMake(NSMinX(done), NSMaxY(done) + 8);
        _shelf.cornerRadius = 8;
        _shelf.masksToBounds = YES;
        _shelf.borderWidth = 1;
        _shelf.borderColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.6].CGColor;
        _page = [CALayer layer];
        _page.anchorPoint = CGPointZero;
        [_shelf addSublayer:_page];
        [self.layer addSublayer:_shelf];
    }
    _shelf.bounds = CGRectMake(0, 0, SIDE, MIN(high, most));
    // The last of it is what is seen.
    _page.position = CGPointMake(0, MIN(0, most - high));
    [CATransaction commit];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (; _shown < join.strips.count; _shown++) {
        CGImageRef one = (__bridge CGImageRef)join.strips[_shown];
        CALayer *strip = [CALayer layer];
        strip.contents = (__bridge id)one;
        strip.minificationFilter = kCAFilterTrilinear;
        strip.frame = CGRectMake(0, join.tops[_shown].doubleValue * k, SIDE, CGImageGetHeight(one) * k);
        [_page addSublayer:strip];
    }
    [CATransaction commit];
}
- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 53) vlad_long_end(NO);
    else if (e.keyCode == 36 || e.keyCode == 76 || e.keyCode == 49) vlad_long_end(YES);
}
@end

static void long_unseen(void) {
    [long_button orderOut:nil];
    [long_panel orderOut:nil];
    long_button = long_panel = nil;
}

// Over: what there is goes, unless it is given up.
static void long_finish(BOOL keep) {
    if (!long_over) return;
    long_turn++;
    void (^over)(CGImageRef, CGImageRef, CGFloat) = long_over;
    long_over = nil;
    for (id one in long_watch) {
        [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:one];
        [NSNotificationCenter.defaultCenter removeObserver:one];
    }
    long_watch = nil;
    if (long_wheel) [NSEvent removeMonitor:long_wheel];
    long_wheel = nil;
    long_came = nil;
    long_last = 0;
    long_unseen();
    VladJoin *join = long_join;
    long_join = nil;
    CGImageRef first = long_first;
    long_first = NULL;
    CGFloat scale = long_scale;
    if (!keep || !first) {
        CGImageRelease(first);
        over(NULL, NULL, 1);
        return;
    }
    // In its line: the last one may still be being joined.
    dispatch_async(long_line(), ^{
        CGImageRef whole = [join image];
        dispatch_async(dispatch_get_main_queue(), ^{
            over(whole, first, scale);
            CGImageRelease(whole);
            CGImageRelease(first);
        });
    });
}

// The part of the window, in its picture.
static CGImageRef long_cut(NSString *file, NSRect part, NSRect window) CF_RETURNS_RETAINED {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], NULL);
    CGImageRef all = from ? CGImageSourceCreateImageAtIndex(from, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES}) : NULL;
    if (from) CFRelease(from);
    [NSFileManager.defaultManager removeItemAtPath:file error:nil];
    if (!all) return NULL;
    CGFloat k = CGImageGetWidth(all) / NSWidth(window);
    CGRect in = CGRectMake(round((NSMinX(part) - NSMinX(window)) * k), round((NSMaxY(window) - NSMaxY(part)) * k), round(NSWidth(part) * k), round(NSHeight(part) * k));
    CGImageRef cut = CGImageCreateWithImageInRect(all, in);
    CGImageRelease(all);
    if (!cut) return NULL;
    // On its own: what it was cut from is a whole window, each time.
    size_t w = CGImageGetWidth(cut), h = CGImageGetHeight(cut);
    CGColorSpaceRef colours = CGImageGetColorSpace(cut);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, colours && CGColorSpaceGetModel(colours) == kCGColorSpaceModelRGB ? colours : NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return cut;
    CGContextDrawImage(to, CGRectMake(0, 0, w, h), cut);
    CGImageRelease(cut);
    cut = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return cut;
}

static void long_joined(uint64_t mine, uint64_t number, NSInteger fresh, CGImageRef image) {
    if (mine != long_turn || !long_over) return;
    long_under--;
    if (!long_first && image) {
        long_first = CGImageRetain(image);
        long_scale = CGImageGetWidth(image) / NSWidth(long_part);
    }
    if (fresh > 0) long_moved = long_fresh = CACurrentMediaTime();
    long_blind = image ? 0 : long_blind + 1;
    if (image) long_lost = fresh < 0 ? long_lost + 1 : 0;
    // The window may be gone, and then what there was is what there is.
    if (!long_first || long_join.full || long_blind >= BLIND || (long_last && number >= long_last) || CACurrentMediaTime() - long_fresh > PATIENCE) {
        long_finish(YES);
        return;
    }
    [(VladLongView *)long_panel.contentView show:long_join tall:long_join.height / MAX(long_scale, 1) lost:long_lost >= LOST];
}

// They are joined in the order they were asked for, whichever comes first.
static void long_arrived(uint64_t mine, uint64_t number, CGImageRef image) {
    if (mine != long_turn || !long_over) return;
    long_came[@(number)] = image ? (__bridge id)image : NSNull.null;
    for (id one; (one = long_came[@(long_due)]); long_due++) {
        [long_came removeObjectForKey:@(long_due)];
        uint64_t its = long_due;
        VladJoin *join = long_join;
        dispatch_async(long_line(), ^{
            @autoreleasepool {
                CGImageRef it = one == NSNull.null ? NULL : (__bridge CGImageRef)one;
                NSInteger fresh = it ? [join add:it] : -1;
                dispatch_async(dispatch_get_main_queue(), ^{ long_joined(mine, its, fresh, one == NSNull.null ? NULL : (__bridge CGImageRef)one); });
            }
        });
    }
}

static uint64_t long_take(void) {
    uint64_t mine = long_turn, number = ++long_asked;
    NSRect part = long_part, window = long_window_at;
    void (^get)(CGImageRef (^)(void)) = ^(CGImageRef (^from)(void)) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            CGImageRef image = from();
            dispatch_async(dispatch_get_main_queue(), ^{
                long_arrived(mine, number, image);
                CGImageRelease(image);
            });
        });
    };
    long_under++;
    CGImageRef (^instead)(void) = long_instead;
    if (instead) get(^CGImageRef { return instead(); });
    else vlad_shot_into(NSZeroRect, long_window, ^(NSString *file) { get(^CGImageRef { return long_cut(file, part, window); }); });
    return number;
}

static void long_next(uint64_t mine) {
    if (mine != long_turn || !long_over || long_last) return;
    BOOL moves = CACurrentMediaTime() - long_moved < MOVING;
    if (long_under < (moves ? AT_ONCE : 1)) long_take();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((moves ? SOON : LATER) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ long_next(mine); });
}

// The wheel turned: what waited for it does not wait any longer.
static void long_turned(void) {
    BOOL still = CACurrentMediaTime() - long_moved >= MOVING;
    long_moved = CACurrentMediaTime();
    if (still && long_under < AT_ONCE) long_take();
}

// Kept, it ends with what is seen right now, which may not have been taken yet.
void vlad_long_end(BOOL keep) {
    if (!long_over || (keep && long_last)) return;
    if (!keep) {
        long_finish(NO);
        return;
    }
    long_unseen();
    long_last = long_take();
}

// Takes a part of the window that is there, from the bottom left, and what comes into
// it as one scrolls, until it is ended. "over" gets all of it, what was seen first,
// and how many pixels a point has; nothing if it was given up. NO if there is no
// window.
BOOL vlad_long(NSRect r, void (^over)(CGImageRef whole, CGImageRef first, CGFloat scale)) {
    long_finish(NO);
    NSRect frame = r;
    pid_t pid = 0;
    long_window = long_instead ? 1 : vlad_window_at(NSMakePoint(NSMidX(r), NSMidY(r)), &frame, &pid);
    r = NSIntersectionRect(r, frame);
    if (!long_window || NSWidth(r) < 40 || NSHeight(r) < 80) return NO;
    long_turn++;
    long_part = r, long_window_at = frame;
    long_lost = long_blind = long_under = 0;
    long_asked = long_last = 0, long_due = 1;
    long_came = [NSMutableDictionary dictionary];
    long_scale = 1;
    long_moved = long_fresh = CACurrentMediaTime();
    long_join = [VladJoin new];
    long_over = [over copy];
    if (!long_instead) {
        NSScreen *on = NSScreen.mainScreen;
        for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSMakePoint(NSMidX(r), NSMidY(r)), s.frame)) on = s;
        long_panel = [[VladAside alloc] initWithFrame:on.frame];
        long_panel.keys = YES;
        long_panel.level = NSScreenSaverWindowLevel + 1;
        // The wheel is for what is behind.
        long_panel.ignoresMouseEvents = YES;
        long_panel.title = vlad_say(@"Scrolling Screenshot", @"Captura con desplazamiento");
        VladLongView *view = [[VladLongView alloc] initWithFrame:(NSRect){NSZeroPoint, on.frame.size}];
        long_panel.contentView = view;
        long_panel.initialFirstResponder = view;
        [view show:long_join tall:NSHeight(r) lost:NO];
        [long_panel orderFrontRegardless];
        [long_panel makeKeyWindow];
        NSRect at = [long_panel convertRectToScreen:[view convertRect:view.done toView:nil]];
        long_button = [[VladAside alloc] initWithFrame:at];
        long_button.level = long_panel.level + 1;
        VladDone *button = [[VladDone alloc] initWithFrame:(NSRect){NSZeroPoint, at.size}];
        button.title = vlad_say(@"Done", @"Listo");
        button.fire = ^{ vlad_long_end(YES); };
        long_button.contentView = button;
        [long_button orderFrontRegardless];
        long_wheel = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskScrollWheel handler:^(NSEvent *e) { long_turned(); }];
        NSNotificationCenter *space = NSWorkspace.sharedWorkspace.notificationCenter;
        void (^done)(NSNotification *) = ^(NSNotification *note) { long_finish(YES); };
        long_watch = @[
            // Its keys stay here though what is behind is clicked.
            [space addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [long_panel makeKeyWindow]; }],
            [space addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:done],
            [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:done],
        ];
    }
    long_next(long_turn);
    return YES;
}
