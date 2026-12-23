// Receiving files on the island. Blood does not: its view is made to, without
// touching what it does with the pointer.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

#import "vlad.h"

// How far outside the glass a drop still counts.
static const CGFloat REACH = 12;

// Whether a point of the screen is on the island. The checks put their own.
BOOL (*vlad_land_inside)(NSPoint, CGFloat) = vlad_over;

static BOOL vlad_hovering;

static void vlad_hover(BOOL on) {
    if (on == vlad_hovering) return;
    vlad_hovering = on;
    vlad_tell(VLAD_DROP_OVER, on, 0);
}

static BOOL vlad_welcomes(NSView *view, id<NSDraggingInfo> info) {
    // A card of Vlad's own dropped back on it does nothing.
    if (info.draggingSource) return NO;
    if (![info.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
            options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}]) return NO;
    NSPoint at = info.draggingLocation;
    if (view.window) at = [view.window convertPointToScreen:at];
    return vlad_land_inside(at, REACH);
}

static NSDragOperation vlad_drag_at(NSView *self, SEL _cmd, id<NSDraggingInfo> info) {
    BOOL ours = vlad_welcomes(self, info);
    vlad_hover(ours);
    // The empty part of the window lets the drag through, as it does clicks.
    if (!ours && !info.draggingSource) self.window.ignoresMouseEvents = YES;
    return ours ? NSDragOperationCopy : NSDragOperationNone;
}

static void vlad_drag_left(NSView *self, SEL _cmd, id<NSDraggingInfo> info) { vlad_hover(NO); }

static BOOL vlad_drag_wants(NSView *self, SEL _cmd, id<NSDraggingInfo> info) { return vlad_welcomes(self, info); }

static BOOL vlad_drag_dropped(NSView *self, SEL _cmd, id<NSDraggingInfo> info) {
    if (!vlad_welcomes(self, info)) return NO;
    NSArray<NSURL *> *urls = [info.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSString *path = url.filePathURL.path;
        if (path) [paths addObject:path];
    }
    if (!paths.count) return NO;
    vlad_hovering = NO;
    vlad_select_files(paths);
    vlad_tell(VLAD_DROPPED, paths.count, 0);
    return YES;
}

// Makes a view a place to drop files: a subclass of its own class, made on the
// spot, so that nothing else of that class changes.
void vlad_land_on(NSView *view) {
    Class was = object_getClass(view);
    const char *name = [NSString stringWithFormat:@"VladLanding_%s", class_getName(was)].UTF8String;
    Class made = objc_getClass(name);
    if (!made) {
        made = objc_allocateClassPair(was, name, 0);
        if (!made) return;
        class_addMethod(made, @selector(draggingEntered:), (IMP)vlad_drag_at, "Q@:@");
        class_addMethod(made, @selector(draggingUpdated:), (IMP)vlad_drag_at, "Q@:@");
        class_addMethod(made, @selector(draggingExited:), (IMP)vlad_drag_left, "v@:@");
        class_addMethod(made, @selector(draggingEnded:), (IMP)vlad_drag_left, "v@:@");
        class_addMethod(made, @selector(prepareForDragOperation:), (IMP)vlad_drag_wants, "c@:@");
        class_addMethod(made, @selector(performDragOperation:), (IMP)vlad_drag_dropped, "c@:@");
        objc_registerClassPair(made);
    }
    object_setClass(view, made);
    [view registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
}

// The window ignores the pointer away from the glass, and a button held keeps
// it as it was: while files are carried anywhere, it is told when they are over
// the island. Only drags of other apps arrive here, and nothing runs otherwise.
static void vlad_follow_drags(void) {
    static id monitor;
    if (monitor) return;
    NSPasteboard *carried = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag];
    __block NSInteger before = carried.changeCount, seen = -1;
    __block BOOL files = NO;
    monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseDragged
        handler:^(NSEvent *e) {
        NSInteger now = carried.changeCount;
        if (e.type == NSEventTypeLeftMouseDown) { before = now; return; }
        // The same count: a window or a selection being dragged.
        if (now == before) return;
        if (now != seen) {
            seen = now;
            files = [carried.types containsObject:NSPasteboardTypeFileURL];
        }
        if (files) vlad_panel().ignoresMouseEvents = !vlad_land_inside(NSEvent.mouseLocation, REACH);
    }];
}

uint64_t vlad_drop_ready(void) {
    NSView *root = vlad_panel().contentView;
    if (!root) return 0;
    vlad_land_on(root);
    vlad_follow_drags();
    return 1;
}
