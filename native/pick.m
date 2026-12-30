// Choosing what goes in a picture of the screen: the part of a window under the
// pointer lights up to be clicked (see parts.m), an area is dragged and dyes as it
// grows, or Space and a window. The frame waits around it, on the outside,
// until the picture is taken.
#import "sheet.h"
#import "vlad.h"
#import <QuartzCore/QuartzCore.h>

@implementation VladAside
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO])) return nil;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = NSColor.clearColor;
    self.hasShadow = NO;
    self.hidesOnDeactivate = NO;
    self.animationBehavior = NSWindowAnimationBehaviorNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    // "initWithContentRect" keeps windows under the menu bar.
    [self setFrame:frame display:NO];
    return self;
}
- (BOOL)canBecomeKeyWindow { return self.keys; }
- (BOOL)canBecomeMainWindow { return NO; }
- (NSRect)constrainFrameRect:(NSRect)frame toScreen:(NSScreen *)screen { return frame; }
@end

BOOL vlad_is_aside(NSWindow *window) { return [window isKindOfClass:VladAside.class]; }

// ---- the frame: the tour draws the same one ----

@implementation VladFrame {
    CAShapeLayer *_shade, *_dye, *_line, *_dark;
    CALayer *_tag;
    CATextLayer *_size;
}
- (instancetype)initWithScale:(CGFloat)scale {
    if (!(self = [super init])) return nil;
    VladSkin skin = vlad_skin_now();
    _shade = [CAShapeLayer layer];
    _shade.fillRule = kCAFillRuleEvenOdd;
    _shade.fillColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.26].CGColor;
    _dye = [CAShapeLayer layer];
    _dye.fillColor = [NSColor colorWithSRGBRed:skin.red green:skin.green blue:skin.blue alpha:0.30].CGColor;
    _dark = [CAShapeLayer layer];
    _dark.fillColor = nil;
    _dark.strokeColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.45].CGColor;
    _dark.lineWidth = 1;
    _line = [CAShapeLayer layer];
    _line.fillColor = nil;
    _line.strokeColor = NSColor.whiteColor.CGColor;
    _line.lineWidth = 2;
    for (CAShapeLayer *l in @[_shade, _dye, _dark, _line]) {
        l.contentsScale = scale;
        [self addSublayer:l];
    }
    _tag = [CALayer layer];
    _tag.backgroundColor = [NSColor colorWithSRGBRed:0.07 green:0.01 blue:0.02 alpha:0.86].CGColor;
    _tag.cornerRadius = 10;
    _size = [CATextLayer layer];
    _size.contentsScale = scale;
    _size.font = (__bridge CFTypeRef)[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium];
    _size.fontSize = 11;
    _size.alignmentMode = kCAAlignmentCenter;
    _size.foregroundColor = NSColor.whiteColor.CGColor;
    [_tag addSublayer:_size];
    [self addSublayer:_tag];
    self.hidden = YES;
    return self;
}
// From what is seen of it: the colour and the dark come and go, never at once.
static void frame_fade(CALayer *layer, float to, BOOL seen) {
    if (layer.opacity == to) return;
    if (seen) {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @((layer.presentationLayer ?: layer).opacity);
        fade.duration = 0.16;
        [layer addAnimation:fade forKey:@"fade"];
    }
    layer.opacity = to;
}

- (void)surround:(NSRect)r within:(NSRect)all dyed:(BOOL)dyed {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    BOOL seen = !self.hidden;
    NSRect goal = NSIsEmptyRect(self.goal) ? r : self.goal;
    // All of a screen has no outside: its line goes inside, with nothing dyed, and
    // leaves before the picture.
    BOOL whole = self.light && NSContainsRect(r, all);
    self.hidden = whole && !dyed;
    CGMutablePathRef out = CGPathCreateMutable();
    CGPathAddRect(out, NULL, all);
    CGPathAddRect(out, NULL, r);
    _shade.path = out;
    CGPathRelease(out);
    // On the outside: what is chosen is seen, and taken, as it is.
    CAShapeLayer *each[] = {_dye, _line, _dark};
    CGFloat grow[] = {0, 1, 2.5};
    for (int i = 0; i < 3; i++) {
        CGPathRef path = CGPathCreateWithRect(whole ? CGRectInset(all, grow[i], grow[i]) : CGRectInset(r, -grow[i], -grow[i]), NULL);
        each[i].path = path;
        CGPathRelease(path);
    }
    frame_fade(_shade, self.light ? 0 : 1, seen);
    frame_fade(_dye, self.light && NSContainsRect(goal, all) ? 0 : 1, seen);
    // Before a picture it is gone at once.
    _dye.hidden = !dyed;
    _tag.hidden = !dyed || self.quiet || !NSIntersectsRect(r, all) || r.size.width < 2 || r.size.height < 2;
    NSString *said = [NSString stringWithFormat:@"%.0f × %.0f", goal.size.width, goal.size.height];
    _size.string = said;
    CGFloat w = ceil([said sizeWithAttributes:@{NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium]}].width) + 18;
    // Under its corner, or that of what is seen of it here; where there is no
    // room, inside.
    NSRect here = NSIntersectionRect(r, all);
    CGFloat x = MAX(NSMinX(all) + 6, NSMaxX(here) - w), y = NSMaxY(here) + 9;
    if (y + 26 > NSMaxY(all)) y = NSMaxY(here) - 29, x -= 8;
    _tag.frame = CGRectMake(round(x), round(y), w, 20);
    _size.frame = CGRectMake(0, 3, w, 15);
    [CATransaction commit];
}
@end

// What can be done, at the foot of a screen of this size. The circle shows it too.
NSView *vlad_foot_hint(NSString *said, NSSize all) {
    NSTextField *words = [NSTextField labelWithString:said];
    words.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    words.textColor = NSColor.whiteColor;
    [words sizeToFit];
    CGFloat w = ceil(NSWidth(words.frame)) + 36, h = 34;
    NSView *hint = [[NSView alloc] initWithFrame:NSMakeRect(round((all.width - w) / 2), round(all.height * 0.86), w, h)];
    hint.wantsLayer = YES;
    hint.layer.cornerRadius = h / 2;
    hint.layer.backgroundColor = [NSColor colorWithSRGBRed:0.07 green:0.01 blue:0.02 alpha:0.86].CGColor;
    words.frameOrigin = NSMakePoint(18, round((h - NSHeight(words.frame)) / 2));
    [hint addSubview:words];
    return hint;
}

// ---- choosing ----

@interface VladPick : NSView
@property (readonly) VladFrame *frameOf;
@end

static NSMutableArray<VladAside *> *pick_panels;
static NSArray *pick_watch;
static void (^pick_over)(NSRect r, uint32_t window);
// "pick_tall": what one scrolls to goes in it; "pick_shift" is for this time only.
static BOOL pick_tall, pick_shift;
static BOOL pick_windows, pick_dragging, pick_lent, pick_words;
// How much larger or smaller than what is offered the wheel has asked for.
static NSInteger pick_more;
static CGFloat pick_wheel;
static NSArray<NSValue *> *(^pick_instead)(NSPoint, uint32_t *, NSRect *);
void vlad_pick_pretend(NSArray<NSValue *> *(^with)(NSPoint, uint32_t *, NSRect *)) { pick_instead = [with copy]; }

// What is lit, and the way it goes there: see "from one to the next".
static BOOL pick_lit, pick_light;
static NSRect pick_goal;
static double pick_side[4], pick_speed[4];
static CADisplayLink *pick_link;
static CFTimeInterval pick_last;
static void pick_rest(void) {
    [pick_link invalidate];
    pick_link = nil;
    pick_lit = NO;
}

static void pick_done(NSRect r, uint32_t window) {
    void (^over)(NSRect, uint32_t) = pick_over;
    pick_over = nil;
    if (over) over(r, window);
}

BOOL vlad_picking(void) { return pick_panels != nil; }
BOOL vlad_picked_long(void) { return pick_tall || pick_shift; }
void vlad_pick_through(void) { for (VladAside *p in pick_panels) p.ignoresMouseEvents = YES; }

void vlad_pick_end(void) {
    if (!pick_panels) return;
    pick_over = nil;
    vlad_parts_end();
    pick_rest();
    for (id one in pick_watch) {
        [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:one];
        [NSNotificationCenter.defaultCenter removeObserver:one];
    }
    pick_watch = nil;
    for (VladAside *p in pick_panels) [p orderOut:nil];
    pick_panels = nil;
    [NSCursor.arrowCursor set];
    // The panel lent the keyboard: it gets it back if it still wants it.
    if (pick_lent && vlad_panel().canBecomeKeyWindow) [vlad_panel() makeKeyWindow];
}

// The window under a point, and where it is, both from the bottom left.
uint32_t vlad_window_at(NSPoint p, NSRect *frame, pid_t *pid) {
    NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
    for (NSDictionary *w in all) {
        CGRect r;
        // Of the apps: neither the menu bar nor the Dock, nor these ones.
        if ([w[(id)kCGWindowLayer] intValue] > 8 || [w[(id)kCGWindowLayer] intValue] < 0 || [w[(id)kCGWindowAlpha] doubleValue] < 0.05
            || !CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)w[(id)kCGWindowBounds], &r) || r.size.width < 40 || r.size.height < 40) continue;
        r.origin.y = top - CGRectGetMaxY(r);
        if (!NSPointInRect(p, r)) continue;
        *frame = r;
        *pid = [w[(id)kCGWindowOwnerPID] intValue];
        return [w[(id)kCGWindowNumber] unsignedIntValue];
    }
    return 0;
}

static NSRect pick_turned(NSRect r) {
    r.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(r);
    return r;
}

// What there is of screens, from side to side.
static NSRect pick_all(void) {
    NSRect all = NSZeroRect;
    for (VladAside *p in pick_panels) all = NSUnionRect(all, p.frame);
    return all;
}

// The frame around something of the screen, on each of the screens it is on.
static void pick_draw(NSRect r, NSRect goal, BOOL light, BOOL dyed) {
    for (VladAside *p in pick_panels) {
        VladPick *view = (VladPick *)p.contentView;
        VladFrame *frame = view.frameOf;
        if (!NSIntersectsRect(r, p.frame) && !NSPointInRect(NSEvent.mouseLocation, p.frame)) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            frame.hidden = YES;
            [CATransaction commit];
            continue;
        }
        frame.light = light;
        frame.goal = [view convertRect:[p convertRectFromScreen:goal] fromView:nil];
        frame.quiet = !NSPointInRect(NSEvent.mouseLocation, p.frame);
        [frame surround:[view convertRect:[p convertRectFromScreen:r] fromView:nil] within:view.bounds dyed:dyed];
    }
}

// ---- from one to the next ----

// What is lit turns into the next one: each side goes on a spring of its own, with
// no bounce, from where it is and as fast as it was going.

static void pick_sides(NSRect r, double to[4]) { to[0] = NSMinX(r), to[1] = NSMinY(r), to[2] = NSMaxX(r), to[3] = NSMaxY(r); }

@interface VladGlide : NSObject
@end
@implementation VladGlide
- (void)tick:(CADisplayLink *)link {
    double w = sqrt(420), dt = pick_last ? MIN(link.targetTimestamp - pick_last, 1.0 / 30) : link.duration, e = exp(-w * dt), to[4];
    pick_last = link.targetTimestamp;
    pick_sides(pick_goal, to);
    BOOL still = YES;
    for (int i = 0; i < 4; i++) {
        double x = pick_side[i] - to[i], c = pick_speed[i] + w * x;
        pick_side[i] = to[i] + (x + c * dt) * e;
        pick_speed[i] = (c - w * (x + c * dt)) * e;
        if (fabs(pick_side[i] - to[i]) > 0.25 || fabs(pick_speed[i]) > 8) still = NO;
    }
    if (still) pick_link.paused = YES;
    pick_draw(still ? pick_goal : NSMakeRect(pick_side[0], pick_side[1], pick_side[2] - pick_side[0], pick_side[3] - pick_side[1]), pick_goal, pick_light, YES);
}
@end

// At once: what is dragged goes with the hand, and nothing moves in a picture.
static void pick_show(NSRect r, BOOL light, BOOL dyed) {
    pick_rest();
    pick_draw(r, r, light, dyed);
}

static void pick_glide(NSView *on, NSRect r, BOOL light) {
    if (pick_lit && NSEqualRects(r, pick_goal) && light == pick_light) return;
    BOOL first = !pick_lit;
    pick_lit = YES;
    pick_light = light;
    pick_goal = r;
    if (first || vlad_calm()) {
        pick_sides(r, pick_side);
        memset(pick_speed, 0, sizeof pick_speed);
        pick_link.paused = YES;
        pick_draw(r, r, light, YES);
        return;
    }
    if (!pick_link) {
        pick_last = 0;
        pick_link = [on displayLinkWithTarget:[VladGlide new] selector:@selector(tick:)];
        [pick_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    if (pick_link.paused) pick_last = 0;
    pick_link.paused = NO;
}

// How long what holds the one that is lit waits to take its place: from a section
// to the next one there is air, and it is not what one is going to.
static const double PICK_WAIT = 0.14;
// It is still what a click takes this near of it: see vlad_parts_stays.
static const CGFloat PICK_GRIP = 9;

@implementation VladPick {
    VladFrame *_frame;
    // What waits, until it is taken or something else is offered.
    void (^_waits)(void);
    NSUInteger _waited;
    // From the bottom left of all the screens: what is dragged goes across them.
    NSPoint _from, _to;
    BOOL _held;
    uint32_t _window;
    NSRect _around;
    // What is offered at the pointer, inside out, and which of them. The last one is
    // the screen, and the one before the window, if there is one.
    NSArray<NSValue *> *_parts;
    NSUInteger _part, _first;
    NSView *_hint;
}
- (VladFrame *)frameOf { return _frame; }
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (instancetype)initWithFrame:(NSRect)frame scale:(CGFloat)scale {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    // Next to nothing, so that the presses come here and not to what is behind.
    self.layer.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.012].CGColor;
    _frame = [[VladFrame alloc] initWithScale:scale];
    [self.layer addSublayer:_frame];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityGroupRole;
    self.accessibilityLabel = self.said;
    return self;
}

- (NSString *)said {
    // For its text, not for a picture: the hint says which of the two it is.
    if (pick_words) return pick_windows ? vlad_say(@"Click a window to copy its text  ·  Space: an area  ·  Esc: cancel", @"Clic en una ventana para copiar su texto  ·  Espacio: un área  ·  Esc: cancelar")
        : vlad_say(@"Click what lights up, or drag over text  ·  Scroll: more or less  ·  Space: a window  ·  Esc: cancel", @"Clic en lo que se ilumina, o arrastra sobre un texto  ·  Rueda: más o menos  ·  Espacio: una ventana  ·  Esc: cancelar");
    if (pick_tall) return pick_windows ? vlad_say(@"Click a window, and then scroll it yourself  ·  Space: an area  ·  Esc: cancel", @"Clic en una ventana, y luego te desplazas tú  ·  Espacio: un área  ·  Esc: cancelar")
        : vlad_say(@"Click what scrolls, or drag over it, and then scroll it yourself  ·  Scroll: more or less  ·  Esc: cancel", @"Clic en lo que se desplaza, o arrastra sobre ello, y luego te desplazas tú  ·  Rueda: más o menos  ·  Esc: cancelar");
    return pick_windows ? vlad_say(@"Click a window  ·  Space: an area  ·  Esc: cancel", @"Clic en una ventana  ·  Espacio: un área  ·  Esc: cancelar")
        : vlad_say(@"Click what lights up, or drag over an area  ·  Scroll: more or less  ·  With ⇧: scrolling  ·  Space: a window  ·  Esc: cancel", @"Clic en lo que se ilumina, o arrastra un área  ·  Rueda: más o menos  ·  Con ⇧: con desplazamiento  ·  Espacio: una ventana  ·  Esc: cancelar");
}

// What can be done, at the foot, until something is.
- (void)hint {
    [_hint removeFromSuperview];
    _hint = vlad_foot_hint(self.said, self.bounds.size);
    [self addSubview:_hint];
}
- (void)unhint {
    [_hint removeFromSuperview];
    _hint = nil;
}

- (NSRect)chosen {
    NSRect r = NSMakeRect(MIN(_from.x, _to.x), MIN(_from.y, _to.y), fabs(_from.x - _to.x), fabs(_from.y - _to.y));
    // On whole points, and on the screens there are.
    return NSIntersectionRect(NSIntegralRect(r), pick_all());
}

- (void)look {
    if (!pick_windows) {
        if (!pick_dragging) [self offer];
        return;
    }
    NSRect at = NSZeroRect;
    pid_t pid = 0;
    NSPoint p = NSEvent.mouseLocation;
    _window = NSPointInRect(p, self.window.frame) ? vlad_window_at(p, &at, &pid) : 0;
    if (!_window) {
        [self clear];
        return;
    }
    _around = at;
    pick_glide(self, at, NO);
}

// ---- what is offered ----

// Finds what is under the pointer. What was offered stays until it is known.
- (void)offer {
    NSRect at = NSZeroRect;
    pid_t pid = 0;
    NSPoint p = NSEvent.mouseLocation;
    if (!NSPointInRect(p, self.window.frame)) {
        [self clear];
        return;
    }
    if (pick_instead) {
        uint32_t window = 0;
        NSArray<NSValue *> *parts = pick_instead(p, &window, &at);
        [self offered:parts of:window at:p];
        return;
    }
    uint32_t window = vlad_window_at(p, &at, &pid);
    if (!window) {
        [self offered:@[] of:0 at:p];
        return;
    }
    __weak VladPick *mine = self;
    CGPoint turned = pick_turned((NSRect){p, NSZeroSize}).origin;
    vlad_parts_at(turned, window, pid, pick_turned(at), ^(CGPoint q, uint32_t its, NSArray<NSValue *> *parts) {
        NSMutableArray<NSValue *> *back = [NSMutableArray array];
        for (NSValue *v in parts) [back addObject:[NSValue valueWithRect:pick_turned(v.rectValue)]];
        [mine offered:back of:its at:pick_turned((NSRect){NSPointFromCGPoint(q), NSZeroSize}).origin];
    });
}
- (void)offered:(NSArray<NSValue *> *)parts of:(uint32_t)window at:(NSPoint)p {
    if (!pick_over || pick_windows || pick_dragging || !NSPointInRect(NSEvent.mouseLocation, self.window.frame)) return;
    // The pointer has gone somewhere else meanwhile: that is on its way.
    if (parts.count && !NSPointInRect(NSEvent.mouseLocation, parts.lastObject.rectValue)) return;
    NSRect screen = self.window.frame;
    NSArray<NSValue *> *all = parts.count && NSEqualRects(parts.lastObject.rectValue, screen) ? parts : [parts arrayByAddingObject:[NSValue valueWithRect:screen]];
    NSUInteger first = vlad_parts_first(parts), part = (NSUInteger)MIN((NSInteger)all.count - 1, MAX(0, (NSInteger)first + pick_more));
    __weak VladPick *mine = self;
    void (^take)(void) = ^{
        VladPick *me = mine;
        if (!me) return;
        me->_waits = nil;
        me->_parts = all;
        me->_window = window;
        me->_around = parts.count ? parts.lastObject.rectValue : NSZeroRect;
        me->_first = first;
        me->_part = part;
        [me light:YES];
    };
    NSRect lit = _parts ? self.part : NSZeroRect, next = [self cut:all[part].rectValue];
    if (_parts && window == _window && vlad_parts_stays(lit, next, NSEvent.mouseLocation)) {
        _waits = nil;
    } else if (_parts && window == _window && !NSEqualRects(lit, next) && NSContainsRect(next, lit)) {
        // Only the first one starts to count: the pointer goes on moving meanwhile.
        BOOL counts = _waits != nil;
        _waits = take;
        if (!counts) {
            NSUInteger one = ++_waited;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(PICK_WAIT * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [mine waited:one]; });
        }
    } else {
        take();
    }
    // It moved on while that was found out.
    NSPoint now = NSEvent.mouseLocation;
    if (fabs(now.x - p.x) > 2 || fabs(now.y - p.y) > 2) [self offer];
}
- (void)waited:(NSUInteger)one {
    if (one == _waited && _waits && pick_over && !pick_windows && !pick_dragging) _waits();
}
// On whole points, and on the screens there are.
- (NSRect)cut:(NSRect)r { return NSIntersectionRect(NSIntegralRect(r), pick_all()); }
- (NSRect)part { return [self cut:_parts[_part].rectValue]; }
- (void)light:(BOOL)dyed {
    if (dyed) pick_glide(self, self.part, YES);
    else pick_show(self.part, YES, NO);
}
// One more, or one less, of what holds what: it stays so as the pointer moves.
- (void)grow:(NSInteger)by {
    if (!pick_over || pick_windows || pick_dragging || !_parts.count) return;
    _waits = nil;
    _part = (NSUInteger)MIN((NSInteger)_parts.count - 1, MAX(0, (NSInteger)_part + by));
    pick_more = (NSInteger)_part - (NSInteger)_first;
    [self light:YES];
}
- (void)scrollWheel:(NSEvent *)e {
    if (e.momentumPhase != NSEventPhaseNone) return;
    if (e.phase == NSEventPhaseBegan) pick_wheel = 0;
    pick_wheel += vlad_wheel_turned(e);
    CGFloat step = e.hasPreciseScrollingDeltas ? 30 : 1;
    if (fabs(pick_wheel) < step) return;
    [self grow:pick_wheel > 0 ? 1 : -1];
    pick_wheel = 0;
}
- (void)clear {
    _parts = nil;
    _waits = nil;
    pick_rest();
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (VladAside *p in pick_panels) ((VladPick *)p.contentView).frameOf.hidden = YES;
    [CATransaction commit];
}
- (void)point { [(pick_windows ? NSCursor.pointingHandCursor : NSCursor.crosshairCursor) set]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:pick_windows ? NSCursor.pointingHandCursor : NSCursor.crosshairCursor]; }
- (void)cursorUpdate:(NSEvent *)e { [self point]; }

- (void)mouseMoved:(NSEvent *)e { [self point]; [self look]; }
- (void)mouseEntered:(NSEvent *)e {
    // The keys go to where the pointer is, unless something is being dragged.
    if (pick_over && !pick_dragging) [self.window makeKeyWindow];
    [self point];
    if (!pick_dragging) [self look];
}
- (void)mouseExited:(NSEvent *)e {
    if (pick_dragging) return;
    _parts = nil;
    _waits = nil;
    // On another screen, what is there takes the place of this.
    for (VladAside *p in pick_panels) if (p != self.window && NSPointInRect(NSEvent.mouseLocation, p.frame)) return;
    [self clear];
}
- (void)rightMouseDown:(NSEvent *)e { pick_done(NSZeroRect, 0); }

- (void)mouseDown:(NSEvent *)e {
    if (!pick_over) return;
    for (VladAside *p in pick_panels) [(VladPick *)p.contentView unhint];
    if (pick_windows) {
        [self look];
        return;
    }
    // Off what is lit, the press is on what was about to be.
    if (_waits && !NSPointInRect(NSEvent.mouseLocation, self.part)) _waits();
    _waits = nil;
    // Held at any moment of it will do.
    pick_shift = !pick_words && (e.modifierFlags & NSEventModifierFlagShift);
    _from = _to = [self.window convertPointToScreen:e.locationInWindow];
    pick_dragging = YES;
}
- (void)mouseDragged:(NSEvent *)e {
    if (!pick_over || !pick_dragging) return;
    if (!pick_words && (e.modifierFlags & NSEventModifierFlagShift)) pick_shift = YES;
    NSPoint p = [self.window convertPointToScreen:e.locationInWindow];
    // With Space held it moves whole.
    if (_held) _from.x += p.x - _to.x, _from.y += p.y - _to.y;
    _to = p;
    // Until it is more than a slip of the hand, what was offered stays.
    if (_parts && NSWidth(self.chosen) < 4 && NSHeight(self.chosen) < 4) return;
    _parts = nil;
    pick_show(self.chosen, NO, YES);
}
- (void)mouseUp:(NSEvent *)e {
    if (!pick_over) return;
    if (!pick_words && (e.modifierFlags & NSEventModifierFlagShift)) pick_shift = YES;
    if (pick_windows) {
        if (!_window) return;
        pick_show(_around, NO, NO);
        pick_done(_around, _window);
        return;
    }
    if (!pick_dragging) return;
    pick_dragging = NO;
    NSRect r = self.chosen;
    // A click takes what is offered: a window whole, as it is; a part, or the
    // screen, as it is seen.
    if (_parts && NSPointInRect(NSEvent.mouseLocation, NSInsetRect(_parts[_part].rectValue, -PICK_GRIP, -PICK_GRIP))) {
        [self light:NO];
        if (_window && NSEqualRects(_parts[_part].rectValue, _around)) pick_done(_around, _window);
        else pick_done(self.part, 0);
        return;
    }
    // Or, with nothing there, nothing was chosen yet.
    if (r.size.width < 4 || r.size.height < 4) {
        [self clear];
        [self hint];
        return;
    }
    pick_show(r, NO, NO);
    pick_done(r, 0);
}

- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 53) {
        pick_done(NSZeroRect, 0);
    } else if (e.keyCode == 126 || e.keyCode == 125) {
        [self grow:e.keyCode == 126 ? 1 : -1];
    } else if (e.keyCode == 49) {
        if (pick_dragging) {
            _held = YES;
        } else if (!e.isARepeat) {
            pick_windows = !pick_windows;
            for (VladAside *p in pick_panels) {
                VladPick *view = (VladPick *)p.contentView;
                view.accessibilityLabel = view.said;
                [view hint];
                [view clear];
                [view look];
                [p invalidateCursorRectsForView:view];
            }
            [self point];
        }
    }
}
- (void)keyUp:(NSEvent *)e { if (e.keyCode == 49) _held = NO; }
@end

// What changes while one chooses. Another app that comes to the front takes the
// keyboard, and Esc is needed here; and what was offered may not be there.
static void pick_back(void) {
    if (!pick_over) return;
    for (VladAside *p in pick_panels) {
        if (!NSPointInRect(NSEvent.mouseLocation, p.frame)) continue;
        if (!p.isKeyWindow) [p makeKeyWindow];
        if (!pick_dragging) [(VladPick *)p.contentView look];
    }
}
static NSArray *pick_watching(void) {
    NSNotificationCenter *space = NSWorkspace.sharedWorkspace.notificationCenter;
    void (^back)(NSNotification *) = ^(NSNotification *note) { pick_back(); };
    return @[
        [space addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:back],
        [space addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:back],
        // The screens are others: these panels no longer cover them.
        [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { pick_done(NSZeroRect, 0); }],
    ];
}

static BOOL pick_all_of_it;

// Shows the crosshair in every screen. "over" gets what was chosen, from the
// bottom left, and the number of the window if it is one; nothing if given up.
// What was chosen stays framed until "vlad_pick_end". "words" if it is for the
// text in it.
void vlad_pick(BOOL words, void (^over)(NSRect r, uint32_t window)) {
    vlad_pick_end();
    pick_over = over;
    pick_words = words;
    pick_windows = pick_dragging = pick_shift = NO;
    pick_tall = pick_all_of_it;
    pick_more = 0;
    pick_wheel = 0;
    pick_panels = [NSMutableArray array];
    pick_lent = vlad_panel().isKeyWindow;
    vlad_allow_cursor();
    VladAside *first;
    for (NSScreen *s in NSScreen.screens) {
        VladAside *p = [[VladAside alloc] initWithFrame:s.frame];
        p.keys = YES;
        p.level = NSScreenSaverWindowLevel;
        p.acceptsMouseMovedEvents = YES;
        p.title = vlad_say(@"Take a Screenshot", @"Capturar un área");
        VladPick *view = [[VladPick alloc] initWithFrame:(NSRect){NSZeroPoint, s.frame.size} scale:s.backingScaleFactor];
        p.contentView = view;
        p.initialFirstResponder = view;
        [pick_panels addObject:p];
        [view hint];
        [p orderFrontRegardless];
        if (!first || NSPointInRect(NSEvent.mouseLocation, s.frame)) first = p;
    }
    pick_watch = pick_watching();
    [first makeKeyWindow];
    [first makeFirstResponder:first.contentView];
    [(VladPick *)first.contentView point];
    [(VladPick *)first.contentView look];
    // The panel gives the keyboard back as it closes, and Esc is needed here.
    __weak VladAside *mine = first;
    for (NSNumber *t in @[@0.25, @0.6]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (pick_over && mine && [pick_panels containsObject:mine] && !vlad_is_aside(NSApp.keyWindow)) [mine makeKeyWindow];
        });
    }
}

void vlad_pick_long(void (^over)(NSRect r, uint32_t window)) {
    pick_all_of_it = YES;
    vlad_pick(NO, over);
    pick_all_of_it = NO;
}
