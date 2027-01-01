// The search of the whole Mac. The system already keeps an index of names and
// contents (Spotlight): this side asks it, and lists what it does not tell well,
// apps and the panes of System Settings. It hands Blood plain lines to rank, the
// icons, and what only the system can do with a result: open it, show it or look
// at it. Nothing that is typed or found is written anywhere.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <CoreServices/CoreServices.h>
#import <Quartz/Quartz.h>
#include <dlfcn.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#import "vlad.h"

// One result is one line: kind, when it was last used and when it changed (ms
// of the clock on the wall, 0 unknown), 1 if it was found by its contents, its
// name, its other name (that of the file) and its path or address. Tabs between
// them. See "mac_read" in mac.blood.
enum { MAC_APP = 0, MAC_SETTING = 1, MAC_FOLDER = 2, MAC_DOCUMENT = 3, MAC_IMAGE = 4, MAC_OTHER = 5 };
// How the search stands: the first line of what is handed over.
enum { MAC_SEARCHING = 1, MAC_DONE = 2, MAC_OFF = 3 };

// The most that is kept of each question to the index, and of all of them.
enum { MOST_NAMES = 500, MOST_HOME = 400, MOST_INSIDE = 120, MOST_LOOSE = 200, MOST_ALL = 1400 };
// Questions that look inside files wait for the typing to stop.
static const int64_t INSIDE_AFTER = 180 * NSEC_PER_MSEC;
// The longest a question stays open.
static const int64_t DEADLINE = 6 * NSEC_PER_SEC;
// Results reach Blood at most this often while they keep coming.
static const int64_t TELL_EVERY = 90 * NSEC_PER_MSEC;

static dispatch_queue_t mac_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.chrsx3.vlad.search",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    });
    return queue;
}

// The newest question. Work for an older one stops where it is.
static atomic_uint_fast64_t mac_asked;

// Only on the queue.
static NSMutableArray *mac_queries;     // VladQuery, the running ones
static NSMutableArray<NSString *> *mac_lines;
static NSMutableDictionary<NSString *, NSNumber *> *mac_places;  // path to line
static NSMutableDictionary<NSString *, NSNumber *> *mac_used;    // path of an app to when
static uint64_t mac_telling;     // the question with a telling on its way, or 0

// What the main thread takes, under its own lock.
static NSLock *mac_lock(void) {
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSLock new]; });
    return lock;
}
static NSData *mac_ready;

// Names are compared as typed: accents as one character, and nothing that would
// break a line.
static NSString *mac_clean(NSString *name) {
    NSString *out = name.precomposedStringWithCanonicalMapping ?: @"";
    if ([out rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        out = [[out componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
    }
    return out;
}

// Dates in the clock the history uses: see "vlad_now".
static uint64_t mac_when(NSDate *date) {
    if (![date isKindOfClass:NSDate.class]) return 0;
    double ms = (date.timeIntervalSince1970 + [NSTimeZone.localTimeZone secondsFromGMTForDate:date]) * 1000;
    return ms > 0 ? (uint64_t)ms : 0;
}

// A path with a tab or a line break cannot travel in a line, and is left out.
static NSString *mac_line(int kind, uint64_t used, uint64_t changed, BOOL inside, NSString *name, NSString *other, NSString *path) {
    if ([path rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\t\n\r"]].location != NSNotFound) return nil;
    return [NSString stringWithFormat:@"%d\t%llu\t%llu\t%d\t%@\t%@\t%@\n", kind, used, changed, inside ? 1 : 0,
        mac_clean(name), mac_clean(other), path];
}

// ---- apps and settings ----

// The name of a bundle in one language, "es" or "en", when it says it in the file
// of all its languages. Read from the app itself: nothing of the user's is opened.
static NSString *mac_named(NSString *bundle, NSString *language) {
    NSString *table = [bundle stringByAppendingPathComponent:@"Contents/Resources/InfoPlist.loctable"];
    NSData *data = [NSData dataWithContentsOfFile:table];
    if (!data) return nil;
    NSDictionary *all = [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil];
    if (![all isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *said = all[language] ?: [language isEqualToString:@"es"] ? all[@"es_419"] : nil;
    if (![said isKindOfClass:NSDictionary.class]) return nil;
    NSString *name = said[@"CFBundleDisplayName"] ?: said[@"CFBundleName"];
    return [name isKindOfClass:NSString.class] && name.length ? name : nil;
}

// Each is listed with the name of the language in use and, to be found by it
// too, its other name.
static void mac_add_apps(NSString *folder, int depth, BOOL spanish, NSMutableArray<NSString *> *out) {
    NSFileManager *files = NSFileManager.defaultManager;
    for (NSString *name in [files contentsOfDirectoryAtPath:folder error:nil]) {
        if ([name hasPrefix:@"."]) continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        if ([name.pathExtension isEqualToString:@"app"]) {
            NSString *file = name.stringByDeletingPathExtension;
            NSString *es = mac_named(path, @"es"), *other = file;
            NSString *shown = es ?: [files displayNameAtPath:path];
            if (!spanish) {
                // Not the display name: it is in the language of the Mac.
                shown = mac_named(path, @"en") ?: file;
                other = es ?: file;
            }
            if ([shown.pathExtension isEqualToString:@"app"]) shown = shown.stringByDeletingPathExtension;
            // No dates: asking the index for them one by one can hold this for
            // seconds. The questions bring them: see "mac_gather".
            NSString *line = mac_line(MAC_APP, 0, 0, NO, shown, other, path);
            if (line) [out addObject:line];
        } else if (depth > 0) {
            BOOL directory = NO;
            if ([files fileExistsAtPath:path isDirectory:&directory] && directory) mac_add_apps(path, depth - 1, spanish, out);
        }
    }
}

// The panes of System Settings: each is an extension that says its own name.
static void mac_add_settings(BOOL spanish, NSMutableArray<NSString *> *out) {
    NSString *folder = @"/System/Library/ExtensionKit/Extensions";
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
        NSString *path = [folder stringByAppendingPathComponent:name];
        NSBundle *bundle = [NSBundle bundleWithPath:path];
        NSDictionary *info = bundle.infoDictionary;
        if (![info[@"EXAppExtensionAttributes"][@"EXExtensionPointIdentifier"] isEqual:@"com.apple.Settings.extension.ui"]) continue;
        NSString *ident = bundle.bundleIdentifier;
        if (!ident.length) continue;
        NSString *es = mac_named(path, @"es");
        NSString *english = mac_named(path, @"en") ?: info[@"CFBundleDisplayName"] ?: info[@"CFBundleName"] ?: @"";
        // The one pane that says no name of its own in Spanish.
        if (!es && [ident containsString:@"Battery"]) {
            es = @"Batería";
            english = @"Battery";
        }
        // The rest without one are not panes anybody can see.
        if (!es || [es isEqualToString:@"FollowUps"]) continue;
        NSString *shown = spanish || !english.length ? es : english;
        NSString *line = mac_line(MAC_SETTING, 0, 0, NO, shown, spanish ? english : es,
            [@"x-apple.systempreferences:" stringByAppendingString:ident]);
        if (line) [out addObject:line];
    }
}

// Listed once and again after a while, on the queue: a new app shows up.
static NSArray<NSString *> *mac_catalog(void) {
    static NSArray<NSString *> *catalog;
    static NSDate *when;
    static BOOL listed;
    BOOL spanish = vlad_in_spanish();
    if (catalog && listed == spanish && -when.timeIntervalSinceNow < 120) return catalog;
    @autoreleasepool {
        NSMutableArray<NSString *> *out = [NSMutableArray array];
        mac_add_apps(@"/Applications", 1, spanish, out);
        mac_add_apps(@"/System/Applications", 1, spanish, out);
        mac_add_apps([NSHomeDirectory() stringByAppendingPathComponent:@"Applications"], 1, spanish, out);
        mac_add_apps(@"/System/Library/CoreServices/Applications", 0, spanish, out);
        NSString *finder = @"/System/Library/CoreServices/Finder.app";
        NSString *line = mac_line(MAC_APP, 0, 0, NO, @"Finder", @"Finder", finder);
        if (line) [out addObject:line];
        mac_add_settings(spanish, out);
        catalog = out;
        listed = spanish;
        when = NSDate.date;
    }
    return catalog;
}

// ---- the index ----

// Whether Spotlight answers at all: it always knows some app of the system.
static BOOL mac_index_answers(void) {
    static BOOL known;
    if (known) return YES;
    MDQueryRef query = MDQueryCreate(NULL, CFSTR("kMDItemContentTypeTree == \"com.apple.application-bundle\""), NULL, NULL);
    if (!query) return NO;
    MDQuerySetSearchScope(query, (__bridge CFArrayRef)@[@"/System/Applications"], 0);
    MDQuerySetMaxCount(query, 1);
    // A yes is remembered; a no is asked again the next time.
    known = MDQueryExecute(query, kMDQuerySynchronous) && MDQueryGetResultCount(query) > 0;
    MDQueryStop(query);
    CFRelease(query);
    return known;
}

// What is typed goes between quotes, where these three mean something else.
NSString *vlad_mac_escape(NSString *word) {
    NSString *out = [word stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    out = [out stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    return [out stringByReplacingOccurrencesOfString:@"*" withString:@"\\*"];
}

static NSArray<NSString *> *mac_words(NSString *text) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
        if (word.length) [words addObject:vlad_mac_escape(word)];
        if (words.count == 6) break;
    }
    return words;
}

// Every word somewhere in the name shown or in the name of the file.
static NSString *mac_by_name(NSArray<NSString *> *words, BOOL starts) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (NSString *word in words) {
        [all addObject:starts
            ? [NSString stringWithFormat:@"kMDItemDisplayName == \"%@*\"cdw", word]
            : [NSString stringWithFormat:@"(kMDItemDisplayName == \"*%@*\"cd || kMDItemFSName == \"*%@*\"cd)", word, word]];
    }
    return [all componentsJoinedByString:@" && "];
}

static NSString *mac_inside(NSArray<NSString *> *words) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (NSString *word in words) [all addObject:[NSString stringWithFormat:@"kMDItemTextContent == \"%@*\"cd", word]];
    return [all componentsJoinedByString:@" && "];
}

// The letters in order with anything between them, for a slip of the fingers.
static NSString *mac_loose(NSString *text) {
    NSMutableString *pattern = [NSMutableString stringWithString:@"*"];
    __block NSUInteger letters = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences
        usingBlock:^(NSString *one, NSRange r, NSRange whole, BOOL *stop) {
            if (![one stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
            [pattern appendFormat:@"%@*", vlad_mac_escape(one)];
            letters++;
            if (letters == 24) *stop = YES;
        }];
    return letters >= 4 ? [NSString stringWithFormat:@"kMDItemFSName == \"%@\"cd", pattern] : nil;
}

static NSArray<NSString *> *mac_wanted_values(void) {
    return @[(id)kMDItemDisplayName, (id)kMDItemFSName, (id)kMDItemContentTypeTree, (id)kMDItemLastUsedDate,
        (id)kMDItemFSContentChangeDate];
}

static int mac_kind(NSArray *tree, NSString *path) {
    if ([tree containsObject:@"com.apple.application-bundle"]) return MAC_APP;
    if ([tree containsObject:@"public.folder"]) return MAC_FOLDER;
    if ([tree containsObject:@"public.image"]) return MAC_IMAGE;
    // A package that is a document, such as a project, also conforms to folder.
    if ([tree containsObject:@"public.content"] || [tree containsObject:@"public.text"]) return MAC_DOCUMENT;
    if ([tree containsObject:@"public.directory"] && ![tree containsObject:@"com.apple.package"]) return MAC_FOLDER;
    return MAC_OTHER;
}

@interface VladQuery : NSObject
@property MDQueryRef query;
@property uint64_t asked;
@property BOOL inside;
@property CFIndex read;
@property NSInteger most;
@property BOOL done;
@property (strong) id progress;
@property (strong) id finish;
@end
@implementation VladQuery
@end

static void mac_stop(void) {
    for (VladQuery *q in mac_queries) {
        [NSNotificationCenter.defaultCenter removeObserver:q.progress];
        [NSNotificationCenter.defaultCenter removeObserver:q.finish];
        MDQueryStop(q.query);
        CFRelease(q.query);
        q.query = NULL;
    }
    [mac_queries removeAllObjects];
}

// Puts what there is where the main thread can take it, and says so.
static void mac_publish(uint64_t asked, int state) {
    if (asked != atomic_load(&mac_asked)) return;
    NSMutableString *out = [NSMutableString stringWithFormat:@"%llu\t%d\t%@\n", asked, state, NSHomeDirectory()];
    for (NSString *line in mac_lines) [out appendString:line];
    NSData *data = [out dataUsingEncoding:NSUTF8StringEncoding];
    [mac_lock() lock];
    mac_ready = data;
    [mac_lock() unlock];
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_MAC_NEWS, asked, 0); });
}

static BOOL mac_finished(void) {
    for (VladQuery *q in mac_queries) if (!q.done) return NO;
    return YES;
}

// Some are told at once, and the rest a few times a second while they come.
static void mac_soon(uint64_t asked) {
    // That of an older question tells nothing: it must not take this one's place.
    if (mac_telling == asked) return;
    mac_telling = asked;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, TELL_EVERY), mac_queue(), ^{
        if (mac_telling == asked) mac_telling = 0;
        if (asked == atomic_load(&mac_asked)) mac_publish(asked, mac_finished() ? MAC_DONE : MAC_SEARCHING);
    });
}

// An app or a pane listed already takes the date the index has for it.
static void mac_date(NSUInteger place, uint64_t used) {
    if (!used || place >= mac_lines.count) return;
    NSMutableArray<NSString *> *fields = [[mac_lines[place] componentsSeparatedByString:@"\t"] mutableCopy];
    // An app is listed again without its date at every question: kept for then.
    if (fields[0].intValue == MAC_APP) mac_used[[fields[6] substringToIndex:fields[6].length - 1]] = @(used);
    fields[1] = [NSString stringWithFormat:@"%llu", used];
    mac_lines[place] = [fields componentsJoinedByString:@"\t"];
}

// A value that came with the question, for the result being read.
static id mac_value(MDQueryRef query, CFStringRef name, CFIndex at) {
    id got = (__bridge id)MDQueryGetAttributeValueOfResultAtIndex(query, name, at);
    return got == (id)kCFNull ? nil : got;
}
#define MAC_VALUE(name) mac_value(q.query, name, q.read)

// Takes in what a question has found since the last look. The values asked with
// it come at once; the path of each one costs a trip to the index.
static void mac_gather(VladQuery *q) {
    if (!q.query || q.asked != atomic_load(&mac_asked)) return;
    CFIndex count = MDQueryGetResultCount(q.query);
    NSString *library = @"/System/Library/";
    for (; q.read < count && q.read < q.most && mac_lines.count < MOST_ALL; q.read++) {
        if (q.asked != atomic_load(&mac_asked)) break;
        @autoreleasepool {
            MDItemRef item = (MDItemRef)MDQueryGetResultAtIndex(q.query, q.read);
            NSString *path = CFBridgingRelease(MDItemCopyAttribute(item, kMDItemPath));
            if (!path.length) continue;
            NSNumber *place = mac_places[path];
            if (place) {
                mac_date(place.unsignedIntegerValue, mac_when(MAC_VALUE(kMDItemLastUsedDate)));
                continue;
            }
            // The insides of the system say nothing to anybody.
            if ([path hasPrefix:library] || [path hasPrefix:@"/private/var/"]) continue;
            NSString *file = MAC_VALUE(kMDItemFSName) ?: path.lastPathComponent;
            NSString *shown = MAC_VALUE(kMDItemDisplayName) ?: file;
            NSArray *tree = MAC_VALUE(kMDItemContentTypeTree);
            int kind = mac_kind([tree isKindOfClass:NSArray.class] ? tree : @[], path);
            if (kind == MAC_APP && [shown.pathExtension isEqualToString:@"app"]) shown = shown.stringByDeletingPathExtension;
            NSString *line = mac_line(kind, mac_when(MAC_VALUE(kMDItemLastUsedDate)),
                mac_when(MAC_VALUE(kMDItemFSContentChangeDate)), q.inside, shown, file, path);
            if (!line) continue;
            mac_places[path] = @(mac_lines.count);
            [mac_lines addObject:line];
            if (kind == MAC_APP) mac_date(mac_lines.count - 1, mac_when(MAC_VALUE(kMDItemLastUsedDate)));
        }
    }
}

static void mac_start(uint64_t asked, NSString *text, NSArray *scopes, BOOL inside, NSInteger most) {
    if (!text) return;
    MDQueryRef query = MDQueryCreate(NULL, (__bridge CFStringRef)text, (__bridge CFArrayRef)mac_wanted_values(), NULL);
    if (!query) return;
    VladQuery *q = [VladQuery new];
    q.query = query;
    q.asked = asked;
    q.inside = inside;
    q.most = most;
    MDQuerySetSearchScope(query, (__bridge CFArrayRef)scopes, 0);
    MDQuerySetMaxCount(query, most);
    MDQuerySetDispatchQueue(query, mac_queue());
    __weak VladQuery *held = q;
    q.progress = [NSNotificationCenter.defaultCenter addObserverForName:(id)kMDQueryProgressNotification
        object:(__bridge id)query queue:nil usingBlock:^(NSNotification *note) {
            VladQuery *one = held;
            if (!one || one.done) return;
            mac_gather(one);
            mac_soon(one.asked);
        }];
    q.finish = [NSNotificationCenter.defaultCenter addObserverForName:(id)kMDQueryDidFinishNotification
        object:(__bridge id)query queue:nil usingBlock:^(NSNotification *note) {
            VladQuery *one = held;
            if (!one || one.done) return;
            mac_gather(one);
            one.done = YES;
            if (one.query) MDQueryStop(one.query);
            mac_soon(one.asked);
        }];
    [mac_queries addObject:q];
    if (!MDQueryExecute(query, 0)) q.done = YES;
}

// The apps of the Mac and when each was last used: what the launcher opens on.
static void mac_run_apps(uint64_t asked) {
    NSArray *scopes = @[@"/Applications", @"/System/Applications", @"/System/Library/CoreServices",
        [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]];
    mac_start(asked, @"kMDItemContentTypeTree == \"com.apple.application-bundle\"", scopes, NO, MOST_NAMES);
}

// What the user opened lately, for the files of the launcher: see strip.blood.
static void mac_run_files(uint64_t asked) {
    mac_start(asked, @"kMDItemLastUsedDate >= $time.today(-21) && kMDItemContentTypeTree != \"com.apple.application-bundle\"", @[NSHomeDirectory()], NO, MOST_ALL);
}

static void mac_run(uint64_t asked, NSString *text) {
    if (!mac_queries) {
        mac_queries = [NSMutableArray array];
        mac_lines = [NSMutableArray array];
        mac_places = [NSMutableDictionary dictionary];
        mac_used = [NSMutableDictionary dictionary];
    }
    mac_stop();
    [mac_lines removeAllObjects];
    [mac_places removeAllObjects];
    // Only the apps: see "launch_wanted" in launch.blood.
    BOOL apps = [text isEqualToString:@"\x01"];
    BOOL files = [text isEqualToString:@"\x02"];
    NSArray<NSString *> *words = mac_words(text);
    if (asked != atomic_load(&mac_asked) || !words.count) return;

    // Apps and settings first: they need no index and are what is wanted most.
    if (!files) for (NSString *line in mac_catalog()) {
        // Its path, the last field, so that the index does not bring it twice.
        NSString *path = [[line substringToIndex:line.length - 1] componentsSeparatedByString:@"\t"].lastObject;
        // The list is made again only now and then: an app taken away since is left out.
        if ([path hasPrefix:@"/"] && ![NSFileManager.defaultManager fileExistsAtPath:path]) continue;
        mac_places[path] = @(mac_lines.count);
        [mac_lines addObject:line];
        mac_date(mac_lines.count - 1, mac_used[path].unsignedLongLongValue);
    }
    mac_publish(asked, MAC_SEARCHING);
    if (!mac_index_answers()) {
        mac_publish(asked, MAC_OFF);
        return;
    }

    NSArray *home = @[NSHomeDirectory()];
    NSArray *computer = @[(__bridge id)kMDQueryScopeComputer];
    if (apps) mac_run_apps(asked);
    if (files) mac_run_files(asked);
    apps = apps || files;
    // Names that start like this, in the user's folders: what is meant, mostly,
    // even when the question of the whole Mac has to leave some out.
    if (!apps) mac_start(asked, mac_by_name(words, YES), home, NO, MOST_HOME);
    // Two letters are in half of the names there are: then only as a start, and
    // not inside files, or the index takes many seconds.
    BOOL narrow = text.length > 2;
    if (!apps) mac_start(asked, mac_by_name(words, !narrow), computer, NO, MOST_NAMES);
    // With nothing running the question is over.
    if (!mac_queries.count) {
        mac_publish(asked, MAC_DONE);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, INSIDE_AFTER), mac_queue(), ^{
        if (apps || asked != atomic_load(&mac_asked)) return;
        if (narrow) mac_start(asked, mac_inside(words), home, YES, MOST_INSIDE);
        NSUInteger named = 0;
        for (VladQuery *q in mac_queries) if (!q.inside) named += q.read;
        if (words.count == 1 && named < 8) mac_start(asked, mac_loose(text), home, NO, MOST_LOOSE);
    });
    // What has not come by now is not waited for.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, DEADLINE), mac_queue(), ^{
        if (asked != atomic_load(&mac_asked) || mac_finished()) return;
        for (VladQuery *q in mac_queries) {
            mac_gather(q);
            q.done = YES;
        }
        mac_stop();
        mac_publish(asked, MAC_DONE);
    });
}

// Starts a search and forgets the one before. An empty text only stops. Says
// the number of this question, which what is told later carries.
uint64_t vlad_mac_ask(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *wanted = vlad_string(text, n) ?: @"";
        uint64_t asked = atomic_fetch_add(&mac_asked, 1) + 1;
        [mac_lock() lock];
        mac_ready = nil;
        [mac_lock() unlock];
        dispatch_async(mac_queue(), ^{
            @autoreleasepool { mac_run(asked, wanted); }
        });
        return asked;
    }
}

// The latest results: their size, and as many bytes as fit in "out".
uint64_t vlad_mac_take(uint8_t *out, size_t cap) {
    @autoreleasepool {
        [mac_lock() lock];
        NSData *data = mac_ready;
        [mac_lock() unlock];
        if (!data) return 0;
        if (out && cap >= data.length) memcpy(out, data.bytes, data.length);
        return data.length;
    }
}

// ---- icons ----

// The icon of what is not a file, by the name of its symbol: white on a veil, as
// large as the icon of an app.
static NSImage *mac_symbol(NSString *name, size_t side) {
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        CGFloat inset = round(side * 0.09);
        NSRect plate = NSInsetRect(r, inset, inset);
        [[NSColor colorWithWhite:1 alpha:0.16] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:plate xRadius:side * 0.2 yRadius:side * 0.2] fill];
        NSImageSymbolConfiguration *look = [[NSImageSymbolConfiguration configurationWithPointSize:side * 0.4 weight:NSFontWeightMedium]
            configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
        NSImage *symbol = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:look];
        NSSize size = symbol.size;
        [symbol drawInRect:NSMakeRect((side - size.width) / 2, (side - size.height) / 2, size.width, size.height)];
        return symbol != nil;
    }];
}

// The symbol of a button, alone: its face is drawn by Blood.
static NSImage *mac_glyph(NSString *name, size_t side) {
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        NSImageSymbolConfiguration *look = [[NSImageSymbolConfiguration configurationWithPointSize:side * 0.62 weight:NSFontWeightSemibold]
            configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
        NSImage *symbol = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:look];
        NSSize size = symbol.size;
        [symbol drawInRect:NSMakeRect((side - size.width) / 2, (side - size.height) / 2, size.width, size.height)];
        return symbol != nil;
    }];
}

// An emoji, large and in its colours, with no plate; a sign, such as "→" or "⌘",
// in white on the plate of the symbols, but for a cell of the grid, which is
// one already. Centred by its ink, and never cut.
static NSImage *mac_emoji(NSString *text, size_t side, BOOL plate) {
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        CGContextRef to = NSGraphicsContext.currentContext.CGContext;
        CTLineRef (^set)(CGFloat) = ^CTLineRef(CGFloat size) {
            NSAttributedString *styled = [[NSAttributedString alloc] initWithString:text attributes:@{
                NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.whiteColor}];
            return CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)styled);
        };
        CTLineRef line = set(side * 0.8);
        BOOL colour = NO;
        for (id each in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
            CTFontRef font = (__bridge CTFontRef)((__bridge NSDictionary *)CTRunGetAttributes((__bridge CTRunRef)each))[(id)kCTFontAttributeName];
            if (font && (CTFontGetSymbolicTraits(font) & kCTFontColorGlyphsTrait)) colour = YES;
        }
        if (!colour) {
            if (plate) {
                CGFloat inset = round(side * 0.09);
                [[NSColor colorWithWhite:1 alpha:0.16] setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, inset, inset) xRadius:side * 0.2 yRadius:side * 0.2] fill];
            }
            CFRelease(line);
            line = set(side * (plate ? 0.56 : 0.64));
        }
        CGContextSetTextMatrix(to, CGAffineTransformIdentity);
        CGContextSetTextPosition(to, 0, 0);
        CGRect ink = CTLineGetImageBounds(line, to);
        CGFloat room = side * (colour ? 0.88 : 0.64), most = MAX(ink.size.width, ink.size.height);
        if (most > 0) {
            CGFloat fit = MIN(1, room / most);
            CGContextSaveGState(to);
            CGContextTranslateCTM(to, side / 2.0, side / 2.0);
            CGContextScaleCTM(to, fit, fit);
            CGContextSetTextPosition(to, -CGRectGetMidX(ink), -CGRectGetMidY(ink));
            CTLineDraw(line, to);
            CGContextRestoreGState(to);
        }
        CFRelease(line);
        return most > 0;
    }];
}

// A sample of a colour, "RRGGBB" or "RRGGBBAA", on the plate of the symbols. The
// light ring tells a black one from the glass; one that is see-through shows
// the squares under it.
static NSImage *mac_swatch(NSString *hex, size_t side) {
    unsigned long long n = 0;
    if ((hex.length != 6 && hex.length != 8) || ![[NSScanner scannerWithString:hex] scanHexLongLong:&n]) return nil;
    if (hex.length == 6) n = n << 8 | 255;
    NSColor *colour = [NSColor colorWithSRGBRed:(n >> 24 & 255) / 255.0 green:(n >> 16 & 255) / 255.0
        blue:(n >> 8 & 255) / 255.0 alpha:(n & 255) / 255.0];
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        CGFloat inset = round(side * 0.09), line = MAX(1, side / 32.0);
        NSRect plate = NSInsetRect(r, inset, inset);
        NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:plate xRadius:side * 0.2 yRadius:side * 0.2];
        [NSGraphicsContext saveGraphicsState];
        [shape addClip];
        if (colour.alphaComponent < 1) {
            CGFloat step = plate.size.width / 4;
            for (int x = 0; x < 4; x++) for (int y = 0; y < 4; y++) {
                [[NSColor colorWithSRGBRed:(x + y) % 2 ? 0.7 : 1 green:(x + y) % 2 ? 0.7 : 1 blue:(x + y) % 2 ? 0.7 : 1 alpha:1] setFill];
                NSRectFill(NSMakeRect(plate.origin.x + x * step, plate.origin.y + y * step, step, step));
            }
        }
        [colour setFill];
        NSRectFillUsingOperation(plate, NSCompositingOperationSourceOver);
        [NSGraphicsContext restoreGraphicsState];
        NSBezierPath *ring = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(plate, line / 2, line / 2)
            xRadius:side * 0.2 - line / 2 yRadius:side * 0.2 - line / 2];
        ring.lineWidth = line;
        [[NSColor colorWithWhite:1 alpha:0.55] setStroke];
        [ring stroke];
        return YES;
    }];
}

// The system draws them away from the main thread, at exact pixels, and a few
// are kept here. The colours come out as Blood takes them: not multiplied.
static NSData *mac_draw_icon(NSString *path, size_t side) {
    NSString *file = [path hasPrefix:@"x-apple.systempreferences:"] ? @"/System/Applications/System Settings.app" : path;
    if ([path hasPrefix:@"app:"]) {
        // By its bundle. None when it is not on this Mac.
        file = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:[path substringFromIndex:4]].path;
        if (!file) return nil;
    }
    NSImage *icon = [path hasPrefix:@"emoji:"] ? mac_emoji([path substringFromIndex:6], side, YES)
        : [path hasPrefix:@"cell:"] ? mac_emoji([path substringFromIndex:5], side, NO)
        : [path hasPrefix:@"tint:"] ? mac_swatch([path substringFromIndex:5], side)
        : [path hasPrefix:@"glyph:"] ? mac_glyph([path substringFromIndex:6], side) : [path hasPrefix:@"symbol:"] ? mac_symbol([path substringFromIndex:7], side) : [NSWorkspace.sharedWorkspace iconForFile:file];
    if (!icon) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:side * side * 4];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(data.mutableBytes, side, side, 8, side * 4, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!to) return nil;
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:NO];
    [icon drawInRect:NSMakeRect(0, 0, side, side) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(to);
    uint8_t *p = data.mutableBytes;
    for (size_t i = 0; i < side * side * 4; i += 4) {
        uint8_t a = p[i + 3];
        if (!a || a == 255) continue;
        for (int c = 0; c < 3; c++) p[i + c] = (uint8_t)MIN((p[i + c] * 255 + a / 2) / a, 255);
    }
    return data;
}

static NSCache<NSString *, NSData *> *mac_icons(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 160;
        cache.totalCostLimit = 4 * 1024 * 1024;
    });
    return cache;
}

// 1 and the pixels when it is ready; 0 when it is on its way, and then it is
// told when it arrives.
uint64_t vlad_mac_icon(const uint8_t *path, size_t n, uint64_t side, uint8_t *out, size_t cap) {
    if (!out || !side || side > 256 || cap < side * side * 4) return 0;
    @autoreleasepool {
        NSString *file = vlad_string(path, n);
        if (!file.length) return 0;
        NSString *key = [NSString stringWithFormat:@"%llu %@", side, file];
        NSData *ready = [mac_icons() objectForKey:key];
        if (ready) {
            memcpy(out, ready.bytes, side * side * 4);
            return 1;
        }
        static NSMutableSet<NSString *> *coming;
        static dispatch_queue_t painter;
        if (!coming) {
            coming = [NSMutableSet set];
            painter = dispatch_queue_create("com.chrsx3.vlad.icons",
                dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        }
        @synchronized (coming) {
            if ([coming containsObject:key]) return 0;
            [coming addObject:key];
        }
        dispatch_async(painter, ^{
            @autoreleasepool {
                NSData *drawn = mac_draw_icon(file, side);
                // One that cannot be drawn is kept clear, or it would be asked forever.
                if (!drawn) drawn = [NSMutableData dataWithLength:side * side * 4];
                [mac_icons() setObject:drawn forKey:key cost:drawn.length];
                // Here and not later: one the cache let go of can be asked again.
                @synchronized (coming) { [coming removeObject:key]; }
                dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_MAC_NEWS, 0, 1); });
            }
        });
        return 0;
    }
}

// ---- opening and looking ----

// What opens: a path of a file that is there, or a pane of System Settings.
// Nothing else, whatever the line says.
NSURL *vlad_mac_target(NSString *path) {
    if ([path hasPrefix:@"x-apple.systempreferences:"]) return [NSURL URLWithString:path];
    if (![path hasPrefix:@"/"] || ![NSFileManager.defaultManager fileExistsAtPath:path]) return nil;
    return [NSURL fileURLWithPath:path];
}

// Opening is always something the person asked for. It goes through the system,
// which brings the app that opens it to the front.
uint64_t vlad_mac_open(const uint8_t *path, size_t n) {
    @autoreleasepool {
        NSURL *url = vlad_mac_target(vlad_string(path, n));
        if (!url) return 0;
        NSWorkspaceOpenConfiguration *how = [NSWorkspaceOpenConfiguration configuration];
        [NSWorkspace.sharedWorkspace openURL:url configuration:how completionHandler:nil];
        return 1;
    }
}

// ---- commands ----

// Starts one of the system's own tools, without waiting for it.
static BOOL mac_launch(NSString *tool, NSArray<NSString *> *with) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:tool];
    task.arguments = with;
    return [task launchAndReturnError:nil];
}

// The system gives no public way to lock the screen at once; this is the one its
// own menu uses. Without it there is nothing to run, and 0 says so.
static int (*mac_locker(void))(void) {
    static void *login;
    if (!login) login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY);
    return login ? (int (*)(void))dlsym(login, "SACLockScreenImmediate") : NULL;
}

// For tools/check_search.m, which must not lock anything.
int vlad_can_lock(void) { return mac_locker() != NULL; }

// The commands of the launcher: these and no other, whatever comes.
uint64_t vlad_mac_run(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *what = vlad_string(text, n);
        if ([what isEqualToString:@"sleep"]) return mac_launch(@"/usr/bin/pmset", @[@"sleepnow"]);
        if ([what isEqualToString:@"dark"]) return mac_launch(@"/usr/bin/pmset", @[@"displaysleepnow"]);
        if ([what isEqualToString:@"circle"]) return vlad_circle();
        if ([what isEqualToString:@"translate"]) return vlad_circle_translate();
        if ([what isEqualToString:@"tongues"]) return vlad_translate_get(@"en", @"es");
        if ([what isEqualToString:@"colour"]) return vlad_dropper();
        if (vlad_system(what)) return 1;
        if (vlad_place_run(what)) return 1;
        if (vlad_shoot(what)) return 1;
        if (![what isEqualToString:@"lock"]) return 0;
        int (*lock)(void) = mac_locker();
        if (!lock) return 0;
        lock();
        return 1;
    }
}

// Whether macOS has this shortcut for itself, such as Command + Space for
// Spotlight. held: 1 Control, 2 Option, 4 Shift, 8 Command.
uint64_t vlad_hotkey_used(uint64_t code, uint64_t held) {
    CFArrayRef list = NULL;
    if (CopySymbolicHotKeys(&list) != noErr || !list) return 0;
    NSArray<NSDictionary *> *all = CFBridgingRelease(list);
    NSInteger wanted = (held & 1 ? controlKey : 0) | (held & 2 ? optionKey : 0) | (held & 4 ? shiftKey : 0) | (held & 8 ? cmdKey : 0);
    for (NSDictionary *one in all) {
        if (![one[(__bridge id)kHISymbolicHotKeyEnabled] boolValue]) continue;
        if ([one[(__bridge id)kHISymbolicHotKeyCode] unsignedLongLongValue] != code) continue;
        NSInteger mods = [one[(__bridge id)kHISymbolicHotKeyModifiers] integerValue];
        if ((mods & (controlKey | optionKey | shiftKey | cmdKey)) == wanted) return 1;
    }
    return 0;
}

@interface VladLook : NSResponder <QLPreviewPanelDataSource, QLPreviewPanelDelegate>
@property (strong) NSURL *file;
@property (strong) NSRunningApplication *before;
@property BOOL up;
@end

@implementation VladLook
- (BOOL)acceptsPreviewPanelControl:(QLPreviewPanel *)panel { return YES; }
- (void)beginPreviewPanelControl:(QLPreviewPanel *)panel {
    panel.dataSource = self;
    panel.delegate = self;
}
- (void)endPreviewPanelControl:(QLPreviewPanel *)panel {}
- (NSInteger)numberOfPreviewItemsInPreviewPanel:(QLPreviewPanel *)panel { return self.file ? 1 : 0; }
- (id<QLPreviewItem>)previewPanel:(QLPreviewPanel *)panel previewItemAtIndex:(NSInteger)index { return self.file; }
@end

static VladLook *mac_look;

// The look is over: the keyboard goes back to where it was.
static void mac_look_over(void) {
    if (!mac_look.up) return;
    mac_look.up = NO;
    mac_look.file = nil;
    NSPanel *panel = vlad_panel();
    // Closed from here and not by going to another app: the panel takes the
    // keyboard again.
    if (NSApp.isActive) {
        [mac_look.before activateWithOptions:0];
        [panel makeKeyWindow];
    }
    mac_look.before = nil;
    vlad_tell(VLAD_MAC_NEWS, 0, 2);
}

// Whether Quick Look is up. It is also where its closing is noticed.
uint64_t vlad_mac_looking(void) {
    if (!mac_look.up) return 0;
    if ([QLPreviewPanel sharedPreviewPanelExists] && QLPreviewPanel.sharedPreviewPanel.isVisible) return 1;
    mac_look_over();
    return 0;
}

// Shows a file with Quick Look, above the island; asked again, or with another
// file, it closes or turns to it.
uint64_t vlad_mac_look(const uint8_t *path, size_t n) {
    @autoreleasepool {
        NSString *file = vlad_string(path, n);
        NSPanel *panel = vlad_panel();
        if (!panel || ![file hasPrefix:@"/"] || ![NSFileManager.defaultManager fileExistsAtPath:file]) return 0;
        if (!mac_look) {
            mac_look = [VladLook new];
            [NSNotificationCenter.defaultCenter addObserverForName:NSWindowWillCloseNotification object:nil queue:nil
                usingBlock:^(NSNotification *note) {
                    if (![note.object isKindOfClass:QLPreviewPanel.class]) return;
                    dispatch_async(dispatch_get_main_queue(), ^{ mac_look_over(); });
                }];
        }
        NSURL *url = [NSURL fileURLWithPath:file];
        vlad_later(^{
            vlad_hold(0);
            QLPreviewPanel *look = QLPreviewPanel.sharedPreviewPanel;
            if (look.isVisible && [mac_look.file isEqual:url]) {
                [look close];
                mac_look_over();
                return;
            }
            mac_look.file = url;
            if (!mac_look.up) {
                mac_look.before = NSWorkspace.sharedWorkspace.frontmostApplication;
                mac_look.up = YES;
            }
            if (panel.nextResponder != mac_look) {
                mac_look.nextResponder = panel.nextResponder;
                panel.nextResponder = mac_look;
            }
            [NSApp activateIgnoringOtherApps:YES];
            look.level = panel.level + 1;
            look.hidesOnDeactivate = YES;
            [look makeKeyAndOrderFront:nil];
            [look reloadData];
        });
        return 1;
    }
}
