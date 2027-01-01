// The tour of the first time: it takes the whole screen. Clear water covers the
// desktop, a drop of ink falls into it from the notch, and in each step a
// shortcut is tried for real while another drop dyes a little more. The glass
// moves with springs, here; tour_ink.h moves the water and paints it all. Blood
// is told the language, and when it is over.
#import "mark.h"
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <stdatomic.h>

#include "tour_ink.h"

// What Blood is told: see "tour_heard" in tour.blood.
enum { SAY_TONGUE = 1, SAY_OVER = 2 };
// The steps.
enum { HELLO, COPY, OPEN, FIND, SHOOT, MARK, CIRCLE, CONVERT, MORE, READY,
    // Only among the news: see tour_news.h.
    PLAY, STEPS };
// What moves. Each piece of glass is center, half its size, roundness, turn and
// darkness, in a row.
enum { FAR, DIM, LATE, POOL, TOP, DRINK, JOIN, NECK, CROSS, NOTCH_W, NOTCH_H, NOTCH_R,
    A, AY, AW, AH, AR, AT, AI, B, BY, BW, BH, BR, BT, BI, C, CY, CW, CH, CR, CT, CI,
    // The drops beside the bar of the launcher: where each is, how big, and how they run together.
    DX, DX2, DX3, DY, DR, DR2, DR3, DJ, MOVING };
enum { PIECE = B - A };

typedef struct { double x, v, to, pull, drag; } Spring;
// Ink that comes into the water for a while: where, how big, how much a second,
// where to, and until when.
typedef struct { double x, y, r, ink, vx, vy, until; } Jet;
enum { JETS = 3, LOOK = 31 };
// What a pane is on, after the pieces and the notch: the drops.
enum { DROPS = 4 };
// The levels of a voice that are still in the water, and how often one is taken.
enum { LEVELS = 15 };
#define BEAT 0.12

static NSColor *tour_white(CGFloat a) { return [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:a]; }
static NSColor *tour_ink(CGFloat a) { return [NSColor colorWithSRGBRed:0.10 green:0.01 blue:0.03 alpha:a]; }
static NSDictionary *tour_look(CGFloat size, NSFontWeight weight, NSColor *colour) {
    return @{NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight], NSForegroundColorAttributeName: colour};
}
static void tour_pad(NSRect r, CGFloat round, NSColor *colour) {
    [colour setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:round yRadius:round] fill];
}
static double tour_smooth(double k) {
    k = MAX(0, MIN(1, k));
    return k * k * (3 - 2 * k);
}
static NSImage *tour_app(NSString *bundle) {
    NSURL *at = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bundle];
    return at ? [NSWorkspace.sharedWorkspace iconForFile:at.path] : nil;
}
static void tour_image(NSImage *image, NSRect r) {
    [image drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}
static void tour_symbol(NSString *name, CGFloat size, NSColor *colour, NSPoint middle) {
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[colour]]];
    NSImage *image = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize s = image.size;
    tour_image(image, NSMakeRect(middle.x - s.width / 2, middle.y - s.height / 2, s.width, s.height));
}
static NSString *tour_phrase(void) { return vlad_say(@"Good ideas get copied.", @"Las buenas ideas se copian."); }

// ---- buttons and keys ----

@interface VladTourButton : NSView
@property (copy) NSString *title;
@property (copy) void (^fire)(void);
// 0 the main one, 1 one more, 2 only words.
@property NSInteger kind;
// Shown instead of its title, if there is one.
@property (copy) NSString *symbol;
@property CGFloat size;
@property BOOL on;
@end
@implementation VladTourButton {
    BOOL _over, _down;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityButtonRole;
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (NSString *)accessibilityLabel { return self.title; }
- (BOOL)accessibilityPerformPress {
    if (self.fire) self.fire();
    return YES;
}
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:NSHeight(self.bounds) / 2 yRadius:NSHeight(self.bounds) / 2] fill]; }
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawRect:(NSRect)dirty {
    CGFloat round = NSHeight(self.bounds) / 2;
    if (self.kind == 0) tour_pad(self.bounds, round, tour_white(_down ? 0.8 : _over ? 1 : 0.92));
    if (self.kind == 1) tour_pad(self.bounds, round, tour_white(_down ? 0.3 : _over ? 0.24 : 0.16));
    CGFloat seen = self.kind == 2 ? (_over || self.on ? 1 : 0.72) : 1;
    if (self.symbol) {
        tour_symbol(self.symbol, self.size, tour_white(seen), NSMakePoint(NSMidX(self.bounds), NSMidY(self.bounds)));
        return;
    }
    NSDictionary *look = tour_look(self.size, self.kind == 2 && !self.on ? NSFontWeightRegular : NSFontWeightSemibold,
        self.kind == 0 ? tour_ink(1) : tour_white(seen));
    NSSize s = [self.title sizeWithAttributes:look];
    [self.title drawAtPoint:NSMakePoint((NSWidth(self.bounds) - s.width) / 2, (NSHeight(self.bounds) - s.height) / 2) withAttributes:look];
}
- (void)mouseEntered:(NSEvent *)e { _over = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e { _over = NO; self.needsDisplay = YES; }
- (void)mouseDown:(NSEvent *)e { _down = YES; self.needsDisplay = YES; }
- (void)mouseUp:(NSEvent *)e {
    _down = NO;
    self.needsDisplay = YES;
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds) && self.fire) self.fire();
}
- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 49 && !(e.modifierFlags & (NSEventModifierFlagOption | NSEventModifierFlagControl | NSEventModifierFlagCommand))) [self accessibilityPerformPress];
    else [super keyDown:e];
}
@end

// The keys of a step, as they are on the keyboard. They go down with the real
// ones, and a click on them does the same.
@interface VladTourKeys : NSView
@property (copy) void (^fire)(void);
@property (nonatomic) NSEventModifierFlags held;
@property (nonatomic) NSInteger hint;
@property (nonatomic) BOOL done;
@end
@implementation VladTourKeys {
    NSArray<NSArray *> *_caps;
    CGFloat _side;
}
+ (CGFloat)wide:(NSArray<NSArray *> *)caps side:(CGFloat)side {
    CGFloat w = 0;
    for (NSArray *cap in caps) w += side * [cap[3] doubleValue] + side * 0.17;
    return w - side * 0.17;
}
// Each: what is written big, its name, the modifier it is (0 none) and its width.
- (instancetype)initWithCaps:(NSArray<NSArray *> *)caps side:(CGFloat)side spoken:(NSString *)spoken {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, [VladTourKeys wide:caps side:side], side + 6)])) return nil;
    _caps = caps;
    _side = side;
    _hint = -1;
    self.wantsLayer = YES;
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityButtonRole;
    self.accessibilityLabel = spoken;
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)accessibilityPerformPress {
    if (self.fire) self.fire();
    return YES;
}
- (void)mouseUp:(NSEvent *)e { [self accessibilityPerformPress]; }
- (void)setHeld:(NSEventModifierFlags)held { if (held != _held) { _held = held; self.needsDisplay = YES; } }
- (void)setHint:(NSInteger)hint { if (hint != _hint) { _hint = hint; self.needsDisplay = YES; } }
- (void)setDone:(BOOL)done { if (done != _done) { _done = done; self.needsDisplay = YES; } }
- (void)drawRect:(NSRect)dirty {
    CGFloat x = 0, round = _side * 0.22;
    for (NSUInteger i = 0; i < _caps.count; i++) {
        NSArray *cap = _caps[i];
        NSEventModifierFlags flag = [cap[2] unsignedIntegerValue];
        BOOL lit = self.done || (flag && (self.held & flag));
        BOOL down = lit || self.hint == (NSInteger)i;
        CGFloat w = _side * [cap[3] doubleValue];
        NSRect r = NSMakeRect(x, down ? 4 : 0, w, _side);
        // What it stands on: gone when it is down.
        if (!down) tour_pad(NSOffsetRect(r, 0, 4), round, [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.42]);
        tour_pad(r, round, lit ? tour_white(0.94) : [NSColor colorWithSRGBRed:0.30 green:0.10 blue:0.13 alpha:0.96]);
        if (!lit) {
            [tour_white(down ? 0.5 : 0.26) setStroke];
            NSBezierPath *line = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, 0.5, 0.5) xRadius:round yRadius:round];
            [line stroke];
        }
        NSColor *colour = lit ? tour_ink(1) : tour_white(1);
        NSString *big = cap[0], *name = cap[1];
        NSDictionary *look = tour_look(_side * (_side < 40 ? 0.44 : 0.36), NSFontWeightMedium, colour);
        NSSize s = [big sizeWithAttributes:look];
        // So small, nobody would read the name of one that has a sign.
        BOOL tight = _side < 40;
        if (tight && big.length) name = @"";
        CGFloat lift = name.length ? _side * 0.10 : 0;
        if (big.length) [big drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2 - lift) withAttributes:look];
        if (name.length) {
            NSDictionary *small = tour_look(_side * (tight ? 0.36 : 0.175), NSFontWeightRegular, [colour colorWithAlphaComponent:0.82]);
            NSSize n = [name sizeWithAttributes:small];
            CGFloat y = big.length ? NSMaxY(r) - n.height - _side * 0.11 : NSMidY(r) - n.height / 2;
            [name drawAtPoint:NSMakePoint(NSMidX(r) - n.width / 2, y) withAttributes:small];
        }
        x += w + _side * 0.17;
    }
}
@end

// ---- what is on the glass ----

// Drawn at the size the glass is going to; it shows as the glass gets there.
@interface VladTourPane : NSView
@property NSInteger piece;
@property CGFloat unit;
@property (copy) void (^paint)(VladTourPane *pane, NSRect r);
// How far each of its parts has come, from 0, in seconds.
@property (nonatomic) double age;
@property (nonatomic, copy) NSString *typed;
// What is found with that, if it is not one of the usual, and what the field says
// with nothing written: see tour_tools.h.
@property (nonatomic, copy) NSArray<NSArray *> *rows;
@property (copy) NSString *hint;
@property (nonatomic) BOOL lit;
// How much of what is drawn on it by hand is done: 2.5 is two and a half marks.
@property (nonatomic) double far;
// It goes with its glass wherever that goes, and is seen on the way.
@property BOOL held;
// What a press does, for who does not see it.
@property (copy) void (^fire)(void);
@end
@implementation VladTourPane
- (BOOL)isFlipped { return YES; }
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (void)drawRect:(NSRect)dirty { if (self.paint) self.paint(self, self.bounds); }
- (void)setTyped:(NSString *)typed { if (![typed isEqualToString:_typed]) { _typed = [typed copy]; self.needsDisplay = YES; } }
- (void)setRows:(NSArray *)rows { _rows = [rows copy]; self.needsDisplay = YES; }
- (void)setLit:(BOOL)lit { if (lit != _lit) { _lit = lit; self.needsDisplay = YES; } }
- (void)setFar:(double)far { if (far != _far) { _far = far; self.needsDisplay = YES; } }
- (BOOL)accessibilityPerformPress {
    if (self.fire) self.fire();
    return self.fire != nil;
}
@end

static void paint_phrase(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSDictionary *look = tour_look(30 * g, NSFontWeightSemibold, pane.lit ? tour_ink(1) : NSColor.whiteColor);
    NSSize s = [tour_phrase() sizeWithAttributes:look];
    NSRect words = NSMakeRect(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2, s.width, s.height);
    // As selected text looks; white for a moment when it is copied.
    tour_pad(NSInsetRect(words, -7 * g, -3 * g), 5 * g, pane.lit ? tour_white(0.95) : [NSColor colorWithSRGBRed:0.90 green:0.16 blue:0.24 alpha:0.72]);
    [tour_phrase() drawAtPoint:words.origin withAttributes:look];
}

static void paint_glance(NSRect r, CGFloat g, CGFloat top, NSString *words, NSString *symbol, NSString *when) {
    CGFloat y = top + (NSHeight(r) - top) / 2 - 2 * g;
    NSDictionary *look = tour_look(12.5 * g, NSFontWeightMedium, NSColor.whiteColor), *small = tour_look(11.5 * g, NSFontWeightRegular, tour_white(0.72));
    NSSize s = [words sizeWithAttributes:look], w = [when sizeWithAttributes:small];
    tour_symbol(symbol, 12 * g, NSColor.whiteColor, NSMakePoint(24 * g, y));
    NSMutableParagraphStyle *cut = [NSMutableParagraphStyle new];
    cut.lineBreakMode = NSLineBreakByTruncatingTail;
    NSMutableDictionary *one = look.mutableCopy;
    one[NSParagraphStyleAttributeName] = cut;
    [words drawInRect:NSMakeRect(38 * g, y - s.height / 2, NSWidth(r) - 38 * g - w.width - 28 * g, s.height) withAttributes:one];
    [when drawAtPoint:NSMakePoint(NSWidth(r) - 18 * g - w.width, y - w.height / 2) withAttributes:small];
}

// A little landscape, as a copied image.
// An evening: with "t" from 0 to 1 the sun goes down and the hills sway.
static void paint_dusk(NSRect r, CGFloat round, double t) {
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:round yRadius:round] addClip];
    [[[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:0.96 green:0.62 blue:0.55 alpha:1]
        endingColor:[NSColor colorWithSRGBRed:0.99 green:0.88 blue:0.80 alpha:1]] drawInRect:r angle:90];
    CGFloat w = NSWidth(r), h = NSHeight(r);
    [NSColor.whiteColor setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMinX(r) + w * (0.62 - 0.22 * t), NSMinY(r) + h * (0.20 + 0.34 * t), h * 0.2, h * 0.2)] fill];
    for (int i = 0; i < 3; i++) {
        NSBezierPath *hill = [NSBezierPath bezierPath];
        CGFloat y = NSMinY(r) + h * (0.56 + 0.15 * i), sway = h * 0.05 * sin(t * 14 + i * 1.7) * MIN(1, t * 8);
        [hill moveToPoint:NSMakePoint(NSMinX(r), y)];
        [hill curveToPoint:NSMakePoint(NSMaxX(r), y - h * 0.03) controlPoint1:NSMakePoint(NSMinX(r) + w * 0.35, y - h * (0.16 - 0.10 * i) - sway)
            controlPoint2:NSMakePoint(NSMinX(r) + w * 0.6, y + h * (0.12 - 0.07 * i) + sway)];
        [hill lineToPoint:NSMakePoint(NSMaxX(r), NSMaxY(r))];
        [hill lineToPoint:NSMakePoint(NSMinX(r), NSMaxY(r))];
        [[NSColor colorWithSRGBRed:0.78 - 0.18 * i green:0.36 - 0.14 * i blue:0.36 - 0.12 * i alpha:1] setFill];
        [hill fill];
    }
    [NSGraphicsContext restoreGraphicsState];
}
static void paint_view(NSRect r, CGFloat round) { paint_dusk(r, round, 0); }

// With "up" from 0 to 1, the last card goes to the first place and the rest after it.
static void paint_copies(VladTourPane *pane, NSRect r, double up) {
    CGFloat g = pane.unit, side = 18 * g, head = 60 * g, gap = 9 * g;
    tour_pad(NSMakeRect(side, 16 * g, 176 * g, 28 * g), 14 * g, tour_white(0.22));
    tour_symbol(@"magnifyingglass", 12.5 * g, NSColor.whiteColor, NSMakePoint(side + 16 * g, 30 * g));
    [vlad_say(@"Search", @"Buscar") drawAtPoint:NSMakePoint(side + 30 * g, 21.5 * g) withAttributes:tour_look(13 * g, NSFontWeightRegular, tour_white(0.9))];
    NSArray *tools = @[@"power", @"arrow.up.to.line", @"square.grid.2x2.fill", @"gearshape.fill", @"camera.viewfinder"];
    for (int i = 0; i < 5; i++) {
        NSPoint m = NSMakePoint(NSWidth(r) - side - 14 * g - i * 34 * g, 30 * g);
        tour_pad(NSMakeRect(m.x - 14 * g, m.y - 14 * g, 28 * g, 28 * g), 14 * g, tour_white(0.22));
        tour_symbol(tools[i], 12 * g, NSColor.whiteColor, m);
    }
    CGFloat w = (NSWidth(r) - 2 * side - 2 * gap) / 3, h = (NSHeight(r) - head - side - gap) / 2;
    NSArray *cards = @[
        @[tour_phrase(), @"Vlad", @"com.chrsx3.vlad"], @[@"", vlad_say(@"Preview", @"Vista Previa"), @"com.apple.Preview"],
        @[@"developer.apple.com", @"Safari", @"com.apple.Safari"], @[@"#B3161F", vlad_say(@"Notes", @"Notas"), @"com.apple.Notes"],
        @[vlad_say(@"Thursday's meeting moves to 11:00.", @"La reunión del jueves pasa a las 11:00."), @"Mail", @"com.apple.mail"],
        @[@"git switch -c night", @"Terminal", @"com.apple.Terminal"]];
    for (NSUInteger i = 0; i < cards.count; i++) {
        // One after the other, the last copy first.
        double k = tour_smooth((pane.age - 0.05 * i) / 0.32);
        if (k <= 0) continue;
        NSUInteger to = (i + 1) % cards.count;
        NSRect c = NSMakeRect(side + ((i % 3) * (1 - up) + (to % 3) * up) * (w + gap), head + ((i / 3) * (1 - up) + (to / 3) * up) * (h + gap) + (1 - k) * 14 * g, w, h);
        CGContextSaveGState(NSGraphicsContext.currentContext.CGContext);
        CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, k);
        CGFloat foot = 32 * g;
        tour_pad(c, 14 * g, tour_white(i == 0 ? 0.26 : 0.14));
        if (i == 1) paint_view(NSMakeRect(c.origin.x, c.origin.y, w, h - foot), 14 * g);
        NSDictionary *look = tour_look(13 * g, NSFontWeightRegular, tour_white(0.96));
        if (i == 5) look = @{NSFontAttributeName: [NSFont monospacedSystemFontOfSize:12 * g weight:NSFontWeightRegular], NSForegroundColorAttributeName: tour_white(0.96)};
        CGFloat left = 12 * g;
        if (i == 3) {
            tour_pad(NSMakeRect(c.origin.x + 12 * g, c.origin.y + 12 * g, 26 * g, 26 * g), 7 * g, [NSColor colorWithSRGBRed:0.70 green:0.086 blue:0.122 alpha:1]);
            left = 48 * g;
        }
        [cards[i][0] drawInRect:NSMakeRect(c.origin.x + left, c.origin.y + (i == 3 ? 17 : 12) * g, w - left - 10 * g, h - foot - 12 * g) withAttributes:look];
        NSImage *icon = tour_app(cards[i][2]);
        CGFloat y = NSMaxY(c) - foot / 2, x = c.origin.x + 12 * g;
        if (icon) {
            tour_image(icon, NSMakeRect(x - g, y - 9 * g, 18 * g, 18 * g));
            x += 23 * g;
        }
        NSDictionary *small = tour_look(11 * g, NSFontWeightRegular, tour_white(0.8));
        [cards[i][1] drawAtPoint:NSMakePoint(x, y - 7 * g) withAttributes:small];
        CGContextRestoreGState(NSGraphicsContext.currentContext.CGContext);
    }
}

static void paint_history(VladTourPane *pane, NSRect r) { paint_copies(pane, r, 0); }

static void paint_filters(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSArray *names = @[vlad_say(@"All", @"Todo"), vlad_say(@"Text", @"Textos"), vlad_say(@"Images", @"Imágenes"), vlad_say(@"Links", @"Enlaces"), @"Mac"];
    CGFloat w = NSWidth(r) / names.count;
    for (NSUInteger i = 0; i < names.count; i++) {
        if (!i) tour_pad(NSMakeRect(4 * g, 4 * g, w - 6 * g, NSHeight(r) - 8 * g), (NSHeight(r) - 8 * g) / 2, tour_white(0.26));
        NSDictionary *look = tour_look(12.5 * g, i ? NSFontWeightMedium : NSFontWeightSemibold, NSColor.whiteColor);
        NSSize s = [names[i] sizeWithAttributes:look];
        [names[i] drawAtPoint:NSMakePoint(w * i + (w - s.width) / 2 + (i ? 0 : g), (NSHeight(r) - s.height) / 2) withAttributes:look];
    }
}

static void paint_field(VladTourPane *pane) {
    CGFloat g = pane.unit;
    tour_symbol(@"magnifyingglass", 17 * g, NSColor.whiteColor, NSMakePoint(32 * g, 34 * g));
    NSString *typed = pane.typed ?: @"";
    NSDictionary *look = tour_look(21 * g, NSFontWeightRegular, NSColor.whiteColor);
    CGFloat end = 54 * g + [typed sizeWithAttributes:look].width;
    [typed drawAtPoint:NSMakePoint(54 * g, 21 * g) withAttributes:look];
    if (!typed.length) [pane.hint drawAtPoint:NSMakePoint(60 * g, 21 * g) withAttributes:tour_look(21 * g, NSFontWeightRegular, tour_white(0.66))];
    tour_pad(NSMakeRect(end + 2 * g, 23 * g, 2 * g, 23 * g), g, [NSColor colorWithSRGBRed:1 green:0.45 blue:0.45 alpha:1]);
}

// Each: its icon, its name, what it is and, if there is something, more of it.
static void paint_rows(VladTourPane *pane, NSRect r, NSArray<NSArray *> *rows) {
    CGFloat g = pane.unit;
    for (NSUInteger i = 0; i < rows.count; i++) {
        NSRect c = NSMakeRect(12 * g, 68 * g + i * 46 * g, NSWidth(r) - 24 * g, 44 * g);
        if (!i) tour_pad(c, 11 * g, tour_white(0.2));
        NSString *what = rows[i][0];
        NSPoint m = NSMakePoint(c.origin.x + 26 * g, NSMidY(c));
        NSImage *icon = what.length > 1 ? tour_app(what) : nil;
        if (icon) tour_image(icon, NSMakeRect(m.x - 15 * g, m.y - 15 * g, 30 * g, 30 * g));
        else tour_symbol([what hasPrefix:@"symbol:"] ? [what substringFromIndex:7] : [what isEqualToString:@"="] ? @"equal" : what.length ? @"app" : @"doc.on.clipboard", 16 * g, NSColor.whiteColor, m);
        BOOL result = [what isEqualToString:@"="];
        NSDictionary *name = tour_look((result ? 20 : 15) * g, NSFontWeightMedium, NSColor.whiteColor), *kind = tour_look(12 * g, NSFontWeightRegular, tour_white(0.72));
        NSString *words = rows[i][1];
        NSSize n = [words sizeWithAttributes:name], s = [rows[i][2] sizeWithAttributes:kind];
        [words drawAtPoint:NSMakePoint(c.origin.x + 52 * g, NSMidY(c) - n.height / 2) withAttributes:name];
        [rows[i][2] drawAtPoint:NSMakePoint(NSMaxX(c) - 14 * g - s.width, NSMidY(c) - s.height / 2) withAttributes:kind];
        if (rows[i].count > 3) [rows[i][3] drawAtPoint:NSMakePoint(c.origin.x + 62 * g + n.width, NSMidY(c) - s.height / 2 + g) withAttributes:kind];
    }
}

// What each drop beside the bar opens, as in the launcher: see strip.blood.
static void paint_drop(VladTourPane *pane, NSRect r, int which) {
    NSPoint middle = NSMakePoint(NSMidX(r), NSMidY(r));
    if (which) return tour_symbol(which == 1 ? @"folder" : @"clock.arrow.circlepath", 21 * pane.unit, NSColor.whiteColor, middle);
    // In one colour its face would be painted full.
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:21 * pane.unit weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:NSImageSymbolConfiguration.configurationPreferringMonochrome];
    NSImage *face = [[NSImage imageWithSystemSymbolName:@"face.smiling" accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize s = face.size;
    tour_image([NSImage imageWithSize:s flipped:NO drawingHandler:^BOOL(NSRect all) {
        [face drawInRect:all];
        [NSColor.whiteColor setFill];
        NSRectFillUsingOperation(all, NSCompositingOperationSourceIn);
        return YES;
    }], NSMakeRect(middle.x - s.width / 2, middle.y - s.height / 2, s.width, s.height));
}

static void paint_launcher(VladTourPane *pane, NSRect r) {
    paint_field(pane);
    NSString *typed = pane.typed ?: @"";
    BOOL sum = [typed hasPrefix:@"1"];
    NSArray *rows = @[];
    if ([typed isEqualToString:@"cal"]) {
        rows = @[@[@"com.apple.iCal", vlad_say(@"Calendar", @"Calendario"), @"App"], @[@"com.apple.calculator", vlad_say(@"Calculator", @"Calculadora"), @"App"],
            @[@"", vlad_say(@"Call the printer before six", @"Llamar a la imprenta por el cálculo"), vlad_say(@"Copy", @"Copia")]];
    } else if ([typed isEqualToString:@"co"]) {
        // What Vlad does by itself is found there too.
        rows = @[@[@"symbol:eyedropper", vlad_say(@"Pick a Color", @"Tomar un color"), vlad_say(@"Command", @"Comando")],
            @[@"symbol:text.viewfinder", vlad_say(@"Copy Text from Screen", @"Copiar texto de la pantalla"), vlad_say(@"Command", @"Comando")],
            @[@"com.apple.AddressBook", vlad_say(@"Contacts", @"Contactos"), @"App"]];
    } else if (sum && typed.length > 5) {
        rows = @[@[@"=", @"3048", vlad_say(@"Sum", @"Cálculo")]];
    }
    paint_rows(pane, r, rows);
}

// An order, as a captured image: there is something in it to point at, and
// something to cover. In points of its own.
enum { SHOT_W = 452, SHOT_H = 252 };
static void paint_order(void) {
    NSColor *ink = [NSColor colorWithSRGBRed:0.16 green:0.07 blue:0.08 alpha:1], *pale = [NSColor colorWithSRGBRed:0.42 green:0.34 blue:0.35 alpha:1];
    [[NSColor colorWithSRGBRed:0.985 green:0.976 blue:0.970 alpha:1] setFill];
    NSRectFill(NSMakeRect(0, 0, SHOT_W, SHOT_H));
    CGFloat left = 24, right = SHOT_W - 24, count = right - 88;
    // Each: what it says, where, how large, how heavy, and if it is pale or ends there.
    void (^say)(NSString *, CGFloat, CGFloat, CGFloat, NSFontWeight, BOOL, BOOL) = ^(NSString *words, CGFloat x, CGFloat y, CGFloat size, NSFontWeight weight, BOOL quiet, BOOL ends) {
        NSDictionary *look = tour_look(size, weight, quiet ? pale : ink);
        [words drawAtPoint:NSMakePoint(ends ? x - [words sizeWithAttributes:look].width : x, y) withAttributes:look];
    };
    say(vlad_say(@"Order 1047", @"Pedido 1047"), left, 16, 21, NSFontWeightBold, NO, NO);
    say(vlad_say(@"Thursday at 10:42", @"Jueves a las 10:42"), left, 42, 10.5, NSFontWeightRegular, YES, NO);
    NSArray *rows = @[@[vlad_say(@"Red hills at dusk", @"Colinas rojas al anochecer"), vlad_say(@"Print, 50 × 35 cm", @"Lámina, 50 × 35 cm"), @"2", vlad_say(@"$48.00", @"$36.000")],
        @[vlad_say(@"Pink hills", @"Colinas rosadas"), vlad_say(@"Print, 30 × 20 cm", @"Lámina, 30 × 20 cm"), @"1", vlad_say(@"$18.00", @"$14.000")]];
    for (int i = 0; i < 3; i++) {
        CGFloat y = 66 + 56 * i;
        [[ink colorWithAlphaComponent:0.12] setFill];
        NSRectFillUsingOperation(NSMakeRect(left, y, right - left, 1), NSCompositingOperationSourceOver);
        if (i == 2) break;
        NSRect print = NSMakeRect(left, y + 9, 62, 39);
        paint_view(print, 4);
        if (!i) tour_pad(print, 4, [NSColor colorWithSRGBRed:0.36 green:0.01 blue:0.05 alpha:0.62]);
        say(rows[i][0], left + 74, y + 13, 12, NSFontWeightSemibold, NO, NO);
        say(rows[i][1], left + 74, y + 29, 10, NSFontWeightRegular, YES, NO);
        say(rows[i][2], count, y + 20, 12, NSFontWeightRegular, NO, NO);
        say(rows[i][3], right, y + 20, 12, NSFontWeightRegular, NO, YES);
    }
    say(vlad_say(@"Card", @"Tarjeta"), left, 192, 11, NSFontWeightRegular, YES, NO);
    say(@"4000 0012 3456 7890", left + 74, 192, 11, NSFontWeightRegular, NO, NO);
    say(vlad_say(@"Deliver to", @"Entregar en"), left, 212, 11, NSFontWeightRegular, YES, NO);
    say(vlad_say(@"1234 Los Aromos Ave.", @"Av. Los Aromos 1234"), left + 74, 212, 11, NSFontWeightRegular, NO, NO);
    say(vlad_say(@"Shipping", @"Envío"), count - 38, 192, 11, NSFontWeightRegular, YES, NO);
    say(vlad_say(@"$6.00", @"$4.000"), right, 192, 11, NSFontWeightRegular, NO, YES);
    say(@"Total", count - 38, 211, 14, NSFontWeightBold, NO, NO);
    say(vlad_say(@"$72.00", @"$54.000"), right, 211, 14, NSFontWeightBold, NO, YES);
}

// What is drawn over it, and with which tool; the last one is what improves all
// of the image.
static const VladTool TRIED[] = {VLAD_BOX, VLAD_ARROW, VLAD_WORDS, VLAD_COVER, VLAD_GLOW, VLAD_TOOLS};
enum { MARKS = sizeof TRIED / sizeof *TRIED - 1 };

// The marks are those of the editor, painted by it: see mark_draw.m.
static NSArray<VladMark *> *tour_marks(double far) {
    static const NSPoint from[] = {{332, 80}, {282, 136}, {0, 128}, {94, 190}, {377, 220}}, to[] = {{355, 105}, {327, 107}, {0, 0}, {222, 208}, {426, 220}};
    NSMutableArray *all = [NSMutableArray array];
    for (int i = 0; i < MARKS && i < far; i++) {
        double k = MIN(1, far - i);
        VladTool kind = TRIED[i];
        NSPoint end = NSMakePoint(from[i].x + (to[i].x - from[i].x) * k, from[i].y + (to[i].y - from[i].y) * k);
        VladMark *m = [VladMark of:kind at:from[i] colour:vlad_ink(kind == VLAD_GLOW ? 1 : kind == VLAD_COVER ? 4 : 0) thick:kind == VLAD_ARROW ? 1 : 0 unit:0.8];
        if (kind == VLAD_WORDS) {
            NSString *said = vlad_say(@"Two of them?", @"¿Eran dos?");
            m = [m with:^(VladMark *one) {
                one.text = [said substringToIndex:(NSUInteger)round(said.length * k)];
                // It ends where the arrow starts, in both languages.
                NSPoint p = NSMakePoint(274 - [said sizeWithAttributes:tour_look(one.size, NSFontWeightSemibold, NSColor.whiteColor)].width, from[i].y);
                one.points = [NSData dataWithBytes:&p length:sizeof p];
            }];
        } else m = kind == VLAD_GLOW ? [m going:end] : [m ending:end];
        [all addObject:m];
    }
    return all;
}

static CGImageRef tour_shot(double fine, NSArray<VladMark *> *marks) CF_RETURNS_RETAINED {
    size_t w = (size_t)round(SHOT_W * fine), h = (size_t)round(SHOT_H * fine);
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, colours, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colours);
    CGContextTranslateCTM(c, 0, h);
    CGContextScaleCTM(c, (double)w / SHOT_W, -(double)h / SHOT_H);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
    paint_order();
    [NSGraphicsContext restoreGraphicsState];
    vlad_marks_draw(c, marks, NSMakeRange(0, marks.count), NSMakeRect(0, 0, SHOT_W, SHOT_H));
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

// "shot" is the image alone, and "whole" the same once marked and with a backdrop,
// that comes from behind it.
static void paint_marks(VladTourPane *pane, NSRect r, NSImage *shot, NSImage *whole) {
    CGFloat g = pane.unit;
    NSRect p = NSInsetRect(r, 12 * g, 12 * g);
    CGContextRef c = NSGraphicsContext.currentContext.CGContext;
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithRoundedRect:p xRadius:12 * g yRadius:12 * g] addClip];
    if (pane.far > MARKS && whole) {
        // From where the image fills it all to where the backdrop does.
        NSSize all = whole.size, one = shot.size;
        double near = NSWidth(p) / one.width, away = MAX(NSWidth(p) / all.width, NSHeight(p) / all.height), k = near + (away - near) * tour_smooth(pane.far - MARKS);
        tour_image(whole, NSMakeRect(NSMidX(p) - all.width * k / 2, NSMidY(p) - all.height * k / 2, all.width * k, all.height * k));
    } else {
        tour_image(shot, p);
        CGContextTranslateCTM(c, p.origin.x, p.origin.y);
        CGContextScaleCTM(c, NSWidth(p) / SHOT_W, NSHeight(p) / SHOT_H);
        NSArray *marks = tour_marks(pane.far);
        vlad_marks_draw(c, marks, NSMakeRange(0, marks.count), NSMakeRect(0, 0, SHOT_W, SHOT_H));
    }
    [NSGraphicsContext restoreGraphicsState];
}

// The tools of the editor, in their order, with the one in use lit.
static void paint_tools(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit, w = (NSWidth(r) - 8 * g) / (VLAD_TOOLS + 1);
    NSArray *tools = @[@"arrow.up.right", @"rectangle", @"scribble", @"highlighter", @"textformat", @"1.circle", @"eye.slash", @"crop", @"wand.and.stars"];
    NSInteger on = pane.far <= 0 ? -1 : TRIED[MIN(MARKS, (int)ceil(pane.far) - 1)];
    for (NSInteger i = 0; i <= VLAD_TOOLS; i++) {
        NSRect one = NSMakeRect(4 * g + w * i, 4 * g, w, NSHeight(r) - 8 * g);
        if (i == on) tour_pad(one, NSHeight(one) / 2, tour_white(0.3));
        tour_symbol(tools[i], 13 * g, tour_white(i == on ? 1 : 0.82), NSMakePoint(NSMidX(one), NSMidY(one)));
    }
}

// Where each word of a centred line of its own is, in the view it is in.
static NSArray<NSValue *> *tour_word_rects(NSTextField *label) {
    NSAttributedString *all = label.attributedStringValue;
    NSString *text = all.string;
    CGFloat x = NSMidX(label.frame) - all.size.width / 2;
    NSMutableArray *rects = [NSMutableArray array];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByWords usingBlock:^(NSString *word, NSRange at, NSRange around, BOOL *stop) {
        CGFloat from = [all attributedSubstringFromRange:NSMakeRange(0, at.location)].size.width;
        CGFloat to = [all attributedSubstringFromRange:NSMakeRange(0, NSMaxRange(at))].size.width;
        [rects addObject:[NSValue valueWithRect:NSMakeRect(x + from, NSMinY(label.frame), to - from, NSHeight(label.frame))]];
    }];
    return rects;
}

// As reading the screen does it: see circle.m. A light goes down and the words
// are marked as it passes (up to 1), and then they are selected (up to 2).
static void paint_read(VladTourPane *pane, NSRect r, NSArray<NSValue *> *words, NSArray<NSValue *> *chosen) {
    CGFloat g = pane.unit, trail = 56 * g, line = NSMinY(r) + MIN(1, pane.far) * (NSHeight(r) + trail);
    for (NSValue *one in words) {
        NSRect word = one.rectValue;
        // A pale veil: on this red, one of its own colour would not be seen.
        if (NSMidY(word) < line) tour_pad(NSInsetRect(word, -3 * g, 2 * g), 5 * g, tour_white(0.16));
    }
    double taken = tour_smooth(pane.far - 1);
    if (taken > 0 && chosen.count) {
        NSRect all = NSUnionRect(chosen.firstObject.rectValue, chosen.lastObject.rectValue);
        all.size.width *= taken;
        tour_pad(NSInsetRect(all, -4 * g, 2 * g), 6 * g, vlad_rgb(VLAD_RED, 0.72));
    }
    if (pane.far <= 0 || pane.far >= 1) return;
    NSGradient *light = [[NSGradient alloc] initWithStartingColor:vlad_rgb(VLAD_RED, 0) endingColor:vlad_rgb(VLAD_RED, 0.4)];
    [light drawInRect:NSMakeRect(NSMinX(r), line - trail, NSWidth(r), trail) angle:pane.flipped ? 90 : -90];
    tour_pad(NSMakeRect(NSMinX(r), line - g, NSWidth(r), 2 * g), g, tour_white(0.92));
}

static void paint_answer(VladTourPane *pane, NSRect r, NSString *words) {
    CGFloat g = pane.unit * 1.2, side = 14 * g, gap = 8 * g, w = (NSWidth(r) - 2 * side - gap) / 2, h = 34 * g;
    [words drawAtPoint:NSMakePoint(side + 4 * g, 14 * g) withAttributes:tour_look(13 * g, NSFontWeightRegular, NSColor.whiteColor)];
    NSArray *all = @[@[@"doc.on.doc", vlad_say(@"Copy", @"Copiar"), @"⏎"], @[@"magnifyingglass", vlad_say(@"Search the Web", @"Buscar en la web"), @"S"],
        @[@"translate", vlad_say(@"Translate", @"Traducir"), @"T"]];
    for (int i = 0; i < 3; i++) {
        // The last one alone on its row, across.
        NSRect c = NSMakeRect(side + (i % 2) * (w + gap), 42 * g + (i / 2) * (h + gap), i < 2 ? w : NSWidth(r) - 2 * side, h);
        tour_pad(c, 10 * g, i ? tour_white(0.15) : vlad_rgb(VLAD_RED, 1));
        tour_symbol(all[i][0], 12.5 * g, NSColor.whiteColor, NSMakePoint(c.origin.x + 20 * g, NSMidY(c)));
        NSDictionary *look = tour_look(12.5 * g, NSFontWeightMedium, NSColor.whiteColor), *key = tour_look(11 * g, NSFontWeightSemibold, tour_white(0.92));
        NSSize s = [all[i][1] sizeWithAttributes:look], k = [all[i][2] sizeWithAttributes:key];
        [all[i][1] drawAtPoint:NSMakePoint(c.origin.x + 36 * g, NSMidY(c) - s.height / 2) withAttributes:look];
        NSRect cap = NSMakeRect(NSMaxX(c) - 27 * g, NSMidY(c) - 9 * g, 19 * g, 18 * g);
        tour_pad(cap, 5 * g, tour_white(0.16));
        [all[i][2] drawAtPoint:NSMakePoint(NSMidX(cap) - k.width / 2, NSMidY(cap) - k.height / 2) withAttributes:key];
    }
}

static NSString *tour_file(BOOL done) { return done ? vlad_say(@"Sunset.jpg", @"Atardecer.jpg") : vlad_say(@"Sunset.png", @"Atardecer.png"); }

static void paint_file(VladTourPane *pane, NSRect r, BOOL done) {
    CGFloat g = pane.unit;
    NSRect p = NSMakeRect(14 * g, 14 * g, NSWidth(r) - 28 * g, 104 * g);
    paint_view(p, 12 * g);
    if (done) {
        NSPoint m = NSMakePoint(NSMaxX(p) - 18 * g, NSMinY(p) + 18 * g);
        tour_pad(NSMakeRect(m.x - 11 * g, m.y - 11 * g, 22 * g, 22 * g), 11 * g, NSColor.whiteColor);
        tour_symbol(@"checkmark", 11 * g, vlad_rgb(VLAD_RED, 1), m);
    }
    NSDictionary *look = tour_look(14 * g, NSFontWeightMedium, NSColor.whiteColor);
    NSSize s = [tour_file(done) sizeWithAttributes:look];
    [tour_file(done) drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMaxY(p) + (NSHeight(r) - NSMaxY(p) - s.height) / 2 - g) withAttributes:look];
}

// What a file can be turned into, as the island offers it: see convert_view.blood.
static void paint_formats(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit, side = 22 * g, gap = 9 * g, w = (NSWidth(r) - 2 * side - 4 * gap) / 5, h = 42 * g;
    [tour_file(NO) drawAtPoint:NSMakePoint(side + 2 * g, 16 * g) withAttributes:tour_look(14.5 * g, NSFontWeightSemibold, NSColor.whiteColor)];
    [vlad_say(@"Choose a format", @"Elige un formato") drawAtPoint:NSMakePoint(side + 2 * g, 35 * g) withAttributes:tour_look(12 * g, NSFontWeightRegular, tour_white(0.76))];
    NSArray *all = @[@[@"JPG", vlad_say(@"White background", @"Fondo blanco")], @[@"HEIC", @""], @[@"TIFF", @""], @[@"GIF", vlad_say(@"256 colors", @"256 colores")], @[@"PDF", @""],
        @[@"ICNS", vlad_say(@"Square", @"Cuadrado")], @[@"AVIF", @""], @[@"JPEG 2000", @""], @[@"PSD", @""], @[@"ICO", vlad_say(@"Up to 256 px", @"Hasta 256 px")]];
    for (int i = 0; i < 10; i++) {
        NSRect c = NSMakeRect(side + (i % 5) * (w + gap), 66 * g + (i / 5) * (h + gap), w, h);
        BOOL lit = pane.lit && !i;
        tour_pad(c, 14 * g, tour_white(lit ? 0.95 : 0.18));
        NSDictionary *look = tour_look(13 * g, NSFontWeightSemibold, lit ? tour_ink(1) : NSColor.whiteColor), *small = tour_look(10 * g, NSFontWeightRegular, lit ? tour_ink(0.8) : tour_white(0.78));
        NSSize s = [all[i][0] sizeWithAttributes:look], n = [all[i][1] sizeWithAttributes:small];
        BOOL two = [all[i][1] length] > 0;
        [all[i][0] drawAtPoint:NSMakePoint(NSMidX(c) - s.width / 2, NSMidY(c) - s.height / 2 - (two ? 6 * g : 0)) withAttributes:look];
        if (two) [all[i][1] drawAtPoint:NSMakePoint(NSMidX(c) - n.width / 2, NSMidY(c) + 2 * g) withAttributes:small];
    }
}

#include "tour_tools.h"
#include "tour_news.h"

// ---- what this Mac can do ----

// How well the water is painted, the best first: how fine the picture is, how
// fine the ink, the rounds its pressure takes, times a second at most and what
// it costs the graphics card next to the first.
typedef struct { double fine, ink; int rounds; double most, cost; } Ease;
static const Ease EASE[] = {{1, 1, 22, 1000, 1}, {0.85, 0.9, 18, 1000, 0.8}, {0.85, 0.9, 18, 75, 0.8}, {0.7, 0.8, 16, 75, 0.64}, {0.55, 0.65, 14, 75, 0.5}, {0.55, 0.65, 14, 37, 0.75}};
enum { EASES = sizeof EASE / sizeof *EASE };

// Every so many refreshes of the screen: always as many, or it would limp.
static int tour_every(int level, double refresh) { return MAX(1, (int)ceil(1 / refresh / EASE[level].most - 0.1)); }

// Chooses among them by what the graphics card really takes. It goes down at
// once and as far as it has to, and up slowly: a change should not be seen, and
// two in a row would be.
@interface VladTourEase : NSObject
@property (readonly) int level;
// What the next picture goes on, and whether it was asked for: see "ask".
@property (atomic) id<CAMetalDrawable> next;
@property (atomic) BOOL asked;
@end
@implementation VladTourEase {
    double _hot, _full, _cool, _wait, _risen;
    BOOL _known;
@public
    // Told by Metal from a thread of its own.
    atomic_int busy;
    _Atomic double took;
}
- (int)from:(int)level under:(double)share refresh:(double)refresh {
    while (level < EASES - 1 && _full * EASE[level].cost > share * refresh * tour_every(level, refresh)) level++;
    return level;
}
// What the last picture took, and what a refresh of the screen lasts.
- (void)hear:(double)seconds refresh:(double)refresh {
    if (seconds <= 0) return;
    if (!_known) {
        // The first time, by a try nobody sees: from here on there is no hurry.
        _known = YES;
        _wait = 4, _risen = -1;
        _full = seconds;
        _level = [self from:0 under:0.8 refresh:refresh];
        return;
    }
    double now = seconds / EASE[_level].cost, lasts = refresh * tour_every(_level, refresh);
    _full += (now - _full) * 0.25;
    // With little to do the card slows down and takes its time: only what hardly
    // fits is too much.
    BOOL hot = seconds > 0.9 * lasts;
    _hot = hot ? _hot + (seconds > 2 * lasts ? 2 : 1) * lasts : MAX(0, _hot - lasts);
    if (_risen >= 0) _risen += lasts;
    if (_hot > 0.12 && _level < EASES - 1) {
        _full = MAX(_full, now);
        // It went up too soon: back to where it was, and it will think twice.
        BOOL soon = _risen >= 0 && _risen < 6;
        _level = soon ? _level + 1 : [self from:_level + 1 under:0.65 refresh:refresh];
        if (soon) _wait *= 4;
        _risen = -1;
        _hot = 0, _cool = 0;
    } else if (_level && (seconds < 0.5 * lasts || _full * EASE[_level - 1].cost < 0.65 * refresh * tour_every(_level - 1, refresh))) {
        // And so, what it could do is only known by asking for it.
        if ((_cool += lasts) < _wait) return;
        _level--;
        _risen = 0, _cool = 0;
    } else _cool = MAX(0, _cool - 8 * lasts);
}
@end

// ---- the shortcuts ----

// As they were chosen, in the order of chords.blood: the key, what is held with
// it and how that key is written. Without one, the key is NO_KEY.
enum { NO_KEY = 0xFFFF };
static struct { NSUInteger key, bits; } tour_chords[CHORDS] = {{9, 3}, {1, 3}, {3, 3}, {46, 3}};
static NSString *tour_signs[CHORDS];

uint64_t vlad_tour_chord(uint64_t which, uint64_t how, const uint8_t *sign, size_t len) {
    @autoreleasepool {
        if (which >= CHORDS) return 0;
        tour_chords[which].key = how & 0xFFFF;
        tour_chords[which].bits = how >> 16;
        tour_signs[which] = [[NSString alloc] initWithBytes:sign length:len encoding:NSUTF8StringEncoding];
        return 1;
    }
}

// Which of them is asked for with "bits" and "key": BY_LAUNCHER for that of the
// launcher, always with the space bar, and -1 for none.
static NSInteger tour_chord_at(NSUInteger bits, NSUInteger key, NSUInteger launcher) {
    for (int i = 0; i < CHORDS; i++) if (tour_chords[i].key == key && tour_chords[i].bits == bits) return i;
    return launcher && key == 49 && bits == launcher ? BY_LAUNCHER : -1;
}

// One of the keys, for VladTourKeys.
static NSArray *tour_cap(NSString *sign) {
    if (sign.length < 2) return @[sign ?: @"", @"", @0, @1];
    return @[sign.length > 3 ? @"" : sign, sign.length > 3 ? sign.lowercaseString : @"", @0, sign.length > 3 ? @2.6 : @1.2];
}
static NSArray<NSArray *> *tour_held(NSUInteger bits) {
    NSMutableArray *caps = [NSMutableArray array];
    if (bits & 1) [caps addObject:@[@"⌃", @"control", @(NSEventModifierFlagControl), @1.18]];
    if (bits & 2) [caps addObject:@[@"⌥", vlad_say(@"option", @"opción"), @(NSEventModifierFlagOption), @1.12]];
    if (bits & 4) [caps addObject:@[@"⇧", @"shift", @(NSEventModifierFlagShift), @1.18]];
    if (bits & 8) [caps addObject:@[@"⌘", vlad_say(@"command", @"comando"), @(NSEventModifierFlagCommand), @1.3]];
    return caps;
}
// Those of a shortcut, and none without it.
static NSArray<NSArray *> *tour_caps(NSInteger chord, NSUInteger launcher) {
    if (chord == BY_LAUNCHER) return launcher ? [tour_held(launcher) arrayByAddingObject:@[@"", vlad_say(@"space", @"espacio"), @0, @2.6]] : @[];
    if (chord < 0 || chord >= CHORDS || tour_chords[chord].key == NO_KEY) return @[];
    static NSString *const came[] = {@"V", @"S", @"F", @"M"};
    // The space bar is the same key in each language of the tour.
    NSString *sign = tour_chords[chord].key == 49 ? vlad_say(@"Space", @"Espacio") : tour_signs[chord].length ? tour_signs[chord] : came[chord];
    return [tour_held(tour_chords[chord].bits) arrayByAddingObject:tour_cap(sign)];
}
// And as they are said: "Control Option V".
static NSString *tour_spoken(NSArray<NSArray *> *caps) {
    NSMutableArray *all = [NSMutableArray array];
    for (NSArray *cap in caps) [all addObject:[cap[1] length] ? [cap[1] capitalizedString] : cap[0]];
    return [all componentsJoinedByString:@" "];
}

// ---- the tools, in their list ----

@interface VladTourRow : NSView
@property VladTourTool *tool;
@property CGFloat unit;
@property (nonatomic) BOOL chosen;
@property (copy) void (^fire)(void);
@end
@implementation VladTourRow {
    BOOL _over;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityRadioButtonRole;
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (NSString *)accessibilityLabel { return [NSString stringWithFormat:@"%@. %@", self.tool.name, self.tool.line]; }
- (NSString *)accessibilityHelp { return self.tool.more; }
- (id)accessibilityValue { return @(self.chosen); }
- (BOOL)accessibilityPerformPress {
    if (self.fire) self.fire();
    return YES;
}
- (void)setChosen:(BOOL)chosen { if (chosen != _chosen) { _chosen = chosen; self.needsDisplay = YES; } }
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:11 * self.unit yRadius:11 * self.unit] fill]; }
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)mouseEntered:(NSEvent *)e { _over = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e { _over = NO; self.needsDisplay = YES; }
- (void)mouseDown:(NSEvent *)e {}
- (void)mouseUp:(NSEvent *)e { if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self accessibilityPerformPress]; }
- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 49 && !(e.modifierFlags & (NSEventModifierFlagOption | NSEventModifierFlagControl | NSEventModifierFlagCommand | NSEventModifierFlagShift))) [self accessibilityPerformPress];
    else [super keyDown:e];
}
- (void)drawRect:(NSRect)dirty {
    CGFloat k = self.unit, x = 40 * k, room = NSWidth(self.bounds) - x - 8 * k, middle = NSMidY(self.bounds);
    if (self.chosen || _over) tour_pad(self.bounds, 11 * k, tour_white(self.chosen ? 0.22 : 0.1));
    tour_symbol(self.tool.symbol, 15 * k, tour_white(self.chosen ? 1 : 0.9), NSMakePoint(21 * k, middle));
    // Smaller rather than cut: every word of it counts.
    void (^say)(NSString *, CGFloat, NSFontWeight, CGFloat, BOOL) = ^(NSString *words, CGFloat size, NSFontWeight weight, CGFloat alpha, BOOL under) {
        CGFloat wide = [words sizeWithAttributes:tour_look(size, weight, NSColor.whiteColor)].width;
        NSDictionary *look = tour_look(wide > room ? size * room / wide : size, weight, tour_white(alpha));
        NSSize s = [words sizeWithAttributes:look];
        [words drawAtPoint:NSMakePoint(x, under ? middle + 0.5 * k : middle - s.height + 0.5 * k) withAttributes:look];
    };
    say(self.tool.name, MAX(11, 13.5 * k), NSFontWeightSemibold, 1, NO);
    say(self.tool.line, MAX(10, 11.5 * k), NSFontWeightRegular, 0.8, YES);
}
@end

// ---- the whole of it ----

@interface VladTourTimer : NSObject
@property double at;
@property (copy) void (^what)(void);
@end
@implementation VladTourTimer
@end

@interface VladTourView : NSView
@property BOOL calm;
@property BOOL copies;
// It only shows what is new.
@property BOOL news;
@property NSInteger step;
@property NSUInteger combo;
// What this step asks for was done.
@property (readonly) BOOL tried;
// The tool that is chosen, and whether a real voice is being listened to.
@property (readonly) NSInteger chosen;
@property (readonly) BOOL listens;
@property (copy) void (^over)(BOOL open);
@end

@implementation VladTourView {
    Spring _p[MOVING];
    BOOL _there[3];
    double _clock, _entered, _lastInk;
    CGFloat _g, _cx, _mid, _notchW, _notchH, _notchR;
    BOOL _pressed, _leaving, _shown, _loose;
    NSMutableArray<VladTourTimer *> *_timers;
    NSMutableArray<NSView *> *_words;
    NSMutableArray<VladTourPane *> *_panes;
    NSMutableArray<VladTourButton *> *_always;
    VladTourKeys *_keys;
    VladTourButton *_next, *_speaker;
    VladFrame *_frame;
    CALayer *_sky;
    CAMetalLayer *_metal;
    id<MTLDevice> _card;
    id<MTLCommandQueue> _queue;
    id<MTLComputePipelineState> _painter, _flow, _turns, _press, _even, _carry, _drift, _veil, _dye;
    id<MTLTexture> _still;
    // The water: how it moves, its pressure and the ink in it, each twice, to
    // read one while the other is written.
    id<MTLTexture> _way[2], _push[2], _ink[2], _curl, _gap;
    // And how it is seen.
    id<MTLTexture> _bent, _mist, _veils, _scene;
    Jet _jets[JETS];
    double _hit;
    NSPoint _hand, _handWas;
    // How fine the picture is, how fine it would be at best, and the screen.
    CGFloat _scale, _finest, _dots;
    VladTourEase *_ease;
    int _level, _turn;
    dispatch_queue_t _aside;
    id<CAMetalDrawable> _done;
    double _owed;
    // The file of the converter, in the hand: from where in it, where it was,
    // whether it was moved, and whether it is over the notch.
    BOOL _held, _went, _near;
    NSSize _by;
    NSPoint _from;
    // The tools: the rows of the list, the one that is chosen, what is said of
    // it, how large it all is and where its glass goes.
    NSArray<VladTourTool *> *_tools;
    NSMutableArray<VladTourRow *> *_rows;
    NSMutableArray<NSView *> *_told;
    NSInteger _chosen;
    CGFloat _k;
    NSRect _stage, _about;
    // The voice in the water: whether there is one and whether it is a real one,
    // since when, how loud it comes and how loud it is, the levels that are still
    // on their way, and the part of a wave and of a level it is in.
    BOOL _speaks, _hears, _low, _quiet;
    double _since, _force, _loud, _levels[LEVELS], _wave, _beat;
    NSPoint _mouth;
    VladTourButton *_try;
    VladTourPane *_said, *_bars, *_ear;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)tried { return _pressed; }
- (NSInteger)chosen { return _chosen; }
- (BOOL)listens { return _hears; }

- (instancetype)initWithFrame:(NSRect)frame notch:(NSSize)notch scale:(CGFloat)scale unseen:(BOOL)unseen {
    if (!(self = [super initWithFrame:frame])) return nil;
    CAMetalLayer *metal = [CAMetalLayer layer];
    _card = metal.preferredDevice;
    if (!_card) return nil;
    NSError *why;
    id<MTLLibrary> library = [_card newLibraryWithSource:@(VLAD_INK) options:nil error:&why];
    id<MTLComputePipelineState> made[9];
    NSArray *names = @[@"water", @"flow", @"turns", @"press", @"even", @"carry", @"drift", @"veils", @"dye"];
    BOOL all = library != nil;
    for (int i = 0; i < 9 && all; i++) {
        made[i] = [_card newComputePipelineStateWithFunction:[library newFunctionWithName:names[i]] error:&why];
        all = made[i] != nil;
    }
    if (!all) {
        fprintf(stderr, "vlad: the tour cannot be painted: %s\n", why.localizedDescription.UTF8String);
        return nil;
    }
    _painter = made[0], _flow = made[1], _turns = made[2], _press = made[3], _even = made[4], _carry = made[5];
    _drift = made[6], _veil = made[7], _dye = made[8];
    _queue = [_card newCommandQueue];
    _aside = dispatch_queue_create("vlad.tour", DISPATCH_QUEUE_SERIAL);
    self.wantsLayer = YES;
    CGFloat w = frame.size.width, h = frame.size.height;
    // Enough of them, and no more, on a very big screen: nothing in it is thin.
    _scale = _finest = MIN(scale, sqrt(6.2e6 / (w * h)));
    _dots = scale;
    _ease = [VladTourEase new];
    _sky = unseen ? [CALayer layer] : metal;
    if (!unseen) {
        _metal = metal;
        metal.device = _card;
        metal.pixelFormat = MTLPixelFormatBGRA8Unorm;
        metal.framebufferOnly = NO;
        metal.opaque = NO;
        metal.presentsWithTransaction = YES;
        CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        metal.colorspace = colours;
        CGColorSpaceRelease(colours);
        metal.contentsScale = _scale;
        metal.drawableSize = CGSizeMake(round(w * _scale), round(h * _scale));
    }
    _sky.frame = self.bounds;
    [self.layer addSublayer:_sky];

    _g = MAX(0.74, MIN(1.3, h / 956));
    _cx = w / 2;
    _mid = round(h * 0.345);
    // Without a notch, what passes for one: see "vlad_notch_of".
    _notchW = notch.height > 0 ? notch.width / 2 : 92;
    _notchH = notch.height > 0 ? notch.height : 25;
    _notchR = 9;
    _timers = [NSMutableArray array];
    _words = [NSMutableArray array];
    _panes = [NSMutableArray array];
    _always = [NSMutableArray array];
    _rows = [NSMutableArray array];
    _told = [NSMutableArray array];
    _tools = tour_tools();
    _chosen = TOOL_DICTATE;
    _step = -1;
    for (int i = 0; i < MOVING; i++) _p[i] = (Spring){0, 0, 0, 120, 20};
    [self put:NOTCH_W at:_notchW];
    [self put:NOTCH_H at:_notchH];
    [self put:NOTCH_R at:_notchR];
    [self put:NECK at:46 * _g];
    [self put:POOL at:h * 1.35];
    [self put:TOP at:h + 60];
    _hit = -1;
    [self fill];
    for (int i = 0; i < 3; i++) [self tuck:i];

    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];

    _frame = [[VladFrame alloc] initWithScale:scale];
    [self.layer addSublayer:_frame];
    return self;
}

// ---- the water ----

- (id<MTLTexture>)sheet:(MTLPixelFormat)format w:(double)w h:(double)h {
    MTLTextureDescriptor *how = [NSClassFromString(@"MTLTextureDescriptor") texture2DDescriptorWithPixelFormat:format
        width:(NSUInteger)MAX(16, round(w)) height:(NSUInteger)MAX(16, round(h)) mipmapped:NO];
    how.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
    // The card's alone: with those of Intel and AMD a texture cannot be shared.
    how.storageMode = MTLStorageModePrivate;
    id<MTLTexture> sheet = [_card newTextureWithDescriptor:how];
    // Still, and with nothing in it.
    NSUInteger row = sheet.width * (format == MTLPixelFormatRGBA16Float ? 8 : 4);
    id<MTLBuffer> none = [_card newBufferWithLength:row * sheet.height options:MTLResourceStorageModePrivate];
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    id<MTLBlitCommandEncoder> copy = [work blitCommandEncoder];
    [copy fillBuffer:none range:NSMakeRange(0, none.length) value:0];
    [copy copyFromBuffer:none sourceOffset:0 sourceBytesPerRow:row sourceBytesPerImage:none.length sourceSize:MTLSizeMake(sheet.width, sheet.height, 1)
        toTexture:sheet destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
    [copy endEncoding];
    [work commit];
    return sheet;
}

// A part of the picture, back from the card.
- (NSData *)bits:(MTLRegion)part {
    NSUInteger row = part.size.width * 4;
    id<MTLBuffer> bits = [_card newBufferWithLength:row * part.size.height options:MTLResourceStorageModeShared];
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    id<MTLBlitCommandEncoder> copy = [work blitCommandEncoder];
    [copy copyFromTexture:_still sourceSlice:0 sourceLevel:0 sourceOrigin:part.origin sourceSize:part.size
        toBuffer:bits destinationOffset:0 destinationBytesPerRow:row destinationBytesPerImage:bits.length];
    [copy endEncoding];
    [work commit];
    [work waitUntilCompleted];
    return [NSData dataWithBytes:bits.contents length:bits.length];
}

// As fine as the eye asks for, and no more: the ink is finer than its movement.
- (void)fill {
    double w = NSWidth(self.bounds), h = NSHeight(self.bounds), cell = MAX(w / 460, h / 460) / MAX(MIN(1, _finest), 0.4), wide = MAX(4, w / 480);
    for (int i = 0; i < 2; i++) {
        _way[i] = [self sheet:MTLPixelFormatRG16Float w:w / cell h:h / cell];
        _push[i] = [self sheet:MTLPixelFormatR32Float w:w / cell h:h / cell];
    }
    _bent = [self sheet:MTLPixelFormatRGBA16Float w:w / wide h:h / wide];
    _mist = [self sheet:MTLPixelFormatRGBA16Float w:w / wide h:h / wide];
    _curl = [self sheet:MTLPixelFormatR16Float w:w / cell h:h / cell];
    _gap = [self sheet:MTLPixelFormatR16Float w:w / cell h:h / cell];
    [self soak];
}

- (void)soak {
    double w = NSWidth(self.bounds), h = NSHeight(self.bounds), dot = MAX(1.15, w / 1500) / MIN(1, _finest) / EASE[_level].ink;
    for (int i = 0; i < 2; i++) _ink[i] = [self sheet:MTLPixelFormatR16Float w:w / dot h:h / dot];
    _veils = [self sheet:MTLPixelFormatR16Float w:w / dot h:h / dot];
    _scene = [self sheet:MTLPixelFormatRGBA16Float w:w / dot h:h / dot];
}

// As this Mac can: the same picture, finer or less so. The ink stays as it was.
- (void)settle {
    if (_level == _ease.level) return;
    _level = _ease.level;
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    if (_scale != _finest * EASE[_level].fine) {
        _scale = _finest * EASE[_level].fine;
        _still = nil;
        _metal.drawableSize = CGSizeMake(round(w * _scale), round(h * _scale));
    }
    id<MTLTexture> was = _ink[0];
    [self soak];
    // Carried nowhere, in no time: only from one to the other.
    float a[LOOK * 4];
    [self look:a step:0];
    a[90] = 1;
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    id<MTLComputeCommandEncoder> brush = [work computeCommandEncoder];
    [brush setBytes:a length:sizeof a atIndex:0];
    [self run:_carry on:brush with:@[was, _way[0], _mist, _ink[0]]];
    [brush endEncoding];
    [work commit];
}

- (void)run:(id<MTLComputePipelineState>)what on:(id<MTLComputeCommandEncoder>)brush with:(NSArray<id<MTLTexture>> *)sheets {
    [self run:what on:brush with:sheets size:sheets.lastObject];
}
- (void)run:(id<MTLComputePipelineState>)what on:(id<MTLComputeCommandEncoder>)brush with:(NSArray<id<MTLTexture>> *)sheets size:(id<MTLTexture>)to {
    [brush setComputePipelineState:what];
    for (NSUInteger i = 0; i < sheets.count; i++) [brush setTexture:sheets[i] atIndex:i];
    NSUInteger x = what.threadExecutionWidth, y = what.maxTotalThreadsPerThreadgroup / x;
    [brush dispatchThreads:MTLSizeMake(to.width, to.height, 1) threadsPerThreadgroup:MTLSizeMake(x, y, 1)];
}

// One step of the water. With Reduce Motion it does not flow: it only dyes.
- (void)stir:(id<MTLComputeCommandEncoder>)brush {
    if (!self.calm) {
        [self run:_flow on:brush with:@[_way[0], _ink[0], _curl, _way[1]]];
        [self run:_turns on:brush with:@[_way[1], _curl, _gap]];
        for (int i = 0; i < EASE[_level].rounds; i++) {
            [self run:_press on:brush with:@[_push[0], _gap, _push[1]]];
            id<MTLTexture> was = _push[0];
            _push[0] = _push[1], _push[1] = was;
        }
        [self run:_even on:brush with:@[_way[1], _push[0], _way[0]]];
    }
    [self run:_carry on:brush with:@[_ink[0], _way[0], _mist, _ink[1]]];
    id<MTLTexture> was = _ink[0];
    _ink[0] = _ink[1], _ink[1] = was;
}

- (void)jet:(int)n x:(double)x y:(double)y r:(double)r ink:(double)ink vx:(double)vx vy:(double)vy for:(double)seconds {
    if (!self.calm) _jets[n] = (Jet){x, y, r, ink, vx, vy, _clock + seconds};
}

// Another drop, from the notch: every step dyes a little more.
- (void)drip {
    if (self.calm) return;
    CGFloat g = _g;
    [self move:NOTCH_H to:_notchH + 12 * g pull:240 drag:15];
    [self move:NOTCH_R to:16 * g];
    double side = (self.step % 2 ? 1 : -1) * g;
    [self after:0.16 do:^{
        [self quiet_notch];
        [self jet:0 x:self->_cx + side * 6 y:self->_notchH + 14 * g r:12 * g ink:13 vx:side * 34 vy:460 * g for:0.62];
        [self jet:1 x:self->_cx - side * 17 y:self->_notchH + 10 * g r:8 * g ink:12 vx:-side * 26 vy:300 * g for:1.0];
        [self sound:@"drip" loud:0.36];
    }];
    [self after:0.52 do:^{ [self sound:@"bead" loud:0.2]; [self jet:2 x:self->_cx + side * 27 y:self->_notchH + 8 * g r:7 * g ink:12 vx:side * 12 vy:250 * g for:0.9]; }];
}

// Off screen it is as quiet as unseen.
- (void)sound:(NSString *)name loud:(float)loud { if (_metal) vlad_sound(name, loud); }

// ---- moving ----

- (void)put:(int)i at:(double)x { _p[i].x = _p[i].to = x; _p[i].v = 0; }
- (void)move:(int)i to:(double)x pull:(double)pull drag:(double)drag {
    _p[i].to = x;
    _p[i].pull = pull;
    _p[i].drag = drag;
    // With Reduce Motion the glass is already there, and only the words fade.
    if (self.calm && i != FAR && i != DIM && i != LATE && i != POOL) [self put:i at:x];
}
- (void)move:(int)i to:(double)x { [self move:i to:x pull:150 drag:20]; }

- (void)piece:(int)n x:(double)x y:(double)y w:(double)w h:(double)h r:(double)r turn:(double)t ink:(double)ink pull:(double)pull drag:(double)drag {
    double to[PIECE] = {x, y, w, h, r, t, ink};
    for (int i = 0; i < PIECE; i++) [self move:A + n * PIECE + i to:to[i] pull:pull drag:drag];
}

// Inside the notch, where it is not seen.
- (void)tuck:(int)n {
    double at[PIECE] = {_cx, 0, _notchW * 0.7, _notchH * 0.72, _notchR, 0, 0};
    for (int i = 0; i < PIECE; i++) [self put:A + n * PIECE + i at:at[i]];
    _there[n] = NO;
}

// Back into the notch, and gone once in it.
- (void)drain:(int)n {
    if (!_there[n]) return;
    [self piece:n x:_cx y:0 w:_notchW * 0.7 h:_notchH * 0.72 r:40 * _g turn:0 ink:0 pull:120 drag:22];
    [self after:self.calm ? 0 : 0.62 do:^{ [self tuck:n]; }];
}

- (void)after:(double)seconds do:(void (^)(void))what {
    VladTourTimer *t = [VladTourTimer new];
    t.at = _clock + seconds;
    t.what = what;
    [_timers addObject:t];
}

- (void)pass:(double)dt {
    if (_metal) [self present];
    dt = MIN(dt, 0.05);
    _clock += dt;
    for (VladTourTimer *t in _timers.copy) {
        if (t.at > _clock || ![_timers containsObject:t]) continue;
        [_timers removeObject:t];
        t.what();
    }
    for (int i = 0; i < MOVING; i++) {
        Spring *s = &_p[i];
        // Small even steps: the stiffest ones stay calm at any rate.
        for (double left = dt; left > 1e-6; left -= 1.0 / 240) {
            double d = MIN(left, 1.0 / 240);
            s->v += (s->pull * (s->to - s->x) - s->drag * s->v) * d;
            s->x += s->v * d;
        }
    }
    [self hum:dt];
    if (!_metal) [self follow];
    [self paint:dt];
}

// What was painted since the last time, and so nobody has to wait for it, with
// the words where they were then: in the same frame.
- (void)present {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self follow];
    [_done present];
    [CATransaction commit];
    _done = nil;
}

- (void)follow {
    for (VladTourPane *pane in _panes) {
        // It is seen inside its glass, and only there.
        double x, y, w, h, off = 0;
        if (pane.piece < 0) {
            // On no glass: where it was put.
            w = NSWidth(pane.frame), h = NSHeight(pane.frame), x = NSMidX(pane.frame), y = NSMidY(pane.frame);
        } else if (pane.piece < 3) {
            int i = A + (int)pane.piece * PIECE;
            x = _p[i].x, y = _p[i + 1].x, w = _p[i + 2].x * 2, h = _p[i + 3].x * 2;
            off = hypot(_p[i].to - x, _p[i + 1].to - y) + 2 * MAX(0, fabs(_p[i + 3].to - _p[i + 3].x) - 6 * _g);
        } else if (pane.piece >= DROPS) {
            int i = (int)pane.piece - DROPS;
            x = _p[DX + i].x, y = _p[DY].x, w = h = _p[DR + i].x * 2;
            off = fabs(_p[DX + i].to - x);
        } else {
            w = _p[NOTCH_W].x * 2, h = _p[NOTCH_H].x, x = _cx, y = h / 2;
        }
        if (pane.held) off = 0;
        NSSize s = pane.frame.size;
        double there = MIN(w / s.width, h / s.height);
        double seen = tour_smooth((there - 0.93) / 0.055) * tour_smooth(1.15 - off / (14 * _g)) * (_leaving ? 0 : 1);
        if (pane.age < 0) seen = 0;
        pane.alphaValue = seen;
        NSPoint at = NSMakePoint(round(x - s.width / 2), pane.piece != 3 ? round(y - s.height / 2) : 0);
        // In the hand it goes as finely as its glass.
        if (pane.held) at = NSMakePoint(round((x - s.width / 2) * 2) / 2, round((y - s.height / 2) * 2) / 2);
        if (!NSEqualPoints(at, pane.frame.origin)) [pane setFrameOrigin:at];
        if (seen > 0.02) {
            BOOL grew = pane.age < 1.2;
            pane.age += _clock - _entered > 0 ? _clock - _lastInk : 0;
            if (self.calm) pane.age = 2;
            if (grew) pane.needsDisplay = YES;
        }
    }
    _lastInk = _clock;
    // The keys show how, until someone tries.
    if (_keys && !_pressed && !self.calm) {
        double t = fmod(_clock - _entered - 1.4, 3.2);
        NSInteger n = t < 0 || _clock - _entered < 1.4 ? -1 : (NSInteger)(t / 0.2);
        _keys.hint = _keys.held || t > 1.1 ? -1 : n;
    } else if (_keys) _keys.hint = -1;
}

// Everything the graphics card has to know: see tour_ink.h.
- (void)look:(float *)a step:(double)dt {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    float all[LOOK * 4] = {w, h, _scale, self.calm ? 0 : _clock,
        _cx, 0, MAX(0, _p[FAR].x), MAX(0, MIN(1, _p[DIM].x)),
        MAX(0, MIN(1, _p[LATE].x)), MAX(0, _p[JOIN].x), _p[NECK].x, MAX(0, MIN(1, _p[CROSS].x)),
        _cx, _p[NOTCH_W].x, _p[NOTCH_H].x, _p[NOTCH_R].x,
        _notchH, _p[TOP].x, _hit < 0 || _clock - _hit > 6 ? -1 : _clock - _hit, _p[DRINK].x,
        (_p[A].x + _p[B].x) / 2, (_p[AY].x + _p[BY].x) / 2, 27 * _g * (1 - 0.4 * MAX(0, MIN(1, _p[CROSS].x))), _p[POOL].x};
    for (int n = 0; n < 3; n++) {
        Spring *s = &_p[A + n * PIECE];
        float *to = all + 24 + n * 8;
        to[0] = s[0].x, to[1] = s[1].x, to[2] = MAX(1, s[2].x), to[3] = MAX(1, s[3].x);
        to[4] = MAX(1, s[4].x), to[5] = s[5].x, to[6] = _there[n], to[7] = MAX(0, MIN(1, s[6].x));
        all[48 + n * 4] = s[0].v, all[49 + n * 4] = s[1].v, all[50 + n * 4] = cos(s[5].x), all[51 + n * 4] = sin(s[5].x);
        Jet j = _jets[n];
        float *in = all + 64 + n * 8;
        in[0] = j.x, in[1] = j.y, in[2] = j.r, in[3] = _clock < j.until ? j.ink : 0, in[4] = j.vx, in[5] = j.vy;
    }
    all[60] = _hand.x, all[61] = _hand.y;
    if (dt > 0) {
        all[62] = MAX(-1600, MIN(1600, (_hand.x - _handWas.x) / dt)), all[63] = MAX(-1600, MIN(1600, (_hand.y - _handWas.y) / dt));
        _handWas = _hand;
    }
    all[89] = w / _way[0].width, all[90] = self.calm;
    // As far as a shadow can reach, and two pieces run together.
    float *end = all + 92;
    end[0] = _cx - _p[NOTCH_W].x - 60 * _g, end[1] = -1, end[2] = _cx + _p[NOTCH_W].x + 60 * _g, end[3] = _p[NOTCH_H].x + 60 * _g;
    for (int n = 0; n < 3; n++) {
        if (!_there[n]) continue;
        float *b = all + 24 + n * 8, c = fabsf(all[50 + n * 4]), s = fabsf(all[51 + n * 4]), x = b[2] * c + b[3] * s + 170, y = b[2] * s + b[3] * c + 170;
        end[0] = MIN(end[0], b[0] - x), end[1] = MIN(end[1], b[1] - y), end[2] = MAX(end[2], b[0] + x), end[3] = MAX(end[3], b[1] + y);
    }
    if (_p[DR].x >= 1) {
        float *drop = all + 116, r = _p[DR].x + 170;
        for (int i = 0; i < 3; i++) {
            drop[i] = _p[DX + i].x, drop[4 + i] = MAX(0, _p[DR + i].x);
            end[0] = MIN(end[0], drop[i] - r), end[2] = MAX(end[2], drop[i] + r);
        }
        drop[3] = _p[DY].x, drop[7] = MAX(0, _p[DJ].x);
    }
    if (_mouth.x > 0 && !self.calm) {
        float *voice = all + 96;
        voice[0] = _mouth.x, voice[1] = _mouth.y, voice[2] = 36 * _g, voice[3] = _wave;
        voice[4] = _beat / BEAT;
        for (int i = 0; i < LEVELS; i++) voice[5 + i] = _levels[i];
    }
    memcpy(a, all, sizeof all);
}

- (id<MTLTexture>)paper {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    if (!_still) _still = [self sheet:MTLPixelFormatBGRA8Unorm w:w * _scale h:h * _scale];
    return _still;
}

// Never more than one step of the water in a picture, however late it comes, or
// two when they are few: more of them would make the next one later still.
- (id<MTLCommandBuffer>)draw:(double)dt on:(id<MTLTexture>)to {
    float a[LOOK * 4];
    _owed += dt;
    // Up to some 75 times a second, whatever the screen's rate; in between, the
    // ink goes on the way it was going.
    int steps = EASE[_level].most < 50 ? 2 : 1;
    double most = steps / 48.0, step = dt > 0 && _owed > 1.0 / 95 ? MIN(_owed, most) : 0;
    [self look:a step:step];
    if (step > 0) _owed = 0;
    a[88] = step / steps, a[91] = MIN(_owed, most);
    // One asked for before the picture changed its size still fills the screen.
    if (to) a[2] = to.width / NSWidth(self.bounds);
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    id<MTLComputeCommandEncoder> brush = [work computeCommandEncoder];
    [brush setBytes:a length:sizeof a atIndex:0];
    [self run:_drift on:brush with:@[_bent, _mist]];
    for (int i = 0; i < steps && step > 0; i++) [self stir:brush];
    [self run:_veil on:brush with:@[_ink[0], _way[0], _bent, _veils]];
    [self run:_dye on:brush with:@[_veils, _mist, _scene]];
    if (to) [self run:_painter on:brush with:@[to, _scene] size:to];
    [brush endEncoding];
    return work;
}

- (void)time:(id<MTLCommandBuffer>)work trying:(BOOL)trying {
    VladTourEase *ease = _ease;
    atomic_fetch_add(&ease->busy, 1);
    [work addCompletedHandler:^(id<MTLCommandBuffer> done) {
        double now = done.GPUEndTime - done.GPUStartTime, best = atomic_load(&ease->took);
        // The first ones wake the card up: of the tries, the best.
        atomic_store(&ease->took, trying && best > 0 ? MIN(best, now) : now);
        atomic_fetch_sub(&ease->busy, 1);
    }];
}

- (void)paint:(double)dt {
    if (!_metal || dt <= 0) {
        id<MTLCommandBuffer> work = [self draw:dt on:self.paper];
        [work commit];
        [work waitUntilCompleted];
        return;
    }
    _done = _ease.next;
    _ease.next = nil;
    id<MTLCommandBuffer> work = [self draw:dt on:_done.texture];
    [self time:work trying:NO];
    [work commit];
    [self ask];
}

// macOS makes whoever asks for the next one wait until the screen lets it go,
// up to a second: that is waited for elsewhere.
- (void)ask {
    VladTourEase *ease = _ease;
    CAMetalLayer *metal = _metal;
    if (ease.asked) return;
    ease.asked = YES;
    dispatch_async(_aside, ^{
        @autoreleasepool { ease.next = [metal nextDrawable]; }
        ease.asked = NO;
    });
}

// Whether to paint in this refresh. The keyboard and the buttons live in the
// same thread: rather than wait here for the card, the water waits.
- (BOOL)due:(double)refresh {
    if (refresh <= 0) refresh = 1.0 / 60;
    if (++_turn < tour_every(_level, refresh)) return NO;
    if (atomic_load(&_ease->busy)) return NO;
    if (!_ease.next) {
        [self ask];
        return NO;
    }
    _turn = 0;
    [_ease hear:atomic_load(&_ease->took) refresh:refresh];
    [self settle];
    return YES;
}

// The heaviest picture there is, a few times, before there is anything to see:
// so the drop already falls as this Mac can paint it.
- (void)weigh {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    double at[PIECE] = {_cx, _mid, 332 * _g, 172 * _g, 32 * _g, 0, 0.66}, pool = _p[POOL].x, top = _p[TOP].x;
    for (int i = 0; i < PIECE; i++) [self put:A + i at:at[i]];
    _there[0] = YES;
    [self put:FAR at:hypot(w, h) * 2];
    [self put:POOL at:0];
    [self put:TOP at:-80];
    for (int i = 0; i < 8; i++) {
        id<MTLCommandBuffer> work = [self draw:1.0 / 60 on:self.paper];
        [self time:work trying:YES];
        [work commit];
    }
    [self tuck:0];
    [self put:POOL at:pool];
    [self put:TOP at:top];
    [self fill];
    [self ask];
}

// For the pictures: what is painted now, with everything on it.
- (NSBitmapImageRep *)picture {
    NSUInteger w = _still.width, h = _still.height, row = w * 4;
    NSData *data = [self bits:MTLRegionMake2D(0, 0, w, h)];
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGDataProviderRef from = CGDataProviderCreateWithCFData((CFDataRef)data);
    CGImageRef image = CGImageCreate(w, h, 8, 32, row, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst, from, NULL, NO, kCGRenderingIntentDefault);
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *on = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    CGContextRef c = on.CGContext;
    // A desktop, to see what the water covers.
    CGContextSetRGBFillColor(c, 0.36, 0.48, 0.60, 1);
    CGContextFillRect(c, CGRectMake(0, 0, w, h));
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), image);
    // The words apart: drawn as views, they come the right way up.
    NSBitmapImageRep *words = [self bitmapImageRepForCachingDisplayInRect:self.bounds];
    [self cacheDisplayInRect:self.bounds toBitmapImageRep:words];
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), words.CGImage);
    CGImageRelease(image);
    CGDataProviderRelease(from);
    CGColorSpaceRelease(colours);
    return rep;
}

// ---- words and buttons ----

- (void)enter:(NSView *)view after:(double)wait rise:(CGFloat)rise {
    CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithControlPoints:0.16 :1 :0.3 :1];
    CFTimeInterval now = CACurrentMediaTime() + wait;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0;
    fade.duration = 0.45;
    fade.beginTime = now;
    fade.fillMode = kCAFillModeBackwards;
    [view.layer addAnimation:fade forKey:@"in"];
    if (self.calm) return;
    CABasicAnimation *up = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    up.fromValue = @(rise);
    up.duration = 0.75;
    up.beginTime = now;
    up.timingFunction = ease;
    up.fillMode = kCAFillModeBackwards;
    [view.layer addAnimation:up forKey:@"up"];
}

- (void)leave:(NSView *)view {
    view.accessibilityElement = NO;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.2;
        view.animator.alphaValue = 0;
    } completionHandler:^{ [view removeFromSuperview]; }];
}

- (NSTextField *)say:(NSString *)text size:(CGFloat)size weight:(NSFontWeight)weight alpha:(CGFloat)alpha y:(CGFloat)y after:(double)wait {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = tour_white(alpha);
    label.alignment = NSTextAlignmentCenter;
    label.wantsLayer = YES;
    if (size > 30) {
        label.attributedStringValue = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: label.font,
            NSForegroundColorAttributeName: label.textColor, NSKernAttributeName: @(-0.022 * size)}];
    }
    [label sizeToFit];
    NSSize s = label.frame.size;
    label.frame = NSMakeRect(round(_cx - ceil(s.width) / 2 - 2), round(y), ceil(s.width) + 4, ceil(s.height));
    [self addSubview:label];
    [_words addObject:label];
    [self enter:label after:wait rise:18 * _g];
    return label;
}

- (VladTourButton *)button:(NSString *)title kind:(NSInteger)kind middle:(NSPoint)middle fire:(void (^)(void))fire {
    VladTourButton *b = [[VladTourButton alloc] initWithFrame:NSZeroRect];
    b.title = title;
    b.kind = kind;
    b.size = (kind == 2 ? 13.5 : 15) * _g;
    b.fire = fire;
    CGFloat w = ceil([title sizeWithAttributes:tour_look(b.size, NSFontWeightSemibold, NSColor.whiteColor)].width) + (kind == 2 ? 24 : 56) * _g;
    if (kind != 2) w = MAX(w, 148 * _g);
    CGFloat h = round((kind == 2 ? 30 : 44) * _g);
    b.frame = NSMakeRect(round(middle.x - w / 2), round(middle.y - h / 2), round(w), h);
    [self addSubview:b];
    return b;
}

- (VladTourPane *)pane:(NSInteger)piece size:(NSSize)size paint:(void (^)(VladTourPane *, NSRect))paint {
    VladTourPane *pane = [[VladTourPane alloc] initWithFrame:NSMakeRect(-9999, 0, round(size.width), round(size.height))];
    pane.wantsLayer = YES;
    pane.piece = piece;
    pane.unit = _g;
    pane.paint = paint;
    pane.alphaValue = 0;
    [self addSubview:pane];
    [_panes addObject:pane];
    return pane;
}

- (void)drop_panes {
    for (VladTourPane *pane in _panes) [self leave:pane];
    [_panes removeAllObjects];
}

// The shortcut that a step tries, or -1.
- (NSInteger)chordOf:(NSInteger)step {
    return step == OPEN ? CHORD_OPEN : step == FIND ? BY_LAUNCHER : step == SHOOT ? CHORD_SHOOT : step == CIRCLE ? CHORD_READ : -1;
}

- (NSArray<NSArray *> *)capsOf:(NSInteger)step {
    if (step == COPY) return [tour_held(8) arrayByAddingObject:tour_cap(@"C")];
    if (step == MARK) return [tour_held(8) arrayByAddingObject:tour_cap(@"E")];
    if ([self chordOf:step] < 0) return @[];
    NSArray *caps = tour_caps([self chordOf:step], self.combo);
    // Without a shortcut there is still something to press.
    return caps.count ? caps : @[@[@"", vlad_say(@"Try It", @"Pruébalo"), @0, @2.6]];
}

- (NSArray<NSString *> *)wordsOf:(NSInteger)step {
    if (self.news) return news_words(step);
    switch (step) {
        case HELLO: return @[vlad_say(@"Hi, I'm Vlad", @"Hola, soy Vlad"), vlad_say(@"I keep everything you copy, for when you need it again.", @"Guardo todo lo que copias, para cuando lo vuelvas a necesitar.")];
        case COPY: return @[vlad_say(@"Copy something", @"Copia algo"), vlad_say(@"Press the keys. It works the same in any app.", @"Aprieta las teclas. Funciona igual en cualquier app.")];
        case OPEN: return @[vlad_say(@"Open me anytime", @"Ábreme cuando quieras"), vlad_say(@"Your copies are here: click one, then paste it with ⌘V.", @"Aquí están tus copias: haz clic en una y pégala con ⌘V.")];
        case FIND: return @[vlad_say(@"Find anything", @"Encuentra lo que sea"), vlad_say(@"Apps, files, sums and copies in one bar. Its drops: emoji, files and your history.", @"Apps, archivos, cálculos y copias en una barra. Sus gotas: emoji, archivos y tu historial.")];
        case SHOOT: return @[vlad_say(@"Capture the screen", @"Captura la pantalla"), vlad_say(@"Drag over what you want: it goes straight to your copies.", @"Arrastra sobre lo que quieras: queda directo en tus copias.")];
        case MARK: return @[vlad_say(@"Fix up your images", @"Arregla tus imágenes"), vlad_say(@"Choose one and point, write, cover what's private or change its backdrop.", @"Elige una y señala, escribe, tapa lo privado o cámbiale el fondo.")];
        case CIRCLE: return @[vlad_say(@"Read the screen", @"Leer la pantalla"), vlad_say(@"Select any text on screen, as on a page.", @"Selecciona cualquier texto de la pantalla, como en una página.")];
        case CONVERT: return @[vlad_say(@"Convert files", @"Convierte archivos"), vlad_say(@"Drag one up to me and choose a format. The original stays as it is.", @"Arrastra uno hasta mí y elige un formato. El original queda como estaba.")];
        case MORE: return @[vlad_say(@"And there's more", @"Y hay más"), vlad_say(@"Choose any tool to see it. No need to try them all: keep going whenever you like.", @"Elige una herramienta para verla. No hace falta probarlas todas: sigue cuando quieras.")];
        default: return @[vlad_say(@"I live up here", @"Vivo aquí arriba"), vlad_say(@"Rest the pointer on me, or click. Everything stays on this Mac.", @"Deja el puntero sobre mí, o haz clic. Todo se queda en este Mac.")];
    }
}

- (void)dress:(NSInteger)step {
    for (NSArray *all in @[_words, _rows, _told]) for (NSView *view in all) [self leave:view];
    [_words removeAllObjects];
    [_rows removeAllObjects];
    [_told removeAllObjects];
    if (_keys) [self leave:_keys];
    if (_next) [self leave:_next];
    _keys = nil;
    _next = nil;
    CGFloat h = NSHeight(self.bounds), top = round(h * 0.645);
    NSArray<NSString *> *words = [self wordsOf:step];
    if (step == MORE) {
        [self lay_tools:words];
    } else {
        [self say:words[0] size:50 * _g weight:NSFontWeightBold alpha:1 y:top after:0.10];
        [self say:words[1] size:18 * _g weight:NSFontWeightRegular alpha:0.86 y:top + 68 * _g after:0.17];
    }
    __weak VladTourView *me = self;
    NSArray *caps = [self capsOf:step];
    BOOL ends = step == HELLO || step == READY;
    if (caps.count) {
        NSString *does = step == COPY ? vlad_say(@"Copy", @"Copiar") : step == OPEN ? vlad_say(@"Open", @"Abrir") : step == FIND ? vlad_say(@"Search", @"Buscar")
            : step == SHOOT ? vlad_say(@"Capture", @"Capturar") : step == MARK ? vlad_say(@"Edit", @"Editar") : vlad_say(@"Read the screen", @"Leer la pantalla");
        NSString *spoken = [NSString stringWithFormat:@"%@: %@", does, tour_spoken(caps)];
        _keys = [[VladTourKeys alloc] initWithCaps:caps side:round(58 * _g) spoken:spoken];
        [_keys setFrameOrigin:NSMakePoint(round(_cx - NSWidth(_keys.frame) / 2), round(top + 118 * _g))];
        _keys.fire = ^{ [me press]; };
        [self addSubview:_keys];
        [self enter:_keys after:0.26 rise:22 * _g];
    }
    BOOL last = self.news && news_beside(step, 1) < 0;
    NSString *title = last ? vlad_say(@"Done", @"Listo") : step == HELLO ? self.news ? vlad_say(@"Show Me", @"Ver") : vlad_say(@"Start", @"Empezar") : step == READY ? vlad_say(@"Open Vlad", @"Abrir Vlad") : vlad_say(@"Continue", @"Continuar");
    NSPoint at = NSMakePoint(_cx, ends ? top + 146 * _g : h * 0.905);
    // The keys are what is asked for: until then, going on is second to them. Of
    // the tools nothing is asked.
    _next = [self button:title kind:ends || step == MORE || step == PLAY ? 0 : 1 middle:at fire:^{ [me go_on]; }];
    [self enter:_next after:ends ? 0.26 : 0.5 rise:14 * _g];
    for (VladTourButton *b in _always) [b removeFromSuperview];
    [_always removeAllObjects];
    if (step != READY) {
        NSString *skip = vlad_say(@"Skip", @"Saltar");
        [_always addObject:[self button:skip kind:2 middle:NSMakePoint(NSWidth(self.bounds) - 104 * _g, h * 0.945) fire:^{ [me end:NO]; }]];
    }
    _speaker = [self button:@"" kind:2 middle:NSMakePoint(NSWidth(self.bounds) - 48 * _g, h * 0.945) fire:^{ [me hush]; }];
    _speaker.frame = NSInsetRect(_speaker.frame, -5 * _g, 0);
    [self name_speaker];
    [_always addObject:_speaker];
    if (step == HELLO) {
        for (int i = 0; i < 2; i++) {
            // Each language is named in its own.
            VladTourButton *b = [self button:i ? @"Español" : @"English" kind:2 middle:NSMakePoint((i ? 142 : 64) * _g, h * 0.945) fire:^{ [me speak:i]; }];
            b.on = vlad_in_spanish() == i;
            [_always addObject:b];
        }
    }
    if (self.window.isKeyWindow) {
        NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
            @{NSAccessibilityAnnouncementKey: [words componentsJoinedByString:@". "], NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
    }
}

- (void)speak:(int)spanish {
    if (vlad_in_spanish() == spanish) return;
    vlad_tongue(spanish);
    if (self.copies) vlad_tell(VLAD_TOUR, SAY_TONGUE, spanish);
    _tools = tour_tools();
    [self dress:self.step];
}

// ---- the steps ----

- (void)form_v:(CGFloat)y pull:(double)pull drag:(double)drag {
    // The V of the icon: two pieces that cross, and open into its wings.
    double s = 0.40 * _g, half = hypot(196, 390) / 2 * s, wide = 93 * s, turn = atan2(196, 390);
    for (int i = 0; i < 2; i++) {
        _there[i] = YES;
        [self piece:i x:_cx + (i ? 98 : -98) * s y:y w:wide h:half + wide r:wide turn:i ? turn : -turn ink:0 pull:pull drag:drag];
    }
    [self move:JOIN to:10 * _g];
    [self move:CROSS to:1 pull:40 drag:13];
}

// The two pieces of the V, one over the other: from there they are one.
- (void)merge {
    [self move:CROSS to:0 pull:220 drag:30];
    [self move:JOIN to:0 pull:220 drag:30];
    if (_there[1]) [self after:0.55 do:^{ [self tuck:1]; }];
}

- (void)quiet_notch {
    [self move:NOTCH_W to:_notchW];
    [self move:NOTCH_H to:_notchH];
    [self move:NOTCH_R to:_notchR];
}

// The notch comes out and says the copy, as the island does.
- (VladTourPane *)tell:(NSString *)words symbol:(NSString *)symbol when:(NSString *)when {
    CGFloat w = _notchW + 96 * _g, h = _notchH + 38 * _g, top = _notchH, g = _g;
    [self move:NOTCH_W to:w pull:230 drag:19];
    [self move:NOTCH_H to:h pull:230 drag:19];
    [self move:NOTCH_R to:20 * _g];
    return [self pane:3 size:NSMakeSize(w * 2, h) paint:^(VladTourPane *pane, NSRect r) { paint_glance(r, g, top, words, symbol, when); }];
}

- (void)show:(NSInteger)step {
    if (step < 0 || step >= STEPS || _leaving) return;
    [self silence];
    [_timers removeAllObjects];
    // What was cut short is where it was going.
    for (int i = 0; i < 3; i++) if (_there[i] && _p[A + i * PIECE + 1].to == 0) [self tuck:i];
    [self drain_drops];
    _frame.hidden = YES;
    vlad_catch_off();
    if (_pressed && (self.step == OPEN || self.step == FIND || self.step == CIRCLE)) [self sound:@"close" loud:0.16];
    if (self.step == CONVERT) [NSCursor.arrowCursor set];
    self.step = step;
    _pressed = _held = _near = NO;
    _entered = _clock;
    [self drop_panes];
    CGFloat h = NSHeight(self.bounds), g = _g;
    // Down to where the water is still clear: at the end, nowhere.
    const double pools[STEPS] = {0.555, 0.50, 0.44, 0.37, 0.29, 0.21, 0.13, 0.05, -0.08, -0.30, 0.21}, lates[STEPS] = {0, 0.07, 0.15, 0.25, 0.36, 0.48, 0.60, 0.74, 0.87, 1, 0.48};
    [self move:POOL to:h * pools[step] pull:3.2 drag:3.4];
    [self move:LATE to:lates[step] pull:5 drag:4.5];
    [self quiet_notch];
    if (step > HELLO) [self drip];
    if (step == HELLO || step == READY) {
        if (step == READY) [self drain:2];
        for (int i = 0; i < 2; i++) if (!_there[i]) [self tuck:i];
        [self form_v:_mid pull:90 drag:14];
        if (step == READY) [self after:1.5 do:^{ [self beat]; }];
    } else if (step == COPY) {
        [self merge];
        [self drain:2];
        _there[0] = YES;
        CGFloat w = [tour_phrase() sizeWithAttributes:tour_look(30 * g, NSFontWeightSemibold, NSColor.whiteColor)].width / 2 + 46 * g, tall = 45 * g;
        for (int i = 0; i < 2; i++) if (_there[i]) [self piece:i x:_cx y:_mid w:w h:tall r:tall turn:0 ink:0.34 pull:130 drag:19];
        [self pane:0 size:NSMakeSize(w * 2, tall * 2) paint:^(VladTourPane *pane, NSRect r) { paint_phrase(pane, r); }];
    } else if (step == MARK || step == CONVERT) {
        // What there is to do something with.
        [self merge];
        [self drain:1];
        [self drain:2];
        if (step == MARK) [self lay_shot];
        else [self lay_file:NO];
    } else if (step == MORE) {
        [self merge];
    } else {
        [self merge];
        for (int i = 0; i < 3; i++) [self drain:i];
    }
    [self dress:step];
    if (step == MORE) [self play];
    // What is new shows by itself to whoever does not try it.
    if (step == PLAY || (self.news && step == FIND)) [self after:step == PLAY ? 0.7 : 1.8 do:^{ [self press]; }];
}

// Up here: the notch swells now and then.
- (void)beat {
    if (self.step != READY || self.calm) return;
    [self move:NOTCH_W to:_notchW + 22 * _g pull:150 drag:13];
    [self move:NOTCH_H to:_notchH + 16 * _g pull:150 drag:13];
    [self move:NOTCH_R to:18 * _g];
    [self sound:@"heart" loud:0.7];
    [self after:0.42 do:^{ [self quiet_notch]; }];
    [self after:2.6 do:^{ [self beat]; }];
}

- (void)hush {
    vlad_sound_mute(!vlad_sound_muted());
    [self name_speaker];
}
- (void)name_speaker {
    BOOL quiet = vlad_sound_muted();
    _speaker.title = quiet ? vlad_say(@"Turn Sound On", @"Activar el sonido") : vlad_say(@"Mute", @"Silenciar");
    _speaker.symbol = quiet ? @"speaker.slash.fill" : @"speaker.wave.2.fill";
    _speaker.needsDisplay = YES;
}

// The keys of this step were pressed, or clicked.
- (void)press {
    if (self.step == MORE) return [self choose:_chosen];
    if (_pressed || _leaving || !_shown) return;
    if (self.step == COPY) [self do_copy];
    else if (self.step == OPEN) [self do_open];
    else if (self.step == FIND) [self do_find];
    else if (self.step == SHOOT) [self do_shoot];
    else if (self.step == MARK) [self do_mark];
    else if (self.step == CIRCLE) [self do_circle];
    else if (self.step == CONVERT) [self do_convert];
    else if (self.step == PLAY) [self do_play];
    else return;
    _pressed = YES;
    _keys.done = YES;
    [self after:0.5 do:^{ self->_keys.done = NO; }];
    if (_next) {
        _next.kind = 0;
        _next.needsDisplay = YES;
    }
}

- (void)do_copy {
    if (self.copies) vlad_keep_text(tour_phrase(), vlad_changes());
    VladTourPane *pane = _panes.firstObject;
    pane.lit = YES;
    [self sound:@"bead" loud:0.45];
    // A drop of it leaves first, and what is left goes after it.
    [self tuck:2];
    _there[2] = YES;
    double at[PIECE] = {_cx, _mid, 30 * _g, 26 * _g, 26 * _g, 0, 0};
    for (int i = 0; i < PIECE; i++) [self put:C + i at:at[i]];
    [self after:0.10 do:^{ [self piece:2 x:self->_cx y:0 w:18 * self->_g h:20 * self->_g r:60 * self->_g turn:0 ink:0 pull:70 drag:13]; }];
    [self after:0.24 do:^{
        [self piece:0 x:self->_cx y:0 w:30 * self->_g h:26 * self->_g r:60 * self->_g turn:0 ink:0 pull:80 drag:15];
        // It thins out before it goes up.
        [self move:AW to:26 * self->_g pull:260 drag:30];
    }];
    [self after:self.calm ? 0.1 : 0.52 do:^{
        [self tell:tour_phrase() symbol:@"text.alignleft" when:vlad_say(@"now", @"ahora")];
    }];
    [self after:1.1 do:^{ [self tuck:0]; [self tuck:2]; }];
    [self after:3.2 do:^{ if (self.step == COPY) [self go_on]; }];
}

- (void)pour:(int)n w:(CGFloat)w h:(CGFloat)h y:(CGFloat)y r:(CGFloat)r ink:(double)ink {
    if (!_there[n]) [self tuck:n];
    _there[n] = YES;
    [self piece:n x:_cx y:y w:w h:h r:r turn:0 ink:ink pull:105 drag:15.5];
    // First down and then wide, as something poured.
    [self move:A + n * PIECE + 2 to:w pull:74 drag:13];
}

- (void)do_open {
    CGFloat g = _g, w = 332 * g, h = 172 * g, y = _mid + 4 * g, bar = 18 * g;
    [self sound:@"open" loud:0.32];
    [self pour:0 w:w h:h y:y r:32 * g ink:0.66];
    [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *pane, NSRect r) { paint_history(pane, r); }];
    // The bar of filters comes off the body.
    [self after:0.42 do:^{
        double at[PIECE] = {self->_cx, y + h - bar, 150 * g, bar, bar, 0, 0.9};
        for (int i = 0; i < PIECE; i++) [self put:B + i at:at[i]];
        self->_there[1] = YES;
        [self move:JOIN to:22 * g pull:300 drag:34];
        [self piece:1 x:self->_cx y:y + h + 13 * g + bar w:184 * g h:bar r:bar turn:0 ink:0.9 pull:90 drag:13];
        [self pane:1 size:NSMakeSize(368 * g, bar * 2) paint:^(VladTourPane *pane, NSRect r) { paint_filters(pane, r); }];
    }];
}

// The drops come out of the end of the bar, each from the one before it.
- (void)bud:(CGFloat)end y:(CGFloat)y r:(CGFloat)r {
    CGFloat step = 2 * r + 11 * _g;
    for (int i = 0; i < 3; i++) {
        [self put:DX + i at:end - r];
        [self put:DR + i at:r * 0.82];
        [self move:DR + i to:r pull:120 drag:12];
        [self pane:DROPS + i size:NSMakeSize(r * 2, r * 2) paint:^(VladTourPane *p, NSRect all) { paint_drop(p, all, i); }];
    }
    [self put:DY at:y];
    [self put:DJ at:30 * _g];
    for (int n = 0; n < 3; n++) {
        [self after:self.calm ? 0 : 0.085 * n do:^{
            for (int i = n; i < 3; i++) [self move:DX + i to:end + 11 * self->_g + r + step * n pull:190 drag:17];
        }];
    }
    // Once apart they are drops, and nothing ties them.
    [self after:0.34 do:^{ [self move:DJ to:9 * self->_g pull:120 drag:20]; }];
}

// And the bar drinks them as it grows.
- (void)sip:(CGFloat)end {
    for (VladTourPane *pane in _panes.copy) {
        if (pane.piece < DROPS) continue;
        [_panes removeObject:pane];
        [self leave:pane];
    }
    if (_p[DR].x < 1) return;
    [self move:DJ to:30 * _g pull:300 drag:34];
    for (int i = 0; i < 3; i++) {
        [self move:DX + i to:end - 2.4 * _p[DR + i].to pull:300 drag:27];
        [self move:DR + i to:_p[DR + i].to * 0.55 pull:260 drag:28];
    }
    [self after:self.calm ? 0 : 0.30 do:^{ [self dry]; }];
}
// Or the notch does, with what they came from.
- (void)drain_drops {
    if (_p[DR].x < 1) return;
    if (_p[DY].to == 0) return [self dry];
    [self move:DY to:0 pull:120 drag:22];
    [self move:DJ to:30 * _g pull:120 drag:20];
    for (int i = 0; i < 3; i++) {
        [self move:DX + i to:_cx pull:120 drag:22];
        [self move:DR + i to:_notchH * 0.5 pull:120 drag:22];
    }
    [self after:self.calm ? 0 : 0.62 do:^{ [self dry]; }];
}
- (void)dry {
    for (int i = 0; i < 3; i++) [self put:DR + i at:0];
}

- (void)do_find {
    CGFloat g = _g, w = 300 * g, low = 33 * g, top = _mid - 74 * g, tall = 106 * g;
    // A bar with its three drops, together as wide as what it grows into.
    CGFloat bar = w - 3 * low - 16.5 * g, x = _cx - w + bar;
    [self sound:@"open" loud:0.25];
    [self pour:0 w:bar h:low y:top r:low ink:0.62];
    [self move:A to:x pull:74 drag:13];
    VladTourPane *line = [self pane:0 size:NSMakeSize(bar * 2, low * 2) paint:^(VladTourPane *p, NSRect r) { paint_field(p); }];
    line.hint = vlad_say(@"Search, calculate, or convert", @"Busca, calcula o convierte");
    [self after:self.calm ? 0.05 : 0.42 do:^{ [self bud:x + bar y:top r:low]; }];
    VladTourPane *pane = [self pane:0 size:NSMakeSize(w * 2, tall * 2) paint:^(VladTourPane *p, NSRect r) { paint_launcher(p, r); }];
    // All of it shows once something is typed.
    pane.age = -1;
    double t = self.calm ? 1.2 : 2.5;
    [self after:t - 0.05 do:^{
        [self sip:self->_cx + w];
        [self->_panes removeObject:line];
        [self leave:line];
        pane.age = 0;
        [self move:A to:self->_cx pull:210 drag:23];
        [self move:AW to:w pull:210 drag:23];
        [self move:AH to:tall pull:210 drag:23];
        [self move:AY to:top - low + tall pull:210 drag:23];
        [self move:AR to:26 * g pull:210 drag:23];
    }];
    for (NSString *so in @[@"c", @"ca", @"cal"]) {
        [self after:t do:^{ pane.typed = so; }];
        t += 0.13;
    }
    t += 1.7;
    for (NSString *so in @[@"ca", @"c", @"", @"1", @"12", @"127", @"127*", @"127*2", @"127*24"]) {
        [self after:t do:^{ pane.typed = so; }];
        t += so.length ? 0.09 : 0.25;
    }
    t += 1.8;
    for (NSString *so in @[@"127*2", @"127*", @"127", @"12", @"1", @"", @"c", @"co"]) {
        [self after:t do:^{ pane.typed = so; }];
        t += so.length ? 0.07 : 0.25;
    }
}

- (void)do_play {
    CGFloat g = _g, w = 300 * g, h = 134 * g;
    [self sound:@"open" loud:0.25];
    [self pour:0 w:w h:h y:_mid r:26 * g ink:0.66];
    VladTourPane *pane = [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *p, NSRect r) { paint_film(p, r); }];
    // At an even pace, thirty times a second as a film. Calm, one picture of it.
    int n = self.calm ? 1 : 210;
    for (int i = 1; i <= n; i++) [self after:0.5 + i / 30.0 do:^{ pane.far = self.calm ? 0.3 : (double)i / n; }];
}

// What is painted in a part of it, as a picture of the screen would have it.
- (CGImageRef)cut:(NSRect)r CF_RETURNS_RETAINED {
    [self paint:0];
    id<MTLTexture> all = self.paper;
    NSUInteger x = MAX(0, r.origin.x * _scale), y = MAX(0, r.origin.y * _scale);
    NSUInteger w = MIN(all.width - x, r.size.width * _scale), h = MIN(all.height - y, r.size.height * _scale);
    NSData *data = [self bits:MTLRegionMake2D(x, y, w, h)];
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGDataProviderRef from = CGDataProviderCreateWithCFData((CFDataRef)data);
    CGImageRef image = CGImageCreate(w, h, 8, 32, w * 4, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst, from, NULL, NO, kCGRenderingIntentDefault);
    CGDataProviderRelease(from);
    CGColorSpaceRelease(colours);
    return image;
}

// The same frame and the same flight as a real one: see pick.m and catch.m.
- (void)do_shoot {
    CGFloat g = _g;
    // Where the ink begins, which is what there is to see.
    NSRect r = NSMakeRect(round(NSWidth(self.bounds) * 0.76 - 172 * g), round(_p[POOL].to - 116 * g), 344 * g, 214 * g);
    r = NSIntegralRect(r);
    // As with the crosshair: from one corner to the other.
    double drag = self.calm ? 0.05 : 0.85;
    for (int i = 1; i <= 51; i++) {
        double k = tour_smooth(i / 51.0);
        [self after:0.12 + drag * i / 51 do:^{
            [self->_frame surround:NSMakeRect(r.origin.x, r.origin.y, round(r.size.width * k), round(r.size.height * k)) within:self.bounds dyed:YES];
        }];
    }
    [self after:0.12 + drag + 0.20 do:^{
        self->_frame.hidden = YES;
        [self sound:@"glass" loud:0.4];
        // Not on screen, there is nowhere to fly.
        if (!self->_metal || !self.window.visible) return;
        CGImageRef image = [self cut:r];
        vlad_catch(image, [self.window convertRectToScreen:[self convertRect:r toView:nil]], NO);
        CGImageRelease(image);
    }];
    [self after:0.12 + drag + (self.calm ? 3.2 : 3.9) do:^{ if (self.step == SHOOT) [self go_on]; }];
}

- (void)lay_shot {
    CGFloat g = _g, w = (SHOT_W / 2.0 + 12) * g, h = (SHOT_H / 2.0 + 12) * g;
    [self pour:0 w:w h:h y:_mid + 14 * g r:24 * g ink:0.5];
    double fine = g * MAX(1, _dots);
    CGImageRef image = tour_shot(fine, @[]);
    NSImage *shot = [[NSImage alloc] initWithCGImage:image size:NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image))];
    CGImageRelease(image);
    __block NSImage *whole;
    VladTourPane *pane = [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *p, NSRect r) { paint_marks(p, r, shot, whole); }];
    // The backdrop is the real one, and takes a while: it is made meanwhile.
    void (^make)(void) = ^{
        CGImageRef marked = tour_shot(fine, tour_marks(MARKS)), done = vlad_backdrop(marked, VLAD_BACKDROP_USUAL);
        NSImage *made = done ? [[NSImage alloc] initWithCGImage:done size:NSMakeSize(CGImageGetWidth(done), CGImageGetHeight(done))] : nil;
        CGImageRelease(marked);
        CGImageRelease(done);
        if (NSThread.isMainThread) whole = made;
        else dispatch_async(dispatch_get_main_queue(), ^{
            whole = made;
            pane.needsDisplay = YES;
        });
    };
    if (_metal) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ @autoreleasepool { make(); } });
    else make();
}

// By hand: a little at a time, from "from" to "to", in so many seconds.
- (void)draw:(VladTourPane *)pane from:(double)from to:(double)to at:(double)at for:(double)seconds {
    int n = self.calm ? 1 : MAX(1, (int)round(seconds * 60));
    for (int i = 1; i <= n; i++) {
        double far = from + (to - from) * tour_smooth((double)i / n);
        [self after:at + seconds * i / n do:^{ pane.far = far; }];
    }
}

- (void)do_mark {
    CGFloat g = _g, bar = 19 * g, wide = 168 * g, top = _p[AY].to - _p[AH].to;
    VladTourPane *image = _panes.firstObject;
    [self sound:@"open" loud:0.25];
    // The tools come off the image, over it.
    double at[PIECE] = {_cx, top + bar, 140 * g, bar, bar, 0, 0.8};
    for (int i = 0; i < PIECE; i++) [self put:B + i at:at[i]];
    _there[1] = YES;
    [self move:JOIN to:22 * g pull:300 drag:34];
    [self piece:1 x:_cx y:top - 12 * g - bar w:wide h:bar r:bar turn:0 ink:0.86 pull:90 drag:13];
    VladTourPane *tools = [self pane:1 size:NSMakeSize(wide * 2, bar * 2) paint:^(VladTourPane *pane, NSRect r) { paint_tools(pane, r); }];
    double t = 0.75;
    for (int i = 0; i <= MARKS; i++) {
        BOOL last = i == MARKS;
        if (last) t += 0.15;
        // The tool first, and then what is done with it.
        [self after:t - 0.1 do:^{
            tools.far = i + 1;
            if (last) [self sound:@"bead" loud:0.3];
        }];
        [self draw:image from:i to:i + 1 at:t for:last ? 0.7 : 0.34];
        t += 0.34 + 0.2;
    }
}

// On the words of the step itself: it works on anything there is on screen.
- (void)do_circle {
    CGFloat g = _g;
    NSTextField *title = (NSTextField *)_words.firstObject, *about = (NSTextField *)_words[1];
    NSRect all = NSInsetRect(NSUnionRect(title.frame, about.frame), -36 * g, -12 * g);
    NSArray<NSValue *> *(^here)(NSArray<NSValue *> *) = ^(NSArray<NSValue *> *rects) {
        NSMutableArray *moved = [NSMutableArray array];
        for (NSValue *one in rects) [moved addObject:[NSValue valueWithRect:NSOffsetRect(one.rectValue, -all.origin.x, -all.origin.y)]];
        return moved;
    };
    NSArray *chosen = here(tour_word_rects(title)), *words = [chosen arrayByAddingObjectsFromArray:here(tour_word_rects(about))];
    VladTourPane *read = [self pane:-1 size:all.size paint:^(VladTourPane *pane, NSRect r) { paint_read(pane, r, words, chosen); }];
    [read setFrameOrigin:all.origin];
    [self addSubview:read positioned:NSWindowBelow relativeTo:title];
    [self draw:read from:0 to:1 at:0.12 for:0.8];
    [self draw:read from:1 to:2 at:1.1 for:0.5];
    NSString *said = [self wordsOf:CIRCLE][0];
    CGFloat w = 216 * 1.2 * g, h = 66 * 1.2 * g;
    [self after:self.calm ? 0.2 : 1.75 do:^{
        [self sound:@"open" loud:0.3];
        [self pour:0 w:w h:h y:self->_mid + 10 * g r:24 * g ink:0.78];
        [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *pane, NSRect r) { paint_answer(pane, r, said); }];
    }];
}

- (void)lay_file:(BOOL)done {
    CGFloat g = _g, w = 92 * g, h = 78 * g;
    [self pour:0 w:w h:h y:_mid r:24 * g ink:0.5];
    VladTourPane *pane = [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *p, NSRect r) { paint_file(p, r, done); }];
    if (done) return;
    pane.held = YES;
    pane.accessibilityElement = YES;
    pane.accessibilityRole = NSAccessibilityButtonRole;
    pane.accessibilityLabel = [NSString stringWithFormat:vlad_say(@"Convert %@", @"Convertir %@"), tour_file(NO)];
    __weak VladTourView *me = self;
    pane.fire = ^{ [me press]; };
    [self after:2.0 do:^{ [self beckon]; }];
}

// The file shows the way, until someone tries: up a little, and back.
- (void)beckon {
    if (self.step != CONVERT || _pressed || self.calm) return;
    if (!_held) {
        [self move:AY to:_mid - 34 * _g pull:70 drag:12];
        [self move:NOTCH_H to:_notchH + 12 * _g pull:120 drag:13];
        [self move:NOTCH_R to:16 * _g];
        [self after:0.55 do:^{
            if (self->_held || self->_pressed) return;
            [self quiet_notch];
            [self move:AY to:self->_mid pull:80 drag:11];
        }];
    }
    [self after:3.4 do:^{ [self beckon]; }];
}

- (BOOL)over_file:(NSPoint)p {
    return self.step == CONVERT && !_pressed && _there[0] && fabs(p.x - _p[A].x) < _p[AW].x && fabs(p.y - _p[AY].x) < _p[AH].x;
}

// The hand takes the file, and the notch says what will happen once it is there.
- (void)grab {
    if (![self over_file:_hand]) return;
    [NSCursor.closedHandCursor set];
    [self quiet_notch];
    _held = YES;
    _went = NO;
    _from = NSMakePoint(_p[A].x, _p[AY].x);
    _by = NSMakeSize(_from.x - _hand.x, _from.y - _hand.y);
}
- (void)haul {
    if (!_held) return;
    CGFloat g = _g, x = _hand.x + _by.width, y = _hand.y + _by.height;
    _went = _went || hypot(x - _from.x, y - _from.y) > 5 * g;
    [self put:A at:x];
    [self put:AY at:y];
    BOOL near = y - _p[AH].x < _notchH + 46 * g && fabs(x - _cx) < _notchW + 130 * g;
    if (near == _near) return;
    _near = near;
    if (near) {
        [self tell:vlad_say(@"Drop to Convert", @"Suelta para convertir") symbol:@"arrow.down.circle.fill" when:@""];
        return;
    }
    [self leave:_panes.lastObject];
    [_panes removeLastObject];
    [self quiet_notch];
}
- (void)let_go {
    if (!_held) return;
    [NSCursor.arrowCursor set];
    _held = NO;
    // A click on it does the same.
    if (_near || !_went) [self press];
    else [self piece:0 x:_cx y:_mid w:_p[AW].to h:_p[AH].to r:_p[AR].to turn:0 ink:_p[AI].to pull:120 drag:15];
}

- (void)do_convert {
    CGFloat g = _g, w = 300 * g, h = 90 * g;
    [self sound:@"bead" loud:0.45];
    [self piece:0 x:_cx y:0 w:30 * g h:26 * g r:60 * g turn:0 ink:0 pull:90 drag:16];
    [self move:AW to:26 * g pull:260 drag:30];
    [self after:self.calm ? 0.05 : 0.5 do:^{
        [self drop_panes];
        [self quiet_notch];
        [self tuck:0];
        [self sound:@"open" loud:0.25];
        [self pour:0 w:w h:h y:self->_mid r:28 * g ink:0.66];
        VladTourPane *pane = [self pane:0 size:NSMakeSize(w * 2, h * 2) paint:^(VladTourPane *p, NSRect r) { paint_formats(p, r); }];
        [self after:2.3 do:^{
            pane.lit = YES;
            [self sound:@"bead" loud:0.25];
        }];
        [self after:2.85 do:^{
            [self drop_panes];
            [self lay_file:YES];
            [self tell:vlad_say(@"Done", @"Listo") symbol:@"checkmark" when:vlad_say(@"now", @"ahora")];
        }];
    }];
}

// ---- all the tools ----

- (NSTextField *)write:(NSString *)text size:(CGFloat)size weight:(NSFontWeight)weight alpha:(CGFloat)alpha at:(NSPoint)at wide:(CGFloat)wide after:(double)wait {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.selectable = NO;
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = tour_white(alpha);
    label.wantsLayer = YES;
    NSSize s = [label.cell cellSizeForBounds:NSMakeRect(0, 0, wide, 1e4)];
    label.frame = NSMakeRect(round(at.x - 2), round(at.y), wide + 4, ceil(s.height));
    [self addSubview:label];
    [self enter:label after:wait rise:12 * _k];
    return label;
}

// To the left what there is to see and what is said of it, and to the right the
// list. On a screen that is taller than wide, one over the other.
- (void)lay_tools:(NSArray<NSString *> *)words {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds), g = _g, top = _notchH + 48 * g, low = h * 0.905 - 42 * g;
    BOOL tall = w < h * 1.2;
    CGFloat k = _k = MAX(0.8, MIN(1.3, tall ? MIN(w / 860, (low - top) / 1150) : MIN(w / 1440, (low - top) / 610)));
    CGFloat edge = MAX(28, 44 * k), gap = 14 * k, between = 48 * k, head = 25 * k, parted = 16 * k;
    CGFloat col = tall ? MIN(290 * k, (w - 2 * edge - 2 * gap) / 3) : MIN(272 * k, (w - 2 * edge - between - 2 * gap - 316 * MIN(1, k)) / 3);
    CGFloat grid = 3 * col + 2 * gap, side = tall ? grid : MIN(520 * k, w - 2 * edge - between - grid);
    CGFloat list = low - top, row = MIN(47 * k, (MIN(list, 640 * k) - 2 * head - parted) / TOOL_COLUMN);
    list = TOOL_COLUMN * row + 2 * head + parted;
    CGFloat x = round((w - (tall ? grid : side + between + grid)) / 2), y = tall ? top : round(top + MAX(0, (low - top - list) / 2));
    // The words, what is seen, and what is said of it.
    NSTextField *title = [self write:words[0] size:34 * k weight:NSFontWeightBold alpha:1 at:NSMakePoint(x, y) wide:side after:0.10];
    NSTextField *about = [self write:words[1] size:MAX(12, 14.5 * k) weight:NSFontWeightRegular alpha:0.86 at:NSMakePoint(x, NSMaxY(title.frame) + 5 * k) wide:side after:0.17];
    [_words addObjectsFromArray:@[title, about]];
    CGFloat under = NSMaxY(about.frame) + 18 * k, told = 172 * k, seen = MIN(side * 0.62, tall ? 330 * k : y + list - told - under);
    _stage = NSMakeRect(x, under, side, seen);
    _about = NSMakeRect(x, NSMaxY(_stage) + 16 * k, side, told - 16 * k);
    CGFloat left = tall ? x : x + side + between, from = tall ? NSMaxY(_about) + 14 * k : y;
    NSArray<NSString *> *groups = tour_groups();
    __weak VladTourView *me = self;
    for (int i = 0, group = 0; i < TOOLS; i++) {
        int column = i / TOOL_COLUMN, at = i % TOOL_COLUMN;
        CGFloat cx = left + column * (col + gap);
        if (!at) from = tall ? NSMaxY(_about) + 14 * k : y;
        double wait = 0.14 + 0.05 * column + 0.016 * at;
        if (group < 6 && GROUPS[group] == i) {
            if (at) from += parted;
            NSTextField *name = [self write:groups[group] size:MAX(10.5, 12 * k) weight:NSFontWeightSemibold alpha:0.78 at:NSMakePoint(cx + 11 * k, from + 2 * k) wide:col - 11 * k after:wait];
            name.accessibilityRole = NSAccessibilityStaticTextRole;
            [_words addObject:name];
            from += head;
            group++;
        }
        VladTourRow *one = [[VladTourRow alloc] initWithFrame:NSIntegralRect(NSMakeRect(cx, from, col, row - 2))];
        one.tool = _tools[i];
        one.unit = k;
        one.chosen = i == _chosen;
        one.fire = ^{ [me choose:i]; };
        [self addSubview:one];
        [_rows addObject:one];
        [self enter:one after:wait rise:12 * k];
        from += row;
    }
    [self tell_tool:0.24];
}

// What is said of the one that is chosen, and how to get to it.
- (void)tell_tool:(double)wait {
    for (NSView *view in _told) [self leave:view];
    [_told removeAllObjects];
    _try = nil;
    CGFloat k = _k, x = NSMinX(_about), y = NSMinY(_about), wide = NSWidth(_about);
    VladTourTool *tool = _tools[_chosen];
    NSTextField *name = [self write:tool.name size:20 * k weight:NSFontWeightBold alpha:1 at:NSMakePoint(x, y) wide:wide after:wait];
    NSTextField *more = [self write:tool.more size:MAX(11.5, 14 * k) weight:NSFontWeightRegular alpha:0.88 at:NSMakePoint(x, NSMaxY(name.frame) + 4 * k) wide:wide after:wait + 0.04];
    [_told addObjectsFromArray:@[name, more]];
    y = NSMaxY(more.frame) + 12 * k;
    CGFloat side = 30 * k, end = x;
    NSArray *caps = tour_caps(tool.chord, self.combo);
    if (tool.keys) caps = tool.keys.length > 1 ? [tour_held(8) arrayByAddingObject:tour_cap([tool.keys substringFromIndex:1])] : @[@[@"", vlad_say(@"space", @"espacio"), @0, @2.6]];
    if (caps.count) {
        VladTourKeys *keys = [[VladTourKeys alloc] initWithCaps:caps side:side spoken:[NSString stringWithFormat:@"%@: %@", tool.name, tour_spoken(caps)]];
        [keys setFrameOrigin:NSMakePoint(round(x), round(y))];
        __weak VladTourView *me = self;
        keys.fire = ^{ [me press]; };
        [self addSubview:keys];
        [_told addObject:keys];
        [self enter:keys after:wait + 0.08 rise:10 * k];
        end = NSMaxX(keys.frame) + 12 * k;
    }
    NSString *typed = tool.chord == BY_LAUNCHER && !tool.keys ? tool.scenes.firstObject[0] : nil, *then = nil;
    if (typed.length && caps.count) then = [NSString stringWithFormat:vlad_say(@"and type “%@”", @"y escribe «%@»"), typed];
    else if (typed.length) then = [NSString stringWithFormat:vlad_say(@"In the launcher, type “%@”", @"En el lanzador, escribe «%@»"), typed];
    else if (!caps.count && tool.chord != BY_HAND) then = vlad_say(@"Choose a shortcut for it in Settings", @"Elige su atajo en Ajustes");
    else if (caps.count && tool.then) then = tool.then;
    if (then) {
        NSTextField *words = [self write:then size:MAX(11.5, 13.5 * k) weight:NSFontWeightRegular alpha:0.86 at:NSMakePoint(end, y + 7 * k) wide:NSMaxX(_about) - end after:wait + 0.08];
        // Beside the keys, in their middle, on one line or two.
        [words setFrameOrigin:NSMakePoint(words.frame.origin.x, round(y + (caps.count ? (side - NSHeight(words.frame)) / 2 : 0)))];
        [_told addObject:words];
    }
    if (tool.demo == VOICE) [self offer:NSMakePoint(end, y) after:wait + 0.08];
}

// The glass of a tool, where what there is to see goes.
- (VladTourPane *)glass:(NSSize)size middle:(NSPoint)at unit:(CGFloat)u paint:(void (^)(VladTourPane *, NSRect))paint {
    if (!_there[0]) [self tuck:0];
    _there[0] = YES;
    [self piece:0 x:at.x y:at.y w:size.width * u / 2 h:size.height * u / 2 r:MIN(26 * _k, size.height * u / 2) turn:0 ink:0.62 pull:120 drag:19];
    VladTourPane *pane = [self pane:0 size:NSMakeSize(size.width * u, size.height * u) paint:paint];
    pane.unit = u;
    return pane;
}

- (NSImage *)imageOf:(CGImageRef)image {
    NSImage *it = [[NSImage alloc] initWithCGImage:image size:NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image))];
    CGImageRelease(image);
    return it;
}

// What the one that is chosen does, on the glass. Once: whoever wants it again
// presses it again.
- (void)play {
    VladTourTool *tool = _tools[_chosen];
    NSPoint middle = NSMakePoint(NSMidX(_stage), NSMidY(_stage));
    if (tool.demo == VOICE) return [self speak_up];
    NSUInteger most = 1;
    for (NSArray *scene in tool.scenes) most = MAX(most, found_rows(scene[1]));
    NSSize size;
    switch (tool.demo) {
        // Narrower where there is little room: its words have to be read.
        case LAUNCH: size = NSMakeSize(MAX(460, MIN(600, NSWidth(_stage) / (0.8 * _k))), 80 + 46 * most); break;
        case PAST: case WHOLE_ONE: case ON_TOP: size = NSMakeSize(664, 344); break;
        case IN_IMAGE: case EDIT: case BACKDROP: size = NSMakeSize(SHOT_W + 24, SHOT_H + 24); break;
        case ANSWER: size = NSMakeSize(518.4, 158.4); break;
        case FORMATS: size = NSMakeSize(600, 180); break;
        case DONE: size = NSMakeSize(560, 220); break;
        default: size = NSMakeSize(480, 290);
    }
    CGFloat u = MIN(1.05 * _k, MIN(NSWidth(_stage) / size.width, NSHeight(_stage) / size.height));
    double t = 0.7;
    NSImage *shot, *whole;
    if (tool.demo == IN_IMAGE || tool.demo == EDIT || tool.demo == BACKDROP) {
        double fine = u * MAX(1, _dots);
        CGImageRef one = tour_shot(fine, @[]);
        if (tool.demo == BACKDROP) {
            CGImageRef made = vlad_backdrop(one, VLAD_BACKDROP_USUAL);
            if (made) whole = [self imageOf:made];
        }
        shot = [self imageOf:one];
    }
    NSImage *subject = tool.demo == STICKER ? tour_subject(164 * u, NO) : nil, *edge = subject ? tour_subject(164 * u, YES) : nil;
    int demo = tool.demo;
    VladTourPane *pane = [self glass:size middle:middle unit:u paint:^(VladTourPane *p, NSRect r) {
        if (demo == LAUNCH) paint_found(p, r);
        else if (demo == PAST) paint_history(p, r);
        else if (demo == WHOLE_ONE) paint_whole_one(p, r);
        else if (demo == ON_TOP) paint_on_top(p, r);
        else if (demo == IN_IMAGE) paint_in_image(p, r, shot);
        else if (demo == EDIT) paint_marks(p, r, shot, nil);
        else if (demo == BACKDROP) paint_backdrop(p, r, shot, whole);
        else if (demo == ANSWER) paint_chosen(p, r, tour_phrase());
        else if (demo == FORMATS) paint_formats(p, r);
        else if (demo == DONE) paint_done(p, r);
        else if (demo == AREA) paint_area(p, r);
        else if (demo == LONG) paint_long(p, r);
        else if (demo == TONGUE) paint_tongue(p, r);
        else if (demo == PILL) paint_pill(p, r);
        else if (demo == HALVES) paint_halves(p, r);
        else if (demo == STICKER) paint_sticker(p, r, subject, edge);
    }];
    if (demo == LAUNCH) {
        for (NSArray *scene in tool.scenes) t = [self type:scene on:pane at:t];
    } else if (demo == WHOLE_ONE || demo == BACKDROP) {
        [self draw:pane from:0 to:1 at:t + 0.4 for:0.6];
    } else if (demo == ON_TOP) {
        [self draw:pane from:0 to:1 at:t + 0.4 for:0.3];
        [self draw:pane from:1 to:2 at:t + 1.0 for:0.6];
    } else if (demo == EDIT) {
        for (int i = 0; i < MARKS; i++) [self draw:pane from:i to:i + 1 at:t + 0.5 * i for:0.34];
    } else if (demo == ANSWER) {
        [self draw:pane from:0 to:1 at:t for:0.4];
    } else if (demo == FORMATS) {
        [self after:t + 0.9 do:^{ pane.lit = YES; }];
    } else if (demo == AREA) {
        [self draw:pane from:0 to:1 at:t for:0.8];
        [self draw:pane from:1 to:2 at:t + 1.1 for:0.7];
    } else if (demo == LONG) {
        [self draw:pane from:0 to:1 at:t for:0.7];
        [self draw:pane from:1 to:2 at:t + 1.0 for:2.4];
    } else if (demo == TONGUE) {
        for (int i = 0; i < PHRASES; i++) [self draw:pane from:i to:i + 1 at:t + 0.4 + 0.5 * i for:0.5];
    } else if (demo == PILL) {
        // Calm, the pill is simply out.
        [self draw:pane from:0 to:2 at:t for:1.3];
    } else if (demo == STICKER) {
        [self draw:pane from:0 to:1 at:t for:0.5];
        [self draw:pane from:1 to:2 at:t + 0.7 for:0.7];
    } else if (demo == HALVES) {
        for (int i = 0; i < 3; i++) [self draw:pane from:i to:i + 1 at:t + 1.1 * i for:0.5];
    }
}

// Writes a scene of the launcher, and says when the next one can start.
- (double)type:(NSArray *)scene on:(VladTourPane *)pane at:(double)t {
    NSString *words = scene[0], *hint = scene.count > 2 ? scene[2] : nil;
    [self after:t do:^{
        pane.rows = words.length ? @[] : scene[1];
        pane.hint = hint;
        pane.typed = @"";
        pane.needsDisplay = YES;
    }];
    for (NSUInteger n = self.calm ? words.length : 1; n && n <= words.length; n++) {
        // Never half of a character.
        if (NSMaxRange([words rangeOfComposedCharacterSequenceAtIndex:n - 1]) != n) continue;
        t += self.calm ? 0 : words.length > 16 ? 0.034 : 0.07;
        NSString *so = [words substringToIndex:n];
        [self after:t do:^{ pane.typed = so; }];
    }
    [self after:t + 0.08 do:^{ pane.rows = scene[1]; }];
    return t + 2.2;
}

- (void)choose:(NSInteger)which {
    if (self.step != MORE || _leaving || which < 0 || which >= TOOLS) return;
    BOOL other = which != _chosen;
    [self silence];
    [_timers removeAllObjects];
    for (int i = 0; i < 3; i++) if (_there[i] && _p[A + i * PIECE + 1].to == 0) [self tuck:i];
    [self quiet_notch];
    [self drop_panes];
    _rows[_chosen].chosen = NO;
    _rows[which].chosen = YES;
    // The keyboard goes with it.
    if ([_rows containsObject:(id)self.window.firstResponder]) [self.window makeFirstResponder:_rows[which]];
    _chosen = which;
    _pressed = YES;
    if (other) [self tell_tool:0.05];
    [self sound:@"bead" loud:0.2];
    [self play];
    if (other) [self announce:[NSString stringWithFormat:@"%@. %@", _tools[which].name, _tools[which].more]];
}

- (void)announce:(NSString *)words {
    if (!self.window.isKeyWindow) return;
    NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: words, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}

// With the arrows, by columns; past the first and the last, as in any other step.
- (void)walk:(unsigned short)key {
    NSInteger column = _chosen / TOOL_COLUMN, at = _chosen % TOOL_COLUMN, rows = MIN(TOOL_COLUMN, TOOLS - column * TOOL_COLUMN);
    if (key == 125 || key == 126) [self choose:column * TOOL_COLUMN + (at + (key == 125 ? 1 : rows - 1)) % rows];
    else if (key == 123) column ? [self choose:_chosen - TOOL_COLUMN] : [self show:MORE - 1];
    else column < TOOL_COLUMNS - 1 ? [self choose:MIN(TOOLS - 1, _chosen + TOOL_COLUMN)] : [self go_on];
}

// A real shortcut was pressed: here it shows its tool.
- (void)chord:(NSInteger)which {
    if (self.step != MORE) {
        if (which >= 0 && which == [self chordOf:self.step]) [self press];
        return;
    }
    if (which == CHORD_DICTATE && _chosen == TOOL_DICTATE) return [self listen:YES];
    for (NSInteger n = which == BY_LAUNCHER ? GROUPS[3] : 0; n < TOOLS; n++) if (_tools[n].chord == which) return [self choose:n];
}

// ---- the voice ----

// The drop that speaks, and its words under it. The voice is made up: the
// microphone is only opened by whoever asks for it.
- (void)speak_up {
    CGFloat k = _k, r = 50 * k;
    NSPoint at = NSMakePoint(NSMidX(_stage), NSMinY(_stage) + NSHeight(_stage) * 0.40);
    _mouth = at;
    if (!_there[0]) [self tuck:0];
    _there[0] = YES;
    [self piece:0 x:at.x y:at.y w:r h:r r:r turn:0 ink:0.7 pull:130 drag:17];
    _bars = [self pane:0 size:NSMakeSize(r * 1.4, r * 1.4) paint:^(VladTourPane *pane, NSRect box) {
        CGFloat u = pane.unit;
        paint_bars(NSMakePoint(NSMidX(box), NSMidY(box)), 7 * u, 5.5 * u, 8 * u, 46 * u, pane.far);
    }];
    _bars.unit = k;
    CGFloat top = at.y + r + 20 * k;
    _said = [self pane:-1 size:NSMakeSize(NSWidth(_stage), MAX(52 * k, NSMaxY(_stage) - top)) paint:^(VladTourPane *pane, NSRect box) { paint_said(pane, box); }];
    [_said setFrameOrigin:NSMakePoint(round(NSMinX(_stage)), round(top))];
    _said.unit = k * 0.9;
    [self after:self.calm ? 0 : 0.55 do:^{ [self prompt]; }];
}

// The notch says it too, as when one dictates.
- (void)prompt {
    CGFloat w = _notchW + 96 * _g, h = _notchH + 38 * _g, top = _notchH;
    [self move:NOTCH_W to:w pull:230 drag:19];
    [self move:NOTCH_H to:h pull:230 drag:19];
    [self move:NOTCH_R to:20 * _g];
    _ear = [self pane:3 size:NSMakeSize(w * 2, h) paint:^(VladTourPane *pane, NSRect r) { paint_hearing(pane, r, top); }];
    _speaks = YES;
    _since = _clock;
}

- (void)voice:(NSString *)words {
    _said.typed = words;
    _ear.typed = words;
}

// How loud it is now, and what of it is still in the water. The waves go on until
// the last one has left.
- (void)hum:(double)dt {
    double loud = 0;
    if (_hears) loud = _force;
    else if (_speaks) {
        NSString *phrase = tour_speech();
        NSUInteger said = phrase.length;
        double t = _clock - _since;
        // Calm, it is all said, and the bars stay as they are.
        loud = self.calm ? 0.6 : tour_voice(phrase, t, &said);
        if (loud < 0) {
            loud = 0;
            // Another time, after a while.
            if (t > 9.5) _since = _clock;
        }
        [self voice:[phrase substringToIndex:said]];
    }
    _loud += (loud - _loud) * MIN(1, dt * (loud > _loud ? 24 : 11));
    // A bar that hardly moves is not painted again.
    double seen = self.calm && _speaks ? loud : round(_loud * 40) / 40;
    _bars.far = seen;
    _ear.far = seen;
    if (self.calm || _mouth.x <= 0) return;
    _wave = fmod(_wave + 5.2 * dt / BEAT, 2 * M_PI);
    for (_beat += dt; _beat >= BEAT; _beat -= BEAT) {
        memmove(_levels + 1, _levels, sizeof *_levels * (LEVELS - 1));
        _levels[0] = _loud;
    }
    if (_bars && _speaks) {
        // The drop swells with it.
        CGFloat r = (50 + 9 * _loud) * _k;
        [self move:AW to:r pull:420 drag:26];
        [self move:AH to:r pull:420 drag:26];
        [self move:AR to:r pull:420 drag:26];
        return;
    }
    double left = 0;
    for (int i = 0; i < LEVELS; i++) left = MAX(left, _levels[i]);
    if (left < 0.004 && !_bars) _mouth = NSZeroPoint;
}

// Nobody speaks any more, and nobody listens.
- (void)silence {
    if (_hears) {
        vlad_dictate(0, 0);
        [self deaf];
    }
    _speaks = NO;
    _bars = _said = _ear = nil;
}

- (void)deaf {
    vlad_dictate_to(nil);
    _hears = NO;
    _force = 0;
    if (_low) self.window.level = NSPopUpMenuWindowLevel;
    if (_quiet) vlad_sound_mute(NO);
    _low = _quiet = NO;
    [self name_try];
}

- (void)offer:(NSPoint)at after:(double)wait {
    __weak VladTourView *me = self;
    _try = [self button:@"" kind:1 middle:at fire:^{ [me listen:NO]; }];
    _try.size = MAX(11.5, 13 * _k);
    [_told addObject:_try];
    [self name_try];
    [_try setFrameOrigin:NSMakePoint(round(at.x), round(at.y + 15 * _k - NSHeight(_try.frame) / 2))];
    // Where it does not fit beside the keys, under them.
    if (NSMaxX(_try.frame) > NSMaxX(_about)) [_try setFrameOrigin:NSMakePoint(round(NSMinX(_about)), round(at.y + 42 * _k))];
    [self enter:_try after:wait rise:10 * _k];
}
- (void)name_try {
    if (!_try) return;
    _try.title = _hears ? vlad_say(@"Stop", @"Detener") : vlad_say(@"Try It with My Voice", @"Probar con mi voz");
    CGFloat w = MAX([vlad_say(@"Try It with My Voice", @"Probar con mi voz") sizeWithAttributes:tour_look(_try.size, NSFontWeightSemibold, NSColor.whiteColor)].width + 32 * _k, 90 * _k);
    [_try setFrameSize:NSMakeSize(ceil(w), round(32 * _k))];
    _try.needsDisplay = YES;
}

// Their own voice, and only because they asked: the same dictation as anywhere,
// whose words stay here. Asked again, it ends; and with its shortcut held, once
// that is let go.
- (void)listen:(BOOL)keys {
    if (self.step != MORE || _chosen != TOOL_DICTATE || _leaving) return;
    if (_hears) {
        vlad_dictate(1, vlad_in_spanish());
        return;
    }
    if (!_bars) return;
    if (!_ear) [self prompt];
    __weak VladTourView *me = self;
    vlad_dictate_to(^(uint64_t how, uint64_t value) { [me hear:how value:value words:nil]; });
    _hears = _speaks = YES;
    _force = 0;
    [self voice:@""];
    [self name_try];
    // What is asked by macOS has to be seen, and it goes under this window.
    if (_metal && vlad_dictate_asks()) {
        _low = YES;
        self.window.level = NSNormalWindowLevel;
    }
    // The music would be heard too.
    if (_metal && !vlad_sound_muted()) {
        _quiet = YES;
        vlad_sound_mute(YES);
    }
    uint64_t with = keys ? 1 | tour_chords[CHORD_DICTATE].bits << 8 | tour_chords[CHORD_DICTATE].key << 16 : 1;
    if (_metal && !vlad_dictate(with, vlad_in_spanish())) [self hear:VLAD_DICTATE_NONE value:VLAD_DEED_NO_SOUND words:nil];
}

- (void)hear:(uint64_t)how value:(uint64_t)value words:(NSString *)words {
    if (!_hears) return;
    if (_low) {
        self.window.level = NSPopUpMenuWindowLevel;
        [self.window makeKeyWindow];
        _low = NO;
    }
    if (how == VLAD_DICTATE_LEVEL) _force = MIN(1, value / 100.0);
    if (how == VLAD_DICTATE_LOADING) [self voice:[NSString stringWithFormat:vlad_say(@"Getting the voice of macOS… %d%%", @"Bajando la voz de macOS… %d %%"), (int)value]];
    if (how == VLAD_DICTATE_WORDS || how == VLAD_DICTATE_DONE) {
        if (!words) {
            NSMutableData *all = [NSMutableData dataWithLength:vlad_dictate_text(NULL, 0)];
            vlad_dictate_text(all.mutableBytes, all.length);
            words = [[NSString alloc] initWithData:all encoding:NSUTF8StringEncoding];
        }
        [self voice:words];
    }
    if (how == VLAD_DICTATE_NONE) {
        [self voice:value == VLAD_DEED_NO_EAR ? vlad_say(@"Vlad can't use the microphone: allow it in System Settings, Privacy.", @"Vlad no puede usar el micrófono: permítelo en Ajustes del Sistema, Privacidad.")
            : value == VLAD_DEED_NO_VOICE ? vlad_say(@"This Mac can't hear this language", @"Este Mac no entiende este idioma")
            : value == VLAD_DEED_NO_SOUND ? vlad_say(@"No microphone to listen with", @"No hay micrófono con que oír")
            : value == VLAD_DEED_NO_MODEL ? vlad_say(@"Couldn't get the voice of macOS", @"No se pudo bajar la voz de macOS") : vlad_say(@"Didn't hear anything", @"No se oyó nada")];
    }
    if (how == VLAD_DICTATE_DONE || how == VLAD_DICTATE_NONE) {
        [self announce:_said.typed];
        // What was said stays, and the made up voice does not talk over it.
        _speaks = NO;
        [self deaf];
        [self quiet_notch];
        if (_ear) {
            [self leave:_ear];
            [_panes removeObject:_ear];
        }
        _ear = nil;
    }
}

- (void)go_on {
    if (_leaving || !_shown) return;
    if (self.news) {
        NSInteger next = news_beside(self.step, 1);
        if (next < 0) [self end:NO];
        else [self show:next];
    } else if (self.step == READY) [self end:YES];
    else [self show:self.step + 1];
}

// ---- the start and the end ----

- (void)begin {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds), g = _g;
    [self put:FAR at:hypot(w, h) * 2];
    if (self.calm) {
        if (_metal && !self.news) vlad_sound_song(NO);
        [self put:TOP at:-60];
        [self put:POOL at:h * 0.555];
        [self land];
        return;
    }
    CGFloat top = MAX(h * 0.17, _notchH + 96 * g);
    [self move:DIM to:0.45 pull:16 drag:8];
    // Clear water comes up, to under the notch.
    [self after:0.10 do:^{ [self move:TOP to:top pull:13 drag:6.0]; }];
    // Ink swells out of the notch, hangs from it and lets go.
    [self after:0.75 do:^{
        [self move:NOTCH_W to:self->_notchW + 18 * g pull:60 drag:12];
        [self move:NOTCH_H to:self->_notchH + 14 * g pull:60 drag:12];
        [self move:NOTCH_R to:20 * g];
        [self tuck:0];
        self->_there[0] = YES;
        [self move:NECK to:52 * g pull:80 drag:18];
        [self piece:0 x:self->_cx y:self->_notchH + 34 * g w:23 * g h:27 * g r:23 * g turn:0 ink:0.35 pull:38 drag:10];
    }];
    [self after:1.42 do:^{
        [self quiet_notch];
        [self move:NECK to:20 * g pull:120 drag:20];
        // Falling: longer than wide, and faster and faster.
        [self piece:0 x:self->_cx y:top + 40 * g w:20 * g h:32 * g r:20 * g turn:0 ink:0.35 pull:95 drag:5];
    }];
    [self after:1.42 do:^{ [self fall:top]; }];
}

// Until it touches the water, and there it is a drop no more.
- (void)fall:(CGFloat)top {
    if (_p[AY].x + _p[AH].x * 0.6 < top && _hit < 0) {
        [self after:0.004 do:^{ [self fall:top]; }];
        return;
    }
    CGFloat g = _g, h = NSHeight(self.bounds);
    [self tuck:0];
    _hit = _clock;
    // What was asleep wakes up.
    [self sound:@"wake" loud:0.8];
    [self sound:@"drop" loud:0.5];
    if (_metal && !self.news) vlad_sound_song(YES);
    [self move:NECK to:46 * g pull:60 drag:16];
    [self jet:0 x:_cx - 4 * g y:top + 18 * g r:17 * g ink:14 vx:-34 * g vy:560 * g for:0.75];
    // What was left hanging goes after it.
    [self after:0.10 do:^{ [self jet:1 x:self->_cx + 36 * g y:top + 14 * g r:11 * g ink:12 vx:30 * g vy:420 * g for:1.1]; }];
    [self after:0.34 do:^{ [self jet:2 x:self->_cx - 32 * g y:top + 10 * g r:8 * g ink:12 vx:-24 * g vy:300 * g for:1.5]; }];
    // The water goes on up until it covers it all, and the ink settles.
    [self after:0.75 do:^{ [self move:TOP to:-80 pull:7 drag:5]; }];
    [self after:1.55 do:^{ [self move:POOL to:h * 0.555 pull:7 drag:5]; }];
    [self after:2.95 do:^{ [self land]; }];
}

- (void)land {
    if (_shown) return;
    _shown = YES;
    // The V comes out of the ink: from nothing, where it is thickest.
    double at[PIECE] = {_cx, _mid, 4, 4, 4, 0, 0};
    for (int n = 0; n < 2; n++) {
        _there[n] = YES;
        for (int i = 0; i < PIECE; i++) [self put:A + n * PIECE + i at:at[i]];
    }
    [self show:HELLO];
}

// A click or a key while it falls.
- (void)hurry {
    if (_shown || _leaving) return;
    [_timers removeAllObjects];
    [self quiet_notch];
    if (_metal && !self.news && _hit < 0) vlad_sound_song(NO);
    [self move:TOP to:-80 pull:26 drag:10];
    [self put:POOL at:NSHeight(self.bounds) * 0.62];
    [self land];
}

- (void)end:(BOOL)open {
    if (_leaving) return;
    [self silence];
    _leaving = YES;
    _shown = YES;
    [_timers removeAllObjects];
    if (_metal) vlad_sound_off(1.1, self.calm ? nil : @"home");
    _frame.hidden = YES;
    vlad_catch_off();
    for (NSView *view in _words) [self leave:view];
    for (NSArray *all in @[_always, _rows, _told]) for (NSView *view in all) [self leave:view];
    if (_keys) [self leave:_keys];
    if (_next) [self leave:_next];
    _next = nil;
    _keys = nil;
    [self drop_panes];
    [self quiet_notch];
    [self merge];
    [self drain_drops];
    for (int i = 0; i < 3; i++) [self drain:i];
    // It all goes back into the notch.
    [self move:DRINK to:5200 pull:60 drag:15];
    double all = hypot(NSWidth(self.bounds) / 2, NSHeight(self.bounds)) * 1.06;
    if (_p[FAR].x > all) [self put:FAR at:all];
    [self after:self.calm ? 0 : 0.14 do:^{
        [self move:FAR to:-60 pull:26 drag:10.5];
        [self move:DIM to:0 pull:30 drag:11];
    }];
    void (^over)(BOOL) = self.over;
    [self after:self.calm ? 0.25 : 0.95 do:^{ if (over) over(open); }];
}

// ---- the keyboard ----

- (void)flagsChanged:(NSEvent *)e { _keys.held = e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask; }
- (void)mouseDown:(NSEvent *)e {
    [self hurry];
    [self touch:e];
    [self grab];
}
- (void)mouseUp:(NSEvent *)e { [self let_go]; }
// The pointer stirs the water.
- (void)touch:(NSEvent *)e { _hand = [self convertPoint:e.locationInWindow fromView:nil]; }
- (void)mouseEntered:(NSEvent *)e { [self touch:e]; _handWas = _hand; }
- (void)mouseMoved:(NSEvent *)e {
    [self touch:e];
    if (self.step == CONVERT) [([self over_file:_hand] ? NSCursor.openHandCursor : NSCursor.arrowCursor) set];
}
- (void)mouseDragged:(NSEvent *)e { [self touch:e]; [self haul]; }

- (BOOL)performKeyEquivalent:(NSEvent *)e {
    if (!(e.modifierFlags & NSEventModifierFlagCommand)) return NO;
    NSString *key = e.charactersIgnoringModifiers.lowercaseString;
    NSInteger which = [self chord_of:e];
    if (([key isEqualToString:@"c"] && self.step == COPY) || ([key isEqualToString:@"e"] && self.step == MARK)) [self press];
    else if (which >= 0) [self chord:which];
    if ([key isEqualToString:@"q"] || [key isEqualToString:@"w"]) [self end:NO];
    return YES;
}

// For when Blood could not have the shortcut for itself.
- (NSInteger)chord_of:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags;
    NSUInteger bits = (held & NSEventModifierFlagControl ? 1 : 0) | (held & NSEventModifierFlagOption ? 2 : 0) | (held & NSEventModifierFlagShift ? 4 : 0) | (held & NSEventModifierFlagCommand ? 8 : 0);
    return e.isARepeat ? -1 : tour_chord_at(bits, e.keyCode, self.combo);
}

- (void)keyDown:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags & (NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand);
    if (e.keyCode == 53) {
        [self end:NO];
    } else if (!held && [e.charactersIgnoringModifiers.lowercaseString isEqualToString:@"m"]) {
        [self hush];
    } else if (!_shown) {
        [self hurry];
    } else if ([self chord_of:e] >= 0) {
        [self chord:[self chord_of:e]];
    } else if (held) {
        return;
    } else if (self.step == MORE && e.keyCode >= 123 && e.keyCode <= 126) {
        [self walk:e.keyCode];
    } else if (e.keyCode == 36 || e.keyCode == 76 || e.keyCode == 49 || e.keyCode == 124) {
        [self go_on];
    } else if (e.keyCode == 123) {
        if (self.step > HELLO) [self show:self.news ? news_beside(self.step, -1) : self.step - 1];
    } else if (e.keyCode == 48) {
        [super keyDown:e];
    }
}

// The keys move between the buttons with Tab.
- (NSArray<NSView *> *)stops {
    NSMutableArray *all = [NSMutableArray array];
    if (_next) [all addObject:_next];
    if (self.step == MORE) [all addObject:_rows[_chosen]];
    if (_try) [all addObject:_try];
    [all addObjectsFromArray:_always];
    return all;
}
- (void)insertTab:(id)sender { [self turn:1]; }
- (void)insertBacktab:(id)sender { [self turn:-1]; }
- (void)turn:(NSInteger)way {
    NSArray *all = [self stops];
    if (!all.count) return;
    NSUInteger at = [all indexOfObject:self.window.firstResponder];
    NSInteger n = all.count, to = at == NSNotFound ? (way > 0 ? 0 : n - 1) : ((NSInteger)at + way + n) % n;
    [self.window makeFirstResponder:all[to]];
}
@end

// ---- the window ----

// It has the keyboard without Vlad being the app in front: macOS may refuse to
// put it there, and then nobody would hear the keys.
@interface VladTourWindow : VladAside
@end
@implementation VladTourWindow
- (void)sendEvent:(NSEvent *)e {
    // Tab, and Return on whatever button has the keyboard.
    VladTourView *view = (VladTourView *)self.contentView;
    if (e.type == NSEventTypeKeyDown && e.keyCode == 48) {
        [view turn:e.modifierFlags & NSEventModifierFlagShift ? -1 : 1];
        return;
    }
    if (e.type == NSEventTypeKeyDown && (e.keyCode == 36 || e.keyCode == 76) && [self.firstResponder isKindOfClass:VladTourButton.class]) {
        [(VladTourButton *)self.firstResponder accessibilityPerformPress];
        return;
    }
    if (e.type == NSEventTypeFlagsChanged) [view flagsChanged:e];
    else [super sendEvent:e];
}
@end

@interface VladTourClock : NSObject
@end

static VladTourWindow *tour_window;
static CADisplayLink *tour_link;
static id tour_moved;

@implementation VladTourClock {
    CFTimeInterval _last;
}
- (void)tick:(CADisplayLink *)link {
    if (![(VladTourView *)tour_window.contentView due:link.duration]) return;
    CFTimeInterval now = link.targetTimestamp;
    double dt = _last ? now - _last : 1.0 / 60;
    _last = now;
    @autoreleasepool { [(VladTourView *)tour_window.contentView pass:dt]; }
}
@end

static void tour_close(BOOL open) {
    if (!tour_window) return;
    // However it ends, nobody is left listening.
    [(VladTourView *)tour_window.contentView silence];
    [tour_link invalidate];
    tour_link = nil;
    if (tour_moved) [NSNotificationCenter.defaultCenter removeObserver:tour_moved];
    tour_moved = nil;
    [tour_window orderOut:nil];
    tour_window = nil;
    // Already going, if it was closed as it should.
    vlad_sound_off(0.3, nil);
    vlad_tell(VLAD_TOUR, SAY_OVER, open);
    // Skipped, it asks for nothing: each thing is asked for when it is needed.
    if (open) vlad_ask_all();
}

static VladTourWindow *tour_new(NSRect frame, NSSize notch, CGFloat scale, NSUInteger combo, BOOL unseen, BOOL news) {
    VladTourWindow *window = [[VladTourWindow alloc] initWithFrame:frame];
    window.keys = YES;
    window.level = NSPopUpMenuWindowLevel;
    window.title = news ? vlad_say(@"What's New in Vlad", @"Novedades de Vlad") : vlad_say(@"Welcome to Vlad", @"Bienvenida a Vlad");
    VladTourView *view = [[VladTourView alloc] initWithFrame:(NSRect){NSZeroPoint, frame.size} notch:notch scale:scale unseen:unseen];
    if (!view) return nil;
    view.combo = combo;
    view.news = news;
    window.contentView = view;
    window.initialFirstResponder = view;
    return window;
}

// what 1 shows it, "with" being the keys of the launcher as "hotkey_bits" says
// them; 2 a shortcut was pressed, "with" being its step; 3 shows what is new,
// "with" as in 1. Says 0 if it cannot be
// shown: then the panel greets by itself.
uint64_t vlad_tour(uint64_t what, uint64_t with) {
    @autoreleasepool {
        VladTourView *now = (VladTourView *)tour_window.contentView;
        if (what == 2) {
            [now chord:with == MORE ? CHORD_DICTATE : [now chordOf:(NSInteger)with]];
            return now != nil;
        }
        if (what != 1 && what != 3) return 0;
        if (now) return 1;
        // Where the island is: that is what everything comes out of.
        NSScreen *screen = vlad_panel().screen ?: NSScreen.mainScreen;
        if (!screen) return 0;
        tour_window = tour_new(screen.frame, vlad_notch_of(screen), screen.backingScaleFactor, with, NO, what == 3);
        if (!tour_window) return 0;
        VladTourView *view = (VladTourView *)tour_window.contentView;
        view.calm = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
        view.copies = YES;
        view.over = ^(BOOL open) { tour_close(open); };
        // What was being dictated is not of the tour.
        vlad_dictate(0, 0);
        vlad_sound_on();
        [tour_window orderFrontRegardless];
        [tour_window makeKeyWindow];
        [tour_window makeFirstResponder:view];
        // Another screen, another size: it is over rather than out of place.
        tour_moved = [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { tour_close(YES); }];
        VladTourClock *clock = [VladTourClock new];
        tour_link = [view displayLinkWithTarget:clock selector:@selector(tick:)];
        [tour_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        [view weigh];
        [view begin];
        return 1;
    }
}

// ---- for tools/check_sheet.m and the pictures: never put on screen ----

static NSWindow *tour_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm, BOOL news) {
    VladTourWindow *window = tour_new((NSRect){NSZeroPoint, size}, notch, scale, 2, YES, news);
    VladTourView *view = (VladTourView *)window.contentView;
    view.calm = calm;
    [view begin];
    return window;
}

NSWindow *vlad_tour_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm) { return tour_unseen(size, notch, scale, calm, NO); }
NSWindow *vlad_news_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm) { return tour_unseen(size, notch, scale, calm, YES); }

void vlad_tour_pass(NSWindow *window, double seconds) {
    for (double t = 0; t < seconds; t += 1.0 / 60) @autoreleasepool { [(VladTourView *)window.contentView pass:1.0 / 60]; }
}

void vlad_tour_do(NSWindow *window, int what) {
    VladTourView *view = (VladTourView *)window.contentView;
    if (what == 0) [view press];
    else if (what == 1) [view go_on];
    else [view end:NO];
}

// A Mac that takes "seconds" to paint it at its best, for as many pictures. Says
// what part of its time each takes in the end, and how many times it changed.
double vlad_tour_ease(double seconds, double refresh, int pictures, int *changes) {
    VladTourEase *ease = [VladTourEase new];
    [ease hear:seconds refresh:refresh];
    *changes = 0;
    for (int i = 0; i < pictures; i++) {
        int was = ease.level;
        // Now this way and now that, as they come.
        [ease hear:seconds * EASE[was].cost * (i % 3 ? 0.94 : 1.12) refresh:refresh];
        *changes += ease.level != was;
    }
    return seconds * EASE[ease.level].cost / (refresh * tour_every(ease.level, refresh));
}

BOOL vlad_tour_tried(NSWindow *window) { return ((VladTourView *)window.contentView).tried; }
NSInteger vlad_tour_step(NSWindow *window) { return ((VladTourView *)window.contentView).step; }
NSInteger vlad_tour_tools(void) { return TOOLS; }
void vlad_tour_choose(NSWindow *window, NSInteger which) { [(VladTourView *)window.contentView choose:which]; }
NSInteger vlad_tour_chosen(NSWindow *window) { return ((VladTourView *)window.contentView).chosen; }
void vlad_tour_hear(NSWindow *window, uint64_t how, uint64_t value, NSString *words) { [(VladTourView *)window.contentView hear:how value:value words:words]; }
BOOL vlad_tour_listens(NSWindow *window) { return ((VladTourView *)window.contentView).listens; }
NSBitmapImageRep *vlad_tour_picture(NSWindow *window) { return [(VladTourView *)window.contentView picture]; }
