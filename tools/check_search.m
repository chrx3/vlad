// Checks the native side of the search of the Mac (native/mac.m) against the
// real index, without a window. It asks about what every Mac has, the apps and
// panes of the system, and prints counts and times only: never the name or the
// path of anything of the user's.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Carbon/Carbon.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#include <mach/mach.h>
#include <stdint.h>
#include <sys/resource.h>
#include <sys/stat.h>

#import "vlad.h"

uint64_t vlad_mac_ask(const uint8_t *text, size_t n);
uint64_t vlad_mac_take(uint8_t *out, size_t cap);
uint64_t vlad_mac_icon(const uint8_t *path, size_t n, uint64_t side, uint8_t *out, size_t cap);
uint64_t vlad_mac_looking(void);
uint64_t vlad_mac_run(const uint8_t *what, size_t n);
int vlad_can_lock(void);
uint64_t vlad_hotkey_used(uint64_t code, uint64_t held);
NSURL *vlad_mac_target(NSString *path);
NSURL *vlad_openable(NSString *text);
NSString *vlad_mac_escape(NSString *word);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_beside(const uint8_t *path, size_t n, uint64_t w, uint64_t h, uint64_t *info, size_t room, uint8_t *out, size_t cap);
uint64_t vlad_beside_forget(void);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static double now_ms(void) { return NSProcessInfo.processInfo.systemUptime * 1000; }
static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

static double resident_mb(void) {
    struct mach_task_basic_info info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) return 0;
    return info.resident_size / 1048576.0;
}

static double cpu_ms(void) {
    struct rusage u;
    getrusage(RUSAGE_SELF, &u);
    return (u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1000.0 + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1000.0;
}

static uint64_t ask(NSString *text) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_mac_ask(data.bytes, data.length);
}

static NSArray<NSString *> *take(void) {
    uint64_t n = vlad_mac_take(NULL, 0);
    if (!n) return @[];
    NSMutableData *data = [NSMutableData dataWithLength:n];
    vlad_mac_take(data.mutableBytes, n);
    return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\n"];
}

// Waits until a question is over, or for so long. Says when the first results
// and the end came, in ms from the start.
static NSArray<NSString *> *answer(NSString *text, double *first, double *end) {
    double start = now_ms();
    uint64_t number = ask(text);
    *first = *end = 0;
    NSArray<NSString *> *lines = @[];
    while (now_ms() - start < 15000 && !*end) {
        pump(0.005);
        uint64_t news[3];
        while (vlad_heard(news, 3)) {
            if (news[0] != VLAD_MAC_NEWS || news[2] != 0) continue;
            lines = take();
            NSArray<NSString *> *head = [lines.firstObject componentsSeparatedByString:@"\t"];
            if (head.count < 2 || (uint64_t)head[0].longLongValue != number) continue;
            if (!*first) *first = now_ms() - start;
            if (head[1].intValue != 1) *end = now_ms() - start;
        }
    }
    return lines;
}

// The results of a batch, as their fields; the first line is not one.
static NSArray<NSArray<NSString *> *> *results(NSArray<NSString *> *lines) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSArray *f = [lines[i] componentsSeparatedByString:@"\t"];
        if (f.count == 7) [out addObject:f];
    }
    return out;
}

static BOOL holds(NSArray<NSArray<NSString *> *> *all, NSString *path) {
    for (NSArray<NSString *> *f in all) if ([f[6] isEqualToString:path]) return YES;
    return NO;
}

// The opaque pixels of an icon of 64, waiting for it to be drawn.
static int drawn(NSString *name) {
    NSData *path = [name dataUsingEncoding:NSUTF8StringEncoding];
    static uint8_t pixels[64 * 64 * 4];
    double start = now_ms();
    while (!vlad_mac_icon(path.bytes, path.length, 64, pixels, sizeof pixels) && now_ms() - start < 5000) pump(0.01);
    int solid = 0;
    for (int i = 0; i < 64 * 64; i++) solid += pixels[i * 4 + 3] > 200;
    return solid;
}

// Whether this process holds the assertion that keeps the Mac awake.
static BOOL asserted(void) {
    CFDictionaryRef all = NULL;
    if (IOPMCopyAssertionsByProcess(&all) != kIOReturnSuccess || !all) return NO;
    NSDictionary<NSNumber *, NSArray<NSDictionary *> *> *by = CFBridgingRelease(all);
    for (NSDictionary *one in by[@(getpid())]) {
        if ([one[(__bridge NSString *)kIOPMAssertionNameKey] isEqual:@"Vlad keeps the Mac awake"]) return YES;
    }
    return NO;
}

// The last news of a command, after what was on its way has arrived.
static BOOL deed_news(uint64_t *what, uint64_t *until) {
    pump(0.05);
    BOOL any = NO;
    uint64_t news[3];
    while (vlad_heard(news, 3)) {
        if (news[0] != VLAD_DEED) continue;
        *what = news[1], *until = news[2], any = YES;
    }
    return any;
}

static uint64_t run(NSString *name) {
    NSData *data = [name dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_mac_run(data.bytes, data.length);
}

// The other commands, of system.m. None is done here: a block takes their place
// and only notes their names. Keeping awake is done for real and let go at once,
// as it changes nothing that stays.
static void deeds(void) {
    NSMutableArray<NSString *> *asked = [NSMutableArray array];
    vlad_system_pretend(^BOOL(NSString *what) {
        [asked addObject:what];
        return YES;
    });
    // First one that would do no harm: the rest only go if the block takes it.
    if (run(@"awake.off") != 1 || ![asked isEqualToArray:@[@"awake.off"]]) {
        check(NO, "a block takes the place of the commands");
        return;
    }
    [asked removeAllObjects];
    NSArray *all = @[@"volume.up", @"volume.down", @"volume.mute", @"volume.0", @"volume.25", @"volume.50", @"volume.75",
        @"volume.100", @"mic", @"appearance", @"hidden", @"eject", @"trash", @"saver", @"hide", @"awake.1", @"awake.4",
        @"awake.on", @"awake.off", @"restart", @"shutdown", @"logout"];
    NSUInteger known = 0;
    for (NSString *name in all) known += run(name) == 1;
    check(known == all.count && [asked isEqualToArray:all], "every command of the list is known");
    NSUInteger strangers = 0;
    for (NSString *name in @[@"", @"volume", @"volume.101", @"volume.up ", @"Restart", @"restart;rm", @"reboot",
             @"awake.2", @"empty", @"quit"]) strangers += run(name) != 0;
    check(!strangers && asked.count == all.count, "and nothing else is");
    vlad_system_pretend(nil);

    check(vlad_power_event(@"restart") == 'rest' && vlad_power_event(@"shutdown") == 'shut'
        && vlad_power_event(@"logout") == 'rlgo' && !vlad_power_event(@"sleep"), "each way of turning off has its event");
    check(vlad_volume_step(0.5, 1) == 9 / 16.0f && vlad_volume_step(0.5, -1) == 7 / 16.0f && vlad_volume_step(1, 1) == 1
        && vlad_volume_step(0, -1) == 0, "the volume goes by the sixteen steps of the keys");

    NSDictionary *usb = @{NSURLVolumeIsLocalKey: @YES, NSURLVolumeIsInternalKey: @NO};
    NSDictionary *image = @{NSURLVolumeIsLocalKey: @YES, NSURLVolumeIsEjectableKey: @YES};
    NSDictionary *inside = @{NSURLVolumeIsLocalKey: @YES, NSURLVolumeIsInternalKey: @YES, NSURLVolumeIsEjectableKey: @YES};
    NSDictionary *network = @{NSURLVolumeIsLocalKey: @NO, NSURLVolumeIsInternalKey: @NO, NSURLVolumeIsEjectableKey: @YES};
    NSDictionary *start = @{NSURLVolumeIsLocalKey: @YES, NSURLVolumeIsInternalKey: @NO, NSURLVolumeIsRootFileSystemKey: @YES};
    check(vlad_may_eject(usb, @"/Volumes/USB") && vlad_may_eject(image, @"/Volumes/Installer"), "external disks are ejected");
    check(!vlad_may_eject(inside, @"/Volumes/Data") && !vlad_may_eject(network, @"/Volumes/share")
        && !vlad_may_eject(start, @"/Volumes/Start") && !vlad_may_eject(usb, @"/") && !vlad_may_eject(usb, @"/System/Volumes/Data")
        && !vlad_may_eject(@{NSURLVolumeIsLocalKey: @YES}, @"/Volumes/unknown") && !vlad_may_eject(@{}, @"/Volumes/x"),
        "and never an internal or a network one");

    uint64_t what = 0, until = 0, before = vlad_now();
    BOOL held = run(@"awake.1") == 1 && vlad_awake() && asserted();
    check(held && deed_news(&what, &until) && what == VLAD_DEED_AWAKE * 1000 + 1
        && until >= before + 3600000 && until < before + 3610000, "the Mac is kept awake for an hour");
    check(run(@"awake.on") == 1 && asserted() && deed_news(&what, &until) && what == VLAD_DEED_AWAKE * 1000 && !until,
        "or until it is let go");
    check(run(@"awake.off") == 1 && !vlad_awake() && !asserted() && deed_news(&what, &until) && what == VLAD_DEED_SLEEPS * 1000,
        "and then it can sleep");
}

// The launcher. Its commands are never run here: they would lock this Mac.
static void launcher(void) {
    int blank = 0;
    for (NSString *name in @[@"doc.on.clipboard", @"gearshape", @"lock", @"display", @"moon", @"doc.on.doc", @"link", @"paintpalette", @"equal", @"globe", @"safari",
        @"play.rectangle", @"chevron.left.forwardslash.chevron.right", @"book.closed", @"map", @"character.bubble",
        @"magnifyingglass", @"text.bubble", @"character.book.closed", @"checkmark", @"plus", @"doc.text.viewfinder",
             @"speaker", @"speaker.wave.1", @"speaker.wave.2", @"speaker.wave.3", @"speaker.slash", @"mic.slash", @"circle.lefthalf.filled",
             @"eye", @"eye.slash", @"eject", @"trash", @"photo.tv", @"cup.and.saucer", @"cup.and.saucer.fill", @"moon.zzz",
             @"arrow.clockwise", @"power", @"rectangle.portrait.and.arrow.right"]) {
        int solid = drawn([@"symbol:" stringByAppendingString:name]);
        // The veil behind is faint: what is solid is the symbol.
        if (solid < 40 || solid > 1600) { blank++; printf("     %s: %d\n", name.UTF8String, solid); }
    }
    check(!blank, "every symbol of the launcher is drawn");
    check(drawn(@"app:com.apple.finder") > 400, "an app is drawn by its bundle");
    check(drawn(@"app:com.example.nobody") == 0, "one that is not on this Mac has no icon");
    check(vlad_can_lock(), "this system can lock the screen");
    check(vlad_openable(@"dict://hello%20world") && vlad_openable(@"dict://cami%C3%B3n") && vlad_openable(@"https://vlad.example"), "the Dictionary and the web can be opened");
    BOOL other = NO;
    for (NSString *no in @[@"dict://", @"dict://a b", @"dict://a/b", @"DICT://a", @"file:///etc/passwd", @"javascript:alert(1)", @"x-dictionary:d:a", @"vlad://x"]) other |= vlad_openable(no) != nil;
    check(!other, "and nothing else");
    check(!vlad_mac_run((const uint8_t *)"rm", 2) && !vlad_mac_run(NULL, 0), "nothing but its commands is run");
    // Spotlight's depends on this Mac; nobody has this one.
    printf("     Command + Space is %s\n", vlad_hotkey_used(49, 8) ? "of macOS" : "free");
    check(!vlad_hotkey_used(111, 15), "a shortcut nobody has is free");
    double first, end;
    NSArray *found = results(answer(@"\x01", &first, &end));
    NSUInteger used = 0, others = 0;
    for (NSArray<NSString *> *f in found) {
        used += f[0].intValue == 0 && f[1].longLongValue > 0;
        others += f[0].intValue > 1;
    }
    printf("     only apps: first results %.0f ms, done %.0f ms, %lu with a date\n", first, end, (unsigned long)used);
    check(end > 0 && !others, "asked for the apps, it brings no files");
    found = results(answer(@"\x02", &first, &end));
    NSUInteger apps = 0, never = 0;
    for (NSArray<NSString *> *f in found) {
        apps += f[0].intValue < 2;
        never += f[1].longLongValue <= 0;
    }
    printf("     last files: first results %.0f ms, done %.0f ms, %lu of them\n", first, end, (unsigned long)found.count);
    check(end > 0 && !apps && !never, "asked for the last files, it brings no apps, and all with a date");
}

static void pure(NSString *work) {
    check([vlad_mac_escape(@"a\"b\\c*d") isEqualToString:@"a\\\"b\\\\c\\*d"], "quotes, backslashes and stars are escaped");
    NSString *file = [work stringByAppendingPathComponent:@"nota de prueba.txt"];
    [@"hola" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    check(vlad_mac_target(file).isFileURL, "a file that is there opens");
    check(!vlad_mac_target([work stringByAppendingPathComponent:@"no-esta"]), "one that is not there does not");
    check(vlad_mac_target(@"x-apple.systempreferences:com.apple.wifi-settings-extension") != nil, "a pane of Settings opens");
    check(!vlad_mac_target(@"https://example.com") && !vlad_mac_target(@"relativo/x") && !vlad_mac_target(@""),
        "nothing else does");

    NSData *path = [file dataUsingEncoding:NSUTF8StringEncoding];
    static uint8_t pixels[64 * 64 * 4];
    uint64_t at_once = vlad_mac_icon(path.bytes, path.length, 64, pixels, sizeof pixels);
    double start = now_ms();
    uint64_t ready = at_once;
    while (!ready && now_ms() - start < 5000) {
        pump(0.01);
        ready = vlad_mac_icon(path.bytes, path.length, 64, pixels, sizeof pixels);
    }
    int solid = 0;
    for (int i = 0; i < 64 * 64; i++) solid += pixels[i * 4 + 3] > 200;
    check(!at_once && ready, "an icon is drawn away from the main thread");
    check(solid > 400, "and it has something to show");
    printf("     icon of 64 px in %.0f ms\n", now_ms() - start);
    check(vlad_mac_icon(path.bytes, path.length, 64, pixels, 16) == 0, "a buffer too small is refused");
}

static void searching(void) {
    double first, end;
    NSArray<NSString *> *lines = answer(@"calc", &first, &end);
    NSArray *found = results(lines);
    printf("     \"calc\": first results %.0f ms, done %.0f ms, %lu lines\n", first, end, (unsigned long)found.count);
    int state = [[lines.firstObject componentsSeparatedByString:@"\t"] count] > 1
        ? [[lines.firstObject componentsSeparatedByString:@"\t"][1] intValue] : 0;
    if (state == 3) {
        printf("     Spotlight does not answer on this Mac: only apps and settings are checked\n");
    } else {
        check(state == 2, "the question ends");
    }
    NSArray<NSString *> *head = [lines.firstObject componentsSeparatedByString:@"\t"];
    check(head.count == 3 && [head[2] isEqualToString:NSHomeDirectory()], "the answer says where home is");
    check(holds(found, @"/System/Applications/Calculator.app"), "Calculator is found");
    NSUInteger panes = 0, apps = 0, bad = 0, twice = 0;
    NSMutableSet *seen = [NSMutableSet set];
    for (NSArray<NSString *> *f in found) {
        int kind = f[0].intValue;
        apps += kind == 0;
        panes += kind == 1;
        bad += !f[4].length || !(([f[6] hasPrefix:@"/"]) || (kind == 1 && [f[6] hasPrefix:@"x-apple.systempreferences:"]));
        twice += [seen containsObject:f[6]];
        [seen addObject:f[6]];
    }
    check(apps > 20 && panes > 20, "apps and settings are listed");
    check(!bad, "every line has a name and a place");
    check(!twice, "nothing comes twice");
    printf("     %lu apps, %lu panes of Settings\n", (unsigned long)apps, (unsigned long)panes);

    for (NSString *word in @[@"in", @"informe", @"\"comillas\" \\ * )", @"zqxjkvwq"]) {
        found = results(answer(word, &first, &end));
        printf("     %lu letters: first %.0f ms, done %.0f ms, %lu lines\n", (unsigned long)word.length, first, end,
            (unsigned long)found.count);
        check(first > 0 && end > 0, "answered and ended");
        check(found.count <= 1600, "what is handed over has a cap");
    }

    // One letter after another, as typed: only the last one is answered.
    double start = now_ms();
    uint64_t last = 0;
    for (NSString *word in @[@"ca", @"cal", @"calc", @"calcu", @"calcul"]) {
        last = ask(word);
        pump(0.03);
    }
    double asked = now_ms() - start;
    BOOL stale = NO, got = NO;
    while (now_ms() - start < 3000) {
        pump(0.01);
        uint64_t news[3];
        while (vlad_heard(news, 3)) {
            if (news[0] != VLAD_MAC_NEWS || news[2] != 0) continue;
            NSString *head = take().firstObject;
            if (!head) continue;
            if ((uint64_t)head.longLongValue != last) stale = YES; else got = YES;
        }
    }
    check(got && !stale, "a new letter leaves the older questions behind");
    printf("     five letters asked in %.0f ms\n", asked);

    double slowest = 0;
    for (int i = 0; i < 20; i++) {
        double t = now_ms();
        ask(i % 2 ? @"re" : @"informe");
        slowest = MAX(slowest, now_ms() - t);
    }
    check(slowest < 5, "asking never holds the main thread");
    printf("     the slowest of 20 asks took %.2f ms of the main thread\n", slowest);
    ask(@"");
    pump(0.3);
    check(!vlad_mac_take(NULL, 0), "an empty question stops and hands over nothing");

    // Asked while the one before still had something to tell, it ends all the same.
    int stuck = 0;
    for (int ms = 20; ms <= 1000; ms += 20) {
        ask(ms % 40 ? @"informe" : @"doc");
        pump(ms / 1000.0);
        uint64_t number = ask(@"\x01");
        double t = now_ms();
        BOOL over = NO;
        while (!over && now_ms() - t < 1500) {
            pump(0.005);
            NSArray<NSString *> *head = [take().firstObject componentsSeparatedByString:@"\t"];
            over = head.count > 1 && (uint64_t)head[0].longLongValue == number && head[1].intValue == 2;
        }
        stuck += !over;
    }
    check(!stuck, "no question is left without its end");
    ask(@"");
}

// Apps and panes are listed under the name of the language in use, and keep the
// other one to be found by it.
static void tongues(void) {
    double first, end;
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        NSString *name = nil, *other = nil;
        for (NSArray<NSString *> *f in results(answer(spanish ? @"calcu" : @"calc", &first, &end))) {
            if ([f[6] isEqualToString:@"/System/Applications/Calculator.app"]) { name = f[4]; other = f[5]; }
        }
        check(spanish ? [name isEqualToString:@"Calculadora"] : [name isEqualToString:@"Calculator"] && [other isEqualToString:@"Calculadora"],
            spanish ? "in Spanish, Calculator is Calculadora" : "in English it is Calculator, and Calculadora still finds it");
    }
    ask(@"");
}

// The dates the apps came with stay with them in the questions that follow.
static void dates(void) {
    double first, end;
    NSMutableSet<NSString *> *dated = [NSMutableSet set];
    for (NSArray<NSString *> *f in results(answer(@"\x01", &first, &end))) {
        if (f[0].intValue == 0 && f[1].longLongValue > 0) [dated addObject:f[6]];
    }
    // The first batch of a question, before the index says anything.
    uint64_t number = ask(@"ca");
    double start = now_ms();
    NSArray<NSString *> *lines = @[];
    while (now_ms() - start < 3000) {
        pump(0.001);
        lines = take();
        if ([[lines.firstObject componentsSeparatedByString:@"\t"].firstObject longLongValue] == (long long)number) break;
    }
    NSUInteger lost = dated.count;
    for (NSArray<NSString *> *f in results(lines)) if (f[1].longLongValue > 0 && [dated containsObject:f[6]]) lost--;
    printf("     %lu apps with a date, %lu without it at the next question\n", (unsigned long)dated.count, (unsigned long)lost);
    check(!lost, "a typed question keeps when each app was used");
    ask(@"");
}

// An app taken away is not offered any more. It runs in a home of its own, made
// by "main": nothing is put among the apps of the person.
static int gone(void) {
    NSFileManager *files = NSFileManager.defaultManager;
    NSString *app = [NSHomeDirectory() stringByAppendingPathComponent:@"Applications/Zqxj Check.app"];
    [files createDirectoryAtPath:app withIntermediateDirectories:YES attributes:nil error:nil];
    double first, end;
    BOOL listed = holds(results(answer(@"zqxj", &first, &end)), app);
    [files removeItemAtPath:app error:nil];
    BOOL still = holds(results(answer(@"zqxj", &first, &end)), app);
    ask(@"");
    return listed && !still ? 0 : 1;
}

static int apart(NSString *me, NSString *home) {
    NSMutableDictionary *env = [NSProcessInfo.processInfo.environment mutableCopy];
    env[@"CFFIXED_USER_HOME"] = home;
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:me];
    task.arguments = @[@"gone"];
    task.environment = env;
    if (![task launchAndReturnError:nil]) return 1;
    [task waitUntilExit];
    return task.terminationStatus;
}

// The clock of other places for the calculator (native/clock.m), on fixed
// moments, and that this Mac knows every zone it names (dates.blood).
uint64_t vlad_zone(const uint8_t *name, size_t n, uint64_t when, uint64_t wall);

// Minutes ahead of UTC, or 9999 for a zone that is not known.
static long ahead(NSString *zone, uint64_t when, BOOL wall) {
    NSData *name = [zone dataUsingEncoding:NSUTF8StringEncoding];
    uint64_t got = vlad_zone(name.bytes, name.length, when, wall);
    return got ? (long)got - 1440 : 9999;
}

static void zones(void) {
    // Noon UTC of 15 January and of 15 July 2026.
    uint64_t january = 1768478400000ull, july = 1784116800000ull;
    check(ahead(@"America/Santiago", january, NO) == -180 && ahead(@"America/Santiago", july, NO) == -240, "Santiago has its summer in January");
    check(ahead(@"Europe/London", january, NO) == 0 && ahead(@"Europe/London", july, NO) == 60, "London has its summer in July");
    check(ahead(@"Asia/Tokyo", january, NO) == 540 && ahead(@"Asia/Kolkata", january, NO) == 330 && ahead(@"UTC", january, NO) == 0, "zones without summer time");
    // On 29 March 2026 London goes from 01:00 to 02:00: what its clock reads is told apart from the moment.
    uint64_t before = 1774744200000ull, after = 1774753200000ull;
    check(ahead(@"Europe/London", before, YES) == 0 && ahead(@"Europe/London", after, YES) == 60, "a time on the day the clocks change");
    check(ahead(@"", january, NO) == NSTimeZone.localTimeZone.secondsFromGMT / 60 || ahead(@"", january, NO) != 9999, "no name is where the Mac is");
    check(ahead(@"Nowhere/City", january, NO) == 9999, "a zone that does not exist says nothing");
    NSString *source = [NSString stringWithContentsOfFile:@"dates.blood" encoding:NSUTF8StringEncoding error:nil];
    NSRegularExpression *named = [NSRegularExpression regularExpressionWithPattern:@"city\\(\"([^\"]+)\"" options:0 error:nil];
    NSUInteger cities = 0, unknown = 0;
    for (NSTextCheckingResult *m in [named matchesInString:source ?: @"" options:0 range:NSMakeRange(0, source.length)]) {
        cities++;
        if (ahead([source substringWithRange:[m rangeAtIndex:1]], january, NO) == 9999) unknown++;
    }
    printf("     %lu cities, %lu of a zone unknown here\n", (unsigned long)cities, (unsigned long)unknown);
    check(cities > 80 && !unknown, "every city has its zone");
}

// The pixels of an icon of "side", or nil. With VLAD_SHOTS they are saved there.
static NSData *picture(NSString *name, size_t side) {
    NSData *path = [name dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *pixels = [NSMutableData dataWithLength:side * side * 4];
    double start = now_ms();
    while (!vlad_mac_icon(path.bytes, path.length, side, pixels.mutableBytes, pixels.length)) {
        if (now_ms() - start > 5000) return nil;
        pump(0.01);
    }
    const char *shots = getenv("VLAD_SHOTS");
    if (shots) {
        uint8_t *each = pixels.mutableBytes;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:&each pixelsWide:side pixelsHigh:side
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bitmapFormat:NSBitmapFormatAlphaNonpremultiplied bytesPerRow:side * 4 bitsPerPixel:32];
        NSString *file = [NSString stringWithFormat:@"%s/icon-%zu-%@.png", shots, side, name];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES];
    }
    return pixels;
}

// Emoji, signs and samples of colour, at the two scales of a screen.
static void glyphs(void) {
    int bad = 0;
    for (NSString *name in @[@"emoji:🔥", @"emoji:❤️", @"emoji:👨‍👩‍👧‍👦", @"emoji:🇨🇱", @"emoji:🧑‍💻", @"emoji:👋🏽", @"emoji:☝🏿", @"emoji:🧑🏻‍🤝‍🧑🏻", @"emoji:👩🏾‍❤️‍👨🏾", @"emoji:→", @"emoji:⌘", @"emoji:…", @"emoji:√", @"emoji:—", @"emoji:·", @"tint:FF5733", @"tint:000000", @"tint:FFFFFF", @"tint:FF573380"]) {
        for (size_t side = 32; side <= 64; side += 32) {
            NSData *data = picture(name, side);
            const uint8_t *p = data.bytes;
            int inked = 0, edge = 0;
            for (size_t i = 0; data && i < side * side; i++) {
                size_t x = i % side, y = i / side;
                if (p[i * 4 + 3] < 48) continue;
                inked++;
                edge += x == 0 || y == 0 || x == side - 1 || y == side - 1;
            }
            // Something is there, and none of it reaches the edge: nothing is cut.
            if (inked < 4 || edge) { bad++; printf("     %s at %zu: %d inked, %d on the edge\n", name.UTF8String, side, inked, edge); }
        }
    }
    check(!bad, "emoji, signs and samples are whole at 1x and 2x");
    // In a cell of the grid, which is a plate already, a sign has none of its
    // own and nothing is cut at its larger size.
    int plated = 0;
    for (NSString *what in @[@"→", @"©", @"…", @"🔥", @"🇨🇱"]) {
        for (size_t side = 40; side <= 80; side += 40) {
            NSData *data = picture([@"cell:" stringByAppendingString:what], side);
            const uint8_t *p = data.bytes;
            int inked = 0, edge = 0;
            for (size_t i = 0; data && i < side * side; i++) {
                size_t x = i % side, y = i / side;
                if (p[i * 4 + 3] < 8) continue;
                inked++;
                edge += x == 0 || y == 0 || x == side - 1 || y == side - 1;
            }
            // A plate would ink the point a sixth of the way in from a corner.
            size_t near = side / 6;
            BOOL bare = data && p[(near * side + near) * 4 + 3] < 8;
            if (inked < 4 || edge || (!bare && what.length < 2)) { plated++; printf("     %s in a cell at %zu: %d inked, %d on the edge, bare %d\n", what.UTF8String, side, inked, edge, bare); }
        }
    }
    check(!plated, "in a cell of the grid a sign has no plate and nothing is cut");
    // A tone of skin is drawn in its own colours, as one picture: were the
    // sequence not known, the modifier would come out beside a yellow one.
    int same = 0;
    for (NSArray<NSString *> *two in @[@[@"emoji:👋", @"emoji:👋🏿"], @[@"emoji:☝️", @"emoji:☝🏿"], @[@"emoji:🧑‍🤝‍🧑", @"emoji:🧑🏿‍🤝‍🧑🏿"]]) {
        NSData *yellow = picture(two[0], 64), *dark = picture(two[1], 64);
        int apart = 0;
        for (size_t i = 0; yellow && dark && i < 64 * 64 * 4; i += 4) apart += abs(((const uint8_t *)yellow.bytes)[i] - ((const uint8_t *)dark.bytes)[i]) > 24;
        if (apart < 200) { same++; printf("     %s: %d pixels apart\n", two[1].UTF8String, apart); }
    }
    check(!same, "an emoji in a tone is drawn in it");
    NSData *data = picture(@"tint:FF5733", 64);
    const uint8_t *middle = (const uint8_t *)data.bytes + (32 * 64 + 32) * 4;
    check(data && abs(middle[0] - 255) < 3 && abs(middle[1] - 87) < 3 && abs(middle[2] - 51) < 3 && middle[3] == 255, "a sample is of the colour asked");
    data = picture(@"tint:000000", 64);
    const uint8_t *ring = (const uint8_t *)data.bytes + (32 * 64 + 6) * 4;
    check(data && ring[0] > 100 && ring[3] > 100, "a black one has a light ring");
}

// What the launcher pastes, of paste.m. No key is pressed and nothing is asked:
// a block says what is seen and another takes the place of the keys.
static void pasting(void) {
    VladPasteWorld fine = {.reaches = YES, .target = 100, .front = 100, .me = 7};
    VladPasteWorld w = fine;
    check(vlad_paste_step(w, NO) == VLAD_PASTE_POST && vlad_paste_step(w, YES) == VLAD_PASTE_POST,
        "it pastes in the app that has the keyboard");
    w.reaches = NO;
    check(vlad_paste_step(w, NO) == VLAD_PASTE_ASK, "without the permission it asks for it");
    w = fine; w.secure = YES;
    check(vlad_paste_step(w, NO) == VLAD_PASTE_TELL, "and presses nothing with secure input on");
    w = fine; w.front = 101;
    BOOL other = vlad_paste_step(w, NO) == VLAD_PASTE_TELL;
    w = fine; w.target = w.front = w.me;
    BOOL own = vlad_paste_step(w, NO) == VLAD_PASTE_TELL;
    w = fine; w.target = w.front = 0;
    check(other && own && vlad_paste_step(w, NO) == VLAD_PASTE_TELL, "nor in another app, in Vlad or in none");
    w = fine; w.keyed = YES;
    BOOL keyed = vlad_paste_step(w, NO) == VLAD_PASTE_WAIT && vlad_paste_step(w, YES) == VLAD_PASTE_TELL;
    w = fine; w.held = YES;
    check(keyed && vlad_paste_step(w, NO) == VLAD_PASTE_WAIT && vlad_paste_step(w, YES) == VLAD_PASTE_TELL,
        "it waits for the keyboard and for the keys held, not for ever");

    // The whole of it, with a made-up app that takes a few looks to be ready.
    NSMutableArray<NSString *> *done = [NSMutableArray array];
    __block int looks = 0;
    __block VladPasteWorld now = fine;
    vlad_paste_pretend(^VladPasteWorld {
        VladPasteWorld seen = now;
        seen.keyed = ++looks < 4;
        return seen;
    }, ^(NSString *what) { [done addObject:what]; });
    uint64_t news[3];
    while (vlad_heard(news, 3)) {}
    vlad_paste();
    BOOL at_once = done.count == 0;
    pump(0.4);
    check(at_once && done.count == 1 && [done.firstObject hasPrefix:@"v "] && !vlad_heard(news, 3),
        "⌘V is pressed once, and only when the app is ready");

    [done removeAllObjects];
    now.reaches = NO;
    vlad_paste();
    pump(0.1);
    check([done isEqualToArray:@[@"ask"]] && vlad_heard(news, 3) && news[0] == VLAD_DEED
        && news[1] == VLAD_DEED_NO_REACH * 1000, "without the permission it says so and asks, with no key");

    [done removeAllObjects];
    now = fine;
    now.held = YES;
    vlad_paste();
    pump(0.5);
    BOOL still = !vlad_heard(news, 3) && !done.count;
    pump(0.8);
    check(still && !done.count && vlad_heard(news, 3) && news[1] == VLAD_DEED_PASTE_BY_HAND * 1000,
        "a key held for a second leaves it to be pasted by hand");
    vlad_paste_pretend(nil, nil);

    // The app the foot and ⌘K say it pastes into.
    uint8_t name[8];
    check(vlad_app_name(@"Safari", 100, name, sizeof name) == 6 && !memcmp(name, "Safari", 6),
        "the app in front is told by its name");
    check(vlad_app_name(@"Cañón", 100, name, 3) == 2 && !memcmp(name, "Ca", 2),
        "a long name is cut, never half a letter");
    check(!vlad_app_name(@"Vlad", getpid(), name, sizeof name) && !vlad_app_name(nil, 100, name, sizeof name)
        && !vlad_app_name(@"", 100, name, sizeof name), "and Vlad, or none, is no app to paste in");

    // The key of "v", in layouts that every Mac has.
    struct { const char *ident; int key; } layouts[] = {
        {"com.apple.keylayout.US", 9}, {"com.apple.keylayout.Dvorak", 47}, {"com.apple.keylayout.DVORAK-QWERTYCMD", 9},
    };
    for (size_t i = 0; i < sizeof layouts / sizeof *layouts; i++) {
        NSArray *found = CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)@{
            (__bridge NSString *)kTISPropertyInputSourceID: @(layouts[i].ident)}, true));
        check(found.count && vlad_key_of_v((__bridge void *)found.firstObject) == layouts[i].key, layouts[i].ident);
    }
    check(vlad_key_of_v(NULL) < 128, "and in the one in use");
}

// One file of the panel beside the list, waited for: what was answered at last.
static uint64_t shown(NSString *path, uint64_t info[8], NSMutableData *out) {
    NSData *name = [path dataUsingEncoding:NSUTF8StringEncoding];
    double start = now_ms();
    uint64_t got = 2;
    while (got == 2 && now_ms() - start < 15000) {
        got = vlad_beside(name.bytes, name.length, 200, 100, info, 8, out.mutableBytes, out.length);
        if (got == 2) pump(0.01);
    }
    return got;
}

// What the panel says of a file (native/beside.m), about files made here.
static void beside(NSString *work) {
    NSString *note = [work stringByAppendingPathComponent:@"nota.txt"];
    [@"hola\n" writeToFile:note atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSString *picture = [work stringByAppendingPathComponent:@"franja.png"];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:400 pixelsHigh:100
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    memset(rep.bitmapData, 200, rep.bytesPerRow * 100);
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:picture atomically:YES];
    NSMutableData *out = [NSMutableData dataWithLength:200 * 100 * 4];
    uint64_t info[8] = {0};
    check(shown(picture, info, out) == 1 && info[0] == 200 && info[1] == 50 && info[2] == 1 && info[3] > 0 && info[4] > 0 && !info[7],
        "an image shows its thumbnail, within its room, with its size and date");
    check(shown(note, info, out) == 1 && info[0] > 0 && info[0] <= 200 && info[1] <= 100 && info[3] == 5 && !info[7],
        "a document shows a picture and its bytes");
    check(shown(work, info, out) == 1 && info[0] == 100 && info[1] == 100 && !info[2] && info[7] == 1 && !info[3],
        "a folder shows its icon and no size");
    check(shown([work stringByAppendingPathComponent:@"no-esta"], info, out) == 0, "a file that is gone shows nothing");
    NSData *name = [note dataUsingEncoding:NSUTF8StringEncoding];
    check(!vlad_beside(name.bytes, name.length, 200, 100, info, 8, out.mutableBytes, 10)
        && !vlad_beside(name.bytes, name.length, 4000, 100, info, 8, out.mutableBytes, out.length), "no room, nothing is asked");
    check(vlad_beside(name.bytes, name.length, 200, 100, info, 8, out.mutableBytes, out.length) == 2
        && vlad_beside_forget() == 1, "one asked and left behind is let go of");
    pump(0.3);
    NSString *home = NSHomeDirectory();
    check(vlad_beside_reads([home stringByAppendingPathComponent:@"Documents/a.pdf"], 0)
        && vlad_beside_reads([home stringByAppendingPathComponent:@"Library/Mobile Documents/com~apple~CloudDocs/a.pdf"], 0)
        && !vlad_beside_reads([home stringByAppendingPathComponent:@"Library/Mail/a.emlx"], 0)
        && !vlad_beside_reads(@"/Volumes/Disco/a.pdf", 0)
        && !vlad_beside_reads([home stringByAppendingPathComponent:@"Documents/a.pdf"], SF_DATALESS),
        "of other apps, other disks and the cloud only the icon");
}

// A square of one grey, and a moving picture of two of them.
static CGImageRef square(CGFloat grey) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef to = CGBitmapContextCreate(NULL, 64, 64, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextSetRGBFillColor(to, grey, grey, grey, 1);
    CGContextFillRect(to, CGRectMake(0, 0, 64, 64));
    CGImageRef made = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return made;
}

static void moving(NSString *path, size_t frames) {
    CGImageDestinationRef to = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], CFSTR("com.compuserve.gif"), frames, NULL);
    NSDictionary *lasts = @{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFDelayTime: @0.05}};
    for (size_t i = 0; i < frames; i++) {
        CGImageRef one = square(i % 2 ? 1 : 0);
        CGImageDestinationAddImage(to, one, (__bridge CFDictionaryRef)lasts);
        CGImageRelease(one);
    }
    CGImageDestinationFinalize(to);
    CFRelease(to);
}

// Half a second of video, silent.
static BOOL filmed(NSString *path) {
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:path] fileType:AVFileTypeQuickTimeMovie error:nil];
    AVAssetWriterInput *in = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
        outputSettings:@{AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @64, AVVideoHeightKey: @64}];
    AVAssetWriterInputPixelBufferAdaptor *by = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:in sourcePixelBufferAttributes:nil];
    [writer addInput:in];
    if (![writer startWriting]) return NO;
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int i = 0; i < 15; i++) {
        double until = now_ms() + 3000;
        while (!in.readyForMoreMediaData && now_ms() < until) pump(0.005);
        CVPixelBufferRef frame = NULL;
        CVPixelBufferCreate(NULL, 64, 64, kCVPixelFormatType_32BGRA, NULL, &frame);
        CVPixelBufferLockBaseAddress(frame, 0);
        memset(CVPixelBufferGetBaseAddress(frame), i * 16, CVPixelBufferGetDataSize(frame));
        CVPixelBufferUnlockBaseAddress(frame, 0);
        [by appendPixelBuffer:frame withPresentationTime:CMTimeMake(i, 30)];
        CVPixelBufferRelease(frame);
    }
    [in markAsFinished];
    __block BOOL over = NO;
    [writer finishWritingWithCompletionHandler:^{ over = YES; }];
    double until = now_ms() + 5000;
    while (!over && now_ms() < until) pump(0.01);
    return writer.status == AVAssetWriterStatusCompleted;
}

static BOOL moves(NSView *root, NSString *path, double seconds) {
    const float at[4] = {20, 30, 64, 64};
    double until = now_ms() + seconds * 1000;
    while (now_ms() < until) {
        vlad_film_in(root, path, at, YES);
        if (vlad_film_state() == 2) return YES;
        pump(0.02);
    }
    return NO;
}

// What moves over the picture of the panel (native/film.m), in a window that is
// never on screen, with files made here.
static void films(NSString *work) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 200) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSView *root = window.contentView;
    root.wantsLayer = YES;
    NSUInteger had = root.subviews.count;
    NSString *gif = [work stringByAppendingPathComponent:@"baile.gif"], *still = [work stringByAppendingPathComponent:@"quieta.gif"];
    NSString *video = [work stringByAppendingPathComponent:@"corto.mov"];
    moving(gif, 4);
    moving(still, 1);
    const float at[4] = {20, 30, 64, 64};
    vlad_film_in(root, gif, at, NO);
    check(vlad_film_state() == 0, "nothing is opened before it can be seen");
    check(moves(root, gif, 5), "a GIF moves");
    NSView *film = root.subviews.lastObject;
    check(NSEqualRects(film.frame, NSMakeRect(20, 106, 64, 64)) && ![film hitTest:NSMakePoint(50, 130)], "where its picture is, and presses go through it");
    NSMutableSet *seen = [NSMutableSet set];
    double until = now_ms() + 1000;
    while (now_ms() < until && seen.count < 3) {
        id now = film.layer.sublayers.firstObject.contents;
        if (now) [seen addObject:[NSValue valueWithNonretainedObject:now]];
        pump(0.01);
    }
    check(seen.count > 1, "one frame after another");
    vlad_film_in(root, gif, at, NO);
    pump(0.15);
    id was = film.layer.sublayers.firstObject.contents;
    pump(0.3);
    check(film.hidden && vlad_film_state() == 1 && film.layer.sublayers.firstObject.contents == was, "out of sight it waits");
    check(moves(root, gif, 1) && root.subviews.lastObject == film, "and goes on, the same one");
    check(!moves(root, still, 0.6), "one of a single frame does not");
    check(filmed(video), "a video is made");
    check(moves(root, video, 8), "a video moves");
    AVPlayer *player = [root.subviews.lastObject valueForKey:@"player"];
    BOOL back = NO;
    double last = 0;
    until = now_ms() + 4000;
    while (now_ms() < until && !back) {
        double now = CMTimeGetSeconds(player.currentTime);
        back = now < last - 0.1;
        last = now;
        pump(0.02);
    }
    check(player.muted && back, "without a sound, round and round");
    vlad_film_in(root, @"", at, NO);
    check(root.subviews.count == had && vlad_film_state() == 0 && player.rate == 0, "let go of, nothing is left");
    [window close];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc > 1) return gone();
        NSString *work = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        [NSFileManager.defaultManager createDirectoryAtPath:work withIntermediateDirectories:YES attributes:nil error:nil];
        double before = resident_mb();
        pure(work);
        searching();
        launcher();
        deeds();
        pasting();
        tongues();
        dates();
        zones();
        glyphs();
        beside(work);
        films(work);
        check(!apart(@(argv[0]), work), "an app taken away is not offered");
        printf("     memory: %.1f MB before, %.1f MB after searching\n", before, resident_mb());
        pump(1.0);
        double cpu = cpu_ms();
        pump(3.0);
        double spent = cpu_ms() - cpu;
        printf("     idle: %.1f ms of CPU in 3 s\n", spent);
        check(spent < 15, "at rest nothing runs");
        check(!vlad_mac_looking(), "Quick Look is not up");
        [NSFileManager.defaultManager removeItemAtPath:work error:nil];
    }
    printf("%s\n", failed ? "search: FAILED" : "search: ok");
    return failed ? 1 : 0;
}
