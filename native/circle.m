// Read the Screen: the screen is frozen, all of it is read on this Mac while a
// line of light goes over it, and then its text is selected as on a page, with a
// card beside what is selected that says what can be done with it. The picture
// is taken before there is anything of Vlad's on the screen: what is seen is what
// is read. It is put into another language in its place, also on this Mac (see
// translate.m). Nothing leaves it but the text, and only on Search, or on the web
// where the Mac does not know the language: see circle.blood. Its words are put in order in page.m.
#import "vlad.h"
#import <NaturalLanguage/NaturalLanguage.h>
#import <QuartzCore/QuartzCore.h>

// Between what was taken and the card, and between the card and the edges.
enum { GAP = 14, EDGE = 10 };
// The card: its width, its air, a button, what is between two, and its text.
enum { CARD_W = 432, PAD = 14, ROW = 34, BETWEEN = 8, LINES = 5, WORDS = 13 };
// How dark what cannot be selected gets, and how tall the light that trails the line.
static const CGFloat DIM = 0.45, TRAIL = 130;
// The line goes down the screen in this long; while there is still something to
// read it goes on, calmer.
static const double SWEEP = 0.6, CALMER = 1.9;
// Slower, it is the first reading, which readies the model: see carry.blood.
static const double SLOW = 2;
// The screen is read in bands about this tall, at once, so that the first words
// are there long before the last; each with this much of the next ones, or a
// line on the seam would be cut.
static const CGFloat BAND = 320, OVER = 48;

static int circle_calm = -1, circle_solid = -1, circle_strong = -1;
// For the checks: nothing is put on screen, opened or flown.
static BOOL circle_unseen, circle_quiet;
static NSURL *circle_opened;

void vlad_circle_pretend(int calm, int solid, int strong) {
    circle_quiet = YES;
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

// What read.m finds is in parts of the picture; here it goes in its pixels.
static VladSpot *circle_spot(NSString *text, CGRect part, NSInteger line, CGImageRef image) {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    VladSpot *one = [VladSpot new];
    one.text = text;
    one.line = line;
    one.at = NSMakeRect(part.origin.x * w, part.origin.y * h, part.size.width * w, part.size.height * h);
    return one;
}

static CGImageRef circle_scaled(CGImageRef image, CGFloat k) CF_RETURNS_RETAINED {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGContextRef to = CGBitmapContextCreate(NULL, (size_t)(w * k), (size_t)(h * k), 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return CGImageRetain(image);
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextDrawImage(to, CGRectMake(0, 0, CGBitmapContextGetWidth(to), CGBitmapContextGetHeight(to)), image);
    CGImageRef scaled = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return scaled ?: CGImageRetain(image);
}

// Someone waits for this one, and read.m reads a large picture in pieces: it is
// made smaller, but never under a pixel and a half per point of a sharp screen,
// where a small line on its own begins to be missed, nor under one of another.
enum { WIDE = 1400, TALL = 1200 };
static CGImageRef circle_smaller(CGImageRef image, CGFloat scale) CF_RETURNS_RETAINED {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image), k = MAX(MIN(WIDE / w, TALL / h), MIN(1, 1.5 / MAX(scale, 1)));
    return k >= 1 ? CGImageRetain(image) : circle_scaled(image, k);
}

NSArray<VladSpot *> *vlad_circle_words(CGImageRef image, CGFloat scale) {
    if (!image) return nil;
    // Read in one go, a band wants a pixel and a half per point, no more and no
    // less: one of a screen that has a single one is made larger, or it is misread.
    // The widest screens would not fit in one go: see read.m.
    CGFloat k = 1.5 / MAX(scale, 1);
    BOOL fits = CGImageGetWidth(image) * k <= 3840;
    CGImageRef sized = fits ? circle_scaled(image, k) : circle_smaller(image, scale);
    NSArray<VladWordBox *> *read = fits ? vlad_words_of_band(sized) : vlad_words_soon(sized);
    CGImageRelease(sized);
    if (!read) return nil;
    NSMutableArray<VladSpot *> *words = [NSMutableArray array];
    for (VladWordBox *one in read) [words addObject:circle_spot(one.text, one.box, one.line, image)];
    return words;
}

static NSArray<VladSpot *> *circle_codes_of(NSArray<VladCodeBox *> *read, CGImageRef image) {
    NSMutableArray<VladSpot *> *codes = [NSMutableArray array];
    for (VladCodeBox *seen in read) {
        // Each is a line of its own, apart from those of the text.
        VladSpot *one = circle_spot(seen.text, seen.box, -1 - (NSInteger)codes.count, image);
        one.code = YES;
        [codes addObject:one];
    }
    return codes;
}

NSArray<VladSpot *> *vlad_circle_codes(CGImageRef image, CGFloat scale) {
    (void)scale;
    return image ? circle_codes_of(vlad_codes_in(image), image) : nil;
}

NSArray<VladSpot *> *vlad_circle_seen(CGImageRef image, CGFloat scale, NSArray<VladSpot *> *__autoreleasing *codes) {
    if (codes) *codes = nil;
    if (!image) return nil;
    CGImageRef small = circle_smaller(image, scale);
    NSArray<VladCodeBox *> *found;
    NSArray<VladWordBox *> *read = vlad_seen_soon(small, &found);
    CGImageRelease(small);
    if (!read) return nil;
    NSMutableArray<VladSpot *> *words = [NSMutableArray array];
    for (VladWordBox *one in read) [words addObject:circle_spot(one.text, one.box, one.line, image)];
    // Where they are is in parts of the picture, the same in both.
    if (codes) *codes = circle_codes_of(found, image);
    return words;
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
/// What it is about is a rectangle of the screen, and can be copied as a picture.
@property BOOL area;
/// What it is about is in another language already: the button takes it back.
@property BOOL back;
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
/// How far down the pointer was: read from there on. From the top if it was not here.
@property CGFloat near;
/// What has been read of it, and what of that is selected.
@property (nonatomic, readonly) VladPage *page;
@property (nonatomic, readonly) NSArray<VladSpot *> *chosen;
- (instancetype)initWithFrame:(NSRect)frame scale:(CGFloat)scale;
- (void)showStill:(CGImageRef)still;
- (void)hint:(NSString *)said;
- (void)unhint;
- (void)point:(NSPoint)at;
- (void)put_away;
- (void)all;
- (void)does:(NSInteger)what;
/// Into another language in its place, what is selected or all of it; and back.
- (void)translate;
- (void)translate_soon;
@end

static NSMutableArray<VladAside *> *circle_panels;
static VladCircleCard *circle_card;
// What comes late for one that is over finds another number.
static _Atomic NSInteger circle_turn;
static NSString *circle_sent;
// What is being put into another language: it stops if all this goes.
static NSMutableArray<NSTask *> *circle_tasks;
static NSWindow *circle_before;
static NSArray *circle_watch;
// How many screens have no picture yet.
static int circle_missing;
// The screen with the pointer, and those that are read after it: all at once,
// each would get its words later.
static __weak VladCircle *circle_first;
static NSHashTable<VladCircle *> *circle_later;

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
    self.title = vlad_say(@"Read the Screen", @"Leer la pantalla");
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
        [self button:DO_TRANSLATE symbol:@"translate" words:vlad_say(@"Translate", @"Traducir") cap:@"T"],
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
    // What is left over after the pairs goes across.
    int grid = 0, pairs = !lone * (3 + self.area);
    for (VladCircleDo *one in _all) {
        BOOL opens = one.tag == DO_OPEN, image = one.tag == DO_IMAGE;
        one.hidden = opens ? !link : image ? !self.area : lone;
        one.enabled = !one.hidden && (state != CARD_READING || image);
        one.leads = opens || (lone ? image : one.tag == DO_COPY && !link);
        if (opens) one.after = link ? vlad_host_of(link) : nil;
        if (image) one.cap = lone ? @"⏎" : @"I";
        if (one.tag == DO_TRANSLATE) {
            one.words = self.back ? vlad_say(@"See the Original", @"Ver el original") : vlad_say(@"Translate", @"Traducir");
            one.symbol = self.back ? @"arrow.uturn.backward" : @"translate";
        }
        one.needsDisplay = YES;
        if (one.hidden) continue;
        if (opens || lone) {
            one.frame = NSMakeRect(PAD, y, wide, ROW);
            y += ROW + BETWEEN;
        } else {
            BOOL last = ++grid == pairs && put % 2 == 0;
            one.frame = NSMakeRect(PAD + (put % 2) * (half + BETWEEN), y, last ? wide : half, ROW);
            if (++put % 2 == 0 || last) y += ROW + BETWEEN;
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
        // All of the screen, as on a page.
        else if ([key isEqualToString:@"a"]) [self.from all];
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

// What is selected: nothing, from a word to another, all of the screen, what is
// in a rectangle or a code.
typedef enum { SEL_NONE, SEL_RANGE, SEL_ALL, SEL_AREA, SEL_CODE } VladSel;

// Words that follow each other in a line make one place.
static NSArray<NSValue *> *circle_runs(NSArray<VladSpot *> *words) {
    NSMutableArray<NSValue *> *runs = [NSMutableArray array];
    NSRect run = NSZeroRect;
    VladSpot *last;
    for (VladSpot *one in words) {
        BOOL same = last && !one.code && !last.code && one.row == last.row && NSMinX(one.at) - NSMaxX(run) < NSHeight(one.at) * 1.5 && NSMaxX(one.at) > NSMaxX(run);
        if (last && !same) [runs addObject:[NSValue valueWithRect:run]];
        run = same ? NSUnionRect(run, one.at) : one.at;
        last = one;
    }
    if (last) [runs addObject:[NSValue valueWithRect:run]];
    return runs;
}

static CGPathRef circle_boxes(NSArray<NSValue *> *places, CGFloat wider, CGFloat taller, CGFloat round) CF_RETURNS_RETAINED {
    CGMutablePathRef path = CGPathCreateMutable();
    for (NSValue *place in places) {
        NSRect r = NSInsetRect(place.rectValue, -wider, -taller);
        CGFloat corner = MIN(round, MIN(r.size.width, r.size.height) / 2);
        CGPathAddRoundedRect(path, NULL, r, corner, corner);
    }
    return path;
}

@implementation VladCircle {
    CGFloat _scale;
    CALayer *_picture, *_dim, *_marks, *_light;
    CAShapeLayer *_dyed, *_frame;
    NSView *_hint;
    VladSel _sel;
    // The ends of a range; "_word" is where the press began, if it was on one.
    VladSpot *_from, *_to, *_word;
    NSRect _area, _around;
    NSPoint _press;
    NSInteger _clicks;
    BOOL _down, _moved, _extends, _failed, _read;
    NSString *_told;
    // What was lifted has left, by hand or to the clipboard: all of this goes too.
    BOOL _lent;
    // How many parts of the picture are still being read, and when the line set off.
    int _left;
    CFTimeInterval _began;
    // What is by the pointer is lit as soon as it is read.
    BOOL _soon;
    // What there is in another language, what is on its way, and whether it shows.
    NSMutableArray<VladPhrase *> *_pieces;
    NSMutableDictionary<NSNumber *, CALayer *> *_coming;
    CALayer *_other;
    BOOL _shows, _whole, _wants, _back;
    int _asked;
    NSString *_tongue, *_refused;
    // The one it goes to, and the one that can be downloaded: it is not on this Mac,
    // or there is a quicker one.
    NSString *_into, *_lacks;
    // What says once that there is a quicker one.
    NSView *_offer;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (instancetype)initWithFrame:(NSRect)frame scale:(CGFloat)scale {
    if (!(self = [super initWithFrame:frame])) return nil;
    _scale = scale;
    _page = [VladPage new];
    _chosen = @[];
    self.wantsLayer = YES;
    _picture = [CALayer layer];
    _dim = [CALayer layer];
    _dim.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:circle_sharp() ? 0.6 : DIM].CGColor;
    _marks = [CALayer layer];
    _dyed = [CAShapeLayer layer];
    _frame = [CAShapeLayer layer];
    _light = [CALayer layer];
    _other = [CALayer layer];
    _pieces = [NSMutableArray array];
    _coming = [NSMutableDictionary dictionary];
    for (CALayer *l in @[_picture, _dim, _marks, _other, _dyed, _frame, _light]) {
        l.frame = self.bounds;
        l.contentsScale = scale;
        l.contentsGravity = kCAGravityResize;
        [self.layer addSublayer:l];
    }
    _dyed.fillColor = circle_ink(circle_sharp() ? 0.55 : 0.4).CGColor;
    _dyed.strokeColor = circle_ink(0.95).CGColor;
    _dyed.lineWidth = circle_sharp() ? 2 : 1;
    _frame.fillColor = circle_ink(0.12).CGColor;
    _frame.strokeColor = circle_white(0.95).CGColor;
    _frame.lineWidth = circle_sharp() ? 2.5 : 1.5;
    _frame.shadowColor = NSColor.blackColor.CGColor;
    _frame.shadowOpacity = 0.55;
    _frame.shadowRadius = 2;
    _frame.shadowOffset = CGSizeZero;
    _dim.opacity = 0;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityGroupRole;
    self.accessibilityLabel = vlad_say(@"Read the Screen. Command A selects all its text, T translates it, Escape closes", @"Leer la pantalla. Comando A selecciona todo su texto, T lo traduce, Escape cierra");
    return self;
}
- (void)dealloc { CGImageRelease(_still); }

- (NSString *)said {
    return vlad_say(@"Drag over the text to select it  ·  T: translate  ·  Elsewhere, for an area  ·  Hold on something to lift it  ·  Esc: close",
        @"Arrastra sobre el texto para seleccionarlo  ·  T: traducir  ·  Fuera de él, un área  ·  Mantén presionado algo para recortarlo  ·  Esc: cerrar");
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

// The picture is here: from now on it is what is on the screen, a little darker,
// and it is read.
- (void)showStill:(CGImageRef)still {
    CGImageRelease(_still);
    _still = CGImageRetain(still);
    [self in:0 do:^{ self->_picture.contents = (__bridge id)still; }];
    [self in:0.16 do:^{ self->_dim.opacity = 1; }];
    [self hint:self.said];
    [self sweep];
    if (circle_first && circle_first != self && !circle_first.done) [circle_later addObject:self];
    else [self read];
}

// ---- the line of light ----

// The colour of Appearance, as light: the same hue, pale and whole.
static NSColor *circle_bright(void) {
    VladSkin skin = vlad_skin_now();
    return [NSColor colorWithSRGBRed:skin.red + (1 - skin.red) * 0.55 green:skin.green + (1 - skin.green) * 0.55 blue:skin.blue + (1 - skin.blue) * 0.55 alpha:1];
}

- (CABasicAnimation *)down:(double)seconds {
    CABasicAnimation *go = [CABasicAnimation animationWithKeyPath:@"position.y"];
    go.fromValue = @(-TRAIL / 2);
    go.toValue = @(NSHeight(self.bounds) + TRAIL / 2);
    go.duration = seconds;
    return go;
}

// With less motion there is none, and the words fade in where they are.
- (void)sweep {
    if (circle_still()) return;
    CALayer *line = [CALayer layer];
    CAGradientLayer *trail = [CAGradientLayer layer];
    CALayer *edge = [CALayer layer];
    [self in:0 do:^{
        CGFloat w = NSWidth(self.bounds);
        // Out of sight, over the top, whenever it is not on its way.
        line.frame = NSMakeRect(0, -TRAIL, w, TRAIL);
        trail.frame = line.bounds;
        trail.colors = @[(id)circle_ink(0).CGColor, (id)circle_ink(0.1).CGColor, (id)circle_ink(0.42).CGColor];
        trail.locations = @[@0, @0.55, @1];
        trail.startPoint = CGPointMake(0.5, 0);
        trail.endPoint = CGPointMake(0.5, 1);
        edge.frame = NSMakeRect(0, TRAIL - 2, w, 2);
        edge.backgroundColor = circle_bright().CGColor;
        edge.shadowColor = circle_ink(1).CGColor;
        edge.shadowOpacity = 1;
        edge.shadowRadius = 10;
        edge.shadowOffset = CGSizeZero;
        [line addSublayer:trail];
        [line addSublayer:edge];
        [self->_light addSublayer:line];
    }];
    _began = CACurrentMediaTime();
    [line addAnimation:[self down:SWEEP] forKey:@"sweep"];
    __weak VladCircle *me = self;
    NSInteger turn = circle_turn;
    circle_after(SWEEP, ^{ if (turn == circle_turn) [me wait_calmly]; });
}

// There is still something to read: it goes on, slower and paler.
- (void)wait_calmly {
    CALayer *line = _light.sublayers.firstObject;
    if (_read || !line) return;
    [self in:0 do:^{ line.opacity = 0.6; }];
    CABasicAnimation *again = [self down:CALMER];
    again.repeatCount = HUGE_VALF;
    again.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [line addAnimation:again forKey:@"sweep"];
}

- (void)end_sweep {
    CALayer *line = _light.sublayers.firstObject;
    if (!line) return;
    // The first time down it is left to get to the foot; a later one fades.
    double left = _began + SWEEP - CACurrentMediaTime();
    __weak VladCircle *me = self;
    circle_after(MAX(0, left), ^{
        VladCircle *it = me;
        if (!it) return;
        [it in:0.3 do:^{ line.opacity = 0; }];
        circle_after(0.35, ^{
            [line removeAllAnimations];
            [line removeFromSuperlayer];
        });
    });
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
- (void)look:(NSRect)r on:(dispatch_queue_t)queue with:(NSArray<VladSpot *> *(*)(CGImageRef, CGFloat))how then:(void (^)(NSArray<VladSpot *> *))then {
    NSRect in = r;
    CGImageRef part = [self part:&in];
    NSInteger turn = circle_turn;
    CGFloat k = part ? CGImageGetWidth(part) / in.size.width : 1;
    dispatch_async(queue, ^{
        @autoreleasepool {
            // Closed before its turn came, nothing is spent on it.
            NSArray<VladSpot *> *found = turn == circle_turn ? how(part, k) : nil;
            CGImageRelease(part);
            for (VladSpot *one in found) one.at = NSMakeRect(in.origin.x + one.at.origin.x / k, in.origin.y + one.at.origin.y / k, one.at.size.width / k, one.at.size.height / k);
            dispatch_async(dispatch_get_main_queue(), ^{ if (turn == circle_turn) then(found); });
        }
    });
}

// Vision reads one thing at a time whatever it is asked. So the bands go one after
// another, and the one the pointer is on, which is what is wanted, does not wait.
static dispatch_queue_t circle_line(void) {
    static dispatch_queue_t line;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        line = dispatch_queue_create("vlad.circle", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    });
    return line;
}

- (void)read {
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    int count = MAX(1, MIN(6, (int)lround(h / BAND)));
    CGFloat each = h / count;
    _left = count + 1;
    _failed = YES;
    _read = NO;
    __weak VladCircle *me = self;
    CGFloat near = self.near;
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (int i = 0; i < count; i++) [order addObject:@(i)];
    [order sortWithOptions:NSSortStable usingComparator:^(NSNumber *a, NSNumber *b) {
        return [@(fabs((a.intValue + 0.5) * each - near)) compare:@(fabs((b.intValue + 0.5) * each - near))];
    }];
    for (NSNumber *one in order) {
        int i = one.intValue;
        BOOL soon = near > 0 && one == order.firstObject;
        // Of what two of them see, each keeps what has its middle in its own.
        CGFloat from = i ? i * each : -OVER, to = i == count - 1 ? h + OVER : (i + 1) * each;
        [self look:NSMakeRect(0, i * each - OVER, w, each + 2 * OVER) on:circle_line() with:vlad_circle_words then:^(NSArray<VladSpot *> *found) {
            VladCircle *it = me;
            if (!it) return;
            if (found) it->_failed = NO;
            it->_soon = soon;
            [it took:[found filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) {
                return NSMidY(one.at) >= from - 3 && NSMidY(one.at) < to + 3;
            }]]];
            it->_soon = NO;
        }];
    }
    [self look:self.bounds on:dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0) with:vlad_circle_codes then:^(NSArray<VladSpot *> *found) { [me took:found]; }];
}

- (void)took:(NSArray<VladSpot *> *)found {
    [self mark:[_page add:found ?: @[]]];
    _read = !--_left;
    // What is selected takes in what has just been read.
    if (_sel != SEL_NONE) {
        [self choose];
        if (!_down && circle_card) [self offer];
    }
    if (!_read) return;
    [self end_sweep];
    if (_wants) {
        _wants = NO;
        [self translate];
    }
    if (circle_first == self) {
        for (VladCircle *one in circle_later.allObjects) [one read];
        [circle_later removeAllObjects];
    }
    if (!_page.words.count && !_page.codes.count && _hint) {
        [self hint:_failed ? vlad_say(@"Couldn't read the screen  ·  Esc: close", @"No se pudo leer la pantalla  ·  Esc: cerrar")
            : vlad_say(@"No text on this screen  ·  Drag for an area  ·  Esc: close", @"No hay texto en esta pantalla  ·  Arrastra para un área  ·  Esc: cerrar")];
    }
    if (circle_unseen) return;
    NSUInteger n = _page.words.count;
    NSString *told = !n ? vlad_say(@"No text on this screen", @"No hay texto en esta pantalla")
        : [NSString stringWithFormat:n == 1 ? vlad_say(@"%lu word read", @"%lu palabra leída") : vlad_say(@"%lu words read", @"%lu palabras leídas"), (unsigned long)n];
    NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: told, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium)});
}

// The picture with its own light, only where "boxes" are: a hole in the darkness.
- (CALayer *)lit:(CGPathRef)boxes {
    CGRect in = CGRectIntersection(CGRectIntegral(CGPathGetBoundingBox(boxes)), self.bounds);
    CALayer *lit = [CALayer layer];
    if (CGRectIsEmpty(in)) return lit;
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    lit.frame = in;
    lit.contentsScale = _scale;
    lit.contents = (__bridge id)_still;
    lit.contentsRect = CGRectMake(in.origin.x / w, in.origin.y / h, in.size.width / w, in.size.height / h);
    CAShapeLayer *only = [CAShapeLayer layer];
    CGAffineTransform to = CGAffineTransformMakeTranslation(-in.origin.x, -in.origin.y);
    CGPathRef moved = CGPathCreateCopyByTransformingPath(boxes, &to);
    only.path = moved;
    CGPathRelease(moved);
    lit.mask = only;
    return lit;
}

// Shows what was just read: the words are lit, with an edge that is seen where all
// is dark already, and there is a line under what is a link or a frame around a
// code, as the light gets to them.
- (void)mark:(NSArray<VladSpot *> *)fresh {
    if (!fresh.count) return;
    CGFloat h = NSHeight(self.bounds), tall = h / 18;
    NSMutableDictionary<NSNumber *, NSMutableArray<VladSpot *> *> *slices = [NSMutableDictionary dictionary];
    for (VladSpot *one in fresh) {
        NSNumber *slice = @((int)(NSMidY(one.at) / tall));
        if (!slices[slice]) slices[slice] = [NSMutableArray array];
        [slices[slice] addObject:one];
    }
    double now = CACurrentMediaTime();
    for (NSNumber *slice in slices) {
        NSArray<VladSpot *> *here = slices[slice];
        CALayer *group = [CALayer layer];
        [self in:0 do:^{
            group.frame = self.bounds;
            NSArray<VladSpot *> *words = [here filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"code == NO"]];
            CAShapeLayer *veil = [CAShapeLayer layer];
            CGPathRef boxes = circle_boxes(circle_runs(words), 3, 2, 5);
            CGMutablePathRef all = CGPathCreateMutableCopy(boxes);
            for (VladSpot *one in here) if (one.code) CGPathAddRoundedRect(all, NULL, NSInsetRect(one.at, -4, -4), 8, 8);
            [group addSublayer:[self lit:all]];
            CGPathRelease(all);
            veil.path = boxes;
            CGPathRelease(boxes);
            veil.fillColor = circle_white(0.14).CGColor;
            veil.strokeColor = circle_ink(circle_sharp() ? 1 : 0.8).CGColor;
            veil.lineWidth = circle_sharp() ? 2 : 1;
            [group addSublayer:veil];
            CGMutablePathRef under = CGPathCreateMutable();
            for (VladSpot *one in here) {
                if (one.code) {
                    CGPathAddRoundedRect(under, NULL, NSInsetRect(one.at, -4, -4), 8, 8);
                } else if (one.link) {
                    CGPathMoveToPoint(under, NULL, NSMinX(one.at), NSMaxY(one.at) + 1);
                    CGPathAddLineToPoint(under, NULL, NSMaxX(one.at), NSMaxY(one.at) + 1);
                }
            }
            // With a white edge, so that it is seen over anything.
            for (int i = 0; i < 2 && !CGPathIsEmpty(under); i++) {
                CAShapeLayer *line = [CAShapeLayer layer];
                line.path = under;
                line.fillColor = nil;
                line.lineCap = kCALineCapRound;
                line.strokeColor = (i ? circle_ink(1) : circle_white(0.92)).CGColor;
                line.lineWidth = (i ? 2 : 4) + circle_sharp();
                [group addSublayer:line];
            }
            CGPathRelease(under);
            [self->_marks addSublayer:group];
        }];
        CABasicAnimation *comes = [CABasicAnimation animationWithKeyPath:@"opacity"];
        comes.fromValue = @0;
        comes.toValue = @1;
        comes.duration = 0.18;
        double passes = _began + SWEEP * ((slice.intValue + 1) * tall + TRAIL / 2) / (h + TRAIL);
        comes.beginTime = circle_still() || !_began || _soon ? now : MAX(now, passes);
        comes.fillMode = kCAFillModeBackwards;
        [group addAnimation:comes forKey:@"comes"];
    }
}

// ---- selecting ----

// All of the screen has been read.
- (BOOL)done { return _read; }

- (NSArray<VladSpot *> *)range {
    return [_page from:_from to:_to];
}

// What is selected, and the dye on it.
- (void)choose {
    switch (_sel) {
        case SEL_NONE: _chosen = @[]; break;
        case SEL_RANGE: _chosen = self.range; break;
        case SEL_ALL: _chosen = _page.words.count ? _page.words : _page.codes; break;
        case SEL_AREA: _chosen = [[_page within:_area] arrayByAddingObjectsFromArray:[_page codesWithin:_area]]; break;
        case SEL_CODE: _chosen = @[_from]; break;
    }
    // Of what is in another language, each piece goes whole: its words are others.
    if (_shows && _sel != SEL_NONE) {
        NSMutableArray<VladSpot *> *all = [NSMutableArray arrayWithArray:_chosen];
        for (VladPhrase *one in _pieces) {
            if (!one.other || ![one.words firstObjectCommonWithArray:_chosen]) continue;
            for (VladSpot *word in one.words) if (![all containsObject:word]) [all addObject:word];
        }
        [all sortUsingComparator:^(VladSpot *a, VladSpot *b) { return [@([self->_page.words indexOfObjectIdenticalTo:a]) compare:@([self->_page.words indexOfObjectIdenticalTo:b])]; }];
        _chosen = all;
    }
    _around = _sel == SEL_AREA ? _area : NSZeroRect;
    if (_sel != SEL_AREA) for (VladSpot *one in _chosen) _around = NSUnionRect(_around, one.at);
    CGPathRef boxes = circle_boxes(circle_runs(_chosen), 3, 2, 4);
    CGPathRef frame = _sel == SEL_AREA ? CGPathCreateWithRoundedRect(_area, MIN(4, _area.size.width / 2), MIN(4, _area.size.height / 2), NULL) : NULL;
    [self in:0 do:^{
        self->_dyed.path = boxes;
        self->_frame.path = frame;
    }];
    CGPathRelease(boxes);
    CGPathRelease(frame);
}

// The card for what is selected, or none.
- (void)offer {
    if (_sel == SEL_NONE || (_sel != SEL_AREA && !_chosen.count)) {
        [circle_card orderOut:nil];
        circle_card = nil;
        _told = nil;
        return;
    }
    BOOL back = NO;
    NSString *said = [self saying:&back];
    NSURL *link;
    for (VladSpot *one in _chosen) if (!link) link = one.link;
    if (!link) link = vlad_link_in(said);
    VladCardState state = said.length ? CARD_TEXT : !_read ? CARD_READING : _failed ? CARD_UNREADABLE : CARD_NOTHING;
    NSString *told = [NSString stringWithFormat:@"%d %d %@ %@", state, back, said, link.absoluteString];
    if (circle_card && [told isEqualToString:_told]) return;
    _told = told;
    _back = back;
    [self show:state text:said link:link];
    if (state != CARD_READING) return;
    NSInteger turn = circle_turn;
    circle_after(SLOW, ^{ if (turn == circle_turn) [circle_card slow]; });
}

- (void)put_away {
    _sel = SEL_NONE;
    _from = _to = _word = nil;
    _down = NO;
    [self choose];
}

- (void)all {
    if (!_page.words.count && !_page.codes.count) return;
    [self unhint];
    _sel = SEL_ALL;
    _down = NO;
    [self choose];
    [self offer];
}

// ---- the hand ----

// Over words the pointer is that of text, over a link or a code that of a link,
// and elsewhere the cross that draws an area.
- (NSCursor *)cursorAt:(NSPoint)p {
    VladSpot *one = [_page at:p];
    return one.link || one.code ? NSCursor.pointingHandCursor : one ? NSCursor.IBeamCursor : NSCursor.crosshairCursor;
}
- (void)point:(NSPoint)at { [_offer && NSPointInRect(at, _offer.frame) ? NSCursor.arrowCursor : [self cursorAt:at] set]; }
- (NSPoint)at:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    return NSMakePoint(circle_within(p.x, 0, NSWidth(self.bounds)), circle_within(p.y, 0, NSHeight(self.bounds)));
}
- (void)cursorUpdate:(NSEvent *)e { [self point:[self at:e]]; }
- (void)mouseMoved:(NSEvent *)e { [self point:[self at:e]]; }
- (void)mouseEntered:(NSEvent *)e {
    // Esc goes to where the pointer is, unless the card is there for it.
    if (circle_panels && !circle_card && !vlad_lifting() && !circle_unseen) [self.window makeKeyWindow];
    [self point:[self at:e]];
}
- (void)rightMouseDown:(NSEvent *)e { vlad_circle_end(); }
- (void)keyDown:(NSEvent *)e {
    BOOL held = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
    NSString *key = e.charactersIgnoringModifiers.lowercaseString;
    if (e.keyCode == 53 || (held && ([key isEqualToString:@"w"] || [key isEqualToString:@"q"] || [key isEqualToString:@"."]))) vlad_circle_end();
    else if (held && [key isEqualToString:@"a"]) [self all];
    else if (!held && ([key isEqualToString:@"t"] || e.keyCode == 17)) [self translate];
    else if (!held && _refused && ([key isEqualToString:@"w"] || e.keyCode == 13)) [self to_the_web];
    else if (!held && _lacks && ([key isEqualToString:@"d"] || e.keyCode == 2)) [self download];
    else if (!held && _offer && ([key isEqualToString:@"n"] || e.keyCode == 45)) [self no_offer];
}
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    // Neither ⌘W nor ⌘Q are for what is behind.
    if (!(e.modifierFlags & NSEventModifierFlagCommand)) return NO;
    [self keyDown:e];
    return YES;
}

// A press on no word that has not moved yet. Held still on a person or a thing, it
// comes out of the picture (lift.m); moved, it draws an area, and let go, the
// selection is away already.
- (void)press_on_nothing:(NSPoint)at {
    if (!_still) return;
    __weak VladCircle *me = self;
    vlad_lift_press_in(_still, nil, self, self.bounds, 0, at, ^(VladLiftSaid said) { [me lifted:said]; });
}
- (void)lifted:(VladLiftSaid)said {
    if (said == VLAD_LIFT_UP) {
        _down = NO;
        return;
    }
    if (said == VLAD_LIFT_DRAGGED) {
        // Out of the way of whoever is to take it, and gone once it is let go.
        _lent = YES;
        for (VladAside *p in circle_panels) p.ignoresMouseEvents = YES, p.alphaValue = 0;
    } else if (said == VLAD_LIFT_SAVING || said == VLAD_LIFT_TAKEN || (said == VLAD_LIFT_DONE && _lent)) {
        vlad_circle_end();
    }
}

- (void)mouseDown:(NSEvent *)e {
    if (!circle_panels) return;
    for (VladAside *p in circle_panels) if (p != self.window) [(VladCircle *)p.contentView put_away];
    [self unhint];
    [self no_offer];
    // Out of the way while the hand is at work; it comes back when it lets go.
    [circle_card orderOut:nil];
    circle_card = nil;
    _told = nil;
    if (!circle_unseen) [self.window makeKeyWindow];
    NSPoint p = [self at:e];
    VladSpot *hit = [_page at:p];
    _press = p;
    _down = YES;
    _moved = NO;
    _clicks = e.clickCount;
    _word = hit;
    // With Shift it goes on from where the selection began.
    _extends = (e.modifierFlags & NSEventModifierFlagShift) && _sel == SEL_RANGE;
    if (_extends) {
        _to = hit && !hit.code ? hit : [_page near:p block:_from.block];
        _word = _from;
    } else if (hit && !hit.code && _clicks == 2) {
        _sel = SEL_RANGE;
        _from = _to = hit;
    } else if (hit && !hit.code && _clicks > 2) {
        NSArray<VladSpot *> *paragraph = [_page paragraph:hit];
        _sel = SEL_RANGE;
        _from = paragraph.firstObject;
        _to = paragraph.lastObject;
    } else {
        _sel = SEL_NONE;
        _from = _to = nil;
        if (!hit && _clicks == 1 && !(e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift))) [self press_on_nothing:p];
    }
    [self choose];
}

- (void)mouseDragged:(NSEvent *)e {
    if (!_down) return;
    NSPoint p = [self at:e];
    if (!_moved && hypot(p.x - _press.x, p.y - _press.y) < 3) return;
    _moved = YES;
    if (_word && !_word.code) {
        // From a word, the text in the order it is read.
        if (_sel != SEL_RANGE) _sel = SEL_RANGE, _from = _word;
        VladSpot *to = [_page near:p block:_from.block];
        // A whole paragraph was taken: it stays in, whichever way it goes on.
        if (_clicks > 2 && !_extends) {
            NSArray<VladSpot *> *words = _page.words, *paragraph = [_page paragraph:_word];
            BOOL back = [words indexOfObjectIdenticalTo:to] < [words indexOfObjectIdenticalTo:paragraph.firstObject];
            BOOL in = [paragraph indexOfObjectIdenticalTo:to] != NSNotFound;
            _from = back ? paragraph.lastObject : paragraph.firstObject;
            if (in) to = paragraph.lastObject;
        }
        _to = to;
    } else {
        _sel = SEL_AREA;
        _area = NSMakeRect(MIN(p.x, _press.x), MIN(p.y, _press.y), fabs(p.x - _press.x), fabs(p.y - _press.y));
    }
    [self choose];
}

- (void)mouseUp:(NSEvent *)e {
    if (!_down) return;
    _down = NO;
    // A click on a link or a code offers to open it. Nothing opens by itself.
    if (!_moved && !_extends && _clicks == 1 && _word.link) {
        _sel = _word.code ? SEL_CODE : SEL_RANGE;
        _from = _to = _word;
    } else if (!_moved && _word.code) {
        _sel = SEL_CODE;
        _from = _word;
    }
    if (_sel == SEL_AREA && (NSWidth(_area) < 6 || NSHeight(_area) < 6)) _sel = SEL_NONE;
    [self choose];
    [self offer];
}

- (void)show:(VladCardState)state text:(NSString *)text link:(NSURL *)link {
    VladCircleCard *card = circle_card;
    BOOL fresh = !card;
    if (fresh) circle_card = card = [[VladCircleCard alloc] initFrom:self];
    card.area = _sel == SEL_AREA;
    card.back = _back;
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
        // It comes out of what was selected, not from nowhere.
        CGFloat dx = NSMidX(r) < NSMinX(_around) ? 8 : NSMidX(r) > NSMaxX(_around) ? -8 : 0, dy = NSMinY(r) >= NSMaxY(_around) ? 8 : NSMaxY(r) <= NSMinY(_around) ? -8 : 0;
        [card setFrame:still ? at : NSOffsetRect(at, dx, dy) display:YES];
        card.alphaValue = 0;
        [card orderFrontRegardless];
        [card makeKeyWindow];
    } else {
        // Growing, it never goes over what was selected.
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

// The rectangle that was drawn, as a picture.
- (NSData *)cut:(NSRect *)where {
    NSRect r = _area;
    CGImageRef part = [self part:&r];
    if (!part) return nil;
    NSData *png = [[[NSBitmapImageRep alloc] initWithCGImage:part] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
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
    if (what == DO_TRANSLATE) {
        [self translate];
        return;
    }
    vlad_circle_end();
    if (what == DO_OPEN) {
        vlad_circle_open(link);
    } else if (what == DO_COPY) {
        vlad_keep_text(text, vlad_changes());
        vlad_tell(VLAD_SHOT, VLAD_SHOT_DONE, 0);
    } else {
        vlad_circle_send(text, NO);
    }
}

// ---- in another language ----

// What is selected, as it is read now. "back" if some of it is in another language.
- (NSString *)saying:(BOOL *)back {
    if (!_shows) return vlad_page_text(_chosen);
    NSMutableArray<VladSpot *> *plain = [NSMutableArray array];
    NSMutableString *all = [NSMutableString string];
    VladPhrase *last = nil;
    void (^flush)(void) = ^{
        if (plain.count) [all appendFormat:@"%@%@", all.length ? @"\n" : @"", vlad_page_text(plain)];
        [plain removeAllObjects];
    };
    for (VladSpot *word in _chosen) {
        VladPhrase *in = nil;
        for (VladPhrase *one in _pieces) if (one.other && [one.words indexOfObjectIdenticalTo:word] != NSNotFound) in = one;
        if (!in) [plain addObject:word];
        else if (in != last) flush(), [all appendFormat:@"%@%@", all.length ? @"\n" : @"", in.other], *back = YES;
        last = in;
    }
    flush();
    return all;
}

// What of the screen shows: that of the other language, or that there was.
- (void)turn:(BOOL)shows {
    _shows = shows;
    [self in:0.22 do:^{
        self->_other.opacity = shows ? 1 : 0;
        // All of it is read as the page it is, with its own light.
        BOOL page = shows && self->_whole;
        self->_dim.opacity = page ? 0 : 1;
        self->_marks.opacity = page ? 0 : 1;
    }];
}

- (void)tell_tongue {
    if (circle_card) return;
    NSString *of = _tongue ? [[NSLocale localeWithLocaleIdentifier:vlad_in_spanish() ? @"es" : @"en"] localizedStringForLanguageCode:_tongue] : nil;
    // Said while one waits, which is when it matters.
    if (_refused && _lacks) {
        [self hint:[NSString stringWithFormat:vlad_say(@"This Mac doesn't have %@ yet  ·  D: download it  ·  W: on the web  ·  Esc: close", @"Este Mac aún no tiene %@  ·  D: descargarlo  ·  W: en la web  ·  Esc: cerrar"), of ?: vlad_say(@"it", @"ese idioma")]];
    } else if (_refused) {
        [self hint:[NSString stringWithFormat:vlad_say(@"This Mac can't translate %@  ·  W: on the web  ·  Esc: close", @"Este Mac no puede traducir %@  ·  W: en la web  ·  Esc: cerrar"), of ?: vlad_say(@"this", @"esto")]];
    } else if (_asked && _lacks) {
        [self hint:vlad_say(@"Translating on this Mac…  ·  D: download a faster one  ·  Esc: close", @"Traduciendo en este Mac…  ·  D: descargar una más rápida  ·  Esc: cerrar")];
    } else if (_asked) {
        [self hint:vlad_say(@"Translating on this Mac…  ·  Esc: close", @"Traduciendo en este Mac…  ·  Esc: cerrar")];
    } else if (!_shows) {
        [self hint:vlad_say(@"The original  ·  T: translated  ·  Esc: close", @"El original  ·  T: traducido  ·  Esc: cerrar")];
    } else if (of && _lacks) {
        [self hint:[NSString stringWithFormat:vlad_say(@"Translated from %@ on this Mac  ·  T: the original  ·  D: download a faster one  ·  Esc: close", @"Traducido del %@ en este Mac  ·  T: el original  ·  D: descargar una más rápida  ·  Esc: cerrar"), of]];
    } else {
        [self hint:of ? [NSString stringWithFormat:vlad_say(@"Translated from %@ on this Mac  ·  T: the original  ·  ⌘A: select all  ·  Esc: close", @"Traducido del %@ en este Mac  ·  T: el original  ·  ⌘A: seleccionar todo  ·  Esc: cerrar"), of]
            : vlad_say(@"Nothing here to translate  ·  Esc: close", @"Aquí no hay nada que traducir  ·  Esc: cerrar")];
    }
}

// The first time that the slow one is used, and never again: the foot has little
// room to say what it is about. Nothing waits for it.
- (void)quicker {
    if (!vlad_tongues_offer()) return;
    CGFloat wide = CARD_W - 2 * PAD, y = PAD, half = (wide - BETWEEN) / 2;
    VladCircleRoot *all = [[VladCircleRoot alloc] initWithFrame:NSMakeRect(0, 0, CARD_W, 10)];
    all.wantsLayer = YES;
    all.layer.cornerRadius = 22;
    all.layer.cornerCurve = kCACornerCurveContinuous;
    all.layer.backgroundColor = [NSColor colorWithSRGBRed:0.05 green:0.02 blue:0.03 alpha:0.94].CGColor;
    all.layer.borderWidth = 1;
    all.layer.borderColor = circle_white(circle_sharp() ? 0.6 : 0.18).CGColor;
    NSArray<NSString *> *said = @[vlad_say(@"There is a much faster translation", @"Hay una traducción mucho más rápida"),
        vlad_say(@"macOS downloads its languages once, and what you translate still never leaves your Mac. It's in Settings too.",
            @"macOS descarga sus idiomas una sola vez, y lo que traduces sigue sin salir de tu Mac. También está en Ajustes.")];
    for (NSString *each in said) {
        BOOL title = each == said[0];
        NSTextField *words = [NSTextField wrappingLabelWithString:each];
        words.selectable = NO;
        words.font = [NSFont systemFontOfSize:WORDS weight:title ? NSFontWeightSemibold : NSFontWeightRegular];
        words.textColor = circle_white(title ? 1 : 0.86);
        words.frame = NSMakeRect(PAD, y, wide, ceil([words sizeThatFits:NSMakeSize(wide, CGFLOAT_MAX)].height));
        [all addSubview:words];
        y = NSMaxY(words.frame) + (title ? 4 : 12);
    }
    VladCircleDo *yes = [[VladCircleDo alloc] initWithFrame:NSMakeRect(PAD, y, half, ROW)];
    yes.symbol = @"arrow.down.circle", yes.words = vlad_say(@"Download", @"Descargar"), yes.cap = @"D", yes.leads = YES;
    yes.target = self, yes.action = @selector(download);
    VladCircleDo *no = [[VladCircleDo alloc] initWithFrame:NSMakeRect(PAD + half + BETWEEN, y, half, ROW)];
    no.symbol = @"xmark", no.words = vlad_say(@"Not Now", @"Ahora no"), no.cap = @"N";
    no.target = self, no.action = @selector(no_offer);
    [all addSubview:yes];
    [all addSubview:no];
    CGFloat tall = y + ROW + PAD;
    // Over the foot, which goes on saying how it is going.
    all.frame = NSMakeRect(round((NSWidth(self.bounds) - CARD_W) / 2), round(NSHeight(self.bounds) * 0.86) - 12 - tall, CARD_W, tall);
    all.accessibilityElement = YES;
    all.accessibilityRole = NSAccessibilityGroupRole;
    all.accessibilityLabel = [said componentsJoinedByString:@". "];
    _offer = all;
    [self addSubview:all];
    if (!circle_still()) {
        CABasicAnimation *comes = [CABasicAnimation animationWithKeyPath:@"opacity"];
        comes.fromValue = @0;
        comes.duration = 0.2;
        [all.layer addAnimation:comes forKey:@"comes"];
    }
    if (circle_unseen) return;
    NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: all.accessibilityLabel, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium)});
}
- (void)no_offer {
    if (!_offer) return;
    [_offer removeFromSuperview];
    _offer = nil;
    // Its button may have had the keys.
    [self.window makeFirstResponder:self];
}

// macOS asks in a window of its own, which would be under this one.
- (void)download {
    NSString *from = _lacks, *to = _into;
    vlad_circle_end();
    vlad_translate_get(from, to);
}

- (void)to_the_web {
    NSString *text = _refused;
    vlad_circle_end();
    vlad_circle_send(text, YES);
}

- (void)translate {
    if (!circle_panels || !_still) return;
    if (!_read) {
        _wants = YES;
        [self hint:vlad_say(@"Translating as soon as it is read…  ·  Esc: close", @"Se traduce apenas termine de leer…  ·  Esc: cerrar")];
        return;
    }
    NSArray<VladSpot *> *chosen = _chosen;
    BOOL all = !chosen.count;
    NSMutableArray<VladPhrase *> *fresh = [NSMutableArray array];
    for (VladPhrase *one in vlad_pieces(_page.words)) {
        if (!all && ![one.words firstObjectCommonWithArray:chosen]) continue;
        BOOL had = NO;
        for (VladPhrase *other in _pieces) had = had || other.words.firstObject == one.words.firstObject;
        if (!had) [fresh addObject:one];
    }
    [circle_card orderOut:nil];
    circle_card = nil;
    _told = nil;
    [self put_away];
    if (!circle_unseen) [self.window makeKeyWindow];
    // It is all there: seen, or taken back.
    if (!fresh.count) {
        [self turn:_pieces.count ? !_shows : NO];
        [self tell_tongue];
        return;
    }
    _whole = _whole || all;
    _refused = _lacks = nil;
    [self turn:YES];
    // What is by the pointer goes first.
    NSPoint from = circle_unseen ? NSMakePoint(0, MAX(0, self.near)) : [self convertPoint:[self.window convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
    double (^off)(VladPhrase *) = ^double(VladPhrase *one) {
        return hypot(MAX(0, MAX(NSMinX(one.at) - from.x, from.x - NSMaxX(one.at))) / 3, MAX(0, MAX(NSMinY(one.at) - from.y, from.y - NSMaxY(one.at))));
    };
    [fresh sortWithOptions:NSSortStable usingComparator:^(VladPhrase *a, VladPhrase *b) { return [@(off(a)) compare:@(off(b))]; }];
    [_pieces addObjectsFromArray:fresh];
    for (VladPhrase *one in fresh) [self wait_for:one];
    _asked++;
    [self tell_tongue];
    __weak VladCircle *me = self;
    NSInteger turn = circle_turn;
    __block BOOL over = NO;
    NSTask *task = vlad_translate(vlad_translate_tongue(), [fresh valueForKey:@"text"], vlad_in_spanish(), ^(NSDictionary *told) {
        VladCircle *it = me;
        if (!it || over || turn != circle_turn) return;
        NSNumber *at = [told isKindOfClass:NSDictionary.class] ? told[@"at"] : nil;
        if (told[@"from"]) it->_tongue = told[@"from"], it->_into = told[@"to"];
        if (told[@"slow"] && it->_into && !it->_lacks) {
            it->_lacks = told[@"slow"];
            [it tell_tongue];
            [it quicker];
        }
        if (at && at.unsignedIntegerValue < fresh.count && [told[@"text"] isKindOfClass:NSString.class]) [it put:fresh[at.unsignedIntegerValue] as:told[@"text"]];
        if (told[@"error"]) {
            if (told[@"tongue"]) it->_tongue = told[@"tongue"];
            it->_lacks = it->_into && [told[@"error"] isEqual:@"missing"] ? told[@"tongue"] : nil;
            it->_refused = [[fresh valueForKey:@"text"] componentsJoinedByString:@"\n"];
        }
        if (told && !told[@"done"]) return;
        over = YES;
        [it came:fresh];
    });
    if (task) [circle_tasks addObject:task];
    else if (!over && !circle_unseen) {
        _refused = [[fresh valueForKey:@"text"] componentsJoinedByString:@"\n"];
        [self came:fresh];
    }
}

- (void)translate_soon { _wants = YES; }

// It is on its way: a light in the colour of Appearance over it, that breathes.
- (void)wait_for:(VladPhrase *)one {
    CALayer *veil = [CALayer layer];
    [self in:0 do:^{
        veil.frame = NSInsetRect(one.at, -3, -2);
        veil.cornerRadius = 4;
        veil.backgroundColor = circle_ink(circle_sharp() ? 0.45 : 0.28).CGColor;
        [self->_other addSublayer:veil];
    }];
    if (!circle_still()) {
        CABasicAnimation *breathes = [CABasicAnimation animationWithKeyPath:@"opacity"];
        breathes.fromValue = @1;
        breathes.toValue = @0.35;
        breathes.duration = 0.7;
        breathes.autoreverses = YES;
        breathes.repeatCount = HUGE_VALF;
        breathes.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [veil addAnimation:breathes forKey:@"breathes"];
    }
    _coming[@((uintptr_t)one)] = veil;
}
- (void)no_longer:(VladPhrase *)one {
    CALayer *veil = _coming[@((uintptr_t)one)];
    [_coming removeObjectForKey:@((uintptr_t)one)];
    [veil removeAllAnimations];
    [self in:0.2 do:^{ veil.opacity = 0; }];
    circle_after(0.25, ^{ [veil removeFromSuperlayer]; });
}

- (void)put:(VladPhrase *)one as:(NSString *)text {
    if (one.other || !text.length) return;
    one.other = text;
    vlad_piece_look(one, _still, self.bounds.size);
    CALayer *layer = vlad_piece_layer(one, _scale);
    [self in:0 do:^{ [self->_other addSublayer:layer]; }];
    if (!circle_still()) {
        CABasicAnimation *comes = [CABasicAnimation animationWithKeyPath:@"opacity"];
        comes.fromValue = @0;
        comes.duration = 0.2;
        [layer addAnimation:comes forKey:@"comes"];
    }
    [self no_longer:one];
}

// All there was to come has. What did not was in the right language already.
- (void)came:(NSArray<VladPhrase *> *)fresh {
    _asked--;
    BOOL some = NO;
    for (VladPhrase *one in fresh) if (!one.other) [self no_longer:one];
    for (VladPhrase *one in _pieces) some = some || one.other;
    if (_refused) [_pieces filterUsingPredicate:[NSPredicate predicateWithFormat:@"other != nil"]];
    if (!some) {
        _tongue = _refused ? _tongue : nil;
        _whole = NO;
        [self turn:NO];
        _shows = !_refused;
    }
    [self tell_tongue];
    if (circle_unseen) return;
    NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: some ? vlad_say(@"Translated", @"Traducido") : vlad_say(@"Not translated", @"Sin traducir"), NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium)});
}
@end

// ---- from outside ----

// Blood writes the address, as it does for the launcher.
void vlad_circle_send(NSString *text, BOOL translate) {
    circle_sent = text;
    uint64_t how = !translate ? VLAD_CIRCLE_SEARCH : vlad_reads_as(text, vlad_in_spanish()) ? VLAD_CIRCLE_BACK : VLAD_CIRCLE_TRANSLATE;
    vlad_tell(VLAD_CIRCLE, how, [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
}

// Looked at again: only what a browser or the mail app takes.
void vlad_circle_open(NSURL *link) {
    NSURL *safe = vlad_address(link.absoluteString ?: @"");
    if (circle_unseen || circle_quiet) circle_opened = safe;
    else if (safe) [NSWorkspace.sharedWorkspace openURL:safe];
}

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
    // Another desktop, with something of it in the hand: it is out of sight
    // already, and goes when that is let go.
    if (!circle_panels || vlad_lift_carrying()) return;
    circle_turn++;
    for (NSTask *one in circle_tasks) if (one.running) [one terminate];
    circle_tasks = nil;
    NSMutableArray<VladAside *> *gone = circle_panels;
    if (circle_card) [gone addObject:circle_card];
    circle_panels = nil;
    circle_card = nil;
    circle_first = nil;
    circle_later = nil;
    vlad_lift_end();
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
    p.title = vlad_say(@"Read the Screen", @"Leer la pantalla");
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
            NSData *raw = [NSData dataWithContentsOfFile:file];
            [NSFileManager.defaultManager removeItemAtPath:file error:nil];
            CGImageSourceRef from = raw ? CGImageSourceCreateWithData((__bridge CFDataRef)raw, NULL) : NULL;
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

// The same, all of it in another language as soon as it is read.
uint64_t vlad_circle_translate(void) {
    if (circle_panels) return 0;
    uint64_t opened = vlad_circle();
    [circle_first translate_soon];
    return opened;
}

uint64_t vlad_circle(void) {
    if (circle_panels) {
        // Nothing can be in the hand with the button up.
        if (vlad_lift_carrying() && !(NSEvent.pressedMouseButtons & 1)) vlad_lift_drop();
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
    [first point:NSMakePoint(-1, -1)];
    first.near = NSMaxY(first.window.frame) - NSEvent.mouseLocation.y;
    circle_first = first;
    circle_later = [NSHashTable weakObjectsHashTable];
    circle_tasks = [NSMutableArray array];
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
    // The model is readied while the picture is taken.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            CGContextRef blank = CGBitmapContextCreate(NULL, 64, 64, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
            CGImageRef none = CGBitmapContextCreateImage(blank);
            vlad_circle_words(none, 1);
            vlad_circle_codes(none, 1);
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
    circle_tasks = [NSMutableArray array];
    VladCircle *view = circle_on((NSRect){NSZeroPoint, size}, 2, top);
    if (still) [view showStill:still];
    return view;
}
