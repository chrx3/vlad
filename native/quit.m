// Quitting apps from the launcher: which are open, and asking one to quit, or
// forcing it, as quit.blood says. An app is told apart by its process number,
// when it started and its bundle, so that another which has since taken its
// number is never touched. Nothing is killed by hand and no shell is run.
#import <AppKit/AppKit.h>
#include <string.h>

#import "vlad.h"

// As in quit.blood.
enum { QUIT_ASK = 0, QUIT_FORCE = 1 };
// How long an app has to go before it is said to be still open.
static const double QUIT_WAIT = 5;

static NSString *const FINDER = @"com.apple.finder";

static NSArray *(^world)(void);
static id (^world_front)(void);
static double wait_for = QUIT_WAIT;

// For tools/check_quit.m, which must touch no app of the user: with blocks here
// these are the open apps and the one in front, and "wait" the seconds they are
// given to quit. Nil puts the real ones back.
void vlad_quit_pretend(NSArray *(^apps)(void), id (^front)(void), double wait) {
    world = [apps copy];
    world_front = [front copy];
    wait_for = apps ? wait : QUIT_WAIT;
}

static void quit_told(uint64_t what) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000, 0); });
}

// Says when apps open or close, from the first time they are asked for.
static void quit_watch(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSNotificationName name in @[NSWorkspaceDidLaunchApplicationNotification, NSWorkspaceDidTerminateApplicationNotification]) {
            [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) { vlad_tell(VLAD_RUNNING, 0, 0); }];
        }
    });
}

static uint64_t quit_started(NSRunningApplication *app) {
    return (uint64_t)(app.launchDate.timeIntervalSince1970 * 1000);
}

// Vlad and the Finder are never offered nor touched.
static BOOL quit_spared(NSRunningApplication *app) {
    NSString *ours = NSBundle.mainBundle.bundleIdentifier, *its = app.bundleIdentifier;
    return app.processIdentifier == getpid() || (ours && [its isEqualToString:ours]) || [its isEqualToString:FINDER];
}

// The apps with a place in the Dock, the one in front first: one line each with
// its process number, when it started, its bundle, its name and its place. Only
// whole lines, as many as fit in "out"; says how many bytes.
uint64_t vlad_running(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (!world) quit_watch();
        NSArray<NSRunningApplication *> *apps = world ? world() : NSWorkspace.sharedWorkspace.runningApplications;
        NSRunningApplication *front = world ? world_front() : NSWorkspace.sharedWorkspace.frontmostApplication;
        // With Vlad in front, the user's is the one that has the menu bar.
        if (!world && (!front || front.processIdentifier == getpid())) front = NSWorkspace.sharedWorkspace.menuBarOwningApplication;
        NSMutableArray<NSRunningApplication *> *listed = [NSMutableArray array];
        for (NSRunningApplication *app in apps) {
            if (app.activationPolicy != NSApplicationActivationPolicyRegular || app.terminated || quit_spared(app)) continue;
            if (front && app.processIdentifier == front.processIdentifier) [listed insertObject:app atIndex:0];
            else [listed addObject:app];
        }
        size_t used = 0;
        for (NSRunningApplication *app in listed) {
            NSString *bundle = app.bundleIdentifier ?: @"";
            NSString *name = vlad_reach_clean(app.localizedName);
            if (![name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length) name = vlad_reach_clean(bundle);
            NSString *path = app.bundleURL.path ?: @"";
            if ([path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) path = @"";
            NSData *line = [[NSString stringWithFormat:@"%d\t%llu\t%@\t%@\t%@\n", app.processIdentifier, quit_started(app), bundle, name, path]
                dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
            if (used + line.length > cap) break;
            memcpy(out + used, line.bytes, line.length);
            used += line.length;
        }
        return used;
    }
}

// The open app that "who" tells of, or nil if it is not there any more.
static NSRunningApplication *quit_find(NSString *who) {
    NSArray<NSString *> *f = [who componentsSeparatedByString:@"\t"];
    if (f.count != 3 || f[0].intValue <= 0) return nil;
    pid_t pid = f[0].intValue;
    NSRunningApplication *app = nil;
    if (world) {
        for (NSRunningApplication *one in world()) if (one.processIdentifier == pid) app = one;
    } else {
        app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
    }
    if (!app || app.terminated || quit_spared(app) || quit_started(app) != strtoull(f[1].UTF8String, NULL, 10)
        || ![(app.bundleIdentifier ?: @"") isEqualToString:f[2]]) return nil;
    return app;
}

// Asks the app to quit, as its own menu does, so that it can ask to save, or
// forces it. 1 if it was asked; if it is not the same app any more, or is still
// there after a while, that is told.
uint64_t vlad_quit_app(uint64_t how, const uint8_t *who, size_t n) {
    @autoreleasepool {
        if (how != QUIT_ASK && how != QUIT_FORCE) return 0;
        NSRunningApplication *app = quit_find(vlad_string(who, n));
        if (!app) {
            quit_told(VLAD_DEED_APP_GONE);
            return 0;
        }
        if (how == QUIT_FORCE) [app forceTerminate];
        else [app terminate];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait_for * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!app.terminated) quit_told(VLAD_DEED_STILL_OPEN);
        });
        return 1;
    }
}
