// Checks what a picture of the screen offers under the pointer (native/parts.m
// and native/pick.m): the parts told by the frames of an app and by what a window
// looks like, and choosing one with a click, the wheel and the arrows. The window
// is drawn here; no other app is asked and no picture is taken.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

#import "vlad.h"

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}
static NSValue *at(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { return [NSValue valueWithRect:NSMakeRect(x, y, w, h)]; }
static NSString *said(NSArray<NSValue *> *parts) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSValue *v in parts) [out addObject:NSStringFromRect(v.rectValue)];
    return [out componentsJoinedByString:@" "];
}
static BOOL holds(NSArray<NSValue *> *parts, NSRect r) {
    for (NSValue *v in parts) {
        NSRect o = v.rectValue;
        if (fabs(NSMinX(o) - NSMinX(r)) <= 1 && fabs(NSMinY(o) - NSMinY(r)) <= 1 && fabs(NSMaxX(o) - NSMaxX(r)) <= 1 && fabs(NSMaxY(o) - NSMaxY(r)) <= 1) return YES;
    }
    printf("     %s\n", said(parts).UTF8String);
    return NO;
}

// A window of 900 by 600 at twice its size: a bar on top, a sidebar with rows, two
// round cards with text and a faint line between the bar and the rest.
static CGImageRef drawn(BOOL dark) CF_RETURNS_RETAINED {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, 1800, 1200, 8, 0, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    CGContextTranslateCTM(c, 0, 1200);
    CGContextScaleCTM(c, 2, -2);
    CGFloat ground = dark ? 0.12 : 1, side = dark ? 0.16 : 0.95, card = dark ? 0.2 : 0.93, ink = dark ? 0.9 : 0.1;
    void (^fill)(CGFloat, NSRect, CGFloat) = ^(CGFloat grey, NSRect r, CGFloat round) {
        CGContextSetRGBFillColor(c, grey, grey, grey, 1);
        CGPathRef path = CGPathCreateWithRoundedRect(r, round, round, NULL);
        CGContextAddPath(c, path);
        CGContextFillPath(c);
        CGPathRelease(path);
    };
    fill(ground, NSMakeRect(0, 0, 900, 600), 0);
    fill(side, NSMakeRect(0, 50, 200, 550), 0);
    fill(dark ? 0.2 : 0.85, NSMakeRect(0, 49, 900, 1), 0);
    for (int i = 0; i < 6; i++) fill(ink, NSMakeRect(20, 80 + i * 40, 90 + i * 9, 10), 2);
    for (int k = 0; k < 2; k++) {
        CGFloat y = 90 + k * 240;
        fill(card, NSMakeRect(240, y, 620, 200), 14);
        // Lines of text, in two paragraphs.
        for (int i = 0; i < 6; i++) for (int w = 0; w < 9; w++) fill(ink, NSMakeRect(264 + w * 50, y + 24 + i * 20 + (i > 2 ? 26 : 0), 40, 9), 2);
    }
    CGImageRef out = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return out;
}

static void looks(void) {
    for (int dark = 0; dark < 2; dark++) {
        CGImageRef image = drawn(dark);
        CFTimeInterval began = CACurrentMediaTime();
        VladMap *map = [[VladMap alloc] initWithImage:image size:CGSizeMake(900, 600)];
        double took = CACurrentMediaTime() - began;
        CGImageRelease(image);
        check(map != nil && took < 1, dark ? "a dark window is looked at" : "a light window is looked at");
        check(holds([map partsAt:CGPointMake(500, 130)], NSMakeRect(240, 90, 620, 200)), "a card is a part, to its edge and no more");
        check(holds([map partsAt:CGPointMake(500, 400)], NSMakeRect(240, 330, 620, 200)), "and so is the other one");
        check(holds([map partsAt:CGPointMake(60, 85)], NSMakeRect(0, 50, 200, 550)), "a sidebar is, up to its line");
        check(holds([map partsAt:CGPointMake(700, 20)], NSMakeRect(0, 0, 900, 49)), "the bar on top is");
        // Inside a card, its first paragraph, with a little air.
        NSArray<NSValue *> *in = [map partsAt:CGPointMake(275, 118)];
        BOOL paragraph = NO, nested = YES;
        for (NSUInteger i = 0; i < in.count; i++) {
            NSRect r = in[i].rectValue;
            if (NSMinY(r) > 100 && NSMaxY(r) > 163 && NSMaxY(r) < 190 && NSWidth(r) > 430 && NSWidth(r) < 480) paragraph = YES;
            if (!NSPointInRect(NSMakePoint(275, 118), r) || !NSContainsRect(NSMakeRect(0, 0, 900, 600), r)) nested = NO;
        }
        if (!paragraph) printf("     %s\n", said(in).UTF8String);
        check(paragraph, "a paragraph in a card is");
        check(nested, "all of them hold the point and stay in the window");
        check([map partsAt:CGPointMake(-1, 5)].count == 0 && [map partsAt:CGPointMake(900, 600)].count == 0, "outside of it there is nothing");
    }
    check([[VladMap alloc] initWithImage:NULL size:CGSizeMake(10, 10)] == nil, "with no picture there is nothing to look at");
}

static void steady(void) {
    CGImageRef image = drawn(YES);
    VladMap *map = [[VladMap alloc] initWithImage:image size:CGSizeMake(900, 600)];
    CGImageRelease(image);
    // Down a paragraph, on its lines and between them.
    int told = 0;
    for (int y = 115; y < 162; y++) {
        NSArray<NSValue *> *in = [map partsAt:CGPointMake(275, y)];
        for (NSValue *v in in) if (NSMinY(v.rectValue) > 95 && NSMaxY(v.rectValue) < 190 && NSWidth(v.rectValue) > 430 && NSHeight(v.rectValue) > 44) { told++; break; }
    }
    if (told != 47) printf("     %d of 47\n", told);
    check(told == 47, "between two lines of a paragraph one is still in it");
    CGRect lit = CGRectMake(100, 100, 200, 60), page = CGRectMake(0, 0, 900, 600);
    check(vlad_parts_stays(lit, page, CGPointMake(150, 120)) && vlad_parts_stays(lit, page, CGPointMake(150, 165)), "what holds a section does not take its place while one is on it");
    check(!vlad_parts_stays(lit, page, CGPointMake(150, 200)) && !vlad_parts_stays(page, lit, CGPointMake(150, 120)) && !vlad_parts_stays(lit, CGRectMake(100, 170, 200, 60), CGPointMake(150, 165)),
        "but it does further out, and what is inside or beside does at once");
}

static void chains(void) {
    CGRect window = CGRectMake(100, 100, 1000, 800);
    CGPoint p = CGPointMake(300, 300);
    // A word, its line, a page longer than what shows, and what it scrolls in.
    NSArray *parts = vlad_parts_chain(@[at(290, 295, 40, 12), at(280, 290, 300, 60), at(280, -4000, 700, 9000), at(280, 150, 700, 700), at(100, 100, 1000, 800)], window, p);
    check([said(parts) isEqualToString:said(@[at(280, 290, 300, 60), at(280, 150, 700, 700), at(100, 100, 1000, 800)])], "a page is cut to what shows of it, and what is as large as the one before is left out");
    check(vlad_parts_first(parts) == 0, "the first one offered is a section");
    parts = vlad_parts_chain(@[at(290, 290, 40, 20), at(280, 150, 700, 700)], window, p);
    check(parts.count == 3 && vlad_parts_first(parts) == 1, "and not a word, which is still there");
    parts = vlad_parts_chain(@[at(0, 0, 50, 50), at(280, 290, 0, 0)], window, p);
    check(parts.count == 1 && NSEqualRects([parts[0] rectValue], window), "what is not at the point does not count, and the window always does");
    check(vlad_parts_first(@[]) == 0, "with none there is none");
}

// ---- choosing ----

static NSRect got;
static uint32_t got_window;
static int times;

static NSView *under(void) {
    for (NSWindow *w in NSApp.windows) if (vlad_is_aside(w) && w.visible && NSPointInRect(NSEvent.mouseLocation, w.frame)) return w.contentView;
    return nil;
}
static NSEvent *mouse(NSEventType type, NSView *in, CGFloat dx, CGFloat dy) {
    NSPoint p = [in.window convertPointFromScreen:NSEvent.mouseLocation];
    return [NSEvent mouseEventWithType:type location:NSMakePoint(p.x + dx, p.y + dy) modifierFlags:0 timestamp:0 windowNumber:in.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
}
static void press(NSView *in, unsigned short code) {
    [in keyDown:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:in.window.windowNumber context:nil characters:@" " charactersIgnoringModifiers:@" " isARepeat:NO keyCode:code]];
}
static void wheel(NSView *in, int lines) {
    CGEventRef e = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 1, lines);
    [in scrollWheel:[NSEvent eventWithCGEvent:e]];
    CFRelease(e);
}
static void click(NSView *in) {
    [in mouseDown:mouse(NSEventTypeLeftMouseDown, in, 0, 0)];
    [in mouseUp:mouse(NSEventTypeLeftMouseUp, in, 0, 0)];
}
static NSView *start(void) {
    got = NSZeroRect, got_window = 0, times = 0;
    vlad_pick(NO, ^(NSRect r, uint32_t window) { got = r, got_window = window, times++; });
    return under();
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }
// How wide the line of the frame is seen.
static CGFloat breadth(NSView *v) {
    for (CALayer *l in v.layer.sublayers) if ([l isKindOfClass:VladFrame.class] && !l.hidden) {
        for (CAShapeLayer *s in l.sublayers) if ([s isKindOfClass:CAShapeLayer.class] && s.lineWidth == 2 && s.strokeColor) return NSWidth(CGPathGetBoundingBox(s.path)) - 2;
    }
    return 0;
}

// One that is lit turns into the next one, and does not go back and forth.
static void turning(void) {
    __block CGFloat side = 200;
    vlad_pick_pretend(^NSArray<NSValue *> *(NSPoint p, uint32_t *window, NSRect *frame) {
        *window = 77;
        // Whole on its screen, wherever the pointer is.
        NSRect all = NSZeroRect;
        for (NSScreen *one in NSScreen.screens) if (NSPointInRect(p, one.frame)) all = NSInsetRect(one.frame, 301, 301);
        CGFloat x = round(MIN(MAX(p.x, NSMinX(all)), NSMaxX(all))), y = round(MIN(MAX(p.y, NSMinY(all)), NSMaxY(all)));
        NSMutableArray *parts = [NSMutableArray array];
        for (NSNumber *s in side < 400 ? @[@(side), @400, @600] : @[@400, @600])
            [parts addObject:at(x - s.doubleValue / 2, y - s.doubleValue / 2, s.doubleValue, s.doubleValue)];
        *frame = [parts.lastObject rectValue];
        return parts;
    });
    void (^move)(NSView *) = ^(NSView *v) { [v mouseMoved:mouse(NSEventTypeMouseMoved, v, 0, 0)]; };
    NSView *v = start();
    if (!v) { check(NO, "the crosshair is on the screen of the pointer"); return; }
    vlad_sheet_pretend(0, -1);
    CGFloat small = breadth(v);
    side = 100;
    move(v);
    BOOL jumped = fabs(breadth(v) - small) > 1, between = NO, back = NO;
    CGFloat last = small;
    for (int i = 0; i < 60; i++) {
        pump(0.01);
        CGFloat now = breadth(v);
        if (now < small - 2 && now > 102) between = YES;
        if (now > last + 0.01 || now < 99) back = YES;
        last = now;
    }
    check(!jumped && between && !back && fabs(last - 100) <= 1, "one that is lit turns into the next, with no jump and no bounce");
    side = 200;
    v = start();
    for (int i = 0; i < 6; i++) { side = side == 400 ? 200 : 400; move(v); pump(0.03); }
    check(fabs(breadth(v) - small) <= 1, "what holds it does not blink as one goes over it");
    vlad_sheet_pretend(1, -1);
    side = 100;
    NSPoint was = NSEvent.mouseLocation;
    move(v);
    if (fabs(breadth(v) - 100) > 1) printf("     %.1f wide, the pointer from %.0f,%.0f to %.0f,%.0f, on it %d\n", breadth(v), was.x, was.y, NSEvent.mouseLocation.x, NSEvent.mouseLocation.y, under() == v);
    check(fabs(breadth(v) - 100) <= 1, "with Reduce Motion it is simply there");
    vlad_sheet_pretend(-1, -1);
    vlad_pick_end();
    vlad_pick_pretend(nil);
}

static void choosing(void) {
    __block BOOL there = YES;
    // Around wherever the pointer is, as nobody moves it here.
    vlad_pick_pretend(^NSArray<NSValue *> *(NSPoint p, uint32_t *window, NSRect *frame) {
        if (!there) return @[];
        *window = 77;
        NSMutableArray *parts = [NSMutableArray array];
        for (NSNumber *side in @[@20, @200, @400, @600]) [parts addObject:at(p.x - side.doubleValue / 2, p.y - side.doubleValue / 2, side.doubleValue, side.doubleValue)];
        *frame = [parts.lastObject rectValue];
        return parts;
    });
    NSRect all = NSZeroRect;
    for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSEvent.mouseLocation, s.frame)) all = s.frame;
    BOOL (^near)(CGFloat) = ^BOOL(CGFloat side) {
        NSPoint p = NSEvent.mouseLocation;
        // One by the edge of a screen goes on in the next one.
        NSRect every = NSZeroRect;
        for (NSScreen *s in NSScreen.screens) every = NSUnionRect(every, s.frame);
        NSRect want = NSIntersectionRect(NSMakeRect(p.x - side / 2, p.y - side / 2, side, side), every);
        return fabs(NSWidth(want) - NSWidth(got)) <= 2 && fabs(NSHeight(want) - NSHeight(got)) <= 2;
    };
    NSView *v = start();
    if (!v) { check(NO, "the crosshair is on the screen of the pointer"); return; }
    click(v);
    check(times == 1 && !got_window && near(200), "a click takes the section under the pointer");
    v = start();
    wheel(v, 1);
    click(v);
    check(times == 1 && !got_window && near(400), "the wheel takes what holds it");
    v = start();
    press(v, 126), press(v, 126);
    click(v);
    check(times == 1 && got_window == 77, "the arrows too, up to the window, which is taken whole");
    v = start();
    press(v, 126), press(v, 126), press(v, 126), press(v, 126), press(v, 126);
    click(v);
    check(times == 1 && !got_window && NSEqualRects(got, all), "and past it, to the whole screen");
    v = start();
    press(v, 126), press(v, 126), press(v, 126), press(v, 125);
    click(v);
    check(times == 1 && got_window == 77, "from which one goes back to the window");
    v = start();
    wheel(v, -1);
    wheel(v, -1);
    [v mouseMoved:mouse(NSEventTypeMouseMoved, v, 0, 0)];
    click(v);
    check(times == 1 && near(20), "and down to the smallest, which stays as the pointer moves");
    v = start();
    [v mouseDown:mouse(NSEventTypeLeftMouseDown, v, 0, 0)];
    CGFloat dx = NSEvent.mouseLocation.x > NSMidX(all) ? -90 : 90, dy = NSEvent.mouseLocation.y > NSMidY(all) ? -60 : 60;
    [v mouseDragged:mouse(NSEventTypeLeftMouseDragged, v, dx, dy)];
    [v mouseUp:mouse(NSEventTypeLeftMouseUp, v, dx, dy)];
    check(times == 1 && !got_window && fabs(NSWidth(got) - 90) <= 1 && fabs(NSHeight(got) - 60) <= 1, "dragging takes the area dragged, as ever");
    check(!vlad_picked_long(), "and only what is seen of it");
    v = start();
    [v mouseDown:mouse(NSEventTypeLeftMouseDown, v, 0, 0)];
    NSPoint where = [v.window convertPointFromScreen:NSEvent.mouseLocation];
    [v mouseUp:[NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:where modifierFlags:NSEventModifierFlagShift timestamp:0 windowNumber:v.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]];
    check(times == 1 && vlad_picked_long(), "with Shift as one ends, what one scrolls");
    v = start();
    [v mouseDown:mouse(NSEventTypeLeftMouseDown, v, 0, 0)];
    NSPoint to = NSMakePoint(where.x + dx, where.y + dy);
    [v mouseDragged:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:to modifierFlags:NSEventModifierFlagShift timestamp:0 windowNumber:v.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]];
    [v mouseUp:mouse(NSEventTypeLeftMouseUp, v, dx, dy)];
    check(times == 1 && vlad_picked_long(), "or only in the middle of the drag");
    // From one screen into the next one, wherever it is.
    NSScreen *next = nil;
    for (NSScreen *s in NSScreen.screens) if (!NSEqualRects(s.frame, all) && !next) next = s;
    if (next) {
        NSRect o = next.frame;
        NSPoint p = NSEvent.mouseLocation, a = NSMakePoint(NSMidX(all), NSMidY(all)), b = NSMakePoint(NSMidX(o), NSMidY(o));
        v = start();
        [v mouseDown:mouse(NSEventTypeLeftMouseDown, v, a.x - p.x, a.y - p.y)];
        [v mouseDragged:mouse(NSEventTypeLeftMouseDragged, v, b.x - p.x, b.y - p.y)];
        int on = 0, sizes = 0;
        for (NSWindow *w in NSApp.windows) {
            if (!vlad_is_aside(w) || !w.visible) continue;
            for (CALayer *l in w.contentView.layer.sublayers) if ([l isKindOfClass:VladFrame.class] && !l.hidden) on++, sizes += !((VladFrame *)l).quiet;
        }
        check(on >= 2 && sizes == 1, "what is dragged to another screen is framed on both, and its size said once");
        [v mouseUp:mouse(NSEventTypeLeftMouseUp, v, b.x - p.x, b.y - p.y)];
        check(times == 1 && !got_window && fabs(NSWidth(got) - fabs(a.x - b.x)) <= 2 && fabs(NSHeight(got) - fabs(a.y - b.y)) <= 2, "and all of it is taken");
    } else {
        printf("     only one screen: dragging to another was not checked\n");
    }
    v = start();
    [v mouseDown:mouse(NSEventTypeLeftMouseDown, v, 0, 0)];
    [v mouseDragged:mouse(NSEventTypeLeftMouseDragged, v, dx, dy)];
    [v mouseDragged:mouse(NSEventTypeLeftMouseDragged, v, 1, 1)];
    [v mouseUp:mouse(NSEventTypeLeftMouseUp, v, 1, 1)];
    check(times == 0 && vlad_picking(), "one dragged and taken back takes nothing");
    there = NO;
    v = start();
    click(v);
    check(times == 1 && !got_window && NSEqualRects(got, all), "with no window under the pointer a click takes the screen");
    for (CALayer *l in v.layer.sublayers) if ([l isKindOfClass:VladFrame.class]) check(l.hidden, "whose line is not in the picture");
    v = start();
    press(v, 53);
    check(times == 1 && NSIsEmptyRect(got), "and Esc gives up");
    there = YES;
    v = start();
    [v.window resignKeyWindow];
    NSPanel *other = [[VladAside alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    ((VladAside *)other).keys = YES;
    [other makeKeyAndOrderFront:nil];
    BOOL lost = !v.window.isKeyWindow;
    [NSWorkspace.sharedWorkspace.notificationCenter postNotificationName:NSWorkspaceDidActivateApplicationNotification object:nil];
    check(lost && v.window.isKeyWindow && !times, "another app in front does not take Esc away");
    [other orderOut:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidChangeScreenParametersNotification object:NSApp];
    check(times == 1 && NSIsEmptyRect(got), "and with other screens it gives up, not to be left over them");
    vlad_pick_end();
    vlad_pick_pretend(nil);
    check(!vlad_picking(), "nothing is left on the screen");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSApp.activationPolicy = NSApplicationActivationPolicyAccessory;
        chains();
        looks();
        steady();
        turning();
        choosing();
        printf("%s\n", failed ? "parts: something failed" : "parts: all ok");
    }
    return failed ? 1 : 0;
}
