// The menu of a card and what only the system can do with a copy: open it, show
// it in the Finder, save it elsewhere and read the text of an image.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Vision/Vision.h>
#include <stddef.h>
#include <stdint.h>

#import "vlad.h"

@interface VladChoice : NSObject
@property NSInteger chosen;
- (void)choose:(NSMenuItem *)item;
@end
@implementation VladChoice
- (void)choose:(NSMenuItem *)item { self.chosen = item.tag; }
@end

// One line per entry, "code<tab>label"; a code of zero is a separator. Which
// entries a copy gets is decided in Blood.
NSMenu *vlad_menu_of(NSString *lines, id target) {
    NSMenu *menu = [[NSMenu alloc] init];
    menu.autoenablesItems = NO;
    menu.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    for (NSString *line in [lines componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *part = [line componentsSeparatedByString:@"\t"];
        if (part.count != 2 && part.count != 3) continue;
        if (!part[0].integerValue) {
            [menu addItem:NSMenuItem.separatorItem];
            continue;
        }
        // A third part hangs the entry from the one above.
        NSMenu *into = menu;
        if (part.count == 3) {
            NSMenuItem *above = menu.itemArray.lastObject;
            if (!above) continue;
            if (!above.submenu) {
                above.submenu = [[NSMenu alloc] init];
                above.submenu.autoenablesItems = NO;
                above.action = nil;
            }
            into = above.submenu;
        }
        NSMenuItem *item = [into addItemWithTitle:part[1] action:@selector(choose:) keyEquivalent:@""];
        item.target = target;
        item.tag = part[0].integerValue;
    }
    return menu;
}

uint64_t vlad_menu(uint64_t id, const uint8_t *items, size_t n) {
    @autoreleasepool {
        NSPanel *panel = vlad_panel();
        NSView *root = panel.contentView;
        if (!root) return 0;
        VladChoice *choice = [VladChoice new];
        NSMenu *menu = vlad_menu_of(vlad_string(items, n), choice);
        if (!menu.numberOfItems) return 0;
        NSPoint at = [root convertPoint:[panel convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
        vlad_later(^{
            vlad_hold(0);
            [menu popUpMenuPositioningItem:nil atLocation:at inView:root];
            vlad_tell(VLAD_MENU_DONE, id, (uint64_t)choice.chosen);
        });
        return 1;
    }
}

// Only what a browser or the mail app takes: a copy must not run anything.
NSURL *vlad_address(NSString *text) {
    NSURL *url = [NSURL URLWithString:text];
    NSString *scheme = url.scheme.lowercaseString;
    return [@[@"http", @"https", @"mailto"] containsObject:scheme ?: @""] ? url : nil;
}

uint64_t vlad_open(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSURL *url = vlad_address(vlad_string(text, n));
        return url && [NSWorkspace.sharedWorkspace openURL:url];
    }
}

// Selects files in the Finder. With a name, it is the named copy of an image.
uint64_t vlad_reveal(const uint8_t *what, size_t n, const uint8_t *named, size_t m) {
    @autoreleasepool {
        NSString *paths = vlad_string(what, n), *name = vlad_string(named, m);
        if (name.length) paths = vlad_named(paths, name) ?: @"";
        NSMutableArray<NSURL *> *found = [NSMutableArray array];
        for (NSString *path in [paths componentsSeparatedByString:@"\n"]) {
            if (path.length && [NSFileManager.defaultManager fileExistsAtPath:path]) [found addObject:[NSURL fileURLWithPath:path]];
        }
        if (!found.count) return 0;
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:found];
        return 1;
    }
}

// Asks where, with the system's panel. It is not modal: Vlad keeps running.
// "read" gives what to write once it is known where, and "over" hears how it went:
// neither written nor failed is that it was given up.
void vlad_save_as(NSString *suggested, NSData *(^read)(void), void (^over)(BOOL written, BOOL failed)) {
    NSRunningApplication *before = NSWorkspace.sharedWorkspace.frontmostApplication;
    NSSavePanel *panel = [NSSavePanel savePanel];
    // The system's own buttons follow the language of the Mac.
    panel.title = vlad_say(@"Save Image", @"Guardar imagen");
    panel.prompt = vlad_say(@"Save", @"Guardar");
    panel.nameFieldLabel = vlad_say(@"Save As:", @"Guardar como:");
    panel.nameFieldStringValue = suggested;
    panel.allowedContentTypes = @[[UTType typeWithFilenameExtension:suggested.pathExtension] ?: UTTypePNG];
    panel.level = NSModalPanelWindowLevel;
    [NSApp activateIgnoringOtherApps:YES];
    [panel beginWithCompletionHandler:^(NSModalResponse said) {
        BOOL asked = said == NSModalResponseOK, done = asked && [read() writeToURL:panel.URL options:NSDataWritingAtomic error:nil];
        if (asked && !done) NSBeep();
        [before activateWithOptions:0];
        if (over) over(done, asked && !done);
    }];
    [panel makeKeyAndOrderFront:nil];
}

uint64_t vlad_save(const uint8_t *from, size_t n, const uint8_t *name, size_t m) {
    @autoreleasepool {
        NSString *source = vlad_string(from, n), *suggested = vlad_string(name, m).lastPathComponent;
        NSData *start = [NSData dataWithContentsOfFile:source options:NSDataReadingMappedIfSafe error:nil];
        if (!start) return 0;
        suggested = vlad_picture_named(suggested, start);
        vlad_later(^{ vlad_save_as(suggested, ^{ return [NSData dataWithContentsOfFile:source]; }, nil); });
        return 1;
    }
}

// The text in an image, line by line, read on this Mac. Empty if there is
// none, nil if it could not be read.
NSString *vlad_ocr(NSString *path) {
    VNRecognizeTextRequest *read = [[VNRecognizeTextRequest alloc] init];
    read.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    read.recognitionLanguages = @[@"es-ES", @"en-US"];
    read.usesLanguageCorrection = YES;
    // The first reading after a new build readies the model: it takes long, and
    // has been seen to give nothing. A failure gets a second go.
    BOOL done = NO;
    for (int i = 0; i < 2 && !done; i++) {
        VNImageRequestHandler *image = [[VNImageRequestHandler alloc] initWithURL:[NSURL fileURLWithPath:path] options:@{}];
        done = [image performRequests:@[read] error:nil];
    }
    if (!done) return nil;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (VNRecognizedTextObservation *seen in read.results) {
        NSString *line = [seen topCandidates:1].firstObject.string;
        if (line.length) [lines addObject:line];
    }
    return [lines componentsJoinedByString:@"\n"];
}

uint64_t vlad_read_text(uint64_t id, const uint8_t *path, size_t n) {
    @autoreleasepool {
        NSString *file = vlad_string(path, n);
        if (![NSFileManager.defaultManager fileExistsAtPath:file]) return 0;
        NSInteger asked = vlad_changes();
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSString *text = vlad_ocr(file);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (text.length) vlad_keep_text(text, asked);
                    vlad_tell(VLAD_READ_DONE, id, !text ? VLAD_UNREADABLE : text.length ? VLAD_FOUND : VLAD_NOTHING);
                });
            }
        });
        return 1;
    }
}
