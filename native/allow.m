// The permissions that macOS gives from a list of apps in System Settings. The
// place is opened, and beside it goes a card with Vlad in it, to be dragged
// onto the list. It follows that window and leaves with it.
#import "vlad.h"
#import <QuartzCore/QuartzCore.h>

enum { CARD_W = 264, CARD_H = 146, GAP = 12, EDGE = 14 };
// The sidebar of System Settings: the list is never under it.
enum { ASIDE = 270 };

static NSString *const SETTINGS = @"com.apple.systempreferences";

@interface VladAllow : NSPanel
@end
@implementation VladAllow
// The focus stays in System Settings.
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

BOOL vlad_is_allow(NSWindow *window) { return [window isKindOfClass:VladAllow.class]; }

static VladAllow *vlad_allow_card;
static NSTimer *vlad_allow_watch;
static BOOL vlad_allow_dragged;

static void allow_close(void) {
    [vlad_allow_watch invalidate];
    vlad_allow_watch = nil;
    [vlad_allow_card orderOut:nil];
    vlad_allow_card = nil;
}

// ---- what is in it ----

static NSTextField *allow_words(NSString *text, CGFloat size, NSFontWeight weight, CGFloat alpha, NSRect frame) {
    NSTextField *words = [NSTextField wrappingLabelWithString:text];
    words.font = [NSFont systemFontOfSize:size weight:weight];
    words.textColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:alpha];
    words.selectable = NO;
    words.frame = frame;
    return words;
}

@interface VladAllowRoot : NSView
@end
@implementation VladAllowRoot
- (BOOL)isFlipped { return YES; }
@end

@interface VladAllowClose : NSButton
@end
@implementation VladAllowClose
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
@end

// Vlad as the list shows an app. All of it can be dragged.
@interface VladAllowApp : NSView <NSDraggingSource>
@end
@implementation VladAllowApp {
    BOOL _over;
    NSImage *_icon;
}

- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _icon = [NSWorkspace.sharedWorkspace iconForFile:NSBundle.mainBundle.bundlePath];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.toolTip = vlad_say(@"Drag it to the list", @"Arrástralo a la lista");
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityImageRole;
    self.accessibilityLabel = vlad_say(@"Vlad, to drag to the list in System Settings", @"Vlad, para arrastrar a la lista de Ajustes del Sistema");
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (NSRect)picture { return NSMakeRect(10, (self.bounds.size.height - 40) / 2, 40, 40); }

- (void)drawRect:(NSRect)dirty {
    [[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:_over ? 0.22 : 0.13] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12] fill];
    [_icon drawInRect:self.picture fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold], NSForegroundColorAttributeName: NSColor.whiteColor};
    NSSize size = [@"Vlad" sizeWithAttributes:look];
    [@"Vlad" drawAtPoint:NSMakePoint(60, (self.bounds.size.height - size.height) / 2) withAttributes:look];
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.8]]]];
    NSImage *hand = [[NSImage imageWithSystemSymbolName:@"hand.draw.fill" accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize h = hand.size;
    [hand drawInRect:NSMakeRect(self.bounds.size.width - 14 - h.width, (self.bounds.size.height - h.height) / 2, h.width, h.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}

- (void)mouseEntered:(NSEvent *)e { _over = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e { _over = NO; self.needsDisplay = YES; }
- (void)mouseDown:(NSEvent *)e {}

- (void)mouseDragged:(NSEvent *)e {
    if (vlad_allow_dragged) return;
    vlad_allow_dragged = YES;
    NSDraggingItem *app = [[NSDraggingItem alloc] initWithPasteboardWriter:[NSURL fileURLWithPath:NSBundle.mainBundle.bundlePath]];
    [app setDraggingFrame:self.picture contents:_icon];
    [self beginDraggingSessionWithItems:@[app] event:e source:self];
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    // Copy and nothing else: the Finder must never move Vlad.
    return context == NSDraggingContextOutsideApplication ? NSDragOperationCopy : NSDragOperationNone;
}

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation {
    vlad_allow_dragged = NO;
    _over = NO;
    self.needsDisplay = YES;
}
@end

@interface VladAllowEnd : NSObject
@end
@implementation VladAllowEnd
+ (void)close:(id)sender { allow_close(); }
@end

// Built and not shown. `why` is what the permission is for.
NSWindow *vlad_allow_new(NSString *why) {
    NSRect whole = NSMakeRect(0, 0, CARD_W, CARD_H);
    VladAllow *card = [[VladAllow alloc] initWithContentRect:whole
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
    card.releasedWhenClosed = NO;
    card.opaque = NO;
    card.backgroundColor = NSColor.clearColor;
    card.hasShadow = NO;
    card.level = NSFloatingWindowLevel;
    card.hidesOnDeactivate = NO;
    card.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    card.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    card.title = vlad_say(@"Allow Vlad", @"Permitir Vlad");

    VladAllowRoot *root = [[VladAllowRoot alloc] initWithFrame:whole];
    root.wantsLayer = YES;
    root.layer.cornerRadius = 22;
    root.layer.cornerCurve = kCACornerCurveContinuous;
    root.layer.masksToBounds = YES;
    // Over something dark the glass alone is not told apart.
    root.layer.borderWidth = 1;
    root.layer.borderColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.25].CGColor;
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *glass = [[NSGlassEffectView alloc] initWithFrame:whole];
        glass.cornerRadius = 22;
        [root addSubview:glass];
    }
    VladSkin skin = vlad_skin_now();
    NSView *shade = [[NSView alloc] initWithFrame:whole];
    shade.wantsLayer = YES;
    CGFloat dim = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast ? MAX(0.8, skin.dim) : skin.dim;
    shade.layer.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:dim].CGColor;
    [root addSubview:shade];

    [root addSubview:allow_words(vlad_say(@"Drag Vlad to the list", @"Arrastra Vlad a la lista"), 13, NSFontWeightSemibold, 1,
        NSMakeRect(EDGE, 13, CARD_W - 2 * EDGE - 24, 17))];
    VladAllowClose *close = [VladAllowClose buttonWithImage:[NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:nil]
        target:VladAllowEnd.class action:@selector(close:)];
    close.bordered = NO;
    close.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold];
    close.contentTintColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:0.8];
    close.frame = NSMakeRect(CARD_W - 8 - 24, 9, 24, 24);
    close.accessibilityLabel = vlad_say(@"Close", @"Cerrar");
    [root addSubview:close];
    [root addSubview:[[VladAllowApp alloc] initWithFrame:NSMakeRect(EDGE, 40, CARD_W - 2 * EDGE, 56)]];
    [root addSubview:allow_words([NSString stringWithFormat:@"%@ %@", why,
        vlad_say(@"If it's already there, turn it on.", @"Si ya aparece, actívalo.")], 11, NSFontWeightRegular, 0.8,
        NSMakeRect(EDGE, 104, CARD_W - 2 * EDGE, 30))];
    card.contentView = root;
    return card;
}

// ---- where it goes ----

// On whole points, without growing.
static NSRect allow_whole(NSRect r) { return NSMakeRect(floor(r.origin.x), floor(r.origin.y), r.size.width, r.size.height); }

// Beside the window, where it fits whole: under the list, to the right, to the
// left; and if nowhere, over the foot of the sidebar.
NSRect vlad_allow_place(NSRect window, NSRect screen) {
    CGFloat list = NSMinX(window) + ASIDE;
    NSRect tries[] = {
        NSMakeRect(list + (NSMaxX(window) - list - CARD_W) / 2, NSMinY(window) - GAP - CARD_H, CARD_W, CARD_H),
        NSMakeRect(NSMaxX(window) + GAP, NSMidY(window) - CARD_H / 2, CARD_W, CARD_H),
        NSMakeRect(NSMinX(window) - GAP - CARD_W, NSMidY(window) - CARD_H / 2, CARD_W, CARD_H),
    };
    for (int i = 0; i < 3; i++) if (NSContainsRect(screen, tries[i])) return allow_whole(tries[i]);
    NSRect foot = NSMakeRect(NSMinX(window) + (ASIDE - CARD_W) / 2, NSMinY(window) + 6, CARD_W, CARD_H);
    foot.origin.x = MAX(NSMinX(screen), MIN(foot.origin.x, NSMaxX(screen) - CARD_W));
    foot.origin.y = MAX(NSMinY(screen), MIN(foot.origin.y, NSMaxY(screen) - CARD_H));
    return allow_whole(foot);
}

static NSArray<NSDictionary *> *allow_windows(void) {
    return CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID)) ?: @[];
}

// The window of System Settings, counted from the bottom; empty if not in sight.
static NSRect allow_beside(void) {
    pid_t it = [NSRunningApplication runningApplicationsWithBundleIdentifier:SETTINGS].firstObject.processIdentifier;
    if (!it) return NSZeroRect;
    for (NSDictionary *w in allow_windows()) {
        CGRect r;
        if ([w[(id)kCGWindowOwnerPID] intValue] != it || [w[(id)kCGWindowLayer] intValue]
            || !CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)w[(id)kCGWindowBounds], &r) || r.size.height < 200) continue;
        r.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - CGRectGetMaxY(r);
        return r;
    }
    return NSZeroRect;
}

// macOS may go on saying no until Vlad is opened again, so it is also looked at:
// only who may record the screen reads the titles of the windows of others.
BOOL vlad_sees_screen(void) {
    if (CGPreflightScreenCaptureAccess()) return YES;
    for (NSDictionary *w in allow_windows()) {
        if (![w[(id)kCGWindowLayer] intValue] && [w[(id)kCGWindowOwnerPID] intValue] != getpid() && [w[(id)kCGWindowName] length]) return YES;
    }
    return NO;
}

// An entry of an earlier build is still in the list, but it is for that build:
// turning it on changes nothing. It is let go of, only Vlad's and once, so that
// what is dragged is written down anew.
static void allow_afresh(NSString *what, void (^then)(void)) {
    static NSMutableSet *done;
    NSString *me = NSBundle.mainBundle.bundleIdentifier;
    if ([done containsObject:what] || !me.length) {
        then();
        return;
    }
    if (!done) done = [NSMutableSet set];
    [done addObject:what];
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
    task.arguments = @[@"reset", what, me];
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    task.terminationHandler = ^(NSTask *over) { dispatch_async(dispatch_get_main_queue(), then); };
    if (![task launchAndReturnError:nil]) then();
}

static void allow_ask(NSString *pane, NSString *why, BOOL (^given)(void));

// Opens the place where the screen is allowed, with the card beside it.
void vlad_ask_screen(void) {
    allow_afresh(@"ScreenCapture", ^{
        allow_ask(@"Privacy_ScreenCapture", vlad_say(@"So it can take screenshots.", @"Así podrá capturar la pantalla."), ^{ return vlad_sees_screen(); });
    });
}

// Moving windows, reading menus and typing in other apps go through Accessibility.
BOOL vlad_reaches(void) { return AXIsProcessTrusted(); }

// Only when something that needs it is chosen, never at the start.
void vlad_ask_reach(void) {
    if (vlad_reaches()) return;
    allow_afresh(@"Accessibility", ^{
        allow_ask(@"Privacy_Accessibility", vlad_say(@"So it can work with other apps.", @"Así podrá trabajar con otras apps."), ^{ return vlad_reaches(); });
    });
}

// All that macOS asks for, one after the other, so that none of it comes up in the
// middle of something else. A folder is asked for by looking into it, which waits
// for the answer; what was already answered is not asked again.
void vlad_ask_all(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSSearchPathDirectory folders[] = {NSDesktopDirectory, NSDocumentDirectory, NSDownloadsDirectory};
            for (int i = 0; i < 3; i++) {
                NSString *at = NSSearchPathForDirectoriesInDomains(folders[i], NSUserDomainMask, YES).firstObject;
                if (at) [NSFileManager.defaultManager contentsOfDirectoryAtPath:at error:nil];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (!vlad_sees_screen()) vlad_ask_screen(); });
    });
}

static void allow_ask(NSString *pane, NSString *why, BOOL (^given)(void)) {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:[@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:pane]]];
    allow_close();
    // Run without its package there is nothing to drag.
    if (![NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"app"]) return;
    vlad_allow_card = (VladAllow *)vlad_allow_new(why);
    vlad_allow_dragged = NO;
    __block CFTimeInterval seen = CACurrentMediaTime();
    vlad_allow_watch = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        // Never from under the pointer.
        if (vlad_allow_dragged) return;
        NSRect window = allow_beside();
        CFTimeInterval now = CACurrentMediaTime();
        if (!NSIsEmptyRect(window)) seen = now;
        // Closed, or it never came.
        if (now - seen > 10 || given()) {
            allow_close();
            return;
        }
        NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
        BOOL ours = [front.bundleIdentifier isEqualToString:SETTINGS] || front.processIdentifier == getpid();
        if (NSIsEmptyRect(window) || !ours) {
            [vlad_allow_card orderOut:nil];
            return;
        }
        NSScreen *screen = NSScreen.mainScreen;
        for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSMakePoint(NSMidX(window), NSMidY(window)), s.frame)) screen = s;
        NSRect place = vlad_allow_place(window, screen.visibleFrame);
        if (!NSEqualRects(place, vlad_allow_card.frame)) [vlad_allow_card setFrame:place display:YES];
        if (vlad_allow_card.visible) return;
        vlad_allow_card.alphaValue = 0;
        [vlad_allow_card orderFrontRegardless];
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
            run.duration = 0.18;
            vlad_allow_card.animator.alphaValue = 1;
        }];
    }];
    [NSRunLoop.mainRunLoop addTimer:vlad_allow_watch forMode:NSRunLoopCommonModes];
}
