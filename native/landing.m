// Where a card or a picture of the screen is dropped to be converted. The panel
// leaves while something of Vlad's is carried, and Blood does not run meanwhile:
// this black comes out of the island in its place, and goes when it is let go of.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

#import "vlad.h"

enum { LANDING_W = 236, LANDING_H = 46, LANDING_AIR = 6 };

@interface VladLanding : NSView
@property(copy) NSArray<NSString *> *paths;
/// No folder of their own: what comes out goes to Downloads.
@property BOOL loose;
/// The pointer has been outside: a card pulled from right under it is not dropped at once.
@property BOOL ready;
@property BOOL landed;
@end

@implementation VladLanding {
    CALayer *_plate;
    NSStackView *_words;
    BOOL _lit;
}
// "top" is what the notch hides of it; a loose one is apart from the edge.
- (instancetype)initWithSize:(NSSize)size top:(CGFloat)top apart:(BOOL)apart {
    if (!(self = [super initWithFrame:(NSRect){NSZeroPoint, size}])) return nil;
    self.wantsLayer = YES;
    self.layer.masksToBounds = YES;
    _plate = [CALayer layer];
    _plate.frame = self.bounds;
    _plate.backgroundColor = NSColor.blackColor.CGColor;
    _plate.cornerCurve = kCACornerCurveContinuous;
    _plate.cornerRadius = apart ? size.height / 2 : 18;
    // From below: the lower corners are the first two.
    if (!apart) _plate.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    [self.layer addSublayer:_plate];
    NSImageSymbolConfiguration *how = [NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightSemibold];
    NSImageView *icon = [NSImageView imageViewWithImage:[[NSImage imageWithSystemSymbolName:@"arrow.triangle.2.circlepath" accessibilityDescription:nil] imageWithSymbolConfiguration:how]];
    icon.contentTintColor = NSColor.whiteColor;
    NSTextField *said = [NSTextField labelWithString:vlad_say(@"Drop to Convert", @"Suelta para convertir")];
    said.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    said.textColor = NSColor.whiteColor;
    _words = [NSStackView stackViewWithViews:@[icon, said]];
    _words.spacing = 8;
    NSSize fit = _words.fittingSize;
    _words.frame = NSMakeRect(round((size.width - fit.width) / 2), round((size.height - top - fit.height) / 2), fit.width, fit.height);
    [self addSubview:_words];
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    return self;
}

- (void)light:(BOOL)on {
    if (on == _lit) return;
    _lit = on;
    VladSkin skin = vlad_skin_now();
    _plate.backgroundColor = (on ? [NSColor colorWithSRGBRed:skin.red * 0.8 green:skin.green * 0.8 blue:skin.blue * 0.8 alpha:1] : NSColor.blackColor).CGColor;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info { return [self draggingUpdated:info]; }
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {
    BOOL takes = info.draggingSource && self.ready && !self.landed;
    [self light:takes];
    return takes ? NSDragOperationCopy : NSDragOperationNone;
}
- (void)draggingExited:(id<NSDraggingInfo>)info {
    self.ready = YES;
    [self light:NO];
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)info { return info.draggingSource && self.ready; }
// What was dropped is told once the drag is over: see "vlad_landing_end".
- (BOOL)performDragOperation:(id<NSDraggingInfo>)info { return self.landed = info.draggingSource && self.ready; }
@end

NSView *vlad_landing_new(NSArray<NSPasteboardItem *> *items, BOOL loose, NSSize size, CGFloat top, BOOL apart) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSPasteboardItem *item in items) {
        NSString *address = [item stringForType:NSPasteboardTypeFileURL];
        NSString *path = address ? [NSURL URLWithString:address].path : nil;
        if (path) [paths addObject:path];
    }
    // Text, or what goes to no other format, has nowhere to land.
    if (!paths.count || !vlad_converts(paths)) return nil;
    VladLanding *one = [[VladLanding alloc] initWithSize:size top:top apart:apart];
    one.paths = paths;
    one.loose = loose;
    return one;
}

static VladAside *landing_window;

void vlad_landing_show(NSArray<NSPasteboardItem *> *items, BOOL loose, NSScreen *screen) {
    [landing_window orderOut:nil];
    landing_window = nil;
    // A card comes out of the panel, wherever that is; a picture, out of the top of its screen.
    NSRect body = vlad_body();
    BOOL apart, calm = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    CGFloat top = 0, x, y;
    if (screen) {
        apart = vlad_rest_on(screen) == VLAD_PILL;
        x = NSMidX(screen.frame);
        y = NSMaxY(screen.frame);
    } else {
        screen = vlad_panel().screen ?: NSScreen.mainScreen;
        x = NSMidX(body);
        y = MIN(NSMaxY(body), NSMaxY(screen.frame));
        apart = y < NSMaxY(screen.frame) - 1;
    }
    if (screen.safeAreaInsets.top > 0 && y > NSMaxY(screen.frame) - screen.safeAreaInsets.top) top = screen.safeAreaInsets.top;
    if (apart) y -= LANDING_AIR + top, top = 0;
    NSSize size = NSMakeSize(MAX(LANDING_W, top > 0 ? vlad_notch_of(screen).width + 40 : 0), LANDING_H + top);
    NSView *view = vlad_landing_new(items, loose, size, top, apart);
    if (!view) return;
    VladAside *window = [[VladAside alloc] initWithFrame:NSMakeRect(round(x - size.width / 2), y - size.height, size.width, size.height)];
    // Over the picture of the screen, which hangs from there too.
    window.level = NSPopUpMenuWindowLevel + 2;
    window.contentView = view;
    ((VladLanding *)view).ready = !NSPointInRect(NSEvent.mouseLocation, window.frame);
    landing_window = window;
    window.alphaValue = 0;
    [window orderFrontRegardless];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.16;
        window.animator.alphaValue = 1;
    }];
    if (calm) return;
    CASpringAnimation *out = [CASpringAnimation animationWithKeyPath:@"transform.translation.y"];
    out.fromValue = @(LANDING_H);
    out.toValue = @0;
    out.stiffness = 230;
    out.damping = 24;
    out.duration = out.settlingDuration;
    [view.layer addAnimation:out forKey:@"out"];
}

BOOL vlad_landing_landed(void) { return ((VladLanding *)landing_window.contentView).landed; }

// The drag is over, dropped here or not.
void vlad_landing_end(void) {
    VladAside *window = landing_window;
    VladLanding *view = (VladLanding *)window.contentView;
    landing_window = nil;
    if (!window) return;
    vlad_landing_take(view);
    window.ignoresMouseEvents = YES;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.16;
        window.animator.alphaValue = 0;
    } completionHandler:^{ [window orderOut:nil]; }];
}

BOOL vlad_landing_take(NSView *view) {
    VladLanding *one = (VladLanding *)view;
    if (!one.landed) return NO;
    if (one.loose) vlad_select_loose(one.paths);
    else vlad_select_files(one.paths);
    vlad_tell(VLAD_DROPPED, one.paths.count, 0);
    return YES;
}
