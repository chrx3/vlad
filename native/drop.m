// Receiving files on the island. Blood does not: its view is made to, without
// touching what it does with the pointer.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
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

static NSDictionary *vlad_only_files(void) { return @{NSPasteboardURLReadingFileURLsOnlyKey: @YES}; }

static NSArray<NSPasteboardType> *vlad_pictures(void) {
    return @[NSPasteboardTypePNG, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, NSPasteboardTypeTIFF];
}

// A picture carried with no file of its own, as from a web page. A spreadsheet
// adds one to its text, and there the text is what is carried.
static NSPasteboardType vlad_loose_picture(NSPasteboard *board) {
    NSPasteboardType type = [board availableTypeFromArray:vlad_pictures()];
    if (!type) return nil;
    NSString *text = [[board stringForType:NSPasteboardTypeString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL address = [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound
        && ([text hasPrefix:@"http"] || [text hasPrefix:@"data:"] || [text hasPrefix:@"file:"]);
    return !text.length || address ? type : nil;
}

// Files, those an app promises to write where it is told (Photos, Mail, the
// browsers) and pictures with no file.
static BOOL vlad_takes(NSPasteboard *board) {
    return [board canReadObjectForClasses:@[NSURL.class] options:vlad_only_files()]
        || [board canReadObjectForClasses:@[NSFilePromiseReceiver.class] options:nil] || vlad_loose_picture(board);
}

// Whether something Vlad takes is being carried: what the pasteboard of drags
// holds has changed since the button was last let go. "settled" is what it said
// then, and not when it was pressed: Vlad may hear of that press late, with the
// drag already begun. What is carried can be written down a little after the
// change, so a no is asked again.
BOOL vlad_carries(NSPasteboard *board, NSInteger settled) {
    static NSInteger known = -1;
    static NSString *whose;
    NSInteger now = board.changeCount;
    if (now == settled) return NO;
    if (now == known && [whose isEqualToString:board.name]) return YES;
    if (!vlad_takes(board)) return NO;
    known = now;
    whose = board.name;
    return YES;
}

static BOOL vlad_welcomes(NSView *view, id<NSDraggingInfo> info) {
    // A card of Vlad's own dropped back on it does nothing; a picture of the screen
    // that hung from it does.
    if (info.draggingSource && !vlad_stage_takes()) return NO;
    if (!vlad_takes(info.draggingPasteboard)) return NO;
    NSPoint at = info.draggingLocation;
    if (view.window) at = [view.window convertPointToScreen:at];
    return vlad_land_inside(at, REACH);
}

static NSDragOperation vlad_drag_at(NSView *self, SEL _cmd, id<NSDraggingInfo> info) {
    BOOL ours = vlad_welcomes(self, info);
    if (!info.draggingSource) vlad_hover(ours);
    // The empty part of the window lets the drag through, as it does clicks.
    if (!ours && !info.draggingSource) self.window.ignoresMouseEvents = YES;
    return ours ? NSDragOperationCopy : NSDragOperationNone;
}

static void vlad_drag_left(NSView *self, SEL _cmd, id<NSDraggingInfo> info) { vlad_hover(NO); }

static BOOL vlad_drag_wants(NSView *self, SEL _cmd, id<NSDraggingInfo> info) { return vlad_welcomes(self, info); }

// A folder of its own, that only this user can read. The system empties it.
static NSString *vlad_loose_folder(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"vlad-soltado-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    return [NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700} error:nil] ? path : nil;
}

static BOOL vlad_drop_picture(NSData *data, NSPasteboardType type) {
    NSString *folder = data.length ? vlad_loose_folder() : nil;
    if (!folder) return NO;
    NSString *name = [vlad_say(@"Image", @"Imagen") stringByAppendingPathExtension:[UTType typeWithIdentifier:type].preferredFilenameExtension ?: @"png"];
    NSString *path = [folder stringByAppendingPathComponent:name];
    if (![data writeToFile:path options:NSDataWritingAtomic error:nil]) return NO;
    vlad_select_loose(@[path]);
    vlad_tell(VLAD_DROPPED, 1, 0);
    return YES;
}

// Asks for what was promised, which may take a while to come. If none of it
// does, the picture that came with it stands in for it.
static BOOL vlad_drop_promised(NSArray<NSFilePromiseReceiver *> *promised, NSData *picture, NSPasteboardType type) {
    NSString *folder = vlad_loose_folder();
    if (!folder) return NO;
    static NSOperationQueue *queue;
    if (!queue) queue = [NSOperationQueue new];
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    __block NSUInteger left = 0;
    for (NSFilePromiseReceiver *one in promised) {
        [one receivePromisedFilesAtDestination:[NSURL fileURLWithPath:folder] options:@{} operationQueue:queue reader:^(NSURL *url, NSError *error) {
            NSString *path = error ? nil : url.path;
            // Never before all of them are counted, below.
            dispatch_async(dispatch_get_main_queue(), ^{
                if (path) [paths addObject:path];
                if (--left) return;
                if (paths.count) {
                    vlad_select_loose(paths);
                    vlad_tell(VLAD_DROPPED, paths.count, 0);
                } else if (!vlad_drop_picture(picture, type)) {
                    NSBeep();
                }
            });
        }];
        left += MAX(one.fileNames.count, 1u);
    }
    return YES;
}

static BOOL vlad_drag_dropped(NSView *self, SEL _cmd, id<NSDraggingInfo> info) {
    if (!vlad_welcomes(self, info)) return NO;
    NSArray<NSURL *> *urls = [info.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:vlad_only_files()];
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSString *path = url.filePathURL.path;
        if (path) [paths addObject:path];
    }
    if (!paths.count) {
        NSPasteboard *board = info.draggingPasteboard;
        NSPasteboardType type = vlad_loose_picture(board);
        NSData *picture = type ? [board dataForType:type] : nil;
        NSArray *promised = [board readObjectsForClasses:@[NSFilePromiseReceiver.class] options:nil];
        return promised.count ? vlad_drop_promised(promised, picture, type) : vlad_drop_picture(picture, type);
    }
    vlad_hovering = NO;
    if (info.draggingSource) {
        // Its file is in a folder of Vlad's, not in one of the person's.
        vlad_select_loose(paths);
        vlad_stage_dropped();
    } else {
        vlad_select_files(paths);
    }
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
    [view registerForDraggedTypes:[[@[NSPasteboardTypeFileURL] arrayByAddingObjectsFromArray:NSFilePromiseReceiver.readableDraggedTypes]
        arrayByAddingObjectsFromArray:vlad_pictures()]];
}

// The window ignores the pointer away from the glass, and a button held keeps
// it as it was: while files are carried anywhere, it is told when they are over
// the island. Only drags of other apps arrive here, and nothing runs otherwise.
static void vlad_follow_drags(void) {
    static id monitor;
    if (monitor) return;
    NSPasteboard *carried = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag];
    __block NSInteger settled = carried.changeCount;
    monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged
        handler:^(NSEvent *e) {
        if (e.type == NSEventTypeLeftMouseUp) { settled = carried.changeCount; return; }
        // The same count: a window or a selection being dragged.
        if (carried.changeCount == settled) return;
        BOOL near = vlad_land_inside(NSEvent.mouseLocation, REACH);
        // What it is only matters here.
        if (near && !vlad_carries(carried, settled)) return;
        if (vlad_panel().ignoresMouseEvents == near) vlad_panel().ignoresMouseEvents = !near;
    }];
}

uint64_t vlad_drop_ready(void) {
    NSView *root = vlad_panel().contentView;
    if (!root) return 0;
    vlad_land_on(root);
    vlad_follow_drags();
    return 1;
}
