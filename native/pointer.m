// What pkg/ui does not expose yet: the pointer on the whole desktop (needed to
// drag the window), the shape of each screen, and glass smaller than its window.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#import "vlad.h"

// out: pointer x, pointer y, left button held (1 or 0), whether the system asks
// for less motion and less transparency, and whether a picture of the screen that
// hangs is between the pointer and the island.
uint64_t vlad_pointer(float *out, size_t cap) {
    if (!out || cap < 6) return 0;
    @autoreleasepool {
        NSPoint p = [NSEvent mouseLocation];
        out[0] = (float)p.x;
        out[1] = (float)p.y;
        out[2] = ([NSEvent pressedMouseButtons] & 1) ? 1.0f : 0.0f;
        NSWorkspace *space = [NSWorkspace sharedWorkspace];
        out[3] = space.accessibilityDisplayShouldReduceMotion;
        out[4] = space.accessibilityDisplayShouldReduceTransparency;
        out[5] = vlad_catch_over(p);
    }
    return 1;
}

// The screen with a notch (want_notch = 1) or the one holding (x, y).
// out: center x, top, notch width, notch height, visible x, y, width, height.
uint64_t vlad_screen(float x, float y, uint64_t want_notch, float *out, size_t cap) {
    if (!out || cap < 8) return 0;
    @autoreleasepool {
        NSScreen *found = nil;
        for (NSScreen *s in [NSScreen screens]) {
            if (want_notch ? s.safeAreaInsets.top > 0 : NSPointInRect(NSMakePoint(x, y), s.frame)) {
                found = s;
                break;
            }
        }
        if (!found) found = [NSScreen mainScreen];
        if (!found) return 0;
        NSRect f = found.frame, v = found.visibleFrame;
        CGFloat notch_h = found.safeAreaInsets.top;
        CGFloat notch_w = 0;
        if (notch_h > 0) {
            notch_w = f.size.width - found.auxiliaryTopLeftArea.size.width - found.auxiliaryTopRightArea.size.width;
        }
        out[0] = (float)NSMidX(f);
        out[1] = (float)NSMaxY(f);
        out[2] = (float)notch_w;
        out[3] = (float)notch_h;
        out[4] = (float)v.origin.x;
        out[5] = (float)v.origin.y;
        out[6] = (float)v.size.width;
        out[7] = (float)v.size.height;
    }
    return 1;
}

// Remembered: menus, the save panel and a drag image are panels of the app too.
NSPanel *vlad_panel(void) {
    static __weak NSPanel *mine;
    if (mine) return mine;
    for (NSWindow *window in NSApp.windows) {
        // Nor are the settings, the colours, the editor or the card of a permission the island.
        if ([window isKindOfClass:[NSPanel class]] && ![window isKindOfClass:NSSavePanel.class]
            && ![window isKindOfClass:NSColorPanel.class] && !vlad_is_sheet(window) && !vlad_is_edit(window) && !vlad_is_allow(window) && !vlad_is_aside(window)) return mine = (NSPanel *)window;
    }
    return nil;
}

// Moves the panel. Blood's own call refuses places that only cover the menu
// bar, which is where the island rests.
uint64_t vlad_move(float x, float y) {
    NSPanel *panel = vlad_panel();
    if (!panel) return 0;
    [panel setFrameOrigin:NSMakePoint(x, y)];
    return 1;
}

// Blood's frames and these layers reach the screen on their own schedules. From
// hold(1) to hold(0) every change waits, so that what moved here and what Blood
// draws next appear in the same frame.
uint64_t vlad_hold(uint64_t on) {
    static BOOL held;
    if (held) [CATransaction commit];
    held = on != 0;
    if (held) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
    }
    return 1;
}

// The edge, the drop, the bar of the filters and the three beside the launcher.
enum { PANES = 6, FALLS = 5, PANE = 7, PADS = 7, PAD = 5, GIVEN = PANES * PANE + 6 };

// The panes on screen, as last given to vlad_glass.
static float vlad_panes[PANES * PANE];
// Where the pointer calls a pill that hides: x, y, width and height.
static float vlad_call[4];

// Whether a point of the screen is on a pane that takes clicks, or this close.
BOOL vlad_over(NSPoint p, CGFloat margin) {
    NSRect f = vlad_panel().frame;
    CGFloat x = p.x - f.origin.x, y = NSMaxY(f) - p.y;
    for (int i = 0; i < PANES; i++) {
        float *g = vlad_panes + i * PANE;
        if (g[6] < 0.5f) continue;
        if (x >= g[0] - margin && x <= g[0] + g[2] + margin && y >= g[1] - margin && y <= g[1] + g[3] + margin) return YES;
    }
    float *c = vlad_call;
    return c[2] > 0 && x >= c[0] && x < c[0] + c[2] && y >= c[1] && y < c[1] + c[3];
}

NSRect vlad_body(void) {
    NSRect f = vlad_panel().frame;
    float *g = vlad_panes + (vlad_panes[PANE + 6] > 0.5f ? PANE : 0);
    return NSMakeRect(NSMinX(f) + g[0], NSMaxY(f) - g[1] - g[3], g[2], g[3]);
}

// Its body is never this tall but when it is open, nor the drop this wide: the
// launcher opens as a bar.
BOOL vlad_is_open(void) {
    for (int i = 0; i < 2; i++) if (vlad_panes[i * PANE + 6] > 0.5f && (vlad_panes[i * PANE + 3] > 120 || (i && vlad_panes[i * PANE + 2] > 300))) return YES;
    return NO;
}

VladRest vlad_rest_on(NSScreen *screen) {
    if (vlad_skin_now().pill) return VLAD_PILL;
    if (screen.safeAreaInsets.top > 0) return VLAD_NOTCH;
    NSRect f = vlad_panel().frame;
    return vlad_panes[6] > 0.5f && NSPointInRect(NSMakePoint(NSMidX(f), NSMidY(f)), screen.frame) ? VLAD_TAB : VLAD_BARE;
}

// The same as "closed_shape" in liquid.blood.
NSSize vlad_notch_of(NSScreen *screen) {
    CGFloat w = NSWidth(screen.frame), h = screen.safeAreaInsets.top;
    if (h > 0) return NSMakeSize(w - NSWidth(screen.auxiliaryTopLeftArea) - NSWidth(screen.auxiliaryTopRightArea), h);
    return NSMakeSize(184, floor(MIN(MAX(NSMaxY(screen.frame) - NSMaxY(screen.visibleFrame), 24), 32)));
}

// The pointer's shape over the edges of the panel and over text: see "cursor_of".
// 0 leaves it to whoever is under it.
static uint64_t vlad_shape;

static NSCursor *vlad_shape_cursor(uint64_t kind) {
    if (kind == 1) return NSCursor.resizeLeftRightCursor;
    if (kind == 2) return NSCursor.resizeUpDownCursor;
    if (kind == 5) return NSCursor.IBeamCursor;
    if (@available(macOS 15.0, *)) {
        return [NSCursor frameResizeCursorFromPosition:
            kind == 3 ? NSCursorFrameResizePositionBottomLeft : NSCursorFrameResizePositionBottomRight
            inDirections:NSCursorFrameResizeDirectionsAll];
    }
    return NSCursor.crosshairCursor;
}

// Vlad is never the app in front, and macOS only lets that one change the
// pointer. There is no public way around it: should this private call go away,
// the pointer just stays as it is.
void vlad_allow_cursor(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        int (*connection)(void) = (int (*)(void))dlsym(RTLD_DEFAULT, "_CGSDefaultConnection");
        int (*set)(int, int, CFStringRef, CFTypeRef) =
            (int (*)(int, int, CFStringRef, CFTypeRef))dlsym(RTLD_DEFAULT, "CGSSetConnectionProperty");
        if (connection && set) set(connection(), connection(), CFSTR("SetsCursorInBackground"), kCFBooleanTrue);
    });
}

uint64_t vlad_cursor(uint64_t kind) {
    if (!kind && !vlad_shape) return 1;
    vlad_allow_cursor();
    vlad_shape = kind;
    [(kind ? vlad_shape_cursor(kind) : NSCursor.arrowCursor) set];
    return 1;
}

// Whether a point is where the closed island would rest on a screen it is not on.
static BOOL vlad_elsewhere(NSPoint p) {
    if (vlad_panes[6] < 0.5f || vlad_is_open()) return NO;
    NSRect mine = vlad_panel().frame;
    for (NSScreen *s in NSScreen.screens) {
        NSRect f = s.frame;
        // The top row counts as well: the pointer stops right at it.
        if (p.x < NSMinX(f) || p.x >= NSMaxX(f) || p.y < NSMinY(f) || p.y > NSMaxY(f)) continue;
        if (NSPointInRect(NSMakePoint(NSMidX(mine), NSMidY(mine)), f)) return NO;
        NSSize notch = vlad_notch_of(s);
        return fabs(p.x - NSMidX(f)) <= notch.width / 2 && p.y >= NSMaxY(f) - notch.height;
    }
    return NO;
}

// Tells Blood once each time the pointer comes: its still window may hear of no
// movement at all, under the notch or behind the menu bar. On a picture that
// hangs it has not come yet: it does once that goes.
static void vlad_greet(NSPoint p, BOOL inside) {
    static uint64_t was;
    uint64_t now = vlad_catch_over(p) ? 0 : inside ? 1 : vlad_elsewhere(p) ? 2 : 0;
    if (now && now != was) vlad_tell(VLAD_NEAR, now, 0);
    was = now;
}

// The window is larger than what it shows, so that it never has to resize
// while something moves. Its empty part must let clicks through.
static void vlad_aim(void) {
    // Whatever is behind sets its own pointer as it moves.
    if (vlad_shape) [vlad_shape_cursor(vlad_shape) set];
    NSPanel *panel = vlad_panel();
    // A drag keeps going to whoever got its first click.
    if (!panel || ([NSEvent pressedMouseButtons] & 1)) return;
    NSPoint p = [NSEvent mouseLocation];
    BOOL inside = vlad_over(p, 1);
    vlad_greet(p, inside);
    if (panel.ignoresMouseEvents == inside) panel.ignoresMouseEvents = !inside;
}

// Every native view sits below Blood's, in the order they are added.
static NSView *vlad_layer(NSView *view, NSView *root, NSView *above) {
    if (view.superview != root) {
        view.frame = root.bounds;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [root addSubview:view positioned:above ? NSWindowAbove : NSWindowBelow relativeTo:above];
    }
    return view;
}

static NSView *vlad_glasses, *vlad_back, *vlad_colour, *vlad_frost;
// On the chosen filter, while it is touched.
static NSView *vlad_tab_lens;

static void vlad_watch(void) {
    static id outside, within, pressed;
    if (outside) return;
    NSEventMask moves = NSEventMaskMouseMoved | NSEventMaskLeftMouseUp;
    outside = [NSEvent addGlobalMonitorForEventsMatchingMask:moves handler:^(NSEvent *e) {
        vlad_aim();
    }];
    within = [NSEvent addLocalMonitorForEventsMatchingMask:moves handler:^NSEvent *(NSEvent *e) {
        vlad_aim();
        return e;
    }];
    // This hears only of presses in other apps, the desktop and the menu bar. The
    // empty part of the window lets them through, so those count as well.
    NSEventMask presses = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown;
    pressed = [NSEvent addGlobalMonitorForEventsMatchingMask:presses handler:^(NSEvent *e) {
        if (vlad_is_open() && !vlad_over(e.locationInWindow, 1)) vlad_tell(VLAD_NEAR, 4, 0);
    }];
    // Should a move go unreported, it must not stay out of reach.
    NSTimer *again = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        vlad_aim();
    }];
    again.tolerance = 0.1;
    [NSRunLoop.mainRunLoop addTimer:again forMode:NSRunLoopCommonModes];
}

// Clear glass: the edge, the drop and the tab bar. They live in one container,
// so the system melts them together while they are closer than `spacing`.
// in: x, y, width, height, corner radius, opacity and whether it takes clicks,
// for each, from the top left; then the spacing, whether to use plain glass
// and where a pill is called from.
uint64_t vlad_glass(float *in, size_t cap) {
    if (!in || cap < GIVEN) return 0;
    NSView *root = vlad_panel().contentView;
    if (!root) return 0;
    if (vlad_staged()) {
        NSData *kept = [NSData dataWithBytes:in length:cap * sizeof *in];
        if (vlad_stage_keep(YES, in[2], in[1] + in[3], ^{ vlad_glass((float *)kept.bytes, cap); })) return 1;
    }
    // Most turns move what is inside and not the glass: then it is left alone.
    static float last[2];
    static CGFloat tall = -1;
    BOOL same = tall == root.bounds.size.height && !memcmp(vlad_panes, in, sizeof vlad_panes) && !memcmp(last, in + PANES * PANE, sizeof last);
    tall = root.bounds.size.height;
    memcpy(last, in + PANES * PANE, sizeof last);
    memcpy(vlad_panes, in, sizeof vlad_panes);
    memcpy(vlad_call, in + PANES * PANE + 2, sizeof vlad_call);
    vlad_watch();
    vlad_aim();
    if (@available(macOS 26.0, *)) {
        static NSGlassEffectContainerView *box;
        static NSGlassEffectView *glass[PANES];
        BOOL plain = in[PANES * PANE + 1] > 0.5f;
        static int was = -1;
        [CATransaction setDisableActions:YES];
        if (!box) {
            box = [[NSGlassEffectContainerView alloc] initWithFrame:root.bounds];
            box.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
            box.contentView = [[NSView alloc] initWithFrame:root.bounds];
            for (int i = 0; i < PANES; i++) {
                glass[i] = [[NSGlassEffectView alloc] initWithFrame:NSZeroRect];
                [box.contentView addSubview:glass[i]];
            }
        }
        vlad_glasses = vlad_layer(box, root, nil);
        // Blood keeps a glass of its own behind the whole window. It cannot be
        // seen, but it costs more than half of the GPU time.
        for (NSView *view in root.subviews) {
            if (view != vlad_tab_lens && [view isKindOfClass:NSGlassEffectView.class] && !view.hidden) view.hidden = YES;
        }
        if (was != plain) {
            was = plain;
            for (int i = 0; i < PANES; i++) {
                glass[i].style = plain ? NSGlassEffectViewStyleRegular : NSGlassEffectViewStyleClear;
                if (plain) continue;
                // The public clear style still frosts what is behind. This one
                // only bends it, but it is not documented: if a macOS update
                // drops it, the clear style above is what remains.
                @try {
                    [glass[i] setValue:@11 forKey:@"_variant"];
                } @catch (NSException *e) {
                    (void)e;
                }
            }
        }
        if (same) return 1;
        box.spacing = in[PANES * PANE];
        CGFloat height = root.bounds.size.height;
        for (int i = 0; i < PANES; i++) {
            float *g = in + i * PANE;
            glass[i].hidden = g[5] <= 0.01f || g[2] < 2 || g[3] < 2;
            if (glass[i].hidden) continue;
            glass[i].frame = NSMakeRect(g[0], height - g[1] - g[3], g[2], g[3]);
            glass[i].cornerRadius = g[4];
            glass[i].alphaValue = MIN(g[5], 1);
        }
        return 1;
    }
    return 0;
}

// The colour that falls over a body, clipped to its outline: 0 the edge, 1 the
// drop, and then those beside the launcher. It is drawn here because it must
// match the glass exactly.
// pts: x, y of each corner from the top left; empty hides it.
// f: top of the shape, end of the black, end of the colour, heat (0 is all
// black), how much colour is left at the end, and strength.
uint64_t vlad_fall(uint64_t which, const float *pts, size_t n, const float *f, size_t m) {
    static CAGradientLayer *fills[FALLS];
    static CAShapeLayer *shapes[FALLS];
    NSPanel *panel = vlad_panel();
    NSView *root = panel.contentView;
    if (!root || which >= FALLS || !f || m < 6) return 0;
    if (vlad_staged()) {
        NSData *line = [NSData dataWithBytes:pts length:pts ? n * sizeof *pts : 0], *look = [NSData dataWithBytes:f length:m * sizeof *f];
        if (vlad_stage_keep(NO, 0, 0, ^{ vlad_fall(which, line.bytes, line.length / sizeof(float), look.bytes, m); })) return 1;
    }
    [CATransaction setDisableActions:YES];
    if (!vlad_colour) {
        vlad_colour = [[NSView alloc] initWithFrame:root.bounds];
        vlad_colour.wantsLayer = YES;
        // The drop goes in from below: the edge covers it.
        for (int i = FALLS - 1; i >= 0; i--) {
            fills[i] = [CAGradientLayer layer];
            fills[i].startPoint = CGPointMake(0.5, 1);
            fills[i].endPoint = CGPointMake(0.5, 0);
            shapes[i] = [CAShapeLayer layer];
            fills[i].mask = shapes[i];
            [vlad_colour.layer addSublayer:fills[i]];
        }
    }
    vlad_layer(vlad_colour, root, vlad_back ?: vlad_glasses ?: root.subviews.firstObject);
    CAGradientLayer *fill = fills[which];
    CAShapeLayer *shape = shapes[which];
    BOOL none = !pts || n < 6 || f[5] <= 0.004f;
    if (fill.hidden != none) fill.hidden = none;
    if (none) return 1;
    // The path and its colours are made again only if something of them changed.
    static NSData *lines[FALLS];
    static float looks[FALLS][10];
    VladSkin worn = vlad_skin_now();
    float look[10] = {f[0], f[1], f[2], f[3], f[4], worn.red, worn.green, worn.blue, worn.tint, root.bounds.size.height + panel.backingScaleFactor / 16};
    fill.opacity = f[5];
    if (!memcmp(looks[which], look, sizeof look) && lines[which].length == n * sizeof *pts && !memcmp(lines[which].bytes, pts, n * sizeof *pts)) return 1;
    memcpy(looks[which], look, sizeof look);
    lines[which] = [NSData dataWithBytes:pts length:n * sizeof *pts];

    CGFloat height = root.bounds.size.height;
    fill.frame = shape.frame = root.bounds;
    fill.contentsScale = shape.contentsScale = panel.backingScaleFactor;
    CGMutablePathRef path = CGPathCreateMutable();
    for (size_t i = 0; i + 1 < n; i += 2) {
        if (i == 0) CGPathMoveToPoint(path, NULL, pts[0], height - pts[1]);
        else CGPathAddLineToPoint(path, NULL, pts[i], height - pts[i + 1]);
    }
    CGPathCloseSubpath(path);
    shape.path = path;
    CGPathRelease(path);

    enum { STOPS = 16 };
    VladSkin skin = worn;
    // 1 under a notch, and less as a body without one lets go of its black.
    CGFloat held = MIN(MAX((f[1] - f[0]) / 8, 0), 1);
    CGFloat span = MAX(f[2] - f[1], 1);
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:STOPS];
    NSMutableArray *places = [NSMutableArray arrayWithCapacity:STOPS];
    for (int i = 0; i < STOPS; i++) {
        CGFloat t = i / (CGFloat)(STOPS - 1);
        CGFloat warm = MIN(t / 0.7, 1), fade = MAX((t - 0.22) / 0.78, 0);
        warm = warm * warm * (3 - 2 * warm);
        fade = fade * fade * (3 - 2 * fade);
        // It starts black under a notch and dark red elsewhere, and glows as it thins.
        CGFloat red = pow(warm + (1 - held) * 0.3 * (1 - warm), 1 / 2.2) * f[3];
        CGFloat clear = 1 - fade + fade * f[4];
        // Less colour lets the glass through, but the black that passes for the
        // notch stays.
        CGFloat thin = 1 - f[3] * (1 - skin.tint) * (1 - held * (1 - warm));
        [colors addObject:(id)[NSColor colorWithSRGBRed:skin.red * red green:skin.green * red blue:skin.blue * red
                                                  alpha:(1 - f[3] + f[3] * clear) * thin].CGColor];
        [places addObject:@(MIN(MAX((f[1] + span * t) / height, 0), 1))];
    }
    fill.colors = colors;
    fill.locations = places;
    return 1;
}

// How much the backs that carry words are darkened. With "Increase contrast"
// enough for the faintest text to reach 4.5:1 over a mid grey.
static CGFloat vlad_dimmed(void) {
    CGFloat chosen = vlad_skin_now().dim;
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast ? MAX(0.8, chosen) : chosen;
}

// A square whose alpha grows from its border inwards; its middle stretches.
static NSImage *vlad_feather(CGFloat edge) {
    CGFloat side = 2 * edge + 2;
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect all) {
        CGContextRef to = NSGraphicsContext.currentContext.CGContext;
        for (int y = 0; y < side; y++) {
            for (int x = 0; x < side; x++) {
                CGFloat a = MIN(MIN(x, side - 1 - x) / edge, 1), b = MIN(MIN(y, side - 1 - y) / edge, 1);
                a = a * a * (3 - 2 * a) * b * b * (3 - 2 * b);
                CGContextSetRGBFillColor(to, 0, 0, 0, a);
                CGContextFillRect(to, CGRectMake(x, y, 1, 1));
            }
        }
        return YES;
    }];
}

// What makes the history readable: a frosted and dimmed area whose border melts
// into the clear glass. It sits under the colour. Blood's view gets a mask, so
// that the cards fade out instead of being cut.
// in: x, y, width, height and strength; top and bottom of the cards.
uint64_t vlad_shade(const float *in, size_t cap) {
    static NSVisualEffectView *frost;
    static CALayer *dim;
    static CAGradientLayer *mask;
    enum { EDGE = 26 };
    NSView *root = vlad_panel().contentView;
    if (!root || !in || cap < 7) return 0;
    if (vlad_staged()) {
        NSData *kept = [NSData dataWithBytes:in length:cap * sizeof *in];
        if (vlad_stage_keep(NO, 0, 0, ^{ vlad_shade(kept.bytes, cap); })) return 1;
    }
    [CATransaction setDisableActions:YES];
    if (!vlad_back) {
        vlad_back = [[NSView alloc] initWithFrame:root.bounds];
        vlad_back.wantsLayer = YES;
        NSImage *feather = vlad_feather(EDGE);
        feather.capInsets = NSEdgeInsetsMake(EDGE, EDGE, EDGE, EDGE);
        feather.resizingMode = NSImageResizingModeStretch;
        frost = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
        frost.material = NSVisualEffectMaterialHUDWindow;
        frost.blendingMode = NSVisualEffectBlendingModeBehindWindow;
        frost.state = NSVisualEffectStateActive;
        frost.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
        frost.maskImage = feather;
        [vlad_back addSubview:frost];
        dim = [CALayer layer];
        dim.contents = (__bridge id)[feather CGImageForProposedRect:NULL context:nil hints:nil];
        // Without this the system puts it below the frost.
        dim.zPosition = 0.5;
        CGFloat side = 2 * EDGE + 2;
        dim.contentsCenter = CGRectMake(EDGE / side, EDGE / side, 2 / side, 2 / side);
        [vlad_back.layer addSublayer:dim];
        mask = [CAGradientLayer layer];
        id on = (id)NSColor.whiteColor.CGColor, off = (id)NSColor.clearColor.CGColor;
        mask.colors = @[on, on, off, on, on, off, on, on];
        // Blood's layer counts from the top.
        mask.startPoint = CGPointMake(0.5, 0);
        mask.endPoint = CGPointMake(0.5, 1);
    }
    vlad_layer(vlad_back, root, vlad_glasses ?: root.subviews.firstObject);
    vlad_frost_bodies(root, vlad_glasses, vlad_panes);
    CGFloat height = root.bounds.size.height;
    BOOL off = in[4] <= 0.01f || in[2] < 2 * EDGE + 2 || in[3] < 2 * EDGE + 2;
    vlad_back.hidden = off;
    CALayer *blood = nil;
    for (NSView *view in root.subviews) {
        if ([view.layer isKindOfClass:NSClassFromString(@"CAMetalLayer")]) { blood = view.layer; break; }
    }
    if (off) {
        if (blood.mask) blood.mask = nil;
        return 1;
    }
    NSRect r = NSMakeRect(in[0], height - in[1] - in[3], in[2], in[3]);
    frost.frame = r;
    frost.alphaValue = in[4];
    dim.frame = r;
    dim.opacity = vlad_dimmed() * in[4];
    mask.frame = root.bounds;
    CGFloat top = in[5] / height, low = in[6] / height, soft = 14 / height, last = 26 / height;
    mask.locations = @[@0, @(top), @(top), @(top + soft), @(low - last), @(low), @(low), @1];
    if (blood && blood.mask != mask) blood.mask = mask;
    return 1;
}

// The same for the tab bar: a capsule whose alpha grows from its border inwards.
static NSImage *vlad_feather_bar(CGFloat tall, CGFloat edge) {
    CGFloat half = tall / 2;
    NSImage *image = [NSImage imageWithSize:NSMakeSize(tall + 2, tall) flipped:NO drawingHandler:^BOOL(NSRect all) {
        CGContextRef to = NSGraphicsContext.currentContext.CGContext;
        for (int y = 0; y < tall * 2; y++) {
            for (int x = 0; x < (tall + 2) * 2; x++) {
                CGFloat px = x / 2.0 + 0.25, py = y / 2.0 + 0.25;
                CGFloat across = px < half ? half - px : MAX(px - half - 2, 0);
                CGFloat a = MIN(MAX((half - hypot(across, py - half)) / edge, 0), 1);
                CGContextSetRGBFillColor(to, 0, 0, 0, a * a * (3 - 2 * a));
                CGContextFillRect(to, CGRectMake(x / 2.0, y / 2.0, 0.5, 0.5));
            }
        }
        return YES;
    }];
    image.capInsets = NSEdgeInsetsMake(0, half, 0, half);
    image.resizingMode = NSImageResizingModeStretch;
    return image;
}

// What keeps the controls readable over clear glass: the middle of the tab bar
// frosted and dimmed, with its edges left clear, and a frosted pad with a light fill behind each button and the chosen tab.
// in: x, y, width, height and strength of each pad, from the top left; then how
// much of the last one is glass: see "lens.blood".
uint64_t vlad_pads(const float *in, size_t cap) {
    static CALayer *dim;
    // One more for the whole bar: its words sit over whatever is behind.
    static NSVisualEffectView *frost[PADS + 1];
    static CALayer *fill[PADS];
    enum { BAR = 36 };
    NSView *root = vlad_panel().contentView;
    if (!root || !in || cap < PADS * PAD + 1) return 0;
    if (vlad_staged()) {
        NSData *kept = [NSData dataWithBytes:in length:cap * sizeof *in];
        if (vlad_stage_keep(NO, 0, 0, ^{ vlad_pads(kept.bytes, cap); })) return 1;
    }
    [CATransaction setDisableActions:YES];
    if (!vlad_frost) {
        vlad_frost = [[NSView alloc] initWithFrame:root.bounds];
        vlad_frost.wantsLayer = YES;
        for (int n = 0; n <= PADS; n++) {
            int i = n ? n - 1 : PADS;
            NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
            v.material = NSVisualEffectMaterialHUDWindow;
            v.blendingMode = NSVisualEffectBlendingModeBehindWindow;
            v.state = NSVisualEffectStateActive;
            v.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
            v.wantsLayer = YES;
            v.layer.masksToBounds = i < PADS;
            frost[i] = v;
            if (i == PADS) {
                [vlad_frost addSubview:v];
                NSImage *feather = vlad_feather_bar(BAR, 9);
                v.maskImage = feather;
                dim = [CALayer layer];
                dim.contentsScale = 2;
                dim.contents = [feather layerContentsForContentsScale:2];
                dim.contentsCenter = CGRectMake((BAR / 2.0 + 0.5) / (BAR + 2), 0, 1.0 / (BAR + 2), 1);
                dim.zPosition = 0.4;
                [vlad_frost.layer addSublayer:dim];
                continue;
            }
            fill[i] = [CALayer layer];
            fill[i].zPosition = 0.5;
            fill[i].backgroundColor = [NSColor colorWithWhite:1 alpha:0.2].CGColor;
            [vlad_frost addSubview:v];
            [vlad_frost.layer addSublayer:fill[i]];
        }
    }
    vlad_layer(vlad_frost, root, vlad_colour ?: root.subviews.firstObject);
    CGFloat height = root.bounds.size.height;
    float *bar = vlad_panes + 2 * PANE;
    // Tucked inside the body it is only glass.
    CGFloat out = bar[5] * MIN(MAX((bar[2] / MAX(bar[3], 1) - 2) / 3, 0), 1);
    dim.frame = CGRectMake(bar[0], height - bar[1] - bar[3], bar[2], bar[3]);
    frost[PADS].hidden = out <= 0.01;
    frost[PADS].frame = dim.frame;
    frost[PADS].alphaValue = out;
    dim.opacity = vlad_dimmed() * out;
    for (int i = 0; i < PADS; i++) {
        const float *p = in + i * PAD;
        BOOL off = p[4] <= 0.01f || p[2] < 2 || p[3] < 2;
        frost[i].hidden = off;
        fill[i].hidden = off;
        if (off) continue;
        NSRect r = NSMakeRect(p[0], height - p[1] - p[3], p[2], p[3]);
        CGFloat round = MIN(p[2], p[3]) / 2;
        frost[i].frame = r;
        frost[i].layer.cornerRadius = round;
        // As glass, the pad of the filter lets everything through.
        CGFloat kept = i == PADS - 1 ? 1 - MIN(in[PADS * PAD], 1) : 1;
        frost[i].alphaValue = 0.7 * p[4] * kept;
        fill[i].frame = r;
        fill[i].cornerRadius = round;
        // The edge of the knobs of the settings, and the fill almost gone.
        fill[i].opacity = p[4];
        if (i < PADS - 1) continue;
        fill[i].backgroundColor = [NSColor colorWithWhite:1 alpha:0.06 + 0.2 * kept].CGColor;
        fill[i].borderColor = [NSColor colorWithWhite:1 alpha:0.65 * (1 - kept)].CGColor;
        fill[i].borderWidth = kept < 1 ? 1 : 0;
    }
    // The lens bends the bar and what is behind, and not the words, which would
    // not be read. It is there only while it is touched or on its way: at rest
    // there is no glass over glass.
    const float *p = in + (PADS - 1) * PAD;
    CGFloat clear = in[PADS * PAD] * p[4];
    if (clear <= 0.02) {
        [vlad_tab_lens removeFromSuperview];
        return 1;
    }
    if (!vlad_tab_lens) vlad_tab_lens = vlad_lens_new();
    if (!vlad_tab_lens) return 1;
    if (vlad_tab_lens.superview != root) [root addSubview:vlad_tab_lens positioned:NSWindowAbove relativeTo:vlad_frost];
    vlad_tab_lens.frame = NSMakeRect(p[0], height - p[1] - p[3], p[2], p[3]);
    vlad_tab_lens.alphaValue = MIN(clear * 1.5, 1);
    if (@available(macOS 26.0, *)) ((NSGlassEffectView *)vlad_tab_lens).cornerRadius = p[3] / 2;
    return 1;
}

// Icons are drawn by the system, on whole pixels: small symbols keep their
// details that way, above all on screens that are not Retina. They live with
// the pads, below Blood's view, which still takes the clicks.
// in: symbol, center x, center y, point size and strength of each, from the top left.
uint64_t vlad_icons(const float *in, size_t cap) {
    enum { ICONS = 9, ICON = 5 };
    // In the order of the ICON_* constants of paint.blood.
    static NSString *const names[] = {
        @"doc.on.clipboard", @"magnifyingglass", @"gearshape.fill",
        @"pip.exit", @"arrow.up.to.line", @"power", @"chevron.left", @"doc.on.doc",
        @"camera.viewfinder", @"square.grid.2x2.fill", @"face.smiling", @"folder",
    };
    static CALayer *layers[ICONS];
    static float shown[ICONS][3];
    NSPanel *panel = vlad_panel();
    if (!panel || !vlad_frost || !in || cap < ICONS * ICON + 3) return 0;
    if (vlad_staged()) {
        NSData *kept = [NSData dataWithBytes:in length:cap * sizeof *in];
        if (vlad_stage_keep(NO, 0, 0, ^{ vlad_icons(kept.bytes, cap); })) return 1;
    }
    CGFloat scale = panel.backingScaleFactor, height = panel.contentView.bounds.size.height;
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < ICONS; i++) {
        const float *p = in + i * ICON;
        if (!layers[i]) {
            layers[i] = [CALayer layer];
            layers[i].zPosition = 1;
            [vlad_frost.layer addSublayer:layers[i]];
        }
        CALayer *layer = layers[i];
        size_t name = (size_t)p[0];
        layer.hidden = p[4] <= 0.004f || name >= sizeof names / sizeof *names;
        if (layer.hidden) continue;
        if (!layer.contents || shown[i][0] != p[0] || shown[i][1] != p[3] || shown[i][2] != scale) {
            NSImageSymbolConfiguration *look = [[NSImageSymbolConfiguration
                configurationWithPointSize:p[3] weight:NSFontWeightSemibold]
                configurationByApplyingConfiguration:[NSImageSymbolConfiguration
                    configurationWithPaletteColors:@[NSColor.whiteColor]]];
            NSImage *image = [[NSImage imageWithSystemSymbolName:names[name] accessibilityDescription:nil]
                imageWithSymbolConfiguration:look];
            if (!image) { layer.hidden = YES; continue; }
            NSSize size = image.size;
            size_t w = ceil(size.width * scale), h = ceil(size.height * scale);
            CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
            CGColorSpaceRelease(space);
            if (!to) { layer.hidden = YES; continue; }
            CGContextScaleCTM(to, scale, scale);
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:NO];
            [image drawInRect:NSMakeRect(0, 0, size.width, size.height)];
            [NSGraphicsContext restoreGraphicsState];
            CGImageRef drawn = CGBitmapContextCreateImage(to);
            layer.contents = (__bridge_transfer id)drawn;
            layer.contentsScale = scale;
            layer.bounds = CGRectMake(0, 0, w / scale, h / scale);
            CGContextRelease(to);
            shown[i][0] = p[0];
            shown[i][1] = p[3];
            shown[i][2] = scale;
        }
        // Those that change size as they move are drawn once, and stretched.
        CGFloat grown = i >= 2 && i < 5 ? in[ICONS * ICON + i - 2] : 1;
        layer.transform = grown == 1 ? CATransform3DIdentity : CATransform3DMakeScale(grown, grown, 1);
        CGSize size = layer.bounds.size;
        CGFloat x = round((p[1] - size.width / 2) * scale) / scale;
        CGFloat y = round((height - p[2] - size.height / 2) * scale) / scale;
        layer.position = CGPointMake(x + size.width / 2, y + size.height / 2);
        layer.opacity = p[4];
    }
    return 1;
}

// The little arc inside a bottom corner of the panel: see "mark_of".
// in: center x, center y from the top left, radius, corner (0 left, 1 right)
// and strength.
uint64_t vlad_mark(const float *in, size_t cap) {
    static CAShapeLayer *arc;
    static float shown = 0;
    NSPanel *panel = vlad_panel();
    if (!panel || !vlad_frost || !in || cap < 5) return 0;
    if (vlad_staged()) {
        NSData *kept = [NSData dataWithBytes:in length:cap * sizeof *in];
        if (vlad_stage_keep(NO, 0, 0, ^{ vlad_mark(kept.bytes, cap); })) return 1;
    }
    [CATransaction setDisableActions:YES];
    if (!arc) {
        arc = [CAShapeLayer layer];
        arc.fillColor = nil;
        arc.strokeColor = NSColor.whiteColor.CGColor;
        arc.lineWidth = 2.5;
        arc.lineCap = kCALineCapRound;
        arc.zPosition = 1;
        arc.opacity = 0;
        [vlad_frost.layer addSublayer:arc];
    }
    float strength = in[4];
    if (strength > 0) {
        CGFloat height = panel.contentView.bounds.size.height;
        CGFloat from = (in[3] > 0.5f ? 1.5 : 1.0) * M_PI;
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathAddArc(path, NULL, in[0], height - in[1], MAX(in[2], 1), from + 0.42, from + M_PI / 2 - 0.42, false);
        arc.path = path;
        CGPathRelease(path);
        arc.contentsScale = panel.backingScaleFactor;
    }
    if (strength != shown) {
        // It comes and goes softly without Vlad drawing any frame.
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @([(CAShapeLayer *)(arc.presentationLayer ?: arc) opacity]);
        fade.toValue = @(strength);
        fade.duration = 0.16;
        arc.opacity = strength;
        [arc addAnimation:fade forKey:@"fade"];
        shown = strength;
    }
    return 1;
}

// Pixels per point of the screen the panel is on.
uint64_t vlad_scale(void) { return (uint64_t)MAX(vlad_panel().backingScaleFactor, 1); }
