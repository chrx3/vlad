// The shortcuts of Apple's Shortcuts app, "recipes" here: listed and run with the
// system's own tool, /usr/bin/shortcuts, by their identifiers and with no shell.
// The list is read off the main thread, for a few seconds at most, and kept in
// memory only. What one prints is dropped. See recipes.blood.
#import <AppKit/AppKit.h>
#include <signal.h>

#import "vlad.h"

// reach.m: a text of others on one line, with nothing that turns it, cut short.
NSString *vlad_reach_clean(NSString *text);

static const NSTimeInterval LIST_WAIT = 5, LIST_AGAIN = 60;
static const NSUInteger LIST_MOST = 500, LIST_BYTES = 1 << 20;

// All of this is the main thread's.
static NSData *listed;
static NSDictionary<NSString *, NSString *> *names;
static NSMutableSet<NSString *> *running;
static BOOL reading;
static double asked_at = -1e9;
static uint64_t turn;
static double list_wait = 5;
static NSString *(^instead)(NSArray<NSString *> *);

// For tools/check_recipe.m, which runs none of the person's: the block is told
// the arguments and names what is run in place of the tool, nil for none. It also
// forgets what was read.
void vlad_recipes_pretend(NSString *(^with)(NSArray<NSString *> *), double wait) {
    instead = [with copy];
    list_wait = wait > 0 ? wait : LIST_WAIT;
    listed = nil;
    names = nil;
    reading = NO;
    asked_at = -1e9;
    turn++;
}

static NSTask *recipe_task(NSArray<NSString *> *with) {
    NSString *tool = instead ? instead(with) : @"/usr/bin/shortcuts";
    if (!tool) return nil;
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:tool];
    task.arguments = with;
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    return task;
}

// "Name (IDENTIFIER)" a line. A name with a line break in it comes in pieces,
// which are put back together. Gives the lines for Blood, the identifier and the
// clean name, and the names as they are.
NSString *vlad_recipes_parse(NSString *text, NSMutableDictionary<NSString *, NSString *> *raw) {
    NSMutableString *out = [NSMutableString stringWithString:@"1\n"];
    NSMutableString *held = [NSMutableString string];
    NSUInteger count = 0;
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (count == LIST_MOST) break;
        NSUInteger n = line.length;
        NSString *id_ = n >= 39 && [line hasSuffix:@")"] && [[line substringWithRange:NSMakeRange(n - 39, 2)] isEqualToString:@" ("]
            ? [line substringWithRange:NSMakeRange(n - 37, 36)] : nil;
        if (!id_ || ![[NSUUID alloc] initWithUUIDString:id_]) {
            if (held.length < 1000) [held appendFormat:@"%@\n", line];
            continue;
        }
        NSString *name = [held stringByAppendingString:[line substringToIndex:n - 39]];
        [held setString:@""];
        NSString *clean = [vlad_reach_clean(name) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!clean.length) continue;
        raw[id_] = name;
        [out appendFormat:@"%@\t%@\n", id_, clean];
        count++;
    }
    return out;
}

static void publish(uint64_t mine, NSData *data) {
    if (mine != turn) return;
    reading = NO;
    NSMutableDictionary *raw = [NSMutableDictionary dictionary];
    // Not text, or a tool that failed: no rows.
    NSString *text = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    listed = [vlad_recipes_parse(text ?: @"", raw) dataUsingEncoding:NSUTF8StringEncoding];
    names = raw;
    vlad_tell(VLAD_RECIPES, 0, 0);
}

// Reads the list, at most once a minute. 1 if it set out to.
uint64_t vlad_recipes_ask(void) {
    double now = NSProcessInfo.processInfo.systemUptime;
    if (reading || now - asked_at < LIST_AGAIN) return 0;
    asked_at = now;
    reading = YES;
    uint64_t mine = turn;
    double wait = list_wait;
    NSTask *task = recipe_task(@[@"list", @"--show-identifiers"]);
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    dispatch_semaphore_t read = dispatch_semaphore_create(0), over = dispatch_semaphore_create(0);
    NSMutableData *got = [NSMutableData data];
    pipe.fileHandleForReading.readabilityHandler = ^(NSFileHandle *from) {
        NSData *part = from.availableData;
        @synchronized (got) {
            if (part.length && got.length < LIST_BYTES) [got appendData:part];
        }
        if (part.length) return;
        from.readabilityHandler = nil;
        dispatch_semaphore_signal(read);
    };
    task.terminationHandler = ^(NSTask *t) { dispatch_semaphore_signal(over); };
    if (![task launchAndReturnError:nil]) {
        pipe.fileHandleForReading.readabilityHandler = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ publish(mine, nil); });
        return 1;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        dispatch_time_t until = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC));
        BOOL late = dispatch_semaphore_wait(read, until) || dispatch_semaphore_wait(over, until);
        if (late) kill(task.processIdentifier, SIGKILL);
        pipe.fileHandleForReading.readabilityHandler = nil;
        NSData *data = nil;
        if (!late && task.terminationReason == NSTaskTerminationReasonExit && task.terminationStatus == 0) {
            @synchronized (got) { data = [got copy]; }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ publish(mine, data); });
    });
    return 1;
}

// The last list read, as many bytes as it says; none before the first.
uint64_t vlad_recipes_take(uint8_t *out, size_t cap) {
    if (out && listed.length && cap >= listed.length) memcpy(out, listed.bytes, listed.length);
    return listed.length;
}

static void told(uint64_t what, uint64_t seconds, uint64_t tag) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000 + MIN(seconds, 999), tag); });
}

// Runs one by its identifier, with no limit of time. It is not Vlad's to end: it
// goes on if Vlad quits. "tag" comes back with how it went. 2 if it is running.
uint64_t vlad_recipes_run(const uint8_t *text, size_t n, uint64_t tag) {
    @autoreleasepool {
        NSString *which = vlad_string(text, n);
        // Nothing but an identifier: never taken for an option.
        if (!which.length || ![[NSUUID alloc] initWithUUIDString:which]) return 0;
        if (!running) running = [NSMutableSet set];
        if ([running containsObject:which]) return 2;
        NSTask *task = recipe_task(@[@"run", which]);
        task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
        double from = NSProcessInfo.processInfo.systemUptime;
        task.terminationHandler = ^(NSTask *t) {
            BOOL well = t.terminationReason == NSTaskTerminationReasonExit && t.terminationStatus == 0;
            dispatch_async(dispatch_get_main_queue(), ^{
                [running removeObject:which];
                told(well ? VLAD_DEED_RECIPE_DONE : VLAD_DEED_RECIPE_FAILED,
                    (uint64_t)(NSProcessInfo.processInfo.systemUptime - from), tag);
            });
        };
        if (![task launchAndReturnError:nil]) {
            told(VLAD_DEED_RECIPE_FAILED, 0, tag);
            return 1;
        }
        [running addObject:which];
        return 1;
    }
}

// Shows one in the Shortcuts app: "identifier TAB name". The address takes a
// name, so the one the tool gave is used if it is still at hand.
uint64_t vlad_recipes_open(const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *what = vlad_string(text, n);
        NSRange tab = [what rangeOfString:@"\t"];
        if (tab.location == NSNotFound) return 0;
        NSString *name = names[[what substringToIndex:tab.location]] ?: [what substringFromIndex:NSMaxRange(tab)];
        NSCharacterSet *plain = [NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
        NSString *address = [@"shortcuts://open-shortcut?name=" stringByAppendingString:
            [name stringByAddingPercentEncodingWithAllowedCharacters:plain] ?: @""];
        if (instead) {
            instead(@[@"open", address]);
            return 1;
        }
        return [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:address]];
    }
}
