// What can be done with what a picture of the screen holds, under it as it hangs:
// copy its text, search it, translate it or open its link or its code. catch.m
// has it read once it hangs, and does what is pressed.
#import "vlad.h"
#import <QuartzCore/QuartzCore.h>

enum { MORE_TILE = 40, MORE_PILL = 28, MORE_GAP = 4, MORE_ROUND = 12 };

static CGFloat round_to(CGFloat v) { return round(v * 2) / 2; }
static BOOL more_sharp(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast; }

// White on a veil, brighter under the pointer and more when pressed: a symbol
// over its word, or beside it on a pill, and after it where a link goes.
@interface VladMoreButton : NSButton
@property (copy) NSString *symbol, *words, *host;
@property BOOL tile, over;
@end

@implementation VladMoreButton
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)isFlipped { return YES; }
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *old in self.trackingAreas) [self removeTrackingArea:old];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { self.over = self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e {
    self.over = NO;
    self.needsDisplay = YES;
}
- (void)drawRect:(NSRect)dirty {
    NSRect all = self.bounds;
    CGFloat round = self.tile ? MORE_ROUND : NSHeight(all) / 2;
    [[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:self.highlighted ? 0.3 : self.over ? 0.22 : 0.13] setFill];
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:all xRadius:round yRadius:round];
    [shape fill];
    if (more_sharp()) {
        [[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.7] setStroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(all, 0.5, 0.5) xRadius:round yRadius:round] stroke];
    }
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:self.tile ? 13 : 11.5 weight:NSFontWeightSemibold]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
    NSImage *icon = [[NSImage imageWithSystemSymbolName:self.symbol accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSDictionary *ink = @{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold], NSForegroundColorAttributeName: NSColor.whiteColor};
    NSSize word = [self.words sizeWithAttributes:ink];
    void (^symbol)(CGFloat, CGFloat) = ^(CGFloat x, CGFloat mid) {
        [icon drawInRect:NSMakeRect(x, round_to(mid - icon.size.height / 2), icon.size.width, icon.size.height)
            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    };
    if (self.tile) {
        symbol(round_to(NSMidX(all) - icon.size.width / 2), 14);
        [self.words drawAtPoint:NSMakePoint(round_to(NSMidX(all) - word.width / 2), NSHeight(all) - word.height - 5) withAttributes:ink];
        return;
    }
    // Where it goes is what must be seen whole: cut by its start, never its end.
    NSMutableParagraphStyle *cut = [NSMutableParagraphStyle new];
    cut.lineBreakMode = NSLineBreakByTruncatingHead;
    NSDictionary *less = @{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.85], NSParagraphStyleAttributeName: cut};
    CGFloat lead = icon.size.width + 6 + word.width, rest = self.host.length ? 7 + [self.host sizeWithAttributes:less].width : 0;
    CGFloat x = round_to(MAX(10, NSMidX(all) - (lead + rest) / 2)), y = round_to(NSMidY(all) - word.height / 2);
    symbol(x, NSMidY(all));
    [self.words drawAtPoint:NSMakePoint(x + icon.size.width + 6, y) withAttributes:ink];
    if (self.host.length) [self.host drawInRect:NSMakeRect(x + lead + 7, y, NSWidth(all) - x - lead - 17, word.height) withAttributes:less];
}
@end

@implementation VladMore {
    NSArray<VladMoreButton *> *_buttons;
    VladMoreButton *_copy;
}
- (BOOL)isFlipped { return YES; }

- (VladMoreButton *)button:(SEL)does symbol:(NSString *)symbol words:(NSString *)words said:(NSString *)said target:(id)target {
    VladMoreButton *one = [[VladMoreButton alloc] initWithFrame:NSZeroRect];
    one.bordered = NO;
    one.target = target;
    one.action = does;
    one.symbol = symbol;
    one.words = words;
    one.toolTip = one.accessibilityLabel = said;
    one.wantsLayer = YES;
    [self addSubview:one];
    return one;
}

// Only what applies: nothing at all if it holds no text and no code.
+ (instancetype)moreFor:(NSArray<VladSpot *> *)seen codes:(NSArray<VladSpot *> *)codes width:(CGFloat)width target:(id)target {
    VladPage *page = [VladPage new];
    [page add:codes ?: @[]];
    // What is read inside a code is its pattern, not text.
    [page add:[seen ?: @[] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) {
        NSPoint middle = NSMakePoint(NSMidX(one.at), NSMidY(one.at));
        for (VladSpot *code in codes) if (NSPointInRect(middle, code.at)) return NO;
        return YES;
    }]]];
    NSString *text = page.words.count ? vlad_page_text(page.words) : @"";
    NSUInteger (^count)(NSCharacterSet *) = ^(NSCharacterSet *of) {
        NSUInteger n = 0;
        for (NSUInteger i = 0; i < text.length && n < 2; i++) n += [of characterIsMember:[text characterAtIndex:i]];
        return n;
    };
    BOOL words = count(NSCharacterSet.alphanumericCharacterSet) > 1, letters = count(NSCharacterSet.letterCharacterSet) > 1;
    NSURL *link = nil, *coded = nil;
    for (VladSpot *one in page.codes) coded = coded ?: one.link;
    for (VladSpot *one in page.words) link = link ?: one.link;
    link = coded ?: link ?: (words ? vlad_link_in(text) : nil);
    NSString *held = words ? text : vlad_page_text(page.codes);
    if (!held.length) return nil;

    VladMore *more = [[VladMore alloc] initWithFrame:NSZeroRect];
    more->_text = held;
    more->_link = link;
    NSMutableArray<VladMoreButton *> *row = [NSMutableArray array];
    more->_copy = [more button:@selector(copyText) symbol:@"doc.on.doc" words:words ? vlad_say(@"Copy Text", @"Copiar texto") : vlad_say(@"Copy Code", @"Copiar código")
        said:words ? vlad_say(@"Copy Text", @"Copiar texto") : vlad_say(@"Copy Code", @"Copiar código") target:target];
    [row addObject:more->_copy];
    if (words) [row addObject:[more button:@selector(search) symbol:@"magnifyingglass" words:vlad_say(@"Search", @"Buscar") said:vlad_say(@"Search the Web", @"Buscar en la web") target:target]];
    if (words && letters) [row addObject:[more button:@selector(translate) symbol:@"translate" words:vlad_say(@"Translate", @"Traducir") said:vlad_say(@"Translate on the Web", @"Traducir en la web") target:target]];

    // One alone is a pill; two or three share the row as tiles.
    CGFloat each = (width - MORE_GAP * (row.count - 1)) / row.count, tall = row.count > 1 ? MORE_TILE : MORE_PILL;
    for (NSUInteger i = 0; i < row.count; i++) {
        row[i].tile = row.count > 1;
        row[i].frame = NSMakeRect(round(i * (each + MORE_GAP)), 0, round(each), tall);
    }
    CGFloat height = tall;
    if (link) {
        NSString *host = vlad_host_of(link), *open = vlad_say(@"Open Link", @"Abrir enlace");
        VladMoreButton *go = [more button:@selector(openLink) symbol:coded ? @"qrcode" : @"safari" words:open said:[NSString stringWithFormat:@"%@, %@", open, host] target:target];
        go.host = host;
        go.frame = NSMakeRect(0, height + MORE_GAP, width, MORE_PILL);
        [row addObject:go];
        height += MORE_GAP + MORE_PILL;
    }
    more->_buttons = row;
    more.frame = NSMakeRect(0, 0, width, height);
    return more;
}

- (NSArray<NSButton *> *)buttons { return _buttons; }

// They come one after another, rising a little; with less motion they only fade.
- (void)appear:(BOOL)calm {
    self.hidden = NO;
    for (NSUInteger i = 0; i < _buttons.count; i++) {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"], *rise = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        fade.fromValue = @0;
        rise.fromValue = @4;
        rise.toValue = @0;
        for (CABasicAnimation *one in calm ? @[fade] : @[fade, rise]) {
            one.duration = 0.22;
            one.beginTime = CACurrentMediaTime() + (calm ? 0 : 0.04 * i);
            one.fillMode = kCAFillModeBackwards;
            one.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [_buttons[i].layer addAnimation:one forKey:one.keyPath];
        }
    }
}

- (void)copied {
    _copy.symbol = @"checkmark";
    _copy.words = vlad_say(@"Copied", @"Copiado");
    _copy.accessibilityLabel = _copy.toolTip = _copy.words;
    _copy.needsDisplay = YES;
}

// For VoiceOver, which finds the picture and not what is under it.
- (NSArray<NSAccessibilityCustomAction *> *)custom {
    NSMutableArray *all = [NSMutableArray array];
    for (VladMoreButton *one in _buttons) [all addObject:[[NSAccessibilityCustomAction alloc] initWithName:one.accessibilityLabel target:one.target selector:one.action]];
    return all;
}
@end
