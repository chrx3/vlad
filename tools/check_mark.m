// Checks the image editor without ever putting it on screen: the marks, what
// undoing goes back to, that what comes out is what was seen, and that what was
// covered is not in it. With a private pasteboard and folder: see tools/check.sh.
#import "mark.h"
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/CARenderer.h>
#import <objc/runtime.h>
#include <sys/stat.h>

uint64_t vlad_home(uint8_t *out, size_t cap);
int32_t vlad_watch(void);
uint64_t vlad_next(uint64_t *info, size_t n, uint8_t *app, size_t cap);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_edit_look(uint64_t code);

// What the window of mark.m and the picture of catch.m answer to.
@interface NSObject (Checks)
- (id)result;
- (NSData *)made;
- (instancetype)initWithPNG:(NSData *)png size:(NSSize)size room:(NSRect)room picture:(BOOL)picture;
- (void)finish;
- (void)leave;
- (void)shut;
- (void)enlist;
- (void)filed:(id)r written:(BOOL)written failed:(BOOL)failed;
- (void)showOn:(NSScreen *)screen calm:(BOOL)calm stays:(double)stays;
- (void)stay:(double)dt;
- (void)edited;
- (void)gone;
@end

// What the hand does on the image that no event made here can say.
@interface VladCanvas (Checks)
- (NSPoint)viewedPoint:(NSPoint)p;
- (NSPoint)pixel:(NSPoint)v;
- (BOOL)pull:(NSPoint)v even:(BOOL)even;
- (void)glided:(id)link;
- (void)stopped:(NSUInteger)move;
@end

// Two fingers, or a wheel, over a place of the window.
@interface Push : NSEvent
@property NSPoint at;
@property NSEventModifierFlags held;
@property double dx, dy, pinch;
@end
@implementation Push
- (NSPoint)locationInWindow { return self.at; }
- (NSEventModifierFlags)modifierFlags { return self.held; }
- (CGFloat)scrollingDeltaX { return self.dx; }
- (CGFloat)scrollingDeltaY { return self.dy; }
- (CGFloat)magnification { return self.pinch; }
- (BOOL)hasPreciseScrollingDeltas { return YES; }
- (NSEventPhase)momentumPhase { return NSEventPhaseNone; }
@end

// A beat of the screen, when it is said.
@interface Beat : NSObject
@property CFTimeInterval timestamp, targetTimestamp;
@property BOOL over;
@end
@implementation Beat
- (void)invalidate { self.over = YES; }
@end

static int failures;

// Pixels per point of every window, whatever screen this Mac has now: what is
// compared here pixel by pixel is so at one.
static CGFloat dense = 1;
static CGFloat dense_now(id window, SEL what) { return dense; }

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

// ---- images ----

typedef void (^Paint)(CGContextRef to, size_t w, size_t h);

static CGImageRef image_of(size_t w, size_t h, size_t bits, CFStringRef colours, Paint paint) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(colours);
    CGBitmapInfo how = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | (bits > 8 ? (CGBitmapInfo)kCGBitmapByteOrder16Little : (CGBitmapInfo)kCGBitmapByteOrderDefault);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, bits, 0, space, how);
    CGColorSpaceRelease(space);
    if (paint) paint(to, w, h);
    CGImageRef image = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return image;
}

static NSData *png_of(CGImageRef image, NSDictionary *about) {
    NSMutableData *out = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, CFSTR("public.png"), 1, NULL);
    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef)about);
    CGImageDestinationFinalize(to);
    CFRelease(to);
    return out;
}

// A page with something everywhere: no two places of it are alike.
static Paint const PAGE = ^(CGContextRef to, size_t w, size_t h) {
    CGContextSetRGBFillColor(to, 0.96, 0.96, 0.95, 1);
    CGContextFillRect(to, CGRectMake(0, 0, w, h));
    for (size_t y = 0; y < h; y += 14) for (size_t x = 0; x < w; x += 23) {
        CGContextSetRGBFillColor(to, (x * 7 % 255) / 255.0, (y * 5 % 255) / 255.0, ((x + y) * 3 % 255) / 255.0, 1);
        CGContextFillRect(to, CGRectMake(x, y, 3 + x % 13, 5 + y % 6));
    }
};

static NSData *page(size_t w, size_t h) {
    CGImageRef image = image_of(w, h, 8, kCGColorSpaceSRGB, PAGE);
    NSData *png = png_of(image, nil);
    CGImageRelease(image);
    return png;
}

// Its pixels, in the usual colours, from the top.
static NSData *pixels(CGImageRef image) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    NSMutableData *out = [NSMutableData dataWithLength:w * h * 4];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(out.mutableBytes, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextSetInterpolationQuality(to, kCGInterpolationNone);
    CGContextDrawImage(to, CGRectMake(0, 0, w, h), image);
    CGContextRelease(to);
    return out;
}

static NSData *pixels_of(NSData *png) {
    CGImageRef image = vlad_image_read(png);
    NSData *out = image ? pixels(image) : nil;
    CGImageRelease(image);
    return out;
}

// The largest difference between two, and how many pixels go past "slack".
static NSUInteger apart(NSData *a, NSData *b, int slack, int *most) {
    if (a.length != b.length || !a.length) return NSNotFound;
    const uint8_t *p = a.bytes, *q = b.bytes;
    NSUInteger far = 0;
    int top = 0;
    for (NSUInteger i = 0; i < a.length; i += 4) {
        int worst = 0;
        for (int k = 0; k < 4; k++) worst = MAX(worst, abs(p[i + k] - q[i + k]));
        top = MAX(top, worst);
        far += worst > slack;
    }
    if (most) *most = top;
    return far;
}

static NSArray<NSString *> *chunks(NSData *png) {
    NSMutableArray *out = [NSMutableArray array];
    const uint8_t *p = png.bytes;
    for (NSUInteger at = 8; at + 8 <= png.length;) {
        uint32_t n = (uint32_t)p[at] << 24 | p[at + 1] << 16 | p[at + 2] << 8 | p[at + 3];
        [out addObject:[[NSString alloc] initWithBytes:p + at + 4 length:4 encoding:NSASCIIStringEncoding]];
        at += 12 + n;
    }
    return out;
}

// ---- the hand ----

static const NSSize ROOM = {1440, 900};

// At a pixel of the image, wherever that is in the window.
static NSEvent *pointer(NSEventType type, VladCanvas *canvas, NSPoint p, NSEventModifierFlags held, NSInteger clicks) {
    NSRect at = canvas.place, part = canvas.tool == VLAD_CROP ? (NSRect){NSZeroPoint, canvas.work.size} : canvas.work.crop;
    NSPoint q = NSMakePoint(at.origin.x + (p.x - part.origin.x) * at.size.width / part.size.width, at.origin.y + (p.y - part.origin.y) * at.size.height / part.size.height);
    // From near, that it is where the image is painted is seen in "nearing".
    if (canvas.canFar) q = [canvas.superview convertPoint:[canvas viewedPoint:p] fromView:canvas];
    return [NSEvent mouseEventWithType:type location:[canvas.superview convertPoint:q toView:nil] modifierFlags:held timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:clicks pressure:1];
}

static void drag(VladCanvas *canvas, NSPoint a, NSPoint b, NSEventModifierFlags held) {
    [canvas mouseDown:pointer(NSEventTypeLeftMouseDown, canvas, a, held, 1)];
    for (int i = 1; i <= 6; i++) [canvas mouseDragged:pointer(NSEventTypeLeftMouseDragged, canvas, NSMakePoint(a.x + (b.x - a.x) * i / 6, a.y + (b.y - a.y) * i / 6), held, 1)];
    [canvas mouseUp:pointer(NSEventTypeLeftMouseUp, canvas, b, held, 1)];
}

static void click(VladCanvas *canvas, NSPoint p, NSInteger clicks) {
    [canvas mouseDown:pointer(NSEventTypeLeftMouseDown, canvas, p, 0, clicks)];
    [canvas mouseUp:pointer(NSEventTypeLeftMouseUp, canvas, p, 0, clicks)];
}

static NSEvent *key(unsigned short code, NSEventModifierFlags held, NSString *chars) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held timestamp:0 windowNumber:0 context:nil characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:code];
}
// To whoever has the keyboard, as the system does.
static void press(NSWindow *window, unsigned short code, NSString *chars) { [window.firstResponder keyDown:key(code, 0, chars)]; }
static BOOL command(NSWindow *window, NSString *chars, NSEventModifierFlags more) { return [window performKeyEquivalent:key(0, NSEventModifierFlagCommand | more, chars)]; }

static void type(NSWindow *window, NSString *text) {
    NSTextView *field = (NSTextView *)window.firstResponder;
    if ([field isKindOfClass:NSTextView.class]) [field insertText:text replacementRange:NSMakeRange(NSNotFound, 0)];
}

static void walk(NSView *view, NSMutableArray<NSView *> *out) {
    [out addObject:view];
    for (NSView *sub in view.subviews) walk(sub, out);
}
static NSArray<NSView *> *all_of(NSWindow *window) {
    NSMutableArray<NSView *> *out = [NSMutableArray array];
    walk(window.contentView, out);
    return out;
}
static NSView *named(NSWindow *window, NSString *label) {
    for (NSView *view in all_of(window)) {
        if ([NSStringFromClass(view.class) hasPrefix:@"Vlad"] && !view.hiddenOrHasHiddenAncestor && [view.accessibilityLabel isEqualToString:label]) return view;
    }
    return nil;
}

static NSData *result_of(NSWindow *window) { return [[window result] made]; }

// One of each, all over the page.
static void draw_all(VladCanvas *canvas) {
    NSWindow *window = canvas.window;
    canvas.tool = VLAD_ARROW;
    drag(canvas, NSMakePoint(300, 260), NSMakePoint(120, 90), 0);
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(330, 40), NSMakePoint(520, 130), 0);
    canvas.tool = VLAD_PEN;
    drag(canvas, NSMakePoint(40, 300), NSMakePoint(200, 340), 0);
    canvas.tool = VLAD_GLOW;
    drag(canvas, NSMakePoint(330, 200), NSMakePoint(560, 200), 0);
    canvas.tool = VLAD_WORDS;
    click(canvas, NSMakePoint(340, 300), 1);
    type(window, @"Look");
    [canvas settle];
    canvas.tool = VLAD_STEP;
    click(canvas, NSMakePoint(60, 60), 1);
    click(canvas, NSMakePoint(60, 130), 1);
    canvas.tool = VLAD_COVER;
    drag(canvas, NSMakePoint(420, 250), NSMakePoint(540, 280), 0);
}

// ---- the marks ----

static void geometry(void) {
    NSPoint o = {100, 100};
    NSPoint p = vlad_straight(o, NSMakePoint(200, 108)), q = vlad_straight(o, NSMakePoint(180, 170));
    expect(p.y == 100 && p.x > 190 && fabs((q.x - 100) - (q.y - 100)) < 1e-9, "Shift keeps a line straight, or halfway");
    p = vlad_square(o, NSMakePoint(40, 130));
    expect(p.x == 40 && p.y == 160, "and a rectangle square, towards where it is dragged");
    NSRect r = NSMakeRect(10, 20, 100, 50);
    expect(NSEqualRects(vlad_rect_pulled(r, 0, NSMakePoint(0, 0), NO), NSMakeRect(0, 0, 110, 70)) && NSEqualRects(vlad_rect_pulled(r, 3, NSMakePoint(200, 999), NO), NSMakeRect(10, 20, 190, 50)), "a corner moves two sides, and a side only itself");
    expect(NSEqualRects(vlad_rect_pulled(r, 4, NSMakePoint(0, 0), NO), NSMakeRect(0, 0, 10, 20)), "pulled past the other corner it turns over");

    BOOL moved = YES, back = YES, held = YES;
    for (VladTool kind = VLAD_ARROW; kind < VLAD_CROP; kind++) {
        VladMark *m = [VladMark of:kind at:o colour:VLAD_RED thick:1 unit:1];
        if (kind == VLAD_WORDS) m = [m with:^(VladMark *m) { m.text = @"Words"; }];
        else if (kind == VLAD_PEN || kind == VLAD_GLOW) m = [[m going:NSMakePoint(160, 140)] going:NSMakePoint(220, 110)];
        else if (kind != VLAD_STEP) m = [m ending:NSMakePoint(220, 160)];
        NSRect was = m.box, now = [m moved:NSMakeSize(30, -20)].box;
        if (!NSEqualRects(now, NSOffsetRect(was, 30, -20))) moved = NO;
        if (![[[m moved:NSMakeSize(30, -20)] moved:NSMakeSize(-30, 20)] isEqual:m]) back = NO;
        NSPoint grips[8];
        NSUInteger n = [m handles:grips];
        // Pulled out by its last corner, it grows and the first one stays.
        NSUInteger far = kind == VLAD_ARROW ? 1 : n == 8 ? 4 : 2;
        NSRect grown = [m pulled:far to:NSMakePoint(grips[far].x + 60, grips[far].y + 60) even:NO].box;
        if (grown.size.width <= was.size.width) held = NO;
        if (kind != VLAD_STEP && (fabs(NSMinX(grown) - NSMinX(was)) > 1 || fabs(NSMinY(grown) - NSMinY(was)) > 1)) held = NO;
        if (![m hit:[m at:0] within:4] && kind != VLAD_WORDS) held = NO;
        if ([m hit:NSMakePoint(600, 600) within:4]) held = NO;
    }
    expect(moved && back, "every mark is moved whole, there and back");
    expect(held, "every mark is taken and resized by its handles");
    VladMark *box = [[VladMark of:VLAD_BOX at:NSMakePoint(0, 0) colour:0 thick:1 unit:1] ending:NSMakePoint(200, 200)];
    expect([box hit:NSMakePoint(0, 100) within:4] && ![box hit:NSMakePoint(100, 100) within:4], "a rectangle is taken by its line, not by what it frames");
    VladMark *cover = [[VladMark of:VLAD_COVER at:NSMakePoint(10.4, 10.6) colour:0 thick:1 unit:1] ending:NSMakePoint(20.2, 20.1)];
    expect(NSEqualRects(cover.box, NSMakeRect(10, 10, 11, 11)), "what is covered is whole pixels, outwards");
}

static void undoing(void) {
    VladWork *work = [[VladWork alloc] initWithSize:NSMakeSize(800, 600)];
    expect(work.bare && !work.canUndo && !work.unsaved, "it begins with nothing to undo or to save");
    VladMark *(^step)(double) = ^(double x) { return [VladMark of:VLAD_STEP at:NSMakePoint(x, 50) colour:0 thick:1 unit:1]; };
    VladMark *a = step(10), *b = step(20), *c = step(30);
    for (VladMark *m in @[a, b, c]) [work put:m joined:NO];
    expect(vlad_step_number(work.marks, c) == 3, "steps count by themselves");
    [work drop:b.ident];
    expect(vlad_step_number(work.marks, c) == 2 && work.marks.count == 2, "and again when one is taken away");
    [work put:[a moved:NSMakeSize(5, 0)] joined:NO];
    [work put:[a moved:NSMakeSize(6, 0)] joined:YES];
    expect(work.marks[0].ident == a.ident && work.marks.count == 2, "a mark that changes keeps its place among the others");
    [work cropTo:NSMakeRect(100, 100, 300, 200)];
    [work kept:work.now];
    expect(!work.unsaved, "what was saved is not asked about");
    CGImageRef small = image_of(400, 300, 8, kCGColorSpaceSRGB, PAGE);
    [work turnInto:[[VladPhoto alloc] initWithImage:small] marks:@[] crop:NSMakeRect(0, 0, 400, 300) part:100 joined:NO];
    CGImageRelease(small);
    expect(work.size.width == 400 && work.photo && work.unsaved && !work.bare, "something done to the whole image is one more step");
    [work undo];
    expect(work.size.width == 800 && !work.photo && work.marks.count == 2 && work.crop.size.width == 300 && !work.unsaved, "undone, the image, its marks and its crop are as before");
    [work undo];
    expect(NSEqualRects(work.crop, NSMakeRect(0, 0, 800, 600)), "the crop is undone too");
    [work undo];
    expect([work mark:a.ident].box.origin.x == a.box.origin.x, "a run of small moves is undone at once");
    [work undo];
    expect(work.marks.count == 3, "and so is a deletion");
    int steps = 0;
    while ([work undo]) steps++;
    expect(steps == 3 && work.bare, "all the way back to the image alone");
    while ([work redo]) steps++;
    expect(steps == 10 && work.size.width == 400, "and all of it done again");
    [work undo];
    [work put:step(40) joined:NO];
    expect(!work.canRedo, "a new mark leaves nothing to do again");
}

static void remembering(void) {
    BOOL same = YES;
    for (uint64_t code = 0; code < 1 << 14; code++) {
        VladLook look = vlad_look_from(code);
        if (vlad_look_code(look) != code && vlad_look_code(look) != vlad_look_code(VLAD_LOOK_ORIGINAL)) same = NO;
    }
    expect(same && vlad_look_code(VLAD_LOOK_ORIGINAL) == 5136 && vlad_look_code(vlad_look_from(UINT64_MAX)) == 5136, "the last colours and thickness go as one number, and a broken one is the original");
    expect(vlad_ink(0) == VLAD_RED, "red comes first");
}

// ---- what comes out ----

static void sizes(void) {
    NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    expect(canvas.place.size.width == 640 && canvas.place.size.height == 400, "one that fits is seen at a point for each pixel, and never larger");
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(100, 50), NSMakePoint(400, 250), 0);
    press(window, 36, @"\r");
    vlad_edit_wait(window);
    expect(canvas.tool != VLAD_CROP && canvas.work.crop.size.width == 300, "Return keeps the crop and goes back to the tool from before");
    NSData *png = result_of(window);
    NSSize size = vlad_image_size(png);
    expect(size.width == 300 && size.height == 200, "cropped, it comes out at the size of the crop");
    CGImageRef whole = image_of(640, 400, 8, kCGColorSpaceSRGB, PAGE), part = CGImageCreateWithImageInRect(whole, CGRectMake(100, 50, 300, 200));
    expect(apart(pixels(part), pixels_of(png), 0, NULL) == 0, "and is that part of the original, pixel by pixel");
    CGImageRelease(part);
    CGImageRelease(whole);
    [canvas undo];
    expect(canvas.work.bare && canvas.place.size.width == 640, "undone, all of it is seen again");

    // Turned by its orientation, as a photo of a phone, and taken on a Retina screen.
    CGImageRef sideways = image_of(300, 200, 8, kCGColorSpaceSRGB, PAGE);
    window = vlad_edit_unseen(png_of(sideways, @{(id)kCGImagePropertyOrientation: @6}), ROOM);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(20, 20), NSMakePoint(100, 200), 0);
    png = result_of(window);
    size = vlad_image_size(png);
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    CFRelease(from);
    expect(canvas.work.size.width == 200 && size.width == 200 && size.height == 300 && [about[(id)kCGImagePropertyOrientation] ?: @1 intValue] == 1, "one on its side is seen, and comes out, upright");
    window = vlad_edit_unseen(png_of(sideways, @{(id)kCGImagePropertyDPIWidth: @144, (id)kCGImagePropertyDPIHeight: @144}), ROOM);
    CGImageRelease(sideways);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(20, 20), NSMakePoint(100, 100), 0);
    expect(vlad_image_scale(result_of(window)) == 2, "one of a Retina screen is still pasted at its size");

    // One larger than the screen is seen whole, and comes out as large as it was.
    window = vlad_edit_unseen(page(3000, 1800), ROOM);
    canvas = vlad_edit_canvas(window);
    expect(canvas.place.size.width < 1440 && fabs(canvas.place.size.width / canvas.place.size.height - 3000 / 1800.0) < 0.01 && window.frame.size.height <= 900, "one that does not fit is seen whole");
    canvas.tool = VLAD_ARROW;
    drag(canvas, NSMakePoint(300, 300), NSMakePoint(2000, 1200), 0);
    size = vlad_image_size(result_of(window));
    NSPoint end = [canvas.work.marks[0] at:1];
    expect(size.width == 3000 && size.height == 1800, "and comes out as large as it was");
    expect(hypot(end.x - 2000, end.y - 1200) < 3, "with its marks where they were put");
}

static void same_as_seen(void) {
    NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    draw_all(canvas);
    [canvas letGo];
    vlad_edit_wait(window);
    CGImageRef seen = [canvas seen:1];
    int most = 0;
    NSUInteger far = apart(pixels(seen), pixels_of(result_of(window)), 2, &most);
    CGImageRelease(seen);
    printf("     %lu pixels apart, by %d at most\n", far, most);
    expect(canvas.work.marks.count == 8 && far == 0, "what comes out is what was seen");
    // And what the window itself paints, without its handles.
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:window.frame.size.width pixelsHigh:window.frame.size.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep = [rep bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
    [window.contentView cacheDisplayInRect:window.contentView.bounds toBitmapImageRep:rep];
    CGImageRef shown = CGImageCreateWithImageInRect(rep.CGImage, canvas.place);
    far = apart(pixels(shown), pixels_of(result_of(window)), 24, &most);
    CGImageRelease(shown);
    printf("     on the window, %lu pixels of %d apart, by %d at most\n", far, 640 * 400, most);
    expect(far < 640 * 400 / 500, "also as its window paints it");
    dense = 2;
    NSWindow *sharp = vlad_edit_unseen(page(640, 400), ROOM);
    draw_all(vlad_edit_canvas(sharp));
    [vlad_edit_canvas(sharp) letGo];
    vlad_edit_wait(sharp);
    NSData *one = pixels_of(result_of(window)), *two = pixels_of(result_of(sharp));
    dense = 1;
    expect(one.length && [one isEqualToData:two], "and the same comes out on a screen with twice the pixels");

    // Seen smaller, the marks are the same ones: over a plain page, as large.
    CGImageRef plain = image_of(2800, 1600, 8, kCGColorSpaceSRGB, ^(CGContextRef to, size_t w, size_t h) {
        CGContextSetRGBFillColor(to, 0.2, 0.3, 0.4, 1);
        CGContextFillRect(to, CGRectMake(0, 0, w, h));
    });
    window = vlad_edit_unseen(png_of(plain, nil), ROOM);
    CGImageRelease(plain);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_ARROW;
    drag(canvas, NSMakePoint(300, 300), NSMakePoint(1800, 900), 0);
    canvas.tool = VLAD_WORDS;
    click(canvas, NSMakePoint(400, 1200), 1);
    type(window, @"Seen from afar");
    [canvas settle];
    vlad_edit_wait(window);
    CGImageRef large = [canvas seen:2800 / canvas.place.size.width];
    BOOL level = CGImageGetWidth(large) == 2800 && labs((long)CGImageGetHeight(large) - 1600) <= 2;
    CGImageRef cut = CGImageCreateWithImageInRect(large, CGRectMake(0, 0, 2800, MIN(1600, CGImageGetHeight(large)))), out = vlad_image_read(result_of(window)), cut_out = CGImageCreateWithImageInRect(out, CGRectMake(0, 0, 2800, CGImageGetHeight(cut)));
    far = apart(pixels(cut), pixels(cut_out), 60, &most);
    printf("     seen smaller, %lu pixels of %d apart, by %d at most\n", far, 2800 * 1600, most);
    // A row of the edge of each mark, where one ratio rounds and the other does not.
    expect(level && far < 2800 * 1600 / 500, "and the same marks, in the same place, when it is seen smaller");
    CGImageRelease(large);
    CGImageRelease(cut);
    CGImageRelease(out);
    CGImageRelease(cut_out);

    // What has no mark over it is not touched, whatever its colours and its depth.
    struct { size_t bits; CFStringRef colours; } each[] = {{8, kCGColorSpaceSRGB}, {8, kCGColorSpaceDisplayP3}, {16, kCGColorSpaceDisplayP3}, {8, kCGColorSpaceAdobeRGB1998}};
    BOOL whole = YES, coloured = YES, deep = YES;
    for (int i = 0; i < 4; i++) {
        CGImageRef original = image_of(200, 120, each[i].bits, each[i].colours, PAGE);
        VladMark *m = [[VladMark of:VLAD_COVER at:NSMakePoint(10, 10) colour:VLAD_RED thick:1 unit:1] ending:NSMakePoint(40, 30)];
        CGImageRef from = vlad_image_read(png_of(original, nil)), marked = vlad_image_marked(from, @[m], NSMakeRect(0, 0, 200, 120));
        CGImageRef back = vlad_image_read(vlad_image_png(marked, 1));
        CGImageRef a = CGImageCreateWithImageInRect(from, CGRectMake(0, 40, 200, 80)), b = CGImageCreateWithImageInRect(back, CGRectMake(0, 40, 200, 80));
        if (apart(pixels(a), pixels(b), 0, NULL)) whole = NO;
        NSString *name = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(back))) ? @"" : nil;
        NSData *mine = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(from))), *theirs = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(back)));
        if (!name || ![mine isEqual:theirs]) coloured = NO;
        if (CGImageGetBitsPerComponent(back) != each[i].bits) deep = NO;
        CGImageRef all[] = {original, from, marked, back, a, b};
        for (int k = 0; k < 6; k++) CGImageRelease(all[k]);
    }
    expect(whole, "what has no mark over it stays as it was, bit by bit");
    expect(coloured, "with the colour profile of the original");
    expect(deep, "and its depth");
}

// ---- from near ----

static Push *push(VladCanvas *canvas, NSPoint p, double dx, double dy, double pinch, NSEventModifierFlags held) {
    Push *e = [Push new];
    e.at = [canvas convertPoint:[canvas viewedPoint:p] toView:nil];
    e.dx = dx, e.dy = dy, e.pinch = pinch, e.held = held;
    return e;
}

// What the screen would make of its layers, with no screen: a copy of the window
// is painted by other code, that makes images larger in its own way.
static NSData *screened(NSView *view) {
    id<MTLDevice> card = MTLCreateSystemDefaultDevice();
    if (!card) return nil;
    size_t w = view.bounds.size.width, h = view.bounds.size.height;
    MTLTextureDescriptor *as = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:NO];
    as.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    as.storageMode = MTLStorageModeShared;
    id<MTLTexture> on = [card newTextureWithDescriptor:as];
    id<MTLCommandQueue> queue = [card newCommandQueue];
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CARenderer *by = [CARenderer rendererWithMTLTexture:on options:@{kCARendererColorSpace: (__bridge id)colours, kCARendererMetalCommandQueue: queue}];
    CGColorSpaceRelease(colours);
    for (NSView *each in view.subviews) if (each.wantsUpdateLayer) [each updateLayer];
    CALayer *layer = view.layer, *was = layer.superlayer, *root = [CALayer layer];
    CGRect at = layer.frame;
    root.frame = CGRectMake(0, 0, w, h);
    root.geometryFlipped = YES;
    [root addSublayer:layer];
    layer.frame = root.bounds;
    by.layer = root;
    by.bounds = root.bounds;
    [CATransaction flush];
    [by beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
    [by addUpdateRect:by.bounds];
    [by render];
    [by endFrame];
    id<MTLCommandBuffer> last = [queue commandBuffer];
    [last commit];
    [last waitUntilCompleted];
    [was insertSublayer:layer atIndex:0];
    layer.frame = at;
    NSMutableData *out = [NSMutableData dataWithLength:w * h * 4];
    // From the bottom.
    for (size_t y = 0; y < h; y++) [on getBytes:(uint8_t *)out.mutableBytes + (h - 1 - y) * w * 4 bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, y, w, 1) mipmapLevel:0];
    return out;
}

// How many points of the image, as the screen shows it, are not of the colour of
// the pixel that the hand would find there.
static NSUInteger strays(NSWindow *window, NSData *png, NSUInteger *looked) {
    VladCanvas *canvas = vlad_edit_canvas(window);
    NSView *sheet = [canvas valueForKey:@"sheet"];
    NSData *seen = screened(sheet), *has = pixels_of(png);
    const uint8_t *p = seen.bytes, *q = has.bytes;
    size_t w = sheet.bounds.size.width, h = sheet.bounds.size.height, wide = canvas.work.size.width;
    NSUInteger far = 0, n = 0;
    for (size_t y = 1; seen && y < h; y += 5) for (size_t x = 1; x < w; x += 5) {
        NSPoint of = [canvas pixel:[canvas convertPoint:NSMakePoint(x + 0.5, y + 0.5) fromView:sheet]];
        // Not on the line between two of them.
        if (fabs(of.x - round(of.x)) < 0.08 || fabs(of.y - round(of.y)) < 0.08) continue;
        const uint8_t *a = p + (y * w + x) * 4, *b = q + ((size_t)of.y * wide + (size_t)of.x) * 4;
        n++;
        far += abs(a[2] - b[0]) > 6 || abs(a[1] - b[1]) > 6 || abs(a[0] - b[2]) > 6;
    }
    if (looked) *looked = n;
    if (!seen) printf("     no graphics card: not looked at\n");
    return far;
}

// It stops, and what it asked for arrives.
static void still(NSWindow *window) {
    VladCanvas *canvas = vlad_edit_canvas(window);
    [canvas stopped:[[canvas valueForKey:@"moves"] unsignedIntegerValue]];
    vlad_edit_wait(window);
}

static void nearing(void) {
    NSData *png = page(640, 400);
    NSWindow *window = vlad_edit_unseen(png, ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    vlad_edit_wait(window);
    NSRect frame = window.frame, home = canvas.place;
    expect(canvas.nearness == 1 && canvas.canNear && !canvas.canFar && [((VladButton *)named(window, @"Zoom, 100%")).title isEqual:@"100%"], "it opens with all of it in view, and says how large");
    CGImageRef first = [canvas seen:1];

    // The pixel under the fingers.
    NSPoint spot = NSMakePoint(200, 130);
    [canvas magnifyWithEvent:push(canvas, spot, 0, 0, 0.2, 0)];
    NSPoint was = [canvas convertPoint:[canvas viewedPoint:spot] toView:nil];
    double most = 0;
    for (int i = 0; i < 90; i++) {
        Push *e = push(canvas, spot, 0, 0, i < 60 ? 0.017 : -0.013, 0);
        e.at = was;
        [canvas magnifyWithEvent:e];
        NSPoint now = [canvas convertPoint:[canvas viewedPoint:spot] toView:nil];
        most = MAX(most, hypot(now.x - was.x, now.y - was.y));
    }
    printf("     what is under the fingers moves %.2f points at most\n", most);
    expect(most <= 0.75 && canvas.nearness > 1.5, "a pinch leaves what is under the fingers under them");
    double before = canvas.nearness;
    [canvas scrollWheel:push(canvas, spot, 0, 20, 0, NSEventModifierFlagCommand)];
    expect(canvas.nearness > before, "and so does ⌘ with a scroll");
    expect(NSEqualRects(window.frame, frame), "the window stays as it was");
    [canvas smartMagnifyWithEvent:push(canvas, spot, 0, 0, 0, 0)];
    BOOL back = canvas.nearness == 1 && !canvas.canFar && NSEqualRects(canvas.place, home);
    [canvas smartMagnifyWithEvent:push(canvas, spot, 0, 0, 0, 0)];
    expect(back && canvas.nearness == 2, "two taps of two fingers go back to all of it, and near again");
    [canvas seeWhole];

    // The keys, by stops, and no farther than the ends.
    command(window, @"=", 0);
    BOOL one = canvas.nearness == 1.5;
    command(window, @"+", NSEventModifierFlagShift);
    BOOL two = canvas.nearness == 2;
    command(window, @"-", 0);
    expect(one && two && canvas.nearness == 1.5, "⌘+ and ⌘− go from stop to stop");
    for (int i = 0; i < 20; i++) command(window, @"+", 0);
    expect(canvas.nearness == 8 && !canvas.canNear && !((VladButton *)named(window, @"Zoom In")).enabled, "up to eight times");
    command(window, @"0", 0);
    expect(canvas.nearness == 1 && !canvas.canFar && !((VladButton *)named(window, @"Zoom Out")).enabled, "⌘0 sees all of it, and there is nothing farther");

    // Where the image is painted is where the hand finds it.
    NSUInteger looked = 0, far = strays(window, png, &looked);
    // Without a graphics card there is nothing to look at.
    BOOL card = looked > 0, right = !far;
    for (int i = 0; i < 3; i++) {
        [canvas step:1], [canvas step:1];
        [canvas scrollWheel:push(canvas, spot, -91.3, -57.7, 0, 0)];
        still(window);
        far = strays(window, png, &looked);
        printf("     at %.0f%%, %lu of %lu places apart\n", canvas.nearness * 100, far, looked);
        if (far || (card && looked < 1000)) right = NO;
    }
    expect(right, "each pixel is painted where the hand finds it");

    // Up to the edges, and no more.
    [canvas scrollWheel:push(canvas, spot, 9000, 9000, 0, 0)];
    NSRect at = canvas.place;
    NSPoint corner = [canvas pixel:[canvas convertPoint:at.origin fromView:canvas.superview]];
    [canvas scrollWheel:push(canvas, spot, -9000, -9000, 0, 0)];
    NSPoint end = [canvas pixel:[canvas convertPoint:NSMakePoint(NSMaxX(at), NSMaxY(at)) fromView:canvas.superview]];
    expect(hypot(corner.x, corner.y) < 0.01 && hypot(end.x - 640, end.y - 400) < 0.01, "a scroll goes over it up to its edges, and no farther");

    // With the space bar the hand takes the image, and draws nothing.
    press(window, 49, @" ");
    NSPoint middle_ = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds), NSMidY(canvas.bounds))];
    drag(canvas, middle_, NSMakePoint(middle_.x + 10, middle_.y + 10), 0);
    NSPoint after = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds), NSMidY(canvas.bounds))];
    expect(!canvas.work.marks.count && after.x < middle_.x && after.y < middle_.y, "with the space bar held the image is moved by the hand");
    [canvas keyUp:[NSEvent keyEventWithType:NSEventTypeKeyUp location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@" " charactersIgnoringModifiers:@" " isARepeat:NO keyCode:49]];

    // What is drawn from near is where it was put, and the same when all is seen.
    [canvas seeWhole];
    canvas.tool = VLAD_BOX;
    [canvas step:1], [canvas step:1], [canvas step:1];
    NSPoint a = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds) - 90, NSMidY(canvas.bounds) - 60)], b = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds) + 90, NSMidY(canvas.bounds) + 60)];
    drag(canvas, a, b, 0);
    NSRect box = canvas.work.marks[0].box;
    expect(canvas.work.marks.count == 1 && fabs(NSMinX(box) - a.x) < 0.4 && fabs(NSMaxY(box) - b.y) < 0.4 && fabs(box.size.width - 60) < 0.8, "a mark drawn from near is where it was put");
    NSData *near = result_of(window);
    CGImageRef close = [canvas seen:1];
    [canvas seeWhole];
    still(window);
    CGImageRef whole = [canvas seen:1];
    expect([near isEqual:result_of(window)], "what comes out does not depend on how near it is");
    expect(CGImageGetWidth(close) == 640 && apart(pixels(close), pixels(whole), 0, NULL) == 0 && apart(pixels(first), pixels(whole), 0, NULL) > 0, "what flies up, and what is dragged out, is all of it");
    CGImageRelease(first);
    CGImageRelease(close);
    CGImageRelease(whole);

    // What is moved out of sight is followed.
    [canvas step:1], [canvas step:1], [canvas step:1], [canvas step:1];
    for (int i = 0; i < 25; i++) [window.firstResponder keyDown:key(124, NSEventModifierFlagShift, @"")];
    NSRect seen = [canvas convertRect:canvas.bounds toView:canvas.superview];
    NSPoint edge = [canvas.superview convertPoint:[canvas viewedPoint:NSMakePoint(NSMinX(canvas.chosen.box), NSMidY(canvas.chosen.box))] fromView:canvas];
    expect(canvas.chosen.box.origin.x > 500 && NSPointInRect(edge, seen), "moved with the arrows, it stays in view");
    [canvas letGo];
    canvas.tool = VLAD_ARROW;
    [canvas scrollWheel:push(canvas, spot, 9000, 9000, 0, 0)];
    [canvas mouseDown:pointer(NSEventTypeLeftMouseDown, canvas, NSMakePoint(20, 20), 0, 1)];
    NSPoint out = NSMakePoint(NSMaxX(canvas.bounds) + 30, NSMidY(canvas.bounds));
    [canvas mouseDragged:pointer(NSEventTypeLeftMouseDragged, canvas, NSMakePoint(60, 60), 0, 1)];
    [canvas mouseDragged:pointer(NSEventTypeLeftMouseDragged, canvas, [canvas pixel:out], 0, 1)];
    int turns = 0;
    while (turns < 1000 && [canvas pull:out even:NO]) turns++;
    [canvas mouseUp:pointer(NSEventTypeLeftMouseUp, canvas, [canvas pixel:out], 0, 1)];
    expect(turns > 3 && turns < 1000 && [canvas.chosen at:1].x > 600, "pulled past the edge, the rest of it comes");
    canvas.tool = VLAD_WORDS;
    [canvas scrollWheel:push(canvas, spot, 9000, 9000, 0, 0)];
    NSPoint line = [canvas pixel:NSMakePoint(NSMaxX(canvas.bounds) - 60, NSMidY(canvas.bounds))];
    click(canvas, line, 1);
    type(window, @"What is written is seen");
    NSPoint start = [canvas viewedPoint:line];
    [canvas settle];
    expect(start.x < NSMaxX(canvas.bounds) - 90, "what is written goes on in view");

    // The crop, from near, and back.
    [canvas seeWhole];
    canvas.tool = VLAD_CROP;
    [canvas step:1], [canvas step:1];
    a = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds) - 100, NSMidY(canvas.bounds) - 80)], b = [canvas pixel:NSMakePoint(NSMidX(canvas.bounds) + 100, NSMidY(canvas.bounds) + 80)];
    drag(canvas, a, b, 0);
    press(window, 36, @"\r");
    BOOL cut = canvas.work.crop.size.width >= 100 && canvas.work.crop.size.width <= 102 && !canvas.canFar && canvas.place.size.width == canvas.work.crop.size.width;
    [canvas undo];
    expect(cut && canvas.place.size.width == 640 && !canvas.canFar, "cropped from near, all of what is left is seen");

    // A large one is sharp once it stops, and a long one is read.
    png = page(3000, 1800);
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    vlad_edit_wait(window);
    [canvas seeReal];
    still(window);
    far = strays(window, png, &looked);
    printf("     a large one, %lu of %lu places apart\n", far, looked);
    expect(canvas.nearness == 1 && !far && (!card || looked > 1000), "one that does not fit is seen pixel by pixel from near");
    [canvas scrollWheel:push(canvas, NSMakePoint(1500, 900), -700, -500, 0, 0)];
    still(window);
    expect(!strays(window, png, &looked), "and so is where it is taken next");
    window = vlad_edit_unseen(page(500, 6000), ROOM);
    canvas = vlad_edit_canvas(window);
    double thin = canvas.place.size.width;
    [canvas seeReal];
    expect(thin < 80 && canvas.place.size.width == 500 && canvas.place.size.height > 600, "one long and narrow takes the room of the window");

    // On its way: it begins and ends slowly enough to be followed, and a press lands it.
    window = vlad_edit_unseen(page(640, 400), ROOM);
    canvas = vlad_edit_canvas(window);
    Beat *beat = [Beat new];
    for (int again = 0; again < 2; again++) {
        beat.over = NO;
        [canvas seeWhole];
        [canvas setValue:beat forKey:@"link"];
        [canvas setValue:@1 forKey:@"glideFrom"];
        [canvas setValue:@4 forKey:@"glideTo"];
        [canvas setValue:@0 forKey:@"glideSince"];
        [canvas setValue:[NSValue valueWithPoint:NSMakePoint(320, 200)] forKey:@"pinned"];
        [canvas setValue:[NSValue valueWithPoint:NSMakePoint(NSMidX(home), NSMidY(home))] forKey:@"anchor"];
        double last = 1;
        BOOL up = YES;
        for (int i = 0; i < (again ? 3 : 40) && !beat.over; i++) {
            beat.timestamp = 100 + i / 120.0, beat.targetTimestamp = 100 + (i + 1) / 120.0;
            [canvas glided:beat];
            if (canvas.nearness < last) up = NO;
            last = canvas.nearness;
        }
        if (again) {
            BOOL midway = !beat.over && last > 1 && last < 4;
            click(canvas, NSMakePoint(320, 200), 1);
            expect(midway && beat.over && canvas.nearness == 4, "a press lands it at once");
        } else expect(up && beat.over && canvas.nearness == 4, "it goes to a stop without turning back");
    }
}

// Two images that differ only where they are covered.
static void covering(void) {
    CGRect hidden = CGRectMake(83, 47, 141, 39);
    BOOL same = YES, differ = YES;
    struct { size_t bits; CFStringRef colours; } each[] = {{8, kCGColorSpaceSRGB}, {8, kCGColorSpaceDisplayP3}, {16, kCGColorSpaceDisplayP3}};
    for (int i = 0; i < 3; i++) {
        NSData *out[2], *bare[2];
        for (int secret = 0; secret < 2; secret++) {
            CGImageRef image = image_of(520, 300, each[i].bits, each[i].colours, ^(CGContextRef to, size_t w, size_t h) {
                PAGE(to, w, h);
                CGRect r = CGRectMake(hidden.origin.x, h - CGRectGetMaxY(hidden), hidden.size.width, hidden.size.height);
                CGContextClipToRect(to, r);
                // One of them clear in part, too.
                CGContextClearRect(to, r);
                CGContextSetRGBFillColor(to, secret, 1 - secret, 0.3, secret ? 0.4 : 1);
                CGContextFillRect(to, r);
                for (int x = 0; x < 40; x++) {
                    CGContextSetRGBFillColor(to, 0, 0, secret ? x / 40.0 : 1, 1);
                    CGContextFillRect(to, CGRectMake(r.origin.x + x * (3 + secret), r.origin.y + x % 7, 2, 20));
                }
            });
            // Each with something of its own written in it.
            NSData *png = png_of(image, @{(id)kCGImagePropertyPNGDictionary: @{(id)kCGImagePropertyPNGDescription: secret ? @"4539 1234" : @"nothing"}});
            CGImageRelease(image);
            NSWindow *window = vlad_edit_unseen(png, ROOM);
            VladCanvas *canvas = vlad_edit_canvas(window);
            bare[secret] = pixels_of(png);
            canvas.tool = VLAD_COVER;
            // Not on whole pixels, as a hand does it.
            drag(canvas, NSMakePoint(hidden.origin.x + 0.4, hidden.origin.y + 0.3), NSMakePoint(CGRectGetMaxX(hidden) - 0.4, CGRectGetMaxY(hidden) - 0.3), 0);
            // Something that lets through what it is over, over it.
            canvas.tool = VLAD_GLOW;
            drag(canvas, NSMakePoint(60, 66), NSMakePoint(260, 66), 0);
            canvas.tool = VLAD_ARROW;
            drag(canvas, NSMakePoint(300, 200), NSMakePoint(150, 60), 0);
            out[secret] = result_of(window);
        }
        if (![out[0] isEqual:out[1]] || !out[0].length) same = NO;
        if ([bare[0] isEqual:bare[1]]) differ = NO;
        if (i) continue;
        // Under it there is nothing but its colour.
        VladMark *m = [[VladMark of:VLAD_COVER at:hidden.origin colour:0x141416 thick:1 unit:1] ending:NSMakePoint(CGRectGetMaxX(hidden), CGRectGetMaxY(hidden))];
        CGImageRef image = image_of(520, 300, 8, kCGColorSpaceSRGB, PAGE), marked = vlad_image_marked(image, @[m], NSMakeRect(0, 0, 520, 300)), part = CGImageCreateWithImageInRect(marked, hidden);
        NSData *under = pixels(part);
        const uint8_t *p = under.bytes;
        BOOL solid = YES;
        for (NSUInteger k = 0; k < under.length; k += 4) if (p[k] != 0x14 || p[k + 1] != 0x14 || p[k + 2] != 0x16 || p[k + 3] != 255) solid = NO;
        expect(solid, "what is covered is one solid colour, up to its last pixel");
        CGImageRelease(image);
        CGImageRelease(marked);
        CGImageRelease(part);
        NSArray *has = chunks(out[1]);
        NSMutableSet *more = [NSMutableSet setWithArray:has];
        [more minusSet:[NSSet setWithArray:@[@"IHDR", @"sRGB", @"iCCP", @"gAMA", @"cHRM", @"cICP", @"sBIT", @"IDAT", @"IEND"]]];
        printf("     what the file has: %s\n", [[NSOrderedSet orderedSetWithArray:has].array componentsJoinedByString:@" "].UTF8String);
        expect(!more.count && [out[1] rangeOfData:[@"4539" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, out[1].length)].location == NSNotFound, "the result says nothing of the original but its colours");
    }
    expect(differ, "two images that differ only under the cover");
    expect(same, "come out as the same file, byte by byte");
}

// ---- what is done to the whole image ----

// A part of a result, by its place in it.
static NSData *part_of(NSData *png, NSRect r) {
    CGImageRef image = vlad_image_read(png), part = CGImageCreateWithImageInRect(image, r);
    NSData *out = part ? pixels(part) : nil;
    CGImageRelease(image);
    CGImageRelease(part);
    return out;
}
static NSSize size_of(NSWindow *window) { return vlad_image_size(result_of(window)); }

static void choose(NSWindow *window, NSString *control, NSInteger at) { [(VladChoices *)named(window, control) choose:at]; }

// Where it was, but for what the hand falls short of on a smaller image.
static BOOL beside(NSRect a, NSRect b) { return NSContainsRect(NSInsetRect(b, -1, -1), a) && NSContainsRect(NSInsetRect(a, -1, -1), b); }

static void improving(void) {
    NSData *png = page(640, 400);
    NSWindow *window = vlad_edit_unseen(png, ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    VladWork *work = canvas.work;
    draw_all(canvas);
    press(window, 34, @"i");
    vlad_edit_wait(window);
    expect(named(window, @"Remove Background") && named(window, @"Backdrop") && !named(window, @"Undo") && !named(window, @"Thickness"), "I opens the bar to improve the image, in the place of the one below");
    press(window, 53, @"\x1b");
    expect(!named(window, @"Backdrop") && named(window, @"Undo") && !named(window, @"Discard"), "and Esc closes only that bar");
    [(id)named(window, @"Improve Image") accessibilityPerformPress];
    BOOL open = named(window, @"Backdrop") != nil;
    canvas.tool = VLAD_ARROW;
    [window sendEvent:pointer(NSEventTypeLeftMouseDown, canvas, NSMakePoint(600, 390), 0, 1)];
    expect(open && !named(window, @"Backdrop"), "so does going back to drawing");
    [canvas settle];
    [canvas letGo];

    // A backdrop, over and over: none is put on another.
    NSData *before = result_of(window);
    VladMoment *was = work.now;
    press(window, 34, @"i");
    choose(window, @"Backdrop", 3);
    vlad_edit_wait(window);
    NSSize dressed = work.size;
    double margin = (dressed.width - 640) / 2;
    NSRect inside = NSMakeRect(20, 20, 600, 360), there = NSOffsetRect(inside, margin, margin);
    int most = 0;
    expect(margin > 20 && dressed.height == 400 + 2 * margin && work.marks.count == 8, "a backdrop goes around the image");
    NSUInteger far = apart(part_of(before, inside), part_of(result_of(window), there), 0, &most);
    if (far) printf("     %lu places apart, by %d at most\n", (unsigned long)far, most);
    expect(!far, "with the marks on what they were, and not a pixel changed");
    NSData *dusk = part_of(result_of(window), NSMakeRect(0, 0, 640, 20));
    for (NSInteger at = 1; at < VLAD_BACKS; at++) choose(window, @"Backdrop", at);
    vlad_edit_wait(window);
    expect(NSEqualSizes(work.size, dressed) && work.done.back == VLAD_BACK_SAND && ![part_of(result_of(window), NSMakeRect(0, 0, 640, 20)) isEqual:dusk], "another one takes its place, and only the last that was asked for comes");
    // Nothing of what was seen blinks: the image is there with its marks, without waiting.
    [canvas undo];
    BOOL back = work.now == was && NSEqualRects([[canvas valueForKey:@"made"] rectValue], NSMakeRect(0, 0, 640, 400)) && ((VladPhoto *)[canvas valueForKey:@"first"]).seen;
    expect(back, "all that was tried is undone at once, and the image is there without waiting");
    [canvas redo];
    expect(work.done.back == VLAD_BACK_SAND && NSEqualRects([[canvas valueForKey:@"made"] rectValue], (NSRect){NSZeroPoint, dressed}), "and done again");
    vlad_edit_wait(window);

    // Drawn on afterwards, and changed again.
    [window sendEvent:pointer(NSEventTypeLeftMouseDown, canvas, NSMakePoint(5, 5), 0, 1)];
    [canvas settle];
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(margin + 100, margin + 50), NSMakePoint(margin + 200, margin + 150), 0);
    NSUInteger box = canvas.chosen.ident;
    press(window, 34, @"i");
    choose(window, @"Backdrop", 4);
    // One more while it is made: it is not lost.
    canvas.tool = VLAD_STEP;
    click(canvas, NSMakePoint(margin + 300, margin + 200), 1);
    vlad_edit_wait(window);
    expect(NSEqualSizes(work.size, dressed) && work.done.back == VLAD_BACK_SEA && work.marks.count == 10 && beside([work mark:box].box, NSMakeRect(margin + 100, margin + 50, 100, 100)), "with something else drawn, what is behind still changes, and what is drawn meanwhile stays");
    choose(window, @"Backdrop", 0);
    vlad_edit_wait(window);
    expect(!work.photo && work.size.width == 640 && beside([work mark:box].box, NSMakeRect(100, 50, 100, 100)), "without one the image is the one it was, and each mark is in its place");
    while (work.canUndo) [canvas undo];
    vlad_edit_wait(window);
    expect(work.bare, "all the way back to the image alone");

    // Tried and left as it was: nothing to undo and nothing to do again.
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    work = canvas.work;
    press(window, 34, @"i");
    choose(window, @"Backdrop", 5);
    vlad_edit_wait(window);
    choose(window, @"Backdrop", 0);
    expect(work.bare && !work.canUndo && !work.canRedo && !work.unsaved, "one that is tried and taken away leaves nothing behind");

    // Its size.
    choose(window, @"Size", 2);
    expect(work.done.part == 50 && work.unsaved && canvas.place.size.width == 640, "smaller, it is seen as large as before");
    expect(NSEqualSizes(size_of(window), NSMakeSize(320, 200)), "and comes out with half of its pixels");
    choose(window, @"Backdrop", 2);
    vlad_edit_wait(window);
    NSSize half = size_of(window);
    expect(half.width == floor(work.size.width / 2 + 0.5) && work.size.width > 640, "the backdrop too");
    choose(window, @"Size", 0);
    vlad_edit_wait(window);
    [canvas undo];
    expect(work.bare, "and it all is one step");

    // Cropped before and after.
    press(window, 53, @"\x1b");
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(100, 50), NSMakePoint(500, 350), 0);
    NSRect crop = canvas.work.crop;
    press(window, 34, @"i");
    choose(window, @"Backdrop", 6);
    vlad_edit_wait(window);
    margin = (work.size.width - crop.size.width) / 2;
    expect(margin > 10 && apart(part_of(png, NSInsetRect(crop, 20, 20)), part_of(result_of(window), NSMakeRect(margin + 20, margin + 20, crop.size.width - 40, crop.size.height - 40)), 0, &most) == 0, "of a cropped image, what is left has the backdrop");
    choose(window, @"Backdrop", 3);
    vlad_edit_wait(window);
    press(window, 53, @"\x1b");
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(5, 5), NSMakePoint(work.size.width - 5, work.size.height - 5), 0);
    press(window, 34, @"i");
    choose(window, @"Backdrop", 4);
    vlad_edit_wait(window);
    expect(work.photo.from.back == VLAD_BACK_DUSK && work.done.back == VLAD_BACK_SEA, "one cropped with its backdrop is one more image");
    [canvas undo];
    [canvas undo];
    choose(window, @"Backdrop", 0);
    vlad_edit_wait(window);
    expect(!work.photo && NSEqualRects(work.crop, crop), "and the crop it had is there again without it");

    // Called off, and waited for.
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    press(window, 34, @"i");
    choose(window, @"Backdrop", 3);
    press(window, 53, @"\x1b");
    vlad_edit_wait(window);
    expect(canvas.work.bare && named(window, @"Backdrop"), "Esc calls off what is on its way");
    choose(window, @"Backdrop", 3);
    [window finish];
    vlad_edit_wait(window);
    expect(!canvas.work.bare && !canvas.work.unsaved && canvas.work.done.back == VLAD_BACK_DUSK, "done before it is there, it waits for it");

    // Cropped while it is on its way, and done before it is there.
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    press(window, 34, @"i");
    choose(window, @"Backdrop", 3);
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(100, 50), NSMakePoint(500, 350), 0);
    crop = canvas.work.crop;
    [window finish];
    vlad_edit_wait(window);
    expect(canvas.work.done.back == VLAD_BACK_DUSK && NSEqualRects(canvas.work.photo.taken, crop) && !canvas.work.unsaved, "cropped meanwhile, the backdrop goes around what is left");
    // Undone from the crop, and the crop given up.
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(100, 50), NSMakePoint(500, 350), 0);
    crop = canvas.work.crop;
    press(window, 34, @"i");
    choose(window, @"Backdrop", 3);
    vlad_edit_wait(window);
    press(window, 53, @"\x1b");
    canvas.tool = VLAD_CROP;
    [canvas undo];
    press(window, 53, @"\x1b");
    expect(!canvas.work.photo && NSEqualRects(canvas.work.crop, crop) && canvas.work.canRedo, "undone while it is cropped, giving that up leaves the crop it had");

    // Without its background.
    CGImageRef fox = image_of(700, 700, 8, kCGColorSpaceDisplayP3, ^(CGContextRef to, size_t w, size_t h) {
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:NO];
        [[[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:0.35 green:0.55 blue:0.35 alpha:1] endingColor:[NSColor colorWithSRGBRed:0.65 green:0.8 blue:0.95 alpha:1]] drawInRect:NSMakeRect(0, 0, w, h) angle:90];
        [@"🦊" drawAtPoint:NSMakePoint(w * 0.2, h * 0.15) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:w * 0.5]}];
        [NSGraphicsContext restoreGraphicsState];
    });
    window = vlad_edit_unseen(png_of(fox, nil), ROOM);
    CGImageRelease(fox);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(200, 200), NSMakePoint(500, 500), 0);
    box = canvas.chosen.ident;
    press(window, 34, @"i");
    [(id)named(window, @"Remove Background") accessibilityPerformPress];
    vlad_edit_wait(window);
    NSData *cut = pixels_of(result_of(window));
    const uint8_t *p = cut.bytes;
    expect(canvas.work.done.cut && canvas.work.size.width == 700 && cut.length == 700 * 700 * 4 && p[3] == 0 && p[(350 * 700 + 350) * 4 + 3] == 255, "without its background there is nothing around the subject");
    CFTimeInterval began = CACurrentMediaTime();
    choose(window, @"Backdrop", 3);
    vlad_edit_wait(window);
    printf("     a backdrop for it in %.0f ms\n", (CACurrentMediaTime() - began) * 1000);
    p = pixels_of(result_of(window)).bytes;
    expect(canvas.work.done.cut && canvas.work.done.back == VLAD_BACK_DUSK && canvas.work.marks.count == 1, "and another can go in its place");
    [(id)named(window, @"Remove Background") accessibilityPerformPress];
    vlad_edit_wait(window);
    expect(!canvas.work.done.cut && canvas.work.done.back == VLAD_BACK_DUSK, "it comes back, with the backdrop still around");
    [canvas undo];
    vlad_edit_wait(window);
    expect(!canvas.work.photo && NSEqualRects([canvas.work mark:box].box, NSMakeRect(200, 200, 300, 300)), "and all of it is one step to undo");
    CGImageRef flat = image_of(400, 300, 8, kCGColorSpaceSRGB, ^(CGContextRef to, size_t w, size_t h) {
        CGContextSetRGBFillColor(to, 0.5, 0.6, 0.7, 1);
        CGContextFillRect(to, CGRectMake(0, 0, w, h));
    });
    window = vlad_edit_unseen(png_of(flat, nil), ROOM);
    CGImageRelease(flat);
    press(window, 34, @"i");
    [(id)named(window, @"Remove Background") accessibilityPerformPress];
    vlad_edit_wait(window);
    BOOL told = named(window, @"OK") != nil;
    press(window, 53, @"\x1b");
    expect(told && vlad_edit_canvas(window).work.bare && named(window, @"Remove Background") && ![(VladButton *)named(window, @"Remove Background") marked], "with no subject it says so, and stays as it was");
}

// What is covered is not told by what is done to the whole image either.
static void covering_whole(void) {
    NSData *out[2];
    for (int secret = 0; secret < 2; secret++) {
        CGImageRef image = image_of(520, 300, 8, kCGColorSpaceDisplayP3, ^(CGContextRef to, size_t w, size_t h) {
            CGContextSetRGBFillColor(to, 0.9, 0.9, 0.88, 1);
            CGContextFillRect(to, CGRectMake(0, 0, w, h));
            CGContextSetRGBFillColor(to, secret, 0.2, 1 - secret, 1);
            CGContextFillRect(to, CGRectMake(100, h - 220, 300, 140));
        });
        NSWindow *window = vlad_edit_unseen(png_of(image, nil), ROOM);
        CGImageRelease(image);
        VladCanvas *canvas = vlad_edit_canvas(window);
        canvas.tool = VLAD_COVER;
        drag(canvas, NSMakePoint(100, 80), NSMakePoint(400, 220), 0);
        press(window, 34, @"i");
        // The backdrop takes its colours from the image, and smaller each pixel is of several.
        choose(window, @"Backdrop", 1);
        choose(window, @"Size", 2);
        vlad_edit_wait(window);
        out[secret] = result_of(window);
        if (canvas.work.done.back != VLAD_BACK_OWN || canvas.work.done.part != 50) out[secret] = nil;
    }
    expect(out[0].length && [out[0] isEqual:out[1]], "nor by the colours of a backdrop, nor beside it when it is made smaller");
}

// ---- the window ----

static void keys(void) {
    NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    expect(canvas.tool == VLAD_ARROW, "it opens with the arrow");
    BOOL each = YES;
    for (VladTool t = VLAD_TOOLS; t-- > 0;) {
        press(window, 0, vlad_tool_key(t).lowercaseString);
        if (canvas.tool != t) each = NO;
    }
    expect(each, "a letter for each tool");
    [window.firstResponder keyDown:key(0, NSEventModifierFlagOption, @"r")];
    expect(canvas.tool == VLAD_ARROW, "and none of them with Option held");

    press(window, 0, @"t");
    click(canvas, NSMakePoint(100, 100), 1);
    expect(canvas.typing, "a click with the text begins to write");
    for (NSString *letter in @[@"a", @"r", @"c", @"x"]) [window.firstResponder keyDown:key(0, 0, letter)];
    type(window, @"arcx");
    expect(canvas.typing && canvas.tool == VLAD_WORDS, "what is written chooses no tool");
    expect(command(window, @"z", 0) && canvas.typing && !canvas.work.marks.count, "undoing while writing is of the letters");
    type(window, @" ñ");
    [canvas settle];
    expect(canvas.work.marks.count == 1 && canvas.work.marks[0].text.length && !canvas.typing, "and stays as a mark");
    NSString *was = canvas.work.marks[0].text;
    NSRect box = canvas.work.marks[0].box;
    click(canvas, NSMakePoint(NSMidX(box), NSMidY(box)), 2);
    expect(canvas.typing, "a double click writes on it again");
    type(window, @"other");
    [canvas settle];
    expect(canvas.work.marks.count == 1 && [canvas.work.marks[0].text isEqual:@"other"], "in place of what it said");
    command(window, @"z", 0);
    expect([canvas.work.marks[0].text isEqual:was], "which is undone as one step");
    command(window, @"z", NSEventModifierFlagShift);
    expect([canvas.work.marks[0].text isEqual:@"other"], "and done again");
    click(canvas, NSMakePoint(400, 300), 1);
    [canvas settle];
    expect(canvas.work.marks.count == 1, "a text with nothing in it leaves nothing");

    // Choosing, moving, another colour and taking it away.
    canvas.tool = VLAD_BOX;
    drag(canvas, NSMakePoint(300, 200), NSMakePoint(400, 260), NSEventModifierFlagShift);
    box = canvas.chosen.box;
    expect(canvas.chosen.kind == VLAD_BOX && box.size.width == box.size.height, "what was just drawn is chosen, square with Shift");
    press(window, 124, @"");
    press(window, 124, @"");
    expect(canvas.chosen.box.origin.x == box.origin.x + 2, "the arrows move it");
    command(window, @"z", 0);
    expect(canvas.work.marks.lastObject.box.origin.x == box.origin.x, "and a run of them is undone at once");
    drag(canvas, NSMakePoint(NSMinX(box), NSMidY(box)), NSMakePoint(NSMinX(box) + 50, NSMidY(box) + 40), 0);
    BOOL pulled = canvas.chosen.box.origin.x > box.origin.x;
    [canvas letGo];
    box = canvas.work.marks.lastObject.box;
    drag(canvas, NSMakePoint(NSMinX(box) + 20, NSMinY(box)), NSMakePoint(NSMinX(box) + 50, NSMinY(box) + 40), 0);
    expect(pulled && canvas.chosen.box.origin.x == box.origin.x + 30 && canvas.chosen.box.origin.y == box.origin.y + 40, "it is pulled by its handles and dragged by its line");
    NSView *blue = named(window, @"Blue");
    [blue accessibilityPerformPress];
    expect(canvas.chosen.colour == vlad_ink(3), "a colour goes to what is chosen");
    uint64_t news[3];
    BOOL told = NO;
    while (vlad_heard(news, 3)) if (news[0] == VLAD_EDIT && vlad_look_from(news[2]).line == 3) told = YES;
    expect(told, "and is told, to be remembered");
    NSWindow *next = vlad_edit_unseen(page(100, 100), ROOM);
    expect(vlad_edit_canvas(next).look.line == 3, "and the next image begins with it");
    vlad_edit_look(vlad_look_code(VLAD_LOOK_ORIGINAL));
    press(window, 51, @"\x7f");
    expect(canvas.work.marks.count == 1 && !canvas.chosen, "Backspace takes it away");
    canvas.tool = VLAD_PEN;
    drag(canvas, NSMakePoint(110, 110), NSMakePoint(200, 105), 0);
    expect(canvas.work.marks.count == 2, "the pen writes over other marks");
    NSUInteger count = canvas.work.marks.count;
    canvas.tool = VLAD_ARROW;
    click(canvas, NSMakePoint(500, 350), 1);
    expect(canvas.work.marks.count == count, "a click on nothing leaves nothing");
}

static void escaping(void) {
    NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    __block int closed = 0;
    [window setValue:^{ closed++; } forKey:@"over"];
    drag(canvas, NSMakePoint(100, 100), NSMakePoint(300, 200), 0);
    press(window, 53, @"\x1b");
    expect(!canvas.chosen && !named(window, @"Discard"), "Esc lets go of what is chosen first");
    press(window, 53, @"\x1b");
    expect(named(window, @"Discard") && named(window, @"Keep Editing") && !closed, "then it asks, in the window itself");
    press(window, 53, @"\x1b");
    expect(!closed, "a key pressed twice in a hurry does not throw it all away");
    [(id)named(window, @"Keep Editing") accessibilityPerformPress];
    expect(!named(window, @"Discard") && canvas.work.marks.count == 1 && window.firstResponder == canvas, "it can be kept");
    press(window, 53, @"\x1b");
    [NSThread sleepForTimeInterval:0.4];
    press(window, 53, @"\x1b");
    expect(closed == 1, "and asked once, Esc closes it");

    window = vlad_edit_unseen(page(640, 400), ROOM);
    [window setValue:^{ closed++; } forKey:@"over"];
    press(window, 53, @"\x1b");
    expect(closed == 2, "with nothing drawn it closes without asking");

    window = vlad_edit_unseen(page(640, 400), ROOM);
    canvas = vlad_edit_canvas(window);
    canvas.tool = VLAD_CROP;
    drag(canvas, NSMakePoint(100, 50), NSMakePoint(400, 250), 0);
    press(window, 53, @"\x1b");
    expect(canvas.work.crop.size.width == 640 && canvas.tool == VLAD_ARROW, "in the crop, Esc leaves the image as it was");
    [canvas mouseDown:pointer(NSEventTypeLeftMouseDown, canvas, NSMakePoint(100, 100), 0, 1)];
    [canvas mouseDragged:pointer(NSEventTypeLeftMouseDragged, canvas, NSMakePoint(200, 200), 0, 1)];
    press(window, 53, @"\x1b");
    [canvas mouseUp:pointer(NSEventTypeLeftMouseUp, canvas, NSMakePoint(200, 200), 0, 1)];
    expect(!canvas.work.marks.count, "and a mark on its way is given up");
    command(window, @"w", 0);
}

// Vlad quits, with two images being drawn on and one that was only opened.
static void quitting(void) {
    __block int left = 0, closed = 0;
    void (^then)(void) = ^{ left++; };
    vlad_edit_leave(then);
    expect(left == 1, "with no image open Vlad quits at once");
    NSWindow *window[3];
    for (int i = 0; i < 3; i++) {
        window[i] = vlad_edit_unseen(page(640, 400), ROOM);
        [window[i] setValue:^{ closed++; } forKey:@"over"];
        [window[i] enlist];
    }
    vlad_edit_leave(then);
    expect(left == 2, "nor does it ask about one with nothing drawn");
    for (int i = 0; i < 2; i++) drag(vlad_edit_canvas(window[i]), NSMakePoint(100, 100), NSMakePoint(300, 200), 0);
    vlad_edit_leave(then);
    expect(left == 2 && named(window[0], @"Quit") && named(window[0], @"Keep Editing") && !named(window[1], @"Quit"), "with something to lose it asks, in the window of that image");
    [NSThread sleepForTimeInterval:0.4];
    press(window[0], 53, @"\x1b");
    expect(left == 2 && !closed && !named(window[0], @"Quit") && vlad_edit_canvas(window[0]).work.marks.count == 1, "Esc is a no, and all stays as it was");
    vlad_edit_leave(then);
    press(window[0], 36, @"\r");
    expect(left == 2 && !closed && !named(window[0], @"Quit"), "and so is Return");
    vlad_edit_leave(then);
    [(id)named(window[0], @"Quit") accessibilityPerformPress];
    expect(left == 2 && closed == 1 && named(window[1], @"Quit"), "a yes goes on to the next one");
    [(id)named(window[1], @"Quit") accessibilityPerformPress];
    expect(left == 3 && closed == 2, "and after the last, Vlad quits");
    // One that is being copied is given the time.
    [window[2] setValue:@YES forKey:@"busy"];
    vlad_edit_leave(then);
    BOOL waits = left == 3;
    [window[2] setValue:@NO forKey:@"busy"];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    expect(waits && left == 4, "what is being copied is waited for");
    [window[2] shut];
}

static NSUInteger files_in(NSString *folder) { return [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil].count; }

static NSUInteger taken(uint64_t *w, uint64_t *h, NSString **who) {
    uint64_t info[7];
    uint8_t app[512] = {0};
    NSUInteger n = 0;
    while (vlad_next(info, 7, app, sizeof app - 1)) {
        n++;
        if (w) *w = info[2], *h = info[3];
        if (who) *who = [[NSString alloc] initWithBytes:app length:info[6] encoding:NSUTF8StringEncoding];
        memset(app, 0, sizeof app);
    }
    return n;
}

static void finishing(void) {
    NSString *home = NSProcessInfo.processInfo.environment[@"VLAD_HOME"];
    NSPasteboard *board = [NSPasteboard pasteboardWithName:NSProcessInfo.processInfo.environment[@"VLAD_BOARD"]];
    [board clearContents];
    uint8_t path[2048];
    if (!vlad_home(path, sizeof path) || vlad_watch() < 0) {
        expect(NO, "the history has a folder");
        return;
    }
    taken(NULL, NULL, NULL);
    NSString *images = [home stringByAppendingPathComponent:@"images"];
    NSData *png = page(640, 400);
    __block int closed = 0;
    NSWindow *window = vlad_edit_unseen(png, ROOM);
    [window setValue:^{ closed++; } forKey:@"over"];
    press(window, 36, @"\r");
    vlad_edit_wait(window);
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
    expect(closed == 1 && taken(NULL, NULL, NULL) == 0 && files_in(images) == 0, "done with nothing drawn, there is no second copy");
    expect([[board dataForType:NSPasteboardTypePNG] isEqual:png], "and the image is on the clipboard");
    // One that was made smaller is not a PNG, and goes as what it is.
    CGImageRef drawn = image_of(640, 400, 8, kCGColorSpaceSRGB, PAGE);
    NSMutableData *jpeg = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)jpeg, CFSTR("public.jpeg"), 1, NULL);
    CGImageDestinationAddImage(to, drawn, NULL);
    CGImageDestinationFinalize(to);
    CFRelease(to);
    CGImageRelease(drawn);
    window = vlad_edit_unseen(jpeg, ROOM);
    press(window, 36, @"\r");
    vlad_edit_wait(window);
    expect([[board dataForType:@"public.jpeg"] isEqual:jpeg] && ![board dataForType:NSPasteboardTypePNG] && [[board stringForType:NSPasteboardTypeFileURL] hasSuffix:@".jpg"], "one made smaller goes as the file it is");

    for (int way = 0; way < 3; way++) {
        window = vlad_edit_unseen(png, ROOM);
        [window setValue:^{ closed++; } forKey:@"over"];
        VladCanvas *canvas = vlad_edit_canvas(window);
        draw_all(canvas);
        NSData *result = result_of(window);
        if (way == 0) press(window, 36, @"\r");
        else if (way == 1) command(window, @"c", 0);
        else [(id)named(window, @"Copy and Close") accessibilityPerformPress];
        vlad_edit_wait(window);
        uint64_t w = 0, h = 0;
        NSString *who;
        BOOL one = taken(&w, &h, &who) == 1;
        expect(closed == 2 + way && one && w == 640 && h == 400 && files_in(images) == (NSUInteger)way + 1, way == 0 ? "Return makes a new copy in the history" : way == 1 ? "so does Command C" : "and so does its button");
        expect([[board dataForType:NSPasteboardTypePNG] isEqual:result] && [who hasPrefix:@"Vlad"], "and the result is on the clipboard");
    }

    // Nowhere to save it.
    window = vlad_edit_unseen(png, ROOM);
    VladCanvas *canvas = vlad_edit_canvas(window);
    draw_all(canvas);
    chmod(images.fileSystemRepresentation, 0500);
    press(window, 36, @"\r");
    vlad_edit_wait(window);
    chmod(images.fileSystemRepresentation, 0700);
    expect(named(window, @"OK") && canvas.work.marks.count == 8 && canvas.work.unsaved, "if it cannot be saved it says so, and nothing drawn is lost");
    press(window, 53, @"\x1b");
    expect(!named(window, @"OK") && !named(window, @"Discard"), "what it says goes with Esc");
    press(window, 36, @"\r");
    vlad_edit_wait(window);
    expect(taken(NULL, NULL, NULL) == 1 && !canvas.work.unsaved, "and it can be tried again");

    // Saved as a file, and dragged out.
    window = vlad_edit_unseen(png, ROOM);
    canvas = vlad_edit_canvas(window);
    draw_all(canvas);
    [window filed:[window result] written:NO failed:YES];
    expect(named(window, @"Try Again…") && canvas.work.unsaved, "a file that could not be written is told, with a way to try again");
    [window filed:[window result] written:YES failed:NO];
    expect(!canvas.work.unsaved, "a file that was written is safe");
    NSObject<NSPasteboardItemDataProvider> *carried = [NSClassFromString(@"VladCarried") new];
    [carried setValue:[window result] forKey:@"result"];
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setDataProvider:carried forTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypePNG]];
    [board clearContents];
    [board writeObjects:@[item]];
    NSURL *url = [NSURL URLWithString:[board stringForType:NSPasteboardTypeFileURL]];
    expect([[NSData dataWithContentsOfURL:url] isEqual:result_of(window)] && [[board dataForType:NSPasteboardTypePNG] isEqual:result_of(window)], "dragged out, it is a file and an image");
    expect([url.lastPathComponent hasPrefix:@"Image "] && [url.path hasPrefix:home], "with a name worth reading");
    [board clearContents];
}

// ---- what is read and what is seen ----

static void naming(void) {
    BOOL names = YES, roles = YES, tips = YES, marks = YES;
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
        VladCanvas *canvas = vlad_edit_canvas(window);
        draw_all(canvas);
        NSArray *said = spanish ? @[@"Herramientas", @"Flecha", @"Rectángulo", @"Lápiz", @"Resaltador", @"Texto", @"Pasos numerados", @"Tapar", @"Recortar", @"Color rojo", @"Deshacer", @"Rehacer", @"Guardar como archivo…", @"Copiar y cerrar", @"Arrastrar", @"Cerrar"]
            : @[@"Tools", @"Arrow", @"Rectangle", @"Pen", @"Highlighter", @"Text", @"Numbered Steps", @"Cover", @"Crop", @"Red", @"Undo", @"Redo", @"Save as File…", @"Copy and Close", @"Drag Out", @"Close"];
        for (NSString *name in said) if (!named(window, name)) {
            printf("     nothing is called %s\n", name.UTF8String);
            names = NO;
        }
        NSView *undo = named(window, said[10]), *arrow = named(window, said[1]), *tools = named(window, said[0]);
        if (![undo.accessibilityRole isEqual:NSAccessibilityButtonRole] || ![arrow.accessibilityRole isEqual:NSAccessibilityRadioButtonRole] || ![tools.accessibilityRole isEqual:NSAccessibilityRadioGroupRole]) roles = NO;
        NSView *cover = named(window, said[7]);
        if (![cover.accessibilityValue boolValue] || [arrow.accessibilityValue boolValue]) roles = NO;
        if (![arrow.toolTip isEqual:spanish ? @"Flecha (A)" : @"Arrow (A)"] || ![undo.toolTip containsString:@"⌘Z"]) tips = NO;
        NSArray *children = canvas.accessibilityChildren;
        NSMutableArray *read = [NSMutableArray array];
        for (id one in children) [read addObject:[one accessibilityLabel] ?: @""];
        NSArray *want = spanish ? @[@"Flecha, rojo", @"Rectángulo, rojo", @"Trazo de lápiz, rojo", @"Resaltado, amarillo", @"Texto «Look», rojo", @"Paso 1, rojo", @"Paso 2, rojo", @"Zona tapada"]
            : @[@"Arrow, red", @"Rectangle, red", @"Pen stroke, red", @"Highlight, yellow", @"Text “Look”, red", @"Step 1, red", @"Step 2, red", @"Covered area"];
        if (![read isEqual:want]) {
            printf("     the marks are read as %s\n", [read componentsJoinedByString:@" / "].UTF8String);
            marks = NO;
        }
        [children[0] accessibilityPerformPress];
        if (canvas.chosen.kind != VLAD_ARROW || ![children[0] isAccessibilitySelected]) marks = NO;
        [children[0] accessibilityPerformDelete];
        if (canvas.work.marks.count != 7) marks = NO;
    }
    vlad_tongue(0);
    expect(names, "every control has its name, in both languages");
    expect(roles, "with its role and how it stands");
    expect(tips, "and says its key under the pointer");
    expect(marks, "every mark is read, chosen and taken away without a pointer");

    // Tab goes around all of it, and back to the image.
    NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
    NSMutableSet *seen = [NSMutableSet set];
    NSResponder *at = window.firstResponder;
    for (int i = 0; i < 30; i++) {
        press(window, 48, @"\t");
        if (window.firstResponder == at) break;
        [seen addObject:[(NSView *)window.firstResponder accessibilityLabel] ?: @"?"];
    }
    expect(window.firstResponder == at && [[NSSet setWithArray:@[@"Tools", @"Color", @"Thickness", @"Save as File…", @"Copy and Close", @"Close"]] isSubsetOfSet:seen], "Tab goes through all of it and around");
}

static void layout(void) {
    BOOL whole = YES, inside = YES, apart_ = YES;
    for (int i = 0; i < 24; i++) {
        vlad_tongue(i & 1);
        NSWindow *window = vlad_edit_unseen(i & 2 ? page(60, 40) : page(1100, 700), ROOM);
        VladCanvas *canvas = vlad_edit_canvas(window);
        drag(canvas, NSMakePoint(5, 5), NSMakePoint(50, 35), 0);
        if (i >> 2 == 1) canvas.tool = VLAD_CROP;
        if (i >> 2 == 2) [window leave];
        if (i >> 2 == 3) [window filed:[window result] written:NO failed:YES];
        if (i >> 2 == 4) press(window, 34, @"i");
        if (i >> 2 == 5) {
            [window enlist];
            vlad_edit_leave(^{});
        }
        NSMutableArray<NSView *> *things = [NSMutableArray array];
        for (NSView *view in all_of(window)) {
            BOOL control = [view isKindOfClass:VladControl.class] || [view isKindOfClass:NSTextField.class];
            if (control && !view.hiddenOrHasHiddenAncestor) [things addObject:view];
        }
        NSView *root = window.contentView;
        for (NSView *view in things) {
            NSRect r = [root convertRect:view.bounds fromView:view];
            if (!NSContainsRect(root.bounds, r)) inside = NO;
            if ([view isKindOfClass:NSTextField.class]) {
                NSSize fits = [((NSTextField *)view).cell cellSizeForBounds:NSMakeRect(0, 0, r.size.width, 1000)];
                if (ceil(fits.height) > r.size.height + 0.5 || r.size.height > 40) whole = NO;
            } else if ([view isKindOfClass:VladButton.class] && ((VladButton *)view).title.length > 1) {
                if ([((VladButton *)view).title sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold]}].width > r.size.width - 12) whole = NO;
            }
            for (NSView *other in things) {
                if (other == view || !NSIntersectsRect(r, [root convertRect:other.bounds fromView:other])) continue;
                apart_ = NO;
                printf("     %s is on %s\n", view.className.UTF8String, other.className.UTF8String);
            }
        }
        [window shut];
    }
    vlad_tongue(0);
    expect(whole, "no words are cut off, in either language, however small the image");
    expect(inside, "nothing sticks out of the window");
    expect(apart_, "nothing sits on top of something else");
}

static void letting_go(void) {
    __weak NSWindow *held[4];
    __weak VladCanvas *canvas[4];
    __weak VladWork *work[4];
    for (int i = 0; i < 4; i++) @autoreleasepool {
        NSWindow *window = vlad_edit_unseen(page(640, 400), ROOM);
        held[i] = window;
        canvas[i] = vlad_edit_canvas(window);
        work[i] = canvas[i].work;
        if (i) draw_all(canvas[i]);
        if (i == 1) [window leave];
        if (i == 2) {
            [canvas[i] step:1];
            still(window);
            (void)result_of(window);
        }
        if (i == 3) {
            // Closed while something is being written.
            canvas[i].tool = VLAD_WORDS;
            click(canvas[i], NSMakePoint(200, 370), 1);
            type(window, @"half a w");
        }
        vlad_edit_wait(window);
        [window shut];
    }
    @autoreleasepool { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]]; }
    BOOL gone = YES;
    for (int i = 0; i < 4; i++) if (held[i] || canvas[i] || work[i]) {
        printf("     still there after closing %d:%s%s%s\n", i, held[i] ? " window" : "", canvas[i] ? " canvas" : "", work[i] ? " work" : "");
        gone = NO;
    }
    expect(gone, "once closed, neither the window, nor its image, nor its marks stay in memory");
}

// The picture that hangs from the notch waits while it is being edited.
static void hanging(void) {
    CGImageRef image = image_of(300, 200, 8, kCGColorSpaceSRGB, PAGE);
    @autoreleasepool {
        NSView *it = vlad_catch_unseen(image, NSMakeRect(500, 350, 300, 200), NSMakeSize(900, 600), NSMakeSize(185, 32), VLAD_NOTCH);
        if (!it) {
            printf("skip the picture at the notch: nothing here to paint it with\n");
            CGImageRelease(image);
            return;
        }
        // Calm, and with no turn of the run loop, its window is never put on screen.
        [it showOn:NSScreen.mainScreen calm:YES stays:6];
        NSMutableArray<NSView *> *buttons = [NSMutableArray array];
        for (NSView *view in it.subviews) if ([view isKindOfClass:NSButton.class]) [buttons addObject:view];
        expect(buttons.count == 2 && [buttons[0].accessibilityLabel isEqual:@"Close"] && [buttons[1].accessibilityLabel isEqual:@"Edit"] && !NSIntersectsRect(buttons[0].frame, buttons[1].frame) && buttons[0].frame.origin.y == buttons[1].frame.origin.y,
            "the picture at the notch has a pencil beside its cross");
        [it setValue:@YES forKey:@"editing"];
        [it stay:30];
        expect(![[it valueForKey:@"leaving"] boolValue], "while it is edited its time does not count");
        [it edited];
        [it stay:5];
        BOOL still = ![[it valueForKey:@"leaving"] boolValue];
        [it stay:2];
        expect(still && [[it valueForKey:@"leaving"] boolValue], "and then it hangs for as long as at first");
        [it gone];
    }
    CGImageRelease(image);
}

// ---- how long it takes ----

static double timed(void (^what)(void)) {
    CFTimeInterval began = CACurrentMediaTime();
    what();
    return (CACurrentMediaTime() - began) * 1000;
}

static double middle(NSMutableArray<NSNumber *> *all) {
    [all sortUsingSelector:@selector(compare:)];
    return all[all.count / 2].doubleValue;
}

static void timing(void) {
    NSData *png = page(6016, 3384);
    __block NSWindow *window;
    // It is open from the first of these, with what there was of the image: the
    // rest of it arrives meanwhile.
    double open = timed(^{ window = [[NSClassFromString(@"VladEditor") alloc] initWithPNG:png size:vlad_image_size(png) room:NSMakeRect(0, 0, 1920, 1050) picture:YES]; });
    double whole = open + timed(^{ vlad_edit_wait(window); });
    VladCanvas *canvas = vlad_edit_canvas(window);
    draw_all(canvas);
    [canvas letGo];
    canvas.tool = VLAD_ARROW;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:window.frame.size.width pixelsHigh:window.frame.size.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    CGContextRef to = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep].CGContext;
    NSMutableArray *frames = [NSMutableArray array], *strokes = [NSMutableArray array];
    [canvas mouseDown:pointer(NSEventTypeLeftMouseDown, canvas, NSMakePoint(900, 900), 0, 1)];
    for (int i = 1; i <= 60; i++) [frames addObject:@(timed(^{
        [canvas mouseDragged:pointer(NSEventTypeLeftMouseDragged, canvas, NSMakePoint(900 + i * 60, 900 + i * 30), 0, 1)];
        vlad_marks_draw(to, @[canvas.chosen ?: canvas.work.marks[0]], NSMakeRange(0, 1), NSMakeRect(0, 0, 6016, 3384));
    }))];
    [canvas mouseUp:pointer(NSEventTypeLeftMouseUp, canvas, NSMakePoint(4500, 2700), 0, 1)];
    canvas.tool = VLAD_PEN;
    VladMark *trail = [VladMark of:VLAD_PEN at:NSMakePoint(100, 100) colour:VLAD_RED thick:1 unit:canvas.work.unit];
    for (int i = 0; i < 1500; i++) trail = [trail going:NSMakePoint(100 + i * 3.5, 1600 + 1200 * sin(i * 0.03))];
    for (int i = 0; i < 20; i++) [strokes addObject:@(timed(^{ vlad_marks_draw(to, @[trail], NSMakeRange(0, 1), NSMakeRect(0, 0, 6016, 3384)); }))];
    // Nearer, and over it: each step with what is painted for it. The image is not:
    // the screen does it.
    NSMutableArray *steps = [NSMutableArray array];
    vlad_edit_wait(window);
    for (int i = 0; i < 40; i++) [steps addObject:@(timed(^{
        if (i < 20) [canvas magnifyWithEvent:push(canvas, NSMakePoint(3000, 1700), 0, 0, 0.08, 0)];
        else [canvas scrollWheel:push(canvas, NSMakePoint(3000, 1700), -30, -20, 0, 0)];
        for (NSString *each in @[@"under", @"grips"]) [[canvas valueForKey:each] cacheDisplayInRect:canvas.bounds toBitmapImageRep:rep];
    }))];
    double sharp = timed(^{ still(window); });
    printf("     nearer and over it, a step %.2f ms, and sharp %.0f ms after it stops\n", middle(steps), sharp);
    [canvas seeWhole];
    double out = timed(^{ (void)result_of(window); });
    printf("     6016 × 3384: open in %.0f ms, all of it there in %.0f ms, a frame of an arrow %.2f ms, of a stroke of 1500 points %.2f ms, it comes out in %.0f ms\n", open, whole, middle(frames), middle(strokes), out);
    expect(open < 250 && middle(frames) < 8 && middle(strokes) < 16, "a large image is drawn on without waiting for it");
    expect(middle(steps) < 16, "nor seen from nearer");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (!NSProcessInfo.processInfo.environment[@"VLAD_HOME"].length || !NSProcessInfo.processInfo.environment[@"VLAD_BOARD"].length) {
            fprintf(stderr, "set VLAD_BOARD and VLAD_HOME: see tools/check.sh\n");
            return 2;
        }
        method_setImplementation(class_getInstanceMethod(NSWindow.class, @selector(backingScaleFactor)), (IMP)dense_now);
        // Still springs: what a press does is there to be looked at at once.
        vlad_sheet_pretend(1, 0);
        vlad_tongue(0);
        geometry();
        undoing();
        remembering();
        sizes();
        same_as_seen();
        nearing();
        covering();
        covering_whole();
        improving();
        keys();
        escaping();
        quitting();
        finishing();
        naming();
        layout();
        letting_go();
        hanging();
        timing();
        printf("%d failed\n", failures);
    }
    return failures != 0;
}
