// Checks the native side of quitting apps (native/quit.m) without touching any
// app of the user: the list and what is asked of an app go to made up ones, and
// the real way is tried on two tiny apps of its own, made in VLAD_WORK out of
// this same program, with no Dock and no window. It prints no name of the user's.
#import <AppKit/AppKit.h>
#include <stdio.h>

#import "vlad.h"

uint64_t vlad_running(uint8_t *out, size_t cap);
uint64_t vlad_quit_app(uint64_t how, const uint8_t *who, size_t n);
void vlad_quit_pretend(NSArray *(^apps)(void), id (^front)(void), double wait);
uint64_t vlad_heard(uint64_t *out, size_t cap);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// Waits up to "seconds" for something to happen.
static BOOL until(double seconds, BOOL (^is)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!is() && end.timeIntervalSinceNow > 0) pump(0.05);
    return is();
}

// The commands told since last asked, as their numbers.
static NSArray<NSNumber *> *told(void) {
    pump(0.05);
    NSMutableArray *out = [NSMutableArray array];
    uint64_t news[3];
    while (vlad_heard(news, 3)) if (news[0] == VLAD_DEED) [out addObject:@(news[1] / 1000)];
    return out;
}

static uint64_t ask(uint64_t how, NSString *who) {
    NSData *data = [who dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_quit_app(how, data.bytes, data.length);
}

static NSString *who(pid_t pid, NSDate *started, NSString *bundle) {
    return [NSString stringWithFormat:@"%d\t%llu\t%@", pid, (uint64_t)(started.timeIntervalSince1970 * 1000), bundle];
}

static NSArray<NSString *> *listed(size_t cap) {
    static uint8_t out[65536];
    size_t n = vlad_running(out, MIN(cap, sizeof out));
    NSString *text = [[NSString alloc] initWithBytes:out length:n encoding:NSUTF8StringEncoding];
    NSMutableArray *lines = [[text componentsSeparatedByString:@"\n"] mutableCopy];
    [lines removeLastObject];
    return lines;
}

// ---- made up apps ----

@interface VladFake : NSObject
@property pid_t processIdentifier;
@property (strong) NSDate *launchDate;
@property (strong) NSString *bundleIdentifier, *localizedName;
@property (strong) NSURL *bundleURL;
@property NSApplicationActivationPolicy activationPolicy;
@property (getter=isTerminated) BOOL terminated;
@property BOOL stays;
@property int asked, forced;
@end

@implementation VladFake
- (BOOL)terminate {
    self.asked++;
    if (!self.stays) self.terminated = YES;
    return YES;
}
- (BOOL)forceTerminate {
    self.forced++;
    self.terminated = YES;
    return YES;
}
@end

static VladFake *fake(pid_t pid, NSString *bundle, NSString *name, NSApplicationActivationPolicy policy) {
    VladFake *app = [VladFake new];
    app.processIdentifier = pid;
    app.launchDate = [NSDate dateWithTimeIntervalSince1970:1000 + pid];
    app.bundleIdentifier = bundle;
    app.localizedName = name;
    app.bundleURL = [NSURL fileURLWithPath:[NSString stringWithFormat:@"/Applications/%d.app", pid]];
    app.activationPolicy = policy;
    return app;
}

static void made_up(void) {
    VladFake *mail = fake(11, @"x.mail", @"Mail", NSApplicationActivationPolicyRegular);
    VladFake *odd = fake(12, @"x.odd", @"Odd\t\"name\"\nhere 🎉", NSApplicationActivationPolicyRegular);
    VladFake *finder = fake(13, @"com.apple.finder", @"Finder", NSApplicationActivationPolicyRegular);
    VladFake *menu = fake(14, @"x.menu", @"Menu Thing", NSApplicationActivationPolicyAccessory);
    VladFake *me = fake(getpid(), @"x.me", @"Vlad", NSApplicationActivationPolicyRegular);
    NSMutableArray *apps = [@[mail, odd, finder, menu, me] mutableCopy];
    vlad_quit_pretend(^NSArray * { return apps; }, ^id { return odd; }, 0.2);

    NSArray *lines = listed(65536);
    check(lines.count == 2 && [lines[0] hasPrefix:@"12\t1012000\tx.odd\tOdd \"name\" here 🎉\t"] && [lines[1] isEqualToString:@"11\t1011000\tx.mail\tMail\t/Applications/11.app"],
        "the apps with a place in the Dock, the front one first, without the Finder or Vlad, names on one line");
    NSUInteger one = [[lines[0] stringByAppendingString:@"\n"] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    check(listed(one + 3).count == 1 && listed(3).count == 0, "only whole lines fit");

    NSString *mails = who(11, mail.launchDate, @"x.mail");
    check(ask(0, who(11, [NSDate dateWithTimeIntervalSince1970:5], @"x.mail")) == 0 && [told() isEqualToArray:@[@(VLAD_DEED_APP_GONE)]]
        && ask(1, who(11, mail.launchDate, @"x.other")) == 0 && [told() isEqualToArray:@[@(VLAD_DEED_APP_GONE)]] && !mail.asked && !mail.forced,
        "another app with the same process number is left alone, and it is said to be closed");
    check(ask(1, who(13, finder.launchDate, @"com.apple.finder")) == 0 && ask(1, who(getpid(), me.launchDate, @"x.me")) == 0 && !finder.forced && !me.forced,
        "the Finder and Vlad are never touched");
    told();
    check(ask(2, mails) == 0 && ask(0, @"11") == 0 && ask(0, @"nonsense\t\t") == 0 && !mail.asked, "what is not understood does nothing");
    told();
    check(ask(0, mails) == 1 && mail.asked == 1 && !mail.forced, "it is asked to quit");
    pump(0.4);
    check(told().count == 0, "one that quits says nothing");
    check(ask(0, mails) == 0 && [told() isEqualToArray:@[@(VLAD_DEED_APP_GONE)]], "one already gone is said to be closed");

    odd.stays = YES;
    NSString *odds = who(12, odd.launchDate, @"x.odd");
    check(ask(0, odds) == 1 && odd.asked == 1, "one that stays is asked");
    check(told().count == 0, "and is given time");
    pump(0.4);
    check([told() isEqualToArray:@[@(VLAD_DEED_STILL_OPEN)]], "then it is said to be still open");
    check(ask(1, odds) == 1 && odd.forced == 1, "forcing forces it");
    pump(0.4);
    check(told().count == 0, "and nothing more is said");
    vlad_quit_pretend(nil, nil, 0);
}

// ---- the real way, on apps of its own ----

@interface VladStub : NSObject <NSApplicationDelegate>
@end

@implementation VladStub
// The stubborn one says no, as one with something unsaved would.
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    return [NSBundle.mainBundle.bundlePath containsString:@"stubborn"] ? NSTerminateCancel : NSTerminateNow;
}
@end

static int stub(void) {
    VladStub *delegate = [VladStub new];
    NSApplication *app = NSApplication.sharedApplication;
    app.activationPolicy = NSApplicationActivationPolicyAccessory;
    app.delegate = delegate;
    // Never left behind, whatever happens to the check.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ exit(0); });
    [app run];
    return 0;
}

static NSRunningApplication *launched(NSString *work, NSString *name) {
    NSString *bundle = [work stringByAppendingPathComponent:[name stringByAppendingString:@".app"]];
    NSString *inside = [bundle stringByAppendingPathComponent:@"Contents/MacOS"];
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:inside withIntermediateDirectories:YES attributes:nil error:nil];
    [files copyItemAtPath:NSBundle.mainBundle.executablePath toPath:[inside stringByAppendingPathComponent:@"vlad-stub"] error:nil];
    [@{@"CFBundleIdentifier": [NSString stringWithFormat:@"com.chrsx3.vlad.check.%@.%d", name, getpid()], @"CFBundleExecutable": @"vlad-stub",
        @"CFBundlePackageType": @"APPL", @"LSUIElement": @YES}
        writeToURL:[NSURL fileURLWithPath:[bundle stringByAppendingPathComponent:@"Contents/Info.plist"]] error:nil];
    NSTask *sign = [NSTask new];
    sign.executableURL = [NSURL fileURLWithPath:@"/usr/bin/codesign"];
    sign.arguments = @[@"--force", @"--sign", @"-", bundle];
    sign.standardError = NSFileHandle.fileHandleWithNullDevice;
    if ([sign launchAndReturnError:nil]) [sign waitUntilExit];
    NSWorkspaceOpenConfiguration *how = [NSWorkspaceOpenConfiguration configuration];
    how.activates = NO;
    how.addsToRecentItems = NO;
    __block NSRunningApplication *app = nil;
    __block BOOL over = NO;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:[NSURL fileURLWithPath:bundle] configuration:how
        completionHandler:^(NSRunningApplication *opened, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{ app = opened, over = YES; });
        }];
    until(10, ^BOOL { return over; });
    until(10, ^BOOL { return app.finishedLaunching; });
    return app;
}

static void real(NSString *work) {
    NSRunningApplication *plain = launched(work, @"plain"), *stubborn = launched(work, @"stubborn");
    check(plain.launchDate && stubborn.launchDate, "two apps of its own are open");
    if (!plain.launchDate || !stubborn.launchDate) return;
    BOOL seen = NO;
    for (NSString *line in listed(65536)) {
        int pid = line.intValue;
        seen |= pid == plain.processIdentifier || pid == stubborn.processIdentifier || [line containsString:@"\tcom.apple.finder\t"];
    }
    check(!seen, "apps with no place in the Dock are not listed, nor is the Finder");
    told();
    NSString *mine = who(plain.processIdentifier, plain.launchDate, plain.bundleIdentifier);
    check(ask(0, who(plain.processIdentifier, [plain.launchDate dateByAddingTimeInterval:-1], plain.bundleIdentifier)) == 0
        && [told() isEqualToArray:@[@(VLAD_DEED_APP_GONE)]] && !plain.terminated, "one started at another time is left alone");
    check(ask(0, mine) == 1 && until(4, ^BOOL { return plain.terminated; }), "a real app asked to quit goes");
    NSString *theirs = who(stubborn.processIdentifier, stubborn.launchDate, stubborn.bundleIdentifier);
    check(ask(0, theirs) == 1, "one that says no is asked");
    pump(6);
    NSArray *news = told();
    check(!stubborn.terminated && [news isEqualToArray:@[@(VLAD_DEED_STILL_OPEN)]], "it stays, and only that one is said to be still open");
    check(ask(1, theirs) == 1 && until(4, ^BOOL { return stubborn.terminated; }), "forced, it goes");
    check(ask(0, theirs) == 0 && [told() isEqualToArray:@[@(VLAD_DEED_APP_GONE)]], "and then it is said to be closed");
    [plain forceTerminate];
    [stubborn forceTerminate];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if ([NSProcessInfo.processInfo.processName isEqualToString:@"vlad-stub"]) return stub();
        NSString *work = NSProcessInfo.processInfo.environment[@"VLAD_WORK"];
        made_up();
        if (work.length) real(work);
        else check(NO, "VLAD_WORK names a folder for the apps of the check");
        printf(failed ? "%d failed\n" : "all good\n", failed);
        return failed ? 1 : 0;
    }
}
