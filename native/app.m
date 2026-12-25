// What makes Vlad an app: opening with the Mac, showing itself when it is
// opened again, and keeping a log when there is no terminal to talk to.
#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#import "vlad.h"

// The bundle Vlad runs from, none when it is a bare binary.
static BOOL vlad_bundled(void) {
    return [NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"app"];
}

// The version of the bundle, nothing when there is none.
uint64_t vlad_version(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (!vlad_bundled() || !out) return 0;
        NSData *name = [[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]
            dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = MIN(name.length, cap);
        if (n) memcpy(out, name.bytes, n);
        return n;
    }
}

enum { LOG_MOST = 64 * 1024 };

static void vlad_trim(int fd) {
    struct stat now;
    if (!fstat(fd, &now) && now.st_size > LOG_MOST) (void)ftruncate(fd, 0);
}

// Opened from the Finder or at login, the app's errors go nowhere. They are kept
// in a small log instead, which starts over when it grows too much. A terminal,
// a pipe or a file the errors were sent to are left alone.
uint64_t vlad_log(void) {
    static dispatch_source_t grown;
    struct stat err, none;
    if (!vlad_bundled() || isatty(STDERR_FILENO) || grown) return 0;
    if (!fstat(STDERR_FILENO, &err) && !stat("/dev/null", &none) && !(S_ISCHR(err.st_mode) && err.st_rdev == none.st_rdev)) return 0;
    @autoreleasepool {
        NSString *folder = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs"];
        [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
        int fd = open([folder stringByAppendingPathComponent:@"Vlad.log"].fileSystemRepresentation,
            O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
        if (fd < 0) return 0;
        vlad_trim(fd);
        if (fd != STDERR_FILENO) {
            dup2(fd, STDERR_FILENO);
            close(fd);
        }
        // Told when it is written to, so nothing has to look now and then.
        grown = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, STDERR_FILENO,
            DISPATCH_VNODE_WRITE | DISPATCH_VNODE_EXTEND, dispatch_get_main_queue());
        if (grown) {
            dispatch_source_set_event_handler(grown, ^{ vlad_trim(STDERR_FILENO); });
            dispatch_resume(grown);
        }
    }
    return 1;
}

// Opening when the Mac starts. want: 0 only asks, 1 turns it on, 2 turns it off.
// Returns 0 if it cannot (not an app), 1 off, 2 on, 3 waiting for the user to
// allow it in System Settings, where asking again for it takes them.
uint64_t vlad_login(uint64_t want) {
    if (!vlad_bundled()) return 0;
    @autoreleasepool {
        SMAppService *app = SMAppService.mainAppService;
        NSError *error = nil;
        BOOL done = YES;
        if (want == 1 && app.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
        else if (want == 1) done = [app registerAndReturnError:&error];
        else if (want == 2) done = [app unregisterAndReturnError:&error];
        if (!done) fprintf(stderr, "vlad: login item: %s\n", error.localizedDescription.UTF8String ?: "failed");
        if (app.status == SMAppServiceStatusEnabled) return 2;
        return app.status == SMAppServiceStatusRequiresApproval ? 3 : 1;
    }
}

// Who asks to see Vlad writes to this pipe, which the window loop waits on.
static int vlad_bell[2] = {-1, -1};

static void vlad_ring(void) {
    char one = 1;
    (void)write(vlad_bell[1], &one, 1);
}

// Each history folder has its own Vlad.
static NSString *const VLAD_SHOW = @"com.chrsx3.vlad.show";

// Vlad leaves, unless an image is being drawn on and the answer is to stay. Blood
// hears it: see "HEARD_LEAVE" in carry.blood.
uint64_t vlad_leave(void) {
    vlad_edit_leave(^{ vlad_tell(VLAD_LEAVE, 0, 0); });
    return 1;
}

@interface VladDoor : NSObject
@end
@implementation VladDoor
// A second copy started: see "vlad_knock".
- (void)knock:(NSNotification *)note {
    vlad_ring();
}
// The Finder or "open" on an app that is already running.
- (void)reopen:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    vlad_ring();
}
// Asked to quit from outside, as when the Mac shuts down or Homebrew updates it.
// Blood answers "no", which stops the shutdown, and to it closing a panel is only
// hiding it. Vlad leaves as with its own button.
- (void)quit:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    vlad_leave();
}
@end

// Blood's menu, which nobody sees, takes keys that make no sense for a panel
// with no title bar: ⌘W cannot close it and is still swallowed, and ⌘Q or ⌘H
// would quit or hide what keeps the history. They are left to Vlad.
void vlad_free_keys(NSMenu *bar) {
    for (NSMenuItem *top in bar.itemArray) {
        for (NSMenuItem *item in top.submenu.itemArray) {
            SEL does = item.action;
            if (does == @selector(performClose:) || does == @selector(hide:) || does == @selector(hideOtherApplications:)
                || does == @selector(performMiniaturize:) || does == @selector(toggleFullScreen:)
                || does == NSSelectorFromString(@"cmdQuit:")) item.keyEquivalent = @"";
        }
    }
}

// Becomes readable when someone asks to see Vlad.
int32_t vlad_door(const uint8_t *home, size_t n) {
    static VladDoor *door;
    if (vlad_bell[0] >= 0) return vlad_bell[0];
    if (pipe(vlad_bell)) return -1;
    for (int i = 0; i < 2; i++) {
        fcntl(vlad_bell[i], F_SETFL, O_NONBLOCK);
        fcntl(vlad_bell[i], F_SETFD, FD_CLOEXEC);
    }
    @autoreleasepool {
        vlad_free_keys(NSApp.mainMenu);
        door = [VladDoor new];
        NSString *folder = [[NSString alloc] initWithBytes:home length:n encoding:NSUTF8StringEncoding] ?: @"";
        // Delivered at once: an app that is never in front would otherwise wait.
        [NSDistributedNotificationCenter.defaultCenter addObserver:door selector:@selector(knock:) name:VLAD_SHOW
            object:folder suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
        [NSAppleEventManager.sharedAppleEventManager setEventHandler:door andSelector:@selector(reopen:reply:)
            forEventClass:kCoreEventClass andEventID:kAEReopenApplication];
        [NSAppleEventManager.sharedAppleEventManager setEventHandler:door andSelector:@selector(quit:reply:)
            forEventClass:kCoreEventClass andEventID:kAEQuitApplication];
    }
    return vlad_bell[0];
}

uint64_t vlad_answer(void) {
    char spent[64];
    while (vlad_bell[0] >= 0 && read(vlad_bell[0], spent, sizeof spent) > 0) {}
    return 1;
}

void vlad_knock(NSString *folder) {
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:VLAD_SHOW object:folder userInfo:nil
        deliverImmediately:YES];
}
