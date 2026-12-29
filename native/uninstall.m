// Uninstalling an app from the launcher: which apps may go, what each one left
// in ~/Library and moving them to the Trash, as uninstall.blood asks. All that
// reads the disk does it away from the main thread. Nothing is ever deleted:
// only moved to the Trash, and when in doubt nothing is touched. What is moved
// is looked up again just before, so that nothing but what is found to be of
// that app can be named from outside. No password is asked for.
#import <AppKit/AppKit.h>
#include <libproc.h>
#include <stdatomic.h>
#include <sys/stat.h>

#import "vlad.h"

// As in uninstall.blood.
enum { UNINSTALL_APPS = 1, UNINSTALL_PLAN = 2 };
enum { PIECE_DATA = 1, PIECE_BY_NAME = 2, PIECE_PARTIAL = 4 };
static const double UNINSTALL_LIMIT = 6;
static const NSUInteger UNINSTALL_MOST = 500;

// Where an app may leave things, under ~/Library, and no more.
static NSString *const FOLDERS[] = { @"Application Support", @"Caches", @"Preferences", @"Logs", @"Containers", @"Group Containers",
    @"Saved Application State", @"HTTPStorages", @"WebKit", @"Application Scripts", @"LaunchAgents" };

static NSString *pretend_home;
static NSArray<NSString *> *pretend_roots;
static NSArray<NSString *> *(^pretend_running)(void);
static BOOL (^pretend_trash)(NSURL *url);
static double limit = UNINSTALL_LIMIT;

// For tools/check_uninstall.m, which must touch neither /Applications, ~/Library
// nor the Trash: "home" and "roots" are made up, "running" says the paths of the
// open apps and "trash" stands for the Trash. Nil puts the real ones back.
void vlad_uninstall_pretend(NSString *home, NSArray<NSString *> *roots, NSArray<NSString *> *(^running)(void), BOOL (^trash)(NSURL *), double seconds) {
    pretend_home = [home copy];
    pretend_roots = [roots copy];
    pretend_running = [running copy];
    pretend_trash = [trash copy];
    limit = home ? seconds : UNINSTALL_LIMIT;
}

static NSString *un_home(void) { return pretend_home ?: NSHomeDirectory(); }
static NSArray<NSString *> *un_roots(void) {
    return pretend_roots ?: @[@"/Applications", [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]];
}

static dispatch_queue_t un_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("vlad.uninstall", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0)); });
    return queue;
}

// What the main thread hands to Blood, and the turn that a closing makes old.
static NSData *un_apps, *un_plan;
static atomic_uint_fast64_t un_turn;

// ---- paths ----

static BOOL un_link(NSString *path) {
    struct stat st;
    return lstat(path.fileSystemRepresentation, &st) == 0 && S_ISLNK(st.st_mode);
}

static BOOL un_folder(NSString *path) {
    struct stat st;
    return lstat(path.fileSystemRepresentation, &st) == 0 && S_ISDIR(st.st_mode);
}

static BOOL un_there(NSString *path) {
    struct stat st;
    return lstat(path.fileSystemRepresentation, &st) == 0;
}

static NSString *un_real(NSString *path) {
    char out[PATH_MAX];
    if (!realpath(path.fileSystemRepresentation, out)) return nil;
    return [NSFileManager.defaultManager stringWithFileSystemRepresentation:out length:strlen(out)];
}

// The entry "name" of "folder" is that very thing: no link and nowhere else.
static BOOL un_inside(NSString *folder, NSString *name) {
    if (!name.length || [name isEqualToString:@"."] || [name isEqualToString:@".."] || [name containsString:@"/"]) return NO;
    NSString *path = [folder stringByAppendingPathComponent:name];
    if (!un_there(path) || un_link(path)) return NO;
    NSString *real = un_real(folder);
    return real && [un_real(path) isEqualToString:[real stringByAppendingPathComponent:name]];
}

static BOOL un_control(NSString *text) {
    return [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound;
}

// ---- apps ----

@interface VladApp : NSObject
@property (strong) NSString *path, *bundle, *name, *called;
@end
@implementation VladApp
@end

// Two words or more of plain letters, none empty: nothing that could be read as
// a path or match what it should not.
static BOOL un_bundle_ok(NSString *bundle) {
    if (!bundle.length || bundle.length > 155) return NO;
    NSCharacterSet *plain = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_"];
    if ([bundle rangeOfCharacterFromSet:plain.invertedSet].location != NSNotFound) return NO;
    NSArray<NSString *> *parts = [bundle componentsSeparatedByString:@"."];
    if (parts.count < 2) return NO;
    for (NSString *part in parts) if (!part.length) return NO;
    return YES;
}

// Read from the file and never from what NSBundle keeps.
static VladApp *un_read(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:[path stringByAppendingPathComponent:@"Contents/Info.plist"]];
    NSDictionary *info = data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil] : nil;
    if (![info isKindOfClass:NSDictionary.class]) return nil;
    NSString *bundle = info[@"CFBundleIdentifier"];
    if (![bundle isKindOfClass:NSString.class]) return nil;
    VladApp *app = [VladApp new];
    app.path = path;
    app.bundle = bundle;
    app.name = path.lastPathComponent.stringByDeletingPathExtension;
    NSString *called = info[@"CFBundleName"];
    app.called = [called isKindOfClass:NSString.class] ? called : app.name;
    return app;
}

// The apps of a folder and of the folders right inside it. A link is left alone.
static void un_walk(NSString *folder, int depth, NSMutableArray<VladApp *> *out) {
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
        if ([name hasPrefix:@"."] || out.count >= UNINSTALL_MOST) continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        if (!un_folder(path)) continue;
        if ([name.pathExtension.lowercaseString isEqualToString:@"app"]) {
            VladApp *app = un_read(path);
            if (app) [out addObject:app];
        } else if (depth > 0) un_walk(path, depth - 1, out);
    }
}

static NSArray<VladApp *> *un_installed(void) {
    NSMutableArray<VladApp *> *out = [NSMutableArray array];
    for (NSString *root in un_roots()) un_walk(root, 1, out);
    return out;
}

static BOOL un_ours(NSString *bundle, NSString *path) {
    NSString *mine = NSBundle.mainBundle.bundleIdentifier.lowercaseString, *its = bundle.lowercaseString;
    if ([its isEqualToString:@"com.chrsx3.vlad"] || [its hasPrefix:@"com.chrsx3.vlad."] || (mine && [its isEqualToString:mine])) return YES;
    return [path isEqualToString:NSBundle.mainBundle.bundlePath];
}

// The app at "path" if it may be uninstalled: in one of the folders of apps or
// right inside one, no link, not of Apple and not Vlad.
static VladApp *un_allowed(NSString *path) {
    if (!path.length || un_control(path) || ![path.pathExtension.lowercaseString isEqualToString:@"app"]) return nil;
    NSString *folder = path.stringByDeletingLastPathComponent, *root = nil;
    for (NSString *one in un_roots()) {
        if ([folder isEqualToString:one]) root = one;
        else if ([folder.stringByDeletingLastPathComponent isEqualToString:one] && ![folder.pathExtension.lowercaseString isEqualToString:@"app"]
            && un_folder(folder) && un_inside(one, folder.lastPathComponent)) root = one;
    }
    if (!root || !un_folder(path) || !un_inside(folder, path.lastPathComponent)) return nil;
    VladApp *app = un_read(path);
    if (!app || !un_bundle_ok(app.bundle) || [app.bundle.lowercaseString hasPrefix:@"com.apple."] || un_ours(app.bundle, path)) return nil;
    return app;
}

// ---- open apps ----

// Whether it, or anything inside it, is running. On the main thread.
static BOOL un_open(VladApp *app) {
    NSString *within = [app.path stringByAppendingString:@"/"];
    if (pretend_running) {
        for (NSString *path in pretend_running()) if ([path isEqualToString:app.path] || [path hasPrefix:within]) return YES;
        return NO;
    }
    for (NSRunningApplication *one in NSWorkspace.sharedWorkspace.runningApplications) {
        NSString *path = one.bundleURL.path;
        if (one.terminated) continue;
        if ([one.bundleIdentifier.lowercaseString isEqualToString:app.bundle.lowercaseString] || [path isEqualToString:app.path] || [path hasPrefix:within]) return YES;
    }
    // What has no place in the Dock nor a bundle of its own.
    int most = proc_listallpids(NULL, 0);
    if (most <= 0) return NO;
    NSMutableData *room = [NSMutableData dataWithLength:(most + 64) * sizeof(pid_t)];
    pid_t *pids = room.mutableBytes;
    int count = proc_listallpids(pids, (int)room.length);
    NSString *real = [un_real(app.path) stringByAppendingString:@"/"];
    for (int i = 0; i < count; i++) {
        char at[PROC_PIDPATHINFO_MAXSIZE];
        if (proc_pidpath(pids[i], at, sizeof at) <= 0) continue;
        NSString *path = [NSFileManager.defaultManager stringWithFileSystemRepresentation:at length:strlen(at)];
        if ([path hasPrefix:within] || (real && [path hasPrefix:real])) return YES;
    }
    return NO;
}

// ---- what it left ----

@interface VladPiece : NSObject
@property (strong) NSString *path;
@property int flags;
@property uint64_t bytes;
@end
@implementation VladPiece
@end

// Every other app known of this Mac.
static NSArray<VladApp *> *un_others(VladApp *app) {
    NSMutableArray<VladApp *> *all = [un_installed() mutableCopy];
    if (!pretend_roots) {
        un_walk(@"/System/Applications", 1, all);
        for (NSURL *url in [NSWorkspace.sharedWorkspace URLsForApplicationsWithBundleIdentifier:app.bundle]) {
            NSString *path = url.path;
            if ([path containsString:@"/.Trash/"] || [path containsString:@"/.Trashes/"]) continue;
            VladApp *one = un_read(path);
            if (one) [all addObject:one];
        }
    }
    NSString *mine = un_real(app.path);
    NSMutableArray<VladApp *> *out = [NSMutableArray array];
    for (VladApp *one in all) if (![un_real(one.path) isEqualToString:mine]) [out addObject:one];
    return out;
}

static BOOL un_same(NSString *a, NSString *b) { return [a caseInsensitiveCompare:b] == NSOrderedSame; }

static NSString *un_vendor(NSString *bundle) {
    NSArray<NSString *> *parts = [bundle.lowercaseString componentsSeparatedByString:@"."];
    return parts.count < 2 ? bundle.lowercaseString : [NSString stringWithFormat:@"%@.%@", parts[0], parts[1]];
}

// A folder named as the app is offered only if the name can hardly be of anyone
// else: four letters or more, no other app called so or that starts so, none of
// the same maker, and not the name of a maker or of a folder of the system.
static BOOL un_by_name(VladApp *app, NSArray<VladApp *> *others) {
    NSUInteger letters = 0;
    for (NSUInteger i = 0; i < app.name.length; i++)
        if ([NSCharacterSet.letterCharacterSet characterIsMember:[app.name characterAtIndex:i]]) letters++;
    if (letters < 4) return NO;
    for (NSString *taken in @[@"apple", @"google", @"microsoft", @"adobe", @"mozilla", @"jetbrains", @"caches", @"logs", @"data", @"temp", @"backups"])
        if (un_same(app.name, taken)) return NO;
    NSString *starts = [app.name.lowercaseString stringByAppendingString:@" "];
    for (VladApp *one in others) {
        if (un_same(one.name, app.name) || un_same(one.called, app.name)) return NO;
        if ([one.name.lowercaseString hasPrefix:starts] || [one.called.lowercaseString hasPrefix:starts]) return NO;
        if ([un_vendor(one.bundle) isEqualToString:un_vendor(app.bundle)]) return NO;
        NSArray<NSString *> *parts = [one.bundle componentsSeparatedByString:@"."];
        if (parts.count > 1 && un_same(parts[1], app.name)) return NO;
    }
    return YES;
}

// A group of apps: the bundle itself, or it after "group." or the team.
static BOOL un_group(NSString *name, NSString *bundle) {
    if ([name isEqualToString:bundle] || [name isEqualToString:[@"group." stringByAppendingString:bundle]]) return YES;
    if (name.length < 11 || [name characterAtIndex:10] != '.') return NO;
    NSCharacterSet *team = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"];
    if ([[name substringToIndex:10] rangeOfCharacterFromSet:team.invertedSet].location != NSNotFound) return NO;
    NSString *rest = [name substringFromIndex:11];
    return [rest isEqualToString:bundle] || [rest isEqualToString:[@"group." stringByAppendingString:bundle]];
}

// What the app left in ~/Library, without its sizes. "shared" says that another
// app has its bundle, and then there is nothing; "denied" takes the folders that
// macOS would not let be read.
static NSArray<VladPiece *> *un_pieces(VladApp *app, BOOL *shared, NSMutableArray<NSString *> *denied) {
    NSArray<VladApp *> *others = un_others(app);
    *shared = NO;
    for (VladApp *one in others) if (un_same(one.bundle, app.bundle)) *shared = YES;
    NSMutableArray<VladPiece *> *out = [NSMutableArray array];
    if (*shared) return out;
    BOOL named = un_by_name(app, others);
    NSString *library = [un_home() stringByAppendingPathComponent:@"Library"];
    NSString *real = [un_real(un_home()) stringByAppendingPathComponent:@"Library"];
    NSArray<NSString *> *exact = @[app.bundle, [app.bundle stringByAppendingString:@".plist"],
        [app.bundle stringByAppendingString:@".savedState"], [app.bundle stringByAppendingString:@".binarycookies"]];
    for (size_t f = 0; f < sizeof FOLDERS / sizeof *FOLDERS; f++) {
        NSString *folder = [library stringByAppendingPathComponent:FOLDERS[f]];
        // A link anywhere on the way, and the folder is left alone.
        if (!un_folder(library) || !un_folder(folder) || ![un_real(folder) isEqualToString:[real stringByAppendingPathComponent:FOLDERS[f]]]) continue;
        NSError *error = nil;
        NSArray<NSString *> *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:&error];
        if (!names) {
            [denied addObject:FOLDERS[f]];
            continue;
        }
        BOOL group = [FOLDERS[f] isEqualToString:@"Group Containers"];
        BOOL takes_name = named && ([FOLDERS[f] isEqualToString:@"Application Support"] || [FOLDERS[f] isEqualToString:@"Caches"] || [FOLDERS[f] isEqualToString:@"Logs"]);
        for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
            BOOL mine = group ? un_group(name, app.bundle) : [exact containsObject:name];
            BOOL by_name = !mine && takes_name && [name isEqualToString:app.name];
            if (!mine && !by_name) continue;
            BOOL another = NO;
            for (VladApp *one in others) if (un_same(one.bundle, name)) another = YES;
            if (another || un_control(name) || !un_inside(folder, name)) continue;
            VladPiece *piece = [VladPiece new];
            piece.path = [folder stringByAppendingPathComponent:name];
            BOOL data = group || [FOLDERS[f] isEqualToString:@"Application Support"] || [FOLDERS[f] isEqualToString:@"Containers"];
            piece.flags = (data ? PIECE_DATA : 0) | (by_name ? PIECE_BY_NAME : 0);
            [out addObject:piece];
        }
    }
    return out;
}

// What it takes on the disk. Links are not followed. "short" if it could not all
// be read, or there was no time left, or the launcher closed.
static uint64_t un_size(NSString *path, NSDate *until, uint64_t turn, BOOL *cut) {
    NSArray<NSURLResourceKey> *keys = @[NSURLTotalFileAllocatedSizeKey, NSURLIsRegularFileKey];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSDictionary *own = [url resourceValuesForKeys:keys error:nil];
    if ([own[NSURLIsRegularFileKey] boolValue]) return [own[NSURLTotalFileAllocatedSizeKey] unsignedLongLongValue];
    __block BOOL lost = NO;
    NSDirectoryEnumerator *all = [NSFileManager.defaultManager enumeratorAtURL:url includingPropertiesForKeys:keys options:0
        errorHandler:^BOOL(NSURL *at, NSError *error) { lost = YES; return YES; }];
    uint64_t total = 0, seen = 0;
    for (NSURL *one in all) {
        @autoreleasepool {
            if (!(++seen % 256) && (until.timeIntervalSinceNow < 0 || atomic_load(&un_turn) != turn)) {
                lost = YES;
                break;
            }
            NSDictionary *is = [one resourceValuesForKeys:keys error:nil];
            if ([is[NSURLIsRegularFileKey] boolValue]) total += [is[NSURLTotalFileAllocatedSizeKey] unsignedLongLongValue];
        }
    }
    *cut = lost || until.timeIntervalSinceNow < 0;
    return total;
}

// ---- what is asked ----

static void un_publish(uint64_t turn, int what, NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (atomic_load(&un_turn) != turn) return;
        NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
        if (what == UNINSTALL_APPS) un_apps = data;
        else un_plan = data;
        vlad_tell(what == UNINSTALL_APPS ? VLAD_UNINSTALL_APPS : VLAD_UNINSTALL, 0, 0);
    });
}

// Lists the apps that may be uninstalled: a line "1" and one for each, with its
// bundle, its name and its place.
uint64_t vlad_uninstall_apps(void) {
    uint64_t turn = atomic_load(&un_turn);
    dispatch_async(un_queue(), ^{
        @autoreleasepool {
            if (atomic_load(&un_turn) != turn) return;
            NSMutableString *out = [NSMutableString stringWithString:@"1\n"];
            for (VladApp *one in un_installed()) {
                if (!un_allowed(one.path)) continue;
                [out appendFormat:@"%@\t%@\t%@\n", one.bundle, vlad_reach_clean(one.name), one.path];
            }
            un_publish(turn, UNINSTALL_APPS, out);
        }
    });
    return 1;
}

// Reads what the app at "path" left and how much each thing takes. A line "1",
// whether it may go, is open and shares its bundle, the home and the folders
// that could not be read; then the app and each thing: kind, path, bytes and
// flags. The first answer is the app alone if it may not go.
uint64_t vlad_uninstall_scan(const uint8_t *path, size_t n) {
    @autoreleasepool {
        NSString *at = vlad_string(path, n);
        uint64_t turn = atomic_load(&un_turn);
        dispatch_async(un_queue(), ^{
            @autoreleasepool {
                if (atomic_load(&un_turn) != turn) return;
                NSString *home = un_home();
                VladApp *app = un_allowed(at);
                if (!app) {
                    un_publish(turn, UNINSTALL_PLAN, [NSString stringWithFormat:@"1\t0\t0\t0\t%@\t\nA\t%@\t0\t0\n", home, at]);
                    return;
                }
                BOOL shared = NO;
                NSMutableArray<NSString *> *denied = [NSMutableArray array];
                NSArray<VladPiece *> *pieces = un_pieces(app, &shared, denied);
                NSDate *until = [NSDate dateWithTimeIntervalSinceNow:limit];
                BOOL cut = NO;
                uint64_t bytes = un_size(app.path, until, turn, &cut);
                NSMutableString *rest = [NSMutableString stringWithFormat:@"A\t%@\t%llu\t%d\n", app.path, bytes, cut ? PIECE_PARTIAL : 0];
                for (VladPiece *piece in pieces) {
                    BOOL short_of = NO;
                    uint64_t size = un_size(piece.path, until, turn, &short_of);
                    [rest appendFormat:@"R\t%@\t%llu\t%d\n", piece.path, size, piece.flags | (short_of ? PIECE_PARTIAL : 0)];
                }
                if (atomic_load(&un_turn) != turn) return;
                __block BOOL open = NO;
                dispatch_sync(dispatch_get_main_queue(), ^{ open = un_open(app); });
                un_publish(turn, UNINSTALL_PLAN, [NSString stringWithFormat:@"1\t1\t%d\t%d\t%@\t%@\n%@", open ? 1 : 0, shared ? 1 : 0, home,
                    [denied componentsJoinedByString:@", "], rest]);
            }
        });
        return 1;
    }
}

// Writes what was read into "out" and says how many bytes it has, fitting or not.
uint64_t vlad_uninstall_take(uint64_t what, uint8_t *out, size_t cap) {
    NSData *data = what == UNINSTALL_APPS ? un_apps : un_plan;
    if (data.length && data.length <= cap) memcpy(out, data.bytes, data.length);
    return data.length;
}

// Whether the app at "path" is open now. On the main thread.
uint64_t vlad_uninstall_open(const uint8_t *path, size_t n) {
    @autoreleasepool {
        VladApp *app = un_allowed(vlad_string(path, n));
        return app && un_open(app) ? 1 : 0;
    }
}

// Lets go of what was read and stops reading. What is being moved goes on.
uint64_t vlad_uninstall_forget(void) {
    atomic_fetch_add(&un_turn, 1);
    un_apps = nil;
    un_plan = nil;
    return 1;
}

static void un_told(uint64_t what, uint64_t n) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000 + MIN(n, 999), 0); });
}

static BOOL un_trash(NSString *path) {
    NSURL *url = [NSURL fileURLWithPath:path];
    if (pretend_trash) return pretend_trash(url);
    return [NSFileManager.defaultManager trashItemAtURL:url resultingItemURL:nil error:nil];
}

// Moves to the Trash the app and what was chosen of what it left: a first line
// with its bundle and its path, and then one path for each thing. Everything is
// looked at again first. The app goes first: if it stays, so does the rest.
uint64_t vlad_uninstall_move(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSArray<NSString *> *lines = [vlad_string(text, n) componentsSeparatedByString:@"\n"];
        NSArray<NSString *> *head = [lines.firstObject componentsSeparatedByString:@"\t"];
        if (head.count != 2) return 0;
        NSMutableArray<NSString *> *chosen = [NSMutableArray array];
        for (NSUInteger i = 1; i < lines.count; i++) if (lines[i].length) [chosen addObject:lines[i]];
        dispatch_async(un_queue(), ^{
            @autoreleasepool {
                VladApp *app = un_allowed(head[1]);
                if (!app || ![app.bundle isEqualToString:head[0]]) {
                    un_told(VLAD_DEED_UNINSTALL_CHANGED, 0);
                    return;
                }
                BOOL shared = NO;
                NSArray<VladPiece *> *pieces = un_pieces(app, &shared, [NSMutableArray array]);
                NSMutableSet<NSString *> *found = [NSMutableSet set];
                for (VladPiece *piece in pieces) [found addObject:piece.path];
                __block BOOL open = NO;
                // Looked at right before it is moved.
                dispatch_sync(dispatch_get_main_queue(), ^{ open = un_open(app); });
                BOOL gone = !open && un_trash(app.path);
                if (open) un_told(VLAD_DEED_UNINSTALL_OPEN, 0);
                else if (!gone) un_told(VLAD_DEED_UNINSTALL_STAYED, 0);
                else {
                    uint64_t stayed = 0;
                    for (NSString *path in chosen) {
                        // One that is gone by itself is not one that stayed.
                        if (!un_there(path)) continue;
                        if (![found containsObject:path] || !un_inside(path.stringByDeletingLastPathComponent, path.lastPathComponent) || !un_trash(path)) stayed++;
                    }
                    un_told(VLAD_DEED_UNINSTALLED, stayed);
                }
            }
        });
        return 1;
    }
}
