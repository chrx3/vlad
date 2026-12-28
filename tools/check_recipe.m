// Checks the native side of the shortcuts of the Shortcuts app (native/recipe.m)
// without listing, running or opening any of this Mac: a block puts scripts made
// here in the place of the system's tool.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#include <stdint.h>

#import "vlad.h"

NSString *vlad_recipes_parse(NSString *text, NSMutableDictionary<NSString *, NSString *> *raw);
void vlad_recipes_pretend(NSString *(^with)(NSArray<NSString *> *), double wait);
uint64_t vlad_recipes_ask(void);
uint64_t vlad_recipes_take(uint8_t *out, size_t cap);
uint64_t vlad_recipes_run(const uint8_t *text, size_t n, uint64_t tag);
uint64_t vlad_recipes_open(const uint8_t *text, size_t n);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_mac_icon(const uint8_t *path, size_t n, uint64_t side, uint8_t *out, size_t cap);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static NSString *folder;
static NSString *const ONE = @"11111111-2222-3333-4444-555555555555";

static NSString *script(NSString *name, NSString *body) {
    NSString *path = [folder stringByAppendingPathComponent:name];
    [[@"#!/bin/sh\n" stringByAppendingString:body] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0700} ofItemAtPath:path error:nil];
    return path;
}

// Waits for news of that kind.
static BOOL heard(uint64_t kind, double seconds, uint64_t *a, uint64_t *b) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    do {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        uint64_t news[3];
        while (vlad_heard(news, 3)) {
            if (news[0] != kind) continue;
            if (a) *a = news[1];
            if (b) *b = news[2];
            return YES;
        }
    } while (until.timeIntervalSinceNow > 0);
    return NO;
}

static NSString *taken(void) {
    NSMutableData *data = [NSMutableData dataWithLength:vlad_recipes_take(NULL, 0)];
    vlad_recipes_take(data.mutableBytes, data.length);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static uint64_t run(NSString *which, uint64_t tag) {
    NSData *data = [which dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_recipes_run(data.bytes, data.length, tag);
}

static void parsing(void) {
    NSString *(^line)(NSString *) = ^(NSString *name) { return [NSString stringWithFormat:@"%@ (%@)\n", name, ONE]; };
    NSString *(^clean)(NSString *) = ^(NSString *name) {
        NSString *out = vlad_recipes_parse(line(name), [NSMutableDictionary dictionary]);
        return [out substringWithRange:NSMakeRange(39, out.length - 40)];
    };
    check([clean(@"Lights (kitchen)") isEqualToString:@"Lights (kitchen)"] && [clean(@"☕️ 👨‍👩‍👧 año") isEqualToString:@"☕️ 👨‍👩‍👧 año"],
        "brackets at the end of a name, emoji and accents stay");
    check([clean([NSString stringWithFormat:@"-x (%@)", ONE]) isEqualToString:[NSString stringWithFormat:@"-x (%@)", ONE]],
        "a name that looks like an identifier is a name");
    check([clean(@"a\tb\nc\u202Ed") isEqualToString:@"a b c d"], "tabs, line breaks and what turns text do not break the lines");
    check(clean([@"" stringByPaddingToLength:900 withString:@"x" startingAtIndex:0]).length == 200, "a long name is cut");
    NSMutableString *many = [NSMutableString string];
    for (int i = 0; i < 700; i++) [many appendFormat:@"n%d (%@)\n", i, NSUUID.UUID.UUIDString];
    NSString *out = vlad_recipes_parse(many, [NSMutableDictionary dictionary]);
    check([out componentsSeparatedByString:@"\n"].count == 502, "no more than 500");
    check([vlad_recipes_parse(@"", [NSMutableDictionary dictionary]) isEqualToString:@"1\n"]
        && [vlad_recipes_parse(@"Error: no\nx (not-an-id)\n", [NSMutableDictionary dictionary]) isEqualToString:@"1\n"],
        "what has no identifier is no row");
}

static void listing(void) {
    NSString *good = script(@"good", [NSString stringWithFormat:@"printf 'Uno (%@)\\n'\n", ONE]);
    NSString *bad = script(@"bad", [NSString stringWithFormat:@"printf 'Uno (%@)\\n'\nexit 1\n", ONE]);
    NSString *slow = script(@"slow", @"exec sleep 20\n");
    NSMutableArray<NSString *> *asked = [NSMutableArray array];
    __block NSString *tool = good;
    NSString *(^with)(NSArray<NSString *> *) = ^NSString *(NSArray<NSString *> *args) {
        [asked addObject:[args componentsJoinedByString:@" "]];
        return tool;
    };
    vlad_recipes_pretend(with, 0);
    check(!vlad_recipes_take(NULL, 0), "nothing before the first reading");
    check(vlad_recipes_ask() == 1 && !vlad_recipes_ask(), "one reading at a time");
    check(heard(VLAD_RECIPES, 5, NULL, NULL) && [taken() isEqualToString:[NSString stringWithFormat:@"1\n%@\tUno\n", ONE]]
        && [asked isEqualToArray:@[@"list --show-identifiers"]], "the list is read");
    check(!vlad_recipes_ask(), "and not again within a minute");
    for (NSString *one in @[bad, @"/nowhere/shortcuts"]) {
        tool = one;
        vlad_recipes_pretend(with, 0);
        check(vlad_recipes_ask() == 1 && heard(VLAD_RECIPES, 5, NULL, NULL) && [taken() isEqualToString:@"1\n"],
            "a tool that fails or is not there gives no rows");
    }
    tool = slow;
    vlad_recipes_pretend(with, 0.5);
    double from = NSProcessInfo.processInfo.systemUptime;
    check(vlad_recipes_ask() == 1 && NSProcessInfo.processInfo.systemUptime - from < 0.3, "asking does not wait");
    check(heard(VLAD_RECIPES, 3, NULL, NULL) && [taken() isEqualToString:@"1\n"], "a slow one is given up on");
}

static void running(void) {
    NSString *record = [folder stringByAppendingPathComponent:@"args"];
    __block NSString *tool = script(@"run", [NSString stringWithFormat:@"echo \"$@\" >> '%@'\necho out\nsleep 1\n", record]);
    NSMutableArray<NSString *> *asked = [NSMutableArray array];
    vlad_recipes_pretend(^NSString *(NSArray<NSString *> *args) {
        [asked addObject:[args componentsJoinedByString:@" "]];
        return tool;
    }, 0);
    check(!run(@"-h", 1) && !run(@"--help", 1) && !run(@"Uno", 1) && !run(@"", 1) && !asked.count, "only an identifier is run");
    uint64_t a = 0, b = 0;
    check(run(ONE, 7) == 1 && run(ONE, 7) == 2 && asked.count == 1, "a second time while it runs is ignored");
    check(heard(VLAD_DEED, 5, &a, &b) && a / 1000 == VLAD_DEED_RECIPE_DONE && a % 1000 >= 1 && b == 7, "it tells how long it took");
    check([[NSString stringWithContentsOfFile:record encoding:NSUTF8StringEncoding error:nil]
        isEqualToString:[NSString stringWithFormat:@"run %@\n", ONE]], "with its identifier and nothing else");
    tool = script(@"fail", @"exit 3\n");
    check(run(ONE, 8) == 1 && heard(VLAD_DEED, 5, &a, &b) && a == VLAD_DEED_RECIPE_FAILED * 1000 && b == 8, "and once over it runs again; a failure is told");
    tool = nil;
    check(run(ONE, 9) == 1 && heard(VLAD_DEED, 5, &a, &b) && a == VLAD_DEED_RECIPE_FAILED * 1000 && b == 9, "so is a tool that is not there");

    [asked removeAllObjects];
    NSData *what = [[NSString stringWithFormat:@"%@\t-a & b?=#+ ñ", ONE] dataUsingEncoding:NSUTF8StringEncoding];
    check(vlad_recipes_open(what.bytes, what.length) == 1
        && [asked isEqualToArray:@[@"open shortcuts://open-shortcut?name=-a%20%26%20b%3F%3D%23%2B%20%C3%B1"]],
        "the address to open one escapes its name");
}

static void symbol(void) {
    NSData *name = [@"symbol:square.stack.3d.up" dataUsingEncoding:NSUTF8StringEncoding];
    static uint8_t pixels[64 * 64 * 4];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!vlad_mac_icon(name.bytes, name.length, 64, pixels, sizeof pixels) && until.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    int solid = 0;
    for (int i = 0; i < 64 * 64; i++) solid += pixels[i * 4 + 3] > 200;
    check(solid >= 40 && solid <= 1600, "its symbol is drawn");
}

int main(void) {
    @autoreleasepool {
        folder = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
        uint64_t news[3];
        vlad_heard(news, 3);
        parsing();
        listing();
        running();
        symbol();
        [NSFileManager.defaultManager removeItemAtPath:folder error:nil];
    }
    return failed != 0;
}
