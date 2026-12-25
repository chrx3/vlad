// The marks over an image and what can be done to them: where they are, what is
// touched, how they are moved and resized, and undoing it all. Nothing here
// paints or knows of a window.
#import "mark.h"

// ---- colours and thickness ----

static const uint32_t MARK_INKS[VLAD_INKS] = {VLAD_RED, 0xFFC400, 0x12924C, 0x1463FF, 0x141416, 0xFFFFFF};

uint32_t vlad_ink(NSInteger at) { return MARK_INKS[at >= 0 && at < VLAD_INKS ? at : 0]; }

NSString *vlad_ink_name(NSInteger at) {
    switch (at) {
        case 1: return vlad_say(@"Yellow", @"Amarillo");
        case 2: return vlad_say(@"Green", @"Verde");
        case 3: return vlad_say(@"Blue", @"Azul");
        case 4: return vlad_say(@"Black", @"Negro");
        case 5: return vlad_say(@"White", @"Blanco");
    }
    return vlad_say(@"Red", @"Rojo");
}

NSInteger *vlad_look_ink(VladLook *look, VladTool tool) { return tool == VLAD_GLOW ? &look->glow : tool == VLAD_COVER ? &look->cover : &look->line; }

uint64_t vlad_look_code(VladLook k) { return (uint64_t)(k.line | k.glow << 4 | k.cover << 8 | k.thick << 12); }

VladLook vlad_look_from(uint64_t code) {
    VladLook k = {code & 15, code >> 4 & 15, code >> 8 & 15, code >> 12 & 15};
    return code >> 16 || k.line >= VLAD_INKS || k.glow >= VLAD_INKS || k.cover >= VLAD_INKS || k.thick >= VLAD_THICKS ? VLAD_LOOK_ORIGINAL : k;
}

// In points: the line of an arrow, a rectangle, the pen and the highlighter, how
// tall letters are and the radius of a step.
static const double MARK_THICK[VLAD_CROP][VLAD_THICKS] = {{3.5, 5.5, 9}, {2.5, 4, 6.5}, {2.5, 4.5, 8}, {12, 20, 32}, {17, 26, 40}, {12, 16, 23}, {0, 0, 0}};

// ---- geometry ----

NSPoint vlad_straight(NSPoint from, NSPoint to) {
    double dx = to.x - from.x, dy = to.y - from.y, turn = round(atan2(dy, dx) / M_PI_4) * M_PI_4;
    double far = dx * cos(turn) + dy * sin(turn);
    return NSMakePoint(from.x + far * cos(turn), from.y + far * sin(turn));
}

NSPoint vlad_square(NSPoint from, NSPoint to) {
    double side = MAX(fabs(to.x - from.x), fabs(to.y - from.y));
    return NSMakePoint(from.x + (to.x < from.x ? -side : side), from.y + (to.y < from.y ? -side : side));
}

static NSRect mark_between(NSPoint a, NSPoint b) { return NSMakeRect(MIN(a.x, b.x), MIN(a.y, b.y), fabs(a.x - b.x), fabs(a.y - b.y)); }

void vlad_rect_handles(NSRect r, NSPoint *out) {
    double x[] = {NSMinX(r), NSMidX(r), NSMaxX(r)}, y[] = {NSMinY(r), NSMidY(r), NSMaxY(r)};
    static const int at[8][2] = {{0, 0}, {1, 0}, {2, 0}, {2, 1}, {2, 2}, {1, 2}, {0, 2}, {0, 1}};
    for (int i = 0; i < 8; i++) out[i] = NSMakePoint(x[at[i][0]], y[at[i][1]]);
}

NSRect vlad_rect_pulled(NSRect r, NSUInteger handle, NSPoint p, BOOL even) {
    NSPoint all[8];
    vlad_rect_handles(r, all);
    NSPoint fixed = all[(handle + 4) % 8];
    if (handle % 2 == 0) return mark_between(fixed, even ? vlad_square(fixed, p) : p);
    // By a side, only that side.
    if (handle == 1 || handle == 5) return mark_between(NSMakePoint(NSMinX(r), fixed.y), NSMakePoint(NSMaxX(r), p.y));
    return mark_between(NSMakePoint(fixed.x, NSMinY(r)), NSMakePoint(p.x, NSMaxY(r)));
}

static double mark_far(NSPoint p, NSPoint a, NSPoint b) {
    double dx = b.x - a.x, dy = b.y - a.y, long2 = dx * dx + dy * dy;
    double t = long2 > 0 ? MIN(MAX(((p.x - a.x) * dx + (p.y - a.y) * dy) / long2, 0), 1) : 0;
    return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy);
}

@implementation VladMark

+ (instancetype)of:(VladTool)kind at:(NSPoint)p colour:(uint32_t)colour thick:(NSInteger)thick unit:(double)unit {
    static NSUInteger last;
    VladMark *m = [self new];
    m.ident = ++last;
    m.kind = kind;
    m.colour = colour;
    m.unit = unit;
    m.text = @"";
    NSPoint two[2] = {p, p};
    // Those with one point grow from it.
    BOOL one = kind == VLAD_WORDS || kind == VLAD_STEP || kind == VLAD_PEN || kind == VLAD_GLOW;
    m.points = [NSData dataWithBytes:two length:sizeof(NSPoint) * (one ? 1 : 2)];
    m.thick = thick;
    m.size = MARK_THICK[kind][thick] * unit;
    return m;
}

- (id)copyWithZone:(NSZone *)zone {
    VladMark *m = [[VladMark allocWithZone:zone] init];
    m.ident = self.ident;
    m.kind = self.kind;
    m.colour = self.colour;
    m.thick = self.thick;
    m.unit = self.unit;
    m.points = self.points;
    m.size = self.size;
    m.text = self.text;
    m.wide = self.wide;
    return m;
}

- (BOOL)isEqual:(VladMark *)m {
    return [m isKindOfClass:VladMark.class] && m.ident == self.ident && m.kind == self.kind && m.colour == self.colour && m.thick == self.thick && m.unit == self.unit
        && m.size == self.size && m.wide == self.wide && [m.points isEqual:self.points] && [m.text isEqual:self.text];
}
- (NSUInteger)hash { return self.ident; }

- (VladMark *)with:(void (^)(VladMark *m))change {
    VladMark *m = [self copy];
    change(m);
    return m;
}

- (NSUInteger)count { return self.points.length / sizeof(NSPoint); }
- (NSPoint)at:(NSUInteger)i { return ((const NSPoint *)self.points.bytes)[i]; }

// The same with other points, one for each of its own.
- (VladMark *)mapped:(NSPoint (^)(NSPoint p))to {
    NSMutableData *all = [self.points mutableCopy];
    NSPoint *p = all.mutableBytes;
    for (NSUInteger i = 0; i < self.count; i++) p[i] = to(p[i]);
    return [self with:^(VladMark *m) { m.points = all; }];
}

- (VladMark *)ending:(NSPoint)p {
    NSMutableData *all = [self.points mutableCopy];
    ((NSPoint *)all.mutableBytes)[self.count - 1] = p;
    return [self with:^(VladMark *m) { m.points = all; }];
}

- (VladMark *)going:(NSPoint)p {
    NSMutableData *all = [self.points mutableCopy];
    [all appendBytes:&p length:sizeof p];
    return [self with:^(VladMark *m) { m.points = all; }];
}

- (VladMark *)moved:(NSSize)by { return [self mapped:^(NSPoint p) { return NSMakePoint(p.x + by.width, p.y + by.height); }]; }

- (VladMark *)thickened:(NSInteger)thick {
    return [self with:^(VladMark *m) {
        m.thick = thick;
        m.size = MARK_THICK[m.kind][thick] * m.unit;
    }];
}

- (double)line { return self.kind < VLAD_WORDS ? self.size : 0; }

- (NSRect)box {
    if (self.kind == VLAD_WORDS) return (NSRect){[self at:0], vlad_text_size(self)};
    if (self.kind == VLAD_STEP) return NSInsetRect((NSRect){[self at:0], NSZeroSize}, -self.size, -self.size);
    NSPoint low = [self at:0], high = low;
    for (NSUInteger i = 1; i < self.count; i++) {
        NSPoint p = [self at:i];
        low = NSMakePoint(MIN(low.x, p.x), MIN(low.y, p.y));
        high = NSMakePoint(MAX(high.x, p.x), MAX(high.y, p.y));
    }
    NSRect r = mark_between(low, high);
    // What it hides is always whole pixels: half of one would let it be guessed.
    return self.kind == VLAD_COVER ? NSIntegralRect(r) : r;
}

- (NSRect)ink {
    // The head of an arrow is wider than its line, and all have an edge.
    double out = self.kind == VLAD_COVER ? 1 : self.kind == VLAD_ARROW ? self.line * 2.4 : self.line / 2;
    out += self.kind == VLAD_WORDS ? self.size * 0.3 : 0;
    return NSInsetRect(self.box, -out - 4 * self.unit, -out - 4 * self.unit);
}

- (BOOL)hit:(NSPoint)p within:(double)slack {
    NSRect box = self.box;
    if (!NSPointInRect(p, NSInsetRect(box, -self.line - slack, -self.line - slack))) return NO;
    switch (self.kind) {
        case VLAD_BOX: {
            // By its line: what is inside is there to be marked too.
            double in = self.line / 2 + slack;
            NSRect hole = NSInsetRect(box, in, in);
            return NSIsEmptyRect(hole) || box.size.width < 5 * slack || box.size.height < 5 * slack || !NSPointInRect(p, hole);
        }
        case VLAD_STEP: return hypot(p.x - NSMidX(box), p.y - NSMidY(box)) <= self.size + slack;
        case VLAD_WORDS: case VLAD_COVER: return YES;
        default: break;
    }
    double near = INFINITY;
    for (NSUInteger i = 0; i < self.count; i++) near = MIN(near, mark_far(p, [self at:i ? i - 1 : 0], [self at:i]));
    return near <= self.line / 2 + slack;
}

- (NSUInteger)handles:(NSPoint *)out {
    if (self.kind == VLAD_ARROW) {
        out[0] = [self at:0], out[1] = [self at:1];
        return 2;
    }
    NSPoint all[8];
    vlad_rect_handles(self.box, all);
    if (self.kind == VLAD_BOX || self.kind == VLAD_COVER) {
        memcpy(out, all, sizeof all);
        return 8;
    }
    for (int i = 0; i < 4; i++) out[i] = all[i * 2];
    return 4;
}

- (VladMark *)pulled:(NSUInteger)handle to:(NSPoint)p even:(BOOL)even {
    if (self.kind == VLAD_ARROW) {
        NSPoint two[2] = {[self at:0], [self at:1]};
        two[handle] = even ? vlad_straight(two[1 - handle], p) : p;
        NSData *points = [NSData dataWithBytes:two length:sizeof two];
        return [self with:^(VladMark *m) { m.points = points; }];
    }
    NSRect box = self.box;
    if (self.kind == VLAD_BOX || self.kind == VLAD_COVER) {
        NSRect r = vlad_rect_pulled(box, handle, p, even);
        NSPoint two[2] = {r.origin, NSMakePoint(NSMaxX(r), NSMaxY(r))};
        NSData *points = [NSData dataWithBytes:two length:sizeof two];
        return [self with:^(VladMark *m) { m.points = points; }];
    }
    if (self.kind == VLAD_STEP) {
        NSPoint c = [self at:0];
        return [self with:^(VladMark *m) { m.size = MAX(MAX(fabs(p.x - c.x), fabs(p.y - c.y)), 7 * m.unit); }];
    }
    NSPoint all[8];
    vlad_rect_handles(box, all);
    NSPoint fixed = all[(handle * 2 + 4) % 8], held = all[handle * 2];
    double kx = held.x == fixed.x ? 1 : (p.x - fixed.x) / (held.x - fixed.x), ky = held.y == fixed.y ? 1 : (p.y - fixed.y) / (held.y - fixed.y);
    if (self.kind == VLAD_WORDS) {
        // Letters only grow and shrink, from the corner that stays.
        double k = MAX(MAX(kx, ky), 8 * self.unit / self.size);
        VladMark *m = [self with:^(VladMark *m) { m.size *= k, m.wide *= k; }];
        NSSize now = m.box.size;
        return [m ending:NSMakePoint(held.x > fixed.x ? fixed.x : fixed.x - now.width, held.y > fixed.y ? fixed.y : fixed.y - now.height)];
    }
    if (even) kx = ky = fabs(kx) > fabs(ky) ? kx : ky;
    return [self mapped:^(NSPoint q) { return NSMakePoint(fixed.x + (q.x - fixed.x) * kx, fixed.y + (q.y - fixed.y) * ky); }];
}
@end

NSUInteger vlad_step_number(NSArray<VladMark *> *marks, VladMark *mark) {
    NSUInteger n = 1;
    for (VladMark *m in marks) {
        if (m.ident == mark.ident) break;
        n += m.kind == VLAD_STEP;
    }
    return n;
}

// ---- the work ----

@implementation VladPhoto
- (instancetype)initWithImage:(CGImageRef)image {
    if ((self = [super init])) _image = CGImageRetain(image);
    return self;
}
- (void)setSeen:(CGImageRef)seen {
    CGImageRetain(seen);
    CGImageRelease(_seen);
    _seen = seen;
}
- (void)dealloc {
    CGImageRelease(_image);
    CGImageRelease(_seen);
}
@end

@implementation VladStart
@end

BOOL vlad_whole_same(VladWhole a, VladWhole b) { return a.cut == b.cut && a.back == b.back && a.part == b.part; }

// How it all is at one moment. Undoing goes back to another one.
@interface VladMoment : NSObject
@property(copy) NSArray<VladMark *> *marks;
@property NSRect crop;
@property NSSize size;
@property(strong) VladPhoto *photo;
@property NSInteger part;
@end
@implementation VladMoment
@end

@implementation VladWork {
    NSMutableArray<VladMoment *> *_all;
    NSUInteger _at;
    VladMoment *_kept;
}

- (instancetype)initWithSize:(NSSize)size {
    if (!(self = [super init])) return nil;
    VladMoment *first = [VladMoment new];
    first.marks = @[];
    first.crop = (NSRect){NSZeroPoint, size};
    first.size = size;
    first.part = 100;
    _all = [NSMutableArray arrayWithObject:first];
    return self;
}

- (NSRect)all { return (NSRect){NSZeroPoint, self.size}; }
- (VladMoment *)now { return _all[_at]; }
- (NSSize)size { return self.now.size; }
- (VladPhoto *)photo { return self.now.photo; }
// What is a point thick has to be seen the same in a small image and in one of a
// whole screen, which is shown smaller than it is.
- (double)unit { return MAX(1, MAX(self.size.width / 1200, self.size.height / 760)); }
- (NSArray<VladMark *> *)marks { return self.now.marks; }
- (NSRect)crop { return self.now.crop; }
- (BOOL)canUndo { return _at > 0; }
- (BOOL)canRedo { return _at + 1 < _all.count; }
- (BOOL)bare { return !self.marks.count && !self.photo && self.now.part == 100 && NSEqualRects(self.crop, self.all); }
- (BOOL)unsaved { return !self.bare && self.now != _kept; }
- (void)kept:(VladMoment *)then { _kept = then; }

// What was done to it can still be done another way: it is known what it was made of,
// and what is behind it was not cropped in part.
- (BOOL)remade {
    VladPhoto *p = self.photo;
    return p && !NSIsEmptyRect(p.taken) && (p.back == VLAD_BACK_NONE || NSEqualRects(self.crop, self.all));
}

- (VladWhole)done {
    if (!self.remade) return (VladWhole){NO, VLAD_BACK_NONE, self.now.part};
    return (VladWhole){self.photo.cut, self.photo.back, self.now.part};
}

- (VladStart *)start {
    VladStart *s = [VladStart new];
    s.photo = self.photo;
    s.crop = self.crop;
    if (!self.remade) return s;
    VladPhoto *p = self.photo;
    s.photo = p.from;
    s.off = NSMakeSize(p.taken.origin.x - p.put.x, p.taken.origin.y - p.put.y);
    s.crop = NSEqualRects(self.crop, self.all) ? p.taken : NSOffsetRect(self.crop, s.off.width, s.off.height);
    return s;
}

- (VladMark *)mark:(NSUInteger)ident {
    for (VladMark *m in self.marks) if (m.ident == ident) return m;
    return nil;
}

- (void)go:(NSArray<VladMark *> *)marks crop:(NSRect)crop photo:(VladPhoto *)photo part:(NSInteger)part joined:(BOOL)joined {
    VladMoment *next = [VladMoment new];
    next.part = part;
    next.marks = marks;
    next.crop = crop;
    next.photo = photo;
    next.size = photo ? NSMakeSize(CGImageGetWidth(photo.image), CGImageGetHeight(photo.image)) : _all[0].size;
    // What was undone is no longer ahead.
    [_all removeObjectsInRange:NSMakeRange(_at + 1, _all.count - _at - 1)];
    if (joined && _at > 0) _all[_at] = next;
    else [_all addObject:next];
    _at = _all.count - 1;
}

- (void)put:(VladMark *)mark joined:(BOOL)joined {
    NSMutableArray *marks = [self.marks mutableCopy];
    VladMark *was = [self mark:mark.ident];
    if ([was isEqual:mark]) return;
    if (was) marks[[marks indexOfObjectIdenticalTo:was]] = mark;
    else [marks addObject:mark];
    [self go:marks crop:self.crop photo:self.photo part:self.now.part joined:joined];
}

- (void)drop:(NSUInteger)ident {
    VladMark *was = [self mark:ident];
    if (!was) return;
    NSMutableArray *marks = [self.marks mutableCopy];
    [marks removeObjectIdenticalTo:was];
    [self go:marks crop:self.crop photo:self.photo part:self.now.part joined:NO];
}

- (void)cropTo:(NSRect)r {
    r = NSIntersectionRect(NSIntegralRect(r), self.all);
    if (r.size.width < 1 || r.size.height < 1 || NSEqualRects(r, self.crop)) return;
    [self go:self.marks crop:r photo:self.photo part:self.now.part joined:NO];
}

- (void)turnInto:(VladPhoto *)photo marks:(NSArray<VladMark *> *)marks crop:(NSRect)crop part:(NSInteger)part joined:(BOOL)joined { [self go:marks crop:crop photo:photo part:part joined:joined]; }

- (BOOL)undo {
    if (!self.canUndo) return NO;
    _at--;
    return YES;
}
- (BOOL)redo {
    if (!self.canRedo) return NO;
    _at++;
    return YES;
}
- (void)takeBack {
    if (!self.canUndo) return;
    [_all removeObjectsInRange:NSMakeRange(_at, _all.count - _at)];
    _at--;
}
@end
