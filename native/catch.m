// What happens to a picture of the screen once taken: it flies from where it was
// to the notch, whose black comes out for it, and hangs there for a while to be
// dragged anywhere. Then it goes in. catch_light.h paints it. Once it hangs it
// is read, and what can be done with what it holds goes under it: shot_more.m.
#import "vlad.h"
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

#include "catch_light.h"

// What moves: the black (half its width, down to where, roundness, and from
// where when it is a pill), the picture
// (center, half its size, roundness), how the black goes around it, how they run
// together, how much of it is seen, how drawn in it is, and the light.
enum { BLACK_W, BLACK_H, BLACK_R, BLACK_T, X, Y, W, H, R, AROUND, NECK, SEEN, DRAWN, FLASH, SHADOW, ALL, MOVING };
typedef struct { double x, v, to, pull, drag; } Spring;

// The picture as it hangs, at most, and what it has around.
enum { WIDE = 216, TALL = 132, LEAST = 44, EDGE = 9, ROUND = 12, MARGIN = 64 };
// What goes under it: at least this wide, at most this tall with its air above.
enum { MORE_WIDE = 234, MORE_TALL = 78, MORE_AIR = 6 };
static const double STAYS = 6;
// The pill, as in liquid.blood.
enum { PILL_W = 70, PILL_H = 30, PILL_GAP = 6 };
// Half of the closed island, with its shoulders and the air where it feels the pointer.
enum { COVERS = 104 };

static NSData *catch_png;
static uint64_t catch_stamp, catch_last;
// The picture whose words are still wanted: read late, nothing is spent on them.
static _Atomic uint64_t catch_wanted;

// Made once, ahead of time: it takes a moment that would be seen.
static id<MTLComputePipelineState> catch_painter(id<MTLDevice> card) {
    static id<MTLComputePipelineState> painter;
    if (painter || !card) return painter;
    NSError *why;
    id<MTLFunction> hang = [[card newLibraryWithSource:@(VLAD_LIGHT) options:nil error:&why] newFunctionWithName:@"hang"];
    if (hang) painter = [card newComputePipelineStateWithFunction:hang error:&why];
    if (!painter) fprintf(stderr, "vlad: the picture cannot fly: %s\n", why.localizedDescription.UTF8String);
    return painter;
}

@interface VladCatch : NSView <NSDraggingSource>
/// Taken by hand, so it stays long enough to be read.
@property BOOL held;
@end

@implementation VladCatch {
    Spring _p[MOVING];
    NSSize _screen, _rest;
    // "_strip" is what a pill hides behind, and "_top" where it hangs.
    CGFloat _cx, _notchW, _notchH, _strip, _top, _scale;
    VladRest _at;
    NSPoint _from;
    id<MTLCommandQueue> _queue;
    id<MTLComputePipelineState> _painter;
    id<MTLTexture> _picture;
    CGImageRef _image;
    VladAside *_air, *_shelf;
    CAMetalLayer *_airLayer, *_shelfLayer;
    CADisplayLink *_link;
    NSTimer *_watch;
    NSButton *_close, *_pencil;
    CFTimeInterval _last, _clock, _landed, _left;
    int _both;
    BOOL _calm, _over, _pressed, _dragging, _leaving, _flying, _met, _editing, _carried;
    NSPoint _press;
    double _stays;
    CGFloat _points;
    BOOL _asked, _shown;
    VladMore *_more;
    uint64_t _one;
    // A subject of it is up, and it has left, by hand or to the clipboard.
    BOOL _lifted, _lent, _off;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)dealloc { CGImageRelease(_image); }

// ---- its place ----

// Only a real notch is in the way of the picture.
- (CGFloat)down { return _at == VLAD_NOTCH ? _notchH + 7 : _at == VLAD_PILL ? _top + EDGE : 10; }
- (CGFloat)blackW { return MAX(MAX(_rest.width / 2 + EDGE, _more ? NSWidth(_more.frame) / 2 + EDGE : 0), _at == VLAD_BARE ? 0 : _notchW + 10); }
- (CGFloat)blackH { return self.down + _rest.height + EDGE + (_more ? MORE_AIR + NSHeight(_more.frame) : 0); }
// In points of the screen, from its top left. A held one has room from the start
// for what may go under it, so that its window never changes size.
- (NSRect)shelfPlace {
    CGFloat w = ceil(MAX(self.blackW, _held ? MAX(MORE_WIDE, _rest.width) / 2 + EDGE : 0)) + MARGIN;
    return NSMakeRect(floor(_cx - w), 0, 2 * w, ceil(MAX(self.blackH, _held ? self.down + _rest.height + EDGE + MORE_TALL : 0)) + MARGIN);
}
- (NSRect)global:(NSRect)r on:(NSRect)screen { return NSMakeRect(NSMinX(screen) + r.origin.x, NSMaxY(screen) - NSMaxY(r), r.size.width, r.size.height); }

- (CAMetalLayer *)layerOf:(NSRect)r on:(id<MTLDevice>)card {
    CAMetalLayer *l = [CAMetalLayer layer];
    l.device = card;
    l.pixelFormat = MTLPixelFormatBGRA8Unorm;
    l.framebufferOnly = NO;
    l.opaque = NO;
    l.presentsWithTransaction = YES;
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    l.colorspace = colours;
    CGColorSpaceRelease(colours);
    l.contentsScale = _scale;
    l.drawableSize = CGSizeMake(round(r.size.width * _scale), round(r.size.height * _scale));
    l.frame = (NSRect){NSZeroPoint, r.size};
    return l;
}

// The picture for the card, with smaller ones of it: it ends up tiny.
- (BOOL)load:(CGImageRef)image on:(id<MTLDevice>)card {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    if (!w || !h) return NO;
    double k = MIN(1, (double)VLAD_FLIES / MAX(w, h));
    w = MAX(1, round(w * k)), h = MAX(1, round(h * k));
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef on = CGBitmapContextCreate(NULL, w, h, 8, w * 4, colours, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colours);
    if (!on) return NO;
    CGContextDrawImage(on, CGRectMake(0, 0, w, h), image);
    MTLTextureDescriptor *how = [NSClassFromString(@"MTLTextureDescriptor") texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:YES];
    how.usage = MTLTextureUsageShaderRead;
    how.storageMode = MTLStorageModeShared;
    _picture = [card newTextureWithDescriptor:how];
    [_picture replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:CGBitmapContextGetData(on) bytesPerRow:w * 4];
    // What is seen in the hand, or while the editor reads it whole.
    _image = CGBitmapContextCreateImage(on);
    CGContextRelease(on);
    if (!_picture) return NO;
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    if (_picture.mipmapLevelCount > 1) {
        id<MTLBlitCommandEncoder> less = [work blitCommandEncoder];
        [less generateMipmapsForTexture:_picture];
        [less endEncoding];
    }
    [work commit];
    return YES;
}

- (instancetype)initWithImage:(CGImageRef)image from:(NSRect)from screen:(NSSize)screen notch:(NSSize)notch rest:(VladRest)rest scale:(CGFloat)scale {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _screen = screen;
    _cx = screen.width / 2;
    _at = rest;
    BOOL black = rest == VLAD_NOTCH || rest == VLAD_TAB, pill = rest == VLAD_PILL;
    _notchW = black ? notch.width / 2 : pill ? PILL_W : 80;
    _notchH = black ? notch.height : 0;
    _strip = pill ? notch.height : 0;
    _top = pill ? _strip + PILL_GAP : 0;
    _scale = scale;
    _points = from.size.width;
    id<MTLDevice> card = [CAMetalLayer layer].preferredDevice;
    _painter = catch_painter(card);
    _queue = [card newCommandQueue];
    if (!_painter || !_queue || ![self load:image on:card]) return nil;
    double wide = CGImageGetWidth(image), tall = CGImageGetHeight(image), k = MIN(WIDE / wide, TALL / tall);
    // Never bigger than it was, and never too small to be taken.
    k = MIN(k, MAX(from.size.width / wide, 0.01));
    _rest = NSMakeSize(MAX(LEAST, round(wide * k)), MAX(LEAST, round(tall * k)));
    double at[MOVING] = {_notchW, pill ? _strip - 2 : _notchH, pill ? PILL_H / 2 : black ? 9 : 4, _strip - 2 - PILL_H, NSMidX(from), NSMidY(from), from.size.width / 2, from.size.height / 2, 2, -8, 0, 1, 0, 0.75, 0, 1};
    for (int i = 0; i < MOVING; i++) _p[i] = (Spring){at[i], 0, at[i], 150, 20};
    return self;
}

// ---- moving ----

- (void)move:(int)i to:(double)x pull:(double)pull drag:(double)drag { _p[i].to = x, _p[i].pull = pull, _p[i].drag = drag; }
- (void)put:(int)i at:(double)x { _p[i].x = _p[i].to = x, _p[i].v = 0; }

- (void)lift {
    [self move:FLASH to:0 pull:260 drag:34];
    [self move:SHADOW to:1 pull:120 drag:22];
    [self move:R to:14 pull:200 drag:26];
    [self move:W to:_p[W].x * 0.965 pull:260 drag:20];
    [self move:H to:_p[H].x * 0.965 pull:260 drag:20];
}

- (void)fly {
    _flying = YES;
    // Sideways first and then up, so that it comes in from below.
    [self move:X to:_cx pull:105 drag:19];
    [self move:Y to:self.down + _rest.height / 2 pull:62 drag:14.2];
    [self move:W to:_rest.width / 2 pull:115 drag:19.5];
    [self move:H to:_rest.height / 2 pull:115 drag:19.5];
    [self move:R to:ROUND pull:120 drag:22];
}

// The black comes out to meet it, runs into it and holds it.
- (void)meet {
    BOOL pill = _at == VLAD_PILL;
    CGFloat edge = pill ? _top + PILL_H : _notchH;
    double far = _p[Y].x - _p[H].x - edge;
    if (far > 230) return;
    if (!_met) {
        _met = YES;
        [self move:BLACK_T to:_top pull:150 drag:17];
        [self move:BLACK_H to:edge + (pill ? 14 : 24) pull:150 drag:15];
        [self move:BLACK_W to:MAX(_notchW - 6, 54) pull:150 drag:17];
        [self move:BLACK_R to:22 pull:150 drag:20];
        [self move:NECK to:64 pull:120 drag:20];
        [self move:DRAWN to:0.30 pull:120 drag:18];
    }
    if (far > 74 || _p[AROUND].to > 0) return;
    [self hold];
}

- (void)hold {
    [self move:BLACK_W to:self.blackW pull:190 drag:17];
    [self move:BLACK_H to:self.blackH pull:190 drag:17];
    [self move:BLACK_T to:_top pull:190 drag:24];
    [self move:BLACK_R to:ROUND + EDGE pull:190 drag:24];
    [self move:AROUND to:EDGE - 1 pull:190 drag:22];
    // Run together they swell a little: a pill would lose its gap.
    [self move:NECK to:_at == VLAD_PILL ? 2 : 26 pull:90 drag:18];
    [self move:DRAWN to:0 pull:150 drag:15];
    [self move:SEEN to:1 pull:240 drag:30];
    [self move:X to:_cx pull:170 drag:22];
    [self move:Y to:self.down + _rest.height / 2 pull:190 drag:17];
    [self move:W to:_rest.width / 2 pull:190 drag:21];
    [self move:H to:_rest.height / 2 pull:190 drag:21];
    // Never zero: held calm from the start, it has landed all the same.
    _landed = _clock ?: 1e-3;
}

// Into the notch. Dragged away, there is no picture left to take in.
- (void)leave {
    if (_leaving) return;
    _leaving = YES;
    _left = _clock;
    if (_lifted) vlad_lift_end();
    _close.hidden = _pencil.hidden = _more.hidden = YES;
    catch_wanted = 0;
    _shelf.ignoresMouseEvents = YES;
    if (_calm) {
        [self move:ALL to:0 pull:220 drag:30];
    } else {
        [self retract];
        [self move:Y to:_notchH > 0 ? _notchH * 0.4 : _at == VLAD_PILL ? _strip - 2 - PILL_H / 2 : -30 pull:150 drag:24];
        [self move:W to:_rest.width * 0.17 pull:170 drag:25];
        [self move:H to:_rest.height * 0.12 pull:170 drag:25];
        [self move:DRAWN to:0.45 pull:200 drag:24];
        [self move:SEEN to:0 pull:90 drag:20];
        [self move:AROUND to:0 pull:120 drag:22];
    }
    [self wake];
}

- (void)retract {
    [self move:BLACK_W to:_notchW pull:150 drag:21];
    BOOL pill = _at == VLAD_PILL;
    [self move:BLACK_H to:_notchH > 0 ? _notchH : pill ? _strip - 2 : -4 pull:150 drag:21];
    [self move:BLACK_T to:_strip - 2 - PILL_H pull:150 drag:21];
    [self move:BLACK_R to:pill ? PILL_H / 2 : _notchH > 0 ? 9 : 4 pull:120 drag:22];
    [self move:SHADOW to:0 pull:120 drag:22];
}

- (BOOL)within:(double)gap speed:(double)speed {
    for (int i = 0; i < MOVING; i++) if (fabs(_p[i].to - _p[i].x) > gap || fabs(_p[i].v) > speed) return NO;
    return YES;
}
- (BOOL)still { return [self within:0.08 speed:1.2]; }

- (void)pass:(double)dt {
    dt = MIN(dt, 0.05);
    _clock += dt;
    if (!_flying && !_leaving && !_landed && _clock > 0.17) [self fly];
    if (_flying && !_landed) [self meet];
    // Back where it came from, it is the island that is seen; and if that opens,
    // it must not be under this black.
    if ((_leaving || _carried) && _p[ALL].to > 0 && (vlad_stage_open() || vlad_is_open()
        || (fabs(_p[BLACK_H].to - _p[BLACK_H].x) < 1 && fabs(_p[BLACK_W].to - _p[BLACK_W].x) < 1 && _p[SEEN].x < 0.02))) [self move:ALL to:0 pull:900 drag:60];
    for (int i = 0; i < MOVING; i++) {
        Spring *s = &_p[i];
        for (double left = dt; left > 1e-6; left -= 1.0 / 240) {
            double d = MIN(left, 1.0 / 240);
            s->v += (s->pull * (s->to - s->x) - s->drag * s->v) * d;
            s->x += s->v * d;
        }
    }
}

- (void)look:(float *)a at:(NSPoint)corner {
    VladSkin skin = vlad_skin_now();
    float all[24] = {corner.x, corner.y, _scale, MAX(0, MIN(1, _p[ALL].x)),
        _cx, MAX(0, _p[BLACK_W].x), _p[BLACK_H].x, MAX(1, _p[BLACK_R].x),
        _p[X].x, _p[Y].x, MAX(2, _p[W].x), MAX(2, _p[H].x),
        MAX(0, _p[R].x), _p[AROUND].x, MAX(0, _p[NECK].x), MAX(0, MIN(1, _p[SEEN].x)),
        skin.red, skin.green, skin.blue, MAX(0, MIN(0.8, _p[DRAWN].x)),
        MAX(0, MIN(1, _p[FLASH].x)), MAX(0, MIN(1, _p[SHADOW].x)), _at == VLAD_PILL ? _top : _notchH, _at == VLAD_PILL ? _p[BLACK_T].x : -1000};
    memcpy(a, all, sizeof all);
}

- (void)paint:(id<MTLTexture>)to at:(NSPoint)corner on:(id<MTLCommandBuffer>)work {
    float a[24];
    [self look:a at:corner];
    id<MTLComputeCommandEncoder> brush = [work computeCommandEncoder];
    [brush setComputePipelineState:_painter];
    [brush setTexture:to atIndex:0];
    [brush setTexture:_picture atIndex:1];
    [brush setBytes:a length:sizeof a atIndex:0];
    NSUInteger x = _painter.threadExecutionWidth, y = _painter.maxTotalThreadsPerThreadgroup / x;
    [brush dispatchThreads:MTLSizeMake(to.width, to.height, 1) threadsPerThreadgroup:MTLSizeMake(x, y, 1)];
    [brush endEncoding];
}

// For the pictures: all of the screen, as BGRA.
- (NSData *)picture:(NSSize)size {
    MTLTextureDescriptor *how = [NSClassFromString(@"MTLTextureDescriptor") texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
    how.usage = MTLTextureUsageShaderWrite;
    how.storageMode = MTLStorageModeShared;
    id<MTLTexture> to = [_queue.device newTextureWithDescriptor:how];
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    [self paint:to at:NSZeroPoint on:work];
    [work commit];
    [work waitUntilCompleted];
    NSMutableData *out = [NSMutableData dataWithLength:to.width * to.height * 4];
    [to getBytes:out.mutableBytes bytesPerRow:to.width * 4 fromRegion:MTLRegionMake2D(0, 0, to.width, to.height) mipmapLevel:0];
    return out;
}

- (void)draw:(CAMetalLayer *)layer at:(NSPoint)corner {
    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) return;
    id<MTLCommandBuffer> work = [_queue commandBuffer];
    [self paint:drawable.texture at:corner on:work];
    [work commit];
    [work waitUntilScheduled];
    [drawable present];
}

// ---- on screen ----

static VladCatch *catch_now;

- (NSRect)airPlace {
    NSRect from = NSMakeRect(_p[X].x - _p[W].x, _p[Y].x - _p[H].x, _p[W].x * 2, _p[H].x * 2);
    return NSIntersectionRect(NSIntegralRect(NSInsetRect(NSUnionRect(from, self.shelfPlace), -50, -50)), (NSRect){NSZeroPoint, _screen});
}

- (void)showOn:(NSScreen *)screen calm:(BOOL)calm stays:(double)stays {
    _calm = calm;
    _stays = stays;
    NSRect air = self.airPlace, shelf = self.shelfPlace;
    id<MTLDevice> card = _queue.device;
    _shelf = [[VladAside alloc] initWithFrame:[self global:shelf on:screen.frame]];
    _shelf.level = NSPopUpMenuWindowLevel + 1;
    _shelf.title = vlad_say(@"Screenshot", @"Captura de pantalla");
    _shelf.ignoresMouseEvents = YES;
    self.frame = (NSRect){NSZeroPoint, shelf.size};
    self.wantsLayer = YES;
    _shelfLayer = [self layerOf:shelf on:card];
    [self.layer addSublayer:_shelfLayer];
    _shelf.contentView = self;
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityButtonRole;
    self.accessibilityLabel = vlad_say(@"Screenshot. Drag it out, or press to open Vlad", @"Captura de pantalla. Arrástrala, o pulsa para abrir Vlad");
    [self addButtons:shelf];
    if (calm) {
        // It does not fly: it is there, and fades.
        [self hold];
        for (int i = 0; i < MOVING; i++) [self put:i at:_p[i].to];
        [self put:FLASH at:0];
        [self put:SHADOW at:1];
        [self put:R at:ROUND];
        [self put:ALL at:0];
        [self move:ALL to:1 pull:160 drag:26];
        _flying = YES;
    } else {
        _air = [[VladAside alloc] initWithFrame:[self global:air on:screen.frame]];
        _air.level = NSPopUpMenuWindowLevel + 1;
        _air.ignoresMouseEvents = YES;
        NSView *root = [[NSView alloc] initWithFrame:(NSRect){NSZeroPoint, air.size}];
        root.wantsLayer = YES;
        _airLayer = [self layerOf:air on:card];
        [root.layer addSublayer:_airLayer];
        _air.contentView = root;
        _from = air.origin;
        [self lift];
        [self draw:_airLayer at:_from];
        [_air orderFrontRegardless];
    }
    _link = [screen displayLinkWithTarget:self selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (NSButton *)addButton:(NSString *)symbol name:(NSString *)name at:(CGFloat)x does:(SEL)does {
    NSButton *one = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] target:self action:does];
    one.bordered = NO;
    one.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:9 weight:NSFontWeightBold];
    one.contentTintColor = NSColor.whiteColor;
    one.wantsLayer = YES;
    one.layer.cornerRadius = 10;
    one.layer.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.66].CGColor;
    one.frame = NSMakeRect(round(x), self.down + 5, 20, 20);
    one.accessibilityLabel = one.toolTip = name;
    one.hidden = YES;
    [self addSubview:one];
    return one;
}

- (void)addButtons:(NSRect)shelf {
    CGFloat x = _cx - NSMinX(shelf) + _rest.width / 2 - 25;
    _close = [self addButton:@"xmark" name:vlad_say(@"Close", @"Cerrar") at:x does:@selector(leave)];
    // On the narrowest one they are almost together.
    _pencil = [self addButton:@"pencil" name:vlad_say(@"Edit", @"Editar") at:x - MIN(24, _rest.width - 23) does:@selector(edit)];
}

- (void)wake {
    _link.paused = NO;
    [_watch invalidate];
    _watch = nil;
}

- (void)tick:(CADisplayLink *)link {
    CFTimeInterval now = link.targetTimestamp;
    double dt = _last ? now - _last : 1.0 / 60;
    _last = now;
    @autoreleasepool {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self pass:dt];
        // It changes windows once it hangs quietly: to one that takes the pointer.
        BOOL there = _calm || (_landed && [self within:0.4 speed:10]);
        if (_air) [self draw:_airLayer at:_from];
        if (there || !_air) [self draw:_shelfLayer at:self.shelfPlace.origin];
        // Its buttons come once the black has got to where they are.
        if (_more && !_shown && !_leaving && !_dragging && _p[BLACK_H].x > self.blackH - EDGE) {
            _shown = YES;
            [_more appear:_calm];
        }
        [CATransaction commit];
        if (there && !_shelf.visible) {
            [_shelf orderFrontRegardless];
            _both = 3;
        }
        // The two for a moment, one over the other, or it would blink.
        if (_both > 0 && !--_both) {
            [_air orderOut:nil];
            _air = nil;
            _airLayer = nil;
        }
    }
    if (_leaving && !self.inHand && ([self still] || _clock - _left > 1.6)) {
        [self gone];
        return;
    }
    if (_landed && !_leaving && !_both && [self still]) {
        _link.paused = YES;
        _last = 0;
        if (!_watch) [self watch];
    } else if (_landed && !_both) [self aim];
    [self read];
}

// ---- what it holds ----

// Once it hangs and has its file, away from here: the flight is never touched.
- (void)read {
    if (_asked || !_held || !_landed || _leaving || !catch_png || catch_now != self) return;
    _asked = YES;
    NSData *png = catch_png;
    CGFloat points = _points;
    uint64_t one = _one = catch_last;
    catch_wanted = one;
    __weak VladCatch *me = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            if (catch_wanted != one) return;
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithData:png];
            NSArray<VladSpot *> *codes, *words = vlad_circle_seen(rep.CGImage, points > 0 ? rep.pixelsWide / points : 2, &codes);
            dispatch_async(dispatch_get_main_queue(), ^{ if (catch_wanted == one) [me found:words codes:codes]; });
        }
    });
}

// The black grows to hold the buttons: the picture does not move.
- (void)found:(NSArray<VladSpot *> *)words codes:(NSArray<VladSpot *> *)codes {
    if (_more || _leaving) return;
    VladMore *more = [VladMore moreFor:words codes:codes width:MAX(MORE_WIDE, _rest.width) target:self];
    if (!more) return;
    _more = more;
    NSRect shelf = self.shelfPlace;
    more.frame = (NSRect){{round(_cx - NSMinX(shelf) - NSWidth(more.frame) / 2), self.down + _rest.height + MORE_AIR}, more.frame.size};
    more.hidden = YES;
    [self addSubview:more];
    // Long enough to be used, as at first.
    _stays = MAX(_stays, STAYS);
    if (!_dragging) {
        [self move:BLACK_W to:self.blackW pull:190 drag:19];
        [self move:BLACK_H to:self.blackH pull:190 drag:19];
        if (_calm) [self put:BLACK_W at:self.blackW], [self put:BLACK_H at:self.blackH];
    }
    [self wake];
    if (self.window.visible) {
        NSString *told = [[more.buttons valueForKey:@"accessibilityLabel"] componentsJoinedByString:@", "];
        NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
            @{NSAccessibilityAnnouncementKey: told, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium)});
    }
}

// The text goes to the clipboard in place of the picture, which stays in the history.
- (void)copyText {
    if (!catch_png || _leaving || !_more) return;
    vlad_keep_text(_more.text, vlad_changes());
    [_more copied];
    _stays = MAX(_stays, 2.5);
    if (self.window.visible) NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: vlad_say(@"Text copied. The picture is still in the history", @"Texto copiado. La imagen sigue en el historial"), NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}
- (void)search { [self send:NO]; }
- (void)translate { [self send:YES]; }
- (void)send:(BOOL)translate {
    if (!catch_png || _leaving || !_more) return;
    vlad_circle_send(_more.text, translate);
    [self leave];
}
- (void)openLink {
    if (!catch_png || _leaving || !_more.link) return;
    vlad_circle_open(_more.link);
    [self leave];
}

// At rest nothing is painted: it is only looked at from time to time.
- (void)watch {
    __weak VladCatch *me = self;
    __block CFTimeInterval last = CACurrentMediaTime();
    _watch = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
        CFTimeInterval now = CACurrentMediaTime();
        [me stay:now - last];
        last = now;
    }];
    [NSRunLoop.mainRunLoop addTimer:_watch forMode:NSRunLoopCommonModes];
}

- (NSRect)body {
    NSRect shelf = self.shelfPlace;
    return NSMakeRect(_cx - NSMinX(shelf) - self.blackW, _top, self.blackW * 2, self.blackH - _top);
}

// Where the closed island is behind it, up to the top of the screen, from which a
// pill is called. A small one does not hide all of the island.
- (BOOL)covers:(NSPoint)p {
    CGFloat half = MAX(self.blackW, COVERS);
    NSRect all = _shelf.frame;
    return _shelf && fabs(p.x - NSMidX(all)) <= half && p.y <= NSMaxY(all) && p.y >= NSMaxY(all) - self.blackH;
}

// Only what is seen of it takes the pointer.
- (void)aim {
    if (_leaving || _dragging || _lifted) return;
    NSPoint p = [self convertPoint:[_shelf convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
    BOOL over = NSPointInRect(p, self.body);
    if (!_pressed && _shelf.ignoresMouseEvents == over) _shelf.ignoresMouseEvents = !over;
    if (over == _over) return;
    _over = over;
    _close.hidden = _pencil.hidden = !over || !catch_png;
    double k = over && !_calm ? 1.025 : 1;
    [self move:W to:_rest.width / 2 * k pull:260 drag:22];
    [self move:H to:_rest.height / 2 * k pull:260 drag:22];
    _link.paused = NO;
}

- (void)stay:(double)dt {
    [self aim];
    if (_dragging || _pressed) return;
    // The panel came out where it hangs from: it gives way.
    if (vlad_is_open()) [self leave];
    if (_lifted) return;
    if (!_over && !_editing && (_stays -= dt) <= 0) [self leave];
}

// It, or something that came out of it.
- (BOOL)inHand { return _dragging || (_lifted && vlad_lift_carrying()); }

- (void)gone {
    _off = YES;
    // Its own windows and timers are all that may be holding it.
    VladCatch *me = self;
    [_link invalidate];
    _link = nil;
    [_watch invalidate];
    _watch = nil;
    if (catch_wanted == _one) catch_wanted = 0;
    if (_lifted) vlad_lift_end();
    [_more removeFromSuperview];
    _more = nil;
    [_air orderOut:nil];
    _air = nil;
    _airLayer = nil;
    // The window holds this view, and this view the window: let go of it, or
    // every picture stays in memory. While dragged, the drag ends first, and
    // until then its window is only out of sight.
    if (self.inHand) {
        _shelf.alphaValue = 0;
        _shelf.ignoresMouseEvents = YES;
    } else {
        [_shelf orderOut:nil];
        _shelf.contentView = nil;
        _shelf = nil;
    }
    if (catch_now == me) {
        catch_now = nil;
        catch_png = nil;
    }
}

// ---- drawing on it ----

- (NSRect)hanging {
    NSRect shelf = self.shelfPlace;
    return NSMakeRect(_cx - NSMinX(shelf) - _rest.width / 2, self.down, _rest.width, _rest.height);
}

// It hangs there for as long as it is being edited, and then as at first.
- (BOOL)edit {
    if (!catch_png || _leaving) return NO;
    __weak VladCatch *me = self;
    NSRect from = [_shelf convertRectToScreen:[self convertRect:self.hanging toView:nil]];
    BOOL open = vlad_edit_image(catch_stamp, catch_png, _image, from, _editing ? nil : ^{ [me edited]; });
    _editing |= open;
    return open;
}
// Its file is there: it can be taken from now on.
- (void)filed {
    _close.hidden = _pencil.hidden = !_over || _leaving;
    [self read];
}
- (void)edited {
    _editing = NO;
    _stays = STAYS;
}
- (NSArray<NSAccessibilityCustomAction *> *)accessibilityCustomActions {
    if (!catch_png) return @[];
    NSArray *edit = @[[[NSAccessibilityCustomAction alloc] initWithName:vlad_say(@"Edit", @"Editar") target:self selector:@selector(edit)]];
    return [edit arrayByAddingObjectsFromArray:_more.custom ?: @[]];
}

// ---- taking it ----

- (BOOL)accessibilityPerformPress {
    if (!catch_png || _leaving) return NO;
    vlad_tell(VLAD_SHOT, VLAD_SHOT_OPEN, 0);
    [self leave];
    return YES;
}
- (void)mouseDown:(NSEvent *)e {
    _pressed = YES;
    _press = e.locationInWindow;
    [self holdAt:[self convertPoint:_press fromView:nil]];
}

// Held still on a person or a thing of it, that comes out (lift.m). It is looked
// for, and cut, in the picture as it was taken.
- (void)holdAt:(NSPoint)at {
    NSRect shown = NSMakeRect(_p[X].x - _p[W].x - NSMinX(self.shelfPlace), _p[Y].x - _p[H].x, _p[W].x * 2, _p[H].x * 2);
    if (!catch_png || _leaving || _dragging || !_landed || !NSPointInRect(at, shown)) return;
    // Of one too long to be seen whole, what is under the pointer is not known.
    double wide = (double)CGImageGetWidth(_image) / CGImageGetHeight(_image);
    if (fabs(wide * shown.size.height / shown.size.width - 1) > 0.04) return;
    // Nothing is decoded yet, so none of it waits here.
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)catch_png, NULL);
    CGImageRef all = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
    if (from) CFRelease(from);
    __weak VladCatch *me = self;
    if (all) vlad_lift_press_in(all, nil, self, shown, ROUND, at, ^(VladLiftSaid said) { [me lift:said]; });
    CGImageRelease(all);
}
- (void)lift:(VladLiftSaid)said {
    if (said == VLAD_LIFT_UP) {
        _lifted = YES;
        _pressed = NO;
        _close.hidden = _pencil.hidden = YES;
    } else if (said == VLAD_LIFT_SAVING || said == VLAD_LIFT_DRAGGED || said == VLAD_LIFT_TAKEN) {
        _lent = YES;
    } else if (said == VLAD_LIFT_DONE) {
        _lifted = NO;
        // Taken away while in the hand.
        if (_off) return [self gone];
        _stays = STAYS;
        _close.hidden = _pencil.hidden = !_over || _leaving;
        if (_lent) [self leave];
    }
}
- (void)mouseUp:(NSEvent *)e {
    if (!_pressed) return;
    _pressed = NO;
    // A click opens Vlad, as it always does up there; not one between the buttons.
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    if (NSPointInRect(p, self.body) && p.y <= self.down + _rest.height + EDGE) [self accessibilityPerformPress];
}
- (void)mouseDragged:(NSEvent *)e {
    if (!_pressed || _dragging || _leaving || !catch_png) return;
    if (hypot(e.locationInWindow.x - _press.x, e.locationInWindow.y - _press.y) < 5) return;
    if ([self convertPoint:_press fromView:nil].y > self.down + _rest.height + EDGE) return;
    NSPasteboardItem *item = vlad_shot_item(catch_png, catch_stamp);
    if (!item) return;
    _pressed = NO;
    _dragging = YES;
    _close.hidden = _pencil.hidden = _more.hidden = YES;
    // The island gets ready first, which takes a few frames.
    vlad_stage_ask(^(BOOL staged) { [self carry:item event:e staged:staged]; });
}

- (void)carry:(NSPasteboardItem *)item event:(NSEvent *)e staged:(BOOL)staged {
    if (staged) vlad_stage_begin();
    // Let go of meanwhile, or taken away.
    if (!([NSEvent pressedMouseButtons] & 1) || catch_now != self || _leaving) {
        [self carried:NSDragOperationNone];
        return;
    }
    NSRect r = self.hanging;
    CGImageRef image = _image;
    NSImage *seen = [NSImage imageWithSize:_rest flipped:NO drawingHandler:^BOOL(NSRect all) {
        [[NSBezierPath bezierPathWithRoundedRect:all xRadius:ROUND yRadius:ROUND] addClip];
        double wide = (double)CGImageGetWidth(image) / CGImageGetHeight(image), now = all.size.width / all.size.height;
        NSRect full = now > wide ? NSInsetRect(all, 0, (all.size.height - all.size.width / wide) / 2) : NSInsetRect(all, (all.size.width - all.size.height * wide) / 2, 0);
        CGContextDrawImage(NSGraphicsContext.currentContext.CGContext, full, image);
        return YES;
    }];
    NSDraggingItem *one = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
    [one setDraggingFrame:r contents:seen];
    // The island behind it is what takes the drop, and not its own window.
    if (staged) _shelf.ignoresMouseEvents = YES;
    [self beginDraggingSessionWithItems:@[one] event:e source:self];
    if (!staged) vlad_landing_show(@[item], YES, self.window.screen);
    _carried = YES;
    // It is in the hand now: the black goes back without it.
    [self put:SEEN at:0];
    [self put:AROUND at:-8];
    [self retract];
    if (_calm) for (int i = 0; i < MOVING; i++) [self put:i at:_p[i].to];
    [self wake];
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    // Copy and nothing else: the Finder must never move what it is given. Inside
    // Vlad only the island takes it, or landing.m where that cannot.
    return NSDragOperationCopy;
}
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation { [self carried:operation]; }
- (void)carried:(NSDragOperation)operation {
    _dragging = _over = NO;
    vlad_stage_end();
    vlad_landing_end();
    // Taken away while in the hand, by another picture.
    if (catch_now != self) {
        [self gone];
        return;
    }
    if (operation != NSDragOperationNone) {
        [self leave];
        return;
    }
    // Nobody took it: it hangs again, for as long as at first.
    _stays = STAYS;
    // Read while it was in the hand, they come now; if not, they are back.
    _more.hidden = !_shown;
    if (_carried) [self put:ALL at:1];
    _carried = NO;
    [self hold];
    if (_calm) for (int i = 0; i < MOVING; i++) [self put:i at:_p[i].to];
    [self wake];
}
@end

// ---- from outside ----

uint64_t vlad_catch(CGImageRef image, NSRect from, BOOL held) {
    [catch_now gone];
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSMakePoint(NSMidX(from), NSMidY(from)), s.frame)) screen = s;
    if (!image || !screen) return 0;
    NSRect all = screen.frame, r = NSMakeRect(from.origin.x - NSMinX(all), NSMaxY(all) - NSMaxY(from), from.size.width, from.size.height);
    VladRest rest = vlad_rest_on(screen);
    // A pill hides behind the notch, or past the top where there is none.
    NSSize notch = rest == VLAD_PILL && screen.safeAreaInsets.top <= 0 ? NSZeroSize : vlad_notch_of(screen);
    VladCatch *one = [[VladCatch alloc] initWithImage:image from:r screen:all.size notch:notch rest:rest scale:screen.backingScaleFactor];
    if (!one) return 0;
    catch_now = one;
    catch_png = nil;
    catch_wanted = 0;
    one.held = held;
    ++catch_last;
    [one showOn:screen calm:NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion stays:held ? STAYS : 1.5];
    return catch_last;
}

void vlad_catch_file(uint64_t one, NSData *png, uint64_t stamp) {
    if (!one || one != catch_last || !catch_now) return;
    catch_png = png;
    catch_stamp = stamp;
    [catch_now filed];
}

BOOL vlad_catch_over(NSPoint p) { return !vlad_is_open() && [catch_now covers:p]; }

// Out of sight at once, as when another picture is about to be taken.
void vlad_catch_off(void) { [catch_now gone]; }
void vlad_catch_ready(void) { catch_painter([CAMetalLayer layer].preferredDevice); }

// ---- for tools/check_sheet.m and the pictures: never put on screen ----

id vlad_catch_unseen(CGImageRef image, NSRect from, NSSize screen, NSSize notch, VladRest rest) {
    VladCatch *one = [[VladCatch alloc] initWithImage:image from:from screen:screen notch:notch rest:rest scale:1];
    [one lift];
    return one;
}
// Takes one built unseen for the one that hangs, so that its file can be given to
// it and it is read as a real one.
uint64_t vlad_catch_hang(id it) {
    [catch_now gone];
    catch_now = it;
    catch_png = nil;
    catch_wanted = 0;
    catch_now.held = YES;
    return ++catch_last;
}
// Moves it so many seconds; "leave" sends it in first. What is seen, all of the
// screen, as BGRA; nothing if there is no card to paint it with.
NSData *vlad_catch_pass(id it, double seconds, BOOL leave, NSSize screen) {
    VladCatch *one = it;
    if (leave) [one leave];
    for (double t = 0; t < seconds; t += 1.0 / 60) [one pass:1.0 / 60];
    return [one picture:screen];
}
