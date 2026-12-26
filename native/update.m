// A newer Vlad. Once a day it asks GitHub which is the last one, with nothing in
// the question but the question. Only when it is told to, it brings it, sees that
// it is the one that was announced, leaves it in its own place and opens it.
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#include <spawn.h>
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>

#import "vlad.h"

// What Homebrew reads: the version and the sum of its file, written once that
// file can be downloaded.
static NSString *const UPDATE_LIST = @"https://raw.githubusercontent.com/chrx3/vlad/main/Casks/vlad.rb";
static NSString *const UPDATE_FILES = @"https://github.com/chrx3/vlad/releases/download/v%@/";
static NSString *const UPDATE_PAGE = @"https://github.com/chrx3/vlad/releases/latest";

enum { UPDATE_SOON = 20, UPDATE_DAY = 24 * 3600, UPDATE_AGAIN = 1800, UPDATE_MOST = 200 * 1024 * 1024 };

// For trying it out: a folder, or an address, with the cask and the disk image.
static NSString *update_from(void) {
    const char *from = getenv("VLAD_UPDATE_FROM");
    return from && *from ? [@(from) stringByAppendingString:[@(from) hasSuffix:@"/"] ? @"" : @"/"] : nil;
}

// Where to get it by hand. Nothing is put on screen while it is tried out.
static NSString *update_page(void) { return update_from() ? @"" : UPDATE_PAGE; }

// ---- what is said about a version ----

// "1.2.3" as one number that grows with it, 0 for anything else.
uint64_t vlad_update_number(NSString *name) {
    NSArray<NSString *> *parts = [name componentsSeparatedByString:@"."];
    if (parts.count != 3) return 0;
    uint64_t all = 0;
    for (NSString *part in parts) {
        if (!part.length || part.length > 4 || [part rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].length) return 0;
        all = all << 16 | (uint64_t)part.intValue;
    }
    return all;
}

static NSString *update_field(NSString *text, NSString *pattern) {
    NSRegularExpression *look = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionAnchorsMatchLines error:nil];
    NSArray<NSTextCheckingResult *> *found = [look matchesInString:text options:0 range:NSMakeRange(0, text.length)];
    return found.count == 1 ? [text substringWithRange:[found[0] rangeAtIndex:1]] : nil;
}

// The version and the sum that a cask says. Nothing if either is not there once
// and written as it should be: they end up in an address.
BOOL vlad_update_read(NSData *data, NSString **name, NSString **sum) {
    if (!data.length || data.length > 64 * 1024) return NO;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!text) return NO;
    *name = update_field(text, @"^\\s*version\\s+\"([0-9.]{5,14})\"\\s*$");
    *sum = update_field(text, @"^\\s*sha256\\s+\"([0-9a-f]{64})\"\\s*$");
    return *name && *sum && vlad_update_number(*name);
}

NSString *vlad_update_sum(NSURL *file) {
    NSInputStream *in = [NSInputStream inputStreamWithURL:file];
    [in open];
    CC_SHA256_CTX all;
    CC_SHA256_Init(&all);
    uint8_t some[65536];
    NSInteger n;
    while ((n = [in read:some maxLength:sizeof some]) > 0) CC_SHA256_Update(&all, some, (CC_LONG)n);
    BOOL whole = !n && in.streamStatus != NSStreamStatusError;
    [in close];
    if (!whole) return nil;
    uint8_t sum[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(sum, &all);
    NSMutableString *out = [NSMutableString string];
    for (size_t i = 0; i < sizeof sum; i++) [out appendFormat:@"%02x", sum[i]];
    return out;
}

// ---- the one that was brought ----

// Its folder can be written in, and it is not the copy macOS runs an app from
// when it was never moved out of where it was downloaded.
BOOL vlad_update_fits(NSURL *app) {
    if (![app.pathExtension isEqualToString:@"app"] || [app.path containsString:@"/AppTranslocation/"]) return NO;
    return !access(app.fileSystemRepresentation, W_OK) && !access(app.URLByDeletingLastPathComponent.fileSystemRepresentation, W_OK);
}

// It is this same app, in that version, whole and able to open on this Mac.
BOOL vlad_update_good(NSURL *app, NSString *name) {
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:[app URLByAppendingPathComponent:@"Contents/Info.plist"] error:nil];
    if (![info[@"CFBundleIdentifier"] isEqual:NSBundle.mainBundle.bundleIdentifier] || ![info[@"CFBundleShortVersionString"] isEqual:name]) return NO;
    NSArray<NSString *> *least = [[info[@"LSMinimumSystemVersion"] description] componentsSeparatedByString:@"."];
    NSOperatingSystemVersion want = {least.firstObject.integerValue, least.count > 1 ? least[1].integerValue : 0, least.count > 2 ? least[2].integerValue : 0};
    if (![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:want]) return NO;
    SecStaticCodeRef code = NULL;
    if (SecStaticCodeCreateWithPath((__bridge CFURLRef)app, kSecCSDefaultFlags, &code) || !code) return NO;
    BOOL whole = !SecStaticCodeCheckValidity(code, kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode, NULL);
    CFRelease(code);
    return whole;
}

static BOOL update_run(NSString *tool, NSArray<NSString *> *with) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:tool];
    task.arguments = with;
    task.standardInput = task.standardOutput = task.standardError = NSFileHandle.fileHandleWithNullDevice;
    dispatch_semaphore_t over = dispatch_semaphore_create(0);
    __block BOOL well = NO;
    task.terminationHandler = ^(NSTask *it) {
        well = it.terminationReason == NSTaskTerminationReasonExit && !it.terminationStatus;
        dispatch_semaphore_signal(over);
    };
    if (![task launchAndReturnError:nil]) return NO;
    if (!dispatch_semaphore_wait(over, dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC))) return well;
    [task terminate];
    return NO;
}

// Takes the app out of the disk image into "work". Never on the main thread. The
// image has its own sum looked at here: it is not verified twice.
NSURL *vlad_update_open(NSURL *image, NSURL *work, NSString *name, NSString *sum) {
    if (![vlad_update_sum(image) isEqualToString:sum]) return nil;
    NSURL *disk = [work URLByAppendingPathComponent:@"disk"], *app = [work URLByAppendingPathComponent:@"Vlad.app"];
    if (![NSFileManager.defaultManager createDirectoryAtURL:disk withIntermediateDirectories:YES attributes:nil error:nil]) return nil;
    if (!update_run(@"/usr/bin/hdiutil", @[@"attach", @"-quiet", @"-nobrowse", @"-readonly", @"-noverify", @"-noautoopen", @"-mountpoint", disk.path, image.path])) return nil;
    BOOL out = update_run(@"/usr/bin/ditto", @[[disk URLByAppendingPathComponent:@"Vlad.app"].path, app.path]);
    if (!update_run(@"/usr/bin/hdiutil", @[@"detach", @"-quiet", disk.path])) update_run(@"/usr/bin/hdiutil", @[@"detach", @"-quiet", @"-force", disk.path]);
    return out && vlad_update_good(app, name) ? app : nil;
}

// What is left to do once Vlad is gone, by a shell that outlives it: one takes
// the place of the other and is opened. If it cannot, the one there was is.
static const char UPDATE_SWAP[] =
    "i=0\n"
    "while kill -0 \"$1\" 2>/dev/null; do\n"
    "    i=$((i + 1))\n"
    "    if [ $i -gt 600 ]; then rm -rf \"$4\"; exit 1; fi\n"
    "    sleep 0.1\n"
    "done\n"
    "new=$2 app=$3 work=$4 page=$5\n"
    "shift 5\n"
    "if mv \"$app\" \"$work/before.app\" && mv \"$new\" \"$app\"; then\n"
    "    open -n --env VLAD_UPDATED=1 \"$@\" \"$app\"\n"
    "else\n"
    "    if [ -d \"$work/before.app\" ] && [ ! -d \"$app\" ]; then mv \"$work/before.app\" \"$app\" || exit 1; fi\n"
    "    open -n \"$@\" \"$app\"\n"
    "    [ -z \"$page\" ] || open \"$page\"\n"
    "fi\n"
    "rm -rf \"$work\"\n";

BOOL vlad_update_swap(NSURL *fresh, NSURL *app, NSURL *work, pid_t after) {
    NSMutableArray<NSString *> *with = [@[@"/bin/sh", @"-c", @(UPDATE_SWAP), @"vlad-update", @(after).stringValue,
        fresh.path, app.path, work.path, update_page()] mutableCopy];
    // One that keeps its history elsewhere goes on there.
    for (NSString *name in @[@"VLAD_HOME", @"VLAD_BOARD", @"VLAD_UPDATE_FROM"]) {
        const char *value = getenv(name.UTF8String);
        if (value) [with addObjectsFromArray:@[@"--env", [NSString stringWithFormat:@"%@=%s", name, value]]];
    }
    char **argv = calloc(with.count + 1, sizeof *argv);
    for (NSUInteger i = 0; i < with.count; i++) argv[i] = strdup(with[i].UTF8String);
    posix_spawnattr_t how;
    posix_spawnattr_init(&how);
    // On its own, or it would go with this one.
    posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT);
    extern char **environ;
    pid_t child = 0;
    int why = posix_spawn(&child, "/bin/sh", NULL, &how, argv, environ);
    posix_spawnattr_destroy(&how);
    for (NSUInteger i = 0; i < with.count; i++) free(argv[i]);
    free(argv);
    return !why;
}

// ---- asking and bringing ----

static void update_say(uint64_t what, uint64_t with) { vlad_tell(VLAD_UPDATE, what, with); }

@interface VladUpdate : NSObject <NSURLSessionDownloadDelegate>
@end

@implementation VladUpdate {
    NSURLSession *_line;
    dispatch_source_t _clock;
    NSString *_name, *_sum;
    NSURL *_work, *_fresh;
    BOOL _asking, _bringing, _daily;
    uint64_t _part;
}

+ (VladUpdate *)one {
    static VladUpdate *one;
    if (!one) one = [VladUpdate new];
    return one;
}

- (NSURLSession *)line {
    if (_line) return _line;
    NSURLSessionConfiguration *how = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    how.timeoutIntervalForRequest = 20;
    how.HTTPCookieStorage = nil;
    how.URLCache = nil;
    // The one of the system says the version of this and of the Mac.
    how.HTTPAdditionalHeaders = @{@"User-Agent": @"Vlad"};
    return _line = [NSURLSession sessionWithConfiguration:how delegate:self delegateQueue:NSOperationQueue.mainQueue];
}

- (uint64_t)mine { return vlad_update_number([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]); }

// By the clock on the wall: a Mac that slept through it is asked on waking.
- (void)daily:(BOOL)on after:(int64_t)seconds {
    _daily = on;
    if (_clock) dispatch_source_cancel(_clock);
    _clock = nil;
    if (!on) return;
    _clock = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(_clock, dispatch_walltime(NULL, seconds * (int64_t)NSEC_PER_SEC), DISPATCH_TIME_FOREVER, (uint64_t)(seconds / 10 + 1) * NSEC_PER_SEC);
    __weak VladUpdate *me = self;
    dispatch_source_set_event_handler(_clock, ^{ [me ask]; });
    dispatch_resume(_clock);
}

- (void)ask {
    if (_asking || _bringing) return;
    _asking = YES;
    NSString *from = update_from();
    NSURL *list = [NSURL URLWithString:from ? [from stringByAppendingString:@"vlad.rb"] : UPDATE_LIST];
    [[self.line dataTaskWithURL:list completionHandler:^(NSData *data, NSURLResponse *answer, NSError *error) {
        self->_asking = NO;
        BOOL web = [answer isKindOfClass:NSHTTPURLResponse.class];
        NSString *name, *sum;
        BOOL well = !error && (!web || ((NSHTTPURLResponse *)answer).statusCode == 200) && vlad_update_read(data, &name, &sum);
        if (self->_daily) [self daily:YES after:well ? UPDATE_DAY : UPDATE_AGAIN];
        if (!well) return update_say(VLAD_UPDATE_UNREACHED, 0);
        if (vlad_update_number(name) <= self.mine) return update_say(VLAD_UPDATE_LATEST, 0);
        if (![name isEqualToString:self->_name]) [self forget];
        self->_name = name;
        self->_sum = sum;
        update_say(VLAD_UPDATE_OUT, vlad_update_number(name));
    }] resume];
}

- (void)forget {
    if (_work) [NSFileManager.defaultManager removeItemAtURL:_work error:nil];
    _work = _fresh = nil;
}

- (void)fail {
    _bringing = NO;
    [self forget];
    fprintf(stderr, "vlad: could not update\n");
    update_say(VLAD_UPDATE_FAILED, 0);
}

- (void)bring {
    if (_bringing || !_name) return;
    NSURL *app = NSBundle.mainBundle.bundleURL;
    if (!vlad_update_fits(app)) {
        if (update_page().length) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:update_page()]];
        return update_say(VLAD_UPDATE_BY_HAND, 0);
    }
    _bringing = YES;
    if (_fresh) return [self swap];
    _part = 0;
    // On the disk of the app, so that taking its place is only a new name.
    _work = [NSFileManager.defaultManager URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:app create:YES error:nil];
    if (!_work) return [self fail];
    NSString *from = update_from() ?: [NSString stringWithFormat:UPDATE_FILES, _name];
    [[self.line downloadTaskWithURL:[NSURL URLWithString:[from stringByAppendingFormat:@"Vlad_%@_arm64.dmg", _name]]] resume];
}

- (void)URLSession:(NSURLSession *)line downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)some
    totalBytesWritten:(int64_t)had totalBytesExpectedToWrite:(int64_t)all {
    if (had > UPDATE_MOST || all > UPDATE_MOST) return [task cancel];
    uint64_t part = all > 0 ? (uint64_t)(had * 100 / all) / 5 * 5 : 0;
    if (part <= _part) return;
    _part = part;
    update_say(VLAD_UPDATE_PART, part);
}

- (void)URLSession:(NSURLSession *)line downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)file {
    BOOL web = [task.response isKindOfClass:NSHTTPURLResponse.class];
    if (web && ((NSHTTPURLResponse *)task.response).statusCode != 200) return;
    // It is only there until this returns.
    NSURL *image = [_work URLByAppendingPathComponent:@"Vlad.dmg"], *work = _work;
    if (![NSFileManager.defaultManager moveItemAtURL:file toURL:image error:nil]) return;
    NSString *name = _name, *sum = _sum;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSURL *fresh = vlad_update_open(image, work, name, sum);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!fresh) return [self fail];
            self->_fresh = fresh;
            [self swap];
        });
    });
}

- (void)URLSession:(NSURLSession *)line task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (![task isKindOfClass:NSURLSessionDownloadTask.class]) return;
    BOOL there = [NSFileManager.defaultManager fileExistsAtPath:[_work URLByAppendingPathComponent:@"Vlad.dmg"].path];
    if (error || !there) [self fail];
}

- (void)swap {
    // Should an image with something to lose keep Vlad here, it is offered again.
    _bringing = NO;
    update_say(VLAD_UPDATE_OUT, vlad_update_number(_name));
    vlad_edit_leave(^{
        if (!self->_fresh) return;
        if (!vlad_update_swap(self->_fresh, NSBundle.mainBundle.bundleURL, self->_work, getpid())) return [self fail];
        self->_work = self->_fresh = nil;
        vlad_tell(VLAD_LEAVE, 0, 0);
    });
}
@end

// want: 0 stops asking by itself, 1 asks once a day, 2 asks now and 3 brings the
// one that is out and opens it in the place of this one.
uint64_t vlad_update(uint64_t want) {
    static BOOL greeted;
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"app"]) return 0;
        VladUpdate *one = VladUpdate.one;
        if (!greeted && getenv("VLAD_UPDATED")) update_say(VLAD_UPDATE_DONE, one.mine);
        greeted = YES;
        unsetenv("VLAD_UPDATED");
        // One that only is being tried out asks nobody.
        BOOL trial = getenv("VLAD_HOME") && !update_from();
        if (want == 3) [one bring];
        else if (want == 2) [one ask];
        else [one daily:want == 1 && !trial after:update_from() ? 1 : UPDATE_SOON];
    }
    return 1;
}
