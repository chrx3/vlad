// The window of the image editor: the image with its marks, the tools over it and
// what they are drawn with under it. It is of the glass of the settings, and each
// image has one of its own. The result is painted away from the screen, once for
// each moment, and goes to the clipboard and the history, to a file or wherever it
// is dragged.
#import "mark.h"

// The bars over and under the image, what it has at its sides, and the least it
// is given, so that a tiny one still has its tools.
static const CGFloat HEAD = 54, FOOT = 54, SIDE = 16, PAD = 20, LEAST_W = 690, LEAST_H = 150;
static const CGFloat TOOL_W = 38, TOOL_H = 34, ICON = 30, GAP = 8, INK_W = 31, DONE_W = 86, ZOOM_W = 54;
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
    vlad_fill(self.bounds, vlad_white(held ? 0.3 : 0.12));
    edit_symbol(self.symbol, self.bounds, 13, NSFontWeightMedium, vlad_white(self.enabled ? 1 : 0.35));
    [self ring:NSInsetRect(self.bounds, 1, 1)];
}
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

@implementation VladEditor {
    NSData *_png;
    // Read once, and only touched in the queue.
    CGImageRef _full;
    dispatch_queue_t _queue;
    double _scale;
    VladWork *_work;
    // What the canvas asked for last.
    VladPhoto *_photo;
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
- (NSArray<VladButton *> *)whole { return @[]; }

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
    _undo = [self add:VladIcon.class at:NSMakeRect(NSMinX(_redo.frame) - 4 - ICON, y, ICON, ICON) fire:^{ [me.canvas undo]; }];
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

    NSArray<NSView *> *loop = [[@[_canvas, _tools] arrayByAddingObjectsFromArray:whole] arrayByAddingObjectsFromArray:@[_done, _inks, _thicks, _farther, _zoom, _nearer, _undo, _redo, _save, _other, _either, _close]];
    for (NSUInteger i = 0; i < loop.count; i++) loop[i].nextKeyView = loop[(i + 1) % loop.count];
    self.initialFirstResponder = _canvas;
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

    BOOL band = !_band.hidden;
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
    // Another image in place of the one there was.
    if (_work.photo != _photo) [_canvas again];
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
    VladPhoto *photo = _photo = _work.photo;
    __block CGImageRef image = NULL;
    [self aside:^{
        CGImageRef from = photo ? photo.image : [self read];
        if (from) image = vlad_image_shown(from, part, pixels);
    } then:^{
        // Not if the image is another by now.
        if (image && photo == self->_photo) [self.canvas show:image of:part];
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
    double scale = _scale;
    dispatch_group_enter(r.under);
    dispatch_async(_queue, ^{
        @autoreleasepool {
            CGImageRef made = vlad_image_marked(photo ? photo.image : [self read], marks, crop);
            r.png = vlad_image_png(made, scale);
            CGImageRelease(made);
        }
        dispatch_group_leave(r.under);
    });
    return r;
}

// ---- finishing ----

- (void)pick:(VladTool)tool {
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
    if (_busy || _off) return;
    [self hush];
    [_canvas leaveCrop:YES];
    VladResult *r = self.result;
    NSString *uncopied = vlad_say(@"It couldn't be copied. Your marks are still here: try again.", @"No se pudo copiar. Tus marcas siguen aquí: prueba otra vez.");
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
        uint64_t stamp = r.png ? vlad_keep_marked(r.png, ^(BOOL saved) {
            self->_waiting--;
            if (saved) return;
            [self->_work kept:nil];
            [self bringBack:vlad_say(@"It was copied, but it couldn't be saved in the history. Your marks are still here.", @"Se copió, pero no se pudo guardar en el historial. Tus marcas siguen aquí.")];
        }) : 0;
        if (!stamp) {
            self->_waiting--;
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
    if (image) vlad_catch(image, at, png, stamp);
    CGImageRelease(image);
}

- (NSRect)imagePlace { return [self convertRectToScreen:[self.contentView convertRect:_canvas.home toView:nil]]; }

- (void)save {
    if (_busy || _off || _saving) return;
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
    if (failed) [self tell:vlad_say(@"The file couldn't be saved there. Your marks are still here.", @"No se pudo guardar el archivo ahí. Tus marcas siguen aquí.") either:vlad_say(@"Try Again…", @"Probar otra vez…") does:^{ [me save]; } other:vlad_say(@"OK", @"Aceptar") does:^{ [me hush]; }];
}

// ---- dragging it out ----

- (void)dragOut:(NSEvent *)press {
    if (_busy || _off) return;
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

- (void)showAlone {
    if (!edit_open) edit_open = [NSMutableArray array];
    if (![edit_open containsObject:self]) [edit_open addObject:self];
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
    [self tell:vlad_say(@"Discard your marks? Esc again discards them.", @"¿Descartar tus marcas? Esc otra vez las descarta.") either:vlad_say(@"Keep Editing", @"Seguir editando") does:^{ [me hush]; } other:vlad_say(@"Discard", @"Descartar") does:^{ [me shut]; }];
}

- (void)shut {
    if (_off) return;
    _off = YES;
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
    // It is on its way out: what is done now would be lost.
    if (press && _busy) return;
    // Drawing goes on: that is an answer too.
    if (e.type == NSEventTypeLeftMouseDown && NSPointInRect([self.contentView convertPoint:e.locationInWindow fromView:nil], _canvas.frame)) [self hush];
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
            else [_canvas undo];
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
