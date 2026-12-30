// Checks a picture longer than the screen (native/long.m): that what is joined from
// pieces of a page made here is the page, whoever scrolls it, with what stays still
// on it only once. Nothing is taken from the screen nor scrolled on it.
//
//   sh tools/check.sh
#import <AppKit/AppKit.h>

#import "vlad.h"

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

enum { W = 640, H = 500, HEAD = 40, FOOT = 30, LONG = 2600 };
static CGContextRef paper(size_t w, size_t h) {
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(c, 0, h);
    CGContextScaleCTM(c, 1, -1);
    return c;
}
static void fill(CGContextRef c, CGFloat grey, CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    CGContextSetRGBFillColor(c, grey, grey, grey, 1);
    CGContextFillRect(c, CGRectMake(x, y, w, h));
}
// A page of rows of words of any length, the same each time, with a gap of plain
// paper in the middle and rows that repeat themselves.
static void page(CGContextRef c, CGFloat from) {
    fill(c, 1, 0, from, W, LONG);
    srand(7);
    for (int i = 0; i < LONG / 20; i++) {
        int seed = rand();
        if (i > 60 && i < 66) continue;
        unsigned s = i > 90 && i < 100 ? 5 : (unsigned)seed;
        for (CGFloat x = 30; x < W - 60;) {
            CGFloat w = 12 + rand_r(&s) % 70;
            fill(c, 0.1 + (rand_r(&s) % 40) / 100.0, x, from + i * 20 + 5, MIN(w, W - 60 - x), 10);
            x += w + 8;
        }
    }
}
// What is seen of it with so much scrolled: a bar on top, one at the foot, that of
// the scroll at its side and a cursor that comes and goes.
static CGImageRef seen(CGFloat at, BOOL bars, BOOL extras) CF_RETURNS_RETAINED {
    CGContextRef c = paper(W, H);
    CGFloat top = bars ? HEAD : 0;
    page(c, top - at);
    if (bars) {
        fill(c, 0.8, 0, 0, W, HEAD);
        fill(c, 0.2, 20, 14, 120, 12);
        fill(c, 0.3, 0, H - FOOT, W, FOOT);
        fill(c, 0.9, 20, H - 20, 80, 10);
    }
    if (extras) {
        fill(c, 0.5, W - 8, top + at * 0.18, 6, 60);
        if ((int)at % 2) fill(c, 0, 300, 200, 2, 14);
    }
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}
static NSInteger add(VladJoin *to, CGFloat at, BOOL bars, BOOL extras) {
    CGImageRef one = seen(at, bars, extras);
    NSInteger fresh = [to add:one];
    CGImageRelease(one);
    return fresh;
}

static NSData *pixels(CGImageRef image) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    NSMutableData *all = [NSMutableData dataWithLength:w * h * 4];
    CGContextRef c = CGBitmapContextCreate(all.mutableBytes, w, h, 8, w * 4, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), image);
    CGContextRelease(c);
    return all;
}
// Whether what was joined is the page down to there, with its bars once.
static BOOL whole(CGImageRef got, CGFloat down, BOOL bars) {
    size_t tall = (size_t)(H + down);
    if (!got || CGImageGetWidth(got) != W || CGImageGetHeight(got) != tall) {
        printf("     %zu tall, not %zu\n", got ? CGImageGetHeight(got) : 0, tall);
        return NO;
    }
    CGContextRef c = paper(W, tall);
    page(c, bars ? HEAD : 0);
    if (bars) {
        fill(c, 0.8, 0, 0, W, HEAD);
        fill(c, 0.2, 20, 14, 120, 12);
        fill(c, 0.3, 0, tall - FOOT, W, FOOT);
        fill(c, 0.9, 20, tall - 20, 80, 10);
    }
    CGImageRef want = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    NSData *a = pixels(got), *b = pixels(want);
    CGImageRelease(want);
    const uint8_t *x = a.bytes, *y = b.bytes;
    for (size_t row = 0; row < tall; row++) if (memcmp(x + row * W * 4, y + row * W * 4, W * 4)) {
        printf("     row %zu is another\n", row);
        return NO;
    }
    return YES;
}
static BOOL joined(NSArray<NSNumber *> *stops, BOOL bars) {
    VladJoin *join = [VladJoin new];
    CGFloat most = 0;
    for (NSNumber *at in stops) {
        if (add(join, at.doubleValue, bars, NO) < 0) printf("     %d does not follow\n", at.intValue);
        most = MAX(most, at.doubleValue);
    }
    CGImageRef got = [join image];
    BOOL ok = whole(got, most, bars);
    CGImageRelease(got);
    return ok;
}

static void joins(void) {
    check(joined(@[@0, @200, @400, @600, @777, @1100, @1400, @1600, @1800], NO), "the pieces of a page make the page, to the pixel");
    check(joined(@[@0, @180, @360, @540, @720, @900, @1080, @1260, @1440, @1620, @1800, @1980], YES), "a bar on top and one at the foot are there once, past plain paper and rows that repeat");
    check(joined(@[@0, @3, @10, @11, @140, @500], YES), "it does not matter by how much");
    check(joined(@[@0, @200, @200, @100, @40, @300, @500], YES), "nor going back up, which adds nothing");

    VladJoin *join = [VladJoin new];
    check(add(join, 0, YES, YES) == H && add(join, 0, YES, YES) == 0 && add(join, 1, YES, YES) == 1, "still, there is nothing new");
    check(add(join, 2000, YES, YES) == -1 && join.height == H + 1, "what does not follow is not joined");
    BOOL follows = YES;
    for (CGFloat at = 151; at < 1700; at += 150) follows = follows && add(join, at, YES, YES) == 150;
    check(follows, "and it goes on from the last one, though a bar moves and a cursor blinks");
    CGContextRef c = paper(W + 2, H);
    CGImageRef other = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    check([join add:other] == -1, "nor what is of another size");
    CGImageRelease(other);
    CFTimeInterval began = CACurrentMediaTime();
    CGContextRef big = CGBitmapContextCreate(NULL, 3000, 2000, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    VladJoin *large = [VladJoin new];
    for (int i = 0; i < 2; i++) {
        CGImageRef one = seen(i * 180, NO, NO);
        CGContextDrawImage(big, CGRectMake(0, 0, 3000, 2000), one);
        CGImageRelease(one);
        one = CGBitmapContextCreateImage(big);
        began = CACurrentMediaTime();
        [large add:one];
        CGImageRelease(one);
    }
    CGContextRelease(big);
    double took = CACurrentMediaTime() - began;
    if (took > 0.5 || large.height != 2720) printf("     %.2f s, %zu\n", took, large.height);
    check(took < 0.5 && large.height == 2720, "a sharp screen takes less than half a second");
}

static void pump(double most, BOOL (^done)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:most];
    while (!done() && end.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

// By itself, down to the end of a page.
static void goes(void) {
    __block _Atomic int at = 0;
    __block int times = 0, taken = 0;
    __block BOOL right = NO, over = NO;
    vlad_long_pretend(^CGImageRef { taken++; return seen(at, YES, YES); }, ^(CGFloat by) { at = (int)MAX(0, MIN(1500, at + by)); });
    void (^got)(CGImageRef, CGImageRef, CGFloat) = ^(CGImageRef all, CGImageRef first, CGFloat scale) {
        times++, over = YES;
        right = all && first && CGImageGetHeight(all) == H + 1500 && CGImageGetHeight(first) == H && scale == 1;
    };
    check(vlad_long(NSMakeRect(0, 0, W, H), got) && vlad_long_on(), "it starts");
    pump(20, ^BOOL { return over; });
    check(right && times == 1 && !vlad_long_on(), "it goes down to the end by itself, and gives all of it once");

    at = 0, over = NO, right = YES, times = 0;
    __block BOOL nothing = NO;
    vlad_long(NSMakeRect(0, 0, W, H), ^(CGImageRef all, CGImageRef first, CGFloat scale) { times++, over = YES, nothing = !all; });
    pump(0.1, ^BOOL { return NO; });
    vlad_long_end(NO);
    pump(0.3, ^BOOL { return NO; });
    int now = taken;
    pump(0.3, ^BOOL { return NO; });
    check(nothing && times == 1 && now == taken, "given up it gives nothing, and takes no more");

    at = 0, over = NO;
    __block size_t tall = 0;
    vlad_long(NSMakeRect(0, 0, W, H), ^(CGImageRef all, CGImageRef first, CGFloat scale) { over = YES, tall = CGImageGetHeight(all); });
    pump(5, ^BOOL { return at > 500; });
    vlad_long_end(YES);
    pump(5, ^BOOL { return over; });
    check(tall > H && tall < H + 1500, "ended before, it gives what there was");
    check(!vlad_long(NSMakeRect(0, 0, 20, 20), got) && !vlad_long_on(), "and what is that small does not scroll");
    vlad_long_pretend(nil, nil);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        joins();
        goes();
        printf("%s\n", failed ? "long: failed" : "long: all ok");
    }
    return failed != 0;
}
