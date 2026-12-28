// Checks the native side of the windows and the menus (native/reach.m) without
// touching anything of this Mac: the menus are made up here, and a block takes
// the place of the system, so no window is read, no menu pressed and no
// permission asked for.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>
#include <stdint.h>

#import "vlad.h"

typedef NSDictionary *(^VladReachRead)(id node);
typedef NSString *(^VladReachWorld)(uint64_t what, uint64_t at);
NSString *vlad_reach_clean(NSString *text);
NSUInteger vlad_reach_rank(NSArray<NSDictionary *> *shown, NSMutableIndexSet *taken, pid_t pid, CGRect frame);
NSArray<NSDictionary *> *vlad_reach_items(id bar, VladReachRead read, BOOL (^late)(void));
id vlad_reach_match(id bar, VladReachRead read, NSDictionary *item);
void vlad_reach_pretend(VladReachWorld with, BOOL trusted);
uint64_t vlad_reach_ask(uint64_t what);
uint64_t vlad_reach_take(uint8_t *out, size_t cap);
uint64_t vlad_reach_go(uint64_t number, uint64_t at);
uint64_t vlad_heard(uint64_t *out, size_t cap);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// A made up menu: a node is its own reading.
static NSDictionary *item(NSString *title, BOOL on) { return @{@"title": title, @"enabled": @(on)}; }
static NSDictionary *menu(NSString *title, NSArray *under) { return @{@"title": title, @"enabled": @YES, @"children": under}; }
static const VladReachRead read_made = ^NSDictionary *(id node) { return node; };
static BOOL (^const never)(void) = ^BOOL { return NO; };

static NSString *ways(NSArray<NSDictionary *> *items) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *one in items) [out addObject:[[one[@"path"] arrayByAddingObject:one[@"title"]] componentsJoinedByString:@">"]];
    return [out componentsJoinedByString:@"|"];
}

static void words(void) {
    check([vlad_reach_clean(@"a\tb\nc\u2028d\u202Ee") isEqualToString:@"a b c d e"], "a title is one line, with nothing that turns it");
    check([vlad_reach_clean(@"👨‍👩‍👧 año") isEqualToString:@"👨‍👩‍👧 año"], "and joined emoji and accents stay");
    NSString *long_one = [@"" stringByPaddingToLength:500 withString:@"x" startingAtIndex:0];
    check(vlad_reach_clean(long_one).length == 200, "it is cut short");
    NSString *split = [[@"" stringByPaddingToLength:199 withString:@"x" startingAtIndex:0] stringByAppendingString:@"😀z"];
    check(vlad_reach_clean(split).length == 199, "and never through a character");
    check(!vlad_reach_clean(nil).length, "nothing is empty");
}

static void places(void) {
    NSDictionary *(^at)(pid_t, CGRect) = ^(pid_t pid, CGRect r) {
        return (NSDictionary *)@{(id)kCGWindowOwnerPID: @(pid), (id)kCGWindowBounds: CFBridgingRelease(CGRectCreateDictionaryRepresentation(r))};
    };
    CGRect one = CGRectMake(0, 0, 800, 600), two = CGRectMake(20, 40, 300, 200);
    NSArray *shown = @[at(1, two), at(2, one), at(1, one), at(1, one)];
    NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
    check(vlad_reach_rank(shown, taken, 1, one) == 2 && vlad_reach_rank(shown, taken, 1, one) == 3,
        "a window is found by its app and its place, each once");
    check(vlad_reach_rank(shown, taken, 2, two) == NSNotFound && vlad_reach_rank(shown, taken, 1, two) == 0, "and not that of another");
}

static void menus(void) {
    NSArray *file = @[item(@"New", YES), item(@"", NO), item(@"Close", NO),
        menu(@"Export", @[item(@"PDF…", YES)]), menu(@"Empty", @[]), item(@"Twin", NO), item(@"Twin", YES),
        @{@"title": @"Off", @"enabled": @NO, @"children": @[item(@"Hidden", YES)]},
        @{@"title": @"Save", @"enabled": @YES, @"mods": @1, @"char": @"S", @"glyph": @0}];
    id bar = menu(@"", @[menu(@"Apple", @[item(@"About This Mac", YES)]), menu(@"File", file), item(@"", YES)]);
    NSArray<NSDictionary *> *got = vlad_reach_items(bar, read_made, never);
    check([ways(got) isEqualToString:@"File>New|File>Export>PDF…|File>Twin|File>Save"],
        "not the Apple menu, separators, disabled ones nor submenus, which are walked into");
    check([got.lastObject[@"mods"] intValue] == 1 && [got.lastObject[@"char"] isEqualToString:@"S"], "with their keys");
    check([got[2][@"ordinal"] intValue] == 1 && [got[2][@"count"] intValue] == 2, "two alike are told apart");
    check(vlad_reach_items(bar, read_made, ^BOOL { return YES; }).count == 0, "out of time, it stops");

    NSMutableArray *many = [NSMutableArray array];
    for (int i = 0; i < 2500; i++) [many addObject:item([NSString stringWithFormat:@"n%d", i], YES)];
    check(vlad_reach_items(menu(@"", @[item(@"A", YES), menu(@"Many", many)]), read_made, never).count == 2000, "it takes 2000 at most");
    id deep = item(@"leaf", YES);
    for (int i = 0; i < 9; i++) deep = menu(@"m", @[deep]);
    check(vlad_reach_items(menu(@"", @[item(@"A", YES), deep]), read_made, never).count == 0, "and is not led down without end");

    check(vlad_reach_match(bar, read_made, got[1]) == file[3][@"children"][0] && vlad_reach_match(bar, read_made, got[2]) == file[6],
        "an item is found again by its menus and name");
    // The menu changed: one more before it, so it is not where it was.
    NSMutableArray *moved = [file mutableCopy];
    [moved insertObject:item(@"Newer", YES) atIndex:0];
    id changed = menu(@"", @[menu(@"Apple", @[]), menu(@"File", moved)]);
    check(vlad_reach_match(changed, read_made, got[0]) == file[0], "also if it moved");
    moved = [file mutableCopy];
    moved[0] = item(@"Other", YES);
    check(!vlad_reach_match(menu(@"", @[item(@"A", YES), menu(@"File", moved)]), read_made, got[0]), "never by its place alone");
    moved[0] = item(@"New", NO);
    check(!vlad_reach_match(menu(@"", @[item(@"A", YES), menu(@"File", moved)]), read_made, got[0]), "and not if it is off by then");
    moved[0] = item(@"New", YES);
    [moved addObject:item(@"New", YES)];
    check(!vlad_reach_match(menu(@"", @[item(@"A", YES), menu(@"File", moved)]), read_made, got[0]), "nor if there is one more of its name");
}

// The next news of one kind, or 0 if none comes.
static uint64_t news(uint64_t kind) {
    for (int i = 0; i < 100; i++) {
        uint64_t got[3];
        while (vlad_heard(got, 3)) if (got[0] == kind) return got[1] ? got[1] : 1;
        pump(0.01);
    }
    return 0;
}

static NSString *taken(void) {
    uint64_t n = vlad_reach_take(NULL, 0);
    NSMutableData *data = [NSMutableData dataWithLength:n];
    vlad_reach_take(data.mutableBytes, n);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static void asking(void) {
    NSMutableArray<NSString *> *asked = [NSMutableArray array];
    VladReachWorld world = ^NSString *(uint64_t what, uint64_t at) {
        @synchronized (asked) { [asked addObject:[NSString stringWithFormat:@"%llu %llu", what, at]]; }
        return @"1\t\t\n0\t0\t0\tUno\tUno\t\n";
    };
    vlad_reach_pretend(world, NO);
    check(vlad_reach_ask(1) == 0 && news(VLAD_DEED) == VLAD_DEED_NO_REACH * 1000 && [asked isEqualToArray:@[@"0 0"]],
        "without Accessibility it asks for it, says so and reads nothing");
    check(!vlad_reach_take(NULL, 0), "with nothing to take");

    vlad_reach_pretend(world, YES);
    uint64_t first = vlad_reach_ask(1), second = vlad_reach_ask(2);
    check(first && second > first && news(VLAD_REACH) == second, "only the latest question is answered");
    NSString *text = taken();
    check([text hasPrefix:[NSString stringWithFormat:@"%llu\t1\t", second]] && [text hasSuffix:@"0\t0\t0\tUno\tUno\t\n"],
        "with its number on its first line");
    [asked removeAllObjects];
    check(!vlad_reach_go(first, 0) && !vlad_reach_go(second, 7) && !asked.count, "nothing of an earlier one is gone to");
    check(vlad_reach_go(second, 0) && [asked isEqualToArray:@[@"3 0"]], "and its row is");
    vlad_reach_ask(0);
    check(!vlad_reach_take(NULL, 0) && !vlad_reach_go(second, 0), "forgotten, there is nothing left");
    vlad_reach_pretend(nil, NO);
}

int main(void) {
    @autoreleasepool {
        words();
        places();
        menus();
        asking();
        printf(failed ? "%d FAILED\n" : "all ok\n", failed);
    }
    return failed != 0;
}
