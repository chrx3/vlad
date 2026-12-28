// Moving and resizing the window in front, for the launcher: halves, quarters,
// thirds, the whole of the screen, the next display and back to how it was.
// Which frame each command gives is pure arithmetic; Accessibility only reads
// and sets it. All frames here count from the top left of the first screen, as
// Accessibility does, and AppKit from its bottom left. A success is seen; what
// could not be is told back: see VLAD_DEED.
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#include <signal.h>

#import "vlad.h"

// How long an app may take to answer before it is given up on.
static const float PATIENCE = 0.5f;
// The most windows whose old frame is remembered.
enum { PLACES_KEPT = 64 };

// ---- pure ----

// Between the two ways of counting, both ways: "tall" is the first screen's.
CGRect vlad_place_flip(CGRect r, CGFloat tall) {
    return CGRectMake(r.origin.x, tall - r.origin.y - r.size.height, r.size.width, r.size.height);
}

// The screen with most of the window; with none of it, the nearest one.
NSInteger vlad_place_screen(CGRect window, const CGRect *areas, NSInteger n) {
    NSInteger best = 0;
    CGFloat most = 0, near = CGFLOAT_MAX;
    for (NSInteger i = 0; i < n; i++) {
        CGRect both = CGRectIntersection(window, areas[i]);
        CGFloat has = CGRectIsNull(both) ? 0 : both.size.width * both.size.height;
        if (has > most) most = has, best = i;
    }
    if (most > 0) return best;
    for (NSInteger i = 0; i < n; i++) {
        CGFloat dx = CGRectGetMidX(window) - CGRectGetMidX(areas[i]), dy = CGRectGetMidY(window) - CGRectGetMidY(areas[i]);
        if (dx * dx + dy * dy < near) near = dx * dx + dy * dy, best = i;
    }
    return best;
}

// The one after "at", from left to right and then from the top, and round again.
NSInteger vlad_place_next(NSInteger at, const CGRect *areas, NSInteger n) {
    NSInteger after = -1, first = 0;
    #define BEFORE(a, b) (areas[a].origin.x < areas[b].origin.x || (areas[a].origin.x == areas[b].origin.x \
        && (areas[a].origin.y < areas[b].origin.y || (areas[a].origin.y == areas[b].origin.y && (a) < (b)))))
    for (NSInteger i = 0; i < n; i++) {
        if (BEFORE(i, first)) first = i;
        if (BEFORE(at, i) && (after < 0 || BEFORE(i, after))) after = i;
    }
    #undef BEFORE
    return after < 0 ? first : after;
}

// Moved, never resized, so that it is inside; one too large starts where the
// area does.
CGRect vlad_place_inside(CGRect r, CGRect area) {
    r.origin.x = MAX(area.origin.x, MIN(r.origin.x, CGRectGetMaxX(area) - r.size.width));
    r.origin.y = MAX(area.origin.y, MIN(r.origin.y, CGRectGetMaxY(area) - r.size.height));
    return r;
}

// A part of the area, in fractions of it. Its edges are rounded, not its size, so
// that two parts side by side meet.
static CGRect part(CGRect area, double left, double top, double right, double bottom) {
    CGFloat x = round(area.origin.x + area.size.width * left), y = round(area.origin.y + area.size.height * top);
    CGFloat to_x = round(area.origin.x + area.size.width * right), to_y = round(area.origin.y + area.size.height * bottom);
    return CGRectMake(x, y, to_x - x, to_y - y);
}

// Where a command of one screen puts a window, CGRectNull if it is not one.
CGRect vlad_place_frame(NSString *what, CGRect window, CGRect area) {
    static NSDictionary<NSString *, NSArray<NSNumber *> *> *parts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        double third = 1.0 / 3, two = 2.0 / 3;
        parts = @{
            @"window.left": @[@0, @0, @0.5, @1], @"window.right": @[@0.5, @0, @1, @1],
            @"window.top": @[@0, @0, @1, @0.5], @"window.bottom": @[@0, @0.5, @1, @1],
            @"window.topleft": @[@0, @0, @0.5, @0.5], @"window.topright": @[@0.5, @0, @1, @0.5],
            @"window.bottomleft": @[@0, @0.5, @0.5, @1], @"window.bottomright": @[@0.5, @0.5, @1, @1],
            @"window.third.left": @[@0, @0, @(third), @1], @"window.third.centre": @[@(third), @0, @(two), @1],
            @"window.third.right": @[@(two), @0, @1, @1],
            @"window.two.left": @[@0, @0, @(two), @1], @"window.two.right": @[@(third), @0, @1, @1],
            @"window.max": @[@0, @0, @1, @1], @"window.almost": @[@0.05, @0.05, @0.95, @0.95],
        };
    });
    NSArray<NSNumber *> *p = parts[what];
    if (p) return part(area, p[0].doubleValue, p[1].doubleValue, p[2].doubleValue, p[3].doubleValue);
    if (![what isEqualToString:@"window.centre"]) return CGRectNull;
    window.origin.x = round(CGRectGetMidX(area) - window.size.width / 2);
    window.origin.y = round(CGRectGetMidY(area) - window.size.height / 2);
    return vlad_place_inside(window, area);
}

// On another screen, at the same place and size relative to it.
CGRect vlad_place_moved(CGRect window, CGRect from, CGRect to) {
    double left = (window.origin.x - from.origin.x) / from.size.width, top = (window.origin.y - from.origin.y) / from.size.height;
    double wide = window.size.width / from.size.width, high = window.size.height / from.size.height;
    wide = MIN(wide, 1), high = MIN(high, 1);
    return vlad_place_inside(part(to, left, top, left + wide, top + high), to);
}

// ---- how windows were ----

// The frame each window had before it was first moved, in memory only. The
// oldest goes when there is no room.
@implementation VladPlaces {
    NSMutableArray *_windows;
    NSMutableArray<NSValue *> *_frames;
    NSUInteger _room;
}

- (instancetype)initWithRoom:(NSUInteger)room {
    if (!(self = [super init])) return nil;
    _windows = [NSMutableArray array];
    _frames = [NSMutableArray array];
    _room = room;
    return self;
}

- (NSUInteger)count { return _windows.count; }

// The first one counts: later moves do not change it.
- (void)keep:(CGRect)frame of:(id)window {
    if (!_room || [_windows containsObject:window]) return;
    if (_windows.count == _room) {
        [_windows removeObjectAtIndex:0];
        [_frames removeObjectAtIndex:0];
    }
    [_windows addObject:window];
    [_frames addObject:[NSValue valueWithRect:frame]];
}

- (BOOL)frame:(CGRect *)frame of:(id)window {
    NSUInteger at = [_windows indexOfObject:window];
    if (at == NSNotFound) return NO;
    *frame = _frames[at].rectValue;
    return YES;
}

- (void)forget:(id)window {
    NSUInteger at = [_windows indexOfObject:window];
    if (at == NSNotFound) return;
    [_windows removeObjectAtIndex:at];
    [_frames removeObjectAtIndex:at];
}

- (void)prune:(BOOL (^)(id window))gone {
    for (NSUInteger i = _windows.count; i > 0; i--) {
        if (gone(_windows[i - 1])) [self forget:_windows[i - 1]];
    }
}
@end

// ---- Accessibility ----

static id ax_value(AXUIElementRef of, CFStringRef name) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(of, name, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static BOOL ax_settable(AXUIElementRef of, CFStringRef name) {
    Boolean can = false;
    return AXUIElementIsAttributeSettable(of, name, &can) == kAXErrorSuccess && can;
}

static BOOL ax_frame(AXUIElementRef window, CGRect *frame) {
    id at = ax_value(window, kAXPositionAttribute), size = ax_value(window, kAXSizeAttribute);
    return at && size && AXValueGetValue((__bridge AXValueRef)at, kAXValueTypeCGPoint, &frame->origin)
        && AXValueGetValue((__bridge AXValueRef)size, kAXValueTypeCGSize, &frame->size);
}

static BOOL ax_set(AXUIElementRef window, CFStringRef name, AXValueType type, const void *what) {
    AXValueRef value = AXValueCreate(type, what);
    AXError error = AXUIElementSetAttributeValue(window, name, value);
    CFRelease(value);
    return error == kAXErrorSuccess;
}

// The focused window of an app, or its main one. A sheet or the desktop is none.
static id window_of(AXUIElementRef app) {
    for (NSString *which in @[(__bridge NSString *)kAXFocusedWindowAttribute, (__bridge NSString *)kAXMainWindowAttribute]) {
        id window = ax_value(app, (__bridge CFStringRef)which);
        if (!window) continue;
        AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)window, PATIENCE);
        if ([ax_value((__bridge AXUIElementRef)window, kAXRoleAttribute) isEqual:(__bridge NSString *)kAXWindowRole]
            && ![ax_value((__bridge AXUIElementRef)window, kAXMinimizedAttribute) boolValue]) return window;
    }
    return nil;
}

static BOOL gone(id window) {
    AXUIElementRef element = (__bridge AXUIElementRef)window;
    pid_t pid = 0;
    if (AXUIElementGetPid(element, &pid) != kAXErrorSuccess || kill(pid, 0) != 0) return YES;
    CFTypeRef role = NULL;
    AXError error = AXUIElementCopyAttributeValue(element, kAXRoleAttribute, &role);
    if (role) CFRelease(role);
    return error == kAXErrorInvalidUIElement;
}

// Does one command with a window of an app. 0 if it was done, or the news of why
// not. Never on the main thread: an app may be slow to answer.
uint64_t vlad_place_window(AXUIElementRef app, id window, NSString *what, const CGRect *areas, NSInteger n, VladPlaces *kept) {
    CGRect was = CGRectZero;
    if (!window || n < 1) return VLAD_DEED_NO_WINDOW;
    AXUIElementRef element = (__bridge AXUIElementRef)window;
    if (!ax_frame(element, &was)) return VLAD_DEED_NO_WINDOW;
    if ([ax_value(element, CFSTR("AXFullScreen")) boolValue] || !ax_settable(element, kAXPositionAttribute)) return VLAD_DEED_FIXED_WINDOW;

    CGRect area = areas[vlad_place_screen(was, areas, n)], to;
    BOOL restoring = [what isEqualToString:@"window.restore"], resizes = ![what isEqualToString:@"window.centre"];
    [kept prune:^BOOL(id one) { return gone(one); }];
    if (restoring) {
        if (![kept frame:&to of:window]) return VLAD_DEED_NOTHING_TO_RESTORE;
        // Its screen may be gone since.
        CGRect on = areas[vlad_place_screen(to, areas, n)];
        if (!CGRectIntersectsRect(to, on)) to = vlad_place_inside(to, on);
    } else if ([what isEqualToString:@"window.next"]) {
        if (n < 2) return VLAD_DEED_ONE_DISPLAY;
        area = areas[vlad_place_next(vlad_place_screen(was, areas, n), areas, n)];
        to = vlad_place_moved(was, areas[vlad_place_screen(was, areas, n)], area);
    } else {
        to = vlad_place_frame(what, was, area);
        if (CGRectIsNull(to)) return VLAD_DEED_FAILED;
    }

    // With this on, some apps animate the move or refuse it.
    BOOL enhanced = [ax_value(app, CFSTR("AXEnhancedUserInterface")) boolValue];
    if (enhanced) AXUIElementSetAttributeValue(app, CFSTR("AXEnhancedUserInterface"), kCFBooleanFalse);
    // Size, place and size again: one that is held in by the screen it is on
    // takes its whole size once it has moved.
    BOOL sized = resizes && ax_set(element, kAXSizeAttribute, kAXValueTypeCGSize, &to.size);
    BOOL placed = ax_set(element, kAXPositionAttribute, kAXValueTypeCGPoint, &to.origin);
    if (resizes) sized = ax_set(element, kAXSizeAttribute, kAXValueTypeCGSize, &to.size) || sized;
    // An app with a least size is moved back inside the screen.
    CGRect got;
    if (!restoring && ax_frame(element, &got)) {
        CGRect in = vlad_place_inside(got, area);
        if (!CGPointEqualToPoint(in.origin, got.origin)) ax_set(element, kAXPositionAttribute, kAXValueTypeCGPoint, &in.origin);
    }
    if (enhanced) AXUIElementSetAttributeValue(app, CFSTR("AXEnhancedUserInterface"), kCFBooleanTrue);

    if (!placed && !sized) return VLAD_DEED_FIXED_WINDOW;
    if (restoring) [kept forget:window];
    else [kept keep:was of:window];
    return 0;
}

// The same with the window in front of the app.
static uint64_t place_app(pid_t pid, NSString *what, const CGRect *areas, NSInteger n, VladPlaces *kept) {
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, PATIENCE);
    uint64_t why = vlad_place_window(app, window_of(app), what, areas, n, kept);
    CFRelease(app);
    return why;
}

// ---- the commands ----

static void told(uint64_t what) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000, 0); });
}

// The app of the user: the launcher does not take its place in front.
static NSRunningApplication *users_app(void) {
    NSRunningApplication *me = NSRunningApplication.currentApplication;
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front || [front isEqual:me]) front = NSWorkspace.sharedWorkspace.menuBarOwningApplication;
    return [front isEqual:me] ? nil : front;
}

static void move_front(NSString *what) {
    if (!vlad_reaches()) {
        told(VLAD_DEED_NO_REACH);
        vlad_ask_reach();
        return;
    }
    NSRunningApplication *front = users_app();
    if (!front) {
        told(VLAD_DEED_NO_WINDOW);
        return;
    }
    // The screens are read here, on the main thread.
    NSArray<NSScreen *> *screens = NSScreen.screens;
    CGFloat tall = screens.firstObject.frame.size.height;
    NSMutableData *areas = [NSMutableData dataWithLength:screens.count * sizeof(CGRect)];
    CGRect *each = areas.mutableBytes;
    for (NSUInteger i = 0; i < screens.count; i++) each[i] = vlad_place_flip(screens[i].visibleFrame, tall);
    static dispatch_queue_t queue;
    static VladPlaces *kept;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("vlad.place", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        kept = [[VladPlaces alloc] initWithRoom:PLACES_KEPT];
    });
    pid_t pid = front.processIdentifier;
    dispatch_async(queue, ^{
        uint64_t why = place_app(pid, what, areas.bytes, areas.length / sizeof(CGRect), kept);
        if (why) told(why);
    });
}

static BOOL (^instead)(NSString *);

// For tools/check_place.m, which must not move a window of the user's.
void vlad_place_pretend(BOOL (^with)(NSString *)) { instead = [with copy]; }

uint64_t vlad_place_run(NSString *what) {
    if (![what isEqualToString:@"window.next"] && ![what isEqualToString:@"window.restore"]
        && CGRectIsNull(vlad_place_frame(what, CGRectZero, CGRectZero))) return 0;
    if (instead) return instead(what);
    move_front(what);
    return 1;
}
