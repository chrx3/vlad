// The window of the image editor: the image with its marks, the tools over it and
// what they are drawn with under it. It is of the glass of the settings, and each
// image has one of its own. The result is painted away from the screen, once for
// each moment, and goes to the clipboard and the history, to a file or wherever it
// is dragged.
#import "mark.h"

// The bars over and under the image, what it has at its sides, and the least it
// is given, so that a tiny one still has its tools.
static const CGFloat HEAD = 54, FOOT = 54, SIDE = 16, PAD = 20, LEAST_W = 744, LEAST_H = 150;
static const CGFloat TOOL_W = 38, TOOL_H = 34, ICON = 30, GAP = 8, INK_W = 31, DONE_W = 86, ZOOM_W = 54;
static const NSInteger PARTS[4] = {100, 75, 50, 25};
enum { KEY_ENTER = 36, KEY_ENTER_FAR = 76, KEY_ESC = 53, KEY_BACK = 51, KEY_DELETE = 117, KEY_LEFT = 123, KEY_RIGHT = 124, KEY_DOWN = 125, KEY_UP = 126 };

// What was used last, for the next image.
static VladLook edit_look = VLAD_LOOK_ORIGINAL;

// ---- its controls ----

static void edit_symbol(NSString *name, NSRect in, CGFloat size, NSFontWeight weight, NSColor *colour) {
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:size weight:weight]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[colour]]];
    NSImage *image = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize s = image.size;
    [image drawInRect:NSMakeRect(round(NSMidX(in) - s.width / 2), round(NSMidY(in) - s.height / 2), s.width, s.height) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}

// The segments of the family, with something drawn in each: the tools have their
// symbols and the thicknesses a dot as thick.
@interface VladPictured : VladChoices
@property(copy) void (^paint)(NSInteger at, NSRect in, BOOL on);
@end
@implementation VladPictured
- (void)drawRect:(NSRect)dirty {
    vlad_fill(self.bounds, vlad_white(0.1));
    if (self.chosen >= 0) {
        NSRect on = [self cell:0];
        on.origin.x = pill.x * on.size.width;
        vlad_fill(NSInsetRect(on, 2, 2), vlad_white(vlad_contrasty() ? 0.45 : 0.28));
    }
    for (NSUInteger i = 0; i < self.titles.count; i++) self.paint(i, [self cell:i], (NSInteger)i == self.chosen);
    [self ring:NSInsetRect(self.bounds, -2, -2)];
}
@end

@interface VladIcon : VladButton
@property(copy) NSString *symbol;
@end
@implementation VladIcon
- (void)drawRect:(NSRect)dirty {
    vlad_fill(self.bounds, vlad_white(held ? 0.3 : self.marked ? 0.28 : 0.12));
    edit_symbol(self.symbol, self.bounds, 13, NSFontWeightMedium, vlad_white(self.enabled ? 1 : 0.35));
    [self ring:NSInsetRect(self.bounds, 1, 1)];
}
@end

// Something that is done or not. Done, it is filled and ticked.
@interface VladTicked : VladIcon
@end
@implementation VladTicked
- (void)drawRect:(NSRect)dirty {
    NSRect all = self.bounds;
    vlad_fill(all, vlad_white(held ? 0.3 : self.marked ? (vlad_contrasty() ? 0.45 : 0.28) : 0.1));
    edit_symbol(self.marked ? @"checkmark" : self.symbol, NSMakeRect(10, 0, 18, all.size.height), 12, self.marked ? NSFontWeightBold : NSFontWeightMedium, vlad_white(1));
    vlad_words(self.title, NSMakeRect(30, 0, all.size.width - 42, all.size.height), 12.5, NSFontWeightMedium, 1);
    [self ring:NSInsetRect(all, 1, 1)];
}
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityCheckBoxRole; }
- (id)accessibilityValue { return @(self.marked); }
@end

// What ends it all, in the colour of Vlad: white is always read on it.
@interface VladDone : VladButton
@end
@implementation VladDone
- (void)drawRect:(NSRect)dirty {
    VladSkin skin = vlad_skin_now();
    vlad_fill(self.bounds, [NSColor colorWithSRGBRed:skin.red green:skin.green blue:skin.blue alpha:1]);
    if (held || !self.enabled) vlad_fill(self.bounds, [NSColor colorWithWhite:0 alpha:0.25]);
    vlad_words(self.title, self.bounds, 12.5, NSFontWeightSemibold, 1);
    [self ring:NSInsetRect(self.bounds, -3, -3)];
}
@end

// ---- the result ----

// What comes out at one moment. It is made away from the main thread, and whoever
// needs it waits.
@interface VladResult : NSObject
@property(strong) VladMoment *of;
@property(strong) NSData *png;
@property(strong) dispatch_group_t under;
@end
@implementation VladResult
- (NSData *)made {
    dispatch_group_wait(self.under, DISPATCH_TIME_FOREVER);
    return self.png;
}
@end

// Dragged out: the file is written when somebody asks for it.
@interface VladCarried : NSObject <NSPasteboardItemDataProvider>
@property(strong) VladResult *result;
@property(copy) NSString *file;
@end
@implementation VladCarried
- (void)pasteboard:(NSPasteboard *)board item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type {
    NSData *png = [self.result made];
    if (!png) return;
    if (![type isEqualToString:NSPasteboardTypeFileURL]) {
        [item setData:png forType:type];
        return;
    }
    if (!self.file) self.file = vlad_shot_file(png, vlad_now());
    if (self.file) [item setString:[NSURL fileURLWithPath:self.file].absoluteString forType:type];
}
@end

// ---- the window ----

@interface VladBench : VladFlipped
@end

@interface VladEditor : NSPanel <NSDraggingSource>
@property uint64_t ident;
@property(copy) void (^over)(void);
@property(readonly) VladCanvas *canvas;
- (void)bringBack:(NSString *)why;
- (void)dragOut:(NSEvent *)press;
- (BOOL)improving;
- (BOOL)busy;
@end

// A handle, not a button: it is dragged anywhere.
@interface VladChip : VladControl
@property(weak) VladEditor *editor;
@end
@implementation VladChip {
    NSPoint _press;
    BOOL _pressed;
}
- (BOOL)acceptsFirstResponder { return NO; }
- (BOOL)canBecomeKeyView { return NO; }
- (void)drawRect:(NSRect)dirty {
    vlad_fill(self.bounds, vlad_white(_pressed ? 0.3 : 0.12));
    edit_symbol(@"hand.draw", NSMakeRect(8, 0, 20, self.bounds.size.height), 12, NSFontWeightMedium, vlad_white(1));
    vlad_words(self.name, NSMakeRect(26, 0, self.bounds.size.width - 34, self.bounds.size.height), 12.5, NSFontWeightMedium, 1);
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.trackingAreas.count) return;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingCursorUpdate | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)cursorUpdate:(NSEvent *)e { [NSCursor.openHandCursor set]; }
- (void)mouseExited:(NSEvent *)e { [NSCursor.arrowCursor set]; }
- (void)mouseDown:(NSEvent *)e {
    _pressed = self.enabled;
    _press = e.locationInWindow;
    self.needsDisplay = YES;
}
- (void)mouseUp:(NSEvent *)e {
    _pressed = NO;
    self.needsDisplay = YES;
}
- (void)mouseDragged:(NSEvent *)e {
    if (!_pressed || hypot(e.locationInWindow.x - _press.x, e.locationInWindow.y - _press.y) < 4) return;
    [self mouseUp:e];
    [self.editor dragOut:e];
}
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityImageRole; }
@end

static NSMutableArray<VladEditor *> *edit_open;
// Results on their way to the history, with their window closed already.
static NSInteger edit_keeping;

@implementation VladEditor {
    NSData *_png;
    // Read once, and only touched in the queue.
    CGImageRef _full;
    dispatch_queue_t _queue;
    double _scale;
    VladWork *_work;
    NSInteger _waiting;
    // What it is drawn with, to know when that changes.
    VladLook _look;
    VladResult *_result;
    VladCarried *_carried;
    VladPictured *_tools, *_thicks;
    VladChoices *_inks;
    VladButton *_close;
    VladDone *_done;
    VladIcon *_undo, *_redo, *_save, *_farther, *_nearer;
    VladButton *_zoom;
    VladChip *_chip;
    NSTextField *_hint, *_told;
    VladFlipped *_band;
    VladButton *_either, *_other;
    // The bar to improve the whole image, that takes the place of the one below.
    VladIcon *_better;
    VladFlipped *_shelf;
    VladTicked *_cut;
    VladPictured *_backs;
    VladChoices *_parts;
    VladButton *_shelve;
    NSTextField *_pixels;
    NSArray *_dots;
    // What was asked of it, while it is on its way. One more in "_turn" and what was
    // before no longer counts.
    VladMaker *_maker;
    VladWhole _want, _before;
    _Atomic(NSUInteger) _turn;
    BOOL _turning, _slow;
    void (^_then)(void);
    // What the bar made last: all it does in a row is one step.
    __weak VladMoment *_made;
    // Its question is up, its result is on its way, it is closed, it was ever on
    // screen, and the panel to save is open.
    BOOL _asking, _busy, _off, _shown, _saving;
    CFTimeInterval _asked;
    VladAside *_air;
}

- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)dealloc { CGImageRelease(_full); }

// As large as the image, down to what the screen has room for.
static NSSize edit_size(NSSize image, NSSize room) {
    double most = room.width - 48, tall = room.height - 32 - HEAD - FOOT;
    double k = MIN(1, MIN((most - 2 * PAD) / image.width, tall / image.height));
    return NSMakeSize(MAX(LEAST_W, ceil(image.width * k) + 2 * PAD), MAX(LEAST_H, ceil(image.height * k)) + HEAD + FOOT);
}

- (instancetype)initWithPNG:(NSData *)png size:(NSSize)size room:(NSRect)room picture:(BOOL)picture {
    NSSize all = edit_size(size, room.size);
    NSRect frame = NSMakeRect(round(NSMidX(room) - all.width / 2), round(NSMidY(room) - all.height / 2), all.width, all.height);
    if (!(self = [super initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES])) return nil;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = NSColor.clearColor;
    self.hasShadow = NO;
    // Over the other apps and under the island, and under the panel to save.
    self.level = NSFloatingWindowLevel;
    self.hidesOnDeactivate = NO;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.autorecalculatesKeyViewLoop = NO;
    self.allowsToolTipsWhenApplicationIsInactive = YES;
    self.animationBehavior = vlad_calm() ? NSWindowAnimationBehaviorNone : NSWindowAnimationBehaviorUtilityWindow;
    _png = png;
    _scale = vlad_image_scale(png);
    _queue = dispatch_queue_create("vlad.edit", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    _work = [[VladWork alloc] initWithSize:size];
    VladBench *bench = [[VladBench alloc] initWithFrame:(NSRect){NSZeroPoint, all}];
    self.contentView = bench;
    vlad_glaze(bench, picture);
    [self build:bench];
    [self refresh];
    [_canvas fit:NSMakeRect(PAD, HEAD, all.width - 2 * PAD, all.height - HEAD - FOOT)];
    return self;
}

- (id)add:(Class)kind at:(NSRect)r fire:(void (^)(void))fire {
    VladButton *one = [[kind alloc] initWithFrame:r];
    [self.contentView addSubview:one];
    if ([one isKindOfClass:VladButton.class]) {
        one.dot = -1;
        one.fire = fire;
    }
    return one;
}

// What is done to the whole image goes here, after the tools: buttons, as they do
// something and are not chosen. They end in "turnInto" (see mark_model.m).
- (NSArray<VladButton *> *)whole {
    __weak VladEditor *me = self;
    _better = [[VladIcon alloc] initWithFrame:NSZeroRect];
    _better.dot = -1;
    _better.symbol = @"wand.and.stars";
    _better.fire = ^{ [me improve:!me.improving]; };
    return @[_better];
}

- (void)build:(VladBench *)bench {
    __weak VladEditor *me = self;
    CGFloat w = bench.bounds.size.width, foot = bench.bounds.size.height - FOOT;
    _canvas = [[VladCanvas alloc] initWithWork:_work];
    _canvas.look = _look = edit_look;
    _canvas.changed = ^{ [me refresh]; };
    _canvas.wanted = ^(NSRect part, NSSize pixels) { [me want:part pixels:pixels]; };
    _canvas.zoomed = ^{ [me sayZoom]; };
    _canvas.scale = _scale;
    [bench addSubview:_canvas];

    NSRect head = NSMakeRect(SIDE, (HEAD - 24) / 2, 24, 24);
    _close = [self add:VladButton.class at:head fire:^{ [me leave]; }];
    _close.title = @"✕";
    NSArray<VladButton *> *whole = self.whole;
    CGFloat tools = VLAD_TOOLS * TOOL_W, row = tools + (whole.count ? GAP + whole.count * (ICON + 4) : 0), x = round((w - row) / 2);
    _tools = [self add:VladPictured.class at:NSMakeRect(x, (HEAD - TOOL_H) / 2, tools, TOOL_H) fire:nil];
    _tools.picked = ^(NSInteger at) { [me pick:at]; };
    _tools.paint = ^(NSInteger at, NSRect in, BOOL on) { edit_symbol(vlad_tool_symbol(at), in, 14, on ? NSFontWeightSemibold : NSFontWeightMedium, vlad_white(on || vlad_contrasty() ? 1 : 0.82)); };
    for (NSUInteger i = 0; i < whole.count; i++) {
        whole[i].frame = NSMakeRect(x + tools + GAP + i * (ICON + 4), (HEAD - ICON) / 2, ICON, ICON);
        [bench addSubview:whole[i]];
    }
    _done = [self add:VladDone.class at:NSMakeRect(w - SIDE - DONE_W, (HEAD - 30) / 2, DONE_W, 30) fire:^{ [me finish]; }];

    _inks = [self add:VladChoices.class at:NSMakeRect(SIDE - 4, foot + (FOOT - INK_W) / 2, VLAD_INKS * INK_W, INK_W) fire:nil];
    _inks.picked = ^(NSInteger at) { [me.canvas recolour:at]; };
    NSMutableArray *colours = [NSMutableArray array];
    for (int i = 0; i < VLAD_INKS; i++) [colours addObject:@(vlad_ink(i))];
    _inks.colours = colours;
    _thicks = [self add:VladPictured.class at:NSMakeRect(NSMaxX(_inks.frame) + 12, foot + (FOOT - 28) / 2, VLAD_THICKS * 34, 28) fire:nil];
    _thicks.picked = ^(NSInteger at) { [me.canvas thicken:at]; };
    _thicks.paint = ^(NSInteger at, NSRect in, BOOL on) {
        CGFloat wide = 5 + at * 4;
        vlad_fill(NSMakeRect(NSMidX(in) - wide / 2, NSMidY(in) - wide / 2, wide, wide), vlad_white(on || vlad_contrasty() ? 1 : 0.82));
    };

    CGFloat y = foot + (FOOT - ICON) / 2;
    _chip = [self add:VladChip.class at:NSMakeRect(w - SIDE - 98, y, 98, ICON) fire:nil];
    _chip.editor = self;
    _save = [self add:VladIcon.class at:NSMakeRect(NSMinX(_chip.frame) - GAP - ICON, y, ICON, ICON) fire:^{ [me save]; }];
    _save.symbol = @"square.and.arrow.down";
    _redo = [self add:VladIcon.class at:NSMakeRect(NSMinX(_save.frame) - 2 * GAP - ICON, y, ICON, ICON) fire:^{ [me.canvas redo]; }];
    _redo.symbol = @"arrow.uturn.forward";
    _undo = [self add:VladIcon.class at:NSMakeRect(NSMinX(_redo.frame) - 4 - ICON, y, ICON, ICON) fire:^{ [me back]; }];
    _undo.symbol = @"arrow.uturn.backward";
    _nearer = [self add:VladIcon.class at:NSMakeRect(NSMinX(_undo.frame) - 2 * GAP - ICON, y, ICON, ICON) fire:^{ [me.canvas step:1]; }];
    _nearer.symbol = @"plus";
    _zoom = [self add:VladButton.class at:NSMakeRect(NSMinX(_nearer.frame) - ZOOM_W, y, ZOOM_W, ICON) fire:^{ [me toggleZoom]; }];
    _farther = [self add:VladIcon.class at:NSMakeRect(NSMinX(_zoom.frame) - ICON, y, ICON, ICON) fire:^{ [me.canvas step:-1]; }];
    _farther.symbol = @"minus";
    _hint = vlad_label(VladTitle.class, @" ", 12, NSFontWeightRegular, 0.82, NSMinX(_farther.frame) - SIDE - 12);
    [bench addSubview:_hint];

    // What it asks or tells takes the place of the bar below.
    _band = [[VladFlipped alloc] initWithFrame:NSMakeRect(0, foot, w, FOOT)];
    _band.hidden = YES;
    [bench addSubview:_band];
    _told = vlad_label(VladTitle.class, @" ", 12.5, NSFontWeightMedium, 1, 100);
    [_band addSubview:_told];
    _other = [[VladButton alloc] initWithFrame:NSZeroRect];
    _either = [[VladButton alloc] initWithFrame:NSZeroRect];
    _other.dot = _either.dot = -1;
    [_band addSubview:_other];
    [_band addSubview:_either];

    [self buildShelf];
    NSArray<NSView *> *loop = [[@[_canvas, _tools] arrayByAddingObjectsFromArray:whole] arrayByAddingObjectsFromArray:@[_cut, _backs, _parts, _shelve, _done, _inks, _thicks, _farther, _zoom, _nearer, _undo, _redo, _save, _other, _either, _close]];
    for (NSUInteger i = 0; i < loop.count; i++) loop[i].nextKeyView = loop[(i + 1) % loop.count];
    self.initialFirstResponder = _canvas;
}

- (void)buildShelf {
    __weak VladEditor *me = self;
    _maker = [VladMaker new];
    _shelf = [[VladFlipped alloc] initWithFrame:_band.frame];
    _shelf.hidden = YES;
    [self.contentView addSubview:_shelf];
    _cut = [[VladTicked alloc] initWithFrame:NSZeroRect];
    _cut.symbol = @"person.and.background.dotted";
    _cut.fire = ^{ [me ask:^(VladWhole *want) { want->cut = !want->cut; }]; };
    _backs = [[VladPictured alloc] initWithFrame:NSZeroRect];
    _backs.picked = ^(NSInteger at) { [me ask:^(VladWhole *want) { want->back = vlad_back(at); }]; };
    _backs.paint = ^(NSInteger at, NSRect in, BOOL on) { [me paintBack:at in:in]; };
    _parts = [[VladChoices alloc] initWithFrame:NSZeroRect];
    _parts.picked = ^(NSInteger at) { [me ask:^(VladWhole *want) { want->part = PARTS[at]; }]; };
    _shelve = [[VladButton alloc] initWithFrame:NSMakeRect(_shelf.bounds.size.width - SIDE - 24, (FOOT - 24) / 2, 24, 24)];
    _shelve.title = @"✕";
    _shelve.fire = ^{ [me improve:NO]; };
    _cut.dot = _shelve.dot = -1;
    for (NSView *each in @[_cut, _backs, _parts, _shelve]) [_shelf addSubview:each];
    _pixels = vlad_label(VladTitle.class, @" ", 12, NSFontWeightRegular, 0.82, 80);
    [_shelf addSubview:_pixels];
}

// A line of words in the middle of a bar, or two.
static void edit_write(NSTextField *label, NSString *text, CGFloat x, CGFloat wide) {
    label.stringValue = text;
    CGFloat tall = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, wide, 1000)].height);
    label.frame = NSMakeRect(x, round((label.superview.bounds.size.height - tall) / 2), wide, tall);
}

// ---- what it says ----

// All of it again each time, as the language may have changed.
- (void)refresh {
    if (!_tools) return;
    VladMark *chosen = _canvas.chosen;
    VladTool kind = chosen ? chosen.kind : _canvas.tool;
    VladLook look = _canvas.look;
    self.title = vlad_say(@"Edit Image", @"Editar imagen");
    BOOL cropping = _canvas.tool == VLAD_CROP;

    NSMutableArray *names = [NSMutableArray array];
    for (VladTool t = 0; t < VLAD_TOOLS; t++) [names addObject:vlad_tool_name(t)];
    _tools.name = vlad_say(@"Tools", @"Herramientas");
    _tools.titles = names;
    [_tools offer:names chosen:_canvas.tool];
    for (VladTool t = 0; t < VLAD_TOOLS; t++) _tools.subviews[t].toolTip = [NSString stringWithFormat:@"%@ (%@)", names[t], vlad_tool_key(t)];

    NSInteger ink = *vlad_look_ink(&look, kind);
    if (chosen) for (ink = VLAD_INKS - 1; ink > 0 && vlad_ink(ink) != chosen.colour; ink--);
    NSMutableArray *spoken = [NSMutableArray array];
    for (int i = 0; i < VLAD_INKS; i++) [spoken addObject:vlad_in_spanish() ? [@"Color " stringByAppendingString:vlad_ink_name(i).lowercaseString] : vlad_ink_name(i)];
    _inks.name = @"Color";
    [_inks offer:spoken chosen:ink];
    for (int i = 0; i < VLAD_INKS; i++) _inks.subviews[i].toolTip = vlad_ink_name(i);
    NSArray *thicks = @[vlad_say(@"Thin", @"Fino"), vlad_say(@"Medium", @"Medio"), vlad_say(@"Thick", @"Grueso")];
    _thicks.name = vlad_say(@"Thickness", @"Grosor");
    _thicks.titles = thicks;
    [_thicks offer:thicks chosen:chosen ? chosen.thick : look.thick];
    for (int i = 0; i < VLAD_THICKS; i++) _thicks.subviews[i].toolTip = thicks[i];

    [self name:_close as:vlad_say(@"Close", @"Cerrar") key:@"Esc"];
    [self name:_undo as:vlad_say(@"Undo", @"Deshacer") key:@"⌘Z"];
    [self name:_redo as:vlad_say(@"Redo", @"Rehacer") key:@"⇧⌘Z"];
    [self name:_save as:vlad_say(@"Save as File…", @"Guardar como archivo…") key:@"⌘S"];
    [self name:_done as:vlad_say(@"Copy and Close", @"Copiar y cerrar") key:@"⏎"];
    _done.title = _done.enabled ? vlad_say(@"Done", @"Listo") : vlad_say(@"Copying…", @"Copiando…");
    _chip.name = vlad_say(@"Drag Out", @"Arrastrar");
    _chip.about = _chip.toolTip = vlad_say(@"Drag the result into any app", @"Arrastra el resultado a cualquier app");
    _undo.enabled = _work.canUndo;
    _redo.enabled = _work.canRedo;
    for (NSView *each in @[_undo, _redo, _done, _chip]) each.needsDisplay = YES;

    BOOL told = !_band.hidden, band = told || self.improving;
    _shelf.hidden = told || !self.improving;
    [self sayShelf];
    _hint.hidden = band || !cropping;
    _inks.hidden = band || cropping;
    _thicks.hidden = _inks.hidden || kind == VLAD_COVER;
    for (NSView *each in @[_farther, _zoom, _nearer, _undo, _redo, _save, _chip]) each.hidden = band;
    [self sayZoom];
    if (cropping) {
        NSSize size = _canvas.cropNow.size;
        edit_write(_hint, [NSString stringWithFormat:vlad_say(@"%.0f × %.0f. Drag to frame what stays. Return keeps it, Esc leaves it as it was.", @"%.0f × %.0f. Arrastra para encuadrar lo que queda. Enter lo aplica, Esc lo deja como estaba."), size.width, size.height], SIDE, NSMinX(_farther.frame) - SIDE - 12);
        _hint.frame = NSOffsetRect(_hint.frame, 0, NSMinY(_band.frame) - round(self.contentView.bounds.size.height / 2) + FOOT / 2);
    }

    if (vlad_look_code(look) != vlad_look_code(_look)) {
        _look = edit_look = look;
        vlad_tell(VLAD_EDIT, 1, vlad_look_code(look));
    }
}

- (void)sayZoom {
    if (!_nearer) return;
    // In Spanish the sign goes apart from the figure, and never on another line.
    NSString *now = [NSString stringWithFormat:vlad_say(@"%.0f%%", @"%.0f\u00a0%%"), _canvas.nearness * 100];
    if (![now isEqualToString:_zoom.title]) _zoom.title = now;
    [self name:_nearer as:vlad_say(@"Zoom In", @"Acercar") key:@"⌘+"];
    [self name:_farther as:vlad_say(@"Zoom Out", @"Alejar") key:@"⌘−"];
    BOOL near = _canvas.canFar;
    _zoom.name = [NSString stringWithFormat:vlad_say(@"Zoom, %@", @"Zoom, %@"), now];
    _zoom.toolTip = near ? vlad_say(@"Zoom to Fit (⌘0)", @"Ver toda la imagen (⌘0)") : _canvas.nearness < 0.95 ? vlad_say(@"Actual Size", @"Tamaño real") : vlad_say(@"Zoom In", @"Acercar");
    _nearer.enabled = _canvas.canNear;
    _farther.enabled = near;
    for (NSView *each in @[_nearer, _farther, _zoom]) each.needsDisplay = YES;
}

- (void)toggleZoom {
    if (_canvas.canFar) [_canvas seeWhole];
    else [_canvas seeReal];
}

- (void)name:(VladControl *)one as:(NSString *)name key:(NSString *)key {
    one.name = name;
    one.toolTip = [NSString stringWithFormat:@"%@ (%@)", name, key];
}

// "does" goes with what is safe, on the right: it is the one of Return.
- (void)tell:(NSString *)text either:(NSString *)either does:(void (^)(void))does other:(NSString *)other does:(void (^)(void))otherwise {
    _band.hidden = NO;
    CGFloat right = _band.bounds.size.width - SIDE;
    VladButton *each[] = {_either, _other};
    NSString *said[] = {either, other};
    for (int i = 0; i < 2; i++) {
        each[i].hidden = !said[i];
        if (!said[i]) continue;
        CGFloat wide = MAX(74, ceil([said[i] sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium]}].width) + 28);
        each[i].title = each[i].name = said[i];
        each[i].frame = NSMakeRect(right - wide, (FOOT - ICON) / 2, wide, ICON);
        each[i].needsDisplay = YES;
        right -= wide + GAP;
    }
    _either.fire = does;
    _other.fire = otherwise;
    edit_write(_told, text, SIDE, right - SIDE - 4);
    [self refresh];
    [self makeFirstResponder:_either];
    NSAccessibilityPostNotificationWithUserInfo(self, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: text, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}

- (void)tell:(NSString *)text {
    __weak VladEditor *me = self;
    [self tell:text either:vlad_say(@"OK", @"Aceptar") does:^{ [me hush]; } other:nil does:nil];
}

- (void)hush {
    if (_band.hidden) return;
    _asking = NO;
    _band.hidden = YES;
    [self refresh];
    [self makeFirstResponder:_canvas];
}

// ---- the image ----

- (void)aside:(void (^)(void))work then:(void (^)(void))then {
    _waiting++;
    dispatch_async(_queue, ^{
        @autoreleasepool { work(); }
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_waiting--;
            then();
        });
    });
}

- (CGImageRef)read {
    if (!_full) _full = vlad_image_read(_png);
    return _full;
}

- (void)want:(NSRect)part pixels:(NSSize)pixels {
    VladPhoto *photo = _work.photo;
    __block CGImageRef image = NULL;
    [self aside:^{
        CGImageRef from = photo ? photo.image : [self read];
        if (from) image = vlad_image_shown(from, part, pixels);
    } then:^{
        // Not if the image is another by now.
        if (image && photo == self->_work.photo) [self.canvas show:image of:part];
        if (!image) [self tell:vlad_say(@"This image can't be read.", @"No se puede leer esta imagen.") either:vlad_say(@"Close", @"Cerrar") does:^{ [self shut]; } other:nil does:nil];
        CGImageRelease(image);
    }];
}

- (VladResult *)result {
    [_canvas settle];
    if (_result && _result.of == _work.now) return _result;
    VladResult *r = [VladResult new];
    r.of = _work.now;
    r.under = dispatch_group_create();
    _result = r;
    if (_work.bare) {
        r.png = _png;
        return r;
    }
    VladPhoto *photo = _work.photo;
    NSArray<VladMark *> *marks = _work.marks;
    NSRect crop = _work.crop;
    NSInteger part = _work.done.part;
    double scale = _scale;
    dispatch_group_enter(r.under);
    dispatch_async(_queue, ^{
        @autoreleasepool {
            CGImageRef made = vlad_image_marked(photo ? photo.image : [self read], marks, crop);
            // Smaller with its marks on: nothing of what they cover is left beside them.
            CGImageRef small = part < 100 ? vlad_resize(made, part / 100.0, NO) : CGImageRetain(made);
            CGImageRelease(made);
            made = small;
            r.png = vlad_image_png(made, scale);
            CGImageRelease(made);
        }
        dispatch_group_leave(r.under);
    });
    return r;
}

// ---- what is done to all of it ----

- (BOOL)improving { return _better.marked; }

- (void)improve:(BOOL)on {
    if (_busy || _off || on == self.improving) return;
    [self hush];
    if (on) {
        [_canvas leaveCrop:YES];
        [_canvas letGo];
        [self takeColours];
    } else {
        VladMaker *maker = _maker;
        dispatch_async(_queue, ^{ [maker forget]; });
    }
    BOOL inside = [self.firstResponder isKindOfClass:NSView.class] && [(NSView *)self.firstResponder isDescendantOf:_shelf];
    _better.marked = on;
    [self refresh];
    if (!on && inside) [self makeFirstResponder:_canvas];
}

// The ones that are offered, with those of this image.
- (void)takeColours {
    VladPhoto *photo = _work.start.photo;
    __block NSArray *dots;
    [self aside:^{
        CGImageRef from = photo ? photo.image : [self read];
        if (from) dots = vlad_back_dots(from);
    } then:^{
        self->_dots = dots;
        self->_backs.needsDisplay = YES;
    }];
}

- (void)paintBack:(NSInteger)at in:(NSRect)in {
    NSRect dot = NSMakeRect(NSMidX(in) - 8, NSMidY(in) - 8, 16, 16);
    if (vlad_back(at) == VLAD_BACK_NONE) {
        edit_symbol(@"circle.slash", dot, 14, NSFontWeightMedium, vlad_white(0.9));
        return;
    }
    NSBezierPath *round = [NSBezierPath bezierPathWithOvalInRect:dot];
    if ([_dots[at] isKindOfClass:NSNull.class] || !_dots) vlad_fill(dot, vlad_white(0.2));
    else {
        [NSGraphicsContext saveGraphicsState];
        [round addClip];
        NSImage *image = [[NSImage alloc] initWithCGImage:(__bridge CGImageRef)_dots[at] size:dot.size];
        [image drawInRect:dot fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        [NSGraphicsContext restoreGraphicsState];
    }
    [vlad_white(vlad_contrasty() ? 0.8 : 0.4) setStroke];
    [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(dot, 0.5, 0.5)] stroke];
}

// Its words take what they take in each language, and the rest goes after them.
- (void)sayShelf {
    [self name:_better as:vlad_say(@"Improve Image", @"Mejorar imagen") key:@"I"];
    _better.needsDisplay = YES;
    if (_shelf.hidden) return;
    VladWhole want = self.asked;
    _cut.title = _cut.name = vlad_say(@"Remove Background", @"Quitar el fondo");
    _cut.toolTip = vlad_say(@"Leaves only the subject", @"Deja solo el sujeto");
    _cut.marked = want.cut;
    CGFloat x = SIDE, wide = ceil([_cut.title sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium]}].width) + 42;
    _cut.frame = NSMakeRect(x, (FOOT - ICON) / 2, wide, ICON);
    _cut.needsDisplay = YES;

    x += wide + 12;
    _backs.frame = NSMakeRect(x, (FOOT - 28) / 2, VLAD_BACKS * 30, 28);
    NSMutableArray *names = [NSMutableArray array];
    NSInteger chosen = 0;
    for (NSInteger i = 0; i < VLAD_BACKS; i++) {
        [names addObject:vlad_back_name(i)];
        if (vlad_back(i) == want.back) chosen = i;
    }
    _backs.name = vlad_say(@"Backdrop", @"Fondo agregado");
    _backs.titles = names;
    [_backs offer:names chosen:chosen];
    for (NSInteger i = 0; i < VLAD_BACKS; i++) _backs.subviews[i].toolTip = names[i];

    x += _backs.frame.size.width + 12;
    _parts.frame = NSMakeRect(x, (FOOT - 28) / 2, 4 * 47, 28);
    NSMutableArray *parts = [NSMutableArray array];
    for (NSInteger i = 0; i < 4; i++) {
        [parts addObject:[NSString stringWithFormat:vlad_say(@"%ld%%", @"%ld\u00a0%%"), (long)PARTS[i]]];
        if (PARTS[i] == want.part) chosen = i;
    }
    _parts.name = vlad_say(@"Size", @"Tamaño");
    _parts.titles = parts;
    [_parts offer:parts chosen:chosen];
    for (NSInteger i = 0; i < 4; i++) _parts.subviews[i].toolTip = [self sizeAt:PARTS[i]];

    x += _parts.frame.size.width + 10;
    edit_write(_pixels, _slow ? vlad_say(@"One moment…", @"Un momento…") : [self sizeAt:want.part], x, NSMinX(_shelve.frame) - 6 - x);
    [self name:_shelve as:vlad_say(@"Close This Bar", @"Cerrar esta barra") key:@"Esc"];
}

// How large it comes out.
- (NSString *)sizeAt:(NSInteger)part {
    NSSize size = _work.crop.size;
    return [NSString stringWithFormat:@"%.0f × %.0f", MAX(1, floor(size.width * part / 100 + 0.5)), MAX(1, floor(size.height * part / 100 + 0.5))];
}

- (VladWhole)asked { return _turning ? _want : _work.done; }

- (void)ask:(void (^)(VladWhole *want))change {
    VladWhole want = self.asked;
    change(&want);
    [self turn:want];
}

static NSArray<VladMark *> *edit_moved(NSArray<VladMark *> *marks, double x, double y) {
    if (!x && !y) return marks;
    NSMutableArray *out = [NSMutableArray array];
    for (VladMark *m in marks) [out addObject:[m moved:NSMakeSize(x, y)]];
    return out;
}

// Always from the image as it was before: one backdrop takes the place of another.
- (void)turn:(VladWhole)want {
    if (_busy || _off || vlad_whole_same(want, self.asked)) return;
    [self hush];
    [_canvas settle];
    [self unturn];
    VladWhole now = _work.done;
    if (vlad_whole_same(want, now)) return;
    if (_work.now == _made && vlad_whole_same(want, _before)) {
        // Back to how it was before trying any.
        [_work takeBack];
        [_canvas follow];
        return;
    }
    _want = want;
    VladStart *start = _work.start;
    if (want.cut == now.cut && want.back == now.back) {
        [self turnInto:_work.photo marks:_work.marks crop:_work.crop];
        return;
    }
    if (!want.cut && want.back == VLAD_BACK_NONE) {
        [self turnInto:start.photo marks:edit_moved(_work.marks, start.off.width, start.off.height) crop:start.crop];
        return;
    }
    _turning = YES;
    NSUInteger turn = _turn;
    NSArray *marks = edit_moved(_work.marks, start.off.width, start.off.height);
    NSSize room = _canvas.room;
    CGFloat fine = _canvas.fine;
    __block VladPhoto *made;
    __block VladPolished how = VLAD_POLISH_FAILED;
    [self aside:^{
        // Another one was asked for meanwhile.
        if (self->_turn != turn) return;
        CGImageRef from = start.photo ? start.photo.image : [self read];
        made = [self->_maker make:want of:from from:start marks:marks how:&how];
        if (!made) return;
        // And how it is seen, to be there at once.
        NSSize all = NSMakeSize(CGImageGetWidth(made.image), CGImageGetHeight(made.image)), size = vlad_home_size(all, room);
        CGImageRef seen = vlad_image_shown(made.image, (NSRect){NSZeroPoint, all}, NSMakeSize(size.width * fine, size.height * fine));
        made.seen = seen;
        made.seenOf = (NSRect){NSZeroPoint, all};
        CGImageRelease(seen);
    } then:^{ [self land:made from:start how:how turn:turn]; }];
    // Said only if it takes long enough to be read.
    __weak VladEditor *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        VladEditor *it = me;
        if (!it || it->_turn != turn || !it->_turning) return;
        it->_slow = YES;
        [it refresh];
    });
    [self refresh];
}

- (void)land:(VladPhoto *)made from:(VladStart *)start how:(VladPolished)how turn:(NSUInteger)turn {
    if (turn != _turn || _off) return;
    if (!made) {
        [self callOff];
        [self tell:how == VLAD_NO_SUBJECT ? vlad_say(@"No subject was found, so the background stays.", @"No se encontró un sujeto, así que el fondo se queda.")
            : vlad_say(@"This couldn't be done to this image.", @"No se pudo hacer esto con esta imagen.")];
        return;
    }
    if (!_canvas.resting) {
        // Not from under the hand: once it lets go.
        _waiting++;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            self->_waiting--;
            [self land:made from:start how:how turn:turn];
        });
        return;
    }
    VladStart *now = _work.start;
    if (now.photo != start.photo || !NSEqualRects(now.crop, start.crop)) {
        // It was cropped meanwhile: from there again, with whoever waits for it.
        VladWhole want = _want;
        void (^then)(void) = _then;
        _then = nil;
        _turning = NO;
        if (then) [self busy:NO];
        [self turn:want];
        if (then && ![self holds:then]) then();
        return;
    }
    // With the marks as they are by now.
    [self turnInto:made marks:edit_moved(_work.marks, now.off.width - start.crop.origin.x + made.put.x, now.off.height - start.crop.origin.y + made.put.y)
        crop:(NSRect){NSZeroPoint, NSMakeSize(CGImageGetWidth(made.image), CGImageGetHeight(made.image))}];
}

- (void)turnInto:(VladPhoto *)photo marks:(NSArray<VladMark *> *)marks crop:(NSRect)crop {
    BOOL joined = _work.now == _made;
    if (!joined) _before = _work.done;
    [_work turnInto:photo marks:marks crop:crop part:_want.part joined:joined];
    _made = _work.now;
    _turning = NO;
    [_canvas follow];
    [self unturn];
}

// Nothing is on its way any more: whoever was waiting for it goes on.
- (void)unturn {
    _turn++;
    BOOL was = _turning || _slow || _then;
    _turning = _slow = NO;
    void (^then)(void) = _then;
    _then = nil;
    if (then) [self busy:NO];
    else if (was) [self refresh];
    if (then) then();
}

// What is on its way does not come.
- (void)callOff {
    BOOL held = _then != nil;
    _then = nil;
    [self unturn];
    if (held) [self busy:NO];
}

- (void)back {
    if (_turning) [self callOff];
    else [_canvas undo];
}

// What comes out has what was asked of it, even if it is not there yet.
- (BOOL)holds:(void (^)(void))then {
    if (!_turning) return NO;
    [self hush];
    [_canvas leaveCrop:YES];
    [_canvas settle];
    _then = then;
    [self busy:YES];
    return YES;
}

// ---- finishing ----

- (void)pick:(VladTool)tool {
    [self improve:NO];
    [self hush];
    _canvas.tool = tool;
}

- (void)busy:(BOOL)busy {
    _busy = busy;
    if (!busy) {
        _done.enabled = YES;
        [self refresh];
        return;
    }
    // Said only if it takes long enough to be read.
    __weak VladEditor *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 200 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        VladEditor *it = me;
        if (!it || !it->_busy) return;
        it->_done.enabled = NO;
        [it refresh];
    });
}

- (void)finish {
    __weak VladEditor *me = self;
    if (_busy || _off || [self holds:^{ [me finish]; }]) return;
    [self hush];
    [_canvas leaveCrop:YES];
    VladResult *r = self.result;
    NSString *uncopied = vlad_say(@"It couldn't be copied. Your changes are still here: try again.", @"No se pudo copiar. Tus cambios siguen aquí: prueba otra vez.");
    if (_work.bare) {
        // The same image: it is in the history already.
        if (vlad_put_png(_png)) [self shut];
        else [self tell:uncopied];
        return;
    }
    [self busy:YES];
    _waiting++;
    dispatch_group_notify(r.under, dispatch_get_main_queue(), ^{
        self->_waiting--;
        [self busy:NO];
        // It stays, out of sight, until the history has it.
        self->_waiting++;
        edit_keeping++;
        uint64_t stamp = r.png ? vlad_keep_marked(r.png, ^(BOOL saved) {
            self->_waiting--;
            edit_keeping--;
            if (saved) return;
            [self->_work kept:nil];
            [self bringBack:vlad_say(@"It was copied, but it couldn't be saved in the history. Your changes are still here.", @"Se copió, pero no se pudo guardar en el historial. Tus cambios siguen aquí.")];
        }) : 0;
        if (!stamp) {
            self->_waiting--;
            edit_keeping--;
            [self tell:uncopied];
            return;
        }
        [self->_work kept:r.of];
        [self goodbye:r.png stamp:stamp];
    });
}

// The result goes up to the notch, as a picture of the screen does.
- (void)goodbye:(NSData *)png stamp:(uint64_t)stamp {
    BOOL seen = self.visible;
    NSRect at = seen ? self.imagePlace : NSZeroRect;
    CGImageRef image = seen ? [_canvas seen:self.backingScaleFactor] : NULL;
    [self shut];
    if (image) vlad_catch_file(vlad_catch(image, at, YES), png, stamp);
    CGImageRelease(image);
}

- (NSRect)imagePlace { return [self convertRectToScreen:[self.contentView convertRect:_canvas.home toView:nil]]; }

- (void)save {
    __weak VladEditor *me = self;
    if (_busy || _off || _saving || [self holds:^{ [me save]; }]) return;
    [self hush];
    _saving = YES;
    VladResult *r = self.result;
    // With nothing drawn it goes as the file it is.
    vlad_save_as(vlad_picture_named(vlad_shot_name(vlad_now()), _work.bare ? _png : nil), ^{ return [r made]; }, ^(BOOL written, BOOL failed) { [self filed:r written:written failed:failed]; });
}

- (void)filed:(VladResult *)r written:(BOOL)written failed:(BOOL)failed {
    _saving = NO;
    if (_off) return;
    if (written) [_work kept:r.of];
    if (_shown) {
        // The app from before comes back to the front, and this keeps the keyboard.
        [self makeKeyAndOrderFront:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (!self->_off) [self makeKeyWindow]; });
    }
    __weak VladEditor *me = self;
    if (failed) [self tell:vlad_say(@"The file couldn't be saved there. Your changes are still here.", @"No se pudo guardar el archivo ahí. Tus cambios siguen aquí.") either:vlad_say(@"Try Again…", @"Probar otra vez…") does:^{ [me save]; } other:vlad_say(@"OK", @"Aceptar") does:^{ [me hush]; }];
}

// ---- dragging it out ----

- (void)dragOut:(NSEvent *)press {
    if (_busy || _off || _turning) return;
    [self hush];
    _carried = [VladCarried new];
    _carried.result = self.result;
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setDataProvider:_carried forTypes:@[NSPasteboardTypeFileURL, vlad_picture_type(_work.bare ? vlad_picture_kind(_png) : nil)]];
    NSSize size = _canvas.home.size;
    double k = MIN(1, MIN(200 / size.width, 140 / size.height));
    size = NSMakeSize(MAX(24, size.width * k), MAX(24, size.height * k));
    CGImageRef seen = [_canvas seen:k * self.backingScaleFactor];
    NSImage *image = seen ? [[NSImage alloc] initWithCGImage:seen size:size] : nil;
    CGImageRelease(seen);
    NSPoint p = [self.contentView convertPoint:press.locationInWindow fromView:nil];
    NSDraggingItem *one = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
    [one setDraggingFrame:NSMakeRect(p.x - size.width / 2, p.y - size.height / 2, size.width, size.height) contents:image];
    [self.contentView beginDraggingSessionWithItems:@[one] event:press source:self];
}
- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    // Copy and nothing else: the Finder must never move what it is given.
    return context == NSDraggingContextOutsideApplication ? NSDragOperationCopy : NSDragOperationNone;
}
// The window is often as large as the screen: once out of its bar it gets out of
// the way, to show where it can be let go.
- (void)draggingSession:(NSDraggingSession *)session movedToPoint:(NSPoint)point {
    NSRect bar = [self convertRectToScreen:NSMakeRect(0, 0, self.frame.size.width, FOOT)];
    if (self.ignoresMouseEvents || NSPointInRect(point, NSInsetRect(bar, 0, -16))) return;
    self.ignoresMouseEvents = YES;
    [self fade:0.12];
}
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation {
    self.ignoresMouseEvents = NO;
    [self fade:1];
    if (operation != NSDragOperationNone && _carried.result.png) [_work kept:_carried.result.of];
    _carried = nil;
    [self makeKeyWindow];
}
- (void)fade:(CGFloat)to {
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.18;
        self.animator.alphaValue = to;
    }];
}

// ---- opening and closing ----

// One of those that are open.
- (void)enlist {
    if (!edit_open) edit_open = [NSMutableArray array];
    if (![edit_open containsObject:self]) [edit_open addObject:self];
}

- (void)showAlone {
    [self enlist];
    _off = NO;
    _shown = YES;
    vlad_allow_cursor();
    [self makeKeyAndOrderFront:nil];
    [self orderFrontRegardless];
    [self makeFirstResponder:_canvas];
}

// The image goes to its place from where it was, and the window comes out behind.
- (void)fly:(CGImageRef)image from:(NSRect)from {
    NSRect to = self.imagePlace, all = NSInsetRect(NSUnionRect(from, to), -40, -40);
    _air = [[VladAside alloc] initWithFrame:all];
    _air.level = self.level + 1;
    _air.ignoresMouseEvents = YES;
    NSView *root = [[NSView alloc] initWithFrame:(NSRect){NSZeroPoint, all.size}];
    root.wantsLayer = YES;
    _air.contentView = root;
    CALayer *picture = [CALayer layer];
    picture.contents = (__bridge id)image;
    picture.contentsGravity = kCAGravityResizeAspectFill;
    picture.minificationFilter = kCAFilterTrilinear;
    picture.masksToBounds = YES;
    [root.layer addSublayer:picture];
    NSRect a = NSOffsetRect(from, -NSMinX(all), -NSMinY(all)), b = NSOffsetRect(to, -NSMinX(all), -NSMinY(all));
    // The springs of the family, at the pace of Appearance.
    static const CGFloat stiff[3] = {260, 420, 560}, damp[3] = {32, 34, 32};
    int pace = MIN(MAX(vlad_skin_now().pace, 0), 2);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    __weak VladEditor *me = self;
    [CATransaction setCompletionBlock:^{ [me land]; }];
    picture.frame = b;
    picture.cornerRadius = 0;
    NSArray *keys = @[@"position", @"bounds", @"cornerRadius"];
    NSArray *before = @[[NSValue valueWithPoint:NSMakePoint(NSMidX(a), NSMidY(a))], [NSValue valueWithRect:(NSRect){NSZeroPoint, a.size}], @12];
    for (NSUInteger i = 0; i < keys.count; i++) {
        CASpringAnimation *go = [CASpringAnimation animationWithKeyPath:keys[i]];
        go.stiffness = stiff[pace];
        go.damping = damp[pace];
        go.duration = MIN(go.settlingDuration, 0.5);
        go.fromValue = before[i];
        [picture addAnimation:go forKey:keys[i]];
    }
    [CATransaction commit];
    _canvas.alphaValue = 0;
    [_air orderFrontRegardless];
}

- (void)land {
    if (!_air) return;
    VladAside *air = _air;
    _air = nil;
    _canvas.alphaValue = 1;
    // The two for a moment, one over the other, or it would blink.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [air orderOut:nil]; });
}

- (void)showFrom:(NSRect)from image:(CGImageRef)first {
    if (first) [_canvas show:first of:(NSRect){NSZeroPoint, _work.size}];
    [self showAlone];
    if (first && !NSIsEmptyRect(from) && !vlad_calm()) [self fly:first from:from];
}

// Asks once if there is something to lose.
- (void)leave {
    if (_busy || _off) return;
    [_canvas settle];
    if (!_work.unsaved) {
        [self shut];
        return;
    }
    if (_asking) {
        // Not by the same press, held or doubled.
        if (CACurrentMediaTime() - _asked > 0.35) [self shut];
        return;
    }
    _asking = YES;
    _asked = CACurrentMediaTime();
    __weak VladEditor *me = self;
    [self tell:vlad_say(@"Discard your changes? Esc again discards them.", @"¿Descartar tus cambios? Esc otra vez los descarta.") either:vlad_say(@"Keep Editing", @"Seguir editando") does:^{ [me hush]; } other:vlad_say(@"Discard", @"Descartar") does:^{ [me shut]; }];
}

// There is something here that would be lost.
- (BOOL)losing {
    [_canvas settle];
    return _work.unsaved;
}

// Vlad is quitting. Esc and anything else that goes on with the image is a no.
- (void)askToQuit:(void (^)(void))then {
    if (_shown) [self showAlone];
    _asking = NO;
    __weak VladEditor *me = self;
    [self tell:vlad_say(@"Quit Vlad and discard your changes to this image?", @"¿Salir de Vlad y descartar tus cambios en esta imagen?") either:vlad_say(@"Keep Editing", @"Seguir editando") does:^{ [me hush]; }
        other:vlad_say(@"Quit", @"Salir") does:^{
            [me shut];
            then();
        }];
}

- (void)shut {
    if (_off) return;
    _off = YES;
    _turn++;
    _then = nil;
    [self land];
    [_canvas settle];
    // Nothing keeps drawing behind a closed window.
    for (NSView *view in self.contentView.subviews) if ([view isKindOfClass:VladControl.class]) [(VladControl *)view rest];
    [self orderOut:nil];
    [edit_open removeObject:self];
    void (^over)(void) = self.over;
    self.over = nil;
    if (over) over();
}

- (void)bringBack:(NSString *)why {
    _off = NO;
    if (_shown) [self showAlone];
    [self tell:why];
}

// ---- the keyboard ----

// A click on a control does not take the keyboard away from the image: Return
// still ends it, and the arrows move what is chosen.
- (BOOL)makeFirstResponder:(NSResponder *)to {
    if ([to isKindOfClass:VladControl.class] && NSApp.currentEvent.type == NSEventTypeLeftMouseDown && NSApp.currentEvent.window == self) return YES;
    return [super makeFirstResponder:to];
}

- (void)sendEvent:(NSEvent *)e {
    BOOL press = e.type == NSEventTypeLeftMouseDown || e.type == NSEventTypeKeyDown;
    if (press && _air) [self land];
    // It is on its way out: what is done now would be lost. While it waits for the
    // image it can still be called off.
    if (press && _busy) {
        if (_then && e.type == NSEventTypeKeyDown && e.keyCode == KEY_ESC) [self callOff];
        return;
    }
    // Drawing goes on: that is an answer too.
    if (e.type == NSEventTypeLeftMouseDown && NSPointInRect([self.contentView convertPoint:e.locationInWindow fromView:nil], _canvas.frame)) {
        [self hush];
        [self improve:NO];
    }
    [super sendEvent:e];
}

- (void)becomeKeyWindow {
    [super becomeKeyWindow];
    [self refresh];
}

- (void)resignKeyWindow {
    [super resignKeyWindow];
    [_canvas unhand];
}

- (void)cancelOperation:(id)sender {
    if (_asking || !_band.hidden) {
        if (_asking) [self leave];
        else [self hush];
        return;
    }
    if (_turning) {
        [self callOff];
        return;
    }
    if (self.improving) {
        [self improve:NO];
        return;
    }
    if ([_canvas letGo]) return;
    if (_canvas.tool == VLAD_CROP) [_canvas leaveCrop:NO];
    else [self leave];
}

- (void)keyDown:(NSEvent *)e {
    if (e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption)) {
        [super keyDown:e];
        return;
    }
    double step = e.modifierFlags & NSEventModifierFlagShift ? 10 : 1;
    switch (e.keyCode) {
        case KEY_ESC: if (!e.isARepeat) [self cancelOperation:nil]; return;
        case KEY_ENTER: case KEY_ENTER_FAR:
            if (e.isARepeat) return;
            if (!_band.hidden) _either.fire();
            else if (_canvas.tool == VLAD_CROP) [_canvas leaveCrop:YES];
            else [self finish];
            return;
        case KEY_BACK: case KEY_DELETE: [_canvas erase]; return;
        case KEY_LEFT: [_canvas nudge:NSMakeSize(-step, 0)]; return;
        case KEY_RIGHT: [_canvas nudge:NSMakeSize(step, 0)]; return;
        case KEY_UP: [_canvas nudge:NSMakeSize(0, -step)]; return;
        case KEY_DOWN: [_canvas nudge:NSMakeSize(0, step)]; return;
    }
    NSString *key = e.charactersIgnoringModifiers.uppercaseString;
    if ([key isEqualToString:@"I"]) {
        if (!e.isARepeat) [self improve:!self.improving];
        return;
    }
    for (VladTool t = 0; t < VLAD_TOOLS && key.length; t++) {
        if (![key isEqualToString:vlad_tool_key(t)]) continue;
        [self pick:t];
        return;
    }
    [super keyDown:e];
}

- (BOOL)performKeyEquivalent:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift);
    if ((held & ~NSEventModifierFlagShift) != NSEventModifierFlagCommand || _busy) return [super performKeyEquivalent:e];
    NSString *key = e.charactersIgnoringModifiers.lowercaseString;
    BOOL shift = (held & NSEventModifierFlagShift) != 0;
    if ([key isEqualToString:@"z"]) {
        NSTextView *writer = _canvas.typing ? (NSTextView *)self.firstResponder : nil;
        // The letters first, while there are any being written.
        if ([writer isKindOfClass:NSTextView.class]) {
            if (shift) [writer.undoManager redo];
            else if (writer.undoManager.canUndo) [writer.undoManager undo];
        } else {
            [self hush];
            if (shift) [_canvas redo];
            else [self back];
        }
        return YES;
    }
    // On some keyboards the plus is over the equals.
    int way = [key isEqualToString:@"+"] || [key isEqualToString:@"="] ? 1 : [key isEqualToString:@"-"] || [key isEqualToString:@"_"] ? -1 : 0;
    if (way) {
        [_canvas step:way];
        return YES;
    }
    if (shift) return [super performKeyEquivalent:e];
    if ([key isEqualToString:@"0"]) {
        [_canvas seeWhole];
        return YES;
    }
    if (_canvas.typing && [self.firstResponder isKindOfClass:NSTextView.class]) {
        NSTextView *writer = (NSTextView *)self.firstResponder;
        NSDictionary *does = @{@"a": @"selectAll:", @"v": @"paste:", @"x": @"cut:"};
        if (does[key]) return [writer tryToPerform:NSSelectorFromString(does[key]) with:self];
        if ([key isEqualToString:@"c"] && writer.selectedRange.length) return [writer tryToPerform:@selector(copy:) with:self];
    }
    if (e.isARepeat) return YES;
    if ([key isEqualToString:@"c"] || e.keyCode == KEY_ENTER || e.keyCode == KEY_ENTER_FAR) [self finish];
    else if ([key isEqualToString:@"s"]) [self save];
    // ⌘Q closes this and Vlad stays, as in the settings.
    else if ([key isEqualToString:@"w"] || [key isEqualToString:@"q"]) [self leave];
    else return [super performKeyEquivalent:e];
    return YES;
}

// ---- for the checks ----

- (BOOL)waiting { return _waiting > 0; }
- (BOOL)busy { return _busy; }
@end

@implementation VladBench
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
// Its bars, and all that is not the image, move the window.
- (void)mouseDown:(NSEvent *)e {
    [((VladEditor *)self.window).canvas settle];
    [self.window performWindowDragWithEvent:e];
}
@end

// ---- from outside ----

BOOL vlad_is_edit(NSWindow *window) { return [window isKindOfClass:VladEditor.class]; }

BOOL vlad_edit_image(uint64_t ident, NSData *png, CGImageRef first, NSRect from, void (^over)(void)) {
    for (VladEditor *one in edit_open) {
        if (one.ident != ident) continue;
        // Already open: it comes to the front, and tells whoever asked too.
        void (^before)(void) = one.over;
        if (over) one.over = ^{
            if (before) before();
            over();
        };
        [one showAlone];
        return YES;
    }
    NSSize size = vlad_image_size(png);
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSMakePoint(NSMidX(from), NSMidY(from)), s.frame)) screen = s;
    if (size.width < 1 || size.height < 1 || !screen) {
        NSBeep();
        return NO;
    }
    vlad_by_keys = NO;
    VladEditor *one = [[VladEditor alloc] initWithPNG:png size:size room:screen.visibleFrame picture:NO];
    one.ident = ident;
    one.over = over;
    // Not one right over another.
    NSUInteger others = edit_open.count % 6;
    if (others) [one setFrameOrigin:NSMakePoint(NSMinX(one.frame) + 24 * others, NSMinY(one.frame) - 24 * others)];
    [one showFrom:from image:first];
    return YES;
}

// The copy "ident" of the history: its image, the small one to begin with, and
// where it shows on the screen, by its left, top, width and height: see
// "picture_at" in edit.blood.
uint64_t vlad_edit(uint64_t ident, const uint8_t *path, size_t n, const uint8_t *small, size_t m, const float *place, size_t k) {
    @autoreleasepool {
        NSData *png = [NSData dataWithContentsOfFile:vlad_string(path, n) options:NSDataReadingMappedIfSafe error:nil];
        if (!png.length) return 0;
        CGImageRef first = vlad_image_read([NSData dataWithContentsOfFile:vlad_string(small, m)]);
        NSRect from = NSZeroRect;
        if (place && k >= 4 && place[2] > 0) from = NSMakeRect(place[0], place[1] - place[3], place[2], place[3]);
        // Once the panel is on its way out: it would take the keyboard with it.
        vlad_later(^{
            vlad_edit_image(ident, png, first, from, nil);
            CGImageRelease(first);
        });
        return 1;
    }
}

// One after another, those with something to lose are asked about. What is being
// copied or saved is given the time to be.
void vlad_edit_leave(void (^then)(void)) {
    BOOL busy = edit_keeping > 0;
    for (VladEditor *one in edit_open) busy = busy || one.busy;
    if (busy) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ vlad_edit_leave(then); });
        return;
    }
    for (VladEditor *one in edit_open) {
        if (!one.losing) continue;
        [one askToQuit:^{ vlad_edit_leave(then); }];
        return;
    }
    then();
}

// What was used last, as it was left the other day.
uint64_t vlad_edit_look(uint64_t code) {
    edit_look = vlad_look_from(code);
    return vlad_look_code(edit_look);
}

// ---- for tools/check_mark.m and the pictures: never put on screen ----

NSWindow *vlad_edit_unseen(NSData *png, NSSize room) {
    [NSApplication sharedApplication];
    VladEditor *one = [[VladEditor alloc] initWithPNG:png size:vlad_image_size(png) room:(NSRect){NSZeroPoint, room} picture:YES];
    [one makeFirstResponder:one.canvas];
    vlad_edit_wait(one);
    return one;
}
VladCanvas *vlad_edit_canvas(NSWindow *window) { return ((VladEditor *)window).canvas; }
void vlad_edit_wait(NSWindow *window) {
    NSDate *most = [NSDate dateWithTimeIntervalSinceNow:20];
    while (((VladEditor *)window).waiting && most.timeIntervalSinceNow > 0) {
        @autoreleasepool { [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]]; }
    }
}
