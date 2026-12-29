// Checks the native side of uninstalling (native/uninstall.m) on a made up home
// and made up apps in VLAD_WORK, with another folder for the Trash. It never
// touches /Applications, ~/Library nor the Trash of this Mac.
#import <AppKit/AppKit.h>
#include <stdio.h>

#import "vlad.h"

uint64_t vlad_uninstall_apps(void);
uint64_t vlad_uninstall_scan(const uint8_t *path, size_t n);
uint64_t vlad_uninstall_take(uint64_t what, uint8_t *out, size_t cap);
uint64_t vlad_uninstall_open(const uint8_t *path, size_t n);
uint64_t vlad_uninstall_forget(void);
uint64_t vlad_uninstall_move(const uint8_t *text, size_t n);
uint64_t vlad_heard(uint64_t *out, size_t cap);
void vlad_uninstall_pretend(NSString *home, NSArray<NSString *> *roots, NSArray<NSString *> *(^running)(void), BOOL (^trash)(NSURL *), double seconds);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static NSString *work, *home, *apps, *mine, *trash;
static NSMutableArray<NSString *> *running;
static NSMutableSet<NSString *> *refuses;
static int moved;

static NSFileManager *fm(void) { return NSFileManager.defaultManager; }
static NSString *in(NSString *folder, NSString *name) { return [folder stringByAppendingPathComponent:name]; }
static NSString *lib(NSString *rest) { return in(in(home, @"Library"), rest); }

static void make_folder(NSString *path) { [fm() createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil]; }
static void make_file(NSString *path) {
    make_folder(path.stringByDeletingLastPathComponent);
    [[NSMutableData dataWithLength:3000] writeToFile:path atomically:NO];
}
static void make_link(NSString *at, NSString *to) {
    make_folder(at.stringByDeletingLastPathComponent);
    [fm() createSymbolicLinkAtPath:at withDestinationPath:to error:nil];
}
static BOOL there(NSString *path) { return [fm() attributesOfItemAtPath:path error:nil] != nil; }

static NSString *make_app(NSString *folder, NSString *name, NSString *bundle, NSString *called) {
    NSString *path = in(folder, [name stringByAppendingString:@".app"]);
    make_folder(in(path, @"Contents/MacOS"));
    make_file(in(path, @"Contents/MacOS/bin"));
    NSMutableDictionary *info = [@{ @"CFBundleName": called ?: name } mutableCopy];
    if (bundle) info[@"CFBundleIdentifier"] = bundle;
    [info writeToFile:in(path, @"Contents/Info.plist") atomically:NO];
    return path;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// Waits for that news and says what came with it; -1 if it never came.
static long long waited(uint64_t news) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];
    while (end.timeIntervalSinceNow > 0) {
        pump(0.02);
        uint64_t out[3];
        while (vlad_heard(out, 3)) if (out[0] == news) return (long long)out[1];
    }
    return -1;
}

static NSArray<NSString *> *taken(uint64_t what) {
    static uint8_t out[1 << 20];
    uint64_t n = vlad_uninstall_take(what, out, sizeof out);
    if (n > sizeof out) return @[];
    NSString *text = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    NSMutableArray *lines = [[text componentsSeparatedByString:@"\n"] mutableCopy];
    if ([lines.lastObject isEqual:@""]) [lines removeLastObject];
    return lines;
}

static NSArray<NSString *> *listed(void) {
    vlad_uninstall_apps();
    return waited(VLAD_UNINSTALL_APPS) < 0 ? @[] : taken(1);
}

static BOOL offered(NSArray<NSString *> *lines, NSString *path) {
    for (NSString *line in lines) if ([[line componentsSeparatedByString:@"\t"].lastObject isEqualToString:path]) return YES;
    return NO;
}

static NSArray<NSString *> *scan(NSString *path) {
    NSData *data = [path dataUsingEncoding:NSUTF8StringEncoding];
    vlad_uninstall_scan(data.bytes, data.length);
    return waited(VLAD_UNINSTALL) < 0 ? @[] : taken(2);
}

static NSArray<NSString *> *head(NSArray<NSString *> *plan) { return [plan.firstObject componentsSeparatedByString:@"\t"]; }
static BOOL allowed(NSArray<NSString *> *plan) { return head(plan).count == 6 && [head(plan)[1] isEqual:@"1"]; }

// What was left, as the paths under Library, each with its flags.
static NSDictionary<NSString *, NSNumber *> *left(NSArray<NSString *> *plan) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *line in plan) {
        NSArray<NSString *> *f = [line componentsSeparatedByString:@"\t"];
        if (f.count == 4 && [f[0] isEqual:@"R"]) out[[f[1] substringFromIndex:lib(@"x").length - 1]] = @(f[3].intValue);
    }
    return out;
}

static BOOL same(NSDictionary *found, NSArray<NSString *> *wanted) {
    return [[found.allKeys sortedArrayUsingSelector:@selector(compare:)] isEqual:[wanted sortedArrayUsingSelector:@selector(compare:)]];
}

// Sends the app and these paths under Library to the Trash; says how it ended.
static long long move(NSString *bundle, NSString *app, NSArray<NSString *> *chosen) {
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@\t%@", bundle, app];
    for (NSString *one in chosen) [text appendFormat:@"\n%@", [one hasPrefix:@"/"] ? one : lib(one)];
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    vlad_uninstall_move(data.bytes, data.length);
    return waited(VLAD_DEED);
}

static void pretend(double seconds) {
    vlad_uninstall_pretend(home, @[apps, mine], ^{ return (NSArray<NSString *> *)running; }, ^BOOL(NSURL *url) {
        NSString *path = url.path;
        if ([refuses containsObject:path]) return NO;
        if (![path hasPrefix:work]) { check(NO, "something outside the made up folder was to be moved"); return NO; }
        return [fm() moveItemAtPath:path toPath:in(trash, [NSString stringWithFormat:@"%d", ++moved]) error:nil];
    }, seconds);
}

static void fresh(void) {
    [fm() removeItemAtPath:work error:nil];
    home = in(work, @"home");
    apps = in(work, @"Applications");
    mine = in(home, @"Applications");
    trash = in(work, @"trash");
    make_folder(apps);
    make_folder(mine);
    make_folder(trash);
    running = [NSMutableArray array];
    refuses = [NSMutableSet set];
    pretend(20);
}

// Everything that is Notable's, and what looks like it and is not.
static NSArray<NSString *> *notable_left(void) {
    return @[@"Application Support/com.acme.notable", @"Caches/com.acme.notable", @"Preferences/com.acme.notable.plist", @"Logs/com.acme.notable",
        @"Containers/com.acme.notable", @"Group Containers/ABCDE12345.com.acme.notable", @"Group Containers/group.com.acme.notable",
        @"Saved Application State/com.acme.notable.savedState", @"HTTPStorages/com.acme.notable.binarycookies", @"HTTPStorages/com.acme.notable",
        @"WebKit/com.acme.notable", @"Application Scripts/com.acme.notable", @"LaunchAgents/com.acme.notable.plist",
        @"Application Support/Notable", @"Caches/Notable", @"Logs/Notable"];
}

static NSArray<NSString *> *not_notable(void) {
    return @[@"Application Support/com.acme.notable2", @"Application Support/com.acme.notable.helper", @"Application Support/Notable Pro",
        @"Application Support/notable", @"Application Support/Notables", @"Caches/com.acme.notablex", @"Preferences/Notable",
        @"Preferences/com.acme.notable.helper.plist", @"Preferences/ByHost/com.acme.notable.plist", @"Containers/Notable",
        @"Group Containers/x.com.acme.notable", @"Group Containers/ABCDE12345.com.acme.notable.shared", @"Group Containers/com.acme.notable2",
        @"WebKit/Notable", @"LaunchAgents/com.acme.other.plist", @"Cookies/com.acme.notable", @"Documents/com.acme.notable"];
}

static void apps_offered(void) {
    fresh();
    NSString *notable = make_app(apps, @"Notable", @"com.acme.notable", nil);
    NSString *nested = make_app(in(apps, @"Tools"), @"Nested", @"com.other.nested", nil);
    NSString *own = make_app(mine, @"Mine", @"com.other.mine", nil);
    NSString *deep = make_app(in(apps, @"Tools/More"), @"Deep", @"com.other.deep", nil);
    NSString *apple = make_app(apps, @"Pages", @"com.apple.iWork.Pages", nil);
    NSString *shouting = make_app(apps, @"Loud", @"COM.APPLE.loud", nil);
    NSString *vlad = make_app(apps, @"Vlad", @"com.chrsx3.vlad", nil);
    NSString *no_id = make_app(apps, @"NoId", nil, nil);
    NSString *word = make_app(apps, @"Word", @"word", nil);
    NSString *dots = make_app(apps, @"Dots", @"com..dots", nil);
    NSString *up = make_app(apps, @"Up", @"com.x/../..", nil);
    NSString *odd = make_app(apps, @"Odd", @"com.x.odd id", nil);
    NSString *elsewhere = make_app(in(work, @"elsewhere"), @"Away", @"com.other.away", nil);
    NSString *linked = in(apps, @"Away.app");
    make_link(linked, elsewhere);
    make_link(in(apps, @"Linked"), in(work, @"elsewhere"));
    NSString *inside = make_app(in(notable, @"Contents"), @"Helper", @"com.other.helper", nil);
    NSArray *list = listed();
    check(offered(list, notable) && offered(list, nested) && offered(list, own), "the apps of the folders and of those right inside are offered");
    check(![list containsObject:@"0"] && list.count == 4, "and no other");
    for (NSString *path in @[deep, apple, shouting, vlad, no_id, word, dots, up, odd, elsewhere, linked, in(apps, @"Linked/Away.app"), inside,
            @"/System/Applications/Chess.app", in(apps, @"Tools/../Notable.app"), in(work, @"home/Library")])
        if (offered(list, path) || allowed(scan(path))) check(NO, [NSString stringWithFormat:@"refused: %@", [path substringFromIndex:MIN(path.length, work.length)]].UTF8String);
    check(YES, "Apple, Vlad, links, deeper, odd identifiers and other places are not");
}

static void what_is_left(void) {
    fresh();
    NSString *notable = make_app(apps, @"Notable", @"com.acme.notable", nil);
    for (NSString *one in notable_left()) make_file(in(lib(one), [one hasSuffix:@"plist"] || [one hasSuffix:@"cookies"] ? @"" : @"file"));
    for (NSString *one in not_notable()) make_file(in(lib(one), [one hasSuffix:@"plist"] ? @"" : @"file"));
    make_file(in(work, @"precious/file"));
    NSArray *plan = scan(notable);
    check(allowed(plan) && [head(plan)[2] isEqual:@"0"] && [head(plan)[3] isEqual:@"0"], "it may go, is not open and shares nothing");
    NSDictionary *found = left(plan);
    check(same(found, notable_left()), "what is named exactly as it, and nothing that only looks like it");
    check([found[@"Application Support/com.acme.notable"] intValue] == 1 && [found[@"Caches/com.acme.notable"] intValue] == 0
        && [found[@"Containers/com.acme.notable"] intValue] == 1 && [found[@"Group Containers/group.com.acme.notable"] intValue] == 1,
        "its support, containers and groups may hold data");
    check([found[@"Caches/Notable"] intValue] == 2 && [found[@"Application Support/Notable"] intValue] == 3, "those of its name are marked so");
    BOOL sized = plan.count > 2;
    for (NSUInteger i = 1; i < plan.count; i++) if ([[plan[i] componentsSeparatedByString:@"\t"][2] longLongValue] <= 0) sized = NO;
    check(sized, "each says what it takes");

    // Links are left alone, whether they are a thing or a whole folder.
    [fm() removeItemAtPath:lib(@"Caches/com.acme.notable") error:nil];
    make_link(lib(@"Caches/com.acme.notable"), in(work, @"precious"));
    [fm() removeItemAtPath:lib(@"WebKit") error:nil];
    make_folder(in(work, @"webkit/com.acme.notable"));
    make_link(lib(@"WebKit"), in(work, @"webkit"));
    found = left(scan(notable));
    check(!found[@"Caches/com.acme.notable"] && !found[@"WebKit/com.acme.notable"] && found[@"Logs/com.acme.notable"], "links are left alone");

    // A folder macOS would not let be read is said, and the rest goes on.
    [fm() setAttributes:@{ NSFilePosixPermissions: @0 } ofItemAtPath:lib(@"Containers") error:nil];
    plan = scan(notable);
    check([head(plan)[5] isEqual:@"Containers"] && left(plan)[@"Logs/com.acme.notable"], "a folder that cannot be read is said");
    [fm() setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:lib(@"Containers") error:nil];

    pretend(0);
    plan = scan(notable);
    check([[plan[1] componentsSeparatedByString:@"\t"][3] intValue] == 4, "with no time left the size is said to be short");
    pretend(20);
}

// The plan of an app, after making these other apps and these folders.
static NSDictionary *with(NSString *name, NSString *bundle, NSArray<NSArray *> *others, NSArray<NSString *> *folders, NSString **shared) {
    fresh();
    NSString *app = make_app(apps, name, bundle, nil);
    for (NSArray<NSString *> *o in others) make_app(apps, o[0], o[1], o.count > 2 ? o[2] : nil);
    for (NSString *one in folders) make_file(in(lib(one), @"file"));
    NSArray *plan = scan(app);
    if (shared) *shared = head(plan)[3];
    return left(plan);
}

static void names(void) {
    NSArray *folders = @[@"Application Support/Foo", @"Application Support/Foo Pro", @"Caches/com.acme.foo", @"Caches/com.other.foopro"];
    NSDictionary *found = with(@"Foo", @"com.acme.foo", @[@[@"Foo Pro", @"com.other.foopro"]], folders, NULL);
    check(same(found, @[@"Caches/com.acme.foo"]), "Foo takes nothing of Foo Pro, and three letters are no name");
    found = with(@"Foo Pro", @"com.other.foopro", @[@[@"Foo", @"com.acme.foo"]], folders, NULL);
    check(same(found, @[@"Caches/com.other.foopro", @"Application Support/Foo Pro"]), "nor Foo Pro of Foo");

    NSArray *named = @[@"Application Support/Notable", @"Caches/com.acme.notable"];
    check(with(@"Notable", @"com.acme.notable", @[], named, NULL)[@"Application Support/Notable"], "alone, its name counts");
    NSArray *none = @[@"Caches/com.acme.notable"];
    check(same(with(@"Notable", @"com.acme.notable", @[@[@"Notable Pro", @"com.other.pro"]], named, NULL), none), "not if another app starts with it");
    check(same(with(@"Notable", @"com.acme.notable", @[@[@"Draw", @"com.acme.draw"]], named, NULL), none), "not if another is of its maker");
    check(same(with(@"Notable", @"com.acme.notable", @[@[@"Other", @"com.other.app", @"notable"]], named, NULL), none), "not if another is called so");
    check(same(with(@"Notable", @"com.acme.notable", @[@[@"Other", @"com.notable.app"]], named, NULL), none), "not if it is the name of a maker");
    check(!with(@"Google", @"com.acme.google", @[], @[@"Application Support/Google"], NULL).count, "nor that of a known maker");

    NSString *shared = nil;
    found = with(@"Notable", @"com.acme.notable", @[@[@"Notable Beta", @"com.acme.notable"]], named, &shared);
    check(!found.count && [shared isEqual:@"1"], "with another app of the same identifier nothing it left is offered");
}

static void moving(void) {
    fresh();
    NSString *notable = make_app(apps, @"Notable", @"com.acme.notable", nil);
    for (NSString *one in notable_left()) make_file(in(lib(one), [one hasSuffix:@"plist"] || [one hasSuffix:@"cookies"] ? @"" : @"file"));
    make_file(in(work, @"precious/file"));
    make_file(lib(@"Caches/com.other.app/file"));
    NSArray *all = notable_left();

    [running addObject:in(notable, @"Contents/Library/Helper.app")];
    check([head(scan(notable))[2] isEqual:@"1"] && vlad_uninstall_open((const uint8_t *)notable.UTF8String, strlen(notable.UTF8String)) == 1,
        "something of it running counts as open");
    check(move(@"com.acme.notable", notable, all) == VLAD_DEED_UNINSTALL_OPEN * 1000 && there(notable) && there(lib(all[0])) && !moved,
        "an open app is not moved, nor anything of it");
    [running removeAllObjects];

    check(move(@"com.acme.else", notable, all) == VLAD_DEED_UNINSTALL_CHANGED * 1000 && there(notable) && !moved,
        "one whose identifier changed is not moved");
    [refuses addObject:notable];
    check(move(@"com.acme.notable", notable, all) == VLAD_DEED_UNINSTALL_STAYED * 1000 && there(lib(all[0])) && !moved,
        "if the app cannot be moved, nothing is");
    [refuses removeAllObjects];

    // A thing swapped for a link after it was read, one that refuses, one that
    // is not chosen and three that are not its own.
    [fm() removeItemAtPath:lib(@"Logs/com.acme.notable") error:nil];
    make_link(lib(@"Logs/com.acme.notable"), in(work, @"precious"));
    [refuses addObject:lib(@"Caches/com.acme.notable")];
    NSMutableArray *chosen = [all mutableCopy];
    [chosen removeObject:@"Application Support/Notable"];
    [chosen addObjectsFromArray:@[@"Caches/com.other.app", in(work, @"precious"), lib(@"Caches/../../../precious"), @"Caches/com.acme.gone"]];
    long long said = move(@"com.acme.notable", notable, chosen);
    check(said == VLAD_DEED_UNINSTALLED * 1000 + 5, "what could not go is counted");
    check(!there(notable) && !there(lib(@"Containers/com.acme.notable")) && !there(lib(@"Preferences/com.acme.notable.plist")),
        "the app and what was chosen are in the Trash");
    check(there(lib(@"Application Support/Notable")), "what was not chosen stays");
    check(there(lib(@"Caches/com.acme.notable")) && there(lib(@"Caches/com.other.app")) && there(in(work, @"precious/file"))
        && there(lib(@"Logs/com.acme.notable")), "so does what refused, a link and what is not its own");
    check([fm() contentsOfDirectoryAtPath:trash error:nil].count == (NSUInteger)moved && moved == (int)all.count - 2, "all that moved is in the Trash");

    // Closing lets go of what was read.
    make_app(apps, @"Other", @"com.other.app", nil);
    vlad_uninstall_apps();
    vlad_uninstall_forget();
    pump(0.5);
    check(!taken(1).count && !taken(2).count, "once closed nothing is kept");
}

int main(void) {
    @autoreleasepool {
        const char *at = getenv("VLAD_WORK");
        if (!at) { printf("VLAD_WORK is needed\n"); return 1; }
        work = [NSString stringWithUTF8String:at];
        // The real path, as the folders of a home are.
        char real[PATH_MAX];
        if (realpath(at, real)) work = [NSString stringWithUTF8String:real];
        work = in(work, @"u");
        apps_offered();
        what_is_left();
        names();
        moving();
        vlad_uninstall_pretend(nil, nil, nil, nil, 0);
    }
    printf("%d failed\n", failed);
    return failed ? 1 : 0;
}
