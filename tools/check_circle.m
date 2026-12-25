// Checks circle to search and the colour picker over pictures made here, without
// ever putting anything on screen, taking a picture of it or opening an address:
// what a line takes, where the card goes, what its keys do and what it leaves
// behind. See tools/check.sh. With VLAD_SHOTS it also draws PNGs into that folder.
#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#include <stdint.h>

#import "vlad.h"

uint64_t vlad_home(uint8_t *out, size_t cap);
int32_t vlad_watch(void);
uint64_t vlad_next(uint64_t *info, size_t n, uint8_t *app, size_t cap);
uint64_t vlad_text(uint8_t *out, size_t cap);
uint64_t vlad_heard(uint64_t *out, size_t cap);
uint64_t vlad_circle_text(uint8_t *out, size_t cap);
uint64_t vlad_mac_run(const uint8_t *text, size_t n);

// What the buttons of circle.m answer to.
@interface NSButton (Checks)
- (NSString *)words;
- (NSString *)after;
- (NSString *)cap;
- (BOOL)leads;
@end
@interface NSView (Checks)
- (void)showStill:(CGImageRef)still;
- (void)show:(int)state text:(NSString *)text link:(NSURL *)link;
@end

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

static BOOL wait_for(double most, BOOL (^done)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:most];
    while (end.timeIntervalSinceNow > 0) @autoreleasepool {
        if (done()) return YES;
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return NO;
}
static void moment(double seconds) { wait_for(seconds, ^{ return NO; }); }

// ---- lines drawn by a hand that trembles ----

enum { MOST = 4000 };
typedef struct { NSPoint p[MOST]; size_t n; } Line;

static void to(Line *l, CGFloat x, CGFloat y) { if (l->n < MOST) l->p[l->n++] = NSMakePoint(x, y); }

// So much of an ellipse from its top, with this much of a tremble.
static Line arc(NSRect r, double turns, double shake) {
    static Line l;
    l.n = 0;
    int steps = 90 * MAX(1, turns);
    for (int i = 0; i <= steps; i++) {
        double a = 2 * M_PI * turns * i / steps - M_PI / 2, k = 1 + shake * sin(i * 2.3);
        to(&l, NSMidX(r) + cos(a) * r.size.width / 2 * k, NSMidY(r) + sin(a) * r.size.height / 2 * k);
    }
    return l;
}
// As a hand goes around a block of text: along its sides, with round corners.
static Line around(NSRect r) {
    static Line l;
    l.n = 0;
    for (int i = 0; i <= 120; i++) {
        double a = 2 * M_PI * i / 120 - M_PI / 2, c = cos(a), s = sin(a), k = 1 + 0.01 * sin(i * 2.3);
        to(&l, NSMidX(r) + copysign(pow(fabs(c), 0.3), c) * r.size.width / 2 * k, NSMidY(r) + copysign(pow(fabs(s), 0.3), s) * r.size.height / 2 * k);
    }
    return l;
}
static Line drag(NSPoint a, NSPoint b) {
    static Line l;
    l.n = 0;
    for (int i = 0; i <= 40; i++) to(&l, a.x + (b.x - a.x) * i / 40, a.y + (b.y - a.y) * i / 40 + sin(i) * 1.5);
    return l;
}

static VladSpot *spot(NSString *text, CGFloat x, CGFloat y, CGFloat w, CGFloat h, NSInteger line) {
    VladSpot *one = [VladSpot new];
    one.text = text;
    one.at = NSMakeRect(x, y, w, h);
    one.line = line;
    one.code = line < 0;
    return one;
}

// Four lines of five words of 60 by 20, 80 and 40 apart: "a0" to "d4".
static NSArray<VladSpot *> *grid(void) {
    NSMutableArray *all = [NSMutableArray array];
    for (int y = 0; y < 4; y++) for (int x = 0; x < 5; x++) {
        [all addObject:spot([NSString stringWithFormat:@"%c%d", 'a' + y, x], 100 + 80 * x, 100 + 40 * y, 60, 20, y)];
    }
    return all;
}

static BOOL takes(Line l, NSString *want) {
    NSString *got = vlad_said_by(vlad_taken(grid(), l.p, l.n));
    if (![got isEqualToString:want]) printf("     took “%s”, not “%s”\n", [got stringByReplacingOccurrencesOfString:@"\n" withString:@"/"].UTF8String, [want stringByReplacingOccurrencesOfString:@"\n" withString:@"/"].UTF8String);
    return [got isEqualToString:want];
}

static void loops(void) {
    // Around b1 and b2 and c1 and c2, by their middles: 210 and 290, 150 and 190.
    NSRect four = NSMakeRect(150, 115, 200, 110);
    expect(takes(arc(four, 1, 0), @"b1 b2\nc1 c2"), "a loop takes the words with their middle inside");
    expect(takes(arc(four, 1, 0.02), @"b1 b2\nc1 c2"), "and so does one drawn by a hand that trembles");
    expect(takes(arc(four, 0.86, 0), @"b1 b2\nc1 c2"), "one left open closes when it is let go");
    expect(takes(arc(four, 1.3, 0), @"b1 b2\nc1 c2"), "one that goes on over its start takes the same");
    expect(takes(arc(four, 2, 0.01), @"b1 b2\nc1 c2"), "and one that goes around twice does not leave out what is in it");
    Line back = arc(four, 1, 0);
    for (size_t i = 0; i < back.n / 2; i++) {
        NSPoint a = back.p[i];
        back.p[i] = back.p[back.n - 1 - i];
        back.p[back.n - 1 - i] = a;
    }
    expect(takes(back, @"b1 b2\nc1 c2"), "it does not matter which way it goes around");

    // An eight on its side: a loop around a0 and b0, and another around a3 and b3.
    static Line eight;
    eight.n = 0;
    for (int i = 0; i <= 120; i++) {
        double a = 2 * M_PI * i / 120 - M_PI / 2;
        to(&eight, 250 + 200 * cos(a), 130 + 90 * sin(2 * a) / 1.6);
    }
    NSString *both = vlad_said_by(vlad_taken(grid(), eight.p, eight.n));
    expect([both containsString:@"a0"] && [both containsString:@"b0"] && [both containsString:@"a3"] && [both containsString:@"b3"] && ![both containsString:@"c"],
        "one that crosses itself takes what is on both sides");
    // The bite of a crescent is outside, though its rectangle holds it.
    static Line moon;
    moon.n = 0;
    for (int i = 0; i <= 60; i++) to(&moon, 90 + 340 * i / 60.0, 90);
    for (int i = 0; i <= 60; i++) to(&moon, 430, 90 + 140 * i / 60.0);
    for (int i = 0; i <= 60; i++) to(&moon, 430 - 90 * i / 60.0, 230);
    for (int i = 0; i <= 60; i++) to(&moon, 340, 230 - 100 * i / 60.0);
    for (int i = 0; i <= 60; i++) to(&moon, 340 - 250 * i / 60.0, 130);
    expect(takes(moon, @"a0 a1 a2 a3\nb3\nc3"), "only what is inside it, and not all that is in its rectangle");
    expect(takes(arc(NSMakeRect(600, 400, 100, 80), 1, 0), @""), "around nothing, it takes nothing");

    expect(takes(drag(NSMakePoint(110, 150), NSMakePoint(380, 152)), @"b0 b1 b2 b3 b4"), "a drag along a line takes all of it");
    expect(takes(drag(NSMakePoint(200, 110), NSMakePoint(230, 195)), @"a0 a1 a2 a3 a4\nb0 b1 b2 b3 b4\nc0 c1 c2 c3 c4"), "and across some, every one it crosses");
    static Line there;
    there.n = 0;
    for (int i = 0; i <= 40; i++) to(&there, 110 + 6 * i, 150 + sin(i));
    for (int i = 40; i >= 0; i--) to(&there, 110 + 6 * i, 152 + sin(i));
    expect(vlad_trace_of(there.p, there.n) == VLAD_ALONG && takes(there, @"b0 b1 b2 b3 b4"), "there and back along a line is not a loop");
    static Line jump = {.p = {{20, 40}, {520, 260}}, .n = 2};
    expect([vlad_said_by(vlad_taken(grid(), jump.p, jump.n)) hasPrefix:@"a0"], "a hand so quick that it leaves two points crosses what is in between");

    static Line click = {.p = {{210, 150}, {211, 151}}, .n = 2};
    expect(vlad_trace_of(click.p, click.n) == VLAD_CLICKED && takes(click, @"b0 b1 b2 b3 b4"), "a click takes the line under it");
    static Line between = {.p = {{170, 108}}, .n = 1}, nowhere = {.p = {{700, 500}}, .n = 1};
    expect(takes(between, @"a0 a1 a2 a3 a4"), "between two words as well");
    expect(takes(nowhere, @"") && !vlad_taken(grid(), nowhere.p, 0).count && !vlad_taken(@[], nowhere.p, 1).count, "and away from any, nothing");

    NSArray *codes = @[spot(@"https://vlad.example/x", 600, 100, 90, 90, -1), spot(@"hola", 600, 200, 60, 20, 0)];
    static Line on = {.p = {{640, 150}}, .n = 1};
    expect([vlad_said_by(vlad_taken(codes, on.p, on.n)) isEqualToString:@"https://vlad.example/x"], "a click on a code takes what it holds");
    Line all = arc(NSMakeRect(560, 60, 180, 200), 1, 0);
    expect([vlad_said_by(vlad_taken(codes, all.p, all.n)) isEqualToString:@"hola"], "with text beside it, the text is what is said");
}

// ---- where the card goes ----

static void places(void) {
    NSSize screen = {1512, 982}, card = {432, 160};
    NSRect room = NSMakeRect(10, 38 + 10, screen.width - 20, screen.height - 38 - 20);
    BOOL in = YES, apart = YES, still = YES;
    for (CGFloat w = 20; w <= 900; w += 220) for (CGFloat h = 14; h <= 600; h += 90) {
        for (CGFloat x = 0; x <= screen.width - w; x += (screen.width - w) / 6) for (CGFloat y = 0; y <= screen.height - h; y += (screen.height - h) / 6) {
            NSRect around = NSMakeRect(x, y, w, h), r = vlad_circle_place(around, card, 230, room);
            in = in && NSContainsRect(room, r);
            BOOL fits = NSMaxY(around) + 14 + 160 <= NSMaxY(room) || NSMinY(around) - 14 - 160 >= NSMinY(room) || NSMaxX(around) + 14 + 432 <= NSMaxX(room) || NSMinX(around) - 14 - 432 >= NSMinX(room);
            if (fits) apart = apart && !NSIntersectsRect(r, around);
            // Taller, it is on the same side: it does not jump as it is read.
            NSRect tall = vlad_circle_place(around, NSMakeSize(432, 230), 230, room);
            BOOL roomy = NSMaxY(around) + 14 + 230 <= NSMaxY(room) || NSMinY(around) - 14 - 230 >= NSMinY(room);
            if (roomy) still = still && (NSMinY(r) >= NSMaxY(around)) == (NSMinY(tall) >= NSMaxY(around));
        }
    }
    expect(in, "wherever it is drawn, the card is whole on the screen and clear of the notch");
    expect(apart, "and never over what was circled where there is room beside it");
    expect(still, "it does not change sides as it grows");
    for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) {
        NSRect around = NSMakeRect(x * (screen.width - 120) / 2, y * (screen.height - 60) / 2, 120, 60);
        NSRect r = vlad_circle_place(around, card, 230, room);
        if (!NSContainsRect(room, r) || NSIntersectsRect(r, around)) printf("     at %d, %d\n", x, y);
        expect(NSContainsRect(room, r) && !NSIntersectsRect(r, around), x == 1 && y == 1 ? "in the middle" : x == 1 || y == 1 ? "at an edge" : "in a corner");
    }
    expect(NSContainsRect(room, vlad_circle_place((NSRect){NSZeroPoint, screen}, card, 230, room)), "around the whole screen, it goes on it and not out of it");
    NSRect wide = vlad_circle_place(NSMakeRect(300, 48, 400, 920), card, 230, room);
    expect(NSMinX(wide) >= 700, "beside something as tall as the screen, it goes to its side");
}

// ---- addresses ----

static BOOL leads(NSString *text, NSString *to) {
    NSString *got = vlad_link_in(text).absoluteString;
    BOOL same = to ? [got isEqualToString:to] : !got;
    if (!same) printf("     “%s” leads to %s\n", text.UTF8String, got.UTF8String ?: "nothing");
    return same;
}

static void addresses(void) {
    expect(leads(@"mira https://vlad.example/a?b=1 y ya", @"https://vlad.example/a?b=1") && leads(@"http://vlad.example", @"http://vlad.example"), "an address is found in the middle of a text");
    expect(leads(@"escribe a hola@vlad.example hoy", @"mailto:hola@vlad.example"), "and so is one of mail");
    expect(leads(@"entra a github.com/chrx3 ahora", @"https://github.com/chrx3") && leads(@"www.vlad.example", @"https://www.vlad.example"), "written without http it opens the safe way");
    expect(leads(@"abre main.rs y photo.ai", nil) && leads(@"notes.md, a.py", nil), "the name of a file is not an address");
    expect(leads(@"javascript:alert(1)", nil) && leads(@"file:///etc/passwd", nil) && leads(@"data:text/html,x", nil) && leads(@"tel:+56912345678", nil)
        && leads(@"x-apple.systempreferences:com.apple.preference", nil) && leads(@"ssh://vlad.example", nil) && leads(@"ftp://vlad.example/x", nil) && leads(@"", nil),
        "nothing but http, https and mailto is one that opens");
    expect(!vlad_address(@"javascript:alert(1)") && !vlad_address(@"FILE:///x") && !vlad_address(@"") && vlad_address(@"HTTPS://vlad.example"), "whatever the case of its letters");
    expect([vlad_host_of([NSURL URLWithString:@"https://www.vlad.example/a/b"]) isEqualToString:@"vlad.example"], "what is shown of it is where it goes");
    expect([vlad_host_of([NSURL URLWithString:@"https://apple.com@evil.example/apple.com"]) isEqualToString:@"evil.example"], "and not the name put before to look like another");
    expect([vlad_host_of([NSURL URLWithString:@"mailto:hola@vlad.example?subject=x"]) isEqualToString:@"hola@vlad.example"], "of one of mail, who it is for");
    // The same endings as the launcher.
    NSString *source = [NSString stringWithContentsOfFile:@"launch.blood" encoding:NSUTF8StringEncoding error:nil];
    NSRange from = [source rangeOfString:@"const SITES"];
    NSString *list = from.length ? [[source substringFromIndex:NSMaxRange(from)] componentsSeparatedByString:@"= ["].lastObject : @"";
    if (from.length) list = [[[source substringFromIndex:from.location] componentsSeparatedByString:@"= ["][1] componentsSeparatedByString:@"]"].firstObject;
    NSUInteger known = 0;
    BOOL same = YES;
    for (NSString *part in [list componentsSeparatedByString:@"\""]) {
        if (!part.length || ![NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:[part characterAtIndex:0]]) continue;
        known++;
        same = same && leads([NSString stringWithFormat:@"en vlad-example.%@ hay", part], [NSString stringWithFormat:@"https://vlad-example.%@", part]);
    }
    expect(known == 28 && same, "it knows the endings that the launcher does");
}

static void languages(void) {
    expect(vlad_reads_as(@"El murciélago duerme de día y sale de noche", YES) && !vlad_reads_as(@"El murciélago duerme de día y sale de noche", NO), "a text in Spanish is told");
    expect(vlad_reads_as(@"The bat sleeps by day and goes out at night", NO) && !vlad_reads_as(@"The bat sleeps by day and goes out at night", YES), "and one in English");
    expect(!vlad_reads_as(@"La chauve-souris dort le jour et sort la nuit", YES) && !vlad_reads_as(@"La chauve-souris dort le jour et sort la nuit", NO), "and one in neither");
    expect(vlad_reads_as(@"Ajustes", YES) && vlad_reads_as(@"Save As", NO) && !vlad_reads_as(@"Bonjour", NO) && !vlad_reads_as(@"Save As", YES), "one word is enough when it says it");
    expect(!vlad_reads_as(@"", YES) && !vlad_reads_as(@"12 345", NO), "numbers are in none");
}

// ---- colours ----

// By the book: from Display P3 to sRGB, in light, with what does not fit cut.
static NSString *by_hand(double r, double g, double b) {
    double in[] = {r, g, b}, light[3], out[3];
    for (int i = 0; i < 3; i++) light[i] = in[i] <= 0.04045 ? in[i] / 12.92 : pow((in[i] + 0.055) / 1.055, 2.4);
    out[0] = 1.2249401763 * light[0] - 0.2249401763 * light[1];
    out[1] = -0.0420569547 * light[0] + 1.0420569547 * light[1];
    out[2] = -0.0196375546 * light[0] - 0.0786360456 * light[1] + 1.0982736001 * light[2];
    int n[3];
    for (int i = 0; i < 3; i++) {
        double x = MAX(0, MIN(out[i], 1));
        n[i] = (int)lround(255 * (x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055));
    }
    return [NSString stringWithFormat:@"#%02X%02X%02X", n[0], n[1], n[2]];
}

// No part of one is further than this from that of the other.
static BOOL near(NSString *a, NSString *b, int most) {
    unsigned x = 0, y = 0;
    if (a.length != 7 || b.length != 7) return NO;
    [[NSScanner scannerWithString:[a substringFromIndex:1]] scanHexInt:&x];
    [[NSScanner scannerWithString:[b substringFromIndex:1]] scanHexInt:&y];
    for (int k = 0; k < 24; k += 8) if (abs((int)(x >> k & 255) - (int)(y >> k & 255)) > most) return NO;
    return YES;
}

static void colours(void) {
    expect([vlad_hex_of([NSColor colorWithSRGBRed:217 / 255.0 green:17 / 255.0 blue:75 / 255.0 alpha:1]) isEqualToString:@"#D9114B"], "a colour is written in sRGB");
    expect([vlad_hex_of([NSColor colorWithDisplayP3Red:1 green:0 blue:0 alpha:1]) isEqualToString:@"#FF0000"] && [vlad_hex_of([NSColor colorWithDisplayP3Red:0 green:1 blue:0 alpha:1]) isEqualToString:@"#00FF00"],
        "one that sRGB does not reach is the nearest, and does not go around");
    expect([vlad_hex_of([NSColor colorWithDisplayP3Red:0 green:0 blue:0 alpha:1]) isEqualToString:@"#000000"] && [vlad_hex_of([NSColor colorWithDisplayP3Red:1 green:1 blue:1 alpha:1]) isEqualToString:@"#FFFFFF"], "black and white stay so");
    BOOL right = YES;
    for (int i = 0; i < 125; i++) {
        double r = (i % 5) / 4.0, g = (i / 5 % 5) / 4.0, b = (i / 25) / 4.0;
        NSString *got = vlad_hex_of([NSColor colorWithDisplayP3Red:r green:g blue:b alpha:1]), *want = by_hand(r, g, b);
        if (!near(got, want, 1)) printf("     P3 %.2f %.2f %.2f is %s, not %s\n", r, g, b, got.UTF8String, want.UTF8String), right = NO;
    }
    expect(right, "those of a wide screen are turned into sRGB as they should");
    NSString *grey = vlad_hex_of([NSColor colorWithGenericGamma22White:0.5 alpha:1]);
    expect(near(grey, @"#808080", 2) && vlad_hex_of(NSColor.controlAccentColor).length == 7, "a grey and one of the system have theirs");
    expect(!vlad_hex_of([NSColor colorWithPatternImage:[[NSImage alloc] initWithSize:NSMakeSize(4, 4)]]) && !vlad_hex_of(nil), "a pattern is not a colour");
}

// ---- pages ----

enum { PAGE_W = 1200, PAGE_H = 760 };

static void say_at(NSString *text, CGFloat x, CGFloat y, CGFloat size, NSFontWeight weight, NSColor *ink) {
    [text drawAtPoint:NSMakePoint(x, y) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight], NSForegroundColorAttributeName: ink}];
}

static CGImageRef code_of(NSString *text) CF_RETURNS_RETAINED {
    CIFilter *make = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [make setValue:[text dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    CIImage *small = [make.outputImage imageByApplyingTransform:CGAffineTransformMakeScale(8, 8)];
    return [[CIContext contextWithOptions:nil] createCGImage:small fromRect:small.extent];
}

// A page at two pixels per point, with a title at 120, 90, a paragraph under it,
// a line with an address, a code to the right and nothing at the foot.
static CGImageRef page(BOOL dark, NSString *held, CGFloat k) CF_RETURNS_RETAINED {
    CGContextRef to = CGBitmapContextCreate(NULL, PAGE_W * k, PAGE_H * k, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(to, 0, PAGE_H * k);
    CGContextScaleCTM(to, k, -k);
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:YES];
    NSColor *back = dark ? [NSColor colorWithSRGBRed:0.09 green:0.1 blue:0.12 alpha:1] : [NSColor colorWithSRGBRed:0.98 green:0.97 blue:0.95 alpha:1];
    NSColor *ink = dark ? [NSColor colorWithSRGBRed:0.92 green:0.93 blue:0.95 alpha:1] : [NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.14 alpha:1];
    [back setFill];
    NSRectFill(NSMakeRect(0, 0, PAGE_W, PAGE_H));
    say_at(@"Common pipistrelle", 120, 90, 34, NSFontWeightBold, ink);
    NSArray *lines = @[@"The smallest bat in Europe weighs less than a coin and can", @"eat three thousand insects in one night. It leaves its roost", @"about twenty minutes after sunset and hunts along hedges."];
    for (NSUInteger i = 0; i < lines.count; i++) say_at(lines[i], 120, 160 + 28 * i, 17, NSFontWeightRegular, ink);
    say_at(@"More at https://vlad.example/bats today", 120, 290, 17, NSFontWeightRegular, ink);
    [[NSColor colorWithSRGBRed:0.35 green:0.5 blue:0.75 alpha:1] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(120, 360, 420, 220) xRadius:14 yRadius:14] fill];
    [[NSColor colorWithSRGBRed:0.95 green:0.75 blue:0.35 alpha:1] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(400, 390, 90, 90)] fill];
    if (held) {
        [NSColor.whiteColor setFill];
        NSRectFill(NSMakeRect(840, 120, 200, 200));
        CGImageRef code = code_of(held);
        CGContextSetInterpolationQuality(to, kCGInterpolationNone);
        CGContextSaveGState(to);
        CGContextTranslateCTM(to, 855, 305);
        CGContextScaleCTM(to, 1, -1);
        CGContextDrawImage(to, CGRectMake(0, 0, 170, 170), code);
        CGContextRestoreGState(to);
        CGImageRelease(code);
    }
    NSGraphicsContext.currentContext = before;
    CGImageRef made = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return made;
}

static void reading(void) {
    CGImageRef still = page(NO, @"https://vlad.example/qr", 2);
    // The first time on a Mac the model takes long to be ready.
    NSArray<VladSpot *> *words = vlad_circle_words(still, 2);
    VladSpot *bat, *title;
    for (VladSpot *one in words) {
        if ([one.text isEqualToString:@"bat"]) bat = one;
        if ([one.text isEqualToString:@"Common"]) title = one;
    }
    expect(bat && title && bat.line != title.line, "the words of a picture are read one by one");
    // "The smallest " is some 105 points long at this size.
    expect(bat && fabs(NSMinX(bat.at) / 2 - 224) < 14 && NSMidY(bat.at) / 2 > 160 && NSMidY(bat.at) / 2 < 186 && NSWidth(bat.at) / 2 < 45, "and each says where it is");
    NSArray<VladSpot *> *codes = vlad_circle_codes(still, 2);
    expect(codes.count == 1 && codes[0].code && [codes[0].text isEqualToString:@"https://vlad.example/qr"] && NSPointInRect(NSMakePoint(940 * 2, 220 * 2), codes[0].at), "a code too");
    expect(!vlad_circle_words(NULL, 1) && !vlad_circle_codes(NULL, 1), "without a picture there is nothing to say");
    CGImageRelease(still);
}

// ---- the hand and the card ----

static NSView *view;
static void mouse(NSEventType type, NSPoint at) {
    NSEvent *e = [NSEvent mouseEventWithType:type location:[view convertPoint:at toView:nil] modifierFlags:0 timestamp:0 windowNumber:view.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    if (type == NSEventTypeLeftMouseDown) [view mouseDown:e];
    else if (type == NSEventTypeLeftMouseDragged) [view mouseDragged:e];
    else if (type == NSEventTypeLeftMouseUp) [view mouseUp:e];
    else [view rightMouseDown:e];
}
static void draw(Line l) {
    mouse(NSEventTypeLeftMouseDown, l.p[0]);
    for (size_t i = 1; i < l.n; i++) mouse(NSEventTypeLeftMouseDragged, l.p[i]);
    mouse(NSEventTypeLeftMouseUp, l.p[l.n - 1]);
}
static void click(CGFloat x, CGFloat y) {
    mouse(NSEventTypeLeftMouseDown, NSMakePoint(x, y));
    mouse(NSEventTypeLeftMouseUp, NSMakePoint(x, y));
}
static NSButton *button(NSString *words) {
    for (NSView *one in vlad_circle_card().contentView.subviews) if ([one isKindOfClass:NSButton.class] && !one.hidden && [((NSButton *)one).words isEqualToString:words]) return (NSButton *)one;
    return nil;
}
static NSTextView *written(void) {
    for (NSView *one in vlad_circle_card().contentView.subviews) if ([one isKindOfClass:NSScrollView.class] && !one.hidden) return (NSTextView *)((NSScrollView *)one).documentView;
    return nil;
}
static NSString *noted(void) {
    for (NSView *one in vlad_circle_card().contentView.subviews) if ([one isKindOfClass:NSTextField.class] && !one.hidden) return ((NSTextField *)one).stringValue;
    return nil;
}
static void type(NSString *key, unsigned short code, NSEventModifierFlags held) {
    NSWindow *card = vlad_circle_card();
    NSWindow *to = card ?: view.window;
    NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held timestamp:0 windowNumber:to.windowNumber context:nil characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:code];
    if (card) [card sendEvent:e];
    else [view keyDown:e];
}
static BOOL read_it(void) { return wait_for(30, ^BOOL { return vlad_circle_card() && ![noted() hasPrefix:vlad_in_spanish() ? @"Leyendo" : @"Reading"] && ![noted() hasPrefix:vlad_in_spanish() ? @"Prepar" : @"Getting"]; }); }
static BOOL over(void) { return !vlad_circle_card() && view.window.contentView != view; }

static NSPasteboard *board;
static NSString *kept;
static uint64_t kept_kind, kept_count;
static void take(void) {
    uint64_t info[7];
    uint8_t who[512], text[8192];
    kept = nil;
    kept_kind = kept_count = 0;
    while (vlad_next(info, 7, who, sizeof who)) {
        kept_count++;
        kept_kind = info[0];
        kept = [[NSString alloc] initWithBytes:text length:vlad_text(text, sizeof text) encoding:NSUTF8StringEncoding];
    }
}
// The last news of a kind, and those before it go.
static BOOL heard(uint64_t what, uint64_t *a, uint64_t *b) {
    uint64_t it[3];
    BOOL found = NO;
    while (vlad_heard(it, 3)) if (it[0] == what) found = YES, *a = it[1], *b = it[2];
    return found;
}
static NSString *sent(uint64_t bytes) {
    NSMutableData *raw = [NSMutableData dataWithLength:bytes];
    uint64_t n = vlad_circle_text(raw.mutableBytes, bytes);
    return n ? [[NSString alloc] initWithBytes:raw.bytes length:n encoding:NSUTF8StringEncoding] : nil;
}

static CGImageRef light;
static const NSRect PARAGRAPH = {{100, 150}, {560, 96}}, PICTURE = {{100, 340}, {460, 260}}, CODE = {{810, 95}, {260, 250}};
static void begin(CGImageRef still) { view = vlad_circle_unseen(still, NSMakeSize(PAGE_W, PAGE_H), 0); }

static void circling(void) {
    uint64_t a = 0, b = 0;
    begin(light);
    draw(around(PARAGRAPH));
    expect(!vlad_circle_card(), "the card does not flash before there is something to say");
    expect(read_it() && [written().string hasPrefix:@"The smallest bat"] && [written().string hasSuffix:@"hedges."], "what is circled is read");
    NSRect at = [view convertRect:[view.window convertRectFromScreen:vlad_circle_card().frame] fromView:nil];
    expect(NSContainsRect(view.bounds, at) && !NSIntersectsRect(at, PARAGRAPH), "the card is beside it and does not cover it");
    expect(button(@"Copy").leads && button(@"Search the Web") && button(@"Translate on the Web") && button(@"Copy Image") && !button(@"Open Link"), "it offers what can be done, and Copy first");
    expect(!NSApp.keyWindow && !view.window.visible && !vlad_circle_card().visible, "none of it was put on screen");
    heard(VLAD_SHOT, &a, &b);
    NSString *all = written().string;
    type(@"\r", 36, 0);
    take();
    expect(over() && [[board stringForType:NSPasteboardTypeString] isEqualToString:all] && kept_count == 1 && kept_kind == VLAD_TEXT && [kept isEqualToString:all], "Return copies it, into the history as well, and it is over");
    expect(heard(VLAD_SHOT, &a, &b) && a == VLAD_SHOT_DONE, "and the island is told");

    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    written().selectedRange = [written().string rangeOfString:@"smallest bat"];
    type(@"c", 8, NSEventModifierFlagCommand);
    take();
    expect(over() && [kept isEqualToString:@"smallest bat"], "of its text, only what is selected");

    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    type(@"s", 1, 0);
    expect(over() && heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_SEARCH && [sent(b) isEqualToString:all] && !sent(b), "S hands over the text to be searched, once");
    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    type(@"t", 17, 0);
    expect(over() && heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_BACK && [sent(b) isEqualToString:all], "T, to be translated: in the language of the interface, to the other");
    vlad_tongue(1);
    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    [button(@"Traducir en la web") performClick:nil];
    expect(over() && heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_TRANSLATE, "and in another one, to that of the interface");
    vlad_tongue(0);
    take();
    expect(!kept_count && !vlad_circle_opened(), "neither copies anything nor opens anything here");
}

static void linking(void) {
    begin(light);
    click(300, 300);
    expect(read_it() && [written().string isEqualToString:@"More at https://vlad.example/bats today"], "a click reads the line under it, and all of it");
    expect(button(@"Open Link").leads && [button(@"Open Link").after isEqualToString:@"vlad.example"] && !button(@"Copy").leads, "with an address, opening it comes first and says where it goes");
    moment(0.3);
    expect(!vlad_circle_opened(), "nothing opens by itself");
    type(@"o", 31, 0);
    expect(over() && [vlad_circle_opened() isEqualToString:@"https://vlad.example/bats"], "O opens it");
    // The places where a strip of the page was read as if it were empty.
    CGImageRef night = page(YES, @"https://vlad.example/qr", 2);
    begin(night);
    click(300, 300);
    expect(read_it() && [written().string hasSuffix:@"/bats today"], "on a dark page too");
    begin(night);
    draw(drag(NSMakePoint(130, 170), NSMakePoint(140, 226)));
    expect(read_it() && [written().string hasPrefix:@"The smallest bat"] && [written().string hasSuffix:@"hedges."], "and a drag down over three lines takes them whole");
    vlad_circle_end();
    CGImageRelease(night);
    begin(light);
    draw(arc(CODE, 1, 0));
    expect(read_it() && [written().string isEqualToString:@"https://vlad.example/qr"] && [button(@"Open Link").after isEqualToString:@"vlad.example"], "a code is read like the rest");
    type(@"\r", 36, 0);
    take();
    expect([kept isEqualToString:@"https://vlad.example/qr"] && !vlad_circle_opened(), "and Return copies it, without opening it");
    for (NSString *mean in @[@"javascript:alert(document.cookie)", @"file:///Applications/Calculator.app", @"tel:123456"]) {
        CGImageRef bad = page(NO, mean, 2);
        begin(bad);
        draw(arc(CODE, 1, 0));
        BOOL read = read_it() && [written().string isEqualToString:mean];
        BOOL shut = !button(@"Open Link") && button(@"Copy").leads;
        type(@"o", 31, 0);
        expect(read && shut && vlad_circle_card() && !vlad_circle_opened(), [NSString stringWithFormat:@"a code with “%@” can be copied and never opened", [mean componentsSeparatedByString:@":"].firstObject].UTF8String);
        vlad_circle_end();
        CGImageRelease(bad);
    }
}

// The parts of a point of a picture, in sRGB and from the top left.
typedef struct { double r, g, b, a; } Dot;
static NSData *dots;
static NSInteger dots_w, dots_h;
static void look_into(NSBitmapImageRep *it) {
    dots_w = it.pixelsWide, dots_h = it.pixelsHigh;
    NSMutableData *raw = [NSMutableData dataWithLength:dots_w * dots_h * 4];
    CGContextRef into = CGBitmapContextCreate(raw.mutableBytes, dots_w, dots_h, 8, dots_w * 4, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(into, CGRectMake(0, 0, dots_w, dots_h), it.CGImage);
    CGContextRelease(into);
    dots = raw;
}
static Dot dot(NSInteger x, NSInteger y) {
    const uint8_t *p = (const uint8_t *)dots.bytes + (y * dots_w + x) * 4;
    return (Dot){p[0] / 255.0, p[1] / 255.0, p[2] / 255.0, p[3] / 255.0};
}
static BOOL near_to(Dot d, double r, double g, double b) { return d.a > 0.99 && fabs(d.r - r) < 0.02 && fabs(d.g - g) < 0.02 && fabs(d.b - b) < 0.02; }

// A line from one side to the other of a screen as wide as the largest.
static void across(void) {
    CGFloat w = 3008, h = 500, k = 2;
    CGContextRef into = CGBitmapContextCreate(NULL, w * k, h * k, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(into, 0, h * k);
    CGContextScaleCTM(into, k, -k);
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:into flipped:YES];
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, w, h));
    NSString *half = @"The smallest bat in Europe weighs less than a coin and can eat three thousand insects in one night";
    NSString *all = [NSString stringWithFormat:@"%@ before %@", half, [half stringByReplacingOccurrencesOfString:@"The" withString:@"the"]];
    say_at(all, 40, 240, 15, NSFontWeightRegular, NSColor.blackColor);
    NSGraphicsContext.currentContext = before;
    CGImageRef still = CGBitmapContextCreateImage(into);
    CGContextRelease(into);
    view = vlad_circle_unseen(still, NSMakeSize(w, h), 0);
    click(640, 250);
    expect(read_it() && [written().string isEqualToString:all], "a line longer than what is read at first is read whole");
    vlad_circle_end();
    view = vlad_circle_unseen(still, NSMakeSize(w, h), 0);
    draw(around(NSMakeRect(20, 220, 1500, 60)));
    expect(read_it() && [written().string isEqualToString:all], "and so is one that is circled");
    vlad_circle_end();
    CGImageRelease(still);
}

static void images(void) {
    uint64_t a = 0, b = 0;
    begin(light);
    draw(arc(PICTURE, 1, 0));
    expect(read_it() && !written() && [noted() isEqualToString:@"There's no text in there"] && button(@"Copy Image").leads && !button(@"Copy") && !button(@"Search the Web"), "where there is no text it says so, and offers the image");
    take();
    type(@"\r", 36, 0);
    expect(over() && wait_for(10, ^BOOL { take(); return kept_count > 0; }) && kept_kind == VLAD_IMAGE, "Return copies it then, and it goes into the history");
    NSBitmapImageRep *cut = [NSBitmapImageRep imageRepWithData:[board dataForType:NSPasteboardTypePNG]];
    expect(labs(cut.pixelsWide - 2 * (NSInteger)PICTURE.size.width) <= 4 && labs(cut.pixelsHigh - 2 * (NSInteger)PICTURE.size.height) <= 4, "it is as large as the loop, with all its pixels");
    look_into(cut);
    expect(!dot(2, 2).a && !dot(dots_w - 3, 2).a && !dot(2, dots_h - 3).a && !dot(dots_w - 3, dots_h - 3).a, "around the loop it is clear");
    // The page was drawn with 0.35, 0.5, 0.75 there: neither darkened nor with a line.
    expect(near_to(dot(dots_w / 2, dots_h / 2), 0.35, 0.5, 0.75), "and in it is the page as it was, without the darkness");
    BOOL inked = NO;
    VladSkin skin = vlad_skin_now();
    for (NSInteger y = 0; y < dots_h; y++) for (NSInteger x = 0; x < dots_w; x++) inked = inked || near_to(dot(x, y), skin.red, skin.green, skin.blue);
    expect(!inked, "nor the line that was drawn");
    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    type(@"i", 34, 0);
    expect(over() && wait_for(10, ^BOOL { take(); return kept_count > 0; }) && kept_kind == VLAD_IMAGE, "I copies the image of a text as well");
    heard(VLAD_SHOT, &a, &b);
}

static void hurrying(void) {
    begin(light);
    draw(around(PARAGRAPH));
    // As it comes when the reading takes long.
    [view show:0 text:@"" link:nil];
    expect([noted() isEqualToString:@"Reading…"] && !button(@"Copy").enabled && button(@"Copy Image").enabled, "while it is read nothing can be done with the text, and the image can be copied");
    type(@"s", 1, 0);
    expect(vlad_circle_card() != nil, "nor is a text that nobody has seen sent anywhere");
    type(@"\r", 36, 0);
    expect(wait_for(30, ^BOOL { return over(); }), "Return pressed before it was read copies it as soon as it is");
    take();
    expect([kept hasPrefix:@"The smallest bat"], "and it is all there");
    // The line comes before the picture of the screen does.
    begin(NULL);
    draw(around(PARAGRAPH));
    moment(0.3);
    expect(!vlad_circle_card(), "a line drawn before the picture is there waits for it");
    [view showStill:light];
    expect(read_it() && [written().string hasPrefix:@"The smallest bat"], "and it is read when it comes");
    vlad_circle_end();
}

static void leaving(void) {
    uint64_t a = 0, b = 0;
    heard(VLAD_SHOT, &a, &b);
    take();
    begin(light);
    type(@"\x1b", 53, 0);
    expect(over(), "Esc gives up");
    begin(light);
    mouse(NSEventTypeRightMouseDown, NSMakePoint(300, 300));
    expect(over(), "and so does a right click");
    take();
    expect(!heard(VLAD_SHOT, &a, &b) && !heard(VLAD_CIRCLE, &a, &b) && !kept_count, "without a word");

    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    type(@"\x1b", 53, 0);
    expect(over(), "Esc closes the card");
    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    click(900, 600);
    expect(over(), "and a click elsewhere");
    begin(light);
    draw(around(PARAGRAPH));
    read_it();
    NSWindow *first = vlad_circle_card();
    draw(arc(NSMakeRect(100, 275, 400, 50), 1, 0));
    expect(vlad_circle_card() != first && read_it() && [written().string hasPrefix:@"More at"], "drawing again elsewhere begins again");
    vlad_circle_end();
    begin(light);
    click(900, 600);
    moment(0.1);
    expect(wait_for(30, ^BOOL { return view.subviews.count == 1; }) && !vlad_circle_card() && !over(), "a click on nothing says so and goes on");
    click(300, 180);
    expect(read_it() && [written().string hasPrefix:@"The smallest bat"], "and the next one is read");
    vlad_circle_end();
    vlad_circle_end();
    expect(over(), "ending twice is ending once");
}

static void voices(void) {
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        begin(light);
        expect(view.accessibilityLabel.length > 20 && [view.window.title isEqualToString:spanish ? @"Rodear para buscar" : @"Circle to Search"], spanish ? "in Spanish too" : "what can be done is said aloud");
        click(300, 300);
        read_it();
        NSArray *want = spanish ? @[@"Abrir enlace, vlad.example", @"Copiar", @"Buscar en la web", @"Traducir en la web", @"Copiar imagen"] : @[@"Open Link, vlad.example", @"Copy", @"Search the Web", @"Translate on the Web", @"Copy Image"];
        NSMutableArray *got = [NSMutableArray array];
        BOOL whole = YES, drawn = YES, keyed = YES;
        for (NSView *one in vlad_circle_card().contentView.subviews) {
            if (![one isKindOfClass:NSButton.class] || one.hidden) continue;
            NSButton *it = (NSButton *)one;
            // What a screen reader is given for it.
            NSObject<NSAccessibility> *heard = (id)NSAccessibilityUnignoredChildren(@[it]).firstObject;
            [got addObject:heard.accessibilityLabel ?: @""];
            keyed = keyed && [heard.accessibilityHelp containsString:it.cap] && [heard.accessibilityRole isEqualToString:NSAccessibilityButtonRole];
            // From after its symbol to before its key.
            CGFloat w = [it.words sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium]}].width;
            if (w > NSWidth(it.frame) - 36 - 8 - 18 - 6) printf("     “%s” does not fit\n", it.words.UTF8String), whole = NO;
            drawn = drawn && NSContainsRect(vlad_circle_card().contentView.bounds, it.frame);
        }
        expect([got isEqualToArray:want], "every button has its name");
        expect(keyed, "and says its key");
        expect(whole && drawn, "and none of its words are cut");
        expect([written().accessibilityLabel isEqualToString:spanish ? @"Texto leído" : @"Text that was read"], "and so has the text");
        type(@"\t", 48, 0);
        NSButton *on = (NSButton *)vlad_circle_card().firstResponder;
        expect([on isKindOfClass:NSButton.class] && on.leads, "Tab goes to the first of them");
        type(@"\t", 48, NSEventModifierFlagShift);
        expect([((NSButton *)vlad_circle_card().firstResponder).words isEqualToString:spanish ? @"Copiar imagen" : @"Copy Image"], "and back, around, to the last");
        vlad_circle_end();
    }
    vlad_tongue(0);
}

// White over a grey, as WCAG counts it.
static double contrast(double grey) { return 1.05 / ((grey <= 0.04045 ? grey / 12.92 : pow((grey + 0.055) / 1.055, 2.4)) + 0.05); }

static void legible(void) {
    for (int k = 0; k < 3; k++) {
        vlad_circle_pretend(1, k == 1, k == 2);
        begin(light);
        [view show:0 text:@"" link:nil];
        CGFloat shade = 0;
        for (NSView *one in vlad_circle_card().contentView.subviews) if (one.layer.backgroundColor) shade = MAX(shade, CGColorGetAlpha(one.layer.backgroundColor));
        // A white page, not even darkened, and on it the veil of a button.
        double back = 1 - shade + 0.05 * shade, veil = k == 2 ? 0.2 : 0.13, on = back * (1 - veil) + veil;
        expect(contrast(back) >= 4.5 && contrast(on) >= (k ? 7 : 4.5), k == 0 ? "the words of the card are read over a white page" : k == 1 ? "more so without transparency" : "and with more contrast");
        vlad_circle_end();
    }
    vlad_circle_pretend(1, 0, 0);
    VladSkin skin = vlad_skin_now();
    double red = skin.red <= 0.04045 ? skin.red / 12.92 : pow((skin.red + 0.055) / 1.055, 2.4), green = pow((skin.green + 0.055) / 1.055, 2.4), blue = pow((skin.blue + 0.055) / 1.055, 2.4);
    expect(1.05 / (0.2126 * red + 0.7152 * green + 0.0722 * blue + 0.05) >= 4.5, "and so are those of the one that leads");
}

static void leaks(void) {
    __weak NSView *gone;
    // Each on its own line: "__weak" is only for the first of a list.
    __weak NSWindow *window;
    __weak NSWindow *card;
    @autoreleasepool {
        begin(light);
        draw(around(PARAGRAPH));
        read_it();
        gone = view;
        window = view.window;
        card = vlad_circle_card();
        expect(gone && window && card, "while it is on, it is all there");
        view = nil;
        vlad_circle_end();
    }
    wait_for(5, ^BOOL { return !gone && !window && !card; });
    expect(!gone && !window && !card, "once over, neither the picture, its window nor the card stay in memory");
    @autoreleasepool {
        begin(light);
        draw(around(PARAGRAPH));
        gone = view;
        window = view.window;
        view = nil;
        vlad_circle_end();
    }
    expect(wait_for(10, ^BOOL { return !gone && !window; }) && !vlad_circle_card(), "nor given up while it was being read, and no card comes later");
    BOOL shown = NO;
    for (NSWindow *one in NSApp.windows) shown = shown || one.visible;
    expect(!shown, "and nothing was ever on screen");
}

// ---- pictures, to be looked at ----

// The view as the system would put it together, and the card on it. Its glass
// only exists on a screen: here what is behind it is blurred instead.
static void picture(NSString *folder, NSString *name) {
    CGFloat k = 2, w = NSWidth(view.bounds), h = NSHeight(view.bounds);
    CGContextRef into = CGBitmapContextCreate(NULL, w * k, h * k, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextScaleCTM(into, k, k);
    // Its words are put on their layer in the next turn.
    moment(0.05);
    [view layoutSubtreeIfNeeded];
    [view displayIfNeeded];
    CGContextTranslateCTM(into, 0, h);
    CGContextScaleCTM(into, 1, -1);
    [view.layer renderInContext:into];
    NSWindow *card = vlad_circle_card();
    if (card) {
        NSView *root = card.contentView;
        NSRect at = [view convertRect:[view.window convertRectFromScreen:card.frame] fromView:nil];
        CGImageRef so_far = CGBitmapContextCreateImage(into);
        CIImage *under = [[CIImage imageWithCGImage:so_far] imageByClampingToExtent];
        CGRect cut = CGRectMake(at.origin.x * k, (h - NSMaxY(at)) * k, at.size.width * k, at.size.height * k);
        CGImageRef soft = [[CIContext contextWithOptions:nil] createCGImage:[under imageByApplyingGaussianBlurWithSigma:36] fromRect:cut];
        CGContextSaveGState(into);
        CGContextTranslateCTM(into, at.origin.x, NSMaxY(at));
        CGContextScaleCTM(into, 1, -1);
        CGPathRef shape = CGPathCreateWithRoundedRect(CGRectMake(0, 0, at.size.width, at.size.height), 22, 22, NULL);
        CGContextAddPath(into, shape);
        CGContextClip(into);
        CGRect all = CGRectMake(0, 0, at.size.width, at.size.height);
        CGContextDrawImage(into, all, soft);
        CGContextTranslateCTM(into, 0, at.size.height);
        CGContextScaleCTM(into, 1, -1);
        [root displayIfNeeded];
        NSView *glass = root.subviews.firstObject;
        glass.hidden = YES;
        [root.layer renderInContext:into];
        glass.hidden = NO;
        CGContextAddPath(into, shape);
        CGContextSetStrokeColorWithColor(into, root.layer.borderColor);
        CGContextSetLineWidth(into, 2 * root.layer.borderWidth);
        CGContextStrokePath(into);
        CGContextRestoreGState(into);
        CGPathRelease(shape);
        CGImageRelease(so_far);
        CGImageRelease(soft);
    }
    CGImageRef made = CGBitmapContextCreateImage(into);
    CGContextRelease(into);
    NSData *png = [[[NSBitmapImageRep alloc] initWithCGImage:made] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    CGImageRelease(made);
    [png writeToFile:[folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
}

static void pictures(NSString *folder) {
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    CGImageRef night = page(YES, @"https://vlad.example/qr", 2);
    for (int spanish = 0; spanish < 2; spanish++) {
        NSString *in = spanish ? @"es" : @"en";
        vlad_tongue(spanish);
        for (int dark = 0; dark < 2; dark++) {
            NSString *(^called)(NSString *) = ^(NSString *what) { return [NSString stringWithFormat:@"%@-%@-%@", what, dark ? @"dark" : @"light", in]; };
            CGImageRef still = dark ? night : light;
            begin(still);
            picture(folder, called(@"start"));
            Line l = around(PARAGRAPH);
            mouse(NSEventTypeLeftMouseDown, l.p[0]);
            for (size_t i = 1; i < l.n * 0.8; i++) mouse(NSEventTypeLeftMouseDragged, l.p[i]);
            picture(folder, called(@"drawing"));
            begin(still);
            draw(around(PARAGRAPH));
            [view show:0 text:@"" link:nil];
            picture(folder, called(@"reading"));
            read_it();
            picture(folder, called(@"text"));
            begin(still);
            click(300, 300);
            read_it();
            picture(folder, called(@"link"));
            begin(still);
            draw(arc(CODE, 1, 0.01));
            read_it();
            picture(folder, called(@"code"));
            begin(still);
            draw(arc(PICTURE, 0.9, 0.01));
            read_it();
            picture(folder, called(@"image"));
            begin(still);
            click(900, 600);
            wait_for(10, ^BOOL { return view.subviews.count == 1; });
            picture(folder, called(@"nothing"));
        }
        vlad_circle_pretend(1, 1, 1);
        begin(light);
        draw(around(PARAGRAPH));
        read_it();
        type(@"\t", 48, 0);
        picture(folder, [@"contrast-light-" stringByAppendingString:in]);
        vlad_circle_pretend(1, 0, 0);
    }
    vlad_circle_end();
    vlad_tongue(0);
    CGImageRelease(night);
}

int main(void) {
    @autoreleasepool {
        NSString *name = NSProcessInfo.processInfo.environment[@"VLAD_BOARD"], *home = NSProcessInfo.processInfo.environment[@"VLAD_HOME"];
        if (!name.length || !home.length) {
            fprintf(stderr, "set VLAD_BOARD and VLAD_HOME: see tools/check.sh\n");
            return 2;
        }
        [NSApplication sharedApplication];
        board = [NSPasteboard pasteboardWithName:name];
        [board clearContents];
        uint8_t path[2048];
        expect(vlad_home(path, sizeof path) > 0 && vlad_watch() >= 0, "the history is a private one");
        take();
        vlad_tongue(0);
        vlad_circle_pretend(1, 0, 0);
        loops();
        places();
        addresses();
        languages();
        colours();
        light = page(NO, @"https://vlad.example/qr", 2);
        reading();
        circling();
        linking();
        across();
        images();
        hurrying();
        leaving();
        voices();
        legible();
        leaks();
        NSString *folder = NSProcessInfo.processInfo.environment[@"VLAD_SHOTS"];
        if (folder.length) pictures(folder);
        CGImageRelease(light);
        printf("%d failed\n", failures);
    }
    return failures != 0;
}
