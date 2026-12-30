// Checks a picture longer than the screen (native/long.m): that what is joined from
// pieces of a page made here is the page, however it is scrolled, with what stays still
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
static BOOL corners;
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
    // Those of a window are not of the page.
    for (int i = 0; corners && i < 40; i++) {
        CGFloat in = 40 - sqrt(1600 - i * i);
        CGContextClearRect(c, CGRectMake(0, H - 40 + i, in, 1));
        CGContextClearRect(c, CGRectMake(W - in, H - 40 + i, in, 1));
        CGContextClearRect(c, CGRectMake(0, 39 - i, in, 1));
        CGContextClearRect(c, CGRectMake(W - in, 39 - i, in, 1));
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
static CGFloat from;
static BOOL whole(CGImageRef got, CGFloat down, BOOL bars) {
    size_t tall = (size_t)(H + down);
    if (!got || CGImageGetWidth(got) != W || CGImageGetHeight(got) != tall) {
        printf("     %zu tall, not %zu\n", got ? CGImageGetHeight(got) : 0, tall);
        return NO;
    }
    CGContextRef c = paper(W, tall);
    page(c, (bars ? HEAD : 0) - from);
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
    from = LONG;
    for (NSNumber *at in stops) {
        if (add(join, at.doubleValue, bars, NO) < 0) printf("     %d does not follow\n", at.intValue);
        most = MAX(most, at.doubleValue), from = MIN(from, at.doubleValue);
    }
    CGImageRef got = [join image];
    BOOL ok = whole(got, most - from, bars);
    CGImageRelease(got);
    return ok;
}

static void joins(void) {
    check(joined(@[@0, @200, @400, @600, @777, @1100, @1400, @1600, @1800], NO), "the pieces of a page make the page, to the pixel");
    check(joined(@[@0, @180, @360, @540, @720, @900, @1080, @1260, @1440, @1620, @1800, @1980], YES), "a bar on top and one at the foot are there once, past plain paper and rows that repeat");
    check(joined(@[@0, @3, @10, @11, @140, @500], YES), "it does not matter by how much");
    check(joined(@[@0, @200, @200, @100, @40, @300, @500], YES), "nor going back up, which adds nothing");
    check(joined(@[@1000, @850, @700, @500, @300], YES) && joined(@[@900, @700, @500, @300, @100, @0], NO), "it grows upwards too");
    check(joined(@[@1000, @800, @600, @800, @1000, @1200, @1500, @1300, @1000, @700, @400, @300], YES), "and both ways, back and forth, with its bars once");

    VladJoin *join = [VladJoin new];
    corners = YES;
    for (int at = 600; at <= 1500; at += 150) add(join, at, NO, NO);
    for (int at = 1500; at >= 0; at -= 150) add(join, at, NO, NO);
    corners = NO;
    CGImageRef round = [join image];
    NSData *all = pixels(round);
    CGImageRelease(round);
    int holes = 0;
    for (size_t y = 40; y + 40 < join.tall; y++) holes += ((const uint8_t *)all.bytes)[y * W * 4 + 3] != 255 || ((const uint8_t *)all.bytes)[(y * W + W - 1) * 4 + 3] != 255;
    if (holes) printf("     %d rows with a hole\n", holes);
    check(join.tall == H + 1500 && !holes, "the round corners of the window are not left where the pieces meet");

    join = [VladJoin new];
    check(add(join, 0, YES, YES) == H && add(join, 0, YES, YES) == 0 && add(join, 1, YES, YES) == 1, "still, there is nothing new");
    check(add(join, 2000, YES, YES) == -1 && join.tall == H + 1, "what does not follow is not joined");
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
    if (took > 0.5 || large.tall != 2720) printf("     %.2f s, %zu\n", took, large.tall);
    check(took < 0.5 && large.tall == 2720, "a sharp screen takes less than half a second");
}

// The same page with videos that play in it, each time at another moment: noise that
// moves, or that goes up as a camera would. Their left edge tells the moment.
enum { FILM = 260, FILMS = 3 };
static const int films[FILMS] = {150, 760, 1500};
static int moment;
static CGFloat any(unsigned a, unsigned b, unsigned c) {
    unsigned n = a * 374761393u + b * 668265263u + c * 2246822519u;
    n = (n ^ (n >> 13)) * 1274126177u;
    n = (n ^ (n >> 15)) * 2654435761u;
    return ((n ^ (n >> 16)) % 1000) / 1000.0;
}
static CGImageRef playing(CGFloat at, BOOL climbs) CF_RETURNS_RETAINED {
    CGImageRef still = seen(at, YES, NO);
    CGContextRef c = paper(W, H);
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, 0, H);
    CGContextScaleCTM(c, 1, -1);
    CGContextDrawImage(c, CGRectMake(0, 0, W, H), still);
    CGContextRestoreGState(c);
    CGImageRelease(still);
    CGContextClipToRect(c, CGRectMake(0, HEAD, W, H - HEAD - FOOT));
    moment++;
    for (int f = 0; f < FILMS; f++) for (int y = 0; y < FILM; y += 10) for (int x = 0; x < 560; x += 20) {
        CGFloat grey = 0.2 + 0.6 * (climbs ? any(x, y / 10 + moment, 0) : any(x, y, moment * 8 + f));
        if (climbs) grey += 0.08 * any(x, y, moment);
        fill(c, x ? grey : (moment % 100) / 100.0, 40 + x, HEAD - at + films[f] + y, 20, 10);
    }
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return image;
}
static NSInteger add_playing(VladJoin *to, CGFloat at, BOOL climbs) {
    CGImageRef one = playing(at, climbs);
    NSInteger fresh = [to add:one];
    CGImageRelease(one);
    return fresh;
}
// All that is not a video is the page, and each video is of one moment, whole.
static void plays(void) {
    for (int way = 0; way < 3; way++) {
        VladJoin *join = [VladJoin new];
        int lost = 0;
        CGFloat low = LONG, high = 0;
        // Down, up, and first up and then down.
        for (int i = 0; i <= 36; i++) {
            CGFloat at = way == 0 ? i * 50 : way == 1 ? 1800 - i * 50 : i < 13 ? 600 - i * 50 : (i - 12) * 75;
            low = MIN(low, at), high = MAX(high, at);
            lost += add_playing(join, at, NO) < 0;
        }
        size_t tall = (size_t)(H + high - low);
        CGImageRef got = [join image];
        BOOL right = got && join.tall == tall;
        // Now and then one is not told, and the next one is.
        if (lost > 5 || !right) printf("     %d do not follow, %zu tall, not %zu\n", lost, join.tall, tall);
        int wrong = 0, torn = 0;
        if (right) {
            CGContextRef c = paper(W, tall);
            page(c, HEAD - low);
            CGImageRef want = CGBitmapContextCreateImage(c);
            CGContextRelease(c);
            NSData *a = pixels(got), *b = pixels(want);
            CGImageRelease(want);
            const uint8_t *x = a.bytes, *y = b.bytes;
            for (size_t row = HEAD; row < tall - FOOT; row++) {
                int film = -1;
                for (int f = 0; f < FILMS; f++) if (row + low >= HEAD + films[f] && row + low < HEAD + films[f] + FILM) film = f;
                if (film < 0) wrong += memcmp(x + row * W * 4, y + row * W * 4, W * 4) != 0;
                else if (row > HEAD && row + low > HEAD + films[film]) torn += x[(row * W + 50) * 4] != x[((row - 1) * W + 50) * 4];
            }
        }
        CGImageRelease(got);
        if (wrong || torn) printf("     %d rows are others, and a video is cut %d times\n", wrong, torn);
        check(right && lost <= 5 && !wrong && !torn, way == 0 ? "with videos playing in it, it is joined the same, and each video is whole" : way == 1 ? "upwards too" : "and both ways");
    }
    for (int climbs = 0; climbs < 2; climbs++) {
        VladJoin *join = [VladJoin new];
        int lost = 0;
        for (int i = 0; i < 20; i++) lost += add_playing(join, 700, climbs) < 0;
        if (lost || join.tall != H) printf("     %d do not follow, %zu tall\n", lost, join.tall);
        check(!lost && join.tall == H, climbs ? "nor one whose picture goes up by itself" : "one that plays while the page is still adds nothing, and is not going too fast");
    }
}

static void pump(double most, BOOL (^done)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:most];
    while (!done() && end.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

// One scrolls it, and it is over when one says so.
static void goes(void) {
    __block _Atomic int at = 0, taken = 0, slow = 0;
    __block int times = 0;
    __block BOOL over = NO;
    __block size_t tall = 0, seen_first = 0;
    vlad_long_pretend(^CGImageRef {
        int now = at;
        // They do not come in the order they were asked for.
        if (slow && taken++ % 3 == 0) usleep(60000);
        else if (!slow) taken++;
        return seen(now, YES, YES);
    });
    void (^got)(CGImageRef, CGImageRef, CGFloat) = ^(CGImageRef all, CGImageRef first, CGFloat scale) {
        times++, over = YES;
        tall = all ? CGImageGetHeight(all) : 0, seen_first = first ? CGImageGetHeight(first) : 0;
    };
    NSRect part = NSMakeRect(0, 0, W, H);
    check(vlad_long(part, got) && vlad_long_on(), "it starts");
    pump(3, ^BOOL { return over; });
    check(!over && at == 0 && vlad_long_on(), "with nobody scrolling it waits, and does not scroll by itself");
    for (int i = 0; i < 40; i++) { at += 25; pump(0.02, ^BOOL { return NO; }); }
    pump(1.5, ^BOOL { return over; });
    check(!over, "nor does it end as one stops");
    at += 137;
    vlad_long_end(YES);
    vlad_long_end(YES);
    pump(5, ^BOOL { return over; });
    if (tall != H + 1137) printf("     %zu tall\n", tall);
    check(times == 1 && tall == H + 1137 && seen_first == H && !vlad_long_on(), "ended, it has all down to what is seen at that moment, once");

    at = 0, over = NO, slow = 1;
    vlad_long(part, got);
    pump(0.2, ^BOOL { return NO; });
    for (int i = 0; i < 40; i++) { at += 25; pump(0.02, ^BOOL { return NO; }); }
    vlad_long_end(YES);
    pump(5, ^BOOL { return over; });
    if (tall != H + 1000) printf("     %zu tall\n", tall);
    check(tall == H + 1000, "whichever comes first, they are joined in their order");

    at = 0, over = NO, slow = 0;
    vlad_long(part, got);
    pump(0.5, ^BOOL { return NO; });
    at = 1200;
    pump(1.5, ^BOOL { return over; });
    BOOL waits = !over;
    at = 300;
    pump(0.7, ^BOOL { return NO; });
    for (int i = 0; i < 20; i++) { at += 50; pump(0.05, ^BOOL { return NO; }); }
    vlad_long_end(YES);
    pump(5, ^BOOL { return over; });
    if (tall != H + 1300) printf("     %zu tall\n", tall);
    check(waits && tall == H + 1300, "too fast to be joined it does not end, and back a little it goes on");

    at = 0, over = NO, times = 0;
    vlad_long(part, got);
    pump(0.1, ^BOOL { return NO; });
    vlad_long_end(NO);
    pump(0.3, ^BOOL { return NO; });
    int now = taken;
    pump(0.5, ^BOOL { return NO; });
    check(!tall && times == 1 && now == taken, "given up it gives nothing, and takes no more");
    check(!vlad_long(NSMakeRect(0, 0, 20, 20), got) && !vlad_long_on(), "and what is that small does not scroll");
    vlad_long_pretend(nil);
}

// A small part of a window: all of the window tells how far it went, and only what
// was in that part goes in. In the bar on top something turns, as in that of a browser.
static void small(void) {
    enum { OVER = 200, TALL = 100 };
    VladJoin *join = [VladJoin new];
    join.over = (CGFloat)OVER / H, join.under = (CGFloat)(H - OVER - TALL) / H;
    int lost = 0;
    // Up, down and up again.
    for (int i = 0; i <= 22; i++) {
        CGImageRef still = playing(i < 7 ? 1000 - i * 50 : i < 21 ? 700 + (i - 6) * 50 : 1400 - (i - 20) * 50, NO);
        CGContextRef c = CGBitmapContextCreate(NULL, W, H, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextDrawImage(c, CGRectMake(0, 0, W, H), still);
        fill(c, i % 2 ? 0 : 0.6, 300, H - 25, 60, 20);
        CGImageRelease(still);
        still = CGBitmapContextCreateImage(c);
        CGContextRelease(c);
        lost += [join add:still] < 0;
        CGImageRelease(still);
    }
    CGImageRef got = [join image];
    size_t tall = got ? CGImageGetHeight(got) : 0;
    int wrong = 0;
    if (tall == 700 + TALL) {
        CGContextRef c = paper(W, tall);
        page(c, HEAD - 700 - OVER);
        CGImageRef want = CGBitmapContextCreateImage(c);
        CGContextRelease(c);
        NSData *a = pixels(got), *b = pixels(want);
        CGImageRelease(want);
        for (size_t row = 0; row < tall; row++) {
            CGFloat y = row + 700 + OVER - HEAD;
            BOOL film = NO;
            for (int f = 0; f < FILMS; f++) film = film || (y >= films[f] && y < films[f] + FILM);
            wrong += !film && memcmp((const char *)a.bytes + row * W * 4, (const char *)b.bytes + row * W * 4, W * 4);
        }
    }
    CGImageRelease(got);
    if (lost > 5 || wrong || tall != 700 + TALL) printf("     %d do not follow, %zu tall, %d rows are others\n", lost, tall, wrong);
    check(lost <= 5 && !wrong && tall == 700 + TALL && join.seen == TALL, "of a small part of a window, only what was in it goes in, and all the window tells where it is");
}

// With Shift held the wheel of a mouse goes sideways, and here it must not.
static void straight(void) {
    CGEventRef turn = CGEventCreateScrollWheelEvent2(NULL, kCGScrollEventUnitLine, 2, -3, 0, 0);
    CGEventSetFlags(turn, kCGEventFlagMaskShift | kCGEventFlagMaskCommand);
    CGEventRef fresh = CGEventCreateCopy(turn);
    vlad_wheel_straight(fresh);
    NSEvent *first = [NSEvent eventWithCGEvent:fresh];
    check(first.scrollingDeltaY == -3 && !first.scrollingDeltaX, "taken off before anyone reads it, it scrolls");
    CFRelease(fresh);
    NSEvent *was = [NSEvent eventWithCGEvent:turn];
    check(!was.scrollingDeltaY && was.scrollingDeltaX == -3 && vlad_wheel_turned(was) == -3, "macOS turns the wheel sideways with Shift, and it is read as it was turned");
    vlad_wheel_straight(turn);
    NSEvent *now = [NSEvent eventWithCGEvent:turn];
    check(now.scrollingDeltaY == -3 && !now.scrollingDeltaX && now.modifierFlags & NSEventModifierFlagCommand, "and so it does once it was turned, and what else is held stays");
    CFRelease(turn);
    CGEventRef pad = CGEventCreateScrollWheelEvent2(NULL, kCGScrollEventUnitPixel, 2, 0, -3, 0);
    CGEventSetFlags(pad, kCGEventFlagMaskShift);
    vlad_wheel_straight(pad);
    NSEvent *swipe = [NSEvent eventWithCGEvent:pad];
    check(swipe.scrollingDeltaX == -3 && !swipe.scrollingDeltaY && !vlad_wheel_turned(swipe) && CGEventGetFlags(pad) & kCGEventFlagMaskShift, "a trackpad goes where the fingers do");
    CFRelease(pad);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        joins();
        plays();
        small();
        goes();
        straight();
        printf("%s\n", failed ? "long: failed" : "long: all ok");
    }
    return failed != 0;
}
