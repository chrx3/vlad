// The image with its marks, and the hand that draws, chooses, moves and resizes
// them. Only the mark in the hand is painted as it moves: those under it and
// those over it wait in views of their own, so a frame costs the same with one
// mark as with a hundred.
#import "mark.h"

// Around the image, where handles stick out and a press still counts, so that a
// corner of it can be taken.
enum { HOLD = 14 };
// In points: how wide a handle is, how near a press takes it, how near one takes
// a mark, and how far the hand has to go to be drawing.
static const double GRIP = 9, REACH = 11, SLACK = 5, SLIP = 3;

// ---- what the tools are called ----

NSString *vlad_tool_name(VladTool tool) {
    switch (tool) {
        case VLAD_ARROW: return vlad_say(@"Arrow", @"Flecha");
        case VLAD_BOX: return vlad_say(@"Rectangle", @"Rectángulo");
        case VLAD_PEN: return vlad_say(@"Pen", @"Lápiz");
        case VLAD_GLOW: return vlad_say(@"Highlighter", @"Resaltador");
        case VLAD_WORDS: return vlad_say(@"Text", @"Texto");
        case VLAD_STEP: return vlad_say(@"Numbered Steps", @"Pasos numerados");
        case VLAD_COVER: return vlad_say(@"Cover", @"Tapar");
        default: return vlad_say(@"Crop", @"Recortar");
    }
}

NSString *vlad_tool_symbol(VladTool tool) {
    return @[@"arrow.up.right", @"rectangle", @"scribble", @"highlighter", @"textformat", @"1.circle", @"eye.slash", @"crop"][tool];
}

NSString *vlad_tool_key(VladTool tool) { return @[@"A", @"R", @"P", @"H", @"T", @"N", @"C", @"X"][tool]; }

NSString *vlad_mark_name(NSArray<VladMark *> *marks, VladMark *m) {
    if (m.kind == VLAD_COVER) return vlad_say(@"Covered area", @"Zona tapada");
    NSString *what;
    switch (m.kind) {
        case VLAD_PEN: what = vlad_say(@"Pen stroke", @"Trazo de lápiz"); break;
        case VLAD_GLOW: what = vlad_say(@"Highlight", @"Resaltado"); break;
        case VLAD_WORDS: what = [NSString stringWithFormat:vlad_say(@"Text “%@”", @"Texto «%@»"), m.text]; break;
        case VLAD_STEP: what = [NSString stringWithFormat:vlad_say(@"Step %lu", @"Paso %lu"), vlad_step_number(marks, m)]; break;
        default: what = vlad_tool_name(m.kind);
    }
    for (NSInteger i = 0; i < VLAD_INKS; i++) {
        if (vlad_ink(i) == m.colour) return [NSString stringWithFormat:@"%@, %@", what, vlad_ink_name(i).lowercaseString];
    }
    return what;
}

// ---- its parts ----

// A sheet to paint on that the pointer goes through.
@interface VladPaper : NSView
@property(copy) void (^paint)(CGContextRef to, NSRect dirty);
@end
@implementation VladPaper
- (BOOL)isFlipped { return YES; }
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (BOOL)isAccessibilityElement { return NO; }
- (void)drawRect:(NSRect)dirty { if (self.paint) self.paint(NSGraphicsContext.currentContext.CGContext, dirty); }
@end

// Where a text is written. Its own letters are clear: the mark is painted under
// them as it will be, and this only adds the caret and what is selected.
@interface VladWriter : NSTextView
@property(copy) void (^wrote)(void);
@end
@implementation VladWriter
- (void)didChangeText {
    [super didChangeText];
    if (self.wrote) self.wrote();
}
// An accent on its way to its letter is seen too.
- (void)setMarkedText:(id)string selectedRange:(NSRange)chosen replacementRange:(NSRange)range {
    [super setMarkedText:string selectedRange:chosen replacementRange:range];
    if (self.wrote) self.wrote();
}
@end

// A mark, for a screen reader.
@interface VladMarkSaid : NSAccessibilityElement
@property NSUInteger ident;
@property(weak) VladCanvas *canvas;
@end

// What the hand is doing: a new mark, moving one, pulling a handle of it, and the
// same three with the crop.
typedef enum { RESTING, DRAWING, MOVING, PULLING, FRAMING, SLIDING, STRETCHING } VladHand;

@interface VladCanvas () <NSTextViewDelegate>
- (void)choose:(NSUInteger)ident;
- (NSRect)onScreen:(VladMark *)mark;
@end

@implementation VladMarkSaid
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (VladMark *)mark { return [self.canvas.work mark:self.ident]; }
- (NSString *)accessibilityLabel { return vlad_mark_name(self.canvas.work.marks, self.mark); }
- (id)accessibilityParent { return self.canvas; }
- (NSRect)accessibilityFrame { return [self.canvas onScreen:self.mark]; }
- (BOOL)isAccessibilitySelected { return self.canvas.chosen.ident == self.ident; }
- (id)accessibilityValue { return self.isAccessibilitySelected ? vlad_say(@"selected", @"elegido") : @""; }
- (NSString *)accessibilityHelp { return vlad_say(@"Press to choose it, Backspace to remove it, arrows to move it", @"Pulsa para elegirlo, Retroceso para quitarlo, flechas para moverlo"); }
- (BOOL)accessibilityPerformPress {
    if (!self.mark) return NO;
    [self.canvas choose:self.ident];
    return YES;
}
- (BOOL)accessibilityPerformDelete {
    if (!self.accessibilityPerformPress) return NO;
    [self.canvas erase];
    return YES;
}
@end

@implementation VladCanvas {
    VladFlipped *_sheet, *_desk;
    VladPaper *_photo, *_under, *_live, *_over, *_grips;
    CGImageRef _image;
    // The part of the image that is made, the one that is shown, and points of
    // the screen per pixel of it.
    NSRect _made, _shown, _room;
    NSSize _asked, _k;
    NSUInteger _choice;
    // The mark in the hand, among the rest as they are painted, and where.
    VladMark *_held;
    NSArray<VladMark *> *_all;
    NSUInteger _heldAt;
    VladHand _hand;
    NSPoint _from, _press, _last;
    VladMark *_was;
    NSUInteger _handle;
    BOOL _moved;
    NSRect _crop, _cropWas;
    VladTool _before;
    VladWriter *_writer;
    NSTextStorage *_words;
    CFTimeInterval _nudged;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)canBecomeKeyView { return YES; }
- (BOOL)becomeFirstResponder { return _grips.needsDisplay = YES; }
- (BOOL)resignFirstResponder { return _grips.needsDisplay = YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)dealloc { CGImageRelease(_image); }

- (instancetype)initWithWork:(VladWork *)work {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _work = work;
    _all = work.marks;
    _heldAt = NSNotFound;
    _look = VLAD_LOOK_ORIGINAL;
    _shown = work.crop;
    self.wantsLayer = YES;
    _sheet = [[VladFlipped alloc] initWithFrame:NSZeroRect];
    _sheet.wantsLayer = YES;
    _sheet.clipsToBounds = YES;
    [self addSubview:_sheet];
    __weak VladCanvas *me = self;
    _photo = [self paper:^(CGContextRef to, NSRect dirty) { [me paintPhoto:to]; } on:_sheet];
    _under = [self paper:^(CGContextRef to, NSRect dirty) { [me paint:to which:-1 dirty:dirty]; } on:_sheet];
    // Pixels of the image are its points.
    _desk = [[VladFlipped alloc] initWithFrame:NSZeroRect];
    [_sheet addSubview:_desk];
    _live = [self paper:^(CGContextRef to, NSRect dirty) { [me paint:to which:0 dirty:dirty]; } on:_sheet];
    _over = [self paper:^(CGContextRef to, NSRect dirty) { [me paint:to which:1 dirty:dirty]; } on:_sheet];
    _live.hidden = _over.hidden = _desk.hidden = YES;
    _grips = [self paper:^(CGContextRef to, NSRect dirty) { [me paintGrips:to]; } on:self];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}

- (VladPaper *)paper:(void (^)(CGContextRef to, NSRect dirty))paint on:(NSView *)view {
    VladPaper *p = [[VladPaper alloc] initWithFrame:NSZeroRect];
    p.paint = paint;
    p.wantsLayer = YES;
    p.clipsToBounds = YES;
    p.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
    [view addSubview:p];
    return p;
}

// ---- where it all is ----

// All of the image while it is cropped, and then what is left of it.
- (NSRect)part { return _tool == VLAD_CROP ? (NSRect){NSZeroPoint, _work.size} : _work.crop; }

- (void)fit:(NSRect)room {
    _room = room;
    _shown = self.part;
    double k = MIN(1, MIN(room.size.width / _shown.size.width, room.size.height / _shown.size.height));
    double w = MAX(1, round(_shown.size.width * k)), h = MAX(1, round(_shown.size.height * k));
    _k = NSMakeSize(w / _shown.size.width, h / _shown.size.height);
    self.frame = NSInsetRect(NSMakeRect(round(NSMidX(room) - w / 2), round(NSMidY(room) - h / 2), w, h), -HOLD, -HOLD);
    _sheet.frame = NSMakeRect(HOLD, HOLD, w, h);
    _under.frame = _live.frame = _over.frame = _desk.frame = _sheet.bounds;
    _desk.bounds = _shown;
    _grips.frame = self.bounds;
    [self frameWriter];
    [self layPhoto];
    [self redraw];
    CGFloat scale = self.window.backingScaleFactor ?: 1;
    _asked = NSMakeSize(w * scale, h * scale);
    if (self.wanted) self.wanted(_shown, _asked);
}

// On a screen with other pixels they are made again.
- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    if (!NSIsEmptyRect(_room)) [self fit:_room];
}

- (NSRect)place { return [self.superview convertRect:_sheet.bounds fromView:_sheet]; }

- (NSRect)viewed:(NSRect)r { return NSMakeRect((r.origin.x - _shown.origin.x) * _k.width, (r.origin.y - _shown.origin.y) * _k.height, r.size.width * _k.width, r.size.height * _k.height); }
- (NSPoint)viewedPoint:(NSPoint)p { return NSMakePoint((p.x - _shown.origin.x) * _k.width + HOLD, (p.y - _shown.origin.y) * _k.height + HOLD); }
- (NSPoint)pixel:(NSPoint)v { return NSMakePoint((v.x - HOLD) / _k.width + _shown.origin.x, (v.y - HOLD) / _k.height + _shown.origin.y); }
- (NSRect)onScreen:(VladMark *)mark {
    if (!mark || !self.window) return NSZeroRect;
    return [self.window convertRectToScreen:[_sheet convertRect:NSIntersectionRect([self viewed:mark.box], _sheet.bounds) toView:nil]];
}

- (void)layPhoto {
    if (!_image) return;
    _photo.frame = [self viewed:_made];
    _photo.needsDisplay = YES;
}

- (void)show:(CGImageRef)image of:(NSRect)part {
    CGImageRetain(image);
    CGImageRelease(_image);
    _image = image;
    _made = part;
    [self layPhoto];
}

// ---- painting ----

- (void)paintPhoto:(CGContextRef)to {
    NSSize size = _photo.bounds.size;
    CGContextTranslateCTM(to, 0, size.height);
    CGContextScaleCTM(to, 1, -1);
    CGRect at = CGContextConvertRectToDeviceSpace(to, (NSRect){NSZeroPoint, size});
    BOOL exact = fabs(at.size.width - CGImageGetWidth(_image)) < 1 && fabs(at.size.height - CGImageGetHeight(_image)) < 1;
    CGContextSetInterpolationQuality(to, exact ? kCGInterpolationNone : kCGInterpolationMedium);
    CGContextDrawImage(to, (NSRect){NSZeroPoint, size}, _image);
}

// Those under the one in the hand (-1), itself (0) or those over it (1).
- (void)paint:(CGContextRef)to which:(int)which dirty:(NSRect)dirty {
    BOOL held = _heldAt != NSNotFound;
    if (!held && which >= 0) return;
    NSRange range = !held ? NSMakeRange(0, _all.count) : which < 0 ? NSMakeRange(0, _heldAt) : which ? NSMakeRange(_heldAt + 1, _all.count - _heldAt - 1) : NSMakeRange(_heldAt, 1);
    [self scale:to];
    vlad_marks_draw(to, _all, range, NSMakeRect(dirty.origin.x / _k.width + _shown.origin.x, dirty.origin.y / _k.height + _shown.origin.y, dirty.size.width / _k.width, dirty.size.height / _k.height));
}
- (void)scale:(CGContextRef)to {
    CGContextScaleCTM(to, _k.width, _k.height);
    CGContextTranslateCTM(to, -_shown.origin.x, -_shown.origin.y);
}

- (void)paintGrip:(NSPoint)p {
    NSRect r = NSMakeRect(p.x - GRIP / 2, p.y - GRIP / 2, GRIP, GRIP);
    [NSGraphicsContext saveGraphicsState];
    NSShadow *under = [NSShadow new];
    under.shadowBlurRadius = 2;
    under.shadowOffset = NSMakeSize(0, -0.5);
    under.shadowColor = [NSColor colorWithWhite:0 alpha:0.5];
    [under set];
    vlad_fill(r, NSColor.whiteColor);
    [NSGraphicsContext restoreGraphicsState];
    [[NSColor colorWithWhite:0 alpha:vlad_contrasty() ? 1 : 0.55] setStroke];
    NSBezierPath *edge = vlad_capsule(NSInsetRect(r, 0.25, 0.25));
    edge.lineWidth = vlad_contrasty() ? 1.5 : 0.75;
    [edge stroke];
}

static void canvas_frame(NSRect r, double wide) {
    // Seen over anything: a white line with a dark one around it.
    NSBezierPath *path = [NSBezierPath bezierPathWithRect:r];
    path.lineWidth = wide + 1.5;
    [[NSColor colorWithWhite:0 alpha:0.45] setStroke];
    [path stroke];
    path.lineWidth = wide;
    [NSColor.whiteColor setStroke];
    [path stroke];
}

- (void)paintGrips:(CGContextRef)to {
    // Where it ends, for one as dark as the window.
    [vlad_white(vlad_contrasty() ? 0.6 : 0.16) setFill];
    NSFrameRectWithWidthUsingOperation(NSInsetRect(_sheet.frame, -1, -1), 1, NSCompositingOperationSourceOver);
    if (vlad_by_keys && !_choice && self.window.firstResponder == self) {
        [vlad_white(0.92) setFill];
        NSFrameRectWithWidthUsingOperation(NSInsetRect(_sheet.frame, -4, -4), 1.5, NSCompositingOperationSourceOver);
    }
    if (_tool == VLAD_CROP) {
        [self paintCrop:to];
        return;
    }
    VladMark *m = self.chosen;
    if (!m || _hand == DRAWING || _writer) return;
    NSPoint at[8];
    NSUInteger n = [m handles:at];
    if (m.kind != VLAD_ARROW && m.kind != VLAD_BOX && m.kind != VLAD_COVER) {
        canvas_frame(NSOffsetRect([self viewed:m.box], HOLD, HOLD), vlad_contrasty() ? 2 : 1);
    }
    for (NSUInteger i = 0; i < n; i++) [self paintGrip:[self viewedPoint:at[i]]];
}

- (void)paintCrop:(CGContextRef)to {
    NSRect r = NSOffsetRect([self viewed:self.cropNow], HOLD, HOLD);
    CGContextSaveGState(to);
    CGContextAddRect(to, _sheet.frame);
    CGContextAddRect(to, r);
    CGContextSetRGBFillColor(to, 0, 0, 0, 0.58);
    CGContextEOFillPath(to);
    CGContextRestoreGState(to);
    canvas_frame(r, 1.5);
    if (_hand == FRAMING || _hand == SLIDING || _hand == STRETCHING) {
        // Its thirds, to place things by, only while it moves.
        for (int i = 0; i < 4; i++) {
            [[NSColor colorWithWhite:i % 2 alpha:i % 2 ? 0.5 : 0.22] setFill];
            CGFloat x = round(NSMinX(r) + r.size.width * (1 + i / 2) / 3) + i % 2, y = round(NSMinY(r) + r.size.height * (1 + i / 2) / 3) + i % 2;
            NSRectFillUsingOperation(NSMakeRect(x, NSMinY(r), 1, r.size.height), NSCompositingOperationSourceOver);
            NSRectFillUsingOperation(NSMakeRect(NSMinX(r), y, r.size.width, 1), NSCompositingOperationSourceOver);
        }
    }
    NSPoint at[8];
    vlad_rect_handles(self.cropNow, at);
    for (int i = 0; i < 8; i++) [self paintGrip:[self viewedPoint:at[i]]];
}

- (void)redraw {
    _under.needsDisplay = _live.needsDisplay = _over.needsDisplay = _grips.needsDisplay = YES;
}

- (NSRect)spot:(VladMark *)m { return m ? NSInsetRect([self viewed:m.ink], -2, -2) : NSZeroRect; }

// Where the frame and the handles of a mark are.
- (void)dirtyGrips:(VladMark *)m {
    if (m) [_grips setNeedsDisplayInRect:NSInsetRect(NSOffsetRect([self viewed:m.box], HOLD, HOLD), -GRIP - 3, -GRIP - 3)];
}

// Takes a mark in the hand, or shows it as it is now there.
- (void)hold:(VladMark *)m {
    NSRect was = [self spot:_held];
    [self dirtyGrips:_held ?: self.chosen];
    if (!_held) {
        VladMark *before = [_work mark:m.ident];
        _heldAt = before ? [_work.marks indexOfObjectIdenticalTo:before] : _work.marks.count;
        _live.hidden = NO;
        _over.hidden = _heldAt + 1 >= _work.marks.count;
        // The others part to leave it its place.
        if (before) _under.needsDisplay = _over.needsDisplay = YES;
    }
    _held = m;
    NSMutableArray *all = [_work.marks mutableCopy];
    if (_heldAt < all.count) all[_heldAt] = m;
    else [all addObject:m];
    _all = all;
    [_live setNeedsDisplayInRect:NSUnionRect(was, [self spot:m])];
    [self dirtyGrips:m];
}

// Lets go of it: it is among the rest again, as the work has it.
- (void)drop {
    if (!_held) return;
    NSRect spot = [self spot:_held];
    BOOL last = _heldAt >= _work.marks.count || (_heldAt == _work.marks.count - 1 && !_was);
    [self dirtyGrips:_held];
    _held = nil;
    _heldAt = NSNotFound;
    _all = _work.marks;
    _live.hidden = _over.hidden = YES;
    [_live setNeedsDisplayInRect:spot];
    if (last) [_under setNeedsDisplayInRect:spot];
    else _under.needsDisplay = YES;
}

// The work changed by other means: undoing, erasing, another colour.
- (void)follow {
    _all = _work.marks;
    if (_choice && ![_work mark:_choice]) _choice = 0;
    if (!NSEqualRects(_shown, self.part)) [self fit:_room];
    else [self redraw];
    [self tell];
}

- (void)tell {
    if (self.changed) self.changed();
    NSAccessibilityPostNotification(self, NSAccessibilityLayoutChangedNotification);
}

- (CGImageRef)seen:(CGFloat)scale {
    NSSize size = _sheet.bounds.size;
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, MAX(1, round(size.width * scale)), MAX(1, round(size.height * scale)), 8, 0, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colours);
    if (!to) return NULL;
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextScaleCTM(to, scale, scale);
    if (_image) {
        NSRect at = [self viewed:_made];
        CGContextDrawImage(to, CGRectMake(at.origin.x, size.height - NSMaxY(at), at.size.width, at.size.height), _image);
    }
    CGContextTranslateCTM(to, 0, size.height);
    CGContextScaleCTM(to, 1, -1);
    [self scale:to];
    vlad_marks_draw(to, _all, NSMakeRange(0, _all.count), _shown);
    CGImageRef out = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    return out;
}

// ---- choosing ----

- (VladMark *)chosen { return _held && _held.ident == _choice ? _held : _choice ? [_work mark:_choice] : nil; }

- (void)choose:(NSUInteger)ident {
    if (ident == _choice) return;
    [self dirtyGrips:self.chosen];
    _choice = ident;
    [self dirtyGrips:self.chosen];
    [self tell];
}

- (BOOL)letGo {
    if (_hand != RESTING || _writer) {
        [self settle];
        return YES;
    }
    if (!_choice) return NO;
    [self choose:0];
    return YES;
}

- (void)setTool:(VladTool)tool {
    [self settle];
    if (tool == _tool) return;
    BOOL cropping = tool == VLAD_CROP;
    if (cropping) _before = _tool, _cropWas = _work.crop;
    _tool = tool;
    _choice = 0;
    if (!NSEqualRects(_shown, self.part)) [self fit:_room];
    [self redraw];
    [self tell];
    [self point];
}

- (void)leaveCrop:(BOOL)taking {
    if (_tool != VLAD_CROP) return;
    [self settle];
    if (!taking) [_work cropTo:_cropWas];
    self.tool = _before;
}

- (NSRect)cropNow { return _hand == FRAMING || _hand == SLIDING || _hand == STRETCHING ? _crop : _work.crop; }

- (void)recolour:(NSInteger)ink {
    VladMark *m = self.chosen;
    *vlad_look_ink(&_look, m ? m.kind : _tool) = ink;
    if (_writer) {
        [self hold:[_held with:^(VladMark *m) { m.colour = vlad_ink(ink); }]];
        [self dressWriter];
    } else if (m) {
        [_work put:[m with:^(VladMark *m) { m.colour = vlad_ink(ink); }] joined:NO];
        [self follow];
        return;
    }
    [self tell];
}

- (void)thicken:(NSInteger)thick {
    _look.thick = thick;
    if (_writer) {
        [self hold:[_held thickened:thick]];
        [self dressWriter];
    } else if (self.chosen) {
        [_work put:[self.chosen thickened:thick] joined:NO];
        [self follow];
        return;
    }
    [self tell];
}

- (void)erase {
    if (!_choice || _writer) return;
    [self settle];
    [_work drop:_choice];
    [self follow];
}

- (void)undo {
    [self settle];
    if ([_work undo]) [self follow];
}
- (void)redo {
    [self settle];
    if ([_work redo]) [self follow];
}

- (BOOL)nudge:(NSSize)by {
    VladMark *m = self.chosen;
    if (!m || _writer || _hand != RESTING) return NO;
    // A run of them is undone at once.
    BOOL joined = CACurrentMediaTime() - _nudged < 0.8;
    _nudged = CACurrentMediaTime();
    [_work put:[m moved:by] joined:joined];
    [self follow];
    return YES;
}

// ---- the pointer ----

- (NSInteger)gripAt:(NSPoint)v {
    NSPoint at[8];
    NSUInteger n = 8;
    if (_tool == VLAD_CROP) vlad_rect_handles(self.cropNow, at);
    else if (self.chosen) n = [self.chosen handles:at];
    else return -1;
    NSInteger found = -1;
    double near = REACH;
    for (NSUInteger i = 0; i < n; i++) {
        NSPoint p = [self viewedPoint:at[i]];
        double far = hypot(p.x - v.x, p.y - v.y);
        if (far < near) near = far, found = i;
    }
    return found;
}

- (VladMark *)markAt:(NSPoint)v {
    NSPoint p = [self pixel:v];
    double slack = SLACK / _k.width;
    // The chosen one first, and then from the top.
    if ([self.chosen hit:p within:slack]) return self.chosen;
    for (VladMark *m in _work.marks.reverseObjectEnumerator) if ([m hit:p within:slack]) return m;
    return nil;
}

// The pen writes over other marks and does not take them: a click does.
- (BOOL)freehand { return _tool == VLAD_PEN || _tool == VLAD_GLOW; }

static NSCursor *canvas_resizing(NSInteger grip) {
    if (@available(macOS 15.0, *)) {
        static const NSCursorFrameResizePosition at[8] = {NSCursorFrameResizePositionTopLeft, NSCursorFrameResizePositionTop, NSCursorFrameResizePositionTopRight,
            NSCursorFrameResizePositionRight, NSCursorFrameResizePositionBottomRight, NSCursorFrameResizePositionBottom, NSCursorFrameResizePositionBottomLeft, NSCursorFrameResizePositionLeft};
        return [NSCursor frameResizeCursorFromPosition:at[grip] inDirections:NSCursorFrameResizeDirectionsAll];
    }
    return NSCursor.crosshairCursor;
}

- (NSCursor *)cursorAt:(NSPoint)v {
    if (_hand == MOVING || _hand == SLIDING) return NSCursor.closedHandCursor;
    NSInteger grip = _hand == PULLING || _hand == STRETCHING ? (NSInteger)_handle : [self gripAt:v];
    if (_tool == VLAD_CROP) {
        if (grip >= 0) return canvas_resizing(grip);
        return !NSEqualSizes(_work.crop.size, _work.size) && NSPointInRect([self pixel:v], _work.crop) ? NSCursor.openHandCursor : NSCursor.crosshairCursor;
    }
    VladMark *m = self.chosen;
    if (grip >= 0) return m.kind == VLAD_ARROW ? NSCursor.pointingHandCursor : canvas_resizing(m.kind == VLAD_BOX || m.kind == VLAD_COVER ? grip : grip * 2);
    VladMark *under = [self markAt:v];
    if (under && (!self.freehand || under == m)) return NSCursor.openHandCursor;
    return _tool == VLAD_WORDS ? NSCursor.IBeamCursor : NSCursor.crosshairCursor;
}

- (void)point {
    if (!self.window.visible) return;
    NSPoint v = [self convertPoint:[self.window convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
    if (_hand == RESTING && !NSPointInRect(v, self.bounds)) return;
    if (_writer && NSPointInRect([_writer convertPoint:v fromView:self], _writer.bounds)) return;
    [[self cursorAt:v] set];
}
- (void)cursorUpdate:(NSEvent *)e { [self point]; }
- (void)mouseMoved:(NSEvent *)e { [self point]; }
- (void)mouseExited:(NSEvent *)e { if (_hand == RESTING) [NSCursor.arrowCursor set]; }

- (void)mouseDown:(NSEvent *)e {
    vlad_by_keys = NO;
    NSPoint v = [self convertPoint:e.locationInWindow fromView:nil], p = [self pixel:v];
    // A press away from a text ends it, and does nothing else.
    if (_writer) {
        [self settle];
        return;
    }
    _press = v;
    _from = _last = p;
    _moved = NO;
    NSInteger grip = [self gripAt:v];
    if (_tool == VLAD_CROP) {
        BOOL whole = NSEqualSizes(_work.crop.size, _work.size);
        _crop = _work.crop;
        _handle = MAX(grip, 0);
        _hand = grip >= 0 ? STRETCHING : !whole && NSPointInRect(p, _crop) ? SLIDING : FRAMING;
        _grips.needsDisplay = YES;
        [self point];
        return;
    }
    VladMark *under = [self markAt:v];
    if (e.clickCount == 2 && under.kind == VLAD_WORDS && grip < 0) {
        [self write:under];
        return;
    }
    if (grip >= 0) {
        _hand = PULLING;
        _handle = grip;
        _was = self.chosen;
    } else if (under && (!self.freehand || under.ident == _choice)) {
        [self choose:under.ident];
        _hand = MOVING;
        _was = under;
    } else {
        [self letGo];
        _hand = DRAWING;
        _was = nil;
        // It shows from the press, but for those that need somewhere to go.
        if (_tool == VLAD_STEP) [self hold:[self fresh:p]];
    }
    [self point];
}

- (VladMark *)fresh:(NSPoint)p { return [VladMark of:_tool at:p colour:vlad_ink(*vlad_look_ink(&_look, _tool)) thick:_look.thick unit:_work.unit]; }

- (void)mouseDragged:(NSEvent *)e { [self go:[self convertPoint:e.locationInWindow fromView:nil] even:(e.modifierFlags & NSEventModifierFlagShift) != 0]; }

// Shift counts at once, without waiting for the hand to move.
- (void)flagsChanged:(NSEvent *)e {
    if (_hand != RESTING && _moved && !self.freehand) [self go:[self viewedPoint:_last] even:(e.modifierFlags & NSEventModifierFlagShift) != 0];
    [super flagsChanged:e];
}

- (NSPoint)inside:(NSPoint)p { return NSMakePoint(MIN(MAX(p.x, NSMinX(_shown)), NSMaxX(_shown)), MIN(MAX(p.y, NSMinY(_shown)), NSMaxY(_shown))); }

- (void)go:(NSPoint)v even:(BOOL)even {
    if (_hand == RESTING) return;
    if (!_moved && hypot(v.x - _press.x, v.y - _press.y) < SLIP) return;
    NSPoint p = [self pixel:v];
    NSSize by = NSMakeSize(p.x - _from.x, p.y - _from.y);
    BOOL first = !_moved;
    _moved = YES;
    switch (_hand) {
        case DRAWING: [self draw:p even:even first:first]; break;
        case MOVING:
            // Along one way only.
            if (even) by = fabs(by.width) > fabs(by.height) ? NSMakeSize(by.width, 0) : NSMakeSize(0, by.height);
            [self hold:[_was moved:by]];
            break;
        case PULLING: [self hold:[_was pulled:_handle to:_was.kind == VLAD_COVER ? [self inside:p] : p even:even]]; break;
        case FRAMING: {
            NSPoint a = [self inside:_from], b = even ? vlad_square(a, p) : p;
            _crop = NSIntegralRect(NSMakeRect(MIN(a.x, b.x), MIN(a.y, b.y), fabs(a.x - b.x), fabs(a.y - b.y)));
            break;
        }
        case SLIDING: {
            NSRect r = _work.crop;
            r.origin.x = round(MIN(MAX(r.origin.x + by.width, 0), _work.size.width - r.size.width));
            r.origin.y = round(MIN(MAX(r.origin.y + by.height, 0), _work.size.height - r.size.height));
            _crop = r;
            break;
        }
        case STRETCHING: _crop = NSIntegralRect(vlad_rect_pulled(_work.crop, _handle, p, even)); break;
        default: break;
    }
    if (_hand >= FRAMING) {
        _crop = NSIntersectionRect(_crop, (NSRect){NSZeroPoint, _work.size});
        // Never closed on itself.
        _crop.size = NSMakeSize(MAX(_crop.size.width, 1), MAX(_crop.size.height, 1));
        _grips.needsDisplay = YES;
        if (self.changed) self.changed();
    }
    _last = p;
}

- (void)draw:(NSPoint)p even:(BOOL)even first:(BOOL)first {
    VladMark *m = _held ?: [self fresh:_tool == VLAD_COVER ? [self inside:_from] : _from];
    NSPoint from = [m at:0];
    switch (_tool) {
        case VLAD_ARROW: m = [m ending:even ? vlad_straight(from, p) : p]; break;
        case VLAD_BOX: m = [m ending:even ? vlad_square(from, p) : p]; break;
        case VLAD_COVER: m = [m ending:[self inside:even ? vlad_square(from, p) : p]]; break;
        case VLAD_PEN: case VLAD_GLOW:
            if (even) {
                // Straight, from where it began.
                NSPoint two[2] = {from, vlad_straight(from, p)};
                NSData *points = [NSData dataWithBytes:two length:sizeof two];
                m = [m with:^(VladMark *m) { m.points = points; }];
            } else if (first || hypot(p.x - _last.x, p.y - _last.y) * _k.width >= 1) {
                m = [m going:p];
            }
            break;
        case VLAD_STEP: m = [m ending:p]; break;
        default: return;
    }
    [self hold:m];
}

- (void)mouseUp:(NSEvent *)e {
    VladHand hand = _hand;
    if (hand == RESTING) return;
    NSPoint v = [self convertPoint:e.locationInWindow fromView:nil];
    if (hand >= FRAMING) {
        // A click on nothing: the crop stays as it was.
        BOOL slip = !_moved || _crop.size.width * _k.width < 4 || _crop.size.height * _k.height < 4;
        NSRect r = slip ? _work.crop : _crop;
        _hand = RESTING;
        [_work cropTo:r];
        _grips.needsDisplay = YES;
        [self tell];
        [self point];
        return;
    }
    if (hand == DRAWING && _tool == VLAD_WORDS) {
        _hand = RESTING;
        [self writeAt:[self pixel:v]];
        return;
    }
    if (hand == DRAWING && !_held && self.freehand) {
        // Not a stroke: it chooses what is there, or leaves a dot.
        VladMark *under = [self markAt:v];
        if (under) {
            _hand = RESTING;
            [self choose:under.ident];
            [self point];
            return;
        }
        [self hold:[self fresh:_from]];
    }
    VladMark *m = _held;
    _hand = RESTING;
    if (m) {
        [_work put:m joined:NO];
        // Still in the hand, so to say: its handles are there and Backspace takes
        // it away. Strokes come one after another and would be in the way.
        if (hand == DRAWING && !self.freehand) _choice = m.ident;
        [self drop];
        _grips.needsDisplay = YES;
        [self tell];
    }
    _was = nil;
    [self point];
}

- (void)settle {
    if (_writer) [self wrote];
    if (_hand == RESTING) return;
    _hand = RESTING;
    [self drop];
    _was = nil;
    _grips.needsDisplay = YES;
    [self point];
}

// ---- writing ----

- (BOOL)typing { return _writer != nil; }

- (void)writeAt:(NSPoint)p {
    VladMark *m = [self fresh:p];
    // The pointer is in the middle of its first line, and it breaks where the
    // image ends.
    double tall = m.box.size.height;
    m = [m ending:NSMakePoint(p.x, p.y - tall / 2)];
    m.wide = MAX(NSMaxX(_shown) - p.x - 4 * m.unit, m.size * 5);
    [self write:m];
}

- (void)write:(VladMark *)m {
    _was = [_work mark:m.ident];
    _choice = m.ident;
    [self hold:m];
    NSLayoutManager *lines = [NSLayoutManager new];
    NSTextContainer *in = [[NSTextContainer alloc] initWithSize:NSMakeSize(m.wide > 0 ? m.wide : 1e6, 1e6)];
    in.lineFragmentPadding = 0;
    [lines addTextContainer:in];
    _words = [[NSTextStorage alloc] initWithString:m.text];
    [_words addLayoutManager:lines];
    _writer = [[VladWriter alloc] initWithFrame:NSZeroRect textContainer:in];
    _writer.drawsBackground = NO;
    _writer.richText = NO;
    _writer.allowsUndo = YES;
    _writer.textContainerInset = NSZeroSize;
    _writer.automaticQuoteSubstitutionEnabled = _writer.automaticDashSubstitutionEnabled = _writer.automaticTextReplacementEnabled = NO;
    _writer.automaticSpellingCorrectionEnabled = _writer.continuousSpellCheckingEnabled = NO;
    _writer.delegate = self;
    _writer.accessibilityLabel = vlad_say(@"Text of the mark", @"Texto de la marca");
    __weak VladCanvas *me = self;
    _writer.wrote = ^{ [me written]; };
    _desk.hidden = NO;
    [_desk addSubview:_writer];
    [self dressWriter];
    [self.window makeFirstResponder:_writer];
    // Double clicked, what there was is chosen: writing takes its place.
    [_writer selectAll:nil];
    [self tell];
}

- (void)dressWriter {
    NSMutableDictionary *look = [vlad_text_look(_held) mutableCopy];
    look[NSForegroundColorAttributeName] = NSColor.clearColor;
    [_words setAttributes:look range:NSMakeRange(0, _words.length)];
    _writer.typingAttributes = look;
    _writer.insertionPointColor = vlad_rgb(_held.colour, 1);
    _writer.selectedTextAttributes = @{NSBackgroundColorAttributeName: [NSColor colorWithSRGBRed:0.35 green:0.6 blue:1 alpha:0.5]};
    [self frameWriter];
}

- (void)frameWriter {
    if (!_writer) return;
    NSRect r = _held.box;
    // Room for the caret after the last letter.
    r.size.width += _held.size * 0.4;
    _writer.minSize = _writer.maxSize = r.size;
    _writer.frame = r;
}

- (void)written {
    if (!_writer) return;
    NSString *text = _writer.string.copy;
    [self hold:[_held with:^(VladMark *m) { m.text = text; }]];
    [self frameWriter];
}

// The text is written: it stays as a mark, or goes if there is none.
- (void)wrote {
    VladWriter *writer = _writer;
    VladMark *m = _held;
    _writer = nil;
    BOOL focused = self.window.firstResponder == writer;
    // What was typed is one step of the marks from here on.
    [writer.undoManager removeAllActionsWithTarget:writer.textStorage];
    writer.wrote = nil;
    writer.delegate = nil;
    [writer removeFromSuperview];
    _desk.hidden = YES;
    _words = nil;
    if (focused) [self.window makeFirstResponder:self];
    BOOL blank = ![m.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length;
    if (!blank) [_work put:m joined:NO];
    else [_work drop:m.ident];
    if (blank) _choice = 0;
    [self drop];
    _was = nil;
    _grips.needsDisplay = YES;
    [self tell];
}

- (BOOL)textView:(NSTextView *)view doCommandBySelector:(SEL)what {
    BOOL more = (NSApp.currentEvent.modifierFlags & (NSEventModifierFlagShift | NSEventModifierFlagOption)) != 0;
    if (what == @selector(cancelOperation:) || (what == @selector(insertNewline:) && !more)) {
        [self settle];
        return YES;
    }
    if (what == @selector(insertNewline:)) {
        [view insertNewlineIgnoringFieldEditor:nil];
        return YES;
    }
    // Out of the text and on to the controls, as in any field.
    if (what == @selector(insertTab:) || what == @selector(insertBacktab:)) {
        [self settle];
        return YES;
    }
    return NO;
}

// ---- the keyboard and the screen reader ----

- (void)keyDown:(NSEvent *)e {
    if (e.keyCode != 48) {
        [super keyDown:e];
        return;
    }
    // From mark to mark, and then on to the controls.
    vlad_by_keys = YES;
    BOOL back = (e.modifierFlags & NSEventModifierFlagShift) != 0;
    NSArray<VladMark *> *marks = _tool == VLAD_CROP ? @[] : _work.marks;
    NSInteger at = self.chosen ? (NSInteger)[marks indexOfObjectIdenticalTo:self.chosen] : back ? (NSInteger)marks.count : -1, next = at + (back ? -1 : 1);
    if (next >= 0 && next < (NSInteger)marks.count) {
        [self choose:marks[next].ident];
        return;
    }
    [self letGo];
    if (back) [self.window selectPreviousKeyView:self];
    else [self.window selectNextKeyView:self];
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityGroupRole; }
- (NSString *)accessibilityLabel { return [NSString stringWithFormat:vlad_say(@"Image, %.0f by %.0f pixels", @"Imagen de %.0f por %.0f píxeles"), _work.crop.size.width, _work.crop.size.height]; }
- (NSArray *)accessibilityChildren {
    NSMutableArray *out = [NSMutableArray array];
    for (VladMark *m in _work.marks) {
        if (_writer && m.ident == _held.ident) continue;
        VladMarkSaid *one = [VladMarkSaid new];
        one.ident = m.ident;
        one.canvas = self;
        [out addObject:one];
    }
    if (_writer) [out addObject:_writer];
    return out;
}
@end
