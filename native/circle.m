// Circle to search: a line is drawn by hand around anything on the screen, what
// is inside is read on this Mac, and a card beside it says what can be done with
// it. The picture is taken before there is anything of Vlad's on the screen, and
// it stays under the line: what is circled is what is read. Nothing leaves the
// Mac but the text, and only on Search or Translate: see circle.blood.
#import "vlad.h"
#import <NaturalLanguage/NaturalLanguage.h>
#import <Vision/Vision.h>

// Between what was taken and the card, and between the card and the edges.
enum { GAP = 14, EDGE = 10 };
// The card: its width, its air, a button, what is between two, and its text.
enum { CARD_W = 432, PAD = 14, ROW = 34, BETWEEN = 8, LINES = 5, WORDS = 13 };
// How slight the darkness is, and how thick the line and what sets it apart.
static const CGFloat DIM = 0.3, LINE = 4.5, HALO = 8.5;
// Read sooner than this, the card comes with its text already in it.
static const double PATIENCE = 0.15;
// Slower, it is the first reading, which readies the model: see carry.blood.
static const double SLOW = 2;

static int circle_calm = -1, circle_solid = -1, circle_strong = -1;
// For the checks: nothing is put on screen, opened or flown.
static BOOL circle_unseen;
static NSURL *circle_opened;

void vlad_circle_pretend(int calm, int solid, int strong) {
    circle_calm = calm;
    circle_solid = solid;
    circle_strong = strong;
}
static BOOL circle_still(void) { return circle_calm >= 0 ? circle_calm : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }
static BOOL circle_plain(void) { return circle_solid >= 0 ? circle_solid : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency; }
static BOOL circle_sharp(void) { return circle_strong >= 0 ? circle_strong : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast; }

static NSColor *circle_white(CGFloat alpha) { return [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:alpha]; }
static NSColor *circle_ink(CGFloat alpha) {
    VladSkin skin = vlad_skin_now();
    return [NSColor colorWithSRGBRed:skin.red green:skin.green blue:skin.blue alpha:alpha];
}

static void circle_after(double seconds, void (^what)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), what);
}

// ---- reading ----

@implementation VladSpot
@end

// Vision counts from the bottom, in parts of the whole.
static VladSpot *circle_word(NSString *text, CGRect part, NSInteger line, CGImageRef image) {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    VladSpot *one = [VladSpot new];
    one.text = text;
    one.line = line;
    one.at = NSMakeRect(part.origin.x * w, (1 - CGRectGetMaxY(part)) * h, part.size.width * w, part.size.height * h);
    return one;
}

// Of a picture much larger than this the small letters are lost: a big screen
// is read at a point per pixel, which is enough.
enum { SIDE = 3000 };
static CGImageRef circle_smaller(CGImageRef image) CF_RETURNS_RETAINED {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image), k = SIDE / MAX(w, h);
    if (k >= 1) return CGImageRetain(image);
    CGContextRef to = CGBitmapContextCreate(NULL, w * k, h * k, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return CGImageRetain(image);
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextDrawImage(to, CGRectMake(0, 0, CGBitmapContextGetWidth(to), CGBitmapContextGetHeight(to)), image);
    CGImageRef small = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return small ?: CGImageRetain(image);
}

// Read like "vlad_ocr" in menu.m, which only gives whole lines.
NSArray<VladSpot *> *vlad_words_in(CGImageRef image) {
    if (!image) return nil;
    VNRecognizeTextRequest *read = [[VNRecognizeTextRequest alloc] init];
    read.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    read.recognitionLanguages = @[@"es-ES", @"en-US"];
    read.usesLanguageCorrection = YES;
    BOOL done = NO;
    CGImageRef small = circle_smaller(image);
    for (int i = 0; i < 2 && !done; i++) done = [[[VNImageRequestHandler alloc] initWithCGImage:small options:@{}] performRequests:@[read] error:nil];
    CGImageRelease(small);
    if (!done) return nil;
    NSMutableArray<VladSpot *> *words = [NSMutableArray array];
    NSCharacterSet *blank = NSCharacterSet.whitespaceCharacterSet;
    NSInteger line = 0;
    for (VNRecognizedTextObservation *seen in read.results) {
        VNRecognizedText *said = [seen topCandidates:1].firstObject;
        NSString *all = said.string;
        NSUInteger at = 0;
        while (at < all.length) {
            NSUInteger end = at;
            while (end < all.length && ![blank characterIsMember:[all characterAtIndex:end]]) end++;
            if (end > at) {
                NSRange where = NSMakeRange(at, end - at);
                VNRectangleObservation *box = [said boundingBoxForRange:where error:nil];
                [words addObject:circle_word([all substringWithRange:where], box ? box.boundingBox : seen.boundingBox, line, image)];
            }
            at = end + 1;
        }
        line++;
    }
    return words;
}

NSArray<VladSpot *> *vlad_codes_in(CGImageRef image) {
    if (!image) return nil;
    VNDetectBarcodesRequest *look = [[VNDetectBarcodesRequest alloc] init];
    look.symbologies = @[VNBarcodeSymbologyQR];
    if (![[[VNImageRequestHandler alloc] initWithCGImage:image options:@{}] performRequests:@[look] error:nil]) return nil;
    NSMutableArray<VladSpot *> *codes = [NSMutableArray array];
    for (VNBarcodeObservation *seen in look.results) {
        if (!seen.payloadStringValue.length) continue;
        // Each is a line of its own, apart from those of the text.
        VladSpot *one = circle_word(seen.payloadStringValue, seen.boundingBox, -1 - (NSInteger)codes.count, image);
        one.code = YES;
        [codes addObject:one];
    }
    return codes;
}

// ---- what was drawn, and what it takes ----

static NSRect circle_bounds(const NSPoint *p, size_t n) {
    if (!n) return NSZeroRect;
    CGFloat l = p[0].x, r = l, t = p[0].y, b = t;
    for (size_t i = 1; i < n; i++) {
        l = MIN(l, p[i].x), r = MAX(r, p[i].x);
        t = MIN(t, p[i].y), b = MAX(b, p[i].y);
    }
    return NSMakeRect(l, t, r - l, b - t);
}

// How thick a drawing is across the way it goes: next to nothing along a line of
// text, however it goes, and there and back as well.
static CGFloat circle_thickness(const NSPoint *p, size_t n) {
    double x = 0, y = 0, xx = 0, xy = 0, yy = 0;
    for (size_t i = 0; i < n; i++) x += p[i].x / n, y += p[i].y / n;
    for (size_t i = 0; i < n; i++) xx += (p[i].x - x) * (p[i].x - x), xy += (p[i].x - x) * (p[i].y - y), yy += (p[i].y - y) * (p[i].y - y);
    double way = atan2(2 * xy, xx - yy) / 2, least = INFINITY, most = -INFINITY;
    for (size_t i = 0; i < n; i++) {
        double across = (p[i].y - y) * cos(way) - (p[i].x - x) * sin(way);
        least = MIN(least, across), most = MAX(most, across);
    }
    return most - least;
}

VladTrace vlad_trace_of(const NSPoint *p, size_t n) {
    NSRect all = circle_bounds(p, n);
    if (hypot(all.size.width, all.size.height) < 6) return VLAD_CLICKED;
    double path = 0;
    for (size_t i = 1; i < n; i++) path += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y);
    // Flatter than a quarter of a circle, or thinner than a line of text.
    if (hypot(p[n - 1].x - p[0].x, p[n - 1].y - p[0].y) > 0.9 * path || circle_thickness(p, n) < 8) return VLAD_ALONG;
    return VLAD_AROUND;
}

// Letting go closes it. Where it crosses itself, both sides are inside, and so
// is what it goes around twice.
BOOL vlad_inside(const NSPoint *p, size_t n, NSPoint at) {
    int turns = 0;
    for (size_t i = 0; i < n; i++) {
        NSPoint a = p[i], b = p[(i + 1) % n];
        double side = (b.x - a.x) * (at.y - a.y) - (at.x - a.x) * (b.y - a.y);
        if (a.y <= at.y && b.y > at.y && side > 0) turns++;
        else if (a.y > at.y && b.y <= at.y && side < 0) turns--;
    }
    return turns != 0;
}

static NSRect circle_whole(NSArray<VladSpot *> *words) {
    NSRect all = NSZeroRect;
    for (VladSpot *one in words) all = NSUnionRect(all, one.at);
    return all;
}

static NSArray<VladSpot *> *circle_line(NSArray<VladSpot *> *words, NSInteger line) {
    return [words filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) { return one.line == line; }]];
}

static BOOL circle_crosses(const NSPoint *p, size_t n, NSRect r) {
    for (size_t i = 0; i < n; i++) {
        if (NSPointInRect(p[i], r)) return YES;
        if (!i) continue;
        // A quick hand leaves its points far apart.
        double x = p[i].x - p[i - 1].x, y = p[i].y - p[i - 1].y, from = 0, to = 1;
        double way[] = {-x, x, -y, y}, room[] = {p[i - 1].x - NSMinX(r), NSMaxX(r) - p[i - 1].x, p[i - 1].y - NSMinY(r), NSMaxY(r) - p[i - 1].y};
        for (int k = 0; k < 4; k++) {
            if (way[k] == 0) { if (room[k] < 0) to = -1; }
            else if (way[k] < 0) from = MAX(from, room[k] / way[k]);
            else to = MIN(to, room[k] / way[k]);
        }
        if (from <= to) return YES;
    }
    return NO;
}

// A click takes the line under it, a drag those it crosses and a loop the words
// with their middle inside. A code counts as a line and as a word.
NSArray<VladSpot *> *vlad_taken(NSArray<VladSpot *> *words, const NSPoint *p, size_t n) {
    if (!n || !words.count) return @[];
    VladTrace what = vlad_trace_of(p, n);
    NSMutableArray<VladSpot *> *taken = [NSMutableArray array];
    if (what == VLAD_AROUND) {
        for (VladSpot *one in words) if (vlad_inside(p, n, NSMakePoint(NSMidX(one.at), NSMidY(one.at)))) [taken addObject:one];
        return taken;
    }
    NSMutableOrderedSet<NSNumber *> *lines = [NSMutableOrderedSet orderedSet];
    for (VladSpot *one in words) [lines addObject:@(one.line)];
    NSArray<VladSpot *> *nearest;
    CGFloat least = INFINITY;
    for (NSNumber *line in lines) {
        NSArray<VladSpot *> *each = circle_line(words, line.integerValue);
        NSRect r = circle_whole(each);
        if (what == VLAD_ALONG) {
            // Its edges do not count: the hand goes by the lines beside it.
            if (circle_crosses(p, n, NSInsetRect(r, 0, r.size.height * 0.2))) [taken addObjectsFromArray:each];
            continue;
        }
        // Between two lines, the one closer to the pointer.
        CGFloat off = fabs(p[0].y - NSMidY(r));
        if (NSPointInRect(p[0], NSInsetRect(r, -5, -5)) && off < least) nearest = each, least = off;
    }
    return what == VLAD_CLICKED ? nearest ?: @[] : taken;
}

// The words of a line together and each line on its own. Codes say what they
// hold only when there is no text with them.
NSString *vlad_said_by(NSArray<VladSpot *> *words) {
    NSMutableString *text = [NSMutableString string], *codes = [NSMutableString string];
    NSInteger line = 0;
    for (VladSpot *one in words) {
        if (one.code) {
            [codes appendFormat:@"%@%@", codes.length ? @"\n" : @"", one.text];
            continue;
        }
        if (text.length) [text appendString:one.line == line ? @" " : @"\n"];
        [text appendString:one.text];
        line = one.line;
    }
    return text.length ? text : codes;
}

// ---- addresses ----

// The same as SITES in launch.blood: "main.rs" is a file, whatever its ending.
static NSArray<NSString *> *circle_sites(void) {
    return @[@"com", @"org", @"net", @"edu", @"gov", @"io", @"dev", @"co", @"me", @"tv", @"info", @"tech", @"online", @"store",
        @"cloud", @"blog", @"news", @"xyz", @"site", @"cl", @"ar", @"mx", @"es", @"pe", @"uy", @"br", @"uk", @"us"];
}

// The system finds no address in "vlad.dev", nor in others of these.
static NSURL *circle_bare_link(NSString *text) {
    NSString *shape = [NSString stringWithFormat:@"(?<![\\w@./:-])(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\\.)+(?:%@)(?:[/?#][^\\s<>\"“”»]*[^\\s<>\"“”».,;:!?)\\]}'])?(?![\\w@-]|\\.\\w)", [circle_sites() componentsJoinedByString:@"|"]];
    NSRange at = [text rangeOfString:shape options:NSRegularExpressionSearch | NSCaseInsensitiveSearch];
    return at.length ? vlad_address([@"https://" stringByAppendingString:[text substringWithRange:at]]) : nil;
}

NSURL *vlad_link_in(NSString *text) {
    if (!text.length) return nil;
    NSDataDetector *look = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
    for (NSTextCheckingResult *seen in [look matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSURL *url = vlad_address(seen.URL.absoluteString ?: @"");
        if (!url) continue;
        NSString *written = [text substringWithRange:seen.range].lowercaseString;
        if ([url.scheme.lowercaseString isEqualToString:@"mailto"] || [written hasPrefix:@"http"]) return url;
        // Written without "http": only what ends like a site, and safely.
        if (![written hasPrefix:@"www."] && ![circle_sites() containsObject:url.host.pathExtension.lowercaseString ?: @""]) continue;
        NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        parts.scheme = @"https";
        return vlad_address(parts.URL.absoluteString ?: @"");
    }
    return circle_bare_link(text);
}

// Where it really goes, whatever is written before an "@".
NSString *vlad_host_of(NSURL *url) {
    if ([url.scheme.lowercaseString isEqualToString:@"mailto"]) {
        NSString *to = [url.absoluteString substringFromIndex:7];
        return [to componentsSeparatedByString:@"?"].firstObject.stringByRemovingPercentEncoding ?: to;
    }
    NSString *host = url.host ?: @"";
    return [host.lowercaseString hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
}

// Whether a text is already in one of the two languages. A few words say little
// and many languages share them: it has to be a likely one of all there are, and
// then the likelier of these two.
BOOL vlad_reads_as(NSString *text, BOOL spanish) {
    NLLanguage it = spanish ? NLLanguageSpanish : NLLanguageEnglish;
    NLLanguageRecognizer *look = [NLLanguageRecognizer new];
    [look processString:text];
    if ([look languageHypothesesWithMaximum:10][it].doubleValue < 0.1) return NO;
    [look reset];
    look.languageHints = @{NLLanguageSpanish: @0.4, NLLanguageEnglish: @0.4};
    [look processString:text];
    return [look.dominantLanguage isEqualToString:it];
}

// ---- where the card goes ----

static CGFloat circle_within(CGFloat x, CGFloat least, CGFloat most) { return MAX(least, MIN(x, most)); }

// Under what was taken, over it, to its right or to its left: the first with
// room for it at its tallest, so that it does not change sides as it grows.
// Where there is no room at all it covers as little as it can.
NSRect vlad_circle_place(NSRect around, NSSize card, CGFloat most, NSRect room) {
    CGFloat w = card.width, h = card.height;
    CGFloat x = circle_within(NSMidX(around) - w / 2, NSMinX(room), NSMaxX(room) - w);
    CGFloat y = circle_within(NSMidY(around) - h / 2, NSMinY(room), NSMaxY(room) - h);
    NSRect tries[] = {
        // Of something behind the notch, it stays clear of it.
        NSMakeRect(x, MAX(NSMaxY(around) + GAP, NSMinY(room)), w, h), NSMakeRect(x, MIN(NSMinY(around) - GAP, NSMaxY(room)) - h, w, h),
        NSMakeRect(NSMaxX(around) + GAP, y, w, h), NSMakeRect(NSMinX(around) - GAP - w, y, w, h),
    };
    for (int pass = 0; pass < 2; pass++) {
        CGFloat tall = pass ? h : MAX(most, h);
        BOOL fits[] = {
            NSMaxY(around) + GAP + tall <= NSMaxY(room), NSMinY(around) - GAP - tall >= NSMinY(room),
            NSMaxX(around) + GAP + w <= NSMaxX(room) && tall <= room.size.height, NSMinX(around) - GAP - w >= NSMinX(room) && tall <= room.size.height,
        };
        for (int i = 0; i < 4; i++) if (fits[i]) return NSMakeRect(round(tries[i].origin.x), round(tries[i].origin.y), w, h);
    }
    NSRect best = NSZeroRect;
    CGFloat least = INFINITY;
    for (int i = 0; i < 4; i++) {
        NSRect r = NSMakeRect(circle_within(tries[i].origin.x, NSMinX(room), NSMaxX(room) - w), circle_within(tries[i].origin.y, NSMinY(room), NSMaxY(room) - h), w, h);
        NSRect over = NSIntersectionRect(r, around);
        if (over.size.width * over.size.height < least) best = r, least = over.size.width * over.size.height;
    }
    return NSMakeRect(round(best.origin.x), round(best.origin.y), w, h);
}

// ---- the line ----

static NSPoint circle_middle(NSPoint a, NSPoint b) { return NSMakePoint((a.x + b.x) / 2, (a.y + b.y) / 2); }

// Through the middle of every two points, each of which only pulls at it: the
// trembling of the hand goes. This is the part of it from one of them on, up to
// the last one if that is where the pointer is.
static CGPathRef circle_piece(const NSPoint *p, size_t from, size_t n, BOOL pointer) CF_RETURNS_RETAINED {
    CGMutablePathRef path = CGPathCreateMutable();
    NSPoint at = from ? circle_middle(p[from - 1], p[from]) : p[0];
    CGPathMoveToPoint(path, NULL, at.x, at.y);
    for (size_t i = from + 1; i < n; i++) {
        at = circle_middle(p[i - 1], p[i]);
        CGPathAddQuadCurveToPoint(path, NULL, p[i - 1].x, p[i - 1].y, at.x, at.y);
    }
    if (pointer) CGPathAddLineToPoint(path, NULL, p[n - 1].x, p[n - 1].y);
    return path;
}

// All of it, closed.
static CGPathRef circle_loop(const NSPoint *p, size_t n) CF_RETURNS_RETAINED {
    CGMutablePathRef path = CGPathCreateMutable();
    NSPoint at = circle_middle(p[n - 1], p[0]);
    CGPathMoveToPoint(path, NULL, at.x, at.y);
    for (size_t i = 0; i < n; i++) {
        at = circle_middle(p[i], p[(i + 1) % n]);
        CGPathAddQuadCurveToPoint(path, NULL, p[i].x, p[i].y, at.x, at.y);
    }
    CGPathCloseSubpath(path);
    return path;
}

// ---- the card ----

typedef enum { CARD_READING, CARD_TEXT, CARD_NOTHING, CARD_UNREADABLE } VladCardState;
enum { DO_COPY = 1, DO_SEARCH, DO_TRANSLATE, DO_IMAGE, DO_OPEN };

// One thing that can be done: its symbol, what it is and its key.
@interface VladCircleDo : NSButton
@property (copy) NSString *symbol, *words, *after, *cap;
@property (nonatomic) BOOL leads;
@end

@implementation VladCircleDo {
    BOOL _over;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.bordered = NO;
    self.title = @"";
    self.focusRingType = NSFocusRingTypeNone;
    // The names below are of the button, and not of the cell in it.
    self.cell.accessibilityElement = NO;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)acceptsFirstResponder { return self.enabled; }
- (BOOL)becomeFirstResponder { self.needsDisplay = YES; return YES; }
- (BOOL)resignFirstResponder { self.needsDisplay = YES; return YES; }
- (void)mouseEntered:(NSEvent *)e { _over = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e { _over = NO; self.needsDisplay = YES; }
- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (BOOL)accessibilityPerformPress { [self performClick:nil]; return YES; }
- (NSString *)accessibilityLabel { return self.after.length ? [NSString stringWithFormat:@"%@, %@", self.words, self.after] : self.words; }
- (NSString *)accessibilityHelp { return [NSString stringWithFormat:vlad_say(@"Key: %@", @"Tecla: %@"), self.cap]; }

- (void)drawRect:(NSRect)dirty {
    NSRect all = self.bounds;
    CGFloat seen = self.enabled ? 1 : 0.4;
    BOOL sharp = circle_sharp();
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(all, 0.5, 0.5) xRadius:10 yRadius:10];
    BOOL leads = self.leads && self.enabled;
    if (leads) {
        [circle_ink(1) setFill];
        [shape fill];
    }
    [circle_white((leads ? 0 : sharp ? 0.2 : 0.13) + (!self.enabled ? 0 : self.isHighlighted ? 0.16 : _over ? 0.09 : 0)) setFill];
    [shape fill];
    if (sharp || self.window.firstResponder == self) {
        [circle_white(self.window.firstResponder == self ? 0.95 : 0.6) setStroke];
        shape.lineWidth = self.window.firstResponder == self ? 2 : 1;
        [shape stroke];
    }
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:12.5 weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[circle_white(seen)]]];
    NSImage *icon = [[NSImage imageWithSystemSymbolName:self.symbol accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize i = icon.size;
    [icon drawInRect:NSMakeRect(round(20 - i.width / 2), round(NSMidY(all) - i.height / 2), i.width, i.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];

    NSDictionary *key = @{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold], NSForegroundColorAttributeName: circle_white(0.92 * seen)};
    NSSize k = [self.cap sizeWithAttributes:key];
    CGFloat plate = MAX(18, ceil(k.width) + 10);
    NSRect cap = NSMakeRect(NSMaxX(all) - 8 - plate, round(NSMidY(all) - 9), plate, 18);
    [circle_white(0.16 * seen) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:cap xRadius:5 yRadius:5] fill];
    [self.cap drawAtPoint:NSMakePoint(NSMidX(cap) - k.width / 2, NSMidY(cap) - k.height / 2) withAttributes:key];

    NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium], NSForegroundColorAttributeName: circle_white(seen)};
    NSSize s = [self.words sizeWithAttributes:look];
    [self.words drawAtPoint:NSMakePoint(36, round(NSMidY(all) - s.height / 2)) withAttributes:look];
    if (!self.after.length) return;
    // Of a long address the end is what says whose it is.
    NSMutableParagraphStyle *cut = [NSMutableParagraphStyle new];
    cut.lineBreakMode = NSLineBreakByTruncatingHead;
    CGFloat x = 36 + ceil(s.width) + 8;
    [self.after drawInRect:NSMakeRect(x, round(NSMidY(all) - s.height / 2), NSMinX(cap) - 8 - x, s.height) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12.5], NSForegroundColorAttributeName: circle_white(0.92 * seen), NSParagraphStyleAttributeName: cut}];
}
@end

// Its words can be selected, and then what is done is done with those.
@interface VladCircleWords : NSTextView
@end
@implementation VladCircleWords
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
// The system's would come up under all this.
- (NSMenu *)menuForEvent:(NSEvent *)e { return nil; }
@end

@interface VladCircleRoot : NSView
@end
@implementation VladCircleRoot
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)cursorUpdate:(NSEvent *)e { [NSCursor.arrowCursor set]; }
// Between its buttons a press is not one elsewhere.
- (void)mouseDown:(NSEvent *)e {}
@end

@class VladCircle;

@interface VladCircleCard : VladAside
@property (nonatomic, readonly) VladCardState state;
@property (weak) VladCircle *from;
/// What is selected of its text, or all of it.
@property (readonly) NSString *chosen;
@property (nonatomic, readonly) NSURL *link;
- (instancetype)initFrom:(VladCircle *)from;
- (void)show:(VladCardState)state text:(NSString *)text link:(NSURL *)link;
- (void)slow;
@end

@interface VladCircle : NSView
@property (nonatomic, readonly) CGImageRef still;
@property CGFloat top;
/// It was gone around, and not only touched.
@property (readonly) BOOL loop;
- (instancetype)initWithFrame:(NSRect)frame scale:(CGFloat)scale;
- (void)showStill:(CGImageRef)still;
- (void)hint:(NSString *)said;
- (void)unhint;
- (void)point;
- (void)does:(NSInteger)what;
@end

static NSMutableArray<VladAside *> *circle_panels;
static VladCircleCard *circle_card;
// What comes late for one that is over finds another number.
static NSInteger circle_turn;
static NSString *circle_sent;
static NSWindow *circle_before;
static NSArray *circle_watch;
// How many screens have no picture yet.
static int circle_missing;

@implementation VladCircleCard {
    VladCircleRoot *_root;
    NSView *_glass, *_shade;
    NSScrollView *_scroll;
    VladCircleWords *_words;
    NSTextField *_note;
    NSProgressIndicator *_wheel;
    NSArray<VladCircleDo *> *_all;
    BOOL _waiting;
}

- (VladCircleDo *)button:(NSInteger)what symbol:(NSString *)symbol words:(NSString *)words cap:(NSString *)cap {
    VladCircleDo *one = [[VladCircleDo alloc] initWithFrame:NSMakeRect(0, 0, 100, ROW)];
    one.tag = what;
    one.symbol = symbol;
    one.words = words;
    one.cap = cap;
    one.target = self;
    one.action = @selector(pressed:);
    [_root addSubview:one];
    return one;
}

- (instancetype)initFrom:(VladCircle *)from {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, CARD_W, 100)])) return nil;
    self.from = from;
    self.keys = YES;
    self.level = NSScreenSaverWindowLevel + 1;
    self.autorecalculatesKeyViewLoop = NO;
    self.title = vlad_say(@"Circle to Search", @"Rodear para buscar");
    _root = [[VladCircleRoot alloc] initWithFrame:NSMakeRect(0, 0, CARD_W, 100)];
    _root.wantsLayer = YES;
    _root.layer.cornerRadius = 22;
    _root.layer.cornerCurve = kCACornerCurveContinuous;
    _root.layer.masksToBounds = YES;
    // Over something dark the glass alone is not told apart.
    _root.layer.borderWidth = 1;
    _root.layer.borderColor = circle_white(circle_sharp() ? 0.8 : 0.25).CGColor;
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *glass = [[NSGlassEffectView alloc] initWithFrame:_root.bounds];
        glass.cornerRadius = 22;
        _glass = glass;
        [_root addSubview:glass];
    }
    // What is behind is a page, white more often than not, and not a wallpaper:
    // with this much, white words are read over any, even without the glass.
    CGFloat dim = MAX(0.66, vlad_skin_now().dim);
    if (circle_sharp()) dim = MAX(0.88, dim);
    if (circle_plain()) dim = 0.94;
    _shade = [[NSView alloc] initWithFrame:_root.bounds];
    _shade.wantsLayer = YES;
    _shade.layer.backgroundColor = [NSColor colorWithSRGBRed:0.05 green:0.02 blue:0.03 alpha:dim].CGColor;
    [_root addSubview:_shade];

    _words = [[VladCircleWords alloc] initWithFrame:NSMakeRect(0, 0, CARD_W - 2 * PAD, 20)];
    _words.editable = NO;
    _words.selectable = YES;
    _words.drawsBackground = NO;
    _words.textContainerInset = NSZeroSize;
    _words.textContainer.lineFragmentPadding = 0;
    _words.textColor = NSColor.whiteColor;
    _words.font = [NSFont systemFontOfSize:WORDS];
    _words.selectedTextAttributes = @{NSBackgroundColorAttributeName: circle_white(0.32)};
    _words.verticallyResizable = YES;
    _words.accessibilityLabel = vlad_say(@"Text that was read", @"Texto leído");
    _scroll = [[NSScrollView alloc] initWithFrame:_words.frame];
    _scroll.drawsBackground = NO;
    _scroll.scrollerStyle = NSScrollerStyleOverlay;
    _scroll.scrollerKnobStyle = NSScrollerKnobStyleLight;
    _scroll.hasVerticalScroller = YES;
    _scroll.verticalScrollElasticity = NSScrollElasticityAllowed;
    _scroll.documentView = _words;
    [_root addSubview:_scroll];

    _note = [NSTextField labelWithString:@""];
    _note.font = [NSFont systemFontOfSize:WORDS weight:NSFontWeightMedium];
    _note.textColor = NSColor.whiteColor;
    [_root addSubview:_note];
    _wheel = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(PAD, PAD + 1, 16, 16)];
    _wheel.style = NSProgressIndicatorStyleSpinning;
    _wheel.controlSize = NSControlSizeSmall;
    _wheel.displayedWhenStopped = NO;
    _wheel.accessibilityElement = NO;
    [_root addSubview:_wheel];

    _all = @[
        [self button:DO_OPEN symbol:@"safari" words:vlad_say(@"Open Link", @"Abrir enlace") cap:@"O"],
        [self button:DO_COPY symbol:@"doc.on.doc" words:vlad_say(@"Copy", @"Copiar") cap:@"⏎"],
        [self button:DO_SEARCH symbol:@"magnifyingglass" words:vlad_say(@"Search the Web", @"Buscar en la web") cap:@"S"],
        [self button:DO_TRANSLATE symbol:@"translate" words:vlad_say(@"Translate on the Web", @"Traducir en la web") cap:@"T"],
        [self button:DO_IMAGE symbol:@"photo" words:vlad_say(@"Copy Image", @"Copiar imagen") cap:@"I"],
    ];
    self.contentView = _root;
    [self show:CARD_READING text:@"" link:nil];
    return self;
}

// How tall it gets with everything in it.
+ (CGFloat)most { return PAD + LINES * 16 + 12 + 3 * ROW + 2 * BETWEEN + PAD; }

- (void)show:(VladCardState)state text:(NSString *)text link:(NSURL *)link {
    _state = state;
    _link = link;
    CGFloat wide = CARD_W - 2 * PAD, y = PAD;
    _scroll.hidden = state != CARD_TEXT;
    _note.hidden = state == CARD_TEXT;
    if (state == CARD_READING) [_wheel startAnimation:nil];
    else [_wheel stopAnimation:nil];
    if (state == CARD_TEXT) {
        // What was selected while a code was on its way stays so.
        if (![_words.string isEqualToString:text]) _words.string = text;
        [_words.layoutManager ensureLayoutForTextContainer:_words.textContainer];
        CGFloat whole = ceil([_words.layoutManager usedRectForTextContainer:_words.textContainer].size.height);
        _scroll.frame = NSMakeRect(PAD, y, wide, MIN(whole, LINES * 16));
        _words.frame = NSMakeRect(0, 0, wide, whole);
        y += _scroll.frame.size.height + 12;
    } else {
        _note.stringValue = state == CARD_READING ? vlad_say(@"Reading…", @"Leyendo…")
            : state == CARD_NOTHING ? vlad_say(@"There's no text in there", @"Ahí no hay texto")
            : vlad_say(@"Couldn't read it", @"No se pudo leer");
        _note.frame = NSMakeRect(state == CARD_READING ? PAD + 24 : PAD, y, wide - 24, 18);
        y += 18 + 12;
    }
    BOOL lone = state == CARD_NOTHING || state == CARD_UNREADABLE;
    CGFloat half = (wide - BETWEEN) / 2;
    int put = 0;
    for (VladCircleDo *one in _all) {
        BOOL opens = one.tag == DO_OPEN, image = one.tag == DO_IMAGE;
        one.hidden = opens ? !link : lone && !image;
        one.enabled = !one.hidden && (state != CARD_READING || (image && self.from.loop));
        one.leads = opens || (lone ? image : one.tag == DO_COPY && !link);
        if (opens) one.after = link ? vlad_host_of(link) : nil;
        if (image) one.cap = lone ? @"⏎" : @"I";
        one.needsDisplay = YES;
        if (one.hidden) continue;
        if (opens || lone) {
            one.frame = NSMakeRect(PAD, y, wide, ROW);
            y += ROW + BETWEEN;
        } else {
            one.frame = NSMakeRect(PAD + (put % 2) * (half + BETWEEN), y, half, ROW);
            if (++put % 2 == 0) y += ROW + BETWEEN;
        }
    }
    [self setContentSize:NSMakeSize(CARD_W, y - BETWEEN + PAD)];
    _root.frame = NSMakeRect(0, 0, CARD_W, y - BETWEEN + PAD);
    _glass.frame = _shade.frame = _root.bounds;
    if (_waiting && state == CARD_TEXT) [self.from does:DO_COPY];
}

- (void)slow { if (_state == CARD_READING) _note.stringValue = vlad_say(@"Getting ready…", @"Preparando la lectura…"); }

- (NSString *)chosen {
    NSRange part = _words.selectedRange;
    return part.length ? [_words.string substringWithRange:part] : _words.string;
}
- (void)pressed:(VladCircleDo *)one { [self.from does:one.tag]; }

- (void)press:(NSInteger)what {
    // Pressed before it was read, it is copied as soon as it is. Nothing else is
    // done with a text that nobody has seen.
    if (what == DO_COPY && _state == CARD_READING) _waiting = YES;
    for (VladCircleDo *one in _all) if (one.tag == what && one.enabled) [self.from does:what];
}

- (void)walk:(BOOL)back {
    NSArray<VladCircleDo *> *on = [_all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"enabled == YES"]];
    if (!on.count) return;
    NSUInteger at = [on indexOfObject:(VladCircleDo *)self.firstResponder];
    at = at == NSNotFound ? (back ? on.count - 1 : 0) : (at + (back ? on.count - 1 : 1)) % on.count;
    [self makeFirstResponder:on[at]];
}

// Its keys are single letters: they go before the text, which cannot be typed in.
- (BOOL)take:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    NSString *key = e.charactersIgnoringModifiers.lowercaseString ?: @"";
    BOOL lone = _state == CARD_NOTHING || _state == CARD_UNREADABLE;
    if (held == NSEventModifierFlagCommand) {
        if ([key isEqualToString:@"c"]) [self press:lone ? DO_IMAGE : DO_COPY];
        else if ([key isEqualToString:@"a"]) [_words selectAll:nil];
        else if ([key isEqualToString:@"w"] || [key isEqualToString:@"q"] || [key isEqualToString:@"."]) vlad_circle_end();
        else return NO;
        return YES;
    }
    if (held) return NO;
    if (e.keyCode == 53) vlad_circle_end();
    else if (e.keyCode == 48) [self walk:(e.modifierFlags & NSEventModifierFlagShift) != 0];
    else if (e.keyCode == 36 || e.keyCode == 76) [self press:lone ? DO_IMAGE : DO_COPY];
    else if (e.keyCode == 49 && [self.firstResponder isKindOfClass:VladCircleDo.class]) [(VladCircleDo *)self.firstResponder performClick:nil];
    else {
        // By where it is on a keyboard that writes other letters.
        unichar letter = key.length ? [key characterAtIndex:0] : 0;
        if ([key isEqualToString:@"s"] || (letter > 127 && e.keyCode == 1)) [self press:DO_SEARCH];
        else if ([key isEqualToString:@"t"] || (letter > 127 && e.keyCode == 17)) [self press:DO_TRANSLATE];
        else if ([key isEqualToString:@"i"] || (letter > 127 && e.keyCode == 34)) [self press:DO_IMAGE];
        else if ([key isEqualToString:@"o"] || (letter > 127 && e.keyCode == 31)) [self press:DO_OPEN];
        else return NO;
    }
    return YES;
}
- (void)sendEvent:(NSEvent *)e {
    if (e.type == NSEventTypeKeyDown && [self take:e]) return;
    [super sendEvent:e];
}
- (void)cancelOperation:(id)sender { vlad_circle_end(); }
- (NSString *)accessibilityLabel { return self.title; }
@end

// ---- the screen ----

@implementation VladCircle {
    CGFloat _scale;
    CALayer *_picture, *_dim, *_lit, *_halos, *_lines;
    CAShapeLayer *_mask, *_halo, *_line, *_marks;
    NSMutableData *_points;
    size_t _from;
    BOOL _drawing, _again, _over;
    NSView *_hint;
    NSArray<VladSpot *> *_words, *_codes, *_taken;
    int _left;
    NSString *_told;
    NSRect _around;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (instancetype)initWithFrame:(NSRect)frame scale:(CGFloat)scale {
    if (!(self = [super initWithFrame:frame])) return nil;
    _scale = scale;
    _points = [NSMutableData data];
    self.wantsLayer = YES;
    _picture = [CALayer layer];
    _dim = [CALayer layer];
    _dim.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:circle_sharp() ? 0.5 : DIM].CGColor;
    // What was taken is seen as it is, over the darkness.
    _lit = [CALayer layer];
    _mask = [CAShapeLayer layer];
    _lit.mask = _mask;
    _marks = [CAShapeLayer layer];
    _halos = [CALayer layer];
    _lines = [CALayer layer];
    for (CALayer *l in @[_picture, _dim, _lit, _marks, _halos, _lines]) {
        l.frame = self.bounds;
        l.contentsScale = scale;
        l.contentsGravity = kCAGravityResize;
        [self.layer addSublayer:l];
    }
    _mask.frame = self.bounds;
    _dim.opacity = _lit.opacity = 0;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityGroupRole;
    self.accessibilityLabel = self.said;
    return self;
}
- (void)dealloc { CGImageRelease(_still); }

- (NSString *)said {
    return vlad_say(@"Draw around what you want to search, copy or translate  ·  Click: a line  ·  Esc: cancel",
        @"Rodea lo que quieras buscar, copiar o traducir  ·  Clic: una línea  ·  Esc: cancelar");
}
- (void)hint:(NSString *)said {
    [self unhint];
    _hint = vlad_foot_hint(said, self.bounds.size);
    [self addSubview:_hint];
}
- (void)unhint {
    [_hint removeFromSuperview];
    _hint = nil;
}

// Changes at once, or in so many seconds.
- (void)in:(double)seconds do:(void (^)(void))what {
    [CATransaction begin];
    if (seconds > 0 && !circle_still()) [CATransaction setAnimationDuration:seconds];
    else [CATransaction setDisableActions:YES];
    what();
    [CATransaction commit];
}

// The picture is here: from now on it is what is on the screen, darker.
- (void)showStill:(CGImageRef)still {
    CGImageRelease(_still);
    _still = CGImageRetain(still);
    [self in:0 do:^{ self->_picture.contents = self->_lit.contents = (__bridge id)still; }];
    [self in:0.16 do:^{ self->_dim.opacity = 1; }];
    if (!_points.length) [self hint:self.said];
    // Started before it was there, the line comes whole; and let go too, it is
    // read now.
    [self trail];
    if (_over) [self read];
}

- (const NSPoint *)p { return _points.bytes; }
- (size_t)n { return _points.length / sizeof(NSPoint); }
- (BOOL)loop { return vlad_trace_of(self.p, self.n) == VLAD_AROUND; }

- (CAShapeLayer *)stroke:(NSColor *)colour wide:(CGFloat)wide into:(CALayer *)into {
    CAShapeLayer *one = [CAShapeLayer layer];
    one.frame = self.bounds;
    one.contentsScale = _scale;
    one.fillColor = nil;
    one.strokeColor = colour.CGColor;
    one.lineWidth = wide;
    one.lineCap = kCALineCapRound;
    one.lineJoin = kCALineJoinRound;
    [into addSublayer:one];
    return one;
}

// Draws the line up to the pointer. Only its end is drawn again each time: a long
// one, whole, would fall behind the hand.
- (void)trail {
    if (!_still || !self.n || !_drawing) return;
    BOOL again = self.n - _from > 64;
    [self in:0 do:^{
        if (!self->_line) {
            BOOL sharp = circle_sharp();
            self->_halo = [self stroke:circle_white(0.92) wide:HALO + sharp * 2 into:self->_halos];
            self->_line = [self stroke:circle_ink(1) wide:LINE + sharp into:self->_lines];
        }
        // The last point still moves: a piece that is done ends before it.
        BOOL done = self.n - self->_from > 64;
        CGPathRef path = circle_piece(self.p, self->_from, done ? self.n - 1 : self.n, !done);
        self->_halo.path = self->_line.path = path;
        CGPathRelease(path);
        if (!done) return;
        self->_from = self.n - 2;
        self->_line = nil;
    }];
    if (again) [self trail];
}

- (void)wipe {
    [_points setLength:0];
    _from = 0;
    _drawing = _over = NO;
    _told = nil;
    _words = _codes = _taken = nil;
    [self in:0 do:^{
        self->_line = self->_halo = nil;
        for (CALayer *l in @[self->_halos, self->_lines]) for (CALayer *one in l.sublayers.copy) [one removeFromSuperlayer];
        self->_marks.path = NULL;
        self->_lit.opacity = 0;
    }];
}

// What was drawn stays, closed and in one piece, and what is in it lights up.
- (void)settle:(CGPathRef)path drawn:(BOOL)drawn {
    double had = 0;
    if (drawn) {
        // How much of it was drawn by hand: the rest closes by itself.
        const NSPoint *p = self.p;
        for (size_t i = 1; i < self.n; i++) had += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y);
        had /= had + hypot(p[self.n - 1].x - p[0].x, p[self.n - 1].y - p[0].y);
    }
    [self in:0 do:^{
        for (CALayer *l in @[self->_halos, self->_lines]) for (CALayer *one in l.sublayers.copy) [one removeFromSuperlayer];
        BOOL sharp = circle_sharp();
        self->_halo = [self stroke:circle_white(0.92) wide:(drawn ? HALO : 4.5) + sharp * 2 into:self->_halos];
        self->_line = [self stroke:circle_ink(1) wide:(drawn ? LINE : 2) + sharp into:self->_lines];
        self->_halo.path = self->_line.path = self->_mask.path = path;
    }];
    if (drawn && !circle_still()) {
        CABasicAnimation *close = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        close.fromValue = @(had);
        close.toValue = @1;
        close.duration = 0.16;
        close.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_line addAnimation:close forKey:@"close"];
        [_halo addAnimation:close forKey:@"close"];
    }
    [self in:0.16 do:^{ self->_lit.opacity = 1; }];
}

// ---- the hand ----

- (void)point { [NSCursor.crosshairCursor set]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.crosshairCursor]; }
- (void)cursorUpdate:(NSEvent *)e { [self point]; }
- (void)mouseMoved:(NSEvent *)e { [self point]; }
- (void)mouseEntered:(NSEvent *)e {
    // Esc goes to where the pointer is, unless the card is there for it.
    if (circle_panels && !circle_card && !circle_unseen) [self.window makeKeyWindow];
    [self point];
}
- (void)rightMouseDown:(NSEvent *)e { vlad_circle_end(); }
- (void)keyDown:(NSEvent *)e {
    BOOL held = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
    NSString *key = e.charactersIgnoringModifiers.lowercaseString;
    if (e.keyCode == 53 || (held && ([key isEqualToString:@"w"] || [key isEqualToString:@"q"] || [key isEqualToString:@"."]))) vlad_circle_end();
}
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    // Neither ⌘W nor ⌘Q are for what is behind.
    if (!(e.modifierFlags & NSEventModifierFlagCommand)) return NO;
    [self keyDown:e];
    return YES;
}

- (void)add:(NSEvent *)e {
    NSPoint at = [self convertPoint:e.locationInWindow fromView:nil];
    at.x = circle_within(at.x, 0, NSWidth(self.bounds));
    at.y = circle_within(at.y, 0, NSHeight(self.bounds));
    size_t n = self.n;
    // The last one follows the pointer until the next is far enough.
    if (n > 1 && hypot(at.x - self.p[n - 2].x, at.y - self.p[n - 2].y) < 2.5) ((NSPoint *)_points.mutableBytes)[n - 1] = at;
    else [_points appendBytes:&at length:sizeof at];
}
- (void)mouseDown:(NSEvent *)e {
    // Twice in the same place is once.
    if (!circle_panels || e.clickCount > 1) return;
    for (VladAside *p in circle_panels) {
        [(VladCircle *)p.contentView unhint];
        [(VladCircle *)p.contentView wipe];
    }
    // With the card up, a click puts all away and a line starts again.
    _again = circle_card != nil;
    [circle_card orderOut:nil];
    circle_card = nil;
    circle_turn++;
    if (!circle_unseen) [self.window makeKeyWindow];
    // Every point there is, and not one for each frame.
    NSEvent.mouseCoalescingEnabled = NO;
    _drawing = YES;
    [self add:e];
}
- (void)mouseDragged:(NSEvent *)e {
    if (!_drawing) return;
    [self add:e];
    [self trail];
}
- (void)mouseUp:(NSEvent *)e {
    if (!_drawing) return;
    NSEvent.mouseCoalescingEnabled = YES;
    if (_again && vlad_trace_of(self.p, self.n) == VLAD_CLICKED) {
        vlad_circle_end();
        return;
    }
    if (_still) [self read];
    // Let go before the picture was there: it waits for it.
    else _over = YES;
}

// ---- reading it ----

- (NSRect)room { return NSMakeRect(EDGE, self.top + EDGE, NSWidth(self.bounds) - 2 * EDGE, NSHeight(self.bounds) - self.top - 2 * EDGE); }

// The part of the picture there is under a place of the screen.
- (CGImageRef)part:(NSRect *)r CF_RETURNS_RETAINED {
    CGFloat kx = CGImageGetWidth(_still) / NSWidth(self.bounds), ky = CGImageGetHeight(_still) / NSHeight(self.bounds);
    NSRect in = NSIntersectionRect(*r, self.bounds);
    CGRect pixels = CGRectIntersection(CGRectIntegral(CGRectMake(in.origin.x * kx, in.origin.y * ky, in.size.width * kx, in.size.height * ky)),
        CGRectMake(0, 0, CGImageGetWidth(_still), CGImageGetHeight(_still)));
    *r = NSMakeRect(pixels.origin.x / kx, pixels.origin.y / ky, pixels.size.width / kx, pixels.size.height / ky);
    return CGRectIsEmpty(pixels) ? NULL : CGImageCreateWithImageInRect(_still, pixels);
}

// Reads a part of the picture away from here and says where each thing is on the
// screen.
- (void)look:(NSRect)r with:(NSArray<VladSpot *> *(*)(CGImageRef))how then:(void (^)(NSArray<VladSpot *> *))then {
    NSRect in = r;
    CGImageRef part = [self part:&in];
    NSInteger turn = circle_turn;
    CGFloat k = part ? CGImageGetWidth(part) / in.size.width : 1;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSArray<VladSpot *> *found = how(part);
            CGImageRelease(part);
            for (VladSpot *one in found) one.at = NSMakeRect(in.origin.x + one.at.origin.x / k, in.origin.y + one.at.origin.y / k, one.at.size.width / k, one.at.size.height / k);
            dispatch_async(dispatch_get_main_queue(), ^{ if (turn == circle_turn) then(found); });
        }
    });
}

// Around a place by so much, and never much wider than it is tall: in a strip,
// lines are missed that are read in a page.
- (NSRect)reach:(NSRect)r by:(NSSize)more {
    CGFloat w = MIN(NSWidth(r) + 2 * more.width, NSWidth(self.bounds)), h = MIN(MAX(NSHeight(r) + 2 * more.height, w / 4.5), NSHeight(self.bounds));
    return NSMakeRect(circle_within(NSMidX(r) - w / 2, 0, NSWidth(self.bounds) - w), circle_within(NSMidY(r) - h / 2, 0, NSHeight(self.bounds) - h), w, h);
}

// What was read of a place leaves something out: there is nothing in it, or the
// line that was touched goes on over its edge.
- (BOOL)misses:(NSArray<VladSpot *> *)found in:(NSRect)r {
    NSArray<VladSpot *> *taken = vlad_taken(found, self.p, self.n);
    if (!taken.count) return YES;
    NSRect all = circle_whole(taken);
    return !self.loop && ((NSMinX(r) > 1 && NSMinX(all) < NSMinX(r) + 12) || (NSMaxX(r) < NSWidth(self.bounds) - 1 && NSMaxX(all) > NSMaxX(r) - 12));
}

// Then it is read once more, wider. "before" is what came of the first time.
- (void)words:(NSRect)r before:(NSArray<VladSpot *> *)before {
    __weak VladCircle *me = self;
    [self look:r with:vlad_words_in then:^(NSArray<VladSpot *> *found) {
        VladCircle *it = me;
        if (!it) return;
        if (!before && found && [it misses:found in:r]) {
            [it words:[it reach:r by:NSMakeSize(it.loop ? 150 : 600, 100)] before:found];
            return;
        }
        it->_words = before.count && !vlad_taken(found, it.p, it.n).count ? before : found ?: before;
        [it found];
    }];
}

- (void)read {
    _drawing = _over = NO;
    VladTrace what = vlad_trace_of(self.p, self.n);
    _around = circle_bounds(self.p, self.n);
    // Until the line is known, about as tall as one.
    if (what == VLAD_CLICKED) _around = NSInsetRect(_around, -10, -14);
    if (what == VLAD_AROUND) {
        CGPathRef loop = circle_loop(self.p, self.n);
        [self settle:loop drawn:YES];
        CGPathRelease(loop);
    }
    // Wider than what was drawn: a word cut in half is read wrong. And of a line
    // that was only touched, all that it is likely to be.
    NSRect text = [self reach:_around by:what == VLAD_AROUND ? NSMakeSize(100, 60) : NSMakeSize(MAX(300, 500 - NSWidth(_around) / 2), 110)];
    NSRect codes = what == VLAD_AROUND ? NSInsetRect(_around, -40, -40) : NSInsetRect(_around, -400, -400);
    __weak VladCircle *me = self;
    NSInteger turn = circle_turn;
    _left = 2;
    [self words:text before:nil];
    [self look:codes with:vlad_codes_in then:^(NSArray *found) {
        VladCircle *it = me;
        if (!it) return;
        it->_codes = found;
        [it found];
    }];
    circle_after(PATIENCE, ^{ if (turn == circle_turn && !circle_card) [me show:CARD_READING text:@"" link:nil]; });
    circle_after(SLOW, ^{ if (turn == circle_turn) [circle_card slow]; });
}

- (void)found {
    _left--;
    _taken = vlad_taken([_words ?: @[] arrayByAddingObjectsFromArray:_codes ?: @[]], self.p, self.n);
    // Nothing yet, and there is more to come: a code has no text around it.
    if (!_taken.count && _left) return;
    BOOL loop = self.loop;
    if (!_taken.count && !loop && _words) {
        // There is nothing there to say anything about: it goes on.
        [circle_card orderOut:nil];
        circle_card = nil;
        circle_turn++;
        [self wipe];
        [self hint:vlad_say(@"No text there: draw around what you want  ·  Esc: cancel", @"Ahí no hay texto: rodea lo que quieras  ·  Esc: cancelar")];
        if (!circle_unseen) [self.window makeKeyWindow];
        return;
    }
    if (!loop && _taken.count) [self surround];
    [self mark];
    NSString *said = vlad_said_by(_taken);
    NSURL *link;
    for (VladSpot *one in _taken) if (one.code && !link) link = vlad_address([one.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
    if (!link) link = vlad_link_in(said);
    // The codes came after the text, and there was none.
    NSString *told = [NSString stringWithFormat:@"%@\n%@", said, link.absoluteString];
    if ([told isEqualToString:_told]) return;
    _told = told;
    [self show:said.length ? CARD_TEXT : _words ? CARD_NOTHING : CARD_UNREADABLE text:said link:link];
}

// A line that was clicked, or some that were crossed: the frame goes on them.
- (void)surround {
    CGMutablePathRef path = CGPathCreateMutable();
    NSRect all = NSZeroRect;
    NSMutableOrderedSet<NSNumber *> *lines = [NSMutableOrderedSet orderedSet];
    for (VladSpot *one in _taken) [lines addObject:@(one.line)];
    for (NSNumber *line in lines) {
        NSRect r = NSInsetRect(circle_whole(circle_line(_taken, line.integerValue)), -6, -4);
        all = NSUnionRect(all, r);
        // Lines that follow each other make one block, without edges in between.
        CGPathRef one = CGPathCreateWithRoundedRect(r, MIN(7, r.size.height / 2), MIN(7, r.size.height / 2), NULL);
        CGPathRef both = CGPathIsEmpty(path) ? NULL : CGPathCreateCopyByUnioningPath(path, one, false);
        if (both) {
            CGPathRelease(path);
            path = CGPathCreateMutableCopy(both);
            CGPathRelease(both);
        } else {
            CGPathAddPath(path, NULL, one);
        }
        CGPathRelease(one);
    }
    _around = all;
    [self settle:path drawn:NO];
    CGPathRelease(path);
}

// A veil on the words that were taken: of a loop, those with their middle in it.
- (void)mark {
    CGMutablePathRef path = CGPathCreateMutable();
    if (self.loop) {
        NSRect run = NSZeroRect;
        NSInteger line = 0;
        for (VladSpot *one in _taken) {
            if (one.code) continue;
            if (!NSIsEmptyRect(run) && one.line == line) {
                run = NSUnionRect(run, one.at);
                continue;
            }
            if (!NSIsEmptyRect(run)) CGPathAddRoundedRect(path, NULL, NSInsetRect(run, -3, -1), 4, MIN(4, run.size.height / 2));
            run = one.at;
            line = one.line;
        }
        if (!NSIsEmptyRect(run)) CGPathAddRoundedRect(path, NULL, NSInsetRect(run, -3, -1), 4, MIN(4, run.size.height / 2));
    }
    [self in:0.16 do:^{
        self->_marks.fillColor = circle_ink(circle_sharp() ? 0.3 : 0.18).CGColor;
        self->_marks.path = path;
    }];
    CGPathRelease(path);
}

- (void)show:(VladCardState)state text:(NSString *)text link:(NSURL *)link {
    VladCircleCard *card = circle_card;
    BOOL fresh = !card;
    if (fresh) circle_card = card = [[VladCircleCard alloc] initFrom:self];
    [card show:state text:text link:link];
    // Copied as soon as it was read: it is over.
    if (circle_card != card) return;
    NSRect r = vlad_circle_place(_around, card.frame.size, VladCircleCard.most, self.room);
    NSRect at = [self.window convertRectToScreen:[self convertRect:r toView:nil]];
    if (circle_unseen) {
        [card setFrame:at display:NO];
        return;
    }
    BOOL still = circle_still();
    if (fresh) {
        // It comes out of what was circled, not from nowhere.
        CGFloat dx = NSMidX(r) < NSMinX(_around) ? 8 : NSMidX(r) > NSMaxX(_around) ? -8 : 0, dy = NSMinY(r) >= NSMaxY(_around) ? 8 : NSMaxY(r) <= NSMinY(_around) ? -8 : 0;
        [card setFrame:still ? at : NSOffsetRect(at, dx, dy) display:YES];
        card.alphaValue = 0;
        [card orderFrontRegardless];
        [card makeKeyWindow];
    } else {
        // Growing, it never goes over what was circled.
        [card setFrame:at display:YES];
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.16;
        run.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        card.animator.alphaValue = 1;
        if (still) [card setFrame:at display:YES];
        else [card.animator setFrame:at display:YES];
    }];
    if (state == CARD_READING) return;
    NSString *told = state != CARD_TEXT ? vlad_say(@"No text", @"Sin texto") : text.length > 300 ? [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:300].location] : text;
    NSAccessibilityPostNotificationWithUserInfo(card, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: told, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}

// ---- what is done with it ----

// What is in the loop and nothing else: around it, it is clear.
- (NSData *)cut:(NSRect *)where {
    NSRect r = _around;
    CGImageRef part = [self part:&r];
    if (!part) return nil;
    size_t w = CGImageGetWidth(part), h = CGImageGetHeight(part);
    CGColorSpaceRef space = CGImageGetColorSpace(part);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, space && CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB ? space : NSColorSpace.sRGBColorSpace.CGColorSpace,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    NSData *png;
    if (to) {
        if (self.loop) {
            CGContextSaveGState(to);
            CGContextTranslateCTM(to, 0, h);
            CGContextScaleCTM(to, w / r.size.width, -(h / r.size.height));
            CGContextTranslateCTM(to, -r.origin.x, -r.origin.y);
            CGPathRef loop = circle_loop(self.p, self.n);
            CGContextAddPath(to, loop);
            CGPathRelease(loop);
            CGContextClip(to);
            CGContextConcatCTM(to, CGAffineTransformInvert(CGContextGetCTM(to)));
            CGContextDrawImage(to, CGRectMake(0, 0, w, h), part);
            CGContextRestoreGState(to);
        } else {
            CGContextDrawImage(to, CGRectMake(0, 0, w, h), part);
        }
        CGImageRef cut = CGBitmapContextCreateImage(to);
        CGContextRelease(to);
        png = [[[NSBitmapImageRep alloc] initWithCGImage:cut] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        CGImageRelease(cut);
    }
    CGImageRelease(part);
    *where = [self.window convertRectToScreen:[self convertRect:r toView:nil]];
    return png;
}

- (void)does:(NSInteger)what {
    if (!circle_panels || !circle_card) return;
    NSString *text = circle_card.chosen;
    NSURL *link = circle_card.link;
    if (what == DO_IMAGE) {
        NSRect from = NSZeroRect;
        NSData *png = [self cut:&from];
        vlad_circle_end();
        if (!png) vlad_tell(VLAD_SHOT, VLAD_SHOT_FAILED, 0);
        else if (circle_unseen) vlad_keep_shot(png);
        else vlad_shot_keep(png, from);
        return;
    }
    if (what == DO_OPEN ? !link : !text.length) return;
    vlad_circle_end();
    if (what == DO_OPEN) {
        // Looked at again: only what a browser or the mail app takes.
        NSURL *safe = vlad_address(link.absoluteString);
        if (circle_unseen) circle_opened = safe;
        else if (safe) [NSWorkspace.sharedWorkspace openURL:safe];
    } else if (what == DO_COPY) {
        vlad_keep_text(text, vlad_changes());
        vlad_tell(VLAD_SHOT, VLAD_SHOT_DONE, 0);
    } else {
        // Blood writes the address, as it does for the launcher.
        circle_sent = text;
        uint64_t how = what == DO_SEARCH ? VLAD_CIRCLE_SEARCH : vlad_reads_as(text, vlad_in_spanish()) ? VLAD_CIRCLE_BACK : VLAD_CIRCLE_TRANSLATE;
        vlad_tell(VLAD_CIRCLE, how, [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
    }
}
@end

// ---- from outside ----

// What is to be searched or translated. It is given once.
uint64_t vlad_circle_text(uint8_t *out, size_t cap) {
    NSData *text = [circle_sent dataUsingEncoding:NSUTF8StringEncoding];
    circle_sent = nil;
    if (!text.length || !out || text.length > cap) return 0;
    memcpy(out, text.bytes, text.length);
    return text.length;
}

NSWindow *vlad_circle_card(void) { return circle_card; }
NSString *vlad_circle_opened(void) {
    NSString *it = circle_opened.absoluteString;
    circle_opened = nil;
    return it;
}

// All goes, and the keyboard is back at once where it was: only the sight of it
// takes a moment to go.
void vlad_circle_end(void) {
    if (!circle_panels) return;
    circle_turn++;
    NSMutableArray<VladAside *> *gone = circle_panels;
    if (circle_card) [gone addObject:circle_card];
    circle_panels = nil;
    circle_card = nil;
    for (id one in circle_watch) {
        [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:one];
        [NSNotificationCenter.defaultCenter removeObserver:one];
    }
    circle_watch = nil;
    vlad_panel().alphaValue = 1;
    NSEvent.mouseCoalescingEnabled = YES;
    BOOL seen = !circle_unseen;
    for (VladAside *p in gone) p.keys = NO, p.ignoresMouseEvents = seen;
    for (VladAside *p in gone) {
        if (!p.isKeyWindow) continue;
        [p orderOut:nil];
        [p orderFrontRegardless];
    }
    if (seen) [NSCursor.arrowCursor set];
    if (circle_before.visible) [circle_before makeKeyWindow];
    circle_before = nil;
    void (^away)(void) = ^{
        // The view holds its picture, and the window the view.
        for (VladAside *p in gone) {
            [p orderOut:nil];
            p.contentView = [NSView new];
        }
    };
    if (!seen) {
        away();
        return;
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.12;
        for (VladAside *p in gone) p.animator.alphaValue = 0;
    } completionHandler:away];
}

static VladCircle *circle_on(NSRect frame, CGFloat scale, CGFloat top) {
    VladAside *p = [[VladAside alloc] initWithFrame:frame];
    p.keys = YES;
    p.level = NSScreenSaverWindowLevel;
    p.acceptsMouseMovedEvents = YES;
    // Said outright, it takes the presses though there is nothing yet to be seen,
    // and nothing to spoil the picture that is being taken.
    p.ignoresMouseEvents = NO;
    p.title = vlad_say(@"Circle to Search", @"Rodear para buscar");
    VladCircle *view = [[VladCircle alloc] initWithFrame:(NSRect){NSZeroPoint, frame.size} scale:scale];
    view.top = top;
    p.contentView = view;
    p.initialFirstResponder = view;
    [circle_panels addObject:p];
    return view;
}

// Its picture, read away from here so that it does not hold anything up.
static void circle_take(VladCircle *view, NSRect frame) {
    vlad_shot_into(frame, 0, ^(NSString *file) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
            NSData *png = [NSData dataWithContentsOfFile:file];
            [NSFileManager.defaultManager removeItemAtPath:file error:nil];
            CGImageSourceRef from = png ? CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL) : NULL;
            CGImageRef still = from ? CGImageSourceCreateImageAtIndex(from, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES}) : NULL;
            if (from) CFRelease(from);
            dispatch_async(dispatch_get_main_queue(), ^{
                // Given up meanwhile, there is nobody to give it to.
                if (view.window && [circle_panels containsObject:(VladAside *)view.window]) {
                    if (still) {
                        [view showStill:still];
                        // It covers its screen: what is of Vlad's can be there again.
                        if (!--circle_missing) vlad_panel().alphaValue = 1;
                    } else {
                        vlad_circle_end();
                        NSBeep();
                        vlad_tell(VLAD_SHOT, VLAD_SHOT_FAILED, 0);
                    }
                }
                CGImageRelease(still);
            });
        });
    });
}

// The island is never in the picture. Open, it closes first; what is seen of it
// when closed hides until the picture is there.
static void circle_alone(NSArray *panels, CFTimeInterval began, void (^then)(void)) {
    if (panels != circle_panels) return;
    if (vlad_is_open() && CACurrentMediaTime() - began < 0.5) {
        circle_after(1.0 / 60, ^{ circle_alone(panels, began, then); });
        return;
    }
    vlad_panel().alphaValue = 0;
    // A frame or two, for the screen to be without it.
    circle_after(0.05, ^{ if (panels == circle_panels) then(); });
}

uint64_t vlad_circle(void) {
    if (circle_panels) {
        vlad_circle_end();
        return 1;
    }
    if (vlad_picking()) return 0;
    if (!vlad_sees_screen()) {
        vlad_ask_screen();
        NSBeep();
        vlad_tell(VLAD_SHOT, VLAD_SHOT_NOT_ALLOWED, 0);
        return 1;
    }
    vlad_catch_off();
    vlad_catch_ready();
    circle_unseen = NO;
    // The settings get the keyboard back; the island, never: it closes.
    circle_before = NSApp.keyWindow == vlad_panel() ? nil : NSApp.keyWindow;
    circle_panels = [NSMutableArray array];
    circle_missing = (int)NSScreen.screens.count;
    vlad_allow_cursor();
    VladCircle *first;
    for (NSScreen *s in NSScreen.screens) {
        VladCircle *view = circle_on(s.frame, s.backingScaleFactor, s.safeAreaInsets.top);
        [view.window orderFrontRegardless];
        if (!first || NSPointInRect(NSEvent.mouseLocation, s.frame)) first = view;
    }
    [first.window makeKeyWindow];
    [first point];
    NSArray *mine = circle_panels;
    // The island gives the keyboard back as it closes, and Esc is needed here.
    for (NSNumber *t in @[@0.25, @0.6]) {
        circle_after(t.doubleValue, ^{ if (mine == circle_panels && !vlad_is_aside(NSApp.keyWindow)) [first.window makeKeyWindow]; });
    }
    // Another app, desktop or screen: what is shown is no longer what is there.
    void (^leave)(NSNotification *) = ^(NSNotification *note) { vlad_circle_end(); };
    NSNotificationCenter *space = NSWorkspace.sharedWorkspace.notificationCenter;
    circle_watch = @[
        [space addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:leave],
        [space addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:leave],
        [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:leave],
        // The panel was opened with its shortcut: it would be under all this.
        [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { if (note.object == vlad_panel()) vlad_circle_end(); }],
    ];
    circle_alone(mine, CACurrentMediaTime(), ^{
        for (VladAside *p in mine) circle_take((VladCircle *)p.contentView, p.frame);
    });
    // The model is readied while the line is drawn: it is read in no time then.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            CGContextRef blank = CGBitmapContextCreate(NULL, 64, 64, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
            CGImageRef none = CGBitmapContextCreateImage(blank);
            vlad_words_in(none);
            vlad_codes_in(none);
            CGImageRelease(none);
            CGContextRelease(blank);
        }
    });
    return 1;
}

// ---- for tools/check_circle.m and the pictures: never put on screen ----

NSView *vlad_circle_unseen(CGImageRef still, NSSize size, CGFloat top) {
    vlad_circle_end();
    circle_unseen = YES;
    circle_panels = [NSMutableArray array];
    VladCircle *view = circle_on((NSRect){NSZeroPoint, size}, 2, top);
    if (still) [view showStill:still];
    return view;
}
