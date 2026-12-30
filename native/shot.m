// Pictures of the screen: an area or a window, all of it, or the text in an
// area. What goes in is chosen in pick.m and the system's own tool takes it;
// what comes out goes to the clipboard and to the history like any other copy,
// and hangs from the notch for a while (catch.m).
#import "vlad.h"

static void shot_said(uint64_t how) {
    if (how != VLAD_SHOT_DONE && how != VLAD_SHOT_HELD) NSBeep();
    vlad_tell(VLAD_SHOT, how, 0);
}

// Without its sound, as the island answers; without the shadow of a window,
// which would be a wide clear border. As a TIFF: packing a whole screen as a PNG
// and unpacking it takes ten times as long, and nothing would show meanwhile.
NSArray<NSString *> *vlad_shot_args(NSRect r, uint32_t window, NSString *file) {
    if (window) return @[@"-x", @"-t", @"tiff", @"-o", [NSString stringWithFormat:@"-l%u", window], file];
    // Counted from the top left of the first screen.
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
    return @[@"-x", @"-t", @"tiff", @"-R", [NSString stringWithFormat:@"%g,%g,%g,%g", r.origin.x, top - NSMaxY(r), r.size.width, r.size.height], file];
}

// Its copy, and then its flight from where it was, from the bottom left.
void vlad_shot_keep(NSData *png, NSRect from) {
    uint64_t stamp = vlad_keep_shot(png);
    CGImageRef image = CGImageRetain([[NSBitmapImageRep alloc] initWithData:png].CGImage);
    uint64_t one = vlad_catch(image, from, YES);
    vlad_catch_file(one, png, stamp);
    shot_said(one ? VLAD_SHOT_HELD : VLAD_SHOT_DONE);
    CGImageRelease(image);
}

BOOL vlad_shot_read(NSString *file, void (^seen)(CGImageRef light), void (^kept)(NSData *png)) {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], NULL);
    CGImageRef image = from ? CGImageSourceCreateImageAtIndex(from, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES}) : NULL;
    NSDictionary *about = image ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL)) : nil;
    if (from) CFRelease(from);
    if (!image) return NO;
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    double k = MIN(1, (double)VLAD_FLIES / MAX(w, h));
    w = MAX(1, round(w * k)), h = MAX(1, round(h * k));
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef on = CGBitmapContextCreate(NULL, w, h, 8, 0, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colours);
    if (on) CGContextDrawImage(on, CGRectMake(0, 0, w, h), image);
    CGImageRef light = on ? CGBitmapContextCreateImage(on) : NULL;
    CGContextRelease(on);
    seen(light);
    CGImageRelease(light);
    kept(vlad_picture_png(image, [about[(id)kCGImagePropertyDPIWidth] doubleValue]));
    CGImageRelease(image);
    return YES;
}

// It flies first, which is what is looked at, and its copy comes a moment later:
// until then there is nothing to drag. "over" is once it is seen, or never will be.
static void shot_fly(NSString *file, NSRect r, void (^over)(void)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        @autoreleasepool {
            // Only touched in the main thread.
            __block uint64_t one = 0;
            BOOL there = vlad_shot_read(file, ^(CGImageRef light) {
                CGImageRetain(light);
                dispatch_async(dispatch_get_main_queue(), ^{
                    one = vlad_catch(light, r, YES);
                    CGImageRelease(light);
                    shot_said(one ? VLAD_SHOT_HELD : VLAD_SHOT_DONE);
                    over();
                });
            }, ^(NSData *png) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (png) vlad_catch_file(one, png, vlad_keep_shot(png));
                    else shot_said(VLAD_SHOT_FAILED);
                });
            });
            [NSFileManager.defaultManager removeItemAtPath:file error:nil];
            if (there) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                shot_said(VLAD_SHOT_FAILED);
                over();
            });
        }
    });
}

static void shot_taken(NSString *what, NSString *file, NSInteger asked, NSRect r, void (^over)(void)) {
    if (![what isEqualToString:@"words"]) {
        shot_fly(file, r, over);
        return;
    }
    over();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSString *text = vlad_ocr(file);
            [NSFileManager.defaultManager removeItemAtPath:file error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (text.length) vlad_keep_text(text, asked);
                shot_said(!text ? VLAD_SHOT_FAILED : text.length ? VLAD_SHOT_DONE : VLAD_SHOT_NO_TEXT);
            });
        }
    });
}

static BOOL shot_busy;
// More than the tool ever takes, in seconds: past it, it is stuck, and nothing
// else could be chosen until it ended.
static const double SHOT_MOST = 8;

// Takes a picture. "over" gets its file, which is its to delete; if it could not
// be taken there is nothing there.
void vlad_shot_into(NSRect r, uint32_t window, void (^over)(NSString *file)) {
    NSString *name = [NSString stringWithFormat:@"vlad-%@.tiff", NSUUID.UUID.UUIDString];
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
    task.arguments = vlad_shot_args(r, window, file);
    task.terminationHandler = ^(NSTask *done) { dispatch_async(dispatch_get_main_queue(), ^{ over(file); }); };
    if (![task launchAndReturnError:nil]) {
        over(file);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(SHOT_MOST * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (task.running) [task terminate]; });
}

static void shot_take(NSString *what, NSRect r, uint32_t window, NSInteger asked) {
    vlad_shot_into(r, window, ^(NSString *file) {
        shot_taken(what, file, asked, r, ^{
            shot_busy = NO;
            // Its frame stays until the picture is over it, or it would blink.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (!shot_busy) vlad_pick_end(); });
        });
    });
}

// As far as one scrolls it. What flies is what was seen first, and what is copied, all.
static BOOL shot_long(NSRect r) {
    vlad_pick_through();
    return vlad_long(r, ^(CGImageRef whole, CGImageRef first, CGFloat scale) {
        shot_busy = NO;
        if (!whole) {
            vlad_pick_end();
            return;
        }
        uint64_t one = vlad_catch(first, r, YES);
        shot_said(one ? VLAD_SHOT_HELD : VLAD_SHOT_DONE);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (!shot_busy) vlad_pick_end(); });
        CGImageRetain(whole);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSData *png = vlad_picture_png(whole, 72 * scale);
            CGImageRelease(whole);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (png) vlad_catch_file(one, png, vlad_keep_shot(png));
                else shot_said(VLAD_SHOT_FAILED);
            });
        });
    });
}

// One at a time. 0 if it is not one of them or there is one under way.
uint64_t vlad_shoot(NSString *what) {
    BOOL whole = [what isEqualToString:@"screen"], tall = [what isEqualToString:@"long"];
    // The shortcut ends a long one, as it does others.
    if (vlad_long_on()) {
        vlad_long_end(YES);
        return 1;
    }
    if (shot_busy || (!whole && !tall && ![what isEqualToString:@"area"] && ![what isEqualToString:@"words"])) return 0;
    if (!vlad_sees_screen()) {
        vlad_ask_screen();
        shot_said(VLAD_SHOT_NOT_ALLOWED);
        return 1;
    }
    shot_busy = YES;
    vlad_circle_end();
    // The last one would be in the way of this one.
    vlad_catch_off();
    vlad_catch_ready();
    NSInteger asked = vlad_changes();
    CFTimeInterval began = CACurrentMediaTime();
    void (^take)(NSRect, uint32_t) = ^(NSRect r, uint32_t window) {
        // The panel leaves first, or it would be in the picture; and so does the
        // dye of what was chosen, which takes a frame or two.
        double wait = MAX(0.06, 0.5 - (CACurrentMediaTime() - began));
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ shot_take(what, r, window, asked); });
    };
    if (whole) {
        // The one with the pointer.
        NSRect frame = NSScreen.screens.firstObject.frame;
        for (NSScreen *s in NSScreen.screens) if (NSMouseInRect(NSEvent.mouseLocation, s.frame, NO)) frame = s.frame;
        take(frame, 0);
        return 1;
    }
    void (^chosen)(NSRect, uint32_t) = ^(NSRect r, uint32_t window) {
        // Given up: it says nothing. Where no window is there is nothing to scroll.
        if (!NSIsEmptyRect(r)) {
            if (!vlad_picked_long() || !shot_long(r)) take(r, window);
            return;
        }
        shot_busy = NO;
        vlad_pick_end();
    };
    if (tall) vlad_pick_long(chosen);
    else vlad_pick([what isEqualToString:@"words"], chosen);
    return 1;
}
