// The window of the settings: a floating pane of glass of its own, beside the
// island. Blood says what it shows, a line per thing (see "sheet_text" in
// settings.blood), and what is touched goes back as news. It is AppKit and not a
// second window of Blood's: with two of those it would wake sixty times a second
// for as long as both were open.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>

#import "sheet.h"

// The news the window makes by itself: see SHEET_* in settings.blood.
enum { SHEET_CLOSE = 0, SHEET_CUSTOM = 11, SHEET_SETTLED = 19, SHEET_CHOOSING = 35 };
// Controls that are only of this side.
enum { OWN_TABS = -1, OWN_CLOSE = -2, OWN_OTHER = -3 };

static const CGFloat SHEET_W = 420, SHEET_H = 600, SIDE = 16, INSET = 12, HEAD = 48, TABS = 30;
// The knob, at rest and what it grows while pressed.
static const CGFloat KNOB_W = 31, KNOB_H = 20, GROW_W = 10, GROW_H = 8;
static const CGFloat TRACK_W = 52, TRACK_H = 24, AIR = 6;

// The colour of what is on and how lively it moves, as Blood says.
static uint32_t vlad_accent = VLAD_RED;
static int vlad_pace = 1;
BOOL vlad_by_keys;
// For the checks: as if the system asked for less motion or transparency.
static int vlad_pretend_calm = -1, vlad_pretend_solid = -1;

void vlad_sheet_pretend(int calm, int solid) {
    vlad_pretend_calm = calm;
    vlad_pretend_solid = solid;
}

BOOL vlad_calm(void) {
    return vlad_pretend_calm >= 0 ? vlad_pretend_calm : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

BOOL vlad_solid(void) {
    return vlad_pretend_solid >= 0 ? vlad_pretend_solid : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency;
}

BOOL vlad_contrasty(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast; }

NSColor *vlad_white(CGFloat alpha) { return [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:alpha]; }

NSColor *vlad_rgb(uint32_t colour, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:(colour >> 16 & 255) / 255.0 green:(colour >> 8 & 255) / 255.0
        blue:(colour & 255) / 255.0 alpha:alpha];
}

NSBezierPath *vlad_capsule(NSRect r) {
    CGFloat round = MIN(r.size.width, r.size.height) / 2;
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:round yRadius:round];
}

void vlad_fill(NSRect r, NSColor *colour) {
    [colour setFill];
    [vlad_capsule(r) fill];
}

void vlad_words(NSString *text, NSRect in, CGFloat size, NSFontWeight weight, CGFloat alpha) {
    NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight],
        NSForegroundColorAttributeName: vlad_white(alpha)};
    NSSize s = [text sizeWithAttributes:look];
    [text drawAtPoint:NSMakePoint(NSMidX(in) - s.width / 2, NSMidY(in) - s.height / 2) withAttributes:look];
}

// ---- springs ----

// Advances it; NO once it is still.
BOOL vlad_spring(VladSpring *s, CGFloat dt) {
    static const CGFloat stiff[3] = {260, 420, 560}, damp[3] = {32, 30, 26};
    int pace = MIN(MAX(vlad_pace, 0), 2);
    for (CGFloat left = dt; left > 0 && !vlad_calm(); left -= 0.004) {
        CGFloat step = MIN(left, 0.004);
        s->v += ((s->to - s->x) * stiff[pace] - s->v * damp[pace]) * step;
        s->x += s->v * step;
    }
    if (vlad_calm() || (fabs(s->to - s->x) < 0.002 && fabs(s->v) < 0.04)) {
        s->x = s->to;
        s->v = 0;
        return NO;
    }
    return YES;
}

void vlad_snap(VladSpring *s, CGFloat to) { *s = (VladSpring){to, 0, to}; }

static void vlad_sheet_close(void);

// ---- a control ----

@implementation VladControl
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) _enabled = YES;
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return self.enabled; }
- (BOOL)canBecomeKeyView { return self.enabled && !self.hiddenOrHasHiddenAncestor; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)becomeFirstResponder {
    [self scrollRectToVisible:NSInsetRect(self.bounds, 0, -16)];
    self.needsDisplay = YES;
    return YES;
}
- (BOOL)resignFirstResponder {
    self.needsDisplay = YES;
    return YES;
}
- (void)keyDown:(NSEvent *)e {
    vlad_by_keys = YES;
    self.needsDisplay = YES;
    if (e.keyCode == 48) {
        if (e.modifierFlags & NSEventModifierFlagShift) [self.window selectPreviousKeyView:self];
        else [self.window selectNextKeyView:self];
    } else if (e.keyCode == 53) {
        [self.window cancelOperation:self];
    } else if (![self key:e.keyCode]) {
        [super keyDown:e];
    }
}
- (BOOL)key:(unsigned short)code { return NO; }
- (BOOL)step:(CGFloat)dt { return NO; }
// Draws only while something moves: at rest there is no link and nothing wakes.
- (void)move {
    self.needsDisplay = YES;
    if (vlad_calm()) {
        [self step:0];
        return;
    }
    if (self.link || !self.window) return;
    self.last = 0;
    self.link = [self displayLinkWithTarget:self selector:@selector(tick:)];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)tick:(CADisplayLink *)link {
    CGFloat dt = self.last ? link.timestamp - self.last : 1.0 / 60;
    self.last = link.timestamp;
    if (![self step:MIN(dt, 1.0 / 30)]) [self rest];
    self.needsDisplay = YES;
}
- (void)rest {
    [self.link invalidate];
    self.link = nil;
}
- (void)viewDidMoveToWindow {
    if (!self.window) [self rest];
}
- (void)ring:(NSRect)around {
    if (!vlad_by_keys || self.window.firstResponder != self) return;
    NSBezierPath *path = vlad_capsule(around);
    path.lineWidth = 1.5;
    [vlad_white(0.92) setStroke];
    [path stroke];
}
- (BOOL)isAccessibilityElement { return YES; }
- (NSString *)accessibilityLabel { return self.name; }
- (NSString *)accessibilityHelp { return self.about; }
- (BOOL)isAccessibilityEnabled { return self.enabled; }
- (BOOL)isAccessibilityFocused { return self.window.firstResponder == self; }
- (void)setAccessibilityFocused:(BOOL)focused {
    if (focused) [self.window makeFirstResponder:self];
}
@end

// ---- the knob ----

// One lens of glass for all of them, on whichever is being touched: at rest
// there is none, so there is never glass over glass.
API_AVAILABLE(macos(26.0))
@interface VladLens : NSGlassEffectView
@end
@implementation VladLens
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (BOOL)isAccessibilityElement { return NO; }
@end

NSView *vlad_lens_new(void) {
    if (@available(macOS 26.0, *)) {
        VladLens *glass = [[VladLens alloc] initWithFrame:NSZeroRect];
        glass.style = NSGlassEffectViewStyleClear;
        // As on the island: bends without frosting, and the clear style above
        // is what remains should this go away.
        @try {
            [glass setValue:@11 forKey:@"_variant"];
        } @catch (NSException *e) {
            (void)e;
        }
        return glass;
    }
    return nil;
}

static NSView *vlad_lens;
static __weak NSView *vlad_lens_on;

static void vlad_lens_over(NSView *owner, NSRect knob, CGFloat press) {
    NSView *root = owner.window.contentView;
    if (press <= 0.02 || !root || vlad_solid()) {
        if (vlad_lens_on == owner || !vlad_lens_on) {
            [vlad_lens removeFromSuperview];
            vlad_lens_on = nil;
        }
        return;
    }
    if (@available(macOS 26.0, *)) {
        if (!vlad_lens) vlad_lens = vlad_lens_new();
        if (vlad_lens.superview != root) [root addSubview:vlad_lens];
        vlad_lens_on = owner;
        NSRect r = [owner convertRect:knob toView:root];
        vlad_lens.frame = r;
        ((NSGlassEffectView *)vlad_lens).cornerRadius = r.size.height / 2;
        vlad_lens.alphaValue = MIN(press * 1.5, 1);
    }
}

// What a switch and a slider share: a wide knob that is solid white at rest
// and, while pressed, grows and clears to show the track under it.
@interface VladKnobbed : VladControl {
@public
    VladSpring pos, press;
    BOOL pressing;
}
@property CFTimeInterval pressed;
- (NSRect)knob;
- (void)down;
- (void)up;
@end

@implementation VladKnobbed
- (NSPoint)centre { return NSZeroPoint; }
- (NSRect)knob {
    NSPoint c = [self centre];
    CGFloat p = MIN(MAX(press.x, 0), 1.1), w = KNOB_W + GROW_W * p, h = KNOB_H + GROW_H * p;
    return NSMakeRect(c.x - w / 2, c.y - h / 2, w, h);
}
- (void)drawKnob {
    CGFloat p = MIN(MAX(press.x, 0), 1);
    NSBezierPath *path = vlad_capsule([self knob]);
    [NSGraphicsContext saveGraphicsState];
    if (p < 0.5) {
        NSShadow *under = [NSShadow new];
        under.shadowBlurRadius = 3;
        under.shadowOffset = NSMakeSize(0, -1);
        under.shadowColor = [NSColor colorWithWhite:0 alpha:0.35 * (1 - 2 * p)];
        [under set];
    }
    // With less transparency it stays solid and only grows.
    CGFloat fill = vlad_solid() ? 1 : 1 - 0.9 * p;
    [vlad_white(self.enabled ? fill : 0.6) setFill];
    [path fill];
    [NSGraphicsContext restoreGraphicsState];
    if (p > 0.01) {
        path.lineWidth = 1;
        [vlad_white(0.65 * p) setStroke];
        [path stroke];
    }
}
- (void)down {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(letGo) object:nil];
    pressing = YES;
    press.to = 1;
    self.pressed = CACurrentMediaTime();
    [self move];
}
// A tap too shows the glass for a moment.
- (void)up {
    pressing = NO;
    CFTimeInterval left = 0.16 - (CACurrentMediaTime() - self.pressed);
    if (left > 0 && !vlad_calm()) [self performSelector:@selector(letGo) withObject:nil afterDelay:left];
    else [self letGo];
}
- (void)letGo {
    if (pressing) return;
    press.to = 0;
    [self move];
}
- (BOOL)step:(CGFloat)dt {
    BOOL slid = vlad_spring(&pos, dt), grown = vlad_spring(&press, dt);
    vlad_lens_over(self, [self knob], press.x);
    return slid || grown;
}
- (void)rest {
    [super rest];
    vlad_lens_over(self, [self knob], press.x);
}
@end

// ---- a switch ----

@interface VladSwitch : VladKnobbed {
    NSPoint from;
    CGFloat was;
    BOOL moved;
}
@property BOOL on, shown;
@end

@implementation VladSwitch
- (NSPoint)centre { return NSMakePoint(AIR + 2 + KNOB_W / 2 + pos.x * (TRACK_W - 4 - KNOB_W), AIR + TRACK_H / 2); }
- (void)drawRect:(NSRect)dirty {
    NSRect track = NSMakeRect(AIR, AIR, TRACK_W, TRACK_H);
    CGFloat k = MIN(MAX(pos.x, 0), 1), seen = self.enabled ? 1 : 0.4;
    CGContextRef to = NSGraphicsContext.currentContext.CGContext;
    CGContextSetAlpha(to, seen);
    // Off is hollow and on is filled, so that they differ without colour too.
    vlad_fill(track, vlad_white(0.08));
    NSBezierPath *edge = vlad_capsule(NSInsetRect(track, 0.75, 0.75));
    edge.lineWidth = 1.5;
    [vlad_white((vlad_contrasty() ? 0.85 : 0.45) * (1 - k)) setStroke];
    [edge stroke];
    vlad_fill(track, vlad_rgb(vlad_accent, k));
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldDifferentiateWithoutColor) {
        vlad_fill(NSMakeRect(AIR + 9, AIR + 7, 2, TRACK_H - 14), vlad_white(k));
        NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(AIR + TRACK_W - 15, AIR + 8, 8, 8)];
        ring.lineWidth = 1.5;
        [vlad_white(0.8 * (1 - k)) setStroke];
        [ring stroke];
    }
    [self drawKnob];
    CGContextSetAlpha(to, 1);
    [self ring:NSInsetRect(track, -4, -4)];
}
- (void)show:(BOOL)on {
    BOOL changed = on != self.shown;
    self.on = self.shown = on;
    if (!self.window.visible) vlad_snap(&pos, on);
    else pos.to = on;
    [self move];
    if (changed) NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
}
// Blood has the last word: what it does not take goes back.
- (void)say:(BOOL)want {
    self.shown = want;
    pos.to = want;
    vlad_tell(VLAD_SHEET, self.ident, want);
    [self move];
    NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(agree) object:nil];
    [self performSelector:@selector(agree) withObject:nil afterDelay:0.6];
}
- (void)agree {
    if (self.shown != self.on) [self show:self.on];
}
- (void)mouseDown:(NSEvent *)e {
    if (!self.enabled) return;
    vlad_by_keys = NO;
    from = [self convertPoint:e.locationInWindow fromView:nil];
    was = pos.x;
    moved = NO;
    [self down];
}
- (void)mouseDragged:(NSEvent *)e {
    if (!self.enabled || !pressing) return;
    CGFloat by = [self convertPoint:e.locationInWindow fromView:nil].x - from.x;
    if (fabs(by) > 3) moved = YES;
    if (!moved) return;
    vlad_snap(&pos, MIN(MAX(was + by / (TRACK_W - 4 - KNOB_W), 0), 1));
    [self move];
}
- (void)mouseUp:(NSEvent *)e {
    if (!self.enabled || !pressing) return;
    BOOL inside = NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds);
    BOOL want = moved ? pos.x > 0.5 : inside ? !self.shown : self.shown;
    if (want != self.shown) [self say:want];
    else {
        pos.to = want;
        [self move];
    }
    [self up];
}
- (BOOL)press {
    if (!self.enabled) return NO;
    [self down];
    [self say:!self.shown];
    [self up];
    return YES;
}
- (BOOL)key:(unsigned short)code { return (code == 49 || code == 36) && [self press]; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityCheckBoxRole; }
- (NSAccessibilitySubrole)accessibilitySubrole { return NSAccessibilitySwitchSubrole; }
- (id)accessibilityValue { return @(self.shown); }
- (BOOL)accessibilityPerformPress { return [self press]; }
@end

// ---- a slider ----

@interface VladSlider : VladKnobbed {
    CGFloat grab;
}
@property NSInteger value, lo, hi, by;
@property(copy) NSString *said;
@end

@implementation VladSlider
- (CGFloat)span { return self.bounds.size.width - 2 * AIR - KNOB_W; }
- (NSPoint)centre { return NSMakePoint(AIR + KNOB_W / 2 + pos.x * [self span], self.bounds.size.height / 2); }
- (CGFloat)part:(NSInteger)value { return self.hi > self.lo ? (CGFloat)(value - self.lo) / (self.hi - self.lo) : 0; }
- (void)drawRect:(NSRect)dirty {
    CGFloat mid = self.bounds.size.height / 2;
    NSRect track = NSMakeRect(AIR, mid - 3, self.bounds.size.width - 2 * AIR, 6);
    vlad_fill(track, vlad_white(vlad_contrasty() ? 0.4 : 0.18));
    NSRect full = track;
    full.size.width = [self centre].x - AIR;
    vlad_fill(full, vlad_rgb(vlad_accent, 1));
    [self drawKnob];
    [self ring:NSInsetRect([self knob], -4, -4)];
}
- (void)show:(NSInteger)value said:(NSString *)said {
    self.said = said;
    if (pressing) return;
    BOOL changed = value != self.value;
    self.value = value;
    if (!self.window.visible) vlad_snap(&pos, [self part:value]);
    else pos.to = [self part:value];
    [self move];
    if (changed) NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
}
- (void)say:(NSInteger)value {
    value = MIN(MAX(value, self.lo), self.hi);
    if (value == self.value) return;
    self.value = value;
    vlad_tell(VLAD_SHEET, self.ident, value);
}
- (void)point:(NSEvent *)e {
    CGFloat x = [self convertPoint:e.locationInWindow fromView:nil].x - grab;
    CGFloat part = MIN(MAX((x - AIR - KNOB_W / 2) / MAX([self span], 1), 0), 1);
    vlad_snap(&pos, part);
    [self say:self.lo + (NSInteger)llround(part * (self.hi - self.lo))];
    [self move];
}
- (void)mouseDown:(NSEvent *)e {
    vlad_by_keys = NO;
    CGFloat off = [self convertPoint:e.locationInWindow fromView:nil].x - [self centre].x;
    // Taken by the knob it does not jump.
    grab = fabs(off) <= KNOB_W / 2 + 4 ? off : 0;
    [self down];
    [self point:e];
}
- (void)mouseDragged:(NSEvent *)e {
    if (pressing) [self point:e];
}
- (void)mouseUp:(NSEvent *)e {
    if (!pressing) return;
    [self up];
    vlad_tell(VLAD_SHEET, SHEET_SETTLED, 0);
}
- (void)nudge:(NSInteger)by {
    [self say:self.value + by];
    pos.to = [self part:self.value];
    [self move];
    vlad_tell(VLAD_SHEET, SHEET_SETTLED, 0);
    NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
}
- (BOOL)key:(unsigned short)code {
    switch (code) {
        case 123: case 125: [self nudge:-self.by]; return YES;
        case 124: case 126: [self nudge:self.by]; return YES;
        case 115: [self nudge:self.lo - self.value]; return YES;
        case 119: [self nudge:self.hi - self.value]; return YES;
        case 116: [self nudge:5 * self.by]; return YES;
        case 121: [self nudge:-5 * self.by]; return YES;
    }
    return NO;
}
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilitySliderRole; }
- (id)accessibilityValue { return @(self.value); }
- (NSString *)accessibilityValueDescription { return self.said; }
- (id)accessibilityMinValue { return @(self.lo); }
- (id)accessibilityMaxValue { return @(self.hi); }
- (NSAccessibilityOrientation)accessibilityOrientation { return NSAccessibilityOrientationHorizontal; }
- (BOOL)accessibilityPerformIncrement {
    [self nudge:self.by];
    return YES;
}
- (BOOL)accessibilityPerformDecrement {
    [self nudge:-self.by];
    return YES;
}
@end

// ---- one of several: segments, or colours ----

@implementation VladOption
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)mouseDown:(NSEvent *)e {
    vlad_by_keys = NO;
    [self.of choose:self.at];
}
- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityRadioButtonRole; }
- (NSString *)accessibilityLabel { return self.name; }
- (id)accessibilityValue { return @(self.of.chosen == self.at); }
- (BOOL)accessibilityPerformPress {
    [self.of choose:self.at];
    return YES;
}
@end

static const CGFloat DOT = 22, CELL = 31;

@implementation VladChoices
- (NSRect)cell:(NSInteger)at {
    if (self.colours) return NSMakeRect(at * CELL, 0, CELL, self.bounds.size.height);
    CGFloat w = self.bounds.size.width / MAX(self.titles.count, 1);
    return NSMakeRect(at * w, 0, w, self.bounds.size.height);
}
// Its options, one view each: they are what a screen reader and a click find.
- (void)offer:(NSArray<NSString *> *)names chosen:(NSInteger)chosen {
    if (self.subviews.count != names.count) {
        for (NSView *old in self.subviews.copy) [old removeFromSuperview];
        for (NSUInteger i = 0; i < names.count; i++) {
            VladOption *one = [[VladOption alloc] initWithFrame:NSZeroRect];
            one.at = i;
            one.of = self;
            [self addSubview:one];
        }
    }
    for (NSUInteger i = 0; i < names.count; i++) {
        VladOption *one = (VladOption *)self.subviews[i];
        one.name = names[i];
        one.frame = [self cell:i];
    }
    BOOL changed = chosen != self.chosen;
    self.chosen = chosen;
    if (!self.window.visible) vlad_snap(&pill, chosen);
    else pill.to = chosen;
    [self move];
    if (changed && chosen >= 0 && chosen < (NSInteger)self.subviews.count) {
        NSAccessibilityPostNotification(self.subviews[chosen], NSAccessibilityValueChangedNotification);
    }
}
- (BOOL)step:(CGFloat)dt { return vlad_spring(&pill, dt); }
- (void)choose:(NSInteger)at {
    if (at < 0 || at >= (NSInteger)self.subviews.count || at == self.chosen) return;
    self.chosen = at;
    pill.to = at;
    [self move];
    if (self.picked) self.picked(at);
    else vlad_tell(VLAD_SHEET, self.ident, at);
    if (at < (NSInteger)self.subviews.count) {
        NSAccessibilityPostNotification(self.subviews[at], NSAccessibilityValueChangedNotification);
    }
}
- (BOOL)key:(unsigned short)code {
    NSInteger last = self.subviews.count - 1, at = self.chosen;
    switch (code) {
        case 123: case 126: at = at < 0 ? last : MAX(at - 1, 0); break;
        case 124: case 125: at = MIN(at + 1, last); break;
        case 115: at = 0; break;
        case 119: at = last; break;
        default: return NO;
    }
    [self choose:at];
    return YES;
}
- (void)drawRect:(NSRect)dirty {
    CGFloat mid = self.bounds.size.height / 2;
    if (self.colours) {
        for (NSUInteger i = 0; i < self.colours.count; i++) {
            NSRect dot = NSMakeRect(i * CELL + (CELL - DOT) / 2, mid - DOT / 2, DOT, DOT);
            vlad_fill(dot, vlad_rgb(self.colours[i].unsignedIntValue, 1));
            NSBezierPath *edge = vlad_capsule(NSInsetRect(dot, 0.5, 0.5));
            [vlad_white(vlad_contrasty() ? 0.8 : 0.3) setStroke];
            [edge stroke];
            if ((NSInteger)i != self.chosen) continue;
            NSBezierPath *round = vlad_capsule(NSInsetRect(dot, -3.5, -3.5));
            round.lineWidth = 2;
            [vlad_white(1) setStroke];
            [round stroke];
        }
        if (self.chosen >= 0) [self ring:NSInsetRect(NSMakeRect(self.chosen * CELL + (CELL - DOT) / 2, mid - DOT / 2, DOT, DOT), -7, -7)];
        else [self ring:NSInsetRect(self.bounds, -2, -2)];
        return;
    }
    vlad_fill(self.bounds, vlad_white(0.1));
    if (self.chosen >= 0 && self.titles.count) {
        NSRect on = [self cell:0];
        on.origin.x = pill.x * on.size.width;
        vlad_fill(NSInsetRect(on, 2, 2), vlad_white(vlad_contrasty() ? 0.45 : 0.28));
    }
    for (NSUInteger i = 0; i < self.titles.count; i++) {
        BOOL on = (NSInteger)i == self.chosen;
        vlad_words(self.titles[i], [self cell:i], 12.5, on ? NSFontWeightSemibold : NSFontWeightMedium, on ? 1 : 0.82);
    }
    [self ring:NSInsetRect(self.bounds, -2, -2)];
}
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityRadioGroupRole; }
@end

// ---- a button ----

@implementation VladButton
- (void)drawRect:(NSRect)dirty {
    CGContextRef to = NSGraphicsContext.currentContext.CGContext;
    CGContextSetAlpha(to, self.enabled ? 1 : 0.4);
    vlad_fill(self.bounds, vlad_white(held ? 0.3 : 0.16));
    NSRect words = self.bounds;
    if (self.dot >= 0) {
        NSRect dot = NSMakeRect(10, NSMidY(self.bounds) - 7, 14, 14);
        vlad_fill(dot, vlad_rgb((uint32_t)self.dot, 1));
        [vlad_white(self.marked ? 1 : 0.3) setStroke];
        NSBezierPath *edge = vlad_capsule(NSInsetRect(dot, self.marked ? -2.5 : 0.5, self.marked ? -2.5 : 0.5));
        edge.lineWidth = self.marked ? 2 : 1;
        [edge stroke];
        words = NSMakeRect(24, 0, self.bounds.size.width - 26, self.bounds.size.height);
    }
    vlad_words(self.title, words, 12.5, NSFontWeightMedium, 1);
    CGContextSetAlpha(to, 1);
    [self ring:NSInsetRect(self.bounds, 1, 1)];
}
- (BOOL)press {
    if (!self.enabled || !self.fire) return NO;
    self.fire();
    return YES;
}
- (void)mouseDown:(NSEvent *)e {
    if (!self.enabled) return;
    vlad_by_keys = NO;
    held = YES;
    self.needsDisplay = YES;
}
- (void)mouseUp:(NSEvent *)e {
    if (!held) return;
    held = NO;
    self.needsDisplay = YES;
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self press];
}
- (BOOL)key:(unsigned short)code { return (code == 49 || code == 36) && [self press]; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (BOOL)accessibilityPerformPress { return [self press]; }
@end

// ---- a shortcut, chosen by pressing it ----

// What Blood reads as none: CHORD_NONE in chords.blood.
static const uint64_t NO_CHORD = 0xFFFF;

@interface VladChord : VladButton
@property BOOL listens;
@property(strong) id monitor;
- (void)stop;
@end

static __weak VladChord *vlad_listening;

@implementation VladChord
- (void)listen {
    [vlad_listening stop];
    vlad_listening = self;
    self.listens = YES;
    self.needsDisplay = YES;
    [self.window makeFirstResponder:self];
    // Before the window takes ⌘W and the like for itself.
    __weak VladChord *me = self;
    self.monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e) {
        if (!me.listens || e.window != me.window) return e;
        [me take:e];
        return nil;
    }];
    vlad_tell(VLAD_SHEET, SHEET_CHOOSING, 1);
    NSAccessibilityPostNotificationWithUserInfo(self, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: vlad_say(@"Press the new shortcut. Escape leaves it as it was, Delete takes it off.",
            @"Pulsa el atajo nuevo. Escape lo deja como estaba, Borrar lo quita."), NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}
- (void)stop {
    if (!self.listens) return;
    self.listens = NO;
    if (self.monitor) [NSEvent removeMonitor:self.monitor];
    self.monitor = nil;
    vlad_listening = nil;
    self.needsDisplay = YES;
    vlad_tell(VLAD_SHEET, SHEET_CHOOSING, 0);
}
- (void)take:(NSEvent *)e {
    NSEventModifierFlags f = e.modifierFlags;
    uint64_t with = (f & NSEventModifierFlagControl ? 1 : 0) | (f & NSEventModifierFlagOption ? 2 : 0)
        | (f & NSEventModifierFlagShift ? 4 : 0) | (f & NSEventModifierFlagCommand ? 8 : 0);
    if (e.ARepeat) return;
    if (!with && e.keyCode == 48) {
        // Tab goes on, as in the rest of the window.
        [self stop];
        [self.window selectNextKeyView:self];
        return;
    }
    if (with || e.keyCode != 53) {
        uint64_t value = NO_CHORD;
        if (with || (e.keyCode != 51 && e.keyCode != 117)) {
            NSString *plain = [e charactersByApplyingModifiers:0] ?: @"";
            NSString *one = plain.length ? [plain substringToIndex:1].uppercaseString : @"";
            value = e.keyCode | with << 16 | (uint64_t)(one.length ? [one characterAtIndex:0] : 0) << 24;
        }
        vlad_tell(VLAD_SHEET, self.ident, value);
    }
    [self stop];
}
- (BOOL)press {
    if (self.listens) [self stop];
    else [self listen];
    return YES;
}
- (void)keyDown:(NSEvent *)e {
    if (self.listens) [self take:e];
    else [super keyDown:e];
}
- (BOOL)resignFirstResponder {
    [self stop];
    return [super resignFirstResponder];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) [self stop];
}
- (void)drawRect:(NSRect)dirty {
    NSString *kept = self.title;
    if (self.listens) self.title = vlad_say(@"Press it…", @"Púlsalo…");
    else if (!kept.length) self.title = vlad_say(@"None", @"Ninguno");
    self.marked = self.listens;
    [super drawRect:dirty];
    if (self.listens) {
        NSBezierPath *edge = vlad_capsule(NSInsetRect(self.bounds, 1, 1));
        edge.lineWidth = 1.5;
        [vlad_white(0.92) setStroke];
        [edge stroke];
    }
    self.title = kept;
}
- (id)accessibilityValue { return self.title.length ? self.title : vlad_say(@"None", @"Ninguno"); }
@end

// ---- the colour of one's own ----

@interface VladPicker : NSObject
@end
@implementation VladPicker
- (void)picked:(NSColorPanel *)panel {
    NSColor *colour = [panel.color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!colour) return;
    uint64_t rgb = (uint64_t)llround(colour.redComponent * 255) << 16
        | (uint64_t)llround(colour.greenComponent * 255) << 8 | (uint64_t)llround(colour.blueComponent * 255);
    vlad_tell(VLAD_SHEET, SHEET_CUSTOM, rgb);
    // Written down once the hand stops.
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(settle) object:nil];
    [self performSelector:@selector(settle) withObject:nil afterDelay:0.4];
}
- (void)settle { vlad_tell(VLAD_SHEET, SHEET_SETTLED, 0); }
@end

// The system's panel of colours, named in Vlad's language.
static void vlad_name_colours(void) {
    if (NSColorPanel.sharedColorPanelExists) NSColorPanel.sharedColorPanel.title = vlad_say(@"Colors", @"Colores");
}

static void vlad_pick_colour(uint32_t now) {
    static VladPicker *picker;
    if (!picker) picker = [VladPicker new];
    NSColorPanel *panel = NSColorPanel.sharedColorPanel;
    [panel setTarget:nil];
    panel.showsAlpha = NO;
    panel.color = vlad_rgb(now, 1);
    panel.continuous = YES;
    [panel setTarget:picker];
    [panel setAction:@selector(picked:)];
    // Like the settings: it takes clicks without bringing Vlad to the front.
    panel.styleMask |= NSWindowStyleMaskNonactivatingPanel;
    panel.level = NSStatusWindowLevel + 1;
    panel.hidesOnDeactivate = NO;
    vlad_name_colours();
    [panel makeKeyAndOrderFront:nil];
    [panel orderFrontRegardless];
}

static void vlad_put_away_colours(void) {
    if (!NSColorPanel.sharedColorPanelExists) return;
    [NSColorPanel.sharedColorPanel setTarget:nil];
    [NSColorPanel.sharedColorPanel orderOut:nil];
}

// ---- what holds them ----

@interface VladCard : NSView
@property(copy) NSArray<NSNumber *> *rules;
@end
@implementation VladCard
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    [vlad_white(0.11) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:14 yRadius:14] fill];
    [vlad_white(0.1) setFill];
    for (NSNumber *y in self.rules) NSRectFillUsingOperation(NSMakeRect(INSET, y.doubleValue, self.bounds.size.width - 2 * INSET, 1), NSCompositingOperationSourceOver);
}
@end

@implementation VladFlipped
- (BOOL)isFlipped { return YES; }
@end

@implementation VladTitle
- (NSView *)hitTest:(NSPoint)point { return nil; }
@end

NSTextField *vlad_label(Class kind, NSString *text, CGFloat size, NSFontWeight weight, CGFloat alpha, CGFloat width) {
    NSTextField *label = [kind wrappingLabelWithString:text];
    label.selectable = NO;
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = vlad_white(alpha);
    NSSize fits = [label.cell cellSizeForBounds:NSMakeRect(0, 0, width, 1000)];
    label.frame = NSMakeRect(0, 0, width, ceil(fits.height));
    return label;
}

@implementation VladShade
- (void)drawRect:(NSRect)dirty {
    NSBezierPath *pane = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:ROUND yRadius:ROUND];
    // Without the glass, as in a picture of it, there is nothing to see through.
    if (self.whole) {
        [[NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.14 alpha:1] setFill];
        [pane fill];
        return;
    }
    [[NSColor colorWithWhite:0 alpha:vlad_solid() || vlad_contrasty() ? 0.75 : 0.34] setFill];
    [pane fill];
}
- (BOOL)isAccessibilityElement { return NO; }
@end

void vlad_glaze(NSView *view, BOOL picture) {
    if (@available(macOS 26.0, *)) {
        if (!picture) {
            // The glass casts a shadow that the window would cut square.
            view.wantsLayer = YES;
            view.layer.cornerRadius = ROUND;
            view.layer.cornerCurve = kCACornerCurveContinuous;
            view.layer.masksToBounds = YES;
            NSGlassEffectView *glass = [[NSGlassEffectView alloc] initWithFrame:view.bounds];
            glass.cornerRadius = ROUND;
            glass.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
            [view addSubview:glass];
        }
    }
    VladShade *shade = [[VladShade alloc] initWithFrame:view.bounds];
    shade.whole = picture;
    shade.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [view addSubview:shade];
}

@interface VladContent : VladFlipped
@property(strong) NSTextField *heading;
@property(strong) VladChoices *tabs;
@property(strong) VladButton *close;
@property(strong) NSScrollView *scroll;
@property(strong) VladFlipped *page;
@property(strong) NSMutableDictionary<NSNumber *, NSView *> *controls;
@property(copy) NSArray<NSDictionary *> *pages;
@property NSInteger tab;
@property BOOL picture;
@end

// The tab of last time, while Vlad runs.
static NSInteger vlad_tab;

@implementation VladContent
- (instancetype)initWithFrame:(NSRect)frame picture:(BOOL)picture {
    if (!(self = [super initWithFrame:frame])) return nil;
    _controls = [NSMutableDictionary dictionary];
    _tab = vlad_tab;
    _picture = picture;
    vlad_glaze(self, picture);
    NSTextField *title = vlad_label(VladTitle.class, @" ", 14, NSFontWeightSemibold, 1, 120);
    title.alignment = NSTextAlignmentCenter;
    title.frame = NSMakeRect((frame.size.width - 120) / 2, 15, 120, title.frame.size.height);
    [self addSubview:title];
    _heading = title;
    _close = [[VladButton alloc] initWithFrame:NSMakeRect(SIDE, 12, 24, 24)];
    _close.ident = OWN_CLOSE;
    _close.title = @"✕";
    _close.dot = -1;
    _close.fire = ^{ vlad_sheet_close(); };
    [self addSubview:_close];
    _tabs = [[VladChoices alloc] initWithFrame:NSMakeRect(SIDE, HEAD, frame.size.width - 2 * SIDE, TABS)];
    _tabs.ident = OWN_TABS;
    __weak VladContent *me = self;
    _tabs.picked = ^(NSInteger at) { [me turn:at]; };
    [self addSubview:_tabs];
    CGFloat top = HEAD + TABS + 8;
    _scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, top, frame.size.width, frame.size.height - top)];
    _scroll.drawsBackground = NO;
    _scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _page = [[VladFlipped alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, 1)];
    _scroll.documentView = _page;
    [self addSubview:_scroll];
    [self speak];
    return self;
}

// What the window says by itself, outside what Blood says: again each time, as
// the language can change while it is open.
- (void)speak {
    self.heading.stringValue = vlad_say(@"Settings", @"Ajustes");
    self.close.name = vlad_say(@"Close Settings", @"Cerrar ajustes");
    self.tabs.name = vlad_say(@"Sections", @"Secciones");
    self.window.title = vlad_say(@"Vlad Settings", @"Ajustes de Vlad");
    vlad_name_colours();
}

// The header moves the window.
- (void)mouseDown:(NSEvent *)e {
    if ([self convertPoint:e.locationInWindow fromView:nil].y < HEAD) [self.window performWindowDragWithEvent:e];
}

- (void)turn:(NSInteger)tab {
    if (tab < 0 || tab >= (NSInteger)self.pages.count) return;
    self.tab = vlad_tab = tab;
    for (NSView *view in self.page.subviews.copy) [view removeFromSuperview];
    [self.controls removeAllObjects];
    [self.scroll.contentView scrollToPoint:NSZeroPoint];
    [self lay];
}

// Takes what Blood says: "look", then each page and its rows.
- (void)show:(NSString *)all {
    NSMutableArray<NSDictionary *> *pages = [NSMutableArray array];
    NSMutableArray *rows = nil;
    for (NSString *line in [all componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *f = [line componentsSeparatedByString:@"\t"];
        if (f.count >= 3 && [f[0] isEqualToString:@"look"]) {
            vlad_accent = (uint32_t)f[1].longLongValue;
            vlad_pace = f[2].intValue;
        } else if (f.count >= 2 && [f[0] isEqualToString:@"page"]) {
            rows = [NSMutableArray array];
            [pages addObject:@{@"title": f[1], @"rows": rows}];
        } else if (f.count >= 2) {
            [rows addObject:f];
        }
    }
    self.pages = pages;
    [self speak];
    NSArray *titles = [pages valueForKey:@"title"];
    self.tabs.titles = titles;
    self.tab = MIN(MAX(self.tab, 0), MAX((NSInteger)pages.count - 1, 0));
    [self.tabs offer:titles chosen:self.tab];
    self.tabs.needsDisplay = YES;
    [self lay];
}

// The control of this id: the same one as before while it is on the page, so
// that it keeps the focus and whatever hand is on it.
- (id)control:(NSInteger)ident kind:(Class)kind frame:(NSRect)frame into:(NSMutableSet *)used {
    VladControl *control = (VladControl *)self.controls[@(ident)];
    if (control && control.class != kind) {
        [control removeFromSuperview];
        control = nil;
    }
    if (!control) {
        control = [[kind alloc] initWithFrame:frame];
        control.ident = ident;
        self.controls[@(ident)] = control;
        [self.page addSubview:control];
    }
    control.frame = frame;
    control.needsDisplay = YES;
    [used addObject:@(ident)];
    return control;
}

- (NSTextField *)write:(NSString *)text at:(NSPoint)at size:(CGFloat)size weight:(NSFontWeight)weight
                 alpha:(CGFloat)alpha width:(CGFloat)width {
    NSTextField *label = vlad_label(NSTextField.class, text, size, weight, alpha, width);
    [label setFrameOrigin:at];
    [self.page addSubview:label];
    return label;
}

static NSComparisonResult vlad_reading(__kindof NSView *a, __kindof NSView *b, void *context) {
    BOOL back = [a isKindOfClass:VladCard.class], too = [b isKindOfClass:VladCard.class];
    if (back != too) return back ? NSOrderedAscending : NSOrderedDescending;
    CGFloat dy = a.frame.origin.y - b.frame.origin.y;
    CGFloat d = fabs(dy) > 8 ? dy : a.frame.origin.x - b.frame.origin.x;
    return d < 0 ? NSOrderedAscending : d > 0 ? NSOrderedDescending : NSOrderedSame;
}

// The window is as tall as the page needs, up to SHEET_H and the screen; its
// top edge stays.
- (void)fit:(CGFloat)page {
    NSWindow *window = self.window;
    if (self.picture || !window) return;
    NSRect f = window.frame, room = (window.screen ?: NSScreen.mainScreen).visibleFrame;
    CGFloat tall = MIN(self.scroll.frame.origin.y + page, MIN(SHEET_H, room.size.height - 16));
    if (fabs(tall - f.size.height) < 1) return;
    CGFloat y = MAX(NSMaxY(f) - tall, window.visible ? NSMinY(room) + 8 : -INFINITY);
    [window setFrame:NSMakeRect(f.origin.x, y, f.size.width, tall) display:YES];
}

- (void)lay {
    if (!self.pages.count) return;
    NSArray<NSArray<NSString *> *> *rows = self.pages[self.tab][@"rows"];
    CGFloat wide = self.bounds.size.width, card = wide - 2 * SIDE, x = SIDE + INSET, text = card - 2 * INSET;
    for (NSView *view in self.page.subviews.copy) {
        if (![view isKindOfClass:VladControl.class]) [view removeFromSuperview];
    }
    NSMutableSet *used = [NSMutableSet set];
    CGFloat y = 2, top = -1;
    NSMutableArray<NSNumber *> *rules = [NSMutableArray array];
    for (NSArray<NSString *> *f in [rows arrayByAddingObject:@[@"end", @""]]) {
        NSString *kind = f[0];
        BOOL apart = [@[@"group", @"foot", @"action", @"end"] containsObject:kind];
        if (apart && top >= 0) {
            VladCard *back = [[VladCard alloc] initWithFrame:NSMakeRect(SIDE, top, card, y - top)];
            back.rules = rules;
            [self.page addSubview:back positioned:NSWindowBelow relativeTo:nil];
            rules = [NSMutableArray array];
            top = -1;
            y += 10;
        }
        if ([kind isEqualToString:@"group"]) {
            if (f[1].length) {
                [self write:f[1] at:NSMakePoint(x, y + 2) size:11.5 weight:NSFontWeightSemibold alpha:0.66 width:text];
                y += 22;
            }
            continue;
        }
        if ([kind isEqualToString:@"foot"]) {
            NSTextField *foot = [self write:f[1] at:NSMakePoint(SIDE, y + 2) size:11 weight:NSFontWeightRegular alpha:0.55 width:card];
            foot.alignment = NSTextAlignmentCenter;
            y += foot.frame.size.height + 10;
            continue;
        }
        if ([kind isEqualToString:@"action"] && f.count >= 4) {
            VladButton *all = [self control:f[1].integerValue kind:VladButton.class
                frame:NSMakeRect(SIDE, y + 2, card, 32) into:used];
            all.dot = -1;
            all.title = all.name = f[3];
            all.enabled = f[2].intValue != 0;
            NSInteger ident = all.ident;
            all.fire = ^{ vlad_tell(VLAD_SHEET, ident, 0); };
            y += 42;
            continue;
        }
        if (apart) continue;
        if (top < 0) top = y;
        else [rules addObject:@(y - top)];
        if ([kind isEqualToString:@"switch"] && f.count >= 6) {
            CGFloat room = text - TRACK_W - 12;
            NSTextField *title = [self write:f[4] at:NSMakePoint(x, y + 9) size:13 weight:NSFontWeightMedium alpha:1 width:room];
            NSTextField *about = [self write:f[5] at:NSMakePoint(x, y + 11 + title.frame.size.height) size:12
                weight:NSFontWeightRegular alpha:0.72 width:room];
            CGFloat tall = MAX(52, 20 + title.frame.size.height + about.frame.size.height);
            VladSwitch *one = [self control:f[1].integerValue kind:VladSwitch.class
                frame:NSMakeRect(SIDE + card - INSET - TRACK_W - AIR, y + floor(tall / 2) - TRACK_H / 2 - AIR,
                                 TRACK_W + 2 * AIR, TRACK_H + 2 * AIR) into:used];
            one.name = f[4];
            one.about = f[5];
            one.enabled = f[3].intValue != 0;
            [one show:f[2].intValue != 0];
            y += tall;
        } else if ([kind isEqualToString:@"slider"] && f.count >= 10) {
            NSTextField *title = [self write:f[6] at:NSMakePoint(x, y + 10) size:13 weight:NSFontWeightMedium alpha:1 width:text - 56];
            NSTextField *said = [self write:f[7] at:NSMakePoint(x + text - 56, y + 11) size:12 weight:NSFontWeightRegular alpha:0.72 width:56];
            said.alignment = NSTextAlignmentRight;
            said.accessibilityElement = NO;
            CGFloat under = y + 12 + title.frame.size.height;
            VladSlider *one = [self control:f[1].integerValue kind:VladSlider.class
                frame:NSMakeRect(x - AIR, under, text + 2 * AIR, 34) into:used];
            one.name = f[6];
            one.lo = f[3].integerValue;
            one.hi = f[4].integerValue;
            one.by = f[5].integerValue;
            [one show:f[2].integerValue said:f[7]];
            y = under + 40;
            if (f[8].length) {
                [self write:f[8] at:NSMakePoint(x, y - 6) size:11 weight:NSFontWeightRegular alpha:0.6 width:text / 2];
                NSTextField *high = [self write:f[9] at:NSMakePoint(x + text / 2, y - 6) size:11
                    weight:NSFontWeightRegular alpha:0.6 width:text / 2];
                high.alignment = NSTextAlignmentRight;
                y += 14;
            }
        } else if ([kind isEqualToString:@"segments"] && f.count >= 5) {
            NSTextField *title = [self write:f[3] at:NSMakePoint(x, y + 10) size:13 weight:NSFontWeightMedium alpha:1 width:text];
            CGFloat under = y + 16 + title.frame.size.height;
            VladChoices *one = [self control:f[1].integerValue kind:VladChoices.class
                frame:NSMakeRect(x, under, text, TABS) into:used];
            one.name = f[3];
            one.titles = [f[4] componentsSeparatedByString:@"|"];
            [one offer:one.titles chosen:f[2].integerValue];
            y = under + TABS + 12;
        } else if ([kind isEqualToString:@"swatches"] && f.count >= 6) {
            NSArray<NSString *> *hexes = [f[4] componentsSeparatedByString:@","], *names = [f[5] componentsSeparatedByString:@","];
            NSMutableArray<NSNumber *> *colours = [NSMutableArray array];
            NSMutableArray<NSString *> *spoken = [NSMutableArray array];
            for (NSString *each in hexes) [colours addObject:@(each.longLongValue)];
            // "Red" says enough in English, where the group is already "Color".
            for (NSString *each in names) [spoken addObject:vlad_in_spanish() ? [@"Color " stringByAppendingString:each] : each];
            VladChoices *one = [self control:f[1].integerValue kind:VladChoices.class
                frame:NSMakeRect(x - 4, y + 10, colours.count * CELL, CELL) into:used];
            one.name = @"Color";
            one.colours = colours;
            NSInteger chosen = f[2].integerValue;
            [one offer:spoken chosen:chosen];
            uint32_t own = (uint32_t)f[3].longLongValue;
            VladButton *other = [self control:OWN_OTHER kind:VladButton.class
                frame:NSMakeRect(x + text - 94, y + 11, 94, 28) into:used];
            other.title = vlad_say(@"Other…", @"Otro…");
            other.name = chosen < 0 ? vlad_say(@"Other color, selected", @"Otro color, elegido")
                : vlad_say(@"Other color…", @"Otro color…");
            other.marked = chosen < 0;
            other.dot = own;
            other.fire = ^{ vlad_pick_colour(own); };
            y += 50;
        } else if ([kind isEqualToString:@"button"] && f.count >= 6) {
            CGFloat room = text - 96;
            BOOL lone = !f[5].length;
            NSTextField *title = [self write:f[4] at:NSMakePoint(x, y + (lone ? 12 : 9)) size:13 weight:NSFontWeightMedium alpha:1 width:room];
            CGFloat tall = 24 + title.frame.size.height;
            if (!lone) {
                NSTextField *about = [self write:f[5] at:NSMakePoint(x, y + 11 + title.frame.size.height) size:12
                    weight:NSFontWeightRegular alpha:0.72 width:room];
                tall = MAX(52, 20 + title.frame.size.height + about.frame.size.height);
            }
            VladButton *one = [self control:f[1].integerValue kind:VladButton.class
                frame:NSMakeRect(x + text - 88, y + floor(tall / 2) - 14, 88, 28) into:used];
            one.dot = -1;
            one.title = f[2];
            one.name = f[3];
            NSInteger ident = one.ident;
            one.fire = ^{ vlad_tell(VLAD_SHEET, ident, 0); };
            y += tall;
        } else if ([kind isEqualToString:@"chord"] && f.count >= 5) {
            CGFloat room = text - 116;
            NSTextField *title = [self write:f[3] at:NSMakePoint(x, y + 9) size:13 weight:NSFontWeightMedium alpha:1 width:room];
            NSTextField *about = [self write:f[4] at:NSMakePoint(x, y + 11 + title.frame.size.height) size:12
                weight:NSFontWeightRegular alpha:0.72 width:room];
            CGFloat tall = MAX(52, 20 + title.frame.size.height + about.frame.size.height);
            VladChord *one = [self control:f[1].integerValue kind:VladChord.class
                frame:NSMakeRect(x + text - 104, y + floor(tall / 2) - 14, 104, 28) into:used];
            one.dot = -1;
            one.title = f[2];
            one.name = f[3];
            one.about = f[4];
            y += tall;
        } else if ([kind isEqualToString:@"note"] && f.count >= 3) {
            NSTextField *title = [self write:f[1] at:NSMakePoint(x, y + 9) size:13 weight:NSFontWeightMedium alpha:1 width:text];
            NSTextField *about = [self write:f[2] at:NSMakePoint(x, y + 11 + title.frame.size.height) size:12
                weight:NSFontWeightRegular alpha:0.72 width:text];
            y += MAX(52, 20 + title.frame.size.height + about.frame.size.height);
        } else if ([kind isEqualToString:@"key"] && f.count >= 3) {
            NSTextField *key = [self write:f[1] at:NSMakePoint(x, y + 7) size:12 weight:NSFontWeightSemibold alpha:1 width:104];
            NSTextField *does = [self write:f[2] at:NSMakePoint(x + 110, y + 7) size:12 weight:NSFontWeightRegular alpha:0.72 width:text - 110];
            y += 14 + MAX(key.frame.size.height, does.frame.size.height);
        }
    }
    for (NSNumber *ident in self.controls.allKeys) {
        if ([used containsObject:ident]) continue;
        [self.controls[ident] removeFromSuperview];
        [self.controls removeObjectForKey:ident];
    }
    [self fit:y + 12];
    [self.page setFrameSize:NSMakeSize(wide, MAX(y + 12, self.scroll.frame.size.height))];
    [self.page sortSubviewsUsingFunction:vlad_reading context:NULL];
    // Tab goes down the page and around.
    NSView *before = self.tabs;
    self.close.nextKeyView = self.tabs;
    for (NSView *view in self.page.subviews) {
        if (![view isKindOfClass:VladControl.class]) continue;
        before.nextKeyView = view;
        before = view;
    }
    before.nextKeyView = self.close;
}
@end

// ---- the window ----

@interface VladSheet : NSPanel
@end
@implementation VladSheet
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    if (held == NSEventModifierFlagCommand) {
        NSString *key = e.charactersIgnoringModifiers.lowercaseString;
        // ⌘Q closes this and Vlad stays, as on the island.
        if ([key isEqualToString:@"w"] || [key isEqualToString:@"q"]) {
            vlad_sheet_close();
            return YES;
        }
        if ([key isEqualToString:@","]) return YES;
        NSInteger number = key.integerValue;
        if (number >= 1 && number <= 4 && key.length == 1) {
            vlad_by_keys = YES;
            [((VladContent *)self.contentView).tabs choose:number - 1];
            return YES;
        }
    }
    return [super performKeyEquivalent:e];
}
- (void)cancelOperation:(id)sender { vlad_sheet_close(); }
// Gone to another app: what is typed there is not a shortcut.
- (void)resignKeyWindow {
    [super resignKeyWindow];
    [vlad_listening stop];
}
- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 53) vlad_sheet_close();
    else [super keyDown:e];
}
@end

BOOL vlad_is_sheet(NSWindow *window) { return [window isKindOfClass:VladSheet.class]; }

static VladSheet *vlad_window;
// Closed by the person, and Blood has not heard yet: nothing brings it back.
static BOOL vlad_dismissed;

static VladSheet *vlad_sheet_new(CGFloat tall, BOOL picture) {
    VladSheet *window = [[VladSheet alloc] initWithContentRect:NSMakeRect(0, 0, SHEET_W, tall)
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
    window.releasedWhenClosed = NO;
    window.opaque = NO;
    window.backgroundColor = NSColor.clearColor;
    // The glass has its own; the one of the window draws a hard line around it.
    window.hasShadow = NO;
    window.level = NSStatusWindowLevel;
    window.hidesOnDeactivate = NO;
    window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    window.autorecalculatesKeyViewLoop = NO;
    window.animationBehavior = vlad_calm() ? NSWindowAnimationBehaviorNone : NSWindowAnimationBehaviorUtilityWindow;
    window.contentView = [[VladContent alloc] initWithFrame:NSMakeRect(0, 0, SHEET_W, tall) picture:picture];
    window.title = vlad_say(@"Vlad Settings", @"Ajustes de Vlad");
    return window;
}

static void vlad_sheet_hide(void) {
    [vlad_listening stop];
    vlad_put_away_colours();
    // Nothing keeps drawing behind a closed window.
    VladContent *content = (VladContent *)vlad_window.contentView;
    for (NSView *view in content.page.subviews) if ([view isKindOfClass:VladControl.class]) [(VladControl *)view rest];
    [content.tabs rest];
    [content.close rest];
    [vlad_lens removeFromSuperview];
    vlad_lens_on = nil;
    [vlad_window orderOut:nil];
}

static void vlad_sheet_close(void) {
    vlad_sheet_hide();
    vlad_dismissed = YES;
    vlad_tell(VLAD_SHEET, SHEET_CLOSE, 0);
}

// Beside the island if there is room, so that the changes are seen as they are
// made. beside: left, top, width and height of its body on the screen.
static void vlad_place(NSWindow *window, const float *beside) {
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *each in NSScreen.screens) {
        if (NSPointInRect(NSMakePoint(beside[0] + beside[2] / 2, beside[1] - 2), each.frame)) screen = each;
    }
    NSRect v = screen.visibleFrame;
    CGFloat w = window.frame.size.width, h = window.frame.size.height;
    CGFloat x = beside[0] + beside[2] + 16;
    if (x + w > NSMaxX(v) - 8) x = beside[0] - 16 - w;
    if (x < NSMinX(v) + 8) x = NSMaxX(v) - w - 12;
    CGFloat top = MIN((CGFloat)beside[1], NSMaxY(v) - 8);
    [window setFrameOrigin:NSMakePoint(round(x), round(MAX(top - h, NSMinY(v) + 8)))];
}

// Opens the window, or brings what it shows up to date; empty closes it.
uint64_t vlad_sheet(const uint8_t *text, size_t n, const float *beside, size_t m) {
    @autoreleasepool {
        NSString *all = vlad_string(text, n);
        if (!all.length) {
            vlad_sheet_hide();
            vlad_window = nil;
            vlad_dismissed = NO;
            return 1;
        }
        if (vlad_dismissed) return 1;
        if (!vlad_window) {
            CGFloat room = NSScreen.mainScreen ? NSScreen.mainScreen.visibleFrame.size.height - 16 : SHEET_H;
            vlad_by_keys = NO;
            vlad_window = vlad_sheet_new(MIN(SHEET_H, room), NO);
        }
        VladContent *content = (VladContent *)vlad_window.contentView;
        [content show:all];
        if (!vlad_window.visible) {
            if (beside && m >= 4) vlad_place(vlad_window, beside);
            [vlad_window makeKeyAndOrderFront:nil];
            [vlad_window orderFrontRegardless];
            [vlad_window makeFirstResponder:content.tabs];
        }
        return 1;
    }
}

// The window built and never put on screen, for pictures and checks. tall 0 is
// as tall as the page needs.
NSWindow *vlad_sheet_unseen(NSString *all, NSInteger tab, CGFloat tall) {
    [NSApplication sharedApplication];
    NSInteger kept = vlad_tab;
    vlad_tab = tab;
    VladSheet *window = vlad_sheet_new(tall > 0 ? tall : SHEET_H, YES);
    VladContent *content = (VladContent *)window.contentView;
    [content show:all];
    if (tall <= 0) {
        CGFloat need = content.scroll.frame.origin.y + 10;
        for (NSView *view in content.page.subviews) need = MAX(need, content.scroll.frame.origin.y + NSMaxY(view.frame) + 24);
        window = vlad_sheet_new(MAX(need, 200), YES);
        [(VladContent *)window.contentView show:all];
    }
    vlad_tab = kept;
    return window;
}

// A PNG of one of its pages, without the glass, which only a real window has.
uint64_t vlad_sheet_shot(const uint8_t *text, size_t n, const uint8_t *path, size_t m, uint64_t tab, uint64_t tall) {
    @autoreleasepool {
        NSWindow *window = vlad_sheet_unseen(vlad_string(text, n), tab, tall);
        NSView *content = window.contentView;
        [content layoutSubtreeIfNeeded];
        NSBitmapImageRep *to = [content bitmapImageRepForCachingDisplayInRect:content.bounds];
        if (!to) return 0;
        [content cacheDisplayInRect:content.bounds toBitmapImageRep:to];
        NSData *png = [to representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        return [png writeToFile:vlad_string(path, m) atomically:YES];
    }
}
