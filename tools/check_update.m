// Checks how a newer Vlad takes the place of this one: see tools/check.sh. It is
// both sides: what checks, and inside a bundle of its own in VLAD_WORK, with no
// window, a small Vlad that looks for the next one, brings it and opens it. The
// versions come from that same folder: nothing is asked of the network.
#import <AppKit/AppKit.h>
#include <sys/stat.h>
#include <unistd.h>

#import "vlad.h"

uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_update(uint64_t want);
uint64_t vlad_update_number(NSString *name);
BOOL vlad_update_read(NSData *data, NSString **name, NSString **sum);
NSString *vlad_update_sum(NSURL *file);
BOOL vlad_update_fits(NSURL *app);
BOOL vlad_update_swap(NSURL *fresh, NSURL *app, NSURL *work, pid_t after);

static int failures, checks;
static NSFileManager *disk;
static NSURL *work;

static void expect(BOOL ok, NSString *what) {
    checks++;
    failures += !ok;
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    fflush(stdout);
}

static void pump(BOOL (^until)(void), NSTimeInterval most) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:most];
    while (!until() && limit.timeIntervalSinceNow > 0) {
        @autoreleasepool { [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]]; }
    }
}

// ---- the small Vlad ----

// Writes down all it hears, and asks for the new one as soon as it is out.
static int small(void) {
    [NSApplication sharedApplication];
    NSString *mine = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    FILE *log = fopen([@(getenv("VLAD_HOME")) stringByAppendingPathComponent:@"log"].fileSystemRepresentation, "a");
    if (!log) return 1;
    __block BOOL over = NO;
    vlad_update(1);
    pump(^{
        uint64_t news[3];
        while (vlad_heard(news, 3)) {
            fprintf(log, "%s %llu %llu %llu\n", mine.UTF8String, news[0], news[1], news[2]);
            fflush(log);
            if (news[0] == VLAD_LEAVE) over = YES;
            if (news[0] != VLAD_UPDATE) continue;
            static BOOL asked;
            if (news[1] == VLAD_UPDATE_OUT && !asked) { asked = YES; vlad_update(3); }
            else if (news[1] != VLAD_UPDATE_PART && news[1] != VLAD_UPDATE_OUT) over = YES;
        }
        return over;
    }, 40);
    fprintf(log, "%s gone\n", mine.UTF8String);
    fclose(log);
    return 0;
}

// ---- what it is given ----

static int run(NSString *tool, NSArray<NSString *> *with) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:tool];
    task.arguments = with;
    task.standardOutput = task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil]) return -1;
    [task waitUntilExit];
    return task.terminationStatus;
}

static NSURL *folder(NSString *name) {
    NSURL *at = [work URLByAppendingPathComponent:name];
    [disk createDirectoryAtURL:at withIntermediateDirectories:YES attributes:nil error:nil];
    return at;
}

static NSURL *app_in(NSURL *place, NSString *version, NSString *ident) {
    NSURL *app = [place URLByAppendingPathComponent:@"Vlad.app"], *code = [app URLByAppendingPathComponent:@"Contents/MacOS"];
    [disk createDirectoryAtURL:code withIntermediateDirectories:YES attributes:nil error:nil];
    [disk copyItemAtPath:NSProcessInfo.processInfo.arguments[0] toPath:[code URLByAppendingPathComponent:@"Vlad"].path error:nil];
    [@{@"CFBundleIdentifier": ident, @"CFBundleExecutable": @"Vlad", @"CFBundlePackageType": @"APPL", @"CFBundleName": @"Vlad",
       @"CFBundleShortVersionString": version, @"CFBundleVersion": version, @"LSMinimumSystemVersion": @"26.0", @"LSUIElement": @YES}
        writeToURL:[app URLByAppendingPathComponent:@"Contents/Info.plist"] error:nil];
    run(@"/usr/bin/codesign", @[@"--force", @"--sign", @"-", app.path]);
    return app;
}

static NSString *const SAME = @"com.chrsx3.vlad.check";

static void list(NSURL *from, NSString *version, NSString *sum) {
    [[NSString stringWithFormat:@"cask \"vlad\" do\n  version \"%@\"\n  sha256 \"%@\"\n  url \"x\"\nend\n", version, sum]
        writeToURL:[from URLByAppendingPathComponent:@"vlad.rb"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// A place with the version "name", whose disk image holds one that says "inside".
static void offer(NSString *place, NSString *name, NSString *inside, NSString *ident, void (^spoil)(NSURL *app)) {
    NSURL *from = folder(place), *stage = folder([place stringByAppendingString:@" dentro"]);
    NSURL *app = app_in(stage, inside, ident);
    if (spoil) spoil(app);
    NSURL *image = [from URLByAppendingPathComponent:[NSString stringWithFormat:@"Vlad_%@_arm64.dmg", name]];
    run(@"/usr/bin/hdiutil", @[@"create", @"-quiet", @"-volname", @"Vlad", @"-srcfolder", stage.path, @"-fs", @"HFS+", @"-format", @"UDZO", image.path]);
    list(from, name, vlad_update_sum(image) ?: @"");
}

static NSString *version_at(NSURL *app) {
    return [NSDictionary dictionaryWithContentsOfURL:[app URLByAppendingPathComponent:@"Contents/Info.plist"] error:nil][@"CFBundleShortVersionString"];
}

static NSURL *place_of(NSString *name) { return [folder([name stringByAppendingString:@" aquí"]) URLByAppendingPathComponent:@"Vlad.app"]; }
static NSURL *home_of(NSString *name) { return folder([name stringByAppendingString:@" historia"]); }

// Opens a 1.0.0 that looks in "from". They all go at once: each waits a little.
static void begin(NSString *name, NSURL *from) {
    NSURL *app = app_in(place_of(name).URLByDeletingLastPathComponent, @"1.0.0", SAME);
    run(@"/usr/bin/open", @[@"-n", @"-g", @"--env", [@"VLAD_HOME=" stringByAppendingString:home_of(name).path],
        @"--env", [@"VLAD_UPDATE_FROM=" stringByAppendingString:from.absoluteString], app.path]);
}

// What they wrote down until "last" of them had gone.
static NSString *told_by(NSString *name, int last) {
    NSURL *log = [home_of(name) URLByAppendingPathComponent:@"log"];
    __block NSString *said = @"";
    pump(^{
        said = [NSString stringWithContentsOfURL:log encoding:NSUTF8StringEncoding error:nil] ?: @"";
        return (BOOL)([said componentsSeparatedByString:@" gone\n"].count > last);
    }, 45);
    return said;
}

static BOOL heard(NSString *all, NSString *version, uint64_t what) {
    return [all containsString:[NSString stringWithFormat:@"%@ %d %llu ", version, VLAD_UPDATE, what]];
}

// ---- the checks ----

static void words(void) {
    expect(vlad_update_number(@"1.2.3") == ((1ull << 32) | (2 << 16) | 3), @"a version is a number");
    expect(vlad_update_number(@"0.10.0") > vlad_update_number(@"0.9.9"), @"0.10.0 comes after 0.9.9");
    for (NSString *bad in @[@"", @"1", @"1.2", @"1.2.3.4", @"1..3", @"a.b.c", @"1.2.-3", @"1.2.99999", @"1.2.3 "]) {
        expect(!vlad_update_number(bad), [NSString stringWithFormat:@"\"%@\" is not a version", bad]);
    }
    NSString *name, *sum, *good = [@"" stringByPaddingToLength:64 withString:@"0a" startingAtIndex:0];
    BOOL (^reads)(NSString *) = ^(NSString *text) {
        NSString *n, *s;
        return vlad_update_read([text dataUsingEncoding:NSUTF8StringEncoding], &n, &s);
    };
    NSData *cask = [NSData dataWithContentsOfFile:@"Casks/vlad.rb"];
    expect(vlad_update_read(cask, &name, &sum) && name.length && sum.length == 64, @"the cask of the repository is understood");
    expect(reads([NSString stringWithFormat:@"version \"1.0.1\"\nsha256 \"%@\"\n", good]), @"a version and a sum are enough");
    expect(!reads([NSString stringWithFormat:@"version \"1.0.1\"\nsha256 \"%@\"\n", [good substringFromIndex:1]]), @"a short sum is refused");
    expect(!reads([NSString stringWithFormat:@"version \"../../1\"\nsha256 \"%@\"\n", good]), @"a version that is a path is refused");
    expect(!reads([NSString stringWithFormat:@"version \"1.0.1\"\nversion \"1.0.2\"\nsha256 \"%@\"\n", good]), @"two versions are refused");
    expect(!reads(@"404: Not Found"), @"an error page is refused");
    expect(!reads(@""), @"nothing is refused");
    expect(!reads([NSString stringWithFormat:@"version \"1.0.1\"\nsha256 \"%@\"\n%@", good, [@"" stringByPaddingToLength:70000 withString:@"#" startingAtIndex:0]]), @"one far too long is refused");
}

static void places(void) {
    NSURL *here = app_in(folder(@"sitio"), @"1.0.0", SAME);
    expect(vlad_update_fits(here), @"an app in a folder of one's own can be changed");
    expect(!vlad_update_fits(here.URLByDeletingLastPathComponent), @"what is not an app cannot");
    expect(!vlad_update_fits([NSURL fileURLWithPath:@"/private/var/folders/x/AppTranslocation/y/d/Vlad.app"]), @"one macOS runs from elsewhere cannot");
    chmod(here.URLByDeletingLastPathComponent.fileSystemRepresentation, 0555);
    expect(!vlad_update_fits(here), @"one in a folder that is not one's own cannot");
    chmod(here.URLByDeletingLastPathComponent.fileSystemRepresentation, 0755);
}

static void whole(void) {
    NSURL *app = place_of(@"bueno");
    NSString *said = told_by(@"bueno", 2);
    int before = failures;
    expect(heard(said, @"1.0.0", VLAD_UPDATE_OUT), @"it hears that there is a new one");
    expect(heard(said, @"1.0.0", VLAD_UPDATE_PART), @"it says how much of it is here");
    expect([said containsString:[NSString stringWithFormat:@"1.0.0 %d 0 0\n1.0.0 gone\n", VLAD_LEAVE]], @"the old one goes");
    expect(heard(said, @"1.0.1", VLAD_UPDATE_DONE), @"the new one opens by itself and knows it");
    expect([version_at(app) isEqualToString:@"1.0.1"], @"it is where the old one was");
    expect([disk contentsOfDirectoryAtPath:app.URLByDeletingLastPathComponent.path error:nil].count == 1, @"nothing is left beside it");
    expect(!run(@"/usr/bin/codesign", @[@"--verify", @"--strict", app.path]), @"and it is whole");
    if (failures > before) printf("%s", said.UTF8String);
}

// Whatever is wrong with the new one, the old one stays and says so.
static void refused(NSString *name, uint64_t what, NSString *why) {
    NSString *said = told_by(name, 1);
    BOOL well = heard(said, @"1.0.0", what) && [version_at(place_of(name)) isEqualToString:@"1.0.0"];
    expect(well, why);
    if (!well) printf("%s", said.UTF8String);
}

static void start(void) {
    NSString *some = [@"" stringByPaddingToLength:64 withString:@"0a" startingAtIndex:0];
    void (^touched)(NSURL *) = ^(NSURL *app) {
        [@"x" writeToURL:[app URLByAppendingPathComponent:@"Contents/extra"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    };
    // An image takes seconds, nearly all of them waiting: they are made at once.
    dispatch_apply(4, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t i) {
        if (i == 0) offer(@"bueno", @"1.0.1", @"1.0.1", SAME, nil);
        if (i == 1) offer(@"otra", @"1.0.1", @"1.0.1", @"com.example.other", nil);
        if (i == 2) offer(@"vieja", @"1.0.1", @"0.9.0", SAME, nil);
        if (i == 3) offer(@"rota", @"1.0.1", @"1.0.1", SAME, touched);
    });
    NSString *image = @"Vlad_1.0.1_arm64.dmg";
    [disk copyItemAtURL:[folder(@"bueno") URLByAppendingPathComponent:image] toURL:[folder(@"suma") URLByAppendingPathComponent:image] error:nil];
    list(folder(@"suma"), @"1.0.1", some);
    list(folder(@"falta"), @"1.0.1", some);
    list(folder(@"misma"), @"1.0.0", some);
    list(folder(@"atrás"), @"0.9.9", some);
    for (NSString *name in @[@"bueno", @"suma", @"otra", @"vieja", @"rota", @"falta", @"misma", @"atrás", @"nadie"]) begin(name, folder(name));
}

static void wrong(void) {
    refused(@"suma", VLAD_UPDATE_FAILED, @"one with another sum is refused");
    refused(@"otra", VLAD_UPDATE_FAILED, @"another app is refused");
    refused(@"vieja", VLAD_UPDATE_FAILED, @"one that is not the version announced is refused");
    refused(@"rota", VLAD_UPDATE_FAILED, @"one touched after it was signed is refused");
    refused(@"falta", VLAD_UPDATE_FAILED, @"a file that is not there is a failure");
    refused(@"misma", VLAD_UPDATE_LATEST, @"the same version is not news");
    refused(@"atrás", VLAD_UPDATE_LATEST, @"nor is an older one");
    refused(@"nadie", VLAD_UPDATE_UNREACHED, @"nobody answering is said as such");
}

// The new one is gone when its turn comes: the old one goes back where it was.
static void back(void) {
    NSURL *app = app_in(folder(@"vuelta aquí"), @"1.0.0", SAME), *side = folder(@"vuelta trabajo"), *home = folder(@"vuelta historia");
    setenv("VLAD_HOME", home.fileSystemRepresentation, 1);
    setenv("VLAD_UPDATE_FROM", folder(@"nadie").absoluteString.UTF8String, 1);
    expect(vlad_update_swap([side URLByAppendingPathComponent:@"Vlad.app"], app, side, 99999999), @"the shell is started");
    pump(^{ return [disk fileExistsAtPath:[home URLByAppendingPathComponent:@"log"].path]; }, 20);
    unsetenv("VLAD_HOME");
    unsetenv("VLAD_UPDATE_FROM");
    expect([version_at(app) isEqualToString:@"1.0.0"], @"one that cannot be put in place leaves the old one there");
    expect([disk fileExistsAtPath:[home URLByAppendingPathComponent:@"log"].path], @"and opens it again");
    pump(^{ return (BOOL)![disk fileExistsAtPath:side.path]; }, 5);
    expect(![disk fileExistsAtPath:side.path], @"with nothing left behind");
}

int main(void) {
    @autoreleasepool {
        if ([NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"app"]) return small();
        disk = NSFileManager.defaultManager;
        const char *at = getenv("VLAD_WORK");
        if (!at) { fprintf(stderr, "check_update: VLAD_WORK is missing\n"); return 1; }
        work = [NSURL fileURLWithPath:@(at) isDirectory:YES];
        words();
        places();
        start();
        whole();
        wrong();
        back();
    }
    printf("%d checks, %d failed\n", checks, failures);
    return failures > 0;
}
