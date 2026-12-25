// Choosing what goes in a picture of the screen: an area is dragged and dyes as
// it grows, or Space and a window. The frame waits around it, on the outside,
// until the picture is taken.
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
- (void)surround:(NSRect)r within:(NSRect)all dyed:(BOOL)dyed {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.hidden = NO;
    CGMutablePathRef out = CGPathCreateMutable();
    CGPathAddRect(out, NULL, all);
    CGPathAddRect(out, NULL, r);
    _shade.path = out;
    CGPathRelease(out);
    // On the outside: what is chosen is seen, and taken, as it is.
    CAShapeLayer *each[] = {_dye, _line, _dark};
    CGFloat grow[] = {0, 1, 2.5};
    for (int i = 0; i < 3; i++) {
        CGPathRef path = CGPathCreateWithRect(CGRectInset(r, -grow[i], -grow[i]), NULL);
        each[i].path = path;
        CGPathRelease(path);
    }
    _dye.hidden = !dyed;
    _tag.hidden = !dyed || r.size.width < 2 || r.size.height < 2;
    NSString *said = [NSString stringWithFormat:@"%.0f × %.0f", r.size.width, r.size.height];
    _size.string = said;
    CGFloat w = ceil([said sizeWithAttributes:@{NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium]}].width) + 18;
    // Under its corner; where there is no room, inside.
    CGFloat x = MAX(NSMinX(all) + 6, NSMaxX(r) - w), y = NSMaxY(r) + 9;
    if (y + 26 > NSMaxY(all)) y = NSMaxY(r) - 29, x -= 8;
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
@end

static NSMutableArray<VladAside *> *pick_panels;
static void (^pick_over)(NSRect r, uint32_t window);
static BOOL pick_windows, pick_dragging, pick_lent, pick_words;

static void pick_done(NSRect r, uint32_t window) {
    void (^over)(NSRect, uint32_t) = pick_over;
    pick_over = nil;
    if (over) over(r, window);
}

BOOL vlad_picking(void) { return pick_panels != nil; }

void vlad_pick_end(void) {
    if (!pick_panels) return;
    pick_over = nil;
    for (VladAside *p in pick_panels) [p orderOut:nil];
    pick_panels = nil;
    [NSCursor.arrowCursor set];
    // The panel lent the keyboard: it gets it back if it still wants it.
    if (pick_lent && vlad_panel().canBecomeKeyWindow) [vlad_panel() makeKeyWindow];
}

// The window under a point, and where it is, both from the bottom left.
static uint32_t pick_window(NSPoint p, NSRect *frame) {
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
        return [w[(id)kCGWindowNumber] unsignedIntValue];
    }
    return 0;
}

@implementation VladPick {
    VladFrame *_frame;
    NSPoint _from, _to;
    BOOL _held;
    uint32_t _window;
    NSRect _around;
    NSView *_hint;
}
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
        : vlad_say(@"Drag over text to copy it  ·  Space: a window  ·  Esc: cancel", @"Arrastra sobre un texto para copiarlo  ·  Espacio: una ventana  ·  Esc: cancelar");
    return pick_windows ? vlad_say(@"Click a window  ·  Space: an area  ·  Esc: cancel", @"Clic en una ventana  ·  Espacio: un área  ·  Esc: cancelar")
        : vlad_say(@"Drag over an area  ·  Space: a window  ·  Esc: cancel", @"Arrastra sobre un área  ·  Espacio: una ventana  ·  Esc: cancelar");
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
    // On whole points, and on this screen.
    return NSIntersectionRect(NSIntegralRect(r), self.bounds);
}
- (NSRect)global:(NSRect)r { return [self.window convertRectToScreen:[self convertRect:r toView:nil]]; }

- (void)look {
    if (!pick_windows) {
        if (!pick_dragging) [self clear];
        return;
    }
    NSRect at = NSZeroRect;
    NSPoint p = NSEvent.mouseLocation;
    _window = NSPointInRect(p, self.window.frame) ? pick_window(p, &at) : 0;
    if (!_window) {
        [self clear];
        return;
    }
    _around = at;
    [_frame surround:[self convertRect:[self.window convertRectFromScreen:at] fromView:nil] within:self.bounds dyed:YES];
}
- (void)clear {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _frame.hidden = YES;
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
}
- (void)mouseExited:(NSEvent *)e { if (!pick_dragging) [self clear]; }
- (void)rightMouseDown:(NSEvent *)e { pick_done(NSZeroRect, 0); }

- (void)mouseDown:(NSEvent *)e {
    if (!pick_over) return;
    for (VladAside *p in pick_panels) [(VladPick *)p.contentView unhint];
    if (pick_windows) {
        [self look];
        return;
    }
    _from = _to = [self convertPoint:e.locationInWindow fromView:nil];
    pick_dragging = YES;
}
- (void)mouseDragged:(NSEvent *)e {
    if (!pick_over || !pick_dragging) return;
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    // With Space held it moves whole.
    if (_held) _from.x += p.x - _to.x, _from.y += p.y - _to.y;
    _to = p;
    [_frame surround:self.chosen within:self.bounds dyed:YES];
}
- (void)mouseUp:(NSEvent *)e {
    if (!pick_over) return;
    if (pick_windows) {
        if (!_window) return;
        NSRect here = [self convertRect:[self.window convertRectFromScreen:_around] fromView:nil];
        [_frame surround:here within:self.bounds dyed:NO];
        pick_done(_around, _window);
        return;
    }
    if (!pick_dragging) return;
    pick_dragging = NO;
    NSRect r = self.chosen;
    // A click, or a slip of the hand: nothing was chosen yet.
    if (r.size.width < 4 || r.size.height < 4) {
        [self clear];
        [self hint];
        return;
    }
    [_frame surround:r within:self.bounds dyed:NO];
    pick_done([self global:r], 0);
}

- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 53) {
        pick_done(NSZeroRect, 0);
    } else if (e.keyCode == 49) {
        if (pick_dragging) {
            _held = YES;
        } else if (!e.isARepeat) {
            pick_windows = !pick_windows;
            for (VladAside *p in pick_panels) {
                VladPick *view = (VladPick *)p.contentView;
                view.accessibilityLabel = view.said;
                [view hint];
                [view look];
                [p invalidateCursorRectsForView:view];
            }
            [self point];
        }
    }
}
- (void)keyUp:(NSEvent *)e { if (e.keyCode == 49) _held = NO; }
@end

// Shows the crosshair in every screen. "over" gets what was chosen, from the
// bottom left, and the number of the window if it is one; nothing if given up.
// What was chosen stays framed until "vlad_pick_end". "words" if it is for the
// text in it.
void vlad_pick(BOOL words, void (^over)(NSRect r, uint32_t window)) {
    vlad_pick_end();
    pick_over = over;
    pick_words = words;
    pick_windows = pick_dragging = NO;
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
    [first makeKeyWindow];
    [first makeFirstResponder:first.contentView];
    [(VladPick *)first.contentView point];
    // The panel gives the keyboard back as it closes, and Esc is needed here.
    __weak VladAside *mine = first;
    for (NSNumber *t in @[@0.25, @0.6]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (pick_over && mine && [pick_panels containsObject:mine] && !vlad_is_aside(NSApp.keyWindow)) [mine makeKeyWindow];
        });
    }
}
