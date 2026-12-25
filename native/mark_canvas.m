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
// Points for each pixel of the image, at the nearest; the stops of the keys, in
// parts of the size it had on the screen; and how long a stop takes to reach.
static const double NEAREST = 8, STOPS[] = {0.1, 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16}, GLIDE = 0.18;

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

// An image in the place of the view. It is the screen that makes it larger or
// smaller: painted at each step of a zoom it would not keep up with the fingers.
@interface VladPlate : VladFlipped
@property(nonatomic) CGImageRef image;
@end
@implementation VladPlate
- (void)dealloc { CGImageRelease(_image); }
- (BOOL)wantsUpdateLayer { return YES; }
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (void)setImage:(CGImageRef)image {
    CGImageRetain(image);
    CGImageRelease(_image);
    _image = image;
    self.hidden = !image;
    self.needsDisplay = YES;
}
- (void)updateLayer {
    self.layer.contentsGravity = kCAGravityResize;
    self.layer.contents = (__bridge id)_image;
}
// From very near its pixels are seen as they are, to be cut or covered well.
- (void)place:(NSRect)r fine:(double)fine {
    self.frame = r;
    if (!_image) return;
    double wide = r.size.width * fine / CGImageGetWidth(_image);
    self.layer.magnificationFilter = wide >= 4 || (wide >= 2 && fabs(wide - round(wide)) < 0.01) ? kCAFilterNearest : kCAFilterLinear;
}
@end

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
- (void)reveal:(NSRect)r;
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
    [self.canvas reveal:self.mark.box];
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
    // All of the image, as large as when it is seen whole, and over it the part in
    // view with more detail, once it is seen from near.
    VladPlate *_photo, *_detail;
    VladPaper *_under, *_live, *_over, *_grips;
    // What there is to see of the image, the part of it that is seen, and points
    // of the screen per pixel of it.
    NSRect _made, _detailed, _whole, _shown, _room;
    NSSize _asked, _k;
    NSRect _askedOf, _askedDetail;
    // Those points when it is seen from near; 0 while all of it is seen. And where
    // the part in view begins before it goes to whole pixels of the screen, so
    // that what is under the fingers does not drift away from them step by step.
    double _near;
    NSPoint _aim;
    // The image that is seen, and what is kept of the one it all began with.
    VladPhoto *_of, *_first;
    // One more each time it moves: what it lacks is asked for once it stops.
    NSUInteger _moves;
    // On its way to a stop: from, to, since when, and the pixel that stays put
    // and where.
    CADisplayLink *_link;
    double _glideFrom, _glideTo;
    CFTimeInterval _glideSince;
    NSPoint _anchor, _pinned;
    // The space bar is down, and the image is in the hand.
    BOOL _spaced, _carrying;
    NSTimer *_pull;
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
- (BOOL)resignFirstResponder {
    [self unhand];
    return _grips.needsDisplay = YES;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (instancetype)initWithWork:(VladWork *)work {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _work = work;
    _all = work.marks;
    _of = work.photo;
    _first = [[VladPhoto alloc] initWithImage:NULL];
    _heldAt = NSNotFound;
    _look = VLAD_LOOK_ORIGINAL;
    _shown = _whole = work.crop;
    _scale = 1;
    self.wantsLayer = YES;
    _sheet = [[VladFlipped alloc] initWithFrame:NSZeroRect];
    _sheet.wantsLayer = YES;
    _sheet.clipsToBounds = YES;
    [self addSubview:_sheet];
    __weak VladCanvas *me = self;
    _photo = [self plate];
    _detail = [self plate];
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

- (VladPlate *)plate {
    VladPlate *p = [[VladPlate alloc] initWithFrame:NSZeroRect];
    p.wantsLayer = YES;
    p.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
    [_sheet addSubview:p];
    return p;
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
    [self halt];
    _room = room;
    _near = 0;
    _detail.image = NULL;
    [self lay];
    if (self.zoomed) self.zoomed();
}

static double canvas_far(NSSize all, NSSize room) { return MIN(1, MIN(room.width / all.width, room.height / all.height)); }
NSSize vlad_home_size(NSSize image, NSSize room) {
    double k = canvas_far(image, room);
    return NSMakeSize(MAX(1, round(image.width * k)), MAX(1, round(image.height * k)));
}

// Points per pixel when all of it is seen.
- (double)far { return canvas_far(self.part.size, _room.size); }
- (NSSize)room { return _room.size; }

- (CGFloat)fine { return self.window.backingScaleFactor ?: 1; }

// Along one way: all of it if there is room, or as much as fits from where it was
// asked to begin, on whole pixels of the screen.
static double canvas_along(double from, double all, double room, double k, double fine, double *aim, double *begin, double *seen, double *scale) {
    double size = MAX(1, round(all * k));
    if (size <= room) {
        *aim = *begin = from, *seen = all, *scale = size / all;
        return size;
    }
    *seen = room / k, *scale = k;
    *aim = MIN(MAX(*aim, from), from + all - *seen);
    *begin = MIN(MAX(round(*aim * k * fine) / (k * fine), from), from + all - *seen);
    return room;
}

- (void)lay {
    _whole = self.part;
    double k = _near ?: self.far, x, y;
    NSSize seen;
    double w = canvas_along(_whole.origin.x, _whole.size.width, floor(_room.size.width), k, self.fine, &_aim.x, &x, &seen.width, &_k.width);
    double h = canvas_along(_whole.origin.y, _whole.size.height, floor(_room.size.height), k, self.fine, &_aim.y, &y, &seen.height, &_k.height);
    _shown = NSMakeRect(x, y, seen.width, seen.height);
    self.frame = NSInsetRect(NSMakeRect(round(NSMidX(_room) - w / 2), round(NSMidY(_room) - h / 2), w, h), -HOLD, -HOLD);
    _sheet.frame = NSMakeRect(HOLD, HOLD, w, h);
    _under.frame = _live.frame = _over.frame = _desk.frame = _sheet.bounds;
    _desk.bounds = _shown;
    _grips.frame = self.bounds;
    [self frameWriter];
    [self redraw];
    [self layPhoto];
    if (_near) [self later];
    else [self askWhole];
}

// ---- its pixels ----

- (void)layPhoto {
    [_photo place:[self viewed:_made] fine:self.fine];
    [_detail place:[self viewed:_detailed] fine:self.fine];
}

- (void)askWhole {
    NSSize size = self.home.size;
    size = NSMakeSize(size.width * self.fine, size.height * self.fine);
    if (NSEqualRects(_askedOf, _whole) && NSEqualSizes(_asked, size)) return;
    _askedOf = _whole;
    _asked = size;
    if (self.wanted) self.wanted(_whole, size);
}

// Once it stops: while it moves, what there is does.
- (void)later {
    NSUInteger move = ++_moves;
    __weak VladCanvas *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 70 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [me stopped:move]; });
}

- (void)stopped:(NSUInteger)move {
    if (move == _moves && _near) [self askDetail:NO];
}

// The part in view and some around it, on whole pixels of the image. Never more
// pixels than it has: making them larger is left to painting.
- (void)askDetail:(BOOL)anyway {
    double dense = MIN(1, _near * self.fine);
    BOOL enough = _photo.image && NSEqualRects(_made, _whole) && CGImageGetWidth(_photo.image) >= floor(_made.size.width * dense);
    // Not one with more than it takes either: made smaller by the screen, its
    // letters would be uneven.
    BOOL there = _detail.image && NSContainsRect(_detailed, _shown) && fabs(CGImageGetWidth(_detail.image) - _detailed.size.width * dense) <= 1;
    if (!anyway && (enough || there)) return;
    NSRect r = NSIntersectionRect(NSIntegralRect(NSInsetRect(_shown, -_shown.size.width / 4, -_shown.size.height / 4)), _whole);
    _askedDetail = r;
    if (self.wanted) self.wanted(r, NSMakeSize(ceil(r.size.width * dense), ceil(r.size.height * dense)));
}

// The image is another. How it was seen the last time is there at once, so that it
// does not blink, and its pixels are asked for if it takes others by now.
- (void)turn {
    _of = _work.photo;
    // Giving up a crop goes back to the one of this image, not of the other.
    if (_tool == VLAD_CROP) _cropWas = _work.crop;
    VladPhoto *it = _of ?: _first;
    _detail.image = NULL;
    _askedDetail = _askedOf = NSZeroRect;
    if (!it.seen) return;
    _photo.image = it.seen;
    _made = _askedOf = it.seenOf;
    _asked = NSMakeSize(CGImageGetWidth(it.seen), CGImageGetHeight(it.seen));
}

// On a screen with other pixels they are made again.
- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    if (!NSIsEmptyRect(_room)) [self lay];
}

- (NSRect)place { return [self.superview convertRect:_sheet.bounds fromView:_sheet]; }

- (NSRect)home {
    NSSize size = vlad_home_size(self.part.size, _room.size);
    return NSMakeRect(round(NSMidX(_room) - size.width / 2), round(NSMidY(_room) - size.height / 2), size.width, size.height);
}

- (NSRect)viewed:(NSRect)r { return NSMakeRect((r.origin.x - _shown.origin.x) * _k.width, (r.origin.y - _shown.origin.y) * _k.height, r.size.width * _k.width, r.size.height * _k.height); }
- (NSPoint)viewedPoint:(NSPoint)p { return NSMakePoint((p.x - _shown.origin.x) * _k.width + HOLD, (p.y - _shown.origin.y) * _k.height + HOLD); }
- (NSPoint)pixel:(NSPoint)v { return NSMakePoint((v.x - HOLD) / _k.width + _shown.origin.x, (v.y - HOLD) / _k.height + _shown.origin.y); }
- (NSRect)onScreen:(VladMark *)mark {
    if (!mark || !self.window) return NSZeroRect;
    return [self.window convertRectToScreen:[_sheet convertRect:NSIntersectionRect([self viewed:mark.box], _sheet.bounds) toView:nil]];
}

- (void)show:(CGImageRef)image of:(NSRect)part {
    BOOL detail = !NSEqualRects(part, _whole);
    // What is no longer looked at comes late.
    if (detail && (!_near || !NSEqualRects(part, _askedDetail))) return;
    if (detail) {
        _detail.image = image;
        _detailed = part;
    } else {
        _photo.image = image;
        _made = part;
        VladPhoto *it = _of ?: _first;
        it.seen = image;
        it.seenOf = part;
        // One with more than it takes is made again when all of it is seen.
        if (_near) _asked = NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image));
    }
    [self layPhoto];
}

// ---- from near ----

- (double)nearness { return (_near ?: self.far) * self.scale; }
- (BOOL)canNear { return (_near ?: self.far) < MAX(NEAREST, self.far) * 0.999; }
- (BOOL)canFar { return _near > 0; }

// So many points per pixel, with a pixel of the image where it is wanted, in the
// view that holds this one.
- (void)near:(double)k pixel:(NSPoint)p at:(NSPoint)q {
    double far = self.far;
    k = MIN(MAX(k, far), MAX(NEAREST, far));
    _near = k <= far * 1.001 ? 0 : k;
    if (!_near) _detail.image = NULL;
    NSSize all = self.part.size;
    double w = MIN(floor(_room.size.width), round(all.width * k)), h = MIN(floor(_room.size.height), round(all.height * k));
    _aim = NSMakePoint(p.x - (q.x - round(NSMidX(_room) - w / 2)) / k, p.y - (q.y - round(NSMidY(_room) - h / 2)) / k);
    [self lay];
    [self point];
    if (self.zoomed) self.zoomed();
}

- (NSPoint)aimed:(NSPoint)v { return NSMakePoint((v.x - HOLD) / _k.width + _aim.x, (v.y - HOLD) / _k.height + _aim.y); }

// What is under the hand stays under it.
- (void)near:(double)k around:(NSPoint)v {
    [self halt];
    NSRect r = _sheet.frame;
    v = NSMakePoint(MIN(MAX(v.x, NSMinX(r)), NSMaxX(r)), MIN(MAX(v.y, NSMinY(r)), NSMaxY(r)));
    [self near:k pixel:[self aimed:v] at:[self.superview convertPoint:v fromView:self]];
}

- (void)pan:(NSSize)by {
    if (!_near) return;
    _aim = NSMakePoint(_aim.x - by.width / _near, _aim.y - by.height / _near);
    [self lay];
}

// Where the keys and the buttons look: at the mark that is chosen, or the middle.
- (NSPoint)focus {
    NSRect box = self.chosen ? NSIntersectionRect([self viewed:self.chosen.box], _sheet.bounds) : NSZeroRect;
    if (NSIsEmptyRect(box)) box = _sheet.bounds;
    return NSMakePoint(NSMidX(box) + HOLD, NSMidY(box) + HOLD);
}

- (void)glide:(double)k around:(NSPoint)v {
    [self halt];
    double from = _near ?: self.far;
    k = MIN(MAX(k, self.far), MAX(NEAREST, self.far));
    if (fabs(k - from) < 1e-6) return;
    if (vlad_calm() || !self.window.visible) {
        [self near:k around:v];
        return;
    }
    _pinned = [self aimed:v];
    _anchor = [self.superview convertPoint:v fromView:self];
    _glideFrom = from, _glideTo = k;
    _glideSince = 0;
    _link = [self displayLinkWithTarget:self selector:@selector(glided:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)glided:(CADisplayLink *)link {
    if (!_glideSince) _glideSince = link.timestamp;
    double t = MIN(1, (link.targetTimestamp - _glideSince) / GLIDE), out = 1 - pow(1 - t, 3);
    if (t >= 1) {
        [self halt];
        return;
    }
    // By times and not by points: it seems as fast from far as from near.
    [self near:_glideFrom * pow(_glideTo / _glideFrom, out) pixel:_pinned at:_anchor];
}

// Where it was going, at once.
- (void)halt {
    if (!_link) return;
    [_link invalidate];
    _link = nil;
    [self near:_glideTo pixel:_pinned at:_anchor];
}

- (void)step:(int)way {
    double now = (_link ? _glideTo : _near ?: self.far) * self.scale, to = way > 0 ? NEAREST * self.scale : 0;
    int n = sizeof STOPS / sizeof *STOPS;
    if (way > 0) { for (int i = n - 1; i >= 0; i--) if (STOPS[i] > now * 1.01) to = MIN(to, STOPS[i]); }
    else for (int i = 0; i < n; i++) if (STOPS[i] < now * 0.99) to = MAX(to, STOPS[i]);
    [self glide:to / self.scale around:self.focus];
}

- (void)seeWhole { [self glide:0 around:self.focus]; }

// As large as it was on the screen, or twice that if it already is.
- (void)seeReal:(NSPoint)v {
    double real = 1 / self.scale;
    [self glide:real > self.far * 1.05 ? real : self.far * 2 around:v];
}
- (void)seeReal { [self seeReal:self.focus]; }

// Brings a place of the image into view, moving as little as it takes.
- (void)reveal:(NSRect)r {
    if (!_near || NSEqualRects(r, NSZeroRect)) return;
    double air = 16 / _near;
    r = NSIntersectionRect(NSInsetRect(r, -air, -air), _whole);
    if (NSIsEmptyRect(r)) return;
    NSPoint was = _aim;
    if (NSMaxX(r) > NSMaxX(_shown)) _aim.x = NSMaxX(r) - _shown.size.width;
    if (NSMinX(r) < _aim.x) _aim.x = NSMinX(r);
    if (NSMaxY(r) > NSMaxY(_shown)) _aim.y = NSMaxY(r) - _shown.size.height;
    if (NSMinY(r) < _aim.y) _aim.y = NSMinY(r);
    if (!NSEqualPoints(was, _aim)) [self lay];
}

- (NSPoint)spotOf:(NSEvent *)e { return [self convertPoint:e.locationInWindow fromView:nil]; }

- (void)magnifyWithEvent:(NSEvent *)e {
    if (_hand != RESTING || _carrying) return;
    [self near:(_near ?: self.far) * MAX(0.2, 1 + e.magnification) around:[self spotOf:e]];
}

// Two taps of two fingers: near, there, and back.
- (void)smartMagnifyWithEvent:(NSEvent *)e {
    if (_hand != RESTING || _carrying) return;
    if (_near) [self glide:0 around:[self spotOf:e]];
    else [self seeReal:[self spotOf:e]];
}

- (void)scrollWheel:(NSEvent *)e {
    // A wheel counts lines, and a finger, points.
    double unit = e.hasPreciseScrollingDeltas ? 1 : 12;
    if (e.modifierFlags & NSEventModifierFlagCommand) {
        // The push that is left from a scroll is not a zoom.
        if (_hand != RESTING || _carrying || e.momentumPhase != NSEventPhaseNone) return;
        [self near:(_near ?: self.far) * exp(e.scrollingDeltaY * unit * 0.008) around:[self spotOf:e]];
        return;
    }
    if (!_near) return;
    [self halt];
    [self pan:NSMakeSize(e.scrollingDeltaX * unit, e.scrollingDeltaY * unit)];
    // What is in the hand goes on being drawn where the hand is.
    if (_hand != RESTING && _moved) [self go:[self spotOf:e] even:(e.modifierFlags & NSEventModifierFlagShift) != 0];
    [self point];
}

// Pulled past the edge of what is seen, the rest comes, sooner the farther it is.
- (BOOL)pull:(NSPoint)v even:(BOOL)even {
    if (_hand == RESTING || !_moved || !_near) return NO;
    NSRect r = _sheet.frame;
    NSSize past = NSMakeSize(MIN(v.x - NSMinX(r), 0) + MAX(v.x - NSMaxX(r), 0), MIN(v.y - NSMinY(r), 0) + MAX(v.y - NSMaxY(r), 0));
    NSPoint was = _aim;
    if (!past.width && !past.height) return NO;
    [self pan:NSMakeSize(-MIN(MAX(past.width * 0.3, -24), 24), -MIN(MAX(past.height * 0.3, -24), 24))];
    if (NSEqualPoints(was, _aim)) return NO;
    [self go:v even:even];
    return YES;
}

- (void)startPulling {
    if (_pull || !_near || !self.window.visible) return;
    __weak VladCanvas *me = self;
    _pull = [NSTimer timerWithTimeInterval:1.0 / 60 repeats:YES block:^(NSTimer *t) {
        VladCanvas *it = me;
        NSPoint v = it ? [it convertPoint:[it.window convertPointFromScreen:NSEvent.mouseLocation] fromView:nil] : NSZeroPoint;
        if ([it pull:v even:(NSEvent.modifierFlags & NSEventModifierFlagShift) != 0]) return;
        [t invalidate];
        if (it) it->_pull = nil;
    }];
    [NSRunLoop.mainRunLoop addTimer:_pull forMode:NSRunLoopCommonModes];
}

// ---- painting ----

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
        CGContextSaveGState(to);
        if (_near) CGContextClipToRect(to, NSInsetRect(_sheet.frame, -1, -1));
        canvas_frame(NSOffsetRect([self viewed:m.box], HOLD, HOLD), vlad_contrasty() ? 2 : 1);
        CGContextRestoreGState(to);
    }
    for (NSUInteger i = 0; i < n; i++) if ([self inView:at[i]]) [self paintGrip:[self viewedPoint:at[i]]];
}

// From near, a handle of something that goes on out of sight is out of sight too.
- (BOOL)inView:(NSPoint)p { return !_near || NSPointInRect([self viewedPoint:p], NSInsetRect(_sheet.frame, -1, -1)); }

- (void)paintCrop:(CGContextRef)to {
    NSRect r = NSOffsetRect([self viewed:self.cropNow], HOLD, HOLD);
    CGContextSaveGState(to);
    if (_near) CGContextClipToRect(to, NSInsetRect(_sheet.frame, -1, -1));
    CGContextSaveGState(to);
    CGContextAddRect(to, _sheet.frame);
    CGContextAddRect(to, NSIntersectionRect(r, _sheet.frame));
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
    CGContextRestoreGState(to);
    NSPoint at[8];
    vlad_rect_handles(self.cropNow, at);
    for (int i = 0; i < 8; i++) if ([self inView:at[i]]) [self paintGrip:[self viewedPoint:at[i]]];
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
    BOOL other = _of != _work.photo;
    if (other) [self turn];
    if (!NSEqualRects(_whole, self.part)) [self fit:_room];
    else {
        [self redraw];
        if (other) {
            [self layPhoto];
            [self askWhole];
            if (_near) [self askDetail:YES];
        }
    }
    [self tell];
}

- (void)tell {
    if (self.changed) self.changed();
    NSAccessibilityPostNotification(self, NSAccessibilityLayoutChangedNotification);
}

- (CGImageRef)seen:(CGFloat)scale {
    // As when all of it is seen, however near it is now.
    NSRect part = self.part;
    NSSize size = self.home.size, k = NSMakeSize(size.width / part.size.width, size.height / part.size.height);
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, MAX(1, round(size.width * scale)), MAX(1, round(size.height * scale)), 8, 0, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colours);
    if (!to) return NULL;
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextScaleCTM(to, scale, scale);
    if (_photo.image) CGContextDrawImage(to, CGRectMake((_made.origin.x - part.origin.x) * k.width, size.height - (NSMaxY(_made) - part.origin.y) * k.height, _made.size.width * k.width, _made.size.height * k.height), _photo.image);
    CGContextTranslateCTM(to, 0, size.height);
    CGContextScaleCTM(to, 1, -1);
    CGContextScaleCTM(to, k.width, k.height);
    CGContextTranslateCTM(to, -part.origin.x, -part.origin.y);
    vlad_marks_draw(to, _all, NSMakeRange(0, _all.count), part);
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
    if (!NSEqualRects(_whole, self.part)) [self fit:_room];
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
    [self reveal:self.chosen.box];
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
        if (![self inView:at[i]]) continue;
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
    if (_carrying) return NSCursor.closedHandCursor;
    if (_spaced && _near && _hand == RESTING) return NSCursor.openHandCursor;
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
    [self halt];
    NSPoint v = [self convertPoint:e.locationInWindow fromView:nil], p = [self pixel:v];
    if (_spaced && _near) {
        _carrying = YES;
        _press = v;
        [self point];
        return;
    }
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

- (void)mouseDragged:(NSEvent *)e {
    NSPoint v = [self spotOf:e];
    if (_carrying) {
        [self pan:NSMakeSize(v.x - _press.x, v.y - _press.y)];
        _press = v;
        return;
    }
    [self go:v even:(e.modifierFlags & NSEventModifierFlagShift) != 0];
    if (!NSPointInRect(v, _sheet.frame)) [self startPulling];
}

// Shift counts at once, without waiting for the hand to move.
- (void)flagsChanged:(NSEvent *)e {
    if (_hand != RESTING && _moved && !self.freehand) [self go:[self viewedPoint:_last] even:(e.modifierFlags & NSEventModifierFlagShift) != 0];
    [super flagsChanged:e];
}

- (NSPoint)inside:(NSPoint)p { return NSMakePoint(MIN(MAX(p.x, NSMinX(_whole)), NSMaxX(_whole)), MIN(MAX(p.y, NSMinY(_whole)), NSMaxY(_whole))); }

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
    if (_carrying) {
        _carrying = NO;
        [self point];
        return;
    }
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
    [self halt];
    _carrying = NO;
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
- (BOOL)resting { return _hand == RESTING && !_writer && _tool != VLAD_CROP; }

- (void)writeAt:(NSPoint)p {
    VladMark *m = [self fresh:p];
    // The pointer is in the middle of its first line, and it breaks where the
    // image ends.
    double tall = m.box.size.height;
    m = [m ending:NSMakePoint(p.x, p.y - tall / 2)];
    m.wide = MAX(NSMaxX(_whole) - p.x - 4 * m.unit, m.size * 5);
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
    if (!_near) return;
    // From near, what is written goes on in view.
    NSLayoutManager *lines = _writer.layoutManager;
    NSUInteger at = NSMaxRange(_writer.selectedRange);
    NSRect last = at ? [lines boundingRectForGlyphRange:[lines glyphRangeForCharacterRange:NSMakeRange(at - 1, 1) actualCharacterRange:NULL] inTextContainer:_writer.textContainer] : NSMakeRect(0, 0, 1, _held.size);
    if (last.size.height > 0) [self reveal:[_desk convertRect:last fromView:_writer]];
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

- (void)keyUp:(NSEvent *)e {
    if (e.keyCode == 49) [self unhand];
    else [super keyUp:e];
}

- (void)unhand {
    if (!_spaced) return;
    _spaced = NO;
    [self point];
}

- (void)keyDown:(NSEvent *)e {
    // With the space bar down the image is taken by the hand.
    if (e.keyCode == 49) {
        _spaced = YES;
        if (!e.isARepeat) [self point];
        return;
    }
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
        [self reveal:self.chosen.box];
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
