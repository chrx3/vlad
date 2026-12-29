// Checks holding on a subject to lift it (native/lift.m), on pictures drawn here
// with two subjects, and against a private pasteboard: nothing is put on screen,
// dragged or opened. With VLAD_SHOTS, a folder, it leaves there what it looks
// like. See tools/check.sh.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/CARenderer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <mach/mach.h>

#import "convert.h"
#import "vlad.h"

int32_t vlad_watch(void);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_tongue(uint64_t spanish);
uint64_t vlad_home(uint8_t *out, size_t cap);

static int failures;

static void expect(BOOL ok, NSString *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failures += !ok;
}

static void wait_for(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

static BOOL until(double seconds, BOOL (^done)(void)) {
    CFTimeInterval end = CACurrentMediaTime() + seconds;
    while (!done() && CACurrentMediaTime() < end) wait_for(0.01);
    return done();
}

static double footprint(BOOL peak) {
    task_vm_info_data_t info;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n);
    return (peak ? info.ledger_phys_footprint_peak : info.phys_footprint) / 1e6;
}

// ---- the pictures ----

// A fox and a bear on a field, apart: two things that stand out.
static CGImageRef two(size_t w, size_t h) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    NSGradient *sky = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:0.3 green:0.5 blue:0.35 alpha:1]
        endingColor:[NSColor colorWithSRGBRed:0.65 green:0.8 blue:0.95 alpha:1]];
    [sky drawInRect:NSMakeRect(0, 0, w, h) angle:90];
    [@"🦊" drawAtPoint:NSMakePoint(w * 0.06, h * 0.1) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:h * 0.55]}];
    [@"🧸" drawAtPoint:NSMakePoint(w * 0.56, h * 0.15) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:h * 0.5]}];
    NSGraphicsContext.currentContext = nil;
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

// Where each one is, from the top left, in parts of the picture.
static const CGPoint FOX = {0.21, 0.62}, BEAR = {0.74, 0.62}, FIELD = {0.5, 0.1};

// Eight scenes with no air between them on a plain page: as a whole, a single thing.
static const int ACROSS = 4, DOWN = 2;
static const CGFloat AIR = 0.08;
static CGImageRef collage(void) CF_RETURNS_RETAINED {
    const size_t side = 700, w = ACROSS * side / (1 - 2 * AIR), h = DOWN * side / (1 - 2 * AIR);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    [[NSColor colorWithWhite:0.95 alpha:1] set];
    NSRectFill(NSMakeRect(0, 0, w, h));
    void (^block)(CGFloat, CGFloat, CGFloat, CGFloat, NSColor *) = ^(CGFloat x, CGFloat y, CGFloat w, CGFloat h, NSColor *of) {
        [of set];
        NSRectFill(NSMakeRect(x, y, w, h));
    };
    NSColor *(^hue)(double, double, double) = ^(double h, double s, double b) { return [NSColor colorWithHue:fmod(h, 1) saturation:s brightness:b alpha:1]; };
    for (int i = 0; i < ACROSS * DOWN; i++) {
        CGFloat x = AIR * w + i % ACROSS * side, y = AIR * h + i / ACROSS * side;
        // A sky, a house and a floor, all of blocks, no two alike.
        for (int v = 0; v < 14; v++) for (int u = 0; u < 14; u++) {
            double grain = 0.05 * ((u * 7 + v * 5) % 4);
            BOOL house = v > 5 && u > 7 - i % 3 && v < 12;
            block(x + u * 50, y + v * 50, 50, 50, v < 6 ? hue(0.08 + i * 0.13, 0.4, 0.45 + grain) : house ? hue(0.97 + i * 0.1, 0.7, 0.5 + grain) : hue(0.55 + i * 0.05, 0.35, 0.75 + grain));
        }
        // Who stands in the middle: legs, a body, two arms, a head and its hair.
        block(x + 290, y + 110, 120, 130, hue(0.62, 0.9, 0.7));
        block(x + 270, y + 240, 160, 170, hue(0.06, 0.85, 0.95));
        block(x + 235, y + 250, 35, 150, hue(0.06, 0.85, 0.85));
        block(x + 430, y + 250, 35, 150, hue(0.06, 0.85, 0.85));
        block(x + 280, y + 410, 140, 130, hue(0.08, 0.35, 0.95));
        block(x + 270, y + 510, 160, 50, hue(0.05, 0.6, 0.25));
        block(x + 310, y + 455, 25, 25, hue(0.6, 0.8, 0.8));
        block(x + 370, y + 455, 25, 25, hue(0.6, 0.8, 0.8));
    }
    NSGraphicsContext.currentContext = nil;
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

static NSString *write_jpeg(CGImageRef image, NSString *path) {
    NSData *data = vlad_encoded(@[(__bridge id)image], UTTypeJPEG.identifier,
        @{(id)kCGImagePropertyDPIWidth: @144, (id)kCGImagePropertyDPIHeight: @144, (id)kCGImageDestinationLossyCompressionQuality: @0.9});
    return [data writeToFile:path atomically:YES] ? path : nil;
}

// ---- a press, made up ----

static NSRect shown;
static NSWindow *window;
static NSMutableArray<NSNumber *> *heard;

static NSPoint on(CGPoint part) { return NSMakePoint(NSMinX(shown) + part.x * shown.size.width, NSMaxY(shown) - part.y * shown.size.height); }

static NSEvent *mouse(NSEventType type, NSPoint at) {
    return [NSEvent mouseEventWithType:type location:at modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:1];
}
static NSEvent *typed(NSString *letter, unsigned short code, NSEventModifierFlags held) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held timestamp:0 windowNumber:0 context:nil
        characters:letter charactersIgnoringModifiers:letter isARepeat:NO keyCode:code];
}
/// Whether lift kept the event to itself.
static BOOL send_event(NSEvent *e) { return vlad_lift_take(e) == nil; }

static void press(CGImageRef image, NSString *file, CGPoint at) {
    [heard removeAllObjects];
    vlad_lift_press(image, file, shown, 8, on(at), window, ^(VladLiftSaid said) { [heard addObject:@(said)]; });
}
static BOOL said(VladLiftSaid what) { return [heard containsObject:@(what)]; }
static BOOL resolved(void) { return until(20, ^{ return (BOOL)(said(VLAD_LIFT_UP) || said(VLAD_LIFT_OFF)); }); }
// The key goes to the card, as it would if it had the keyboard.
static void key(NSString *letter, unsigned short code) { send_event(typed(letter, code, 0)); }

// ---- reading what comes out ----

static CGImageRef opened(NSData *data) CF_RETURNS_RETAINED {
    CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
    CGImageRef image = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
    if (from) CFRelease(from);
    return image;
}
static double dpi_of(NSData *data) {
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
    CFRelease(from);
    return [about[(id)kCGImagePropertyDPIWidth] doubleValue];
}
static int alpha_at(CGImageRef image, double u, double v) {
    uint8_t d[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(d, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextSetBlendMode(c, kCGBlendModeCopy);
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGContextDrawImage(c, CGRectMake(-floor(u * (w - 1)), -floor((1 - v) * (h - 1)), w, h), image);
    CGContextRelease(c);
    return d[3];
}

// ---- whoever holds a picture ----

// A page of text as large as a screen, with "photo" small on its right.
static const CGRect PHOTO = {{0.62, 0.3}, {0.2, 0.23}};
static const CGPoint ON_PAGE = {0.62 + 0.21 * 0.2, 0.3 + 0.62 * 0.23};
static CGImageRef screenful(CGImageRef photo) CF_RETURNS_RETAINED {
    const size_t w = 2940, h = 1912;
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, w, h));
    for (int i = 0; i < 28; i++) [@"The smallest bat in Europe weighs less than a coin and hunts along hedges." drawAtPoint:NSMakePoint(120, 80 + i * 64)
        withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:30], NSForegroundColorAttributeName: NSColor.blackColor}];
    NSGraphicsContext.currentContext = nil;
    CGContextDrawImage(c, CGRectMake(PHOTO.origin.x * w, (1 - CGRectGetMaxY(PHOTO)) * h, PHOTO.size.width * w, PHOTO.size.height * h), photo);
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}

static NSEvent *on_view(NSView *view, NSEventType type, NSPoint at) {
    return [NSEvent mouseEventWithType:type location:[view convertPoint:at toView:nil] modifierFlags:0 timestamp:0 windowNumber:view.window.windowNumber
        context:nil eventNumber:0 clickCount:1 pressure:1];
}

// The screen, frozen to be read.
static void frozen(CGImageRef page) {
    const NSSize size = {1470, 956};
    NSPoint at = NSMakePoint(ON_PAGE.x * size.width, ON_PAGE.y * size.height);
    for (int how = 0; how < 2; how++) {
        @autoreleasepool {
            NSView *view = vlad_circle_unseen(page, size, 0);
            // Of a program just built, macOS readies its reader first and Vision
            // does nothing else meanwhile.
            until(150, ^{ return [[view valueForKey:@"done"] boolValue]; });
            [view mouseDown:on_view(view, NSEventTypeLeftMouseDown, at)];
            expect(vlad_lift_current() && until(20, ^{ return (BOOL)(vlad_lift_stage() != nil); }), @"held on a photo of the frozen screen, it lifts");
            send_event(on_view(view, NSEventTypeLeftMouseUp, at));
            expect(vlad_lift_card() != nil, @"with its card");
            key(how ? @"c" : @"\e", how ? 8 : 53);
            until(30, ^{ return (BOOL)(vlad_lift_current() == nil); });
            expect(how ? !view.window : view.window != nil, how ? @"copied, the frozen screen goes too" : @"put back, the screen stays frozen");
            if (!how) {
                [view mouseDown:on_view(view, NSEventTypeLeftMouseDown, at)];
                [view mouseUp:on_view(view, NSEventTypeLeftMouseUp, at)];
                vlad_circle_end();
                expect(!vlad_lift_current(), @"and closing it leaves nothing looked for");
                // Another desktop while it is dragged: the window it came from stays.
                view = vlad_circle_unseen(page, size, 0);
                until(150, ^{ return [[view valueForKey:@"done"] boolValue]; });
                vlad_lift_carry(YES);
                [view mouseDown:on_view(view, NSEventTypeLeftMouseDown, at)];
                until(20, ^{ return (BOOL)(vlad_lift_stage() != nil); });
                send_event(on_view(view, NSEventTypeLeftMouseDragged, NSMakePoint(at.x + 30, at.y)));
                expect(vlad_lift_carrying() && view.window.alphaValue == 0, @"dragged out, the frozen screen gets out of sight");
                vlad_circle_end();
                expect(vlad_lift_carrying() && vlad_lift_current() && view.window.contentView == view, @"closed with it in the hand, its window waits");
                vlad_lift_drop();
                expect(!vlad_lift_carrying() && !vlad_lift_current() && !view.window, @"and goes when it is let go");
                vlad_lift_carry(NO);
            }
        }
    }
}

// The one that hangs from the notch.
static void hanging(CGImageRef image) {
    const NSSize size = {1440, 900}, notch = {185, 32};
    NSView *it = vlad_catch_unseen(image, NSMakeRect(200, 200, 640, 480), size, notch, VLAD_NOTCH);
    if (!it) {
        printf("     no card to paint with: the hanging one is not checked\n");
        return;
    }
    for (int i = 0; i < 4; i++) vlad_catch_pass(it, 1, NO, size);
    vlad_catch_file(vlad_catch_hang(it), [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}], 7);
    NSRect r = [[it valueForKey:@"hanging"] rectValue];
    it.frame = NSMakeRect(0, 0, NSMaxX(r) + 200, NSMaxY(r) + 200);
    NSWindow *of = [[NSWindow alloc] initWithContentRect:it.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
    of.releasedWhenClosed = NO;
    of.contentView = it;
    NSPoint at = NSMakePoint(NSMinX(r) + FOX.x * r.size.width, NSMinY(r) + FOX.y * r.size.height);
    [it mouseDown:on_view(it, NSEventTypeLeftMouseDown, at)];
    expect(vlad_lift_current() && until(20, ^{ return (BOOL)(vlad_lift_stage() != nil); }), @"held on the picture that hangs, its subject lifts");
    NSRect seen = [of convertRectToScreen:[it convertRect:r toView:nil]];
    expect(NSContainsRect(NSInsetRect(seen, -6, -6), vlad_lift_subject()), @"where it is seen");
    send_event(on_view(it, NSEventTypeLeftMouseUp, at));
    key(@"\e", 53);
    expect(!vlad_lift_current() && ![[it valueForKey:@"leaving"] boolValue], @"put back, the picture still hangs");
    [it mouseDown:on_view(it, NSEventTypeLeftMouseDown, at)];
    until(20, ^{ return (BOOL)(vlad_lift_stage() != nil); });
    send_event(on_view(it, NSEventTypeLeftMouseUp, at));
    key(@"c", 8);
    expect(until(30, ^{ return (BOOL)(vlad_lift_current() == nil); }) && [[it valueForKey:@"leaving"] boolValue], @"its sticker copied, it goes in");
    of.contentView = nil;
    vlad_catch_off();

    // Another picture taken while something of it is dragged.
    it = vlad_catch_unseen(image, NSMakeRect(200, 200, 640, 480), size, notch, VLAD_NOTCH);
    for (int i = 0; i < 4; i++) vlad_catch_pass(it, 1, NO, size);
    vlad_catch_file(vlad_catch_hang(it), [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}], 8);
    it.frame = of.contentLayoutRect;
    of.contentView = it;
    [it setValue:of forKey:@"shelf"];
    vlad_lift_carry(YES);
    [it mouseDown:on_view(it, NSEventTypeLeftMouseDown, at)];
    until(20, ^{ return (BOOL)(vlad_lift_stage() != nil); });
    send_event(on_view(it, NSEventTypeLeftMouseDragged, NSMakePoint(at.x + 30, at.y)));
    vlad_catch_off();
    expect(vlad_lift_carrying() && of.contentView == it && of.alphaValue == 0, @"taken away with something of it in the hand, its window waits unseen");
    vlad_lift_drop();
    expect(!vlad_lift_carrying() && !vlad_lift_current() && of.contentView != it, @"and goes when it is let go");
    vlad_lift_carry(NO);
}

// ---- pictures, to be looked at ----

static CGContextRef canvas(CGFloat w, CGFloat h) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w * 2, h * 2, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextScaleCTM(c, 2, 2);
    return c;
}

// The layers of a view as the screen would compose them, "seconds" from now.
static CGImageRef composed(NSView *view, double seconds) CF_RETURNS_RETAINED {
    id<MTLDevice> card = MTLCreateSystemDefaultDevice();
    if (!card) return NULL;
    size_t w = view.bounds.size.width * 2, h = view.bounds.size.height * 2;
    MTLTextureDescriptor *as = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:NO];
    as.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    as.storageMode = MTLStorageModeShared;
    id<MTLTexture> into = [card newTextureWithDescriptor:as];
    id<MTLCommandQueue> queue = [card newCommandQueue];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CARenderer *by = [CARenderer rendererWithMTLTexture:into options:@{kCARendererColorSpace: (__bridge id)space, kCARendererMetalCommandQueue: queue}];
    CALayer *layer = view.layer, *was = layer.superlayer, *root = [CALayer layer];
    root.frame = CGRectMake(0, 0, w, h);
    layer.anchorPoint = CGPointZero;
    layer.position = CGPointZero;
    layer.transform = CATransform3DMakeScale(2, 2, 1);
    [root addSublayer:layer];
    by.layer = root;
    by.bounds = root.bounds;
    [CATransaction flush];
    [by beginFrameAtTime:CACurrentMediaTime() + seconds timeStamp:NULL];
    [by addUpdateRect:by.bounds];
    [by render];
    [by endFrame];
    id<MTLCommandBuffer> last = [queue commandBuffer];
    [last commit];
    [last waitUntilCompleted];
    layer.transform = CATransform3DIdentity;
    [was addSublayer:layer];
    NSMutableData *out = [NSMutableData dataWithLength:w * h * 4];
    for (size_t y = 0; y < h; y++) [into getBytes:(uint8_t *)out.mutableBytes + (h - 1 - y) * w * 4 bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, y, w, 1) mipmapLevel:0];
    CGDataProviderRef from = CGDataProviderCreateWithCFData((__bridge CFDataRef)out);
    CGImageRef image = CGImageCreate(w, h, 8, 32, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast, from, NULL, NO, kCGRenderingIntentDefault);
    CGDataProviderRelease(from);
    CGColorSpaceRelease(space);
    return image;
}

// A window over what is behind it, with its glass blurred as the screen would.
static void put_card(CGContextRef to, NSWindow *card, NSPoint origin, CGFloat radius) {
    NSView *root = card.contentView;
    NSRect at = NSOffsetRect(card.frame, -origin.x, -origin.y);
    [root layoutSubtreeIfNeeded];
    wait_for(0.05);
    [root displayIfNeeded];
    CGImageRef so_far = CGBitmapContextCreateImage(to);
    CIImage *under = [[CIImage imageWithCGImage:so_far] imageByClampingToExtent];
    CGRect cut = CGRectMake(at.origin.x * 2, at.origin.y * 2, at.size.width * 2, at.size.height * 2);
    CGImageRef soft = [[CIContext contextWithOptions:nil] createCGImage:[under imageByApplyingGaussianBlurWithSigma:30] fromRect:cut];
    CGContextSaveGState(to);
    CGPathRef shape = CGPathCreateWithRoundedRect(at, radius, radius, NULL);
    CGContextAddPath(to, shape);
    CGContextClip(to);
    CGContextDrawImage(to, at, soft);
    CGContextTranslateCTM(to, at.origin.x, NSMaxY(at));
    CGContextScaleCTM(to, 1, -1);
    for (NSView *each in root.subviews) if ([each isKindOfClass:NSClassFromString(@"NSGlassEffectView")]) each.hidden = YES;
    [root.layer renderInContext:to];
    CGContextRestoreGState(to);
    CGContextAddPath(to, shape);
    CGContextSetStrokeColorWithColor(to, root.layer.borderColor);
    CGContextSetLineWidth(to, 1);
    CGContextStrokePath(to);
    CGPathRelease(shape);
    CGImageRelease(soft);
    CGImageRelease(so_far);
}

// A dark desktop, the picture on it, what lift draws over it and its card.
static void picture(NSString *folder, NSString *name, CGImageRef image, double seconds) {
    if (!folder) return;
    NSRect around = NSInsetRect(shown, -90, -90);
    // The notice only once all else is gone: unseen, an old one does not leave.
    NSWindow *card = vlad_lift_card() ?: vlad_lift_stage() ? nil : vlad_lift_notice();
    if (vlad_lift_card()) around = NSUnionRect(around, NSInsetRect(vlad_lift_card().frame, -20, -20));
    CGContextRef to = canvas(around.size.width, around.size.height);
    CGContextSetRGBFillColor(to, 0.09, 0.08, 0.1, 1);
    CGContextFillRect(to, CGRectMake(0, 0, around.size.width, around.size.height));
    CGRect at = NSOffsetRect(shown, -around.origin.x, -around.origin.y);
    CGContextSaveGState(to);
    CGPathRef round = CGPathCreateWithRoundedRect(at, 8, 8, NULL);
    CGContextAddPath(to, round);
    CGContextClip(to);
    CGContextDrawImage(to, at, image);
    CGContextRestoreGState(to);
    CGPathRelease(round);
    NSWindow *stage = vlad_lift_stage();
    if (stage) {
        CGImageRef over = composed(stage.contentView, seconds);
        CGContextDrawImage(to, NSOffsetRect(stage.frame, -around.origin.x, -around.origin.y), over);
        CGImageRelease(over);
    }
    if (card) put_card(to, card, around.origin, card == vlad_lift_card() ? 16 : 17);
    CGImageRef made = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    [[[[NSBitmapImageRep alloc] initWithCGImage:made] representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
        writeToFile:[folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
    CGImageRelease(made);
}

// ---- the checks ----

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *work = NSProcessInfo.processInfo.environment[@"VLAD_WORK"] ?: NSTemporaryDirectory();
        NSString *shots = NSProcessInfo.processInfo.environment[@"VLAD_SHOTS"];
        NSString *board_name = NSProcessInfo.processInfo.environment[@"VLAD_BOARD"];
        if (!board_name.length) {
            printf("FAIL set VLAD_BOARD: the real clipboard is not touched\n");
            return 1;
        }
        NSPasteboard *board = [NSPasteboard pasteboardWithName:board_name];
        uint8_t home[1024];
        vlad_home(home, sizeof home);
        vlad_watch();
        vlad_tongue(0);
        vlad_lift_unseen(0, 0, 0);
        heard = [NSMutableArray array];
        NSRect screen = NSScreen.mainScreen.visibleFrame;
        shown = NSMakeRect(round(NSMidX(screen) - 320), round(NSMidY(screen) - 240), 640, 480);
        window = [[NSWindow alloc] initWithContentRect:NSInsetRect(shown, -40, -40) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;

        CGImageRef big = two(4032, 3024);
        NSString *file = write_jpeg(big, [work stringByAppendingPathComponent:@"two.jpg"]);
        CGImageRef small = vlad_resize_to(big, 1280, NO);

        // The first look readies the model: it is timed apart.
        CFTimeInterval from = CACurrentMediaTime();
        press(NULL, file, FOX);
        BOOL up = resolved() && said(VLAD_LIFT_UP);
        printf("     first lift of a 12 MP photo: %.0f ms (with the %.0f ms it is held)\n", (CACurrentMediaTime() - from) * 1000, 350.0);
        expect(up, @"held on a subject, it comes away");
        NSRect fox = vlad_lift_subject();
        expect(NSMidX(fox) < NSMidX(shown) && NSMaxX(fox) < NSMinX(shown) + 0.6 * shown.size.width, @"the one under the press, and not the other");
        expect(vlad_lift_stage() && !vlad_lift_card(), @"no card while the button is down");
        expect(vlad_lift_stage().ignoresMouseEvents, @"what is drawn over the picture takes no press");
        picture(shots, @"lift-1-light", big, 0.55);
        picture(shots, @"lift-2-up", big, 3);
        expect(send_event(mouse(NSEventTypeLeftMouseUp, on(FOX))) && vlad_lift_card(), @"let go, a card comes beside it");
        NSWindow *card = vlad_lift_card();
        expect(!NSIntersectsRect(card.frame, NSInsetRect(vlad_lift_subject(), 4, 4)), @"the card is not over the subject");
        expect(NSContainsRect(screen, card.frame), @"and is all on the screen");
        NSMutableArray *names = [NSMutableArray array];
        for (NSView *one in card.contentView.subviews) if (one.isAccessibilityElement) [names addObject:one.accessibilityLabel];
        expect([names isEqualToArray:@[@"Copy Sticker", @"Search Image", @"Save…"]], @"VoiceOver reads each button of it");
        expect(vlad_lifting(), @"the card has the keyboard");
        picture(shots, @"lift-3-card", big, 3);

        NSInteger before = board.changeCount;
        key(@"c", 8);
        expect(until(30, ^{ return (BOOL)(vlad_lift_current() == nil); }), @"C copies the sticker and puts it all back");
        NSData *png = [board dataForType:NSPasteboardTypePNG];
        CGImageRef out = opened(png);
        expect(board.changeCount != before && out, @"it is on the clipboard as a PNG");
        if (out) {
            size_t w = CGImageGetWidth(out), h = CGImageGetHeight(out);
            expect(w > 4032 * 0.25 && w < 4032 * 0.5 && h > 3024 * 0.3 && h < 3024 * 0.75, [NSString stringWithFormat:@"at the size of the photo, trimmed to the subject (%zu × %zu)", w, h]);
            expect(alpha_at(out, 0, 0) == 0 && alpha_at(out, 1, 1) == 0 && alpha_at(out, 0.5, 0.6) == 255, @"see-through around it, and solid inside");
            expect(dpi_of(png) == 144, @"with the pixels to the point it had");
            if (shots) [png writeToFile:[shots stringByAppendingPathComponent:@"lift-sticker.png"] atomically:YES];
            CGImageRelease(out);
        }
        expect([vlad_lift_toasted() isEqualToString:@"Sticker copied"], @"and it is said");
        expect(said(VLAD_LIFT_DONE), @"the host is told it went back");
        picture(shots, @"lift-4-copied", big, 0);

        // The other subject: the one under the press.
        press(NULL, file, BEAR);
        expect(resolved() && said(VLAD_LIFT_UP) && NSMidX(vlad_lift_subject()) > NSMidX(shown), @"held on the other one, that one comes away");
        picture(shots, @"lift-5-bear", big, 3);
        send_event(mouse(NSEventTypeLeftMouseUp, on(BEAR)));
        key(@"s", 1);
        expect(until(30, ^{ return (BOOL)(vlad_lift_current() == nil); }), @"S searches it");
        CGImageRef found = opened([board dataForType:NSPasteboardTypePNG]);
        expect(found && alpha_at(found, 0, 0) == 0, @"the cut goes to the clipboard, see-through");
        if (found) CGImageRelease(found);
        expect([vlad_lift_opened() isEqualToString:@"https://images.google.com/"], @"the page of Google Images is asked for, with nothing on the address");
        expect([vlad_lift_toasted() containsString:@"⌘V"], @"and it says to paste it there");

        // From a picture in memory, with no file.
        press(small, nil, FOX);
        expect(resolved() && said(VLAD_LIFT_UP), @"a picture in memory is lifted as well");
        send_event(mouse(NSEventTypeLeftMouseUp, on(FOX)));
        send_event(typed(@"\e", 53, 0));
        expect(!vlad_lift_current() && !vlad_lift_card() && !vlad_lift_stage() && said(VLAD_LIFT_DONE) && !vlad_lifting(), @"Escape puts it back");

        press(NULL, file, FOX);
        expect(resolved(), @"lifted once more");
        send_event(mouse(NSEventTypeLeftMouseUp, on(FOX)));
        expect(send_event(mouse(NSEventTypeLeftMouseDown, NSMakePoint(NSMinX(screen) + 2, NSMinY(screen) + 2))) && !vlad_lift_current(), @"a press elsewhere puts it back, and does nothing else");

        // What is not a held press stays what it was.
        press(NULL, file, FIELD);
        expect(resolved() && said(VLAD_LIFT_OFF) && !vlad_lift_current() && !vlad_lift_stage(), @"held where there is nothing, nothing happens");
        expect(!send_event(mouse(NSEventTypeLeftMouseUp, on(FIELD))), @"and the release is still the picture's");

        press(NULL, file, FOX);
        NSPoint away = on(FOX);
        away.x += 3;
        expect(!send_event(mouse(NSEventTypeLeftMouseDragged, away)) && vlad_lift_current(), @"a tremble of the hand is not moving");
        away.x += 4;
        expect(!send_event(mouse(NSEventTypeLeftMouseDragged, away)) && !vlad_lift_current() && said(VLAD_LIFT_OFF), @"moving before it lifts leaves the drag to the picture");
        wait_for(0.8);
        expect(!vlad_lift_stage() && !said(VLAD_LIFT_UP), @"and nothing comes away later");

        press(NULL, file, FOX);
        wait_for(0.1);
        expect(!send_event(mouse(NSEventTypeLeftMouseUp, on(FOX))) && said(VLAD_LIFT_OFF), @"a short click stays a click");
        press(NULL, file, FOX);
        send_event(typed(@" ", 49, 0));
        expect(!vlad_lift_current(), @"a key pressed meanwhile gives it up");
        press(NULL, file, CGPointMake(1.2, 0.5));
        expect(!vlad_lift_current(), @"a press off the picture is not looked at");

        // Dragged out once it is up.
        press(NULL, file, FOX);
        expect(resolved() && said(VLAD_LIFT_UP), @"lifted to be dragged");
        NSPoint moved = on(FOX);
        moved.x += 30;
        expect(send_event(mouse(NSEventTypeLeftMouseDragged, moved)), @"the drag is lift's now");
        NSPasteboardItem *item = vlad_lift_carried();
        NSPasteboard *carried = [NSPasteboard pasteboardWithUniqueName];
        [carried clearContents];
        [carried writeObjects:@[item]];
        NSData *dragged = [carried dataForType:NSPasteboardTypePNG];
        CGImageRef got = opened(dragged);
        expect(got && alpha_at(got, 0, 0) == 0 && CGImageGetWidth(got) > 1000, @"it leaves as a see-through PNG at full size");
        NSURL *link = [NSURL URLWithString:[carried stringForType:NSPasteboardTypeFileURL] ?: @""];
        expect(link.isFileURL && [[NSData dataWithContentsOfURL:link] isEqualToData:dragged], @"and as a file of it, for the Finder");
        if (got) CGImageRelease(got);
        [carried releaseGlobally];

        expect(said(VLAD_LIFT_DRAGGED) && [heard.lastObject intValue] == VLAD_LIFT_DONE, @"who holds the picture hears it leave, and then that it is over");

        // A collage, where all of it stands out as one.
        CGImageRef many = collage();
        NSString *album = write_jpeg(many, [work stringByAppendingPathComponent:@"collage.jpg"]);
        int apart = 0;
        for (int i = 0; i < ACROSS * DOWN; i++) {
            CGPoint at = CGPointMake(AIR + (1 - 2 * AIR) * (i % ACROSS + 0.5) / ACROSS, AIR + (1 - 2 * AIR) * (i / ACROSS + 0.52) / DOWN);
            press(NULL, album, at);
            if (!resolved() || !said(VLAD_LIFT_UP)) continue;
            NSRect one = vlad_lift_subject();
            apart += one.size.width < shown.size.width / ACROSS && one.size.height < shown.size.height / DOWN;
            if (!i) picture(shots, @"lift-9-collage", many, 3);
            send_event(mouse(NSEventTypeLeftMouseUp, on(at)));
            if (i) {
                key(@"\e", 53);
                continue;
            }
            key(@"c", 8);
            until(30, ^{ return (BOOL)(vlad_lift_current() == nil); });
            CGImageRef cut = opened([board dataForType:NSPasteboardTypePNG]);
            // Drawn 230 wide and 450 tall.
            size_t w = cut ? CGImageGetWidth(cut) : 0, h = cut ? CGImageGetHeight(cut) : 0;
            expect(w > 180 && w < 300 && h > 380 && h < 520 && alpha_at(cut, 0, 0) == 0, [NSString stringWithFormat:@"of a collage, only what was held is copied (%zu × %zu)", w, h]);
            if (cut) CGImageRelease(cut);
        }
        printf("     %d of %d of a collage apart\n", apart, ACROSS * DOWN);
        expect(apart >= ACROSS * DOWN - 1, @"what is held in a collage comes away, and not all of it");
        CGImageRelease(many);

        // A small photo on a whole screen of text, where nothing stands out as a whole.
        CGImageRef page = screenful(small);
        press(page, nil, ON_PAGE);
        expect(resolved() && said(VLAD_LIFT_UP), @"a small photo on a screen is lifted too");
        NSRect there = NSMakeRect(NSMinX(shown) + PHOTO.origin.x * shown.size.width, NSMaxY(shown) - CGRectGetMaxY(PHOTO) * shown.size.height,
            PHOTO.size.width * shown.size.width, PHOTO.size.height * shown.size.height);
        expect(NSContainsRect(NSInsetRect(there, -4, -4), vlad_lift_subject()), @"and it is drawn where the photo is");
        picture(shots, @"lift-8-page", page, 3);
        send_event(mouse(NSEventTypeLeftMouseUp, on(ON_PAGE)));
        key(@"c", 8);
        expect(until(30, ^{ return (BOOL)(vlad_lift_current() == nil); }) && said(VLAD_LIFT_TAKEN), @"its sticker is copied, and who holds the picture hears it");
        CGImageRef part = opened([board dataForType:NSPasteboardTypePNG]);
        double across = part ? CGImageGetWidth(part) : 0, whole = PHOTO.size.width * CGImageGetWidth(page);
        expect(part && alpha_at(part, 0, 0) == 0 && across > 0.25 * whole && across < 0.6 * whole, @"with only the subject, of the pixels of the screen");
        if (part) CGImageRelease(part);
        press(page, nil, CGPointMake(0.2, 0.5));
        expect(resolved() && said(VLAD_LIFT_OFF), @"held on the text, nothing happens");
        frozen(page);
        hanging(small);
        CGImageRelease(page);

        // Without holding, as the menu and VoiceOver do.
        [heard removeAllObjects];
        vlad_lift_show(NULL, file, shown, 8, window, ^(VladLiftSaid what) { [heard addObject:@(what)]; });
        expect(until(20, ^{ return (BOOL)(vlad_lift_card() != nil); }) && said(VLAD_LIFT_UP), @"asked for, the largest subject comes with its card");
        key(@"d", 2);
        expect(until(30, ^{ return said(VLAD_LIFT_SAVING); }) && said(VLAD_LIFT_DONE), @"D saves it: the host is told to step aside");
        NSString *flat = nil;
        {
            CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef c = CGBitmapContextCreate(NULL, 600, 400, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
            CGColorSpaceRelease(space);
            CGContextSetRGBFillColor(c, 0.5, 0.6, 0.8, 1);
            CGContextFillRect(c, CGRectMake(0, 0, 600, 400));
            CGImageRef image = CGBitmapContextCreateImage(c);
            flat = write_jpeg(image, [work stringByAppendingPathComponent:@"flat.jpg"]);
            CGImageRelease(image);
            CGContextRelease(c);
        }
        [heard removeAllObjects];
        vlad_lift_show(NULL, flat, shown, 8, window, ^(VladLiftSaid what) { [heard addObject:@(what)]; });
        expect(until(20, ^{ return (BOOL)(vlad_lift_current() == nil); }) && [vlad_lift_toasted() isEqualToString:@"No subject found"], @"asked for where there is none, it says so");

        // In Spanish, with less motion and more contrast.
        vlad_tongue(1);
        vlad_lift_unseen(1, 1, 1);
        vlad_lift_show(NULL, file, shown, 8, window, ^(VladLiftSaid what) {});
        expect(until(20, ^{ return (BOOL)(vlad_lift_card() != nil); }), @"with less motion it lifts too");
        names = [NSMutableArray array];
        for (NSView *one in vlad_lift_card().contentView.subviews) if (one.isAccessibilityElement) [names addObject:one.accessibilityLabel];
        expect([names isEqualToArray:@[@"Copiar sticker", @"Buscar imagen", @"Guardar…"]], @"in Spanish");
        NSRect still = vlad_lift_subject();
        picture(shots, @"lift-6-calm-es", big, 0.1);
        vlad_lift_end();
        vlad_lift_unseen(0, 0, 0);
        vlad_lift_show(NULL, file, shown, 8, window, ^(VladLiftSaid what) {});
        until(20, ^{ return (BOOL)(vlad_lift_card() != nil); });
        expect(vlad_lift_subject().size.width > still.size.width * 1.02, @"it grows only where motion is welcome");
        picture(shots, @"lift-7-card-es", big, 3);
        vlad_lift_end();
        vlad_tongue(0);

        // How long it takes, warm: from the press to the subject, away from the
        // 350 ms it is held.
        double best = 1e9;
        for (int i = 0; i < 4; i++) {
            from = CACurrentMediaTime();
            vlad_lift_show(NULL, file, shown, 8, window, ^(VladLiftSaid what) {});
            until(20, ^{ return (BOOL)(vlad_lift_card() != nil); });
            best = MIN(best, CACurrentMediaTime() - from);
            vlad_lift_end();
        }
        printf("     finding the subject of a 12 MP photo, warm: %.0f ms\n", best * 1000);

        // Nothing of it is kept.
        __weak id held = nil;
        @autoreleasepool {
            press(NULL, file, FOX);
            resolved();
            held = vlad_lift_current();
            send_event(mouse(NSEventTypeLeftMouseUp, on(FOX)));
            vlad_lift_end();
        }
        wait_for(0.6);
        expect(!held && !vlad_lift_current(), @"put back, nothing of it is kept");
        double start = footprint(NO);
        for (int i = 0; i < 12; i++) @autoreleasepool {
            press(NULL, file, i % 2 ? FOX : BEAR);
            resolved();
            send_event(mouse(NSEventTypeLeftMouseUp, on(i % 2 ? FOX : BEAR)));
            vlad_lift_end();
            wait_for(0.05);
        }
        wait_for(1.5);
        double grown = footprint(NO) - start;
        printf("     memory after 12 lifts: %+.0f MB\n", grown);
        expect(grown < 80, @"nor does it pile up");
        CGImageRelease(big);
        CGImageRelease(small);

        // A 48 MP photo: the main thread goes on while it is cut.
        NSString *huge = nil;
        @autoreleasepool {
            CGImageRef image = two(8064, 6048);
            huge = write_jpeg(image, [work stringByAppendingPathComponent:@"huge.jpg"]);
            CGImageRelease(image);
        }
        wait_for(1);
        printf("     before the 48 MP photo: %.0f MB, at most %.0f MB so far\n", footprint(NO), footprint(YES));
        __block CFTimeInterval last = CACurrentMediaTime();
        __block double stall = 0;
        NSTimer *beat = [NSTimer scheduledTimerWithTimeInterval:0.008 repeats:YES block:^(NSTimer *t) {
            stall = MAX(stall, CACurrentMediaTime() - last);
            last = CACurrentMediaTime();
        }];
        from = CACurrentMediaTime();
        last = from;
        press(NULL, huge, FOX);
        expect(resolved() && said(VLAD_LIFT_UP), @"a 48 MP photo lifts");
        printf("     48 MP: lifted in %.0f ms", (CACurrentMediaTime() - from) * 1000);
        send_event(mouse(NSEventTypeLeftMouseUp, on(FOX)));
        from = CACurrentMediaTime();
        key(@"c", 8);
        until(60, ^{ return (BOOL)(vlad_lift_current() == nil); });
        printf(", copied in %.0f ms; longest the main thread stood: %.0f ms; most memory: %.0f MB\n",
            (CACurrentMediaTime() - from) * 1000, stall * 1000, footprint(YES));
        [beat invalidate];
        CGImageRef full = opened([board dataForType:NSPasteboardTypePNG]);
        expect(full && CGImageGetWidth(full) > 2000, @"and is copied at its real size");
        if (full) CGImageRelease(full);

        // The preview of the history, through what Blood calls.
        NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSInsetRect(shown, -40, -40) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        panel.releasedWhenClosed = NO;
        uint64_t news[3];
        while (vlad_heard(news, 3)) {}
        float place[4] = {40, 40, 640, 480};
        NSData *path = [file dataUsingEncoding:NSUTF8StringEncoding];
        expect(vlad_lift_zone(path.bytes, path.length, place, 4, 1) == 1, @"the image of the preview is watched");
        NSMutableArray *told = [NSMutableArray array];
        BOOL lifted = until(20, ^{
            uint64_t n[3];
            while (vlad_heard(n, 3)) if (n[0] == VLAD_LIFT) [told addObject:@(n[1])];
            return (BOOL)(vlad_lift_card() != nil);
        });
        expect(lifted && [told containsObject:@(VLAD_LIFT_UP)], @"Blood hears that its subject came away");
        vlad_lift_zone(NULL, 0, NULL, 0, 0);
        while (vlad_heard(news, 3)) if (news[0] == VLAD_LIFT) [told addObject:@(news[1])];
        expect(!vlad_lift_current() && [told containsObject:@(VLAD_LIFT_DONE)], @"and that it went back when the preview closes");

        [board releaseGlobally];
        printf("%s\n", failures ? "lift: FAILED" : "lift: all ok");
        return failures != 0;
    }
}
