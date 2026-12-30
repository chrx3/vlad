// A picture longer than the screen: a part of a window is taken again and again
// while one scrolls it, and each time only what is new goes under what there was, or
// over it.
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
static const double MOST_PARTS = 0.9;
// How far it went is told by the edges there are, as those of letters: nearly all of
// them follow. With a video playing in it they do not, but there are rows that do from
// end to end, twice as many as any other way. Then this much of it has to be there
// still.
static const double MOST_EDGES = 0.9, MOST_LINES = 0.8, BY_FAR = 2, STAYS = 0.25;
enum { EDGES = 60, OF_A_ROW = 6, ROWS = 8, LOOKED = 240 };
// What changes in less of it than this is something in it that moves by itself.
static const double MOVES = 0.6, MOVES_FIRST = 0.4;
// No taller than what the Mac draws in one piece.
enum { TALLEST = 16000 };
// So much of what was there is put again: the round corners of the window, at the
// foot or the top of the one before, go under it.
enum { CORNERS = 64, CALM = 24 };

@implementation VladJoin {
    size_t _w, _h, _zone, _height, _above, _below;
    NSInteger _at, _low;
    BOOL _up;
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
- (size_t)seen { return _h - _above - _below; }
- (size_t)tall { return _height - _above - _below; }
- (NSInteger)top { return _low + (NSInteger)_above; }
- (NSArray *)strips { return _strips; }
- (NSArray<NSNumber *> *)tops { return _tops; }
- (BOOL)full { return self.tall >= TALLEST; }
- (NSInteger)at { return _at - _low; }
// What there is right now, to be looked at while more is joined.
- (VladJoin *)now {
    VladJoin *one = [VladJoin new];
    one->_w = _w, one->_h = _h, one->_at = _at, one->_low = _low, one->_height = _height, one->_above = _above, one->_below = _below;
    one->_strips = [_strips mutableCopy], one->_tops = [_tops mutableCopy];
    return one;
}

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

// Where a part of a row is not as the one over it, in those that count.
static uint8_t *join_edges(const uint8_t *rows, size_t from, size_t to, const uint8_t *counts) {
    uint8_t *edges = calloc(to, PARTS);
    for (size_t y = from + 1; edges && y < to; y++) for (int i = 0; i < PARTS; i++)
        edges[y * PARTS + i] = (abs(rows[y * PARTS + i] - rows[(y - 1) * PARTS + i]) > SAME) & counts[i];
    return edges;
}

typedef struct { const uint8_t *rows, *edges; } JoinSide;
// Of the edges of some rows and others, how many there are, how many are the same, and
// how many of the rows with some have them from end to end.
typedef struct { int all, same, lines, rows; } JoinFit;
static inline void join_row(JoinSide a, size_t ya, JoinSide b, size_t yb, JoinFit *fit) {
    const uint8_t *p = a.rows + ya * PARTS, *q = b.rows + yb * PARTS, *e = a.edges + ya * PARTS, *f = b.edges + yb * PARTS;
    int all = 0, same = 0;
    for (int i = 0; i < PARTS; i++) {
        uint8_t edge = e[i] | f[i];
        all += edge;
        same += edge & (abs(p[i] - q[i]) <= SAME) & (abs(p[i - PARTS] - q[i - PARTS]) <= SAME);
    }
    fit->all += all, fit->same += same;
    fit->lines += all >= OF_A_ROW;
    fit->rows += all >= OF_A_ROW && same >= all * MOST_PARTS;
}

// The rows with edges, or some of them if they are many.
static size_t join_rows_with(JoinSide of, size_t from, size_t to, size_t *rows) {
    size_t n = 0;
    for (size_t y = from + 1; y < to; y++) {
        int edges = 0;
        for (int i = 0; i < PARTS; i++) edges += of.edges[y * PARTS + i];
        if (edges > 1) rows[n++] = y;
    }
    if (n <= LOOKED) return n;
    for (size_t i = 0; i < LOOKED; i++) rows[i] = rows[i * n / LOOKED];
    return LOOKED;
}

// With "b" so many rows further down than "a": in all the rows, or in these of "b".
static JoinFit join_fit(JoinSide a, JoinSide b, size_t from, size_t to, size_t d, const size_t *rows, size_t n) {
    JoinFit fit = {0};
    if (rows) for (size_t i = 0; i < n && rows[i] + d < to; i++) join_row(a, rows[i] + d, b, rows[i], &fit);
    else for (size_t y = from + 1; y + d < to; y++) join_row(a, y + d, b, y, &fit);
    return fit;
}

// By how many rows "b" is further down than "a", between two rows of both, or further
// up if it is negative; 0 if it cannot be told. "sure" if nearly all of it follows.
static NSInteger join_shift(const uint8_t *was, const uint8_t *now, size_t from, size_t to, const uint8_t *counts, BOOL *sure) {
    size_t zone = to - from, least = MAX((size_t)24, zone / 10);
    *sure = NO;
    if (zone <= least) return 0;
    JoinSide a = {was, join_edges(was, from, to, counts)}, b = {now, join_edges(now, from, to, counts)};
    size_t many = zone - least + 1, best = 0;
    // First those that go down, and then those that go up.
    JoinFit *fits = calloc(many * 2, sizeof *fits);
    size_t *looked = calloc(zone * 2, sizeof *looked);
    if (a.edges && b.edges && fits && looked) {
        size_t *of_a = looked + zone, in_b = join_rows_with(b, from, to, looked), in_a = join_rows_with(a, from, to, of_a);
        // Some of the rows tell which ones may be, and all of them which one it is.
        double top = 0, most = 0;
        for (size_t k = 0; k < many * 2; k++) {
            BOOL up = k >= many;
            size_t d = up ? k - many : k;
            if (!d) continue;
            fits[k] = up ? join_fit(b, a, from, to, d, of_a, in_a) : join_fit(a, b, from, to, d, looked, in_b);
            if (fits[k].all >= EDGES / 4) top = MAX(top, (double)fits[k].same / fits[k].all);
        }
        for (size_t k = 0; k < many * 2 && top >= MOST_EDGES * 0.8; k++) {
            BOOL up = k >= many;
            if (fits[k].all < EDGES / 4 || (double)fits[k].same / fits[k].all < top * 0.8) continue;
            JoinFit fit = join_fit(up ? b : a, up ? a : b, from, to, up ? k - many : k, NULL, 0);
            // Nor may whole rows be others, though the rest is the same: two videos alike.
            double how = fit.all < EDGES || fit.rows < fit.lines * MOST_LINES ? 0 : (double)fit.same / fit.all;
            if (how >= MOST_EDGES && how > most) most = how, best = k;
        }
        *sure = best > 0;
        if (!best) {
            for (size_t k = 1; k < many * 2; k++) if (fits[k].rows > fits[best].rows) best = k;
            int other = 0;
            for (size_t k = 0; k < many * 2; k++) if (k + 3 < best || k > best + 3) other = MAX(other, fits[k].rows);
            size_t d = best >= many ? best - many : best;
            BOOL up = best >= many;
            if (fits[best].rows < ROWS / 2 || fits[best].rows < other * BY_FAR || zone - d < zone * STAYS
                || join_fit(up ? b : a, up ? a : b, from, to, d, NULL, 0).rows < ROWS) best = 0;
        }
    }
    free((void *)a.edges), free((void *)b.edges), free(fits), free(looked);
    return best >= many ? -(NSInteger)(best - many) : (NSInteger)best;
}

// Where what scrolls begins, from the top, or ends, from the foot: past the rows that
// are where they were, though the rest went.
static size_t join_bar(const uint8_t *was, const uint8_t *now, size_t first, size_t last, NSInteger by, const uint8_t *counts, int way) {
    int all = 0, sum = 0, most = ROWS / 2;
    for (int i = 0; i < PARTS; i++) all += counts[i];
    size_t from = way > 0 ? first : last, end = from;
    for (size_t k = 0; k <= last - first; k++) {
        size_t y = way > 0 ? first + k : last - k;
        const uint8_t *row = now + y * PARTS;
        if (!y || all - join_alike(row, row - PARTS, counts) < OF_A_ROW) continue;
        // Either where it was before, or where what was here is now.
        NSInteger before = (NSInteger)y + by, after = (NSInteger)y - by, low = (NSInteger)first, high = (NSInteger)last;
        BOOL told = before >= low && before <= high, tells = after >= low && after <= high;
        if (!told && !tells) continue;
        const uint8_t *here = was + y * PARTS;
        BOOL went = (told && join_alike(was + before * PARTS, row, counts) >= all * MOST_PARTS)
            || (tells && join_alike(now + after * PARTS, here, counts) >= all * MOST_PARTS);
        BOOL stays = join_alike(here, row, counts) >= all * MOST_PARTS;
        sum += stays - went;
        if (sum > most) most = sum, end = way > 0 ? MIN(y + 1, last) : MAX(y - 1, first);
    }
    return end;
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
        _above = (size_t)round(h * _over), _below = (size_t)round(h * _under);
        [_strips addObject:(__bridge id)image];
        [_tops addObject:@0];
        return (NSInteger)h;
    }
    // What changed: from which row to which, and which of its parts.
    uint8_t counts[PARTS] = {0};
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
    BOOL sure = NO;
    size_t zone = last + 1 - first;
    NSInteger by = zone < _zone * MOVES ? 0 : join_shift(_was, now, first, last + 1, counts, &sure);
    // In a video something may go up or down by itself.
    if (!sure && !_zone && zone < h * MOVES_FIRST) by = 0;
    if (!by) {
        free(now);
        // It went too far, or only a video goes on in it.
        return zone < (_zone ? _zone : h) * MOVES ? 0 : -1;
    }
    _zone = MAX(_zone, zone);
    // A bar may have something that moves in it, and yet it stays.
    first = join_bar(_was, now, first, last, by, counts, 1), last = join_bar(_was, now, first, last, by, counts, -1);
    zone = last + 1 - first;
    size_t down = by > 0 ? (size_t)by : 0, up = by < 0 ? (size_t)-by : 0;
    // Where it had already been there is nothing new.
    _at += (NSInteger)down - (NSInteger)up;
    NSInteger low = _low + (NSInteger)_height, past = up ? _low - _at : _at + (NSInteger)h - low;
    if (past <= 0) {
        free(_was);
        _was = now;
        return 0;
    }
    // What stays at the foot goes down with it, or up what stays on top: it covers
    // where it was.
    size_t fresh = (size_t)past, foot = h - (last + 1);
    size_t left = zone > fresh ? zone - fresh : 0, again = MIN((size_t)CORNERS, left);
    // Nor is it cut through what changed meanwhile, as a video: it goes whole, as it
    // is now.
    size_t calm = 0, over = again;
    int all = 0;
    for (int i = 0; i < PARTS; i++) all += counts[i];
    for (size_t k = again; k < left && calm < CALM; k++) {
        size_t y = up ? first + fresh + k : last - fresh - k, before = up ? y - up : y + down;
        BOOL alike = before >= first && before <= last && join_alike(_was + before * PARTS, now + y * PARTS, counts) >= all * MOST_PARTS;
        calm = alike ? calm + 1 : 0;
        if (!alike) over = k + 1;
    }
    // One that is not all in sight cannot.
    if (calm >= CALM) again = over;
    free(_was);
    _was = now;
    CGImageRef part = CGImageCreateWithImageInRect(image, up ? CGRectMake(0, 0, w, first + fresh + again) : CGRectMake(0, h - foot - fresh - again, w, foot + fresh + again));
    if (!part) return -1;
    [_strips addObject:(__bridge_transfer id)part];
    [_tops addObject:up ? @(_at) : @(low - (NSInteger)(foot + again))];
    if (up) _low = _at;
    _height += fresh;
    _up = up > 0;
    return (NSInteger)fresh;
}

- (CGImageRef)image {
    if (!_w) return NULL;
    size_t tall = MIN(self.tall, (size_t)TALLEST);
    // What does not fit is of what came last.
    CGFloat top = self.top + (_up ? (CGFloat)(self.tall - tall) : 0);
    CGImageRef first = (__bridge CGImageRef)_strips.firstObject;
    CGColorSpaceRef colours = CGImageGetColorSpace(first);
    if (!colours || CGColorSpaceGetModel(colours) != kCGColorSpaceModelRGB) colours = NSColorSpace.sRGBColorSpace.CGColorSpace;
    CGContextRef to = CGBitmapContextCreate(NULL, _w, tall, 8, 0, colours, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return NULL;
    for (NSUInteger i = 0; i < _strips.count; i++) {
        CGImageRef one = (__bridge CGImageRef)_strips[i];
        CGFloat h = CGImageGetHeight(one);
        CGRect r = CGRectMake(0, (CGFloat)tall - (_tops[i].doubleValue - top) - h, _w, h);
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
// So long after the last turn of the wheel, what changes was not scrolled: it is a
// video, or the page itself.
static const double GLIDES = 1.5;
// Forgotten, it ends by itself with what there is.
static const double PATIENCE = 180;

@interface VladLongView : NSView
@end

static VladAside *long_panel, *long_button;
static VladJoin *long_join;
// What was chosen, and what is looked at to tell how far it went: all there is over
// and under it in the window.
static NSRect long_part, long_band, long_window_at;
static uint32_t long_window;
static int long_lost, long_blind;
// The pictures by their number: the next one, the one to be joined, those that came
// before their turn, and the one that ends it, 0 while it goes on.
static uint64_t long_asked, long_due, long_last;
static int long_under;
static NSMutableDictionary<NSNumber *, id> *long_came;
static CFTimeInterval long_moved, long_fresh, long_touched;
static uint64_t long_turn;
static id long_wheel;
// Shift is often still held from choosing, and then a mouse scrolls nothing: with
// Accessibility it is taken off the wheel, and without it the foot says so.
static CFMachPortRef long_tap;
static CFRunLoopSourceRef long_tapped;
static BOOL long_sideways;
static NSArray *long_watch;
static CGImageRef long_first;
static CGFloat long_scale;
static void (^long_over)(CGImageRef whole, CGImageRef first, CGFloat scale);
static CGImageRef (^long_instead)(void);

// For tools/check_long.m: what there is to be taken.
void vlad_long_pretend(CGImageRef (^take)(void)) { long_instead = [take copy]; }

BOOL vlad_long_on(void) { return long_over != nil; }

static BOOL wheel_sideways(NSEvent *e) { return (e.modifierFlags & NSEventModifierFlagShift) && !e.hasPreciseScrollingDeltas && !e.scrollingDeltaY && e.scrollingDeltaX; }
CGFloat vlad_wheel_turned(NSEvent *e) { return wheel_sideways(e) ? e.scrollingDeltaX : e.scrollingDeltaY; }
void vlad_wheel_straight(CGEventRef e) {
    // A trackpad goes where the fingers do.
    if (CGEventGetIntegerValueField(e, kCGScrollWheelEventIsContinuous) || !(CGEventGetFlags(e) & kCGEventFlagMaskShift)) return;
    CGEventSetFlags(e, CGEventGetFlags(e) & ~(CGEventFlags)kCGEventFlagMaskShift);
    int64_t lines = CGEventGetIntegerValueField(e, kCGScrollWheelEventDeltaAxis2), points = CGEventGetIntegerValueField(e, kCGScrollWheelEventPointDeltaAxis2);
    double part = CGEventGetDoubleValueField(e, kCGScrollWheelEventFixedPtDeltaAxis2);
    // Whoever read it before has turned it already.
    if (CGEventGetDoubleValueField(e, kCGScrollWheelEventFixedPtDeltaAxis1) || !part) return;
    // The lines go first: they change the other two.
    CGEventSetIntegerValueField(e, kCGScrollWheelEventDeltaAxis1, lines);
    CGEventSetDoubleValueField(e, kCGScrollWheelEventFixedPtDeltaAxis1, part);
    CGEventSetIntegerValueField(e, kCGScrollWheelEventPointDeltaAxis1, points);
    CGEventSetIntegerValueField(e, kCGScrollWheelEventDeltaAxis2, 0);
    CGEventSetDoubleValueField(e, kCGScrollWheelEventFixedPtDeltaAxis2, 0);
    CGEventSetIntegerValueField(e, kCGScrollWheelEventPointDeltaAxis2, 0);
}
static CGEventRef long_straight(CGEventTapProxy proxy, CGEventType type, CGEventRef e, void *with) {
    if (type == kCGEventScrollWheel) vlad_wheel_straight(e);
    else if (type == kCGEventTapDisabledByTimeout && long_tap) CGEventTapEnable(long_tap, true);
    return e;
}
static void long_let_go(void) {
    if (!long_tap) return;
    CFRunLoopRemoveSource(CFRunLoopGetMain(), long_tapped, kCFRunLoopCommonModes);
    CFMachPortInvalidate(long_tap);
    CFRelease(long_tapped);
    CFRelease(long_tap);
    long_tapped = NULL, long_tap = NULL;
}
static void long_hold(void) {
    long_let_go();
    // Without it macOS would ask for it, in the middle of this.
    if (!vlad_reaches()) return;
    long_tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault, CGEventMaskBit(kCGEventScrollWheel), long_straight, NULL);
    if (!long_tap) return;
    long_tapped = CFMachPortCreateRunLoopSource(NULL, long_tap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), long_tapped, kCFRunLoopCommonModes);
}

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
    NSString *said = long_sideways ? vlad_say(@"Let go of ⇧ to scroll  ·  ↩: done  ·  Esc: cancel", @"Suelta ⇧ para desplazarte  ·  ↩: listo  ·  Esc: cancelar") : lost ? vlad_say(@"That was too fast: scroll back a little  ·  ↩: done  ·  Esc: cancel", @"Eso fue muy rápido: vuelve un poco atrás  ·  ↩: listo  ·  Esc: cancelar")
        : [NSString stringWithFormat:vlad_say(@"Scroll up or down to where you want  ·  %.0f points  ·  ↩: done  ·  Esc: cancel", @"Desplázate arriba o abajo, hasta donde quieras  ·  %.0f puntos  ·  ↩: listo  ·  Esc: cancelar"), tall];
    if (![said isEqualToString:_said]) {
        _said = said;
        [_hint removeFromSuperview];
        _hint = vlad_foot_hint(said, self.bounds.size);
        [self addSubview:_hint];
    }
    if (!join.width) return;
    CGFloat k = SIDE / join.width, high = join.tall * k, most = NSHeight(self.bounds) * 0.6;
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
    // What is on the screen is in it, whichever way it grows.
    CGFloat over = MAX(0, MIN(high - most, (join.at + join.seen / 2.0) * k - most / 2));
    _page.position = CGPointMake(0, -join.top * k - over);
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
    long_let_go();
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

static void long_joined(uint64_t mine, uint64_t number, NSInteger fresh, CGImageRef image, VladJoin *join) {
    if (mine != long_turn || !long_over) return;
    long_under--;
    if (!long_first && image) {
        CGFloat h = CGImageGetHeight(image);
        long_first = CGImageCreateWithImageInRect(image, CGRectMake(0, round(h * long_join.over), CGImageGetWidth(image), join.seen));
        long_scale = CGImageGetWidth(image) / NSWidth(long_part);
    }
    if (fresh > 0) long_moved = long_fresh = CACurrentMediaTime();
    long_blind = image ? 0 : long_blind + 1;
    if (image) long_lost = fresh < 0 ? long_lost + 1 : 0;
    // The window may be gone, and then what there was is what there is.
    if (!long_first || join.full || long_blind >= BLIND || (long_last && number >= long_last) || CACurrentMediaTime() - long_fresh > PATIENCE) {
        long_finish(YES);
        return;
    }
    [(VladLongView *)long_panel.contentView show:join tall:join.tall / MAX(long_scale, 1) lost:long_lost >= LOST];
}

// They are joined in the order they were asked for, whichever comes first.
static void long_arrived(uint64_t mine, uint64_t number, CGImageRef image, BOOL scrolled) {
    if (mine != long_turn || !long_over) return;
    long_came[@(number)] = @[image ? (__bridge id)image : NSNull.null, @(scrolled || number == 1)];
    for (NSArray *came; (came = long_came[@(long_due)]); long_due++) {
        id one = came[0];
        BOOL counts = [came[1] boolValue];
        [long_came removeObjectForKey:@(long_due)];
        uint64_t its = long_due;
        VladJoin *join = long_join;
        dispatch_async(long_line(), ^{
            @autoreleasepool {
                CGImageRef it = one == NSNull.null ? NULL : (__bridge CGImageRef)one;
                NSInteger fresh = !it ? -1 : counts ? [join add:it] : 0;
                VladJoin *now = join.now;
                dispatch_async(dispatch_get_main_queue(), ^{ long_joined(mine, its, fresh, one == NSNull.null ? NULL : (__bridge CGImageRef)one, now); });
            }
        });
    }
}

// Told by the wheel itself, and by how long the Mac says it has been still.
static BOOL long_scrolling(void) {
    return long_instead || CACurrentMediaTime() - long_touched < GLIDES
        || CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, kCGEventScrollWheel) < GLIDES;
}

static uint64_t long_take(void) {
    uint64_t mine = long_turn, number = ++long_asked;
    NSRect part = long_band, window = long_window_at;
    BOOL scrolled = long_scrolling();
    void (^get)(CGImageRef (^)(void)) = ^(CGImageRef (^from)(void)) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            CGImageRef image = from();
            dispatch_async(dispatch_get_main_queue(), ^{
                long_arrived(mine, number, image, scrolled);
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

// The wheel turned, or the bar at its side was dragged: what waited for it does not wait any longer.
static void long_turned(void) {
    BOOL still = CACurrentMediaTime() - long_moved >= MOVING;
    long_moved = long_touched = CACurrentMediaTime();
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
    if (!long_window || NSWidth(r) < 40 || NSHeight(r) < 40) return NO;
    long_turn++;
    long_part = r, long_window_at = frame;
    long_band = NSMakeRect(NSMinX(r), NSMinY(frame), NSWidth(r), NSHeight(frame));
    long_lost = long_blind = long_under = 0;
    long_asked = long_last = 0, long_due = 1;
    long_came = [NSMutableDictionary dictionary];
    long_scale = 1;
    long_touched = 0;
    long_sideways = NO;
    long_moved = long_fresh = CACurrentMediaTime();
    long_join = [VladJoin new];
    long_join.over = (NSMaxY(frame) - NSMaxY(r)) / NSHeight(frame);
    long_join.under = (NSMinY(r) - NSMinY(frame)) / NSHeight(frame);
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
        long_wheel = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskScrollWheel | NSEventMaskLeftMouseDragged handler:^(NSEvent *e) {
            if (e.type == NSEventTypeScrollWheel) long_sideways = wheel_sideways(e);
            long_turned();
        }];
        long_hold();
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
