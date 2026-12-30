// Checks "Read the Screen", the colour picker and the buttons under a picture of
// the screen over pictures made here, without ever putting anything on screen,
// taking a picture of it or opening an address: the order words are read in, what
// is selected, where the card goes, what its keys do and what is left behind.
// See tools/check.sh. With VLAD_SHOTS it also draws PNGs into that folder.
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
- (VladPage *)page;
- (NSArray<VladSpot *> *)chosen;
- (BOOL)done;
- (void)took:(NSArray<VladSpot *> *)found;
- (NSCursor *)cursorAt:(NSPoint)p;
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

// ---- the order words are read in ----

static VladSpot *spot(NSString *text, CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    VladSpot *one = [VladSpot new];
    one.text = text;
    one.at = NSMakeRect(x, y, w, h);
    return one;
}

// A line of words from a place, each 8 points a letter and 6 apart, 14 tall.
static NSArray<VladSpot *> *line(NSString *words, CGFloat x, CGFloat y) {
    NSMutableArray *all = [NSMutableArray array];
    for (NSString *word in [words componentsSeparatedByString:@" "]) {
        [all addObject:spot(word, x, y, 8 * word.length, 14)];
        x += 8 * word.length + 6;
    }
    return all;
}

// Lines 18 apart.
static NSArray<VladSpot *> *lines(NSArray<NSString *> *each, CGFloat x, CGFloat y) {
    NSMutableArray *all = [NSMutableArray array];
    for (NSString *one in each) [all addObjectsFromArray:line(one, x, y)], y += 18;
    return all;
}

static VladPage *page_of(NSArray<NSArray<VladSpot *> *> *parts) {
    VladPage *page = [VladPage new];
    // Backwards and one by one: the order they come in says nothing.
    NSMutableArray *all = [NSMutableArray array];
    for (NSArray *part in parts) [all addObjectsFromArray:part];
    for (NSInteger i = (NSInteger)all.count - 1; i >= 0; i--) [page add:@[all[i]]];
    return page;
}

static BOOL reads(NSArray<VladSpot *> *words, NSString *want) {
    NSString *got = vlad_page_text(words);
    if (![got isEqualToString:want]) {
        printf("     reads “%s”, not “%s”\n", [got stringByReplacingOccurrencesOfString:@"\n" withString:@"/"].UTF8String, [want stringByReplacingOccurrencesOfString:@"\n" withString:@"/"].UTF8String);
    }
    return [got isEqualToString:want];
}

static VladSpot *word(VladPage *page, NSString *text) {
    for (VladSpot *one in page.words) if ([one.text isEqualToString:text]) return one;
    printf("     there is no “%s”\n", text.UTF8String);
    return nil;
}

static void ordering(void) {
    VladPage *one = page_of(@[lines(@[@"the smallest bat", @"weighs less than", @"a coin"], 100, 100)]);
    expect(reads(one.words, @"the smallest bat\nweighs less than\na coin"), "words go from left to right and lines from top to bottom");
    VladSpot *first = word(one, @"the"), *last = word(one, @"coin");
    expect(reads([one from:word(one, @"smallest") to:word(one, @"less")], @"smallest bat\nweighs less"), "from a word to another, all that is read between");
    expect(reads([one from:last to:first], @"the smallest bat\nweighs less than\na coin"), "whichever way it is dragged");
    expect(reads([one paragraph:word(one, @"less")], @"the smallest bat\nweighs less than\na coin"), "lines that follow each other are one paragraph");

    VladPage *two = page_of(@[lines(@[@"first paragraph here", @"and its end"], 100, 100), lines(@[@"then the second", @"one ends"], 100, 160)]);
    expect(reads(two.words, @"first paragraph here\nand its end\n\nthen the second\none ends"), "two paragraphs are copied with air between");
    expect(reads([two paragraph:word(two, @"one")], @"then the second\none ends"), "and each is one of its own");

    // A side bar beside a text, at other heights: not a line of one is mixed in the other.
    NSArray *side = @[line(@"Inbox", 20, 100), line(@"Sent", 20, 131), line(@"Drafts", 20, 162)];
    VladPage *mail = page_of([side arrayByAddingObject:lines(@[@"dear reader this is", @"the message and it", @"goes on for a while", @"until it is over", @"with a signature"], 260, 100)]);
    expect(reads(mail.words, @"Inbox\nSent\nDrafts\ndear reader this is\nthe message and it\ngoes on for a while\nuntil it is over\nwith a signature"), "a side bar is read whole, and then the text");
    expect(reads([mail from:word(mail, @"reader") to:word(mail, @"over")], @"reader this is\nthe message and it\ngoes on for a while\nuntil it is over"), "and selecting in the text takes none of the side bar");

    // A title across two columns and a foot under them.
    VladPage *paper = page_of(@[line(@"A title that goes all the way across the two columns", 100, 40),
        lines(@[@"left column starts", @"and goes down here", @"to its own end"], 100, 80), lines(@[@"right column does", @"the very same thing", @"on its own side"], 420, 80),
        line(@"the foot goes across as well under all of it", 100, 160)]);
    expect(reads(paper.words, @"A title that goes all the way across the two columns\nleft column starts\nand goes down here\nto its own end\n\nright column does\nthe very same thing\non its own side\nthe foot goes across as well under all of it"),
        "with two columns, each is read whole, between what goes across");
    expect(reads([paper from:word(paper, @"down") to:word(paper, @"does")], @"down here\nto its own end\n\nright column does") , "a drag into the other column goes by the order of reading");
    expect(reads([paper from:word(paper, @"down") to:word(paper, @"same")], @"down here the very same"), "and along one row, only what is in it");

    VladPage *window = page_of(@[line(@"File", 20, 6), line(@"Edit", 90, 6), line(@"View", 160, 6), line(@"Help", 250, 6),
        @[spot(@"Home", 20, 60, 40, 14), spot(@"Files", 20, 93, 44, 14)], lines(@[@"the content of this window", @"is read after its side", @"bar and after its menu"], 220, 60)]);
    expect(reads(window.words, @"File Edit View Help\nHome\nFiles\nthe content of this window\nis read after its side\nbar and after its menu"), "a menu goes before the side bar and the content");

    expect(reads([paper within:NSMakeRect(90, 70, 200, 60)], @"left column starts\nand goes down here\nto its own end"), "a rectangle takes the words with their middle inside");
    VladPage *twice = page_of(@[line(@"once", 100, 100)]);
    expect(![twice add:line(@"once", 101, 101)].count && twice.words.count == 1, "a word seen by two parts of the picture is one");
    VladPage *linked = page_of(@[line(@"see www.vlad.example/bats or write hola@vlad.example about main.rs", 100, 100)]);
    expect([word(linked, @"www.vlad.example/bats").link.absoluteString isEqualToString:@"https://www.vlad.example/bats"]
        && [word(linked, @"hola@vlad.example").link.absoluteString isEqualToString:@"mailto:hola@vlad.example"] && !word(linked, @"main.rs").link && !word(linked, @"see").link,
        "an address and a mail are links, and the name of a file is not");
    expect([one at:NSMakePoint(105, 105)] == first && ![one at:NSMakePoint(600, 600)] && [one near:NSMakePoint(900, 105) block:0] == word(one, @"bat"),
        "a point past the end of a line is at its last word");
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

// ---- the screen, the hand and the card ----

static NSView *view;
static void mouse(NSEventType type, NSPoint at, NSInteger clicks, NSEventModifierFlags held) {
    NSEvent *e = [NSEvent mouseEventWithType:type location:[view convertPoint:at toView:nil] modifierFlags:held timestamp:0 windowNumber:view.window.windowNumber context:nil eventNumber:0 clickCount:clicks pressure:1];
    if (type == NSEventTypeLeftMouseDown) [view mouseDown:e];
    else if (type == NSEventTypeLeftMouseDragged) [view mouseDragged:e];
    else if (type == NSEventTypeLeftMouseUp) [view mouseUp:e];
    else [view rightMouseDown:e];
}
static void clicks(NSPoint at, NSInteger n, NSEventModifierFlags held) {
    mouse(NSEventTypeLeftMouseDown, at, n, held);
    mouse(NSEventTypeLeftMouseUp, at, n, held);
}
static void click(CGFloat x, CGFloat y) { clicks(NSMakePoint(x, y), 1, 0); }
static void drag(NSPoint a, NSPoint b) {
    mouse(NSEventTypeLeftMouseDown, a, 1, 0);
    for (int i = 1; i <= 12; i++) mouse(NSEventTypeLeftMouseDragged, NSMakePoint(a.x + (b.x - a.x) * i / 12, a.y + (b.y - a.y) * i / 12), 1, 0);
    mouse(NSEventTypeLeftMouseUp, b, 1, 0);
}
// The middle of the first word of the screen that says this.
static NSPoint over_word(NSString *text) {
    for (VladSpot *one in view.page.words) if ([one.text hasPrefix:text]) return NSMakePoint(NSMidX(one.at), NSMidY(one.at));
    printf("     “%s” was not read\n", text.UTF8String);
    return NSMakePoint(-1, -1);
}
static NSString *taken(void) { return vlad_page_text(view.chosen); }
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
static BOOL over(void) { return !vlad_circle_card() && view.window.contentView != view; }

static NSPasteboard *board;
static NSString *kept;
static uint64_t kept_kind, kept_count;
static void take(void) {
    uint64_t info[7];
    uint8_t who[512], text[16384];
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
static const NSRect PICTURE = {{100, 340}, {460, 260}}, CODE = {{840, 120}, {200, 200}};
// A screen as large as the page, read to its end. The first reading on a Mac can
// take minutes, while the model is readied.
static BOOL begin(CGImageRef still) {
    view = vlad_circle_unseen(still, NSMakeSize(PAGE_W, PAGE_H), 0);
    return !still || wait_for(600, ^BOOL { return view.done; });
}

static void reading_screen(void) {
    expect(begin(light), "the whole screen is read, band by band");
    NSString *all = vlad_page_text(view.page.words);
    NSRange a = [all rangeOfString:@"Common pipistrelle"], b = [all rangeOfString:@"The smallest bat"], c = [all rangeOfString:@"hedges."], d = [all rangeOfString:@"/bats today"];
    expect(a.length && b.length && c.length && d.length && a.location < b.location && b.location < c.location && c.location < d.location, "and in the order it is written");
    NSUInteger pipistrelles = [all componentsSeparatedByString:@"pipistrelle"].count - 1, twenty = [all componentsSeparatedByString:@"twenty"].count - 1;
    expect(pipistrelles == 1 && twenty == 1, "nothing twice where two bands meet");
    expect(view.page.codes.count == 1 && [view.page.codes[0].link.absoluteString isEqualToString:@"https://vlad.example/qr"], "with its code");
    expect(!vlad_circle_card() && !view.chosen.count, "nothing is selected and there is no card");
    expect(!NSApp.keyWindow && !view.window.visible, "none of it was put on screen");
    expect([view cursorAt:over_word(@"smallest")] == NSCursor.IBeamCursor && [view cursorAt:NSMakePoint(700, 650)] == NSCursor.crosshairCursor
        && [view cursorAt:over_word(@"https://vlad.example/bats")] == NSCursor.pointingHandCursor && [view cursorAt:NSMakePoint(940, 220)] == NSCursor.pointingHandCursor,
        "the pointer is that of text over words, of a link over links and codes, and a cross elsewhere");
    vlad_circle_end();
}

// Words at the top and at the foot, and the pointer near one.
static void by_the_pointer(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:PAGE_W * 2 pixelsHigh:PAGE_H * 2 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size = NSMakeSize(PAGE_W, PAGE_H);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSColor.whiteColor set];
    NSRectFill(NSMakeRect(0, 0, PAGE_W, PAGE_H));
    NSArray *names = @[@"Morning", @"Evening"];
    const CGFloat places[] = {80, PAGE_H - 80};
    for (int i = 0; i < 2; i++) for (int n = 0; n < 5; n++) {
        [[NSString stringWithFormat:@"%@ was quiet in the harbour", names[i]] drawAtPoint:NSMakePoint(80, PAGE_H - places[i] + (n - 2) * 24) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:15]}];
    }
    [NSGraphicsContext restoreGraphicsState];
    for (int i = 0; i < 2; i++) {
        view = vlad_circle_unseen(NULL, NSMakeSize(PAGE_W, PAGE_H), 0);
        [view setValue:@(places[i]) forKey:@"near"];
        [view showStill:rep.CGImage];
        wait_for(60, ^BOOL { return view.page.words.count > 0; });
        NSString *first = vlad_page_text(view.page.words);
        expect([first containsString:names[i]] && ![first containsString:names[1 - i]] && !view.done, i ? "with the pointer at the foot, that is read first" : "with it at the top, that");
        wait_for(60, ^BOOL { return view.done; });
        NSString *all = vlad_page_text(view.page.words);
        expect([all containsString:names[1]] && [all rangeOfString:names[0]].location < [all rangeOfString:names[1]].location,
            "and at the end it is all there, in its order");
    }
    vlad_circle_end();
}

static void selecting(void) {
    uint64_t a = 0, b = 0;
    begin(light);
    drag(over_word(@"smallest"), over_word(@"insects"));
    expect([taken() hasPrefix:@"smallest bat in Europe"] && [taken() hasSuffix:@"thousand insects"], "a drag selects word by word, in the order of reading");
    NSRect around = NSZeroRect;
    for (VladSpot *one in view.chosen) around = NSUnionRect(around, one.at);
    NSRect at = [view convertRect:[view.window convertRectFromScreen:vlad_circle_card().frame] fromView:nil];
    expect(vlad_circle_card() && NSContainsRect(view.bounds, at) && !NSIntersectsRect(at, around), "the card comes beside it and does not cover it");
    expect([written().string isEqualToString:taken()] && button(@"Copy").leads && button(@"Search the Web") && button(@"Translate") && !button(@"Copy Image") && !button(@"Open Link"),
        "with its text, and what can be done with it");
    heard(VLAD_SHOT, &a, &b);
    take();
    NSString *all = taken();
    type(@"\r", 36, 0);
    take();
    expect(over() && [[board stringForType:NSPasteboardTypeString] isEqualToString:all] && kept_count == 1 && kept_kind == VLAD_TEXT && [kept isEqualToString:all], "Return copies it, into the history as well, and it is over");
    expect(heard(VLAD_SHOT, &a, &b) && a == VLAD_SHOT_DONE, "and the island is told");

    begin(light);
    clicks(over_word(@"smallest"), 1, 0);
    expect(!view.chosen.count && !vlad_circle_card(), "a click on a word selects nothing");
    clicks(over_word(@"smallest"), 2, 0);
    expect([taken() isEqualToString:@"smallest"] && vlad_circle_card(), "two clicks take the word");
    clicks(over_word(@"smallest"), 3, 0);
    expect([taken() hasPrefix:@"The smallest"] && [taken() hasSuffix:@"hedges."], "three, its paragraph");
    clicks(over_word(@"insects"), 1, NSEventModifierFlagShift);
    expect([taken() hasPrefix:@"The smallest"] && [taken() hasSuffix:@"insects"], "Shift and a click go on from where it began");
    click(700, 650);
    expect(!view.chosen.count && !vlad_circle_card() && !over(), "a click on nothing puts the selection away, and nothing else");
    type(@"a", 0, NSEventModifierFlagCommand);
    expect(vlad_circle_card() && [taken() containsString:@"Common pipistrelle"] && [taken() containsString:@"/bats today"], "Command A selects all");
    NSString *whole = taken();
    type(@"c", 8, NSEventModifierFlagCommand);
    take();
    expect(over() && [kept isEqualToString:whole], "and Command C copies it");

    begin(light);
    clicks(over_word(@"smallest"), 2, 0);
    written().selectedRange = NSMakeRange(0, 4);
    type(@"c", 8, NSEventModifierFlagCommand);
    take();
    expect(over() && [kept isEqualToString:@"smal"], "of the text of the card, only what is selected there");

    begin(light);
    clicks(over_word(@"smallest"), 3, 0);
    NSString *paragraph = taken();
    type(@"s", 1, 0);
    expect(over() && heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_SEARCH && [sent(b) isEqualToString:paragraph] && !sent(b), "S hands over the text to be searched, once");
    take();
    expect(!kept_count && !vlad_circle_opened(), "neither copies anything nor opens anything here");
}

// ---- in another language ----

// Rows of a page as "lines" makes them: a sentence over two, a list and a number.
static void piecing(void) {
    VladPage *one = page_of(@[lines(@[@"the smallest bat of", @"all weighs less than", @"a coin"], 100, 100), lines(@[@"• first thing", @"• second thing that is long", @"• third"], 100, 200), line(@"42.7", 500, 100)]);
    NSArray<VladPhrase *> *all = vlad_pieces(one.words);
    NSString *said = [[all valueForKey:@"text"] componentsJoinedByString:@"/"];
    if (all.count != 4) printf("     %s\n", said.UTF8String);
    expect([said isEqualToString:@"the smallest bat of all weighs less than a coin/• first thing/• second thing that is long/• third"], "a sentence is one over its rows, each item of a list is its own, and a number is left");
    expect(all[0].rows == 3 && fabs(all[0].pitch - 18) < 0.1 && NSEqualRects(all[0].at, NSMakeRect(100, 100, 154, 50)), "it knows its place and how far apart its rows are");
    VladPage *menu = page_of(@[lines(@[@"New", @"Open the recent files", @"Quit"], 100, 100), lines(@[@"the exam-", @"ple goes"], 400, 100)]);
    expect([[[vlad_pieces(menu.words) valueForKey:@"text"] componentsJoinedByString:@"/"] isEqualToString:@"New/Open the recent files/Quit/the example goes"], "what ended with room to go on is apart, and a word cut in two is one");

    // White on a blue button of 100, in a grey page.
    CGContextRef to = CGBitmapContextCreate(NULL, 800, 200, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(to, 0.9, 0.9, 0.9, 1);
    CGContextFillRect(to, CGRectMake(0, 0, 800, 200));
    CGContextSetRGBFillColor(to, 0, 0.2, 0.8, 1);
    CGContextFillRect(to, CGRectMake(80, 80, 200, 60));
    CGContextSetRGBFillColor(to, 1, 1, 1, 1);
    for (int i = 0; i < 5; i++) CGContextFillRect(to, CGRectMake(100 + i * 16, 100, 8, 20));
    CGImageRef still = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    VladPhrase *button = [VladPhrase new];
    button.at = NSMakeRect(50, 39, 40, 12), button.rows = 1, button.size = 10;
    vlad_piece_look(button, still, NSMakeSize(400, 100));
    expect(fabs(button.paper.blueComponent - 0.8) < 0.02 && button.paper.redComponent < 0.02 && button.ink.redComponent > 0.95, "it has the colour it is on and that of its letters");
    expect(button.room > 70 && button.room < 90, "and grows up to the edge of its button, not over it");
    button.other = @"Un botón con mucho más que decir";
    NSRect place;
    CGFloat size = vlad_piece_fit(button, &place);
    expect(size < 10 && size >= 6 && NSWidth(place) <= button.room, "what does not fit goes smaller, and never out of it");
    CGImageRelease(still);
}

static NSString *foot(void) {
    for (NSView *in in [[view valueForKey:@"_hint"] subviews]) if ([in isKindOfClass:NSTextField.class]) return ((NSTextField *)in).stringValue;
    return @"";
}
static NSView *offer(void) { return [view valueForKey:@"_offer"]; }
static NSButton *offers(NSString *label) {
    for (NSView *in in offer().subviews) if ([in isKindOfClass:NSButton.class] && [in.accessibilityLabel isEqualToString:label]) return (NSButton *)in;
    return nil;
}
static CGFloat shown(NSString *key) { return ((CALayer *)[view valueForKey:key]).opacity; }

static void translating(void) {
    uint64_t a = 0, b = 0;
    __block NSArray<NSString *> *asked;
    __block void (^tell)(NSDictionary *);
    __block int times = 0;
    vlad_translate_pretend(^NSTask *(NSArray<NSString *> *texts, void (^line)(NSDictionary *)) { asked = texts, tell = line, times++; return nil; });
    while (heard(VLAD_CIRCLE, &a, &b)) {}
    begin(light);
    clicks(over_word(@"smallest"), 3, 0);
    NSString *paragraph = taken();
    [button(@"Translate") performClick:nil];
    expect(times == 1 && asked.count == 1 && [asked[0] hasPrefix:@"The smallest bat"] && ![asked[0] containsString:@"\n"] && !over() && !vlad_circle_card(), "Translate asks for what is selected, and all stays");
    tell(@{@"from": @"en", @"to": @"es"});
    expect(![foot() containsString:@"D:"], "with the quick one there is nothing to download");
    tell(@{@"slow": @"en"});
    expect([foot() containsString:@"D: download"], "with the slow one, it says that there is a quicker one as one waits");
    expect(offer() && heard(VLAD_TONGUES, &a, &b) && a == VLAD_TONGUES_OFFERED && offers(@"Download") && offers(@"Not Now"), "the first time a card offers it, and that is told");
    BOOL inside = NSContainsRect(view.bounds, offer().frame) && !NSIntersectsRect(offer().frame, [[view valueForKey:@"_hint"] frame]);
    for (NSView *in in offer().subviews) inside = inside && NSContainsRect(offer().bounds, in.frame);
    expect(inside, "whole, and over the foot without hiding it");
    [offers(@"Not Now") performClick:nil];
    expect(!offer() && !over() && [foot() containsString:@"D: download"], "Not Now takes only the card away");
    tell(@{@"at": @0, @"text": @"El murciélago más pequeño"});
    tell(@{@"done": @YES});
    expect([foot() containsString:@"English"] && shown(@"_other") == 1 && shown(@"_dim") == 1, "its words take the place of those there were, and it says from what");
    NSPoint first = over_word(@"smallest");
    click(first.x, first.y), clicks(first, 2, 0);
    expect([written().string isEqualToString:@"El murciélago más pequeño"] && button(@"See the Original"), "selected, it is what is read now");
    type(@"t", 17, 0);
    expect(shown(@"_other") == 0 && times == 1, "T again shows the original, and asks for nothing");
    clicks(over_word(@"smallest"), 3, 0);
    expect([written().string isEqualToString:paragraph], "whose words are the ones selected then");
    type(@"t", 17, 0);
    expect(shown(@"_other") == 1 && times == 1, "and back");
    click(700, 650);
    type(@"t", 17, 0);
    expect(times == 2 && asked.count == 2 && ![asked containsObject:paragraph] && shown(@"_dim") == 0 && shown(@"_marks") == 0, "with nothing selected it is all of the screen, in its own light, but what was already");
    tell(@{@"error": @"unsupported", @"tongue": @"fr"});
    tell(@{@"done": @YES});
    expect([foot() containsString:@"French"] && [foot() containsString:@"W"] && ![foot() containsString:@"D:"], "where the Mac does not know the language it says so, and offers the web");
    expect(!heard(VLAD_CIRCLE, &a, &b), "and until then nothing has left the Mac");
    type(@"w", 13, 0);
    expect(over() && heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_BACK && sent(b).length, "where only W sends it");
    __block NSString *got_from, *got_to;
    vlad_translate_get_pretend(^(NSString *from, NSString *to) { got_from = from, got_to = to; });
    begin(light);
    type(@"d", 2, 0);
    expect(!over() && !got_from, "D does nothing with nothing to download");
    type(@"t", 17, 0);
    tell(@{@"from": @"fr", @"to": @"es"});
    tell(@{@"error": @"missing", @"tongue": @"fr"});
    tell(@{@"done": @YES});
    expect([foot() containsString:@"French"] && [foot() containsString:@"D: download"] && [foot() containsString:@"W"], "one that is not on the Mac can be downloaded, or go to the web");
    type(@"d", 2, 0);
    expect(over() && [got_from isEqualToString:@"fr"] && [got_to isEqualToString:@"es"] && !heard(VLAD_CIRCLE, &a, &b), "D asks macOS for it, with the screen out of the way");
    got_from = nil;
    begin(light);
    type(@"t", 17, 0);
    tell(@{@"from": @"fr", @"to": @"es"});
    tell(@{@"slow": @"fr"});
    expect(!offer() && !heard(VLAD_TONGUES, &a, &b) && [foot() containsString:@"D: download"], "it is not offered again, but D is still there");
    type(@"d", 2, 0);
    expect(over() && [got_from isEqualToString:@"fr"], "and does it");
    vlad_tongues(1);
    expect([got_from isEqualToString:@"en"] && [got_to isEqualToString:@"es"], "the button of the settings asks for English and Spanish");
    vlad_translate_get_pretend(nil);
    begin(light);
    type(@"t", 17, 0);
    void (^late)(NSDictionary *) = tell;
    vlad_circle_end();
    late(@{@"at": @0, @"text": @"tarde"});
    expect(over() && !heard(VLAD_CIRCLE, &a, &b), "and what comes once it is closed is for nobody");
    take();
    expect(!kept_count && !vlad_circle_opened(), "none of it copies nor opens anything");
    vlad_translate_pretend(nil);

    NSString *tongue = NSProcessInfo.processInfo.environment[@"VLAD_TONGUE"];
    if (!tongue) {
        printf("--   VLAD_TONGUE is not set: the languages were not checked\n");
        return;
    }
    vlad_tongues_pretend(tongue);
    __block uint64_t stands = 0, with = 0;
    vlad_tongues(0);
    wait_for(20, ^BOOL { return heard(VLAD_TONGUES, &stands, &with); });
    expect(stands >= VLAD_TONGUES_HERE && stands <= VLAD_TONGUES_OLD, "how the quicker one stands is told to the settings");
    vlad_tongues_pretend(@"/nowhere/vlad-tongue");
    vlad_tongues(0);
    expect(heard(VLAD_TONGUES, &a, &b) && a == VLAD_TONGUES_OLD, "and where its program does not open, that it needs a newer macOS");
    vlad_tongues_pretend(nil);
    __block NSMutableDictionary<NSNumber *, NSString *> *got = [NSMutableDictionary dictionary];
    __block NSString *from, *wrong;
    __block BOOL ended = NO;
    NSTask *(^ask)(NSArray *, BOOL) = ^NSTask *(NSArray *texts, BOOL spanish) {
        [got removeAllObjects];
        from = wrong = nil, ended = NO;
        NSTask *task = vlad_translate(tongue, texts, spanish, ^(NSDictionary *told) {
            if (!told) ended = YES;
            if (told[@"at"]) got[told[@"at"]] = [told[@"text"] lowercaseString];
            from = told[@"from"] ?: from, wrong = told[@"error"] ?: wrong;
        });
        wait_for(60, ^BOOL { return ended; });
        return task;
    };
    ask(@[@"You have three unread messages from your sister.", @"Nos vemos mañana en la oficina.", @"Cancel"], YES);
    if ([wrong isEqualToString:@"missing"]) {
        printf("--   English and Spanish are not on this Mac: left out\n");
        return;
    }
    expect(ended && [from isEqualToString:@"en"] && [got[@0] containsString:@"mensajes"] && [got[@2] hasPrefix:@"cancel"] && !got[@1], "in Spanish, what is in English is put into it, and what was in it stays");
    ask(@[@"Nos vemos mañana en la oficina."], YES);
    expect(ended && [from isEqualToString:@"es"] && [got[@0] containsString:@"tomorrow"], "and if all of it was, it goes to English");
}

static void linking(void) {
    begin(light);
    NSPoint link = over_word(@"https://vlad.example/bats");
    click(link.x, link.y);
    expect(vlad_circle_card() && [taken() isEqualToString:@"https://vlad.example/bats"] && button(@"Open Link").leads && [button(@"Open Link").after isEqualToString:@"vlad.example"],
        "a click on a link offers to open it, and says where it goes");
    moment(0.3);
    expect(!vlad_circle_opened(), "nothing opens by itself");
    type(@"o", 31, 0);
    expect(over() && [vlad_circle_opened() isEqualToString:@"https://vlad.example/bats"], "O opens it");
    begin(light);
    click(940, 220);
    expect([taken() isEqualToString:@"https://vlad.example/qr"] && [button(@"Open Link").after isEqualToString:@"vlad.example"], "and so does a click on a code");
    type(@"\r", 36, 0);
    take();
    expect([kept isEqualToString:@"https://vlad.example/qr"] && !vlad_circle_opened(), "Return copies what it holds, without opening it");
    for (NSString *mean in @[@"javascript:alert(document.cookie)", @"file:///Applications/Calculator.app", @"tel:123456"]) {
        CGImageRef bad = page(NO, mean, 2);
        begin(bad);
        click(940, 220);
        BOOL shut = vlad_circle_card() && [written().string isEqualToString:mean] && !button(@"Open Link") && button(@"Copy").leads;
        type(@"o", 31, 0);
        expect(shut && vlad_circle_card() && !vlad_circle_opened(), [NSString stringWithFormat:@"a code with “%@” can be copied and never opened", [mean componentsSeparatedByString:@":"].firstObject].UTF8String);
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

static void areas(void) {
    begin(light);
    drag(NSMakePoint(90, 130), NSMakePoint(700, 260));
    expect([taken() hasPrefix:@"The smallest bat"] && [taken() hasSuffix:@"hedges."] && vlad_circle_card(), "a drag from outside any word takes what is inside its rectangle");
    expect(button(@"Copy").leads && button(@"Search the Web") && button(@"Translate") && button(@"Copy Image"), "and offers the picture of it as well");
    drag(NSMakePoint(PICTURE.origin.x, PICTURE.origin.y), NSMakePoint(NSMaxX(PICTURE), NSMaxY(PICTURE)));
    expect(!written() && [noted() isEqualToString:@"There's no text in there"] && button(@"Copy Image").leads && !button(@"Copy") && !button(@"Search the Web"), "where there is no text it says so, and offers the picture");
    take();
    type(@"\r", 36, 0);
    expect(over() && wait_for(10, ^BOOL { take(); return kept_count > 0; }) && kept_kind == VLAD_IMAGE, "Return copies it then, and it goes into the history");
    NSBitmapImageRep *cut = [NSBitmapImageRep imageRepWithData:[board dataForType:NSPasteboardTypePNG]];
    expect(labs(cut.pixelsWide - 2 * (NSInteger)PICTURE.size.width) <= 2 && labs(cut.pixelsHigh - 2 * (NSInteger)PICTURE.size.height) <= 2, "as large as the rectangle, with all its pixels");
    look_into(cut);
    expect(near_to(dot(dots_w / 2, dots_h / 2), 0.35, 0.5, 0.75), "and in it is the page as it was, without the darkness");
    begin(light);
    drag(NSMakePoint(700, 650), NSMakePoint(703, 653));
    expect(!vlad_circle_card() && !view.chosen.count && !over(), "a tremble of the hand is a click, not a rectangle");
    vlad_circle_end();
}

// Selecting does not wait for the end of the reading.
static void hurrying(void) {
    begin(NULL);
    [view took:line(@"the first words are here", 100, 100)];
    clicks(NSMakePoint(110, 105), 2, 0);
    expect([taken() isEqualToString:@"the"] && vlad_circle_card() && !view.done, "what has been read can be selected before all of it has");
    drag(NSMakePoint(60, 80), NSMakePoint(700, 300));
    [view took:line(@"and these came later", 100, 200)];
    expect([taken() isEqualToString:@"the first words are here\nand these came later"] && [written().string isEqualToString:taken()], "and what is read later joins what is selected");
    drag(NSMakePoint(60, 320), NSMakePoint(700, 420));
    expect([noted() isEqualToString:@"Reading…"] && !button(@"Copy").enabled && button(@"Copy Image").enabled, "a rectangle with nothing read yet says it is reading, and its picture can be copied");
    type(@"s", 1, 0);
    expect(vlad_circle_card() != nil, "and a text that is not there is sent nowhere");
    type(@"\r", 36, 0);
    [view took:line(@"copied as soon as read", 100, 360)];
    take();
    expect(over() && [kept isEqualToString:@"copied as soon as read"], "Return pressed before copies it as soon as it is");
}

static void sweeping(void) {
    vlad_circle_pretend(0, 0, 0);
    begin(light);
    CALayer *lit = [view valueForKey:@"_light"];
    expect(lit.sublayers.count == 1 && wait_for(5, ^BOOL { return !lit.sublayers.count; }), "a line of light goes down it, and goes once all is read");
    vlad_circle_end();
    vlad_circle_pretend(1, 0, 0);
    begin(light);
    lit = [view valueForKey:@"_light"];
    expect(!lit.sublayers.count, "with less motion there is none");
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
    mouse(NSEventTypeRightMouseDown, NSMakePoint(300, 300), 1, 0);
    expect(over(), "and so does a right click");
    take();
    expect(!heard(VLAD_SHOT, &a, &b) && !heard(VLAD_CIRCLE, &a, &b) && !kept_count, "without a word");
    begin(light);
    clicks(over_word(@"smallest"), 2, 0);
    type(@"\x1b", 53, 0);
    expect(over(), "Esc closes it all from the card");
    begin(light);
    view = view;
    vlad_circle_end();
    vlad_circle_end();
    expect(over(), "ending twice is ending once");
}

static void voices(void) {
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        begin(light);
        expect(view.accessibilityLabel.length > 20 && [view.window.title isEqualToString:spanish ? @"Leer la pantalla" : @"Read the Screen"], spanish ? "in Spanish too" : "what can be done is said aloud");
        NSPoint link = over_word(@"https://vlad.example/bats");
        drag(NSMakePoint(link.x - 250, link.y - 8), NSMakePoint(link.x + 150, link.y + 8));
        NSArray *want = spanish ? @[@"Abrir enlace, vlad.example", @"Copiar", @"Buscar en la web", @"Traducir", @"Copiar imagen"] : @[@"Open Link, vlad.example", @"Copy", @"Search the Web", @"Translate", @"Copy Image"];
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

// The words keep the light the rest has lost: a piece of the picture on each.
static void lit(void) {
    begin(light);
    NSPoint word = over_word(@"smallest");
    BOOL found = NO;
    for (CALayer *group in [[view valueForKey:@"marks"] sublayers]) for (CALayer *one in group.sublayers) {
        if (!one.contents || ![one.mask isKindOfClass:CAShapeLayer.class]) continue;
        CGPoint in = CGPointMake(word.x - one.frame.origin.x, word.y - one.frame.origin.y);
        if (CGPathContainsPoint(((CAShapeLayer *)one.mask).path, NULL, in, false)) found = fabs(one.contentsRect.origin.y * NSHeight(view.bounds) - one.frame.origin.y) < 0.01;
    }
    expect(found, "what can be selected is lit, with the picture that is there");
    vlad_circle_end();
}

static void legible(void) {
    for (int k = 0; k < 3; k++) {
        vlad_circle_pretend(1, k == 1, k == 2);
        begin(light);
        clicks(over_word(@"smallest"), 2, 0);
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
    __weak VladPage *page_;
    @autoreleasepool {
        begin(light);
        clicks(over_word(@"smallest"), 2, 0);
        gone = view;
        window = view.window;
        card = vlad_circle_card();
        page_ = view.page;
        expect(gone && window && card && page_, "while it is on, it is all there");
        view = nil;
        vlad_circle_end();
    }
    wait_for(5, ^BOOL { return !gone && !window && !card && !page_; });
    expect(!gone && !window && !card && !page_, "once over, neither the picture, what was read, its window nor the card stay in memory");
    @autoreleasepool {
        view = vlad_circle_unseen(light, NSMakeSize(PAGE_W, PAGE_H), 0);
        gone = view;
        window = view.window;
        view = nil;
        vlad_circle_end();
    }
    expect(wait_for(30, ^BOOL { return !gone && !window; }) && !vlad_circle_card(), "nor given up while it was being read, and nothing comes later");
    BOOL shown = NO;
    for (NSWindow *one in NSApp.windows) shown = shown || one.visible;
    expect(!shown, "and nothing was ever on screen");
}

// A screen with a single pixel per point, full of small text: bands read in one
// go have to get it right.
static void plainly(void) {
    int w = 1920, h = 360;
    CGContextRef into = CGBitmapContextCreate(NULL, w, h, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(into, 0, h);
    CGContextScaleCTM(into, 1, -1);
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:into flipped:YES];
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, w, h));
    NSString *text = @"Revisa el presupuesto antes de enviarlo a la imprenta central";
    int lines = 0;
    for (CGFloat y = 20; y < h - 30; y += 20) for (int x = 0; x < 3; x++, lines++) say_at(text, 40 + x * 620, y, 13, NSFontWeightRegular, NSColor.blackColor);
    NSGraphicsContext.currentContext = before;
    CGImageRef still = CGBitmapContextCreateImage(into);
    CGContextRelease(into);
    NSCountedSet *all = [NSCountedSet set];
    for (VladSpot *one in vlad_circle_words(still, 1)) [all addObject:one.text];
    NSUInteger right = 0;
    NSArray<NSString *> *each = [text componentsSeparatedByString:@" "];
    for (NSString *word in each) right += MIN([all countForObject:word], (NSUInteger)lines);
    expect(right > each.count * (NSUInteger)lines * 0.9, "small text on a screen with a pixel per point is read right");
    CGImageRelease(still);
}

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
    wait_for(60, ^BOOL { return view.done; });
    clicks(over_word(@"before"), 3, 0);
    expect([taken() isEqualToString:all], "a line longer than a part of the picture is read whole");
    vlad_circle_end();
    CGImageRelease(still);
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

// ---- under a picture of the screen ----

@interface NSView (Hung)
- (void)found:(NSArray<VladSpot *> *)words codes:(NSArray<VladSpot *> *)codes;
- (void)leave;
- (void)gone;
- (void)copyText;
- (NSRect)body;
- (NSRect)hanging;
- (NSRect)shelfPlace;
@end

// A picture of an area, 420 by 260 points at two pixels in each.
static CGImageRef taken_of(NSString *what) CF_RETURNS_RETAINED {
    CGContextRef to = CGBitmapContextCreate(NULL, 840, 520, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(to, 0, 520);
    CGContextScaleCTM(to, 2, -2);
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:YES];
    [[NSColor colorWithSRGBRed:0.96 green:0.96 blue:0.97 alpha:1] setFill];
    NSRectFill(NSMakeRect(0, 0, 420, 260));
    NSColor *ink = [NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.14 alpha:1];
    if ([what hasPrefix:@"text"]) {
        say_at(@"Team lunch", 28, 30, 28, NSFontWeightBold, ink);
        say_at(@"Friday at 13:00, on the second floor.", 28, 86, 17, NSFontWeightRegular, ink);
        if ([what isEqualToString:@"text link"]) say_at(@"Menu at www.vlad.example/lunch", 28, 116, 17, NSFontWeightRegular, ink);
    } else if ([what hasPrefix:@"code"]) {
        CGImageRef code = code_of([what isEqualToString:@"code"] ? @"https://vlad.example/qr" : @"javascript:alert(1)");
        CGContextSetInterpolationQuality(to, kCGInterpolationNone);
        CGContextSaveGState(to);
        CGContextTranslateCTM(to, 120, 220);
        CGContextScaleCTM(to, 1, -1);
        CGContextDrawImage(to, CGRectMake(0, 0, 180, 180), code);
        CGContextRestoreGState(to);
        CGImageRelease(code);
    } else {
        [[NSColor colorWithSRGBRed:0.35 green:0.5 blue:0.75 alpha:1] setFill];
        NSRectFill(NSMakeRect(0, 0, 420, 260));
        [[NSColor colorWithSRGBRed:0.95 green:0.75 blue:0.35 alpha:1] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(160, 80, 100, 100)] fill];
    }
    NSGraphicsContext.currentContext = before;
    CGImageRef made = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return made;
}

static const NSSize HUNG_SCREEN = {900, 600};
static NSData *hung_png(CGImageRef image) { return [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}]; }

// One that hangs, built as vlad_catch does but never shown, and its flight done.
static NSView *hung(CGImageRef image, VladRest rest, NSSize notch) {
    NSView *it = vlad_catch_unseen(image, NSMakeRect(200, 200, 420, 260), HUNG_SCREEN, notch, rest);
    for (int i = 0; it && i < 4; i++) vlad_catch_pass(it, 1, NO, HUNG_SCREEN);
    return it;
}
// Given its file, and read: its buttons are there if it holds anything.
static VladMore *read_it(NSView *it, CGImageRef image, double most) {
    uint64_t one = vlad_catch_hang(it);
    vlad_catch_file(one, hung_png(image), 7);
    __block VladMore *more;
    wait_for(most, ^BOOL {
        for (NSView *sub in it.subviews) if ([sub isKindOfClass:VladMore.class]) more = (VladMore *)sub;
        return more != nil;
    });
    if (more) vlad_catch_pass(it, 2, NO, HUNG_SCREEN);
    return more;
}
// Where the picture and its black are on the screen.
static NSRect picture_at(NSView *it) { return NSOffsetRect(it.hanging, it.shelfPlace.origin.x, it.shelfPlace.origin.y); }
static NSRect black_at(NSView *it) { return NSOffsetRect(it.body, it.shelfPlace.origin.x, it.shelfPlace.origin.y); }
static BOOL going(NSView *it) { return [[it valueForKey:@"leaving"] boolValue]; }
static NSArray<NSString *> *names(VladMore *more) { return [more.buttons valueForKey:@"accessibilityLabel"]; }
static NSButton *named(VladMore *more, NSString *name) {
    for (NSButton *one in more.buttons) if ([one.accessibilityLabel hasPrefix:name]) return one;
    return nil;
}

static void hanging(void) {
    CGImageRef text = taken_of(@"text link"), plain = taken_of(@"text"), code = taken_of(@"code"), bad = taken_of(@"code bad"), none = taken_of(@"none");
    uint64_t a = 0, b = 0;
    NSSize notch = NSMakeSize(185, 32);
    NSView *it = hung(text, VLAD_NOTCH, notch);
    if (!it) {
        printf("skip what hangs: nothing here to paint it with\n");
        return;
    }
    NSRect before = picture_at(it);
    CGFloat narrow = NSHeight(it.body);
    VladMore *more = read_it(it, text, 600);
    expect([names(more) isEqualToArray:@[@"Copy Text", @"Search the Web", @"Translate on the Web", @"Open Link, vlad.example"]], "a picture with text and an address offers to copy, search, translate and open");
    BOOL inside = YES;
    for (NSButton *one in more.buttons) inside = inside && NSContainsRect(it.body, [it convertRect:one.bounds fromView:one]) && !NSIntersectsRect(it.hanging, [it convertRect:one.bounds fromView:one]);
    expect(inside && NSHeight(it.body) > narrow + 60, "its buttons go under it, inside the black that holds it, which grows for them");
    expect(NSEqualRects(picture_at(it), before), "and the picture does not move");
    expect([[it valueForKey:@"stays"] doubleValue] >= 6, "and there is as long again to use them");
    expect([more.text containsString:@"Friday at 13:00"] && [more.text hasPrefix:@"Team lunch"], "its text is as it is read");
    expect(!vlad_circle_opened(), "nothing opens by itself");
    BOOL whole = YES;
    for (NSButton *one in more.buttons) {
        NSString *words = [one valueForKey:@"words"];
        CGFloat w = [words sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold]}].width;
        if (w > NSWidth(one.frame) - 4) printf("     “%s” does not fit\n", words.UTF8String), whole = NO;
    }
    expect(whole, "and none of its words are cut");
    NSArray *custom = it.accessibilityCustomActions;
    expect(custom.count == 5 && [[custom[0] name] isEqualToString:@"Edit"] && [[custom[4] name] isEqualToString:@"Open Link, vlad.example"], "VoiceOver has all of it as actions of the picture");
    take();
    heard(VLAD_CIRCLE, &a, &b);
    [named(more, @"Copy") performClick:nil];
    take();
    expect([[board stringForType:NSPasteboardTypeString] isEqualToString:more.text] && kept_kind == VLAD_TEXT && [kept isEqualToString:more.text]
        && [named(more, @"Copied") isEqualTo:more.buttons[0]] && !going(it), "Copy Text puts it on the clipboard and in the history, says so, and the picture stays");
    [named(more, @"Search") performClick:nil];
    expect(heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_SEARCH && [sent(b) isEqualToString:more.text] && going(it), "Search hands over the text, and the picture goes in");
    [it gone];

    it = hung(text, VLAD_NOTCH, notch);
    more = read_it(it, text, 600);
    [named(more, @"Translate") performClick:nil];
    expect(heard(VLAD_CIRCLE, &a, &b) && a == VLAD_CIRCLE_BACK && [sent(b) isEqualToString:more.text], "and so does Translate");
    [it gone];
    it = hung(text, VLAD_NOTCH, notch);
    more = read_it(it, text, 600);
    [named(more, @"Open") performClick:nil];
    expect([vlad_circle_opened() isEqualToString:@"https://www.vlad.example/lunch"] && going(it), "Open Link goes where it says");
    [it gone];

    it = hung(code, VLAD_NOTCH, notch);
    more = read_it(it, code, 600);
    expect([names(more) isEqualToArray:@[@"Copy Code", @"Open Link, vlad.example"]] && [[named(more, @"Open") valueForKey:@"symbol"] isEqualToString:@"qrcode"], "a code is copied or opened, with where it goes in view");
    [it gone];
    it = hung(bad, VLAD_NOTCH, notch);
    more = read_it(it, bad, 600);
    expect([names(more) isEqualToArray:@[@"Copy Code"]] && !more.link && NSHeight(more.frame) < 40, "one that does not lead to a safe place is only copied");
    [it gone];

    it = hung(none, VLAD_NOTCH, notch);
    before = black_at(it);
    expect(!read_it(it, none, 3) && NSEqualRects(black_at(it), before), "with nothing to say, it hangs as it did");
    [it gone];

    vlad_tongue(1);
    it = hung(text, VLAD_NOTCH, notch);
    more = read_it(it, text, 600);
    expect([names(more) isEqualToArray:@[@"Copiar texto", @"Buscar en la web", @"Traducir en la web", @"Abrir enlace, vlad.example"]], "in Spanish too");
    BOOL fits = YES;
    for (NSButton *one in more.buttons) fits = fits && [[one valueForKey:@"words"] sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold]}].width <= NSWidth(one.frame) - 4;
    expect(fits, "with its words whole");
    [it gone];
    vlad_tongue(0);

    // Gone before it was read, or never held: nothing comes.
    it = hung(text, VLAD_NOTCH, notch);
    uint64_t one = vlad_catch_hang(it);
    vlad_catch_file(one, hung_png(text), 7);
    [it gone];
    moment(1);
    BOOL late = NO;
    for (NSView *sub in it.subviews) late = late || [sub isKindOfClass:VladMore.class];
    expect(!late, "one that has gone gets nothing, however late it was read");

    __weak NSView *gone;
    __weak VladMore *buttons;
    @autoreleasepool {
        it = hung(plain, VLAD_NOTCH, notch);
        more = read_it(it, plain, 600);
        expect([names(more) isEqualToArray:@[@"Copy Text", @"Search the Web", @"Translate on the Web"]], "text with no address has no link to open");
        gone = it;
        buttons = more;
        [it gone];
        it = nil;
        more = nil;
    }
    expect(wait_for(5, ^BOOL { return !gone && !buttons; }), "once gone, neither it nor what was read stays in memory");
    CGImageRelease(text);
    CGImageRelease(plain);
    CGImageRelease(code);
    CGImageRelease(bad);
    CGImageRelease(none);
}

// The black and the picture as the card paints them, at two pixels in a point,
// over a page, and what is on the view over them.
static void hung_picture(NSString *folder, NSString *name, NSView *it, VladRest rest, NSSize notch) {
    NSSize s = HUNG_SCREEN;
    [it setValue:@2 forKey:@"scale"];
    NSData *bgra = vlad_catch_pass(it, 0, NO, NSMakeSize(s.width * 2, s.height * 2));
    NSBitmapImageRep *out = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:s.width * 2 pixelsHigh:580 bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *to = [NSGraphicsContext graphicsContextWithBitmapImageRep:out];
    NSGraphicsContext.currentContext = to;
    CGContextRef on = to.CGContext;
    [[NSColor colorWithSRGBRed:0.62 green:0.7 blue:0.8 alpha:1] setFill];
    NSRectFill(NSMakeRect(0, 0, s.width * 2, 580));
    CGDataProviderRef from = CGDataProviderCreateWithCFData((__bridge CFDataRef)bgra);
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef painted = CGImageCreate(s.width * 2, s.height * 2, 8, 32, s.width * 2 * 4, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst, from, NULL, false, kCGRenderingIntentDefault);
    CGContextDrawImage(on, CGRectMake(0, 580 - s.height * 2, s.width * 2, s.height * 2), painted);
    CGImageRelease(painted);
    CGColorSpaceRelease(colours);
    CGDataProviderRelease(from);
    // Only a notch is drawn where there is one: it is the hardware.
    if (notch.height && (rest == VLAD_NOTCH || rest == VLAD_PILL)) {
        [NSColor.blackColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect((s.width - notch.width), 580 - notch.height * 2, notch.width * 2, notch.height * 2 + 16) xRadius:16 yRadius:16] fill];
    }
    for (NSView *sub in it.subviews) {
        if (![sub isKindOfClass:VladMore.class]) continue;
        sub.hidden = NO;
        NSRect shelf = it.shelfPlace, at = NSOffsetRect(sub.frame, shelf.origin.x, shelf.origin.y);
        NSBitmapImageRep *seen = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:NSWidth(sub.bounds) * 2 pixelsHigh:NSHeight(sub.bounds) * 2
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        seen.size = sub.bounds.size;
        [sub cacheDisplayInRect:sub.bounds toBitmapImageRep:seen];
        CGContextDrawImage(on, CGRectMake(at.origin.x * 2, 580 - NSMaxY(at) * 2, at.size.width * 2, at.size.height * 2), seen.CGImage);
    }
    [to flushGraphics];
    NSGraphicsContext.currentContext = nil;
    [[out representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[NSString stringWithFormat:@"%@/%@.png", folder, name] atomically:YES];
}

static void hung_pictures(NSString *folder) {
    NSArray *kinds = @[@"text", @"text link", @"code", @"none"];
    struct { const char *name; VladRest rest; NSSize notch; } rests[] = {{"notch", VLAD_NOTCH, {185, 32}}, {"bare", VLAD_BARE, {184, 25}}, {"pill", VLAD_PILL, {185, 32}}, {"pill-flat", VLAD_PILL, {0, 0}}};
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        for (int r = 0; r < 4; r++) {
            for (NSString *kind in kinds) {
                if (r && ![kind isEqualToString:@"text link"]) continue;
                CGImageRef image = taken_of(kind);
                NSView *it = hung(image, rests[r].rest, rests[r].notch);
                if (it) {
                    read_it(it, image, [kind isEqualToString:@"none"] ? 3 : 60);
                    hung_picture(folder, [NSString stringWithFormat:@"hung-%s-%@-%s", rests[r].name, [kind stringByReplacingOccurrencesOfString:@" " withString:@"-"], spanish ? "es" : "en"], it, rests[r].rest, rests[r].notch);
                    [it gone];
                }
                CGImageRelease(image);
            }
        }
    }
    vlad_tongue(0);
}

// A screen with a side bar, two columns and a footer.
static CGImageRef window_of(BOOL dark) CF_RETURNS_RETAINED {
    CGContextRef to = CGBitmapContextCreate(NULL, PAGE_W * 2, PAGE_H * 2, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextTranslateCTM(to, 0, PAGE_H * 2);
    CGContextScaleCTM(to, 2, -2);
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:YES];
    NSColor *back = dark ? [NSColor colorWithSRGBRed:0.09 green:0.1 blue:0.12 alpha:1] : NSColor.whiteColor;
    NSColor *ink = dark ? [NSColor colorWithSRGBRed:0.92 green:0.93 blue:0.95 alpha:1] : [NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.14 alpha:1];
    [back setFill];
    NSRectFill(NSMakeRect(0, 0, PAGE_W, PAGE_H));
    [[ink colorWithAlphaComponent:0.06] setFill];
    NSRectFillUsingOperation(NSMakeRect(0, 0, 200, PAGE_H), NSCompositingOperationSourceOver);
    NSArray *side = @[@"Inbox", @"Sent", @"Drafts", @"Archive", @"Invoices"];
    for (NSUInteger i = 0; i < side.count; i++) say_at(side[i], 28, 80 + 34 * i, 15, NSFontWeightMedium, ink);
    say_at(@"Quarterly report", 240, 60, 26, NSFontWeightBold, ink);
    NSArray *left = @[@"Sales grew again this quarter,", @"mostly thanks to the new plan", @"for small teams. Write to us at", @"sales@vlad.example with any", @"question about the figures."];
    NSArray *right = @[@"Costs stayed flat, and the team", @"shipped two releases ahead of", @"time. The full numbers are at", @"vlad.example/q4 for members of", @"the company only."];
    for (NSUInteger i = 0; i < left.count; i++) say_at(left[i], 240, 130 + 24 * i, 15, NSFontWeightRegular, ink);
    for (NSUInteger i = 0; i < right.count; i++) say_at(right[i], 640, 130 + 24 * i, 15, NSFontWeightRegular, ink);
    say_at(@"Updated today at 9:41", 240, 700, 12, NSFontWeightRegular, ink);
    NSGraphicsContext.currentContext = before;
    CGImageRef made = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return made;
}

static void columns(void) {
    CGImageRef still = window_of(NO);
    begin(still);
    NSString *all = vlad_page_text(view.page.words);
    NSRange side = [all rangeOfString:@"Invoices"], left = [all rangeOfString:@"Sales grew"], end = [all rangeOfString:@"about the figures."], right = [all rangeOfString:@"Costs stayed"];
    expect(side.length && left.length && end.length && right.length && side.location < left.location && left.location < end.location && end.location < right.location,
        "on a screen that was read, the side bar and each column are read whole");
    expect([all containsString:@"Updated today at 9:41"], "and so is a small line on its own at the foot");
    drag(over_word(@"Sales"), over_word(@"figures"));
    expect([taken() hasPrefix:@"Sales grew"] && [taken() hasSuffix:@"about the figures."] && ![taken() containsString:@"Costs"] && ![taken() containsString:@"Sent"],
        "and a drag down a column takes nothing of the others");
    vlad_circle_end();
    CGImageRelease(still);
}

static void pictures(NSString *folder) {
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    CGImageRef night = page(YES, @"https://vlad.example/qr", 2), mail = window_of(NO);
    for (int spanish = 0; spanish < 2; spanish++) {
        NSString *in = spanish ? @"es" : @"en";
        vlad_tongue(spanish);
        for (int dark = 0; dark < 2; dark++) {
            NSString *(^called)(NSString *) = ^(NSString *what) { return [NSString stringWithFormat:@"%@-%@-%@", what, dark ? @"dark" : @"light", in]; };
            CGImageRef still = dark ? night : light;
            // The light half way down, with what it has passed.
            vlad_circle_pretend(0, 0, 0);
            begin(still);
            CALayer *lit = [view valueForKey:@"_light"], *line_ = lit.sublayers.firstObject;
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [line_ removeAllAnimations];
            line_.opacity = 1;
            line_.frame = CGRectMake(0, 250 - 130, PAGE_W, 130);
            [CATransaction commit];
            picture(folder, called(@"sweep"));
            vlad_circle_pretend(1, 0, 0);
            begin(still);
            picture(folder, called(@"read"));
            clicks(over_word(@"smallest"), 3, 0);
            picture(folder, called(@"paragraph"));
            NSPoint link = over_word(@"https://vlad.example/bats");
            click(link.x, link.y);
            picture(folder, called(@"link"));
            click(940, 220);
            picture(folder, called(@"code"));
            drag(NSMakePoint(80, 320), NSMakePoint(600, 620));
            picture(folder, called(@"area"));
            NSString *tongue = NSProcessInfo.processInfo.environment[@"VLAD_TONGUE"];
            if (!tongue || !spanish) continue;
            __block BOOL done = NO;
            vlad_translate_pretend(^NSTask *(NSArray<NSString *> *texts, void (^line)(NSDictionary *)) {
                vlad_translate_pretend(nil);
                return vlad_translate(tongue, texts, YES, ^(NSDictionary *told) { line(told); done = done || !told; });
            });
            begin(still);
            type(@"t", 17, 0);
            wait_for(60, ^BOOL { return done; });
            picture(folder, called(@"translated"));
            vlad_tongues_pretend(nil);
            [view performSelector:@selector(quicker)];
            picture(folder, called(@"offer"));
        }
        begin(mail);
        drag(over_word(@"thanks"), over_word(@"figures"));
        picture(folder, [@"columns-" stringByAppendingString:in]);
        type(@"a", 0, NSEventModifierFlagCommand);
        picture(folder, [@"all-" stringByAppendingString:in]);
        vlad_circle_pretend(1, 1, 1);
        begin(light);
        clicks(over_word(@"smallest"), 3, 0);
        type(@"\t", 48, 0);
        picture(folder, [@"contrast-light-" stringByAppendingString:in]);
        vlad_circle_pretend(1, 0, 0);
    }
    vlad_circle_end();
    vlad_tongue(0);
    CGImageRelease(night);
    CGImageRelease(mail);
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
        ordering();
        places();
        addresses();
        languages();
        colours();
        light = page(NO, @"https://vlad.example/qr", 2);
        reading();
        reading_screen();
        columns();
        by_the_pointer();
        selecting();
        piecing();
        translating();
        linking();
        areas();
        hurrying();
        plainly();
        across();
        sweeping();
        leaving();
        voices();
        lit();
        legible();
        leaks();
        hanging();
        NSString *folder = NSProcessInfo.processInfo.environment[@"VLAD_SHOTS"];
        if (folder.length) pictures(folder), hung_pictures(folder);
        CGImageRelease(light);
        printf("%d failed\n", failures);
    }
    return failures != 0;
}
