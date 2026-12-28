// The windows of the apps that are open and the items of the menu of the app in
// front, read with Accessibility for the two lists of reach.blood, and what is
// done with one. All that is asked of another app goes on a queue of its own,
// with little patience: one that hangs never holds Vlad. Their titles are
// cleaned and cut short, and nothing of them is written anywhere.
#import <AppKit/AppKit.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>

#import "vlad.h"

// As in reach.blood: what is asked and how the reading went.
enum { REACH_WINDOWS = 1, REACH_MENUS = 2 };
enum { REACH_READ = 1, REACH_FAILED = 2 };
// The most a reading takes, and how long a title can be.
enum { MOST_ITEMS = 2000, MOST_DEPTH = 6, TITLE_LONG = 200 };
static const double MOST_SECONDS = 1.5;
// What one question to another app may take.
static const float AX_PATIENCE = 0.25;
// How long the keyboard is waited for before an item is pressed.
static const double BACK_WAIT = 1.0;

typedef NSDictionary *(^VladReachRead)(id node);
typedef NSString *(^VladReachWorld)(uint64_t what, uint64_t at);

// ---- what is pure: see tools/check_reach.m ----

// A title as it travels: one line with no tab, nothing that turns the writing
// around, and not too long.
NSString *vlad_reach_clean(NSString *text) {
    static NSCharacterSet *bad;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *set = [NSMutableCharacterSet new];
        [set addCharactersInRange:NSMakeRange(0, 32)];
        [set addCharactersInRange:NSMakeRange(127, 33)];
        [set addCharactersInRange:NSMakeRange(0x2028, 7)];
        [set addCharactersInRange:NSMakeRange(0x2066, 4)];
        bad = set;
    });
    if (![text isKindOfClass:NSString.class]) return @"";
    if (text.length > TITLE_LONG) text = [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:TITLE_LONG].location];
    if ([text rangeOfCharacterFromSet:bad].location != NSNotFound) text = [[text componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    return text;
}

// The one of the windows on screen, front first, that is this one: of the same
// process and in the same place. Each is taken once. NSNotFound if none is.
NSUInteger vlad_reach_rank(NSArray<NSDictionary *> *shown, NSMutableIndexSet *taken, pid_t pid, CGRect frame) {
    for (NSUInteger i = 0; i < shown.count; i++) {
        CGRect r;
        if ([taken containsIndex:i] || [shown[i][(id)kCGWindowOwnerPID] intValue] != pid
            || !CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)shown[i][(id)kCGWindowBounds], &r)) continue;
        if (fabs(r.origin.x - frame.origin.x) > 2 || fabs(r.origin.y - frame.origin.y) > 2
            || fabs(r.size.width - frame.size.width) > 2 || fabs(r.size.height - frame.size.height) > 2) continue;
        [taken addIndex:i];
        return i;
    }
    return NSNotFound;
}

// Where an item is: the titles of the menus over it and its own.
static NSString *reach_way(NSArray<NSString *> *path, NSString *title) {
    return [[path arrayByAddingObject:title] componentsJoinedByString:@"\x1f"];
}

static void reach_walk(NSArray *nodes, NSArray<NSString *> *path, VladReachRead read, BOOL (^late)(void),
    NSMutableArray<NSMutableDictionary *> *out, NSCountedSet<NSString *> *seen) {
    for (id node in nodes) {
        if (out.count >= MOST_ITEMS || late()) return;
        NSDictionary *one = read(node);
        NSString *title = vlad_reach_clean(one[@"title"]);
        // A separator has no title.
        if (![title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length) continue;
        BOOL on = [one[@"enabled"] boolValue];
        NSArray *under = one[@"children"];
        if (under) {
            if (on && path.count < MOST_DEPTH) reach_walk(under, [path arrayByAddingObject:title], read, late, out, seen);
            continue;
        }
        NSString *way = reach_way(path, title);
        NSUInteger before = [seen countForObject:way];
        [seen addObject:way];
        if (!on) continue;
        [out addObject:[@{@"title": title, @"path": path, @"ordinal": @(before), @"mods": one[@"mods"] ?: @0,
            @"char": one[@"char"] ?: @"", @"glyph": one[@"glyph"] ?: @0} mutableCopy]];
    }
}

// Every item that can be run of a menu bar, but for those of the Apple menu,
// which is the first. Each with its title, the menus over it, its shortcut and
// which it is of those of the same name in the same place.
NSArray<NSDictionary *> *vlad_reach_items(id bar, VladReachRead read, BOOL (^late)(void)) {
    NSMutableArray<NSMutableDictionary *> *out = [NSMutableArray array];
    NSCountedSet<NSString *> *seen = [NSCountedSet set];
    NSArray *top = read(bar)[@"children"];
    if (top.count > 1) reach_walk([top subarrayWithRange:NSMakeRange(1, top.count - 1)], @[], read, late, out, seen);
    for (NSMutableDictionary *item in out) item[@"count"] = @([seen countForObject:reach_way(item[@"path"], item[@"title"])]);
    return out;
}

static void reach_look(NSArray *nodes, NSArray<NSString *> *path, NSUInteger depth, NSString *title, VladReachRead read,
    NSMutableArray<NSArray *> *found) {
    for (id node in nodes) {
        NSDictionary *one = read(node);
        NSString *its = vlad_reach_clean(one[@"title"]);
        NSArray *under = one[@"children"];
        if (depth < path.count) {
            if (under && [one[@"enabled"] boolValue] && [its isEqualToString:path[depth]]) reach_look(under, path, depth + 1, title, read, found);
        } else if (!under && [its isEqualToString:title]) {
            [found addObject:@[node, @([one[@"enabled"] boolValue])]];
        }
    }
}

// The same item, looked for again by its menus and its name, never only by its
// place. Nil if it is gone, if there are more or fewer of that name than there
// were, or if it cannot be run now.
id vlad_reach_match(id bar, VladReachRead read, NSDictionary *item) {
    NSArray *top = read(bar)[@"children"];
    if (top.count < 2) return nil;
    NSMutableArray<NSArray *> *found = [NSMutableArray array];
    reach_look([top subarrayWithRange:NSMakeRange(1, top.count - 1)], item[@"path"], 0, item[@"title"], read, found);
    NSUInteger at = [item[@"ordinal"] unsignedIntegerValue];
    if (found.count != [item[@"count"] unsignedIntegerValue] || at >= found.count || ![found[at][1] boolValue]) return nil;
    return found[at][0];
}

// ---- asking another app ----

static id reach_value(AXUIElementRef of, CFStringRef name, AXError *how) {
    CFTypeRef got = NULL;
    AXError error = AXUIElementCopyAttributeValue(of, name, &got);
    if (how) *how = error;
    return error == kAXErrorSuccess ? CFBridgingRelease(got) : nil;
}

static NSString *reach_string(AXUIElementRef of, CFStringRef name) {
    id got = reach_value(of, name, NULL);
    return [got isKindOfClass:NSString.class] ? got : @"";
}

// An item of a menu, asked all at once. A menu under it is passed through: its
// items are the children.
static VladReachRead reach_ax_read(void) {
    return ^NSDictionary *(id node) {
        AXUIElementRef el = (__bridge AXUIElementRef)node;
        NSArray *names = @[(id)kAXTitleAttribute, (id)kAXEnabledAttribute, (id)kAXChildrenAttribute, (id)kAXMenuItemCmdModifiersAttribute,
            (id)kAXMenuItemCmdCharAttribute, (id)kAXMenuItemCmdGlyphAttribute];
        CFArrayRef raw = NULL;
        if (AXUIElementCopyMultipleAttributeValues(el, (__bridge CFArrayRef)names, 0, &raw) != kAXErrorSuccess || !raw) return @{};
        NSArray *got = CFBridgingRelease(raw);
        if (got.count != names.count) return @{};
        // What it does not have comes as an error in its place.
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        if ([got[0] isKindOfClass:NSString.class]) out[@"title"] = got[0];
        out[@"enabled"] = [got[1] isKindOfClass:NSNumber.class] ? got[1] : @YES;
        NSArray *under = [got[2] isKindOfClass:NSArray.class] ? got[2] : @[];
        if (under.count == 1 && [reach_string((__bridge AXUIElementRef)under[0], kAXRoleAttribute) isEqualToString:(id)kAXMenuRole]) {
            id inside = reach_value((__bridge AXUIElementRef)under[0], kAXChildrenAttribute, NULL);
            out[@"children"] = [inside isKindOfClass:NSArray.class] ? inside : @[];
        } else if (under.count) {
            out[@"children"] = under;
        }
        if ([got[3] isKindOfClass:NSNumber.class]) out[@"mods"] = got[3];
        if ([got[4] isKindOfClass:NSString.class]) out[@"char"] = got[4];
        if ([got[5] isKindOfClass:NSNumber.class]) out[@"glyph"] = got[5];
        return out;
    };
}

// ---- what is kept ----

static dispatch_queue_t reach_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.chrsx3.vlad.reach",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        AXUIElementRef all = AXUIElementCreateSystemWide();
        AXUIElementSetMessagingTimeout(all, AX_PATIENCE);
        CFRelease(all);
    });
    return queue;
}

// The newest question. Work for an older one stops where it is.
static atomic_uint_fast64_t reach_asked;

// Of the last one read, under the lock: what the main thread takes and where
// each row is.
static NSLock *reach_lock(void) {
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSLock new]; });
    return lock;
}
static NSData *reach_ready;
static NSArray<NSDictionary *> *reach_entries;
static uint64_t reach_number;

static VladReachWorld instead;
static BOOL instead_trusted;

// For tools/check_reach.m, which must ask nothing of this Mac: with a block here
// nothing of the system is read or done. It is asked 1 or 2 for the windows or
// the menus (the header after the number, then the rows), 0 that the permission
// would be asked for, and 3 to go to a row.
void vlad_reach_pretend(VladReachWorld with, BOOL trusted) {
    instead = [with copy];
    instead_trusted = trusted;
}

static void reach_told(uint64_t what) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000, 0); });
}

static void reach_publish(uint64_t asked, NSString *text, NSArray<NSDictionary *> *entries) {
    // A lone half of a character must not lose the rest.
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    [reach_lock() lock];
    BOOL late = asked != atomic_load(&reach_asked);
    if (!late) {
        reach_ready = data;
        reach_entries = entries;
        reach_number = asked;
    }
    [reach_lock() unlock];
    if (!late) dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_REACH, asked, 0); });
}

// ---- reading ----

// The apps whose windows are listed: those with a place in the Dock, never Vlad.
static NSArray<NSRunningApplication *> *reach_apps(void) {
    NSString *ours = NSBundle.mainBundle.bundleIdentifier;
    NSMutableArray<NSRunningApplication *> *out = [NSMutableArray array];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular || app.processIdentifier == getpid()
            || (ours && [app.bundleIdentifier isEqualToString:ours])) continue;
        [out addObject:app];
    }
    return out;
}

static void reach_read_windows(uint64_t asked, NSArray<NSRunningApplication *> *apps) {
    double until = NSProcessInfo.processInfo.systemUptime + MOST_SECONDS;
    // Front first, to order them: it says where each window is, not its title.
    NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID)) ?: @[];
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    for (NSDictionary *w in all) if (![w[(id)kCGWindowLayer] intValue]) [shown addObject:w];
    // The front apps are asked first, in case the time runs out.
    NSUInteger (^front)(NSRunningApplication *) = ^NSUInteger(NSRunningApplication *app) {
        for (NSUInteger i = 0; i < shown.count; i++) if ([shown[i][(id)kCGWindowOwnerPID] intValue] == app.processIdentifier) return i;
        return shown.count;
    };
    apps = [apps sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSRunningApplication *a, NSRunningApplication *b) {
        NSUInteger x = front(a), y = front(b);
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableString *out = [NSMutableString string];
    NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
    NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
    NSUInteger answered = 0, failed = 0, place = 0;
    for (NSRunningApplication *app in apps) {
        if (asked != atomic_load(&reach_asked) || NSProcessInfo.processInfo.systemUptime > until) break;
        @autoreleasepool {
            pid_t pid = app.processIdentifier;
            id el = CFBridgingRelease(AXUIElementCreateApplication(pid));
            AXError how = kAXErrorSuccess;
            NSArray *windows = reach_value((__bridge AXUIElementRef)el, kAXWindowsAttribute, &how);
            if (![windows isKindOfClass:NSArray.class]) {
                if (how != kAXErrorNoValue && how != kAXErrorAttributeUnsupported) failed++;
                continue;
            }
            answered++;
            NSString *name = vlad_reach_clean(app.localizedName);
            NSString *bundle = app.bundleURL.path ?: @"";
            if ([bundle rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) bundle = @"";
            for (id window in windows) {
                if (entries.count >= MOST_ITEMS || NSProcessInfo.processInfo.systemUptime > until) break;
                AXUIElementRef w = (__bridge AXUIElementRef)window;
                NSString *kind = reach_string(w, kAXSubroleAttribute);
                NSString *title = vlad_reach_clean(reach_string(w, kAXTitleAttribute));
                BOOL down = [reach_value(w, kAXMinimizedAttribute, NULL) boolValue];
                // Not the palettes, the tooltips or what hangs from a menu bar.
                if (![kind isEqualToString:(id)kAXStandardWindowSubrole] && ![kind isEqualToString:(id)kAXDialogSubrole]
                    && !(down && title.length)) continue;
                CGRect frame = CGRectZero;
                id at = reach_value(w, kAXPositionAttribute, NULL), size = reach_value(w, kAXSizeAttribute, NULL);
                if (at) AXValueGetValue((__bridge AXValueRef)at, kAXValueCGPointType, &frame.origin);
                if (size) AXValueGetValue((__bridge AXValueRef)size, kAXValueCGSizeType, &frame.size);
                NSUInteger rank = down ? NSNotFound : vlad_reach_rank(shown, taken, pid, frame);
                // One on another desktop goes after those on screen, by its app.
                if (rank == NSNotFound) rank = 100000 + place;
                [out appendFormat:@"%lu\t%lu\t%d\t%@\t%@\t%@\n", (unsigned long)entries.count, (unsigned long)rank, down ? 1 : 0, title, name, bundle];
                [entries addObject:@{@"window": window, @"pid": @(pid)}];
            }
            place++;
        }
    }
    int state = !answered && failed ? REACH_FAILED : REACH_READ;
    reach_publish(asked, [NSString stringWithFormat:@"%llu\t%d\t\t\n%@", asked, state, out], entries);
    if (state == REACH_FAILED && asked == atomic_load(&reach_asked)) reach_told(VLAD_DEED_NO_READ);
}

static void reach_read_menus(uint64_t asked, NSRunningApplication *app) {
    double until = NSProcessInfo.processInfo.systemUptime + MOST_SECONDS;
    id el = app ? CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier)) : nil;
    AXError how = kAXErrorNoValue;
    id bar = el ? reach_value((__bridge AXUIElementRef)el, kAXMenuBarAttribute, &how) : nil;
    int state = bar || how == kAXErrorNoValue || how == kAXErrorAttributeUnsupported ? REACH_READ : REACH_FAILED;
    NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
    NSMutableString *out = [NSMutableString string];
    if (bar) {
        NSArray<NSDictionary *> *items = vlad_reach_items(bar, reach_ax_read(), ^BOOL {
            return asked != atomic_load(&reach_asked) || NSProcessInfo.processInfo.systemUptime > until;
        });
        for (NSDictionary *item in items) {
            NSString *keys = vlad_reach_clean(item[@"char"]);
            // A tab or a return as the key would read as a space: by its number.
            if ([item[@"char"] isEqualToString:@"\t"]) keys = @"⇥";
            if ([item[@"char"] isEqualToString:@"\r"]) keys = @"↩";
            if ([item[@"char"] isEqualToString:@"\b"] || [item[@"char"] isEqualToString:@"\x7f"]) keys = @"⌫";
            if ([item[@"char"] isEqualToString:@"\x1b"]) keys = @"⎋";
            [out appendFormat:@"%lu\t%@\t%@\t%u\t%@\t%u\n", (unsigned long)entries.count, item[@"title"],
                [item[@"path"] componentsJoinedByString:@"\x1f"], [item[@"mods"] unsignedIntValue], keys, [item[@"glyph"] unsignedIntValue]];
            NSMutableDictionary *entry = [item mutableCopy];
            entry[@"pid"] = @(app.processIdentifier);
            [entries addObject:entry];
        }
    }
    NSString *bundle = app.bundleURL.path ?: @"";
    if ([bundle rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) bundle = @"";
    reach_publish(asked, [NSString stringWithFormat:@"%llu\t%d\t%@\t%@\n%@", asked, state, vlad_reach_clean(app.localizedName), bundle, out], entries);
    if (state == REACH_FAILED && asked == atomic_load(&reach_asked)) reach_told(VLAD_DEED_NO_READ);
}

// Asks for the windows (1) or the menus (2) and says the number of the question;
// 0 forgets what was read. Without Accessibility it asks for it, says so and
// gives 0.
uint64_t vlad_reach_ask(uint64_t what) {
    @autoreleasepool {
        uint64_t asked = atomic_fetch_add(&reach_asked, 1) + 1;
        [reach_lock() lock];
        reach_ready = nil;
        reach_entries = nil;
        [reach_lock() unlock];
        if (what != REACH_WINDOWS && what != REACH_MENUS) return 0;
        if (instead ? !instead_trusted : !vlad_reaches()) {
            reach_told(VLAD_DEED_NO_REACH);
            if (instead) instead(0, 0);
            else vlad_ask_reach();
            return 0;
        }
        if (instead) {
            VladReachWorld world = instead;
            dispatch_async(reach_queue(), ^{
                NSString *body = world(what, 0);
                NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
                NSUInteger rows = [body componentsSeparatedByString:@"\n"].count;
                for (NSUInteger i = 2; i < rows; i++) [entries addObject:@{}];
                reach_publish(asked, [NSString stringWithFormat:@"%llu\t%@", asked, body], entries);
            });
            return asked;
        }
        // The app in front is normally still the user's: Vlad does not take its place.
        NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
        if (!front || front.processIdentifier == getpid()) front = NSWorkspace.sharedWorkspace.menuBarOwningApplication;
        if (front.processIdentifier == getpid()) front = nil;
        NSArray<NSRunningApplication *> *apps = what == REACH_WINDOWS ? reach_apps() : nil;
        dispatch_async(reach_queue(), ^{
            @autoreleasepool {
                if (asked != atomic_load(&reach_asked)) return;
                if (what == REACH_WINDOWS) reach_read_windows(asked, apps);
                else reach_read_menus(asked, front);
            }
        });
        return asked;
    }
}

// The latest reading: its size, and as many bytes as fit in "out".
uint64_t vlad_reach_take(uint8_t *out, size_t cap) {
    @autoreleasepool {
        [reach_lock() lock];
        NSData *data = reach_ready;
        [reach_lock() unlock];
        if (!data) return 0;
        if (out && cap >= data.length) memcpy(out, data.bytes, data.length);
        return data.length;
    }
}

// ---- going to one ----

// Once the panel has let go of the keyboard, and with "pid", once that app is in
// front. It says whether that came in time.
static void reach_when_back(pid_t pid, double until, void (^then)(BOOL ok)) {
    BOOL ok = !vlad_panel().isKeyWindow
        && (!pid || NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid);
    if (ok || NSProcessInfo.processInfo.systemUptime > until) {
        then(ok);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ reach_when_back(pid, until, then); });
}

static void reach_raise(NSRunningApplication *app, id window) {
    reach_when_back(0, NSProcessInfo.processInfo.systemUptime + BACK_WAIT, ^(BOOL ok) {
        dispatch_async(reach_queue(), ^{
            AXUIElementRef w = (__bridge AXUIElementRef)window;
            AXError how = kAXErrorSuccess;
            reach_value(w, kAXRoleAttribute, &how);
            if (how != kAXErrorSuccess) {
                reach_told(VLAD_DEED_WINDOW_GONE);
                return;
            }
            id el = CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute, kCFBooleanFalse);
            AXUIElementSetAttributeValue(w, kAXMainAttribute, kCFBooleanTrue);
            AXUIElementPerformAction(w, kAXRaiseAction);
            // As a background app, Vlad may not bring another one forward the usual way.
            AXUIElementSetAttributeValue((__bridge AXUIElementRef)el, kAXFrontmostAttribute, kCFBooleanTrue);
            dispatch_async(dispatch_get_main_queue(), ^{
                [app unhide];
                [app activateWithOptions:0];
            });
        });
    });
}

static void reach_press(NSRunningApplication *app, NSDictionary *item) {
    // It is in front already, unless a window of Vlad's was.
    [app activateWithOptions:0];
    reach_when_back(app.processIdentifier, NSProcessInfo.processInfo.systemUptime + BACK_WAIT, ^(BOOL ok) {
        if (!ok) {
            reach_told(VLAD_DEED_NO_ITEM);
            return;
        }
        dispatch_async(reach_queue(), ^{
            id el = CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
            id bar = reach_value((__bridge AXUIElementRef)el, kAXMenuBarAttribute, NULL);
            id node = bar ? vlad_reach_match(bar, reach_ax_read(), item) : nil;
            AXError how = node ? AXUIElementPerformAction((__bridge AXUIElementRef)node, kAXPressAction) : kAXErrorFailure;
            // One that opens a window may answer late: it was pressed.
            if (how != kAXErrorSuccess && how != kAXErrorCannotComplete) reach_told(VLAD_DEED_NO_ITEM);
        });
    });
}

// Goes to the window, or presses the item, at that place of that question.
uint64_t vlad_reach_go(uint64_t number, uint64_t at) {
    @autoreleasepool {
        [reach_lock() lock];
        NSDictionary *entry = number == reach_number && at < reach_entries.count ? reach_entries[at] : nil;
        [reach_lock() unlock];
        if (!entry) return 0;
        if (instead) {
            instead(3, at);
            return 1;
        }
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:[entry[@"pid"] intValue]];
        if (!app || app.terminated) {
            reach_told(entry[@"window"] ? VLAD_DEED_WINDOW_GONE : VLAD_DEED_NO_ITEM);
            return 1;
        }
        if (entry[@"window"]) reach_raise(app, entry[@"window"]);
        else reach_press(app, entry);
        return 1;
    }
}
