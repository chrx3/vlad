// Pictures of the screen: an area or a window, all of it, or the text in an
// area. The system's own tool takes them, with its crosshair; what comes out
// goes to the clipboard and to the history like any other copy.
#import "vlad.h"

// How one ended. One given up says nothing.
enum { DONE = 1, NO_TEXT = 2, NOT_ALLOWED = 3, FAILED = 4 };

static void shot_said(uint64_t how) {
    if (how != DONE) NSBeep();
    vlad_tell(VLAD_SHOT, how, 0);
}

// What the tool is told; nil for what is not one of the three. Without its
// sound, as the island answers; without the shadow of a window, which would be
// a wide clear border.
NSArray<NSString *> *vlad_shot_args(NSString *what, NSString *file) {
    if ([what isEqualToString:@"area"] || [what isEqualToString:@"words"]) return @[@"-x", @"-o", @"-i", file];
    if (![what isEqualToString:@"screen"]) return nil;
    // The one with the pointer, counted from the top left of the first.
    NSRect frame = NSScreen.screens.firstObject.frame;
    CGFloat top = NSMaxY(frame);
    for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSEvent.mouseLocation, s.frame)) frame = s.frame;
    return @[@"-x", @"-R", [NSString stringWithFormat:@"%g,%g,%g,%g", frame.origin.x, top - NSMaxY(frame), frame.size.width, frame.size.height], file];
}

static void shot_taken(NSString *what, NSString *file, NSInteger asked) {
    NSData *png = [NSData dataWithContentsOfFile:file];
    // Given up with Esc: there is no file.
    if (!png.length) return;
    if (![what isEqualToString:@"words"]) {
        [NSFileManager.defaultManager removeItemAtPath:file error:nil];
        vlad_keep_shot(png);
        shot_said(DONE);
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSString *text = vlad_ocr(file);
            [NSFileManager.defaultManager removeItemAtPath:file error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (text.length) vlad_keep_text(text, asked);
                shot_said(!text ? FAILED : text.length ? DONE : NO_TEXT);
            });
        }
    });
}

// One at a time. 0 if it is not one of them or there is one under way.
uint64_t vlad_shoot(NSString *what) {
    static BOOL busy;
    NSString *name = [NSString stringWithFormat:@"vlad-%@.png", NSUUID.UUID.UUIDString];
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
    if (busy || !vlad_shot_args(what, file)) return 0;
    if (!vlad_sees_screen()) {
        vlad_ask_screen();
        shot_said(NOT_ALLOWED);
        return 1;
    }
    busy = YES;
    NSInteger asked = vlad_changes();
    // The panel leaves first, or it would be in the picture.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        NSTask *task = [NSTask new];
        task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
        task.arguments = vlad_shot_args(what, file);
        task.terminationHandler = ^(NSTask *over) {
            dispatch_async(dispatch_get_main_queue(), ^{
                busy = NO;
                shot_taken(what, file, asked);
            });
        };
        if (![task launchAndReturnError:nil]) {
            busy = NO;
            shot_said(FAILED);
        }
    });
    return 1;
}
