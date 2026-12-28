// Taking a card out of the island: what goes on the drag pasteboard, the image
// under the pointer and the session itself. Also what this side has to tell
// Blood, over the same descriptor that announces copies.
#import <AppKit/AppKit.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#import "vlad.h"

// ---- news for Blood ----

static NSMutableArray<NSArray<NSNumber *> *> *vlad_news;

void vlad_tell(uint64_t what, uint64_t a, uint64_t b) {
    if (!vlad_news) vlad_news = [NSMutableArray array];
    [vlad_news addObject:@[@(what), @(a), @(b)]];
    vlad_poke();
}

uint64_t vlad_heard(uint64_t *out, size_t cap) {
    if (!out || cap < 3 || !vlad_news.count) return 0;
    for (int i = 0; i < 3; i++) out[i] = vlad_news.firstObject[i].unsignedLongLongValue;
    [vlad_news removeObjectAtIndex:0];
    return 1;
}

// Menus and drags run their own loop inside whoever calls them. They start on
// the next turn of the run loop, never in the middle of a step of Blood's.
void vlad_later(void (^what)(void)) {
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopDefaultMode, what);
    CFRunLoopWakeUp(CFRunLoopGetMain());
}

// ---- what is carried ----

// The history names its images with numbers. What leaves Vlad is a copy with a
// name worth reading: on APFS it shares its blocks, and whatever is done to it
// leaves the history alone.
NSString *vlad_named(NSString *from, NSString *to) {
    if (!from.length || !to.length) return nil;
    to = vlad_picture_named(to, [NSData dataWithContentsOfFile:from options:NSDataReadingMappedIfSafe error:nil]);
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:to.stringByDeletingLastPathComponent withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700} error:nil];
    if (![files fileExistsAtPath:to] && ![files copyItemAtPath:from toPath:to error:nil]) return nil;
    // Used today: the week before it is forgotten starts over.
    [files setAttributes:@{NSFileModificationDate: NSDate.date} ofItemAtPath:to.stringByDeletingLastPathComponent error:nil];
    return to;
}

// The items of a drag, the richest type of each first.
NSArray<NSPasteboardItem *> *vlad_items(uint64_t kind, NSString *what, NSString *named) {
    NSMutableArray<NSPasteboardItem *> *items = [NSMutableArray array];
    if (!what.length) return items;
    if (kind == VLAD_FILES) {
        for (NSString *path in [what componentsSeparatedByString:@"\n"]) {
            if (![NSFileManager.defaultManager fileExistsAtPath:path]) continue;
            NSPasteboardItem *item = [NSPasteboardItem new];
            [item setString:[NSURL fileURLWithPath:path].absoluteString forType:NSPasteboardTypeFileURL];
            [item setString:path forType:NSPasteboardTypeString];
            [items addObject:item];
        }
        // All of them gone: their paths still say something.
        if (items.count) return items;
    }
    NSPasteboardItem *item = [NSPasteboardItem new];
    if (kind == VLAD_IMAGE) {
        NSString *file = vlad_named(what, named);
        NSData *png = file ? [NSData dataWithContentsOfFile:file] : nil;
        if (!png) return items;
        [item setString:[NSURL fileURLWithPath:file].absoluteString forType:NSPasteboardTypeFileURL];
        [item setData:png forType:vlad_picture_type(vlad_picture_kind(png))];
    } else {
        if (kind == VLAD_LINK) [item setString:what forType:NSPasteboardTypeURL];
        [item setString:what forType:NSPasteboardTypeString];
    }
    [items addObject:item];
    return items;
}

// A small version of the card for under the pointer.
NSImage *vlad_drag_image(uint64_t kind, NSString *what, NSString *preview) {
    if (kind == VLAD_IMAGE) {
        NSImage *picture = [[NSImage alloc] initWithContentsOfFile:preview];
        NSImageRep *rep = picture.representations.firstObject;
        if (picture && rep.pixelsWide > 0 && rep.pixelsHigh > 0) {
            CGFloat w = rep.pixelsWide, h = rep.pixelsHigh, k = MIN(1.0, MIN(200 / w, 160 / h));
            NSSize size = NSMakeSize(MAX(round(w * k), 24), MAX(round(h * k), 24));
            return [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect all) {
                [[NSBezierPath bezierPathWithRoundedRect:all xRadius:10 yRadius:10] addClip];
                [picture drawInRect:all];
                return YES;
            }];
        }
    }
    NSString *shown = what;
    if (kind == VLAD_FILES) {
        NSArray<NSString *> *paths = [what componentsSeparatedByString:@"\n"];
        NSMutableArray *names = [NSMutableArray array];
        NSUInteger most = paths.count > 3 ? 2 : paths.count;
        for (NSUInteger i = 0; i < most; i++) [names addObject:paths[i].lastPathComponent];
        if (paths.count > most) [names addObject:[NSString stringWithFormat:vlad_say(@"and %lu more", @"y %lu más"), paths.count - most]];
        shown = [names componentsJoinedByString:@"\n"];
    }
    // Only its start can show: no point in measuring a whole file.
    shown = [shown stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (shown.length > 300) shown = [shown substringWithRange:[shown rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 300)]];
    // As one paragraph, so that it ends in an ellipsis; tabs would leave holes.
    if (kind != VLAD_FILES) {
        NSArray *words = [shown componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        shown = [[words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
    }
    if (!shown.length) shown = vlad_say(@"Blank text", @"Texto en blanco");

    NSFont *font = [NSFont systemFontOfSize:12.5];
    NSDictionary *look = @{NSFontAttributeName: font, NSForegroundColorAttributeName: NSColor.whiteColor};
    NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine;
    CGFloat lines = 3 * ceil(font.ascender - font.descender + font.leading) + 1;
    NSRect used = [shown boundingRectWithSize:NSMakeSize(178, lines) options:options attributes:look context:nil];
    NSSize text = NSMakeSize(MIN(ceil(used.size.width) + 1, 178), MIN(ceil(used.size.height), lines));
    return [NSImage imageWithSize:NSMakeSize(text.width + 22, text.height + 16) flipped:NO drawingHandler:^BOOL(NSRect all) {
        NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(all, 0.5, 0.5) xRadius:11 yRadius:11];
        [[NSColor colorWithWhite:0.1 alpha:0.92] setFill];
        [pill fill];
        [[NSColor colorWithWhite:1 alpha:0.18] setStroke];
        [pill stroke];
        [shown drawWithRect:NSMakeRect(11, 8, text.width, text.height) options:options attributes:look context:nil];
        return YES;
    }];
}

// ---- the session ----

// The last press on the panel: a session can only start from a real event.
static NSEvent *vlad_press;

@interface VladDrag : NSObject <NSDraggingSource>
@property BOOL gone;
@end

@implementation VladDrag
- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    // Copy and nothing else: the Finder must never move what it is given. Inside
    // Vlad only landing.m takes it.
    return NSDragOperationCopy;
}

// Once out of the panel it gets out of the way, to show what is behind. Blood
// does not run while the system carries something, so it is done from here.
- (void)draggingSession:(NSDraggingSession *)session movedToPoint:(NSPoint)point {
    NSPanel *panel = vlad_panel();
    if (self.gone || !panel || vlad_over(point, 24)) return;
    self.gone = YES;
    panel.ignoresMouseEvents = YES;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.18;
        panel.animator.alphaValue = 0;
    }];
}

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation {
    BOOL gone = self.gone;
    BOOL landed = vlad_landing_landed();
    vlad_tell(VLAD_DRAG_DONE, gone, 0);
    // After that, which closes the panel: a drop opens it again.
    vlad_landing_end();
    if (!gone) return;
    // Blood needs a moment to draw itself closed before it shows again.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((landed ? 0.08 : 0.3) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        vlad_panel().alphaValue = 1;
    });
}
@end

id<NSDraggingSource> vlad_drag_source(void) {
    static VladDrag *source;
    if (!source) source = [VladDrag new];
    source.gone = NO;
    return source;
}

// Starts listening for presses on the panel, and forgets the copies with names
// that drags of more than a week ago left behind: a path dropped on a terminal
// has to go on working for a while.
uint64_t vlad_drag_ready(const uint8_t *folder, size_t n) {
    @autoreleasepool {
        NSString *old = vlad_string(folder, n);
        if ([old.lastPathComponent isEqualToString:@"arrastre"] && old.pathComponents.count > 2) {
            NSFileManager *files = NSFileManager.defaultManager;
            NSDate *week = [NSDate dateWithTimeIntervalSinceNow:-7 * 24 * 3600];
            for (NSString *name in [files contentsOfDirectoryAtPath:old error:nil]) {
                NSString *path = [old stringByAppendingPathComponent:name];
                NSDate *when = [files attributesOfItemAtPath:path error:nil].fileModificationDate;
                if ([when compare:week] == NSOrderedAscending) [files removeItemAtPath:path error:nil];
            }
        }
        static id monitor;
        if (monitor) return 1;
        monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
            handler:^NSEvent *(NSEvent *e) {
                NSPanel *panel = vlad_panel();
                if (!panel || e.window != panel) return e;
                BOOL right = e.type == NSEventTypeRightMouseDown;
                if (!right) vlad_press = e;
                if (right || (e.modifierFlags & NSEventModifierFlagControl)) {
                    // From the top left, as Blood counts.
                    NSPoint p = e.locationInWindow;
                    CGFloat y = panel.frame.size.height - p.y;
                    if (p.x >= 0 && y >= 0) vlad_tell(VLAD_MENU_AT, (uint64_t)p.x, (uint64_t)y);
                }
                return right ? nil : e;
            }];
        return 1;
    }
}

// Carries a copy away. `what` is its text, address, paths or the file of its
// image; `named` and `preview` only matter to images.
uint64_t vlad_drag(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m, const uint8_t *preview, size_t k) {
    @autoreleasepool {
        NSEvent *press = vlad_press;
        NSView *root = vlad_panel().contentView;
        if (!press || !root) return 0;
        NSString *content = vlad_string(what, n);
        NSArray<NSPasteboardItem *> *items = vlad_items(kind, content, vlad_string(named, m));
        if (!items.count) return 0;
        NSImage *image = vlad_drag_image(kind, content, vlad_string(preview, k));
        vlad_later(^{
            // Already let go: a session would be left hanging on the pointer.
            if (!([NSEvent pressedMouseButtons] & 1)) {
                vlad_tell(VLAD_DRAG_DONE, 0, 0);
                return;
            }
            vlad_hold(0);
            NSPoint at = [root convertPoint:press.locationInWindow fromView:nil];
            NSSize size = image.size;
            NSRect frame = NSMakeRect(at.x - size.width / 2, at.y - size.height / 2, size.width, size.height);
            NSMutableArray<NSDraggingItem *> *carried = [NSMutableArray array];
            for (NSPasteboardItem *item in items) {
                NSDraggingItem *one = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
                [one setDraggingFrame:frame contents:carried.count ? nil : image];
                [carried addObject:one];
            }
            [root beginDraggingSessionWithItems:carried event:press source:vlad_drag_source()];
            // The copy of an image is in a folder of Vlad's, not in one of the person's.
            vlad_landing_show(items, kind == VLAD_IMAGE, nil);
        });
        return 1;
    }
}
