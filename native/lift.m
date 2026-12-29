// Holding on what a picture shows and it comes away from it: a light goes round
// its edge, the rest dims and it lifts a little. Let go, a card says what can be
// done with it; dragged, it leaves as a see-through PNG. Any view with a picture
// can use it: see "vlad_lift_press". All of it happens on this Mac and away from
// the main thread; the rules are in DESIGN.md §20.
#import "vlad.h"
#import "convert.h"
#import <ImageIO/ImageIO.h>
#import <Vision/Vision.h>
#import <stdatomic.h>

// How long it is held, how far it may move meanwhile and how near a subject the
// press has to be, both in points.
static const double HOLD = 0.35;
static const CGFloat SLOP = 4, NEAR = 10;
// The longest side of a picture while it is only looked at; room around it for the
// glow and the shadow; and between the card and the subject.
enum { SEEN = 1536, MARGIN = 48 };
// Of a picture much larger than what is held, as that of a screen, this many
// times NEAR is looked at around the press: a small photo on it is not seen among
// all the rest. Of one that shows nothing as a whole, this part of it.
static const double AROUND = 60, PART = 0.45;
// A collage or a busy drawing is taken whole, as if it were the subject. Then it
// is looked at closer and closer, each time this much of the last, and what comes
// out the same this many times, or nearly, is what is there.
static const double CLOSER = 0.87, SAME = 0.88;
enum { LOOKS = 12, SURE = 2, CLOSE = 4096 };
// How much what lifts grows.
static const CGFloat GROWN = 1.03;
// The card: its air, a row and what is between two.
enum { PAD = 6, ROW = 34, BETWEEN = 2 };
enum { LIFT_COPY = 1, LIFT_SEARCH, LIFT_SAVE };

static int lift_calm = -1, lift_solid = -1, lift_strong = -1;
// For the checks: nothing is put on screen, dragged or opened.
static BOOL lift_unseen, lift_lasts;
static NSString *lift_opened, *lift_toasted;
static NSPasteboardItem *lift_carried;

void vlad_lift_unseen(int calm, int solid, int strong) {
    lift_unseen = YES;
    lift_calm = calm;
    lift_solid = solid;
    lift_strong = strong;
}
static BOOL lift_still(void) { return lift_calm >= 0 ? lift_calm : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }
static BOOL lift_plain(void) { return lift_solid >= 0 ? lift_solid : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency; }
static BOOL lift_sharp(void) { return lift_strong >= 0 ? lift_strong : NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast; }

static NSColor *lift_white(CGFloat alpha) { return [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:alpha]; }
static NSColor *lift_ink(CGFloat alpha) {
    VladSkin skin = vlad_skin_now();
    return [NSColor colorWithSRGBRed:skin.red green:skin.green blue:skin.blue alpha:alpha];
}

static void lift_after(double seconds, void (^what)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), what);
}

static dispatch_queue_t lift_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("vlad.lift", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    });
    return queue;
}

// ---- looking for it, away from the main thread ----

// What came away: its cutout, its outline and its box, as parts of the picture.
// The outline counts from the bottom left and the box from the top left, as
// "seed" does, a point of it.
@interface VladSubject : NSObject
@property id cut, outline;
@property CGRect box;
@property CGPoint seed;
// The part of the picture it was only told apart in, or nothing.
@property CGRect within;
@end
@implementation VladSubject
@end

// The picture as it is looked at, no longer than so much on a side.
static CGImageRef lift_small(id image, NSString *file, size_t longest) CF_RETURNS_RETAINED {
    if (file) {
        CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:file], NULL);
        CGImageRef small = from ? CGImageSourceCreateThumbnailAtIndex(from, 0, (__bridge CFDictionaryRef)@{
            (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (id)kCGImageSourceThumbnailMaxPixelSize: @(longest)}) : NULL;
        if (from) CFRelease(from);
        if (small) return small;
    }
    return image ? vlad_resize_to((__bridge CGImageRef)image, longest, NO) : NULL;
}

// Which subject is at a point of the mask that says so (0 is none), or the
// nearest one within "reach" of its pixels.
static int lift_label(CVPixelBufferRef mask, CGPoint at, double reach) {
    CVPixelBufferLockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    const uint8_t *px = CVPixelBufferGetBaseAddress(mask);
    long w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), row = CVPixelBufferGetBytesPerRow(mask);
    long x = MIN(MAX((long)(at.x * w), 0), w - 1), y = MIN(MAX((long)(at.y * h), 0), h - 1);
    int found = px[y * row + x];
    double least = reach * reach + 1;
    for (long v = MAX(0, y - (long)reach); !px[y * row + x] && v <= MIN(h - 1, y + (long)reach); v++) {
        for (long u = MAX(0, x - (long)reach); u <= MIN(w - 1, x + (long)reach); u++) {
            double far = (u - x) * (u - x) + (v - y) * (v - y);
            if (px[v * row + u] && far < least) least = far, found = px[v * row + u];
        }
    }
    CVPixelBufferUnlockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    return found;
}

// The box of a subject of the mask, in parts of it; of all of them, with 0. It is
// "framed" if it has the straight sides of a picture, three of them at least: what
// stands out in a photo has not.
static CGRect lift_box(CVPixelBufferRef mask, int label, BOOL *framed) {
    CVPixelBufferLockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    const uint8_t *px = CVPixelBufferGetBaseAddress(mask);
    long w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), row = CVPixelBufferGetBytesPerRow(mask);
    long left = w, right = -1, top = h, foot = -1;
    // Of each column its first and last, and of each row.
    long *ends = malloc(2 * (w + h) * sizeof *ends), *tops = ends, *feet = ends + w, *lefts = ends + 2 * w, *rights = ends + 2 * w + h;
    for (long i = 0; i < 2 * (w + h); i++) ends[i] = -1;
    for (long y = 0; y < h; y++) for (long x = 0; x < w; x++) {
        if (label ? px[y * row + x] != label : !px[y * row + x]) continue;
        left = MIN(left, x), right = MAX(right, x), top = MIN(top, y), foot = y;
        if (tops[x] < 0) tops[x] = y;
        if (lefts[y] < 0) lefts[y] = x;
        feet[x] = y, rights[y] = x;
    }
    CVPixelBufferUnlockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    double wide = right + 1 - left, tall = foot + 1 - top, on[4] = {0};
    for (long x = left; x <= right; x++) if (tops[x] >= 0) on[0] += tops[x] <= top + 0.03 * tall, on[1] += feet[x] >= foot - 0.03 * tall;
    for (long y = top; y <= foot; y++) if (lefts[y] >= 0) on[2] += lefts[y] <= left + 0.03 * wide, on[3] += rights[y] >= right - 0.03 * wide;
    free(ends);
    *framed = right >= 0 && (on[0] > 0.6 * wide) + (on[1] > 0.6 * wide) + (on[2] > 0.6 * tall) + (on[3] > 0.6 * tall) >= 3;
    return right < 0 ? CGRectZero : CGRectMake((double)left / w, (double)top / h, wide / w, tall / h);
}

// The largest subject, and a point of it.
static int lift_largest(CVPixelBufferRef mask, CGPoint *seed) {
    CVPixelBufferLockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    const uint8_t *px = CVPixelBufferGetBaseAddress(mask);
    long w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), row = CVPixelBufferGetBytesPerRow(mask);
    double count[256] = {0}, sx[256] = {0}, sy[256] = {0};
    for (long y = 0; y < h; y++) for (long x = 0; x < w; x++) {
        int l = px[y * row + x];
        count[l]++, sx[l] += x, sy[l] += y;
    }
    int most = 0;
    for (int l = 1; l < 256; l++) if (count[l] > (most ? count[most] : 0)) most = l;
    if (most) {
        // Its middle may fall outside it, as that of a ring: then the nearest of its own.
        double mx = sx[most] / count[most], my = sy[most] / count[most], least = INFINITY;
        for (long y = 0; y < h; y++) for (long x = 0; x < w; x++) {
            double far = (x - mx) * (x - mx) + (y - my) * (y - my);
            if (px[y * row + x] == most && far < least) least = far, *seed = CGPointMake((x + 0.5) / w, (y + 0.5) / h);
        }
    }
    CVPixelBufferUnlockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    return most;
}

// A closed edge without the steps of its pixels: each point goes to the middle of
// those around it, and the line passes between them.
static void lift_smooth(CGMutablePathRef to, VNContour *one) {
    long n = one.pointCount;
    const simd_float2 *p = one.normalizedPoints;
    CGPoint (^at)(long) = ^(long i) {
        CGPoint sum = CGPointZero;
        for (long k = -2; k <= 2; k++) {
            simd_float2 q = p[(i + k + 3 * n) % n];
            sum.x += q.x / 5, sum.y += q.y / 5;
        }
        return sum;
    };
    CGPoint last = at(n - 1), here = at(0);
    CGPathMoveToPoint(to, NULL, (last.x + here.x) / 2, (last.y + here.y) / 2);
    for (long i = 0; i < n; i++) {
        CGPoint next = at((i + 1) % n);
        CGPathAddQuadCurveToPoint(to, NULL, here.x, here.y, (here.x + next.x) / 2, (here.y + next.y) / 2);
        here = next;
    }
    CGPathCloseSubpath(to);
}

// The edge of what a mask takes, in parts of its size from the bottom left.
static CGPathRef lift_outline(CVPixelBufferRef mask) CF_RETURNS_RETAINED {
    size_t w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask);
    CGColorSpaceRef grey = CGColorSpaceCreateDeviceGray();
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, w, grey, (CGBitmapInfo)kCGImageAlphaNone);
    CGColorSpaceRelease(grey);
    if (!to) return NULL;
    uint8_t *out = CGBitmapContextGetData(to);
    CVPixelBufferLockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    const float *in = CVPixelBufferGetBaseAddress(mask);
    size_t row = CVPixelBufferGetBytesPerRow(mask) / sizeof(float);
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) out[y * w + x] = in[y * row + x] >= 0.5f ? 255 : 0;
    CVPixelBufferUnlockBaseAddress(mask, kCVPixelBufferLock_ReadOnly);
    CGImageRef flat = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    VNDetectContoursRequest *look = [[VNDetectContoursRequest alloc] init];
    look.detectsDarkOnLight = NO;
    look.contrastAdjustment = 1;
    look.maximumImageDimension = MIN(1024, MAX(w, h));
    VNImageRequestHandler *by = [[VNImageRequestHandler alloc] initWithCGImage:flat options:@{}];
    BOOL saw = [by performRequests:@[look] error:nil];
    CGImageRelease(flat);
    if (!saw) return NULL;
    CGMutablePathRef all = CGPathCreateMutable();
    for (VNContour *top in look.results.firstObject.topLevelContours) {
        for (VNContour *one in [@[top] arrayByAddingObjectsFromArray:top.childContours]) {
            // Specks are not part of its shape.
            CGRect box = CGPathGetBoundingBox(one.normalizedPath);
            if (one.pointCount > 8 && box.size.width * box.size.height > 0.0004) lift_smooth(all, one);
        }
    }
    return all;
}

// What is at a point of a small picture ("any", the largest of them). Nil if
// there is nothing there; "none", if there is nothing in all of it; "framed", if
// what there is looks like a picture itself.
static VladSubject *lift_find(CGImageRef small, BOOL any, CGPoint at, double reach, BOOL *none, BOOL *framed) {
    VNImageRequestHandler *used = nil;
    VladPolished how;
    VNInstanceMaskObservation *seen = vlad_subjects(small, &used, &how);
    *none = !seen;
    CGPoint seed = at;
    // "reach" is a part of the width of the picture.
    int label = !seen ? 0 : any ? lift_largest(seen.instanceMask, &seed) : lift_label(seen.instanceMask, at, reach * CVPixelBufferGetWidth(seen.instanceMask));
    *framed = NO;
    if (seen) lift_box(seen.instanceMask, label, framed);
    CVPixelBufferRef mask = label ? vlad_subject_mask(seen, used, [NSIndexSet indexSetWithIndex:label], small) : NULL;
    CGRect box = CGRectZero;
    CGImageRef cut = mask ? vlad_cut_mask(small, mask, YES, &box, &how) : NULL;
    VladSubject *one = nil;
    if (cut) {
        CGFloat w = CGImageGetWidth(small), h = CGImageGetHeight(small);
        one = [VladSubject new];
        one.cut = CFBridgingRelease(cut);
        one.outline = CFBridgingRelease(lift_outline(mask));
        one.box = CGRectMake(box.origin.x / w, box.origin.y / h, box.size.width / w, box.size.height / h);
        one.seed = seed;
    }
    if (mask) CVPixelBufferRelease(mask);
    return one;
}

// The part of a picture around a point that is "wide" of its width, in pixels.
static CGRect lift_part(CGImageRef all, CGPoint at, double wide) {
    CGFloat w = CGImageGetWidth(all), h = CGImageGetHeight(all), side = wide * w;
    return CGRectIntersection(CGRectIntegral(CGRectMake(at.x * w - side / 2, at.y * h - side / 2, side, side)), CGRectMake(0, 0, w, h));
}

static CGImageRef lift_piece(CGImageRef all, CGRect in) CF_RETURNS_RETAINED {
    CGImageRef part = CGRectIsEmpty(in) ? NULL : CGImageCreateWithImageInRect(all, in);
    CGImageRef small = part ? vlad_resize_to(part, SEEN, NO) : NULL;
    if (part) CGImageRelease(part);
    return small;
}

// Whether a box in parts of "in" is cut by a side of it that is not one of the
// picture as well.
static BOOL lift_clipped(CGRect box, CGRect in, CGFloat w, CGFloat h) {
    const CGFloat edge = 0.01;
    return (box.origin.x < edge && in.origin.x > 0) || (box.origin.y < edge && in.origin.y > 0)
        || (CGRectGetMaxX(box) > 1 - edge && CGRectGetMaxX(in) < w) || (CGRectGetMaxY(box) > 1 - edge && CGRectGetMaxY(in) < h);
}

// From parts of "in" to parts of the picture.
static CGRect lift_out(CGRect box, CGRect in, CGFloat w, CGFloat h) {
    return CGRectMake((in.origin.x + box.origin.x * in.size.width) / w, (in.origin.y + box.origin.y * in.size.height) / h, box.size.width * in.size.width / w, box.size.height * in.size.height / h);
}

// What is at a point, only in the part of the picture around it. What it says
// counts in all of the picture. "whole" is that the part did not cut what was
// found.
static VladSubject *lift_around(CGImageRef all, CGPoint at, double reach, double wide, BOOL *whole, BOOL *framed) {
    CGFloat w = CGImageGetWidth(all), h = CGImageGetHeight(all);
    CGRect in = lift_part(all, at, wide);
    CGImageRef small = lift_piece(all, in);
    if (!small) return nil;
    BOOL none;
    VladSubject *one = lift_find(small, NO, CGPointMake((at.x * w - in.origin.x) / in.size.width, (at.y * h - in.origin.y) / in.size.height), reach * w / in.size.width, &none, framed);
    CGImageRelease(small);
    if (!one) return nil;
    *whole = !lift_clipped(one.box, in, w, h);
    one.box = lift_out(one.box, in, w, h);
    one.seed = at;
    CGAffineTransform to = CGAffineTransformMake(in.size.width / w, 0, 0, in.size.height / h, in.origin.x / w, (h - CGRectGetMaxY(in)) / h);
    if (one.outline) one.outline = CFBridgingRelease(CGPathCreateCopyByTransformingPath((__bridge CGPathRef)one.outline, &to));
    return one;
}

// The box of what is at a point seen from so near, or nothing.
static CGRect lift_glance(CGImageRef all, CGPoint at, double reach, double wide, BOOL *clipped) {
    CGFloat w = CGImageGetWidth(all), h = CGImageGetHeight(all);
    CGRect in = lift_part(all, at, wide);
    CGImageRef small = lift_piece(all, in);
    if (!small) return CGRectZero;
    VladPolished how;
    VNInstanceMaskObservation *seen = vlad_subjects(small, NULL, &how);
    CGImageRelease(small);
    CGPoint here = CGPointMake((at.x * w - in.origin.x) / in.size.width, (at.y * h - in.origin.y) / in.size.height);
    int label = seen ? lift_label(seen.instanceMask, here, reach * w / in.size.width * CVPixelBufferGetWidth(seen.instanceMask)) : 0;
    if (!label) return CGRectZero;
    BOOL framed;
    CGRect box = lift_box(seen.instanceMask, label, &framed);
    *clipped = lift_clipped(box, in, w, h);
    return framed ? CGRectZero : lift_out(box, in, w, h);
}

static BOOL lift_same(CGRect a, CGRect b) {
    CGRect both = CGRectIntersection(a, b);
    double shared = CGRectIsNull(both) ? 0 : both.size.width * both.size.height;
    return shared > SAME * (a.size.width * a.size.height + b.size.width * b.size.height - shared);
}

// What is at a point of a picture where all seems one thing: seen from nearer and
// nearer, the box that comes out most times. What the part cuts gets smaller with
// it, and is never the same twice. Nil if none is.
static VladSubject *lift_closer(CGImageRef all, CGPoint at, double reach, double wide) {
    CGRect boxes[LOOKS];
    double from[LOOKS];
    BOOL clipped[LOOKS] = {NO};
    for (int i = 0; i < LOOKS; i++, wide *= CLOSER) {
        from[i] = wide;
        @autoreleasepool { boxes[i] = lift_glance(all, at, reach, wide, &clipped[i]); }
    }
    int best = -1, most = 0;
    for (int i = 0; i < LOOKS; i++) {
        int times = 0;
        for (int j = 0; j < LOOKS && !CGRectIsEmpty(boxes[i]); j++) times += !CGRectIsEmpty(boxes[j]) && lift_same(boxes[i], boxes[j]);
        if (times > most || (times == most && best >= 0 && clipped[best] && !clipped[i])) most = times, best = i;
    }
    if (most < SURE) return nil;
    BOOL whole, framed;
    VladSubject *one = lift_around(all, at, reach, from[best], &whole, &framed);
    CGRect in = lift_part(all, at, from[best]);
    CGFloat w = CGImageGetWidth(all), h = CGImageGetHeight(all);
    one.within = CGRectMake(in.origin.x / w, in.origin.y / h, in.size.width / w, in.size.height / h);
    return one;
}

// What is at a point of the picture ("any", the largest of them). Nil if there
// is nothing there.
static VladSubject *lift_look(id image, NSString *file, BOOL any, CGPoint at, double reach) {
    BOOL whole = NO, none = NO, framed = NO, part = NO;
    VladSubject *near = !any && image && !file && AROUND * reach < 0.7 ? lift_around((__bridge CGImageRef)image, at, reach, AROUND * reach, &whole, &part) : nil;
    if (near && whole) return near;
    CGImageRef small = lift_small(image, file, SEEN);
    if (!small) return near;
    VladSubject *one = lift_find(small, any, at, reach, &none, &framed);
    if (!one && !near && none && !any && PART < AROUND * reach) one = lift_around(small, at, reach, PART, &whole, &part);
    CGImageRelease(small);
    if (!any && (framed || part)) {
        CGImageRef large = lift_small(image, file, CLOSE);
        VladSubject *closer = large ? lift_closer(large, at, reach, part ? AROUND * reach : PART) : nil;
        if (large) CGImageRelease(large);
        if (closer) return closer;
    }
    return one ?: near;
}

// The subject at a point of a picture, cut at its size and trimmed to it.
static CGImageRef lift_cut_at(CGImageRef all, CGPoint seed) CF_RETURNS_RETAINED {
    VNImageRequestHandler *used = nil;
    VladPolished how;
    VNInstanceMaskObservation *seen = vlad_subjects(all, &used, &how);
    int label = seen ? lift_label(seen.instanceMask, seed, 0.05 * CVPixelBufferGetWidth(seen.instanceMask)) : 0;
    CVPixelBufferRef mask = label ? vlad_subject_mask(seen, used, [NSIndexSet indexSetWithIndex:label], all) : NULL;
    CGImageRef cut = mask ? vlad_cut_mask(all, mask, YES, NULL, &how) : NULL;
    if (mask) CVPixelBufferRelease(mask);
    return cut;
}

// The same subject with the pixels of the picture, as a see-through PNG. Only the
// part around its box is worked on: of a large photo, a mask and a canvas of all
// of it take hundreds of megabytes, and its edge comes out finer so.
static NSData *lift_full(id image, NSString *file, VladSubject *subject) {
    CGPoint seed = subject.seed;
    CGRect box = subject.box, within = subject.within;
    double dpi = 0;
    CGImageRef all = file ? vlad_picture_open(file, &dpi) : NULL;
    if (!all && image) all = CGImageRetain((__bridge CGImageRef)image);
    if (!all) return nil;
    CGFloat w = CGImageGetWidth(all), h = CGImageGetHeight(all);
    CGRect part = CGRectIntegral(CGRectMake((box.origin.x - 0.08 * box.size.width) * w, (box.origin.y - 0.08 * box.size.height) * h,
        1.16 * box.size.width * w, 1.16 * box.size.height * h));
    // Told apart in a part of it, it is only so there again.
    if (!CGRectIsEmpty(within)) part = CGRectIntegral(CGRectMake(within.origin.x * w, within.origin.y * h, within.size.width * w, within.size.height * h));
    part = CGRectIntersection(part, CGRectMake(0, 0, w, h));
    CGImageRef cut = NULL;
    if (part.size.width * part.size.height < 0.7 * w * h) {
        CGImageRef piece = CGImageCreateWithImageInRect(all, part);
        cut = piece ? lift_cut_at(piece, CGPointMake((seed.x * w - part.origin.x) / part.size.width, (seed.y * h - part.origin.y) / part.size.height)) : NULL;
        if (piece) CGImageRelease(piece);
        // Seen apart it can be taken for something smaller: then all of it is looked at.
        if (cut && (CGImageGetWidth(cut) < 0.9 * box.size.width * w || CGImageGetHeight(cut) < 0.9 * box.size.height * h)) {
            CGImageRelease(cut);
            cut = NULL;
        }
    }
    if (!CGRectIsEmpty(within)) {
        // Taken for something larger, what was seen is what there is.
        if (cut && (CGImageGetWidth(cut) > 1.2 * box.size.width * w || CGImageGetHeight(cut) > 1.2 * box.size.height * h)) {
            CGImageRelease(cut);
            cut = NULL;
        }
        if (!cut) cut = CGImageRetain((__bridge CGImageRef)subject.cut);
    }
    if (!cut) cut = lift_cut_at(all, seed);
    CGImageRelease(all);
    NSData *png = cut ? vlad_picture_png(cut, dpi) : nil;
    if (cut) CGImageRelease(cut);
    return png;
}

// ---- what is seen on the picture ----

// Over the picture and around it. Nothing in it takes the pointer.
@interface VladLiftStage : NSView
- (instancetype)initWithShown:(NSSize)shown radius:(CGFloat)radius subject:(VladSubject *)subject scale:(CGFloat)scale;
/// The whole of it, from the bottom left of the view, once it has risen.
- (NSRect)risen;
- (BOOL)on:(NSPoint)at;
- (void)leave;
@end

static CAShapeLayer *lift_stroke(CGPathRef path, NSColor *colour, CGFloat width, CGSize size, CGFloat scale) {
    CAShapeLayer *line = [CAShapeLayer layer];
    line.frame = (CGRect){CGPointZero, size};
    line.path = path;
    line.fillColor = nil;
    line.strokeColor = colour.CGColor;
    line.lineWidth = width;
    line.lineJoin = kCALineJoinRound;
    line.contentsScale = scale;
    return line;
}

static void lift_glow(CALayer *layer, CGFloat radius) {
    layer.shadowColor = lift_ink(1).CGColor;
    layer.shadowOpacity = 1;
    layer.shadowRadius = radius;
    layer.shadowOffset = CGSizeZero;
}

static CABasicAnimation *lift_move(NSString *key, double from, double to, double seconds, double later) {
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:key];
    move.fromValue = @(from);
    move.toValue = @(to);
    move.duration = seconds;
    move.beginTime = later ? CACurrentMediaTime() + later : 0;
    move.fillMode = kCAFillModeBackwards;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    return move;
}

@implementation VladLiftStage {
    CALayer *_dim, *_stand;
    CGPathRef _path;
    NSRect _risen;
}

- (instancetype)initWithShown:(NSSize)shown radius:(CGFloat)radius subject:(VladSubject *)subject scale:(CGFloat)scale {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, shown.width + 2 * MARGIN, shown.height + 2 * MARGIN)])) return nil;
    self.wantsLayer = YES;
    self.accessibilityElement = NO;
    CGRect all = CGRectMake(MARGIN, MARGIN, shown.width, shown.height);
    BOOL calm = lift_still(), sharp = lift_sharp();
    _dim = [CALayer layer];
    _dim.frame = all;
    _dim.cornerRadius = radius;
    _dim.backgroundColor = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:sharp ? 0.68 : 0.5].CGColor;
    [self.layer addSublayer:_dim];

    CGRect box = subject.box;
    CGRect part = CGRectMake(box.origin.x * shown.width, (1 - CGRectGetMaxY(box)) * shown.height, box.size.width * shown.width, box.size.height * shown.height);
    CGFloat grown = calm ? 1 : GROWN;
    _risen = NSMakeRect(MARGIN + CGRectGetMidX(part) - part.size.width * grown / 2, MARGIN + CGRectGetMidY(part) - part.size.height * grown / 2,
        part.size.width * grown, part.size.height * grown);
    // All of the subject stands on one layer, that grows from its middle.
    _stand = [CALayer layer];
    _stand.anchorPoint = CGPointMake(CGRectGetMidX(part) / shown.width, CGRectGetMidY(part) / shown.height);
    _stand.bounds = CGRectMake(0, 0, shown.width, shown.height);
    _stand.position = CGPointMake(MARGIN + CGRectGetMidX(part), MARGIN + CGRectGetMidY(part));
    [self.layer addSublayer:_stand];
    CALayer *body = [CALayer layer];
    body.frame = part;
    body.contents = subject.cut;
    body.shadowColor = NSColor.blackColor.CGColor;
    body.shadowOpacity = 0.6;
    body.shadowRadius = 16;
    body.shadowOffset = CGSizeMake(0, -9);
    [_stand addSublayer:body];

    CGAffineTransform to = CGAffineTransformMakeScale(shown.width, shown.height);
    _path = subject.outline ? CGPathCreateCopyByTransformingPath((__bridge CGPathRef)subject.outline, &to) : CGPathCreateWithRect(part, NULL);
    CAShapeLayer *aura = lift_stroke(_path, lift_ink(sharp ? 1 : 0.95), sharp ? 4 : 3, shown, scale);
    lift_glow(aura, 6);
    CAShapeLayer *line = lift_stroke(_path, lift_white(sharp ? 1 : 0.9), sharp ? 1.8 : 1.2, shown, scale);
    [_stand addSublayer:aura];
    [_stand addSublayer:line];
    [_stand setValue:@(grown) forKeyPath:@"transform.scale"];

    [_dim addAnimation:lift_move(@"opacity", 0, 1, 0.2, 0) forKey:@"in"];
    if (calm) {
        [_stand addAnimation:lift_move(@"opacity", 0, 1, 0.2, 0) forKey:@"in"];
        return self;
    }
    CASpringAnimation *rise = [CASpringAnimation animationWithKeyPath:@"transform.scale"];
    rise.fromValue = @1;
    rise.toValue = @(GROWN);
    rise.stiffness = 320;
    rise.damping = 19;
    rise.duration = rise.settlingDuration;
    [_stand addAnimation:rise forKey:@"rise"];
    [body addAnimation:lift_move(@"shadowOpacity", 0, 0.6, 0.3, 0) forKey:@"in"];
    [aura addAnimation:lift_move(@"opacity", 0, 1, 0.55, 0.2) forKey:@"in"];
    [line addAnimation:lift_move(@"opacity", 0, 1, 0.55, 0.2) forKey:@"in"];

    // A light that goes once around it, and leaves its edge lit. A wide gradient
    // turns under a mask of the outline: nothing is redrawn while it does.
    CALayer *light = [CALayer layer], *masked = [CALayer layer];
    light.frame = masked.frame = (CGRect){CGPointZero, shown};
    lift_glow(light, 11);
    masked.mask = lift_stroke(_path, NSColor.whiteColor, 5.5, shown, scale);
    CGFloat side = 2 * hypot(shown.width, shown.height);
    CAGradientLayer *sweep = [CAGradientLayer layer];
    sweep.type = kCAGradientLayerConic;
    sweep.frame = CGRectMake(CGRectGetMidX(part) - side / 2, CGRectGetMidY(part) - side / 2, side, side);
    sweep.startPoint = CGPointMake(0.5, 0.5);
    sweep.endPoint = CGPointMake(0.5, 1);
    sweep.colors = @[(id)lift_ink(0).CGColor, (id)lift_ink(0).CGColor, (id)lift_ink(1).CGColor, (id)NSColor.whiteColor.CGColor, (id)lift_white(0).CGColor];
    sweep.locations = @[@0, @0.5, @0.82, @0.98, @1];
    [masked addSublayer:sweep];
    [light addSublayer:masked];
    [_stand addSublayer:light];
    light.opacity = 0;
    [sweep addAnimation:lift_move(@"transform.rotation.z", 0, 2.5 * M_PI, 1.1, 0) forKey:@"turn"];
    CAKeyframeAnimation *seen = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    seen.values = @[@0, @1, @1, @0];
    seen.keyTimes = @[@0, @0.1, @0.75, @1];
    seen.duration = 1.15;
    [light addAnimation:seen forKey:@"seen"];
    return self;
}
- (void)dealloc { CGPathRelease(_path); }
- (NSRect)risen { return _risen; }

- (BOOL)on:(NSPoint)at {
    CGPoint of = CGPointMake(at.x - _stand.position.x, at.y - _stand.position.y);
    CGFloat grown = [[_stand valueForKeyPath:@"transform.scale"] doubleValue];
    of = CGPointMake(of.x / grown + _stand.anchorPoint.x * _stand.bounds.size.width, of.y / grown + _stand.anchorPoint.y * _stand.bounds.size.height);
    return CGPathContainsPoint(_path, NULL, of, true);
}

- (void)leave {
    for (CALayer *one in @[_dim, _stand]) {
        one.opacity = 0;
        [one addAnimation:lift_move(@"opacity", 1, 0, 0.16, 0) forKey:@"out"];
    }
}
@end

// ---- the card ----

// One thing that can be done: its symbol, what it is and its key.
@interface VladLiftDo : NSButton
@property (copy) NSString *symbol, *words, *cap;
@property BOOL leads;
@end

@implementation VladLiftDo {
    BOOL _over;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.bordered = NO;
    self.title = @"";
    self.focusRingType = NSFocusRingTypeNone;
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
- (NSString *)accessibilityLabel { return self.words; }
- (NSString *)accessibilityHelp { return [NSString stringWithFormat:vlad_say(@"Key: %@", @"Tecla: %@"), self.cap]; }

- (void)drawRect:(NSRect)dirty {
    NSRect all = self.bounds;
    CGFloat seen = self.enabled ? 1 : 0.4;
    BOOL sharp = lift_sharp(), focus = self.window.firstResponder == self;
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(all, 0.5, 0.5) xRadius:10 yRadius:10];
    if (self.leads && self.enabled) {
        [lift_ink(1) setFill];
        [shape fill];
    }
    [lift_white(!self.enabled ? 0 : self.isHighlighted ? 0.2 : _over ? 0.12 : 0) setFill];
    [shape fill];
    if (focus || (sharp && self.leads)) {
        [lift_white(focus ? 0.95 : 0.7) setStroke];
        shape.lineWidth = focus ? 2 : 1;
        [shape stroke];
    }
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:12.5 weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[lift_white(seen)]]];
    NSImage *icon = [[NSImage imageWithSystemSymbolName:self.symbol accessibilityDescription:nil] imageWithSymbolConfiguration:how];
    NSSize i = icon.size;
    [icon drawInRect:NSMakeRect(round(20 - i.width / 2), round(NSMidY(all) - i.height / 2), i.width, i.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium], NSForegroundColorAttributeName: lift_white(seen)};
    NSSize s = [self.words sizeWithAttributes:look];
    [self.words drawAtPoint:NSMakePoint(36, round(NSMidY(all) - s.height / 2)) withAttributes:look];
    NSDictionary *key = @{NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold], NSForegroundColorAttributeName: lift_white(0.92 * seen)};
    NSSize k = [self.cap sizeWithAttributes:key];
    NSRect cap = NSMakeRect(NSMaxX(all) - 8 - 18, round(NSMidY(all) - 9), 18, 18);
    [lift_white(0.16 * seen) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:cap xRadius:5 yRadius:5] fill];
    [self.cap drawAtPoint:NSMakePoint(NSMidX(cap) - k.width / 2, NSMidY(cap) - k.height / 2) withAttributes:key];
}
@end

// A small dark glass panel, as the other cards of Vlad are.
@interface VladLiftRoot : NSView
@end
@implementation VladLiftRoot
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    self.layer.cornerRadius = 16;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.masksToBounds = YES;
    self.layer.borderWidth = 1;
    self.layer.borderColor = lift_white(lift_sharp() ? 0.8 : 0.25).CGColor;
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *glass = [[NSGlassEffectView alloc] initWithFrame:self.bounds];
        glass.cornerRadius = 16;
        [self addSubview:glass];
    }
    CGFloat dim = MAX(0.66, vlad_skin_now().dim);
    if (lift_sharp()) dim = MAX(0.88, dim);
    if (lift_plain()) dim = 0.94;
    NSView *shade = [[NSView alloc] initWithFrame:self.bounds];
    shade.wantsLayer = YES;
    shade.layer.backgroundColor = [NSColor colorWithSRGBRed:0.05 green:0.02 blue:0.03 alpha:dim].CGColor;
    [self addSubview:shade];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)cursorUpdate:(NSEvent *)e { [NSCursor.arrowCursor set]; }
- (void)mouseDown:(NSEvent *)e {}
@end

@interface VladLiftCard : VladAside
@property (copy) void (^does)(NSInteger what);
@property (copy) void (^gone)(void);
@property (readonly) NSArray<VladLiftDo *> *all;
- (BOOL)take:(NSEvent *)e;
- (void)busy;
@end

@implementation VladLiftCard
- (instancetype)init {
    NSArray *what = @[
        @[@(LIFT_COPY), @"doc.on.doc", vlad_say(@"Copy Sticker", @"Copiar sticker"), @"C"],
        @[@(LIFT_SEARCH), @"magnifyingglass", vlad_say(@"Search Image", @"Buscar imagen"), @"S"],
        @[@(LIFT_SAVE), @"square.and.arrow.down", vlad_say(@"Save…", @"Guardar…"), @"D"],
    ];
    CGFloat wide = 188;
    for (NSArray *one in what) {
        CGFloat said = [one[2] sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium]}].width;
        wide = MAX(wide, ceil(said) + 36 + 2 * PAD + 44);
    }
    CGFloat tall = 2 * PAD + what.count * ROW + (what.count - 1) * BETWEEN;
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, wide, tall)])) return nil;
    self.keys = YES;
    self.title = vlad_say(@"Lifted Subject", @"Sujeto recortado");
    VladLiftRoot *root = [[VladLiftRoot alloc] initWithFrame:NSMakeRect(0, 0, wide, tall)];
    NSMutableArray<VladLiftDo *> *made = [NSMutableArray array];
    CGFloat y = PAD;
    for (NSArray *each in what) {
        VladLiftDo *one = [[VladLiftDo alloc] initWithFrame:NSMakeRect(PAD, y, wide - 2 * PAD, ROW)];
        one.tag = [each[0] integerValue];
        one.symbol = each[1];
        one.words = each[2];
        one.cap = each[3];
        one.leads = one.tag == LIFT_COPY;
        one.target = self;
        one.action = @selector(pressed:);
        [root addSubview:one];
        [made addObject:one];
        y += ROW + BETWEEN;
    }
    _all = made;
    self.contentView = root;
    return self;
}
- (void)pressed:(VladLiftDo *)one { if (self.does) self.does(one.tag); }
- (void)busy {
    for (VladLiftDo *one in _all) {
        one.enabled = NO;
        one.needsDisplay = YES;
    }
}
- (void)walk:(BOOL)back {
    NSUInteger n = _all.count, at = [_all indexOfObject:(VladLiftDo *)self.firstResponder];
    at = at == NSNotFound ? (back ? n - 1 : 0) : (at + (back ? n - 1 : 1)) % n;
    [self makeFirstResponder:_all[at]];
    for (VladLiftDo *one in _all) one.needsDisplay = YES;
}
- (BOOL)take:(NSEvent *)e {
    NSEventModifierFlags held = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    NSString *key = e.charactersIgnoringModifiers.lowercaseString ?: @"";
    NSInteger what = 0;
    if (held == NSEventModifierFlagCommand) {
        if ([key isEqualToString:@"c"]) what = LIFT_COPY;
        else if ([key isEqualToString:@"s"]) what = LIFT_SAVE;
        else if ([key isEqualToString:@"w"] || [key isEqualToString:@"."]) { if (self.gone) self.gone(); }
        else return NO;
    } else if (held) {
        return NO;
    } else if (e.keyCode == 53) {
        if (self.gone) self.gone();
    } else if (e.keyCode == 48 || e.keyCode == 125 || e.keyCode == 126) {
        [self walk:e.keyCode == 126 || (e.modifierFlags & NSEventModifierFlagShift) != 0];
    } else if (e.keyCode == 36 || e.keyCode == 76 || e.keyCode == 49) {
        VladLiftDo *on = (VladLiftDo *)self.firstResponder;
        what = [on isKindOfClass:VladLiftDo.class] ? on.tag : LIFT_COPY;
    } else {
        // By where it is on a keyboard that writes other letters.
        unichar letter = key.length ? [key characterAtIndex:0] : 0;
        if ([key isEqualToString:@"c"] || (letter > 127 && e.keyCode == 8)) what = LIFT_COPY;
        else if ([key isEqualToString:@"s"] || (letter > 127 && e.keyCode == 1)) what = LIFT_SEARCH;
        else if ([key isEqualToString:@"d"] || (letter > 127 && e.keyCode == 2)) what = LIFT_SAVE;
        else return NO;
    }
    if (what && _all[what - 1].enabled && self.does) self.does(what);
    return YES;
}
- (void)sendEvent:(NSEvent *)e {
    if (e.type == NSEventTypeKeyDown && [self take:e]) return;
    [super sendEvent:e];
}
- (void)cancelOperation:(id)sender { if (self.gone) self.gone(); }
- (NSString *)accessibilityLabel { return self.title; }
@end

// ---- what is said ----

static void lift_announce(NSString *said) {
    NSAccessibilityPostNotificationWithUserInfo(NSApp.mainWindow ?: NSApp, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: said, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}

// A short notice over the place of what it is about. It takes no press and goes
// by itself; a newer one takes its place.
static VladAside *lift_notice;
static void lift_toast(NSString *said, NSString *symbol, NSPoint middle, NSInteger level, double seconds) {
    lift_toasted = said;
    lift_announce(said);
    [lift_notice orderOut:nil];
    NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.whiteColor};
    NSSize text = [said sizeWithAttributes:look];
    CGFloat w = ceil(text.width) + 52, h = 34;
    VladAside *one = [[VladAside alloc] initWithFrame:NSMakeRect(round(middle.x - w / 2), round(middle.y - h / 2), w, h)];
    one.level = level;
    one.ignoresMouseEvents = YES;
    VladLiftRoot *root = [[VladLiftRoot alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    root.layer.cornerRadius = h / 2;
    NSTextField *label = [NSTextField labelWithAttributedString:[[NSAttributedString alloc] initWithString:said attributes:look]];
    label.frame = NSMakeRect(36, round((h - text.height) / 2), ceil(text.width) + 4, ceil(text.height));
    NSImageSymbolConfiguration *how = [[NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightSemibold]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
    NSImageView *icon = [NSImageView imageViewWithImage:[[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] imageWithSymbolConfiguration:how]];
    icon.frame = NSMakeRect(12, 8, 18, 18);
    [root addSubview:label];
    [root addSubview:icon];
    one.contentView = root;
    lift_notice = one;
    if (lift_unseen) return;
    one.alphaValue = 0;
    [one orderFrontRegardless];
    one.animator.alphaValue = 1;
    lift_after(seconds, ^{
        if (lift_notice != one) return;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
            run.duration = 0.25;
            one.animator.alphaValue = 0;
        } completionHandler:^{
            [one orderOut:nil];
            if (lift_notice == one) lift_notice = nil;
        }];
    });
}

// ---- the dragged copy ----

// What is dragged out is only made full size when it is taken. It waits for it,
// and none of it needs the main thread to be made.
@interface VladLiftCarry : NSObject <NSPasteboardItemDataProvider>
@property NSData *png;
@property dispatch_semaphore_t made;
@end
@implementation VladLiftCarry
- (void)pasteboard:(NSPasteboard *)board item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type {
    dispatch_semaphore_wait(self.made, DISPATCH_TIME_FOREVER);
    dispatch_semaphore_signal(self.made);
    if (!self.png) return;
    if (![type isEqualToString:NSPasteboardTypeFileURL]) {
        [item setData:self.png forType:type];
        return;
    }
    NSString *file = vlad_shot_file(self.png, vlad_now());
    if (file) [item setString:[NSURL fileURLWithPath:file].absoluteString forType:type];
}
@end

// ---- one at a time ----

typedef NS_ENUM(NSInteger, VladLiftIn) { LIFT_PENDING, LIFT_HELD, LIFT_CARD, LIFT_BUSY, LIFT_DRAG };

@interface VladLift : NSObject <NSDraggingSource>
@end

static VladLift *lift_now;
// Kept while its sticker is in the air, whatever happens to the lift.
static VladLift *lift_dragging;
// Only the last press is looked into.
static _Atomic long lift_turn;

@implementation VladLift {
@public
    id _image;
    NSString *_file;
    NSRect _shown;
    CGFloat _radius;
    NSPoint _at;
    NSWindow *_over, *_before;
    void (^_said)(VladLiftSaid);
    VladLiftIn _in;
    BOOL _any, _due, _looked, _grabbed, _fromZone, _panelDrag;
    VladSubject *_subject;
    VladAside *_stageWindow, *_waiting;
    VladLiftStage *_stage;
    VladLiftCard *_card;
    id _local, _global, _apps, _spaces;
}

- (NSInteger)level { return _over ? _over.level + 1 : NSFloatingWindowLevel; }

// The whole of the subject once risen, on the screen.
- (NSRect)subjectOnScreen {
    NSRect r = _stage.risen;
    return NSOffsetRect(r, NSMinX(_shown) - MARGIN, NSMinY(_shown) - MARGIN);
}

- (void)listen {
    if (lift_unseen) return;
    __weak VladLift *me = self;
    NSEventMask mask = NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged | NSEventMaskRightMouseDown
        | NSEventMaskKeyDown | NSEventMaskScrollWheel;
    _local = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *e) {
        return [me take:e];
    }];
    _global = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown handler:^(NSEvent *e) {
        [me outside];
    }];
    NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
    _spaces = [center addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { [me outside]; }];
    // ⌘Tab presses nothing.
    _apps = [center addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
            if (app.processIdentifier != NSRunningApplication.currentApplication.processIdentifier) [me outside];
        }];
}

- (void)deaf {
    if (_local) [NSEvent removeMonitor:_local];
    if (_global) [NSEvent removeMonitor:_global];
    if (_apps) [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:_apps];
    if (_spaces) [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:_spaces];
    _local = _global = _apps = _spaces = nil;
}

// A press somewhere else, another app or another desktop.
- (void)outside { if (_in != LIFT_DRAG) [self end]; }

- (NSEvent *)take:(NSEvent *)e {
    // What the event does may let go of this one, and of its card, halfway.
    __attribute__((objc_precise_lifetime, unused)) VladLift *me = self;
    __attribute__((objc_precise_lifetime, unused)) VladLiftCard *card = _card;
    NSPoint p = e.window ? [e.window convertPointToScreen:e.locationInWindow] : e.locationInWindow;
    BOOL moved = hypot(p.x - _at.x, p.y - _at.y) > SLOP;
    switch (e.type) {
        case NSEventTypeLeftMouseDragged:
            if (_in == LIFT_PENDING) {
                if (moved) [self end];
                return e;
            }
            if ((_in == LIFT_HELD || (_in == LIFT_CARD && _grabbed)) && moved) [self drag:e];
            return _in == LIFT_HELD || _in == LIFT_DRAG || _grabbed ? nil : e;
        case NSEventTypeLeftMouseUp:
            if (_in == LIFT_PENDING) {
                [self end];
                return e;
            }
            if (_in == LIFT_HELD) {
                [self card];
                return nil;
            }
            if (_grabbed) {
                _grabbed = NO;
                return nil;
            }
            return e;
        case NSEventTypeLeftMouseDown:
            if (_in == LIFT_PENDING) {
                [self end];
                return e;
            }
            if (_card && e.window == _card) return e;
            if (_in == LIFT_CARD && [_stage on:NSMakePoint(p.x - NSMinX(_shown) + MARGIN, p.y - NSMinY(_shown) + MARGIN)]) {
                // Held again, it can still be dragged.
                _grabbed = YES;
                _at = p;
                return nil;
            }
            {
                // A press on the window of the picture only puts it back down.
                BOOL mine = !e.window || e.window == _over;
                [self end];
                return mine ? nil : e;
            }
        case NSEventTypeKeyDown:
            if (_in == LIFT_PENDING) {
                [self end];
                return e;
            }
            if (_in == LIFT_CARD && [_card take:e]) return nil;
            if (e.keyCode == 53) {
                [self end];
                return nil;
            }
            return e;
        case NSEventTypeScrollWheel:
            if (_in != LIFT_DRAG) [self end];
            return e;
        case NSEventTypeRightMouseDown:
            if (_card && e.window == _card) return e;
            [self outside];
            return e;
        default:
            return e;
    }
}

- (void)press {
    CGPoint at = CGPointMake((_at.x - NSMinX(_shown)) / _shown.size.width, (NSMaxY(_shown) - _at.y) / _shown.size.height);
    double reach = NEAR / _shown.size.width;
    long turn = atomic_fetch_add(&lift_turn, 1) + 1;
    id image = _image;
    NSString *file = _file;
    BOOL any = _any;
    __weak VladLift *me = self;
    dispatch_async(lift_queue(), ^{
        @autoreleasepool {
            if (atomic_load(&lift_turn) != turn) return;
            VladSubject *found = lift_look(image, file, any, at, reach);
            dispatch_async(dispatch_get_main_queue(), ^{
                VladLift *one = me;
                if (!one || lift_now != one) return;
                one->_subject = found;
                one->_looked = YES;
                [one settle];
            });
        }
    });
}

// Held for long enough and looked at: it comes away, or nothing happens at all.
- (void)settle {
    if (_in != LIFT_PENDING || !_due) return;
    if (!_looked) {
        // Slow only the first time, while the model is made ready.
        __weak VladLift *me = self;
        lift_after(0.15, ^{ [me ring]; });
        return;
    }
    [_waiting orderOut:nil];
    _waiting = nil;
    if (_subject) {
        [self lift];
        return;
    }
    if (_any) lift_toast(vlad_say(@"No subject found", @"No se encontró un sujeto"), @"questionmark",
        NSMakePoint(NSMidX(_shown), NSMidY(_shown)), self.level + 1, 1.6);
    [self end];
}

// Where it is held, a ring says it is being looked at.
- (void)ring {
    if (lift_now != self || _in != LIFT_PENDING || _looked || _waiting || lift_unseen) return;
    _waiting = [[VladAside alloc] initWithFrame:NSMakeRect(_at.x - 22, _at.y - 22, 44, 44)];
    _waiting.level = self.level;
    _waiting.ignoresMouseEvents = YES;
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 44, 44)];
    view.wantsLayer = YES;
    CGPathRef round = CGPathCreateWithEllipseInRect(CGRectMake(7, 7, 30, 30), NULL);
    CAShapeLayer *ring = lift_stroke(round, lift_white(0.95), 2, CGSizeMake(44, 44), _over.backingScaleFactor ?: 2);
    CGPathRelease(round);
    lift_glow(ring, 4);
    [view.layer addSublayer:ring];
    if (!lift_still()) {
        CABasicAnimation *beat = lift_move(@"opacity", 1, 0.3, 0.5, 0);
        beat.autoreverses = YES;
        beat.repeatCount = HUGE_VALF;
        [ring addAnimation:beat forKey:@"beat"];
    }
    _waiting.contentView = view;
    [_waiting orderFrontRegardless];
}

- (void)lift {
    _in = LIFT_HELD;
    _stageWindow = [[VladAside alloc] initWithFrame:NSInsetRect(_shown, -MARGIN, -MARGIN)];
    _stageWindow.level = self.level;
    _stageWindow.ignoresMouseEvents = YES;
    _stage = [[VladLiftStage alloc] initWithShown:_shown.size radius:_radius subject:_subject scale:_over.backingScaleFactor ?: 2];
    _stageWindow.contentView = _stage;
    if (!lift_unseen) [_stageWindow orderFrontRegardless];
    lift_announce(vlad_say(@"Subject lifted", @"Sujeto recortado"));
    if (_said) _said(VLAD_LIFT_UP);
    if (_any) [self card];
}

- (void)card {
    _in = LIFT_CARD;
    _card = [[VladLiftCard alloc] init];
    _card.level = self.level + 1;
    __weak VladLift *me = self;
    _card.does = ^(NSInteger what) { [me does:what]; };
    _card.gone = ^{ [me end]; };
    // Beside the subject, on the screen it is on. "vlad_circle_place" counts from
    // the top: here the screen is turned over and back.
    NSScreen *screen = _over.screen ?: NSScreen.mainScreen;
    CGFloat top = NSMaxY(screen.frame);
    NSRect (^flip)(NSRect) = ^(NSRect r) { return NSMakeRect(r.origin.x, top - NSMaxY(r), r.size.width, r.size.height); };
    NSRect room = NSInsetRect(screen.visibleFrame, 8, 8);
    NSRect at = flip(vlad_circle_place(flip(self.subjectOnScreen), _card.frame.size, _card.frame.size.height, flip(room)));
    [_card setFrame:at display:NO];
    if (lift_unseen) return;
    _before = NSApp.keyWindow;
    _card.alphaValue = 0;
    if (!lift_still()) {
        // It comes out of what was lifted.
        NSRect of = self.subjectOnScreen;
        CGFloat dx = NSMidX(at) < NSMinX(of) ? 8 : NSMidX(at) > NSMaxX(of) ? -8 : 0;
        CGFloat dy = NSMaxY(at) <= NSMinY(of) ? 8 : NSMinY(at) >= NSMaxY(of) ? -8 : 0;
        [_card setFrame:NSOffsetRect(at, dx, dy) display:NO];
    }
    [_card orderFrontRegardless];
    [_card makeKeyWindow];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *run) {
        run.duration = 0.18;
        run.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self->_card.animator.alphaValue = 1;
        [self->_card.animator setFrame:at display:YES];
    }];
}

- (void)does:(NSInteger)what {
    if (_in != LIFT_CARD) return;
    _in = LIFT_BUSY;
    [_card busy];
    NSInteger asked = vlad_changes(), level = self.level + 2;
    NSPoint where = NSMakePoint(NSMidX(_card.frame), NSMidY(_card.frame));
    id image = _image;
    NSString *file = _file;
    VladSubject *subject = _subject;
    VladLift *me = self;
    // What was asked for is done even if it is put down meanwhile.
    dispatch_async(lift_queue(), ^{
        @autoreleasepool {
            NSData *png = lift_full(image, file, subject);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!png) {
                    lift_toast(vlad_say(@"Couldn't cut it out", @"No se pudo recortar"), @"exclamationmark.triangle", where, level, 2);
                } else if (what == LIFT_COPY) {
                    vlad_keep_picture(png, asked);
                    lift_toast(vlad_say(@"Sticker copied", @"Sticker copiado"), @"checkmark", where, level, 1.4);
                } else if (what == LIFT_SEARCH) {
                    // Nothing is sent: it goes to the clipboard, and the person pastes it.
                    vlad_put_png(png);
                    NSString *address = @"https://images.google.com/";
                    lift_opened = address;
                    if (!lift_unseen) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:address]];
                    lift_toast(vlad_say(@"Paste it there with ⌘V", @"Pégala ahí con ⌘V"), @"doc.on.clipboard", where, level, 4);
                } else {
                    // The panel that asks where would be under a host that is over the screen.
                    if (lift_now == me && me->_said) me->_said(VLAD_LIFT_SAVING);
                    [me end];
                    if (!lift_unseen) vlad_later(^{ vlad_save_as(vlad_shot_name(vlad_now()), ^{ return png; }, nil); });
                    return;
                }
                if (png && lift_now == me && me->_said) me->_said(VLAD_LIFT_TAKEN);
                if (lift_now == me) [me end];
            });
        }
    });
}

- (void)drag:(NSEvent *)e {
    _in = LIFT_DRAG;
    _grabbed = NO;
    NSRect on = self.subjectOnScreen;
    VladLiftCarry *carry = [VladLiftCarry new];
    carry.made = dispatch_semaphore_create(0);
    id image = _image;
    NSString *file = _file;
    VladSubject *subject = _subject;
    dispatch_async(lift_queue(), ^{
        @autoreleasepool {
            carry.png = lift_full(image, file, subject);
            dispatch_semaphore_signal(carry.made);
        }
    });
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setDataProvider:carry forTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypePNG]];
    lift_carried = item;
    [self putAway];
    [_stage leave];
    NSView *root = _over.contentView;
    if (lift_unseen || !root) {
        if (lift_lasts) lift_dragging = self;
        if (_said) _said(VLAD_LIFT_DRAGGED);
        if (!lift_lasts) [self end];
        return;
    }
    NSImage *picture = [[NSImage alloc] initWithCGImage:(__bridge CGImageRef)_subject.cut size:on.size];
    NSDraggingItem *one = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
    [one setDraggingFrame:[root convertRect:[_over convertRectFromScreen:on] fromView:nil] contents:picture];
    // Out of the island, it gets out of the way as for a card.
    _panelDrag = _over == vlad_panel();
    lift_dragging = self;
    [root beginDraggingSessionWithItems:@[one] event:e source:self];
    if (_said) _said(VLAD_LIFT_DRAGGED);
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return NSDragOperationCopy;
}
- (void)draggingSession:(NSDraggingSession *)session movedToPoint:(NSPoint)point {
    if (_panelDrag) [vlad_drag_source() draggingSession:session movedToPoint:point];
}
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation {
    __attribute__((objc_precise_lifetime, unused)) VladLift *me = self;
    // First of all: who waited for it can close now.
    lift_dragging = nil;
    [self end];
    if (_panelDrag) [vlad_drag_source() draggingSession:session endedAtPoint:point operation:operation];
}

// The card goes, and whoever had the keyboard gets it back: not if it went to
// another app meanwhile.
- (void)putAway {
    BOOL keyed = _card.isKeyWindow;
    [_card orderOut:nil];
    if (keyed && _before.visible) [_before makeKeyWindow];
    _before = nil;
}

- (void)end {
    if (lift_now != self) return;
    __attribute__((objc_precise_lifetime, unused)) VladLift *me = self;
    BOOL up = _in != LIFT_PENDING, fromShow = _any;
    [self deaf];
    atomic_fetch_add(&lift_turn, 1);
    lift_now = nil;
    [_waiting orderOut:nil];
    _waiting = nil;
    if (_card) {
        [self putAway];
        _card.does = nil;
        _card.gone = nil;
        _card = nil;
    }
    VladAside *window = _stageWindow;
    if (window) {
        [_stage leave];
        if (lift_unseen) [window orderOut:nil];
        else lift_after(0.2, ^{ [window orderOut:nil]; });
    }
    _stageWindow = nil;
    _stage = nil;
    _subject = nil;
    _image = nil;
    void (^said)(VladLiftSaid) = _said;
    _said = nil;
    if (said) said(up || fromShow ? VLAD_LIFT_DONE : VLAD_LIFT_OFF);
}
@end

// ---- for whoever has a picture ----

static VladLift *lift_start(CGImageRef image, NSString *file, NSRect shown, CGFloat radius, NSWindow *over, void (^said)(VladLiftSaid)) {
    [lift_now end];
    if ((!image && !file) || shown.size.width < 1 || shown.size.height < 1) return nil;
    VladLift *one = [VladLift new];
    one->_image = (__bridge id)image;
    one->_file = [file copy];
    one->_shown = shown;
    one->_radius = radius;
    one->_over = over;
    one->_said = [said copy];
    one->_in = LIFT_PENDING;
    lift_now = one;
    [one listen];
    return one;
}

void vlad_lift_press(CGImageRef image, NSString *file, NSRect shown, CGFloat radius, NSPoint at, NSWindow *over, void (^said)(VladLiftSaid)) {
    if (!NSPointInRect(at, shown)) return;
    VladLift *one = lift_start(image, file, shown, radius, over, said);
    if (!one) return;
    one->_at = at;
    [one press];
    __weak VladLift *me = one;
    lift_after(HOLD, ^{
        VladLift *held = me;
        if (!held || lift_now != held) return;
        held->_due = YES;
        [held settle];
    });
}

void vlad_lift_press_in(CGImageRef image, NSString *file, NSView *view, NSRect shown, CGFloat radius, NSPoint at, void (^said)(VladLiftSaid)) {
    NSWindow *window = view.window;
    if (!window) return;
    vlad_lift_press(image, file, [window convertRectToScreen:[view convertRect:shown toView:nil]], radius,
        [window convertPointToScreen:[view convertPoint:at toView:nil]], window, said);
}

void vlad_lift_show(CGImageRef image, NSString *file, NSRect shown, CGFloat radius, NSWindow *over, void (^said)(VladLiftSaid)) {
    VladLift *one = lift_start(image, file, shown, radius, over, said);
    if (!one) return;
    one->_any = YES;
    one->_due = YES;
    [one press];
}

void vlad_lift_end(void) { if (!lift_dragging) [lift_now end]; }
BOOL vlad_lift_carrying(void) { return lift_dragging != nil; }

BOOL vlad_lifting(void) { return lift_now && lift_now->_card != nil; }

// ---- the preview of the history ----

// Where its image is while it rests, as Blood says at every turn. A press there
// is watched; the press itself goes on to Blood as always.
static NSString *zone_file;
static NSRect zone_rect;
static id zone_watch;

static void (^lift_told(void))(VladLiftSaid) {
    // How it ends is all the same to the preview.
    return ^(VladLiftSaid said) { if (said <= VLAD_LIFT_SAVING) vlad_tell(VLAD_LIFT, said, 0); };
}

static void lift_zone_off(void) {
    if (zone_watch) [NSEvent removeMonitor:zone_watch];
    zone_watch = nil;
    zone_file = nil;
    zone_rect = NSZeroRect;
    if (lift_now && lift_now->_fromZone) [lift_now end];
}

// A press held on the image; not one with a modifier, nor a second click.
static void lift_zone_press(NSEvent *e, NSWindow *panel) {
    NSEventModifierFlags held = NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift;
    if (!zone_file || e.window != panel || lift_now || e.clickCount > 1 || (e.modifierFlags & held)) return;
    vlad_lift_press(NULL, zone_file, zone_rect, 8, [panel convertPointToScreen:e.locationInWindow], panel, lift_told());
    if (lift_now) lift_now->_fromZone = YES;
}

// "place" is x, y, width and height from the top left of the panel; no path, none.
// "show" lifts the largest subject at once.
uint64_t vlad_lift_zone(const uint8_t *path, size_t n, const float *place, size_t cap, uint64_t show) {
    @autoreleasepool {
        NSPanel *panel = vlad_panel();
        if (!panel || !n || !place || cap < 4 || place[2] < 1 || place[3] < 1) {
            if (zone_file) lift_zone_off();
            return 0;
        }
        NSString *file = vlad_string(path, n);
        NSRect rect = [panel convertRectToScreen:NSMakeRect(place[0], panel.frame.size.height - place[1] - place[3], place[2], place[3])];
        if (![file isEqualToString:zone_file] || !NSEqualRects(rect, zone_rect)) {
            lift_zone_off();
            zone_file = file;
            zone_rect = rect;
            zone_watch = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *e) {
                lift_zone_press(e, panel);
                return e;
            }];
        }
        if (show) {
            vlad_later(^{
                vlad_lift_show(NULL, file, rect, 8, panel, lift_told());
                if (lift_now) lift_now->_fromZone = YES;
            });
        }
        return 1;
    }
}

// ---- for tools/check_lift.m and the pictures ----

NSEvent *vlad_lift_take(NSEvent *e) {
    VladLift *one = lift_now;
    return one ? [one take:e] : e;
}
id vlad_lift_current(void) { return lift_now; }
NSWindow *vlad_lift_stage(void) { return lift_now ? lift_now->_stageWindow : nil; }
NSWindow *vlad_lift_card(void) { return lift_now ? lift_now->_card : nil; }
NSRect vlad_lift_subject(void) { return lift_now && lift_now->_stage ? lift_now.subjectOnScreen : NSZeroRect; }
NSString *vlad_lift_opened(void) { return lift_opened; }
NSString *vlad_lift_toasted(void) { return lift_toasted; }
NSWindow *vlad_lift_notice(void) { return lift_notice; }
NSPasteboardItem *vlad_lift_carried(void) { return lift_carried; }
void vlad_lift_carry(BOOL lasts) { lift_lasts = lasts; }
void vlad_lift_drop(void) {
    NSDraggingSession *none = nil;
    [lift_dragging draggingSession:none endedAtPoint:NSZeroPoint operation:NSDragOperationNone];
}
