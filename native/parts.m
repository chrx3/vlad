// The parts of a window, for a picture of one of them: the smallest thing under
// a point, what holds it, and so on up to the window. The app is asked where they
// are with Accessibility, if it is allowed; many do not say, and then they are
// told from what the window looks like: the lines across it and the air between
// one thing and another. Only places and sizes are read, never what is written
// there, and nothing is kept once the choosing is over.
//
// Here everything counts from the top left of the first screen.
#import "vlad.h"

// What one question to an app may take, and all of those of a point.
static const float ASK_MOST = 0.15f;
static const double ALL_MOST = 0.3;
enum { DEEPEST = 40, CORNER = 16 };
// The least of a part, and of one to offer first.
static const CGFloat PART_GRIP = 8, PART_LEAST = 14, FIRST_WIDE = 80, FIRST_TALL = 44;
// A part that takes less than this much of the window says something of it.
static const double PART_OF_ALL = 0.7;

static CGFloat area(CGRect r) { return r.size.width * r.size.height; }

// ---- what is pure: see tools/check_parts.m ----

// From the frames of an element and of those that hold it, inside out, the parts
// at a point: each cut to what is seen of it, larger than the one before by
// enough to be told apart, and the window at the end.
NSArray<NSValue *> *vlad_parts_chain(NSArray<NSValue *> *frames, CGRect window, CGPoint p) {
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    CGRect seen = window;
    CGFloat before = area(window);
    // From the outside: what scrolls is only seen inside what holds it.
    for (NSValue *v in frames.reverseObjectEnumerator) {
        CGRect r = CGRectIntersection(v.rectValue, seen);
        if (CGRectIsEmpty(r) || !CGRectContainsPoint(r, p)) continue;
        seen = r;
        if (r.size.width < PART_LEAST || r.size.height < PART_LEAST || area(r) > before * 0.92) continue;
        before = area(r);
        [out insertObject:[NSValue valueWithRect:CGRectIntegral(r)] atIndex:0];
    }
    [out addObject:[NSValue valueWithRect:window]];
    return out;
}

// The one to offer: the smallest that is a section and not a word of one.
NSUInteger vlad_parts_first(NSArray<NSValue *> *parts) {
    for (NSUInteger i = 0; i < parts.count; i++) {
        NSSize s = parts[i].rectValue.size;
        if (s.width >= FIRST_WIDE && s.height >= FIRST_TALL) return i;
    }
    return parts.count ? parts.count - 1 : 0;
}

// Whether what is lit stays, though "now" is what is offered at a point: what
// holds it does not take its place while one is on it, or right by its edge.
BOOL vlad_parts_stays(CGRect lit, CGRect now, CGPoint p) {
    return !CGRectEqualToRect(lit, now) && CGRectContainsRect(now, lit) && CGRectContainsPoint(CGRectInset(lit, -PART_GRIP, -PART_GRIP), p);
}

// Whether they say something of the window, and not just where it is.
static BOOL parts_tell(NSArray<NSValue *> *parts) {
    CGFloat all = area(parts.lastObject.rectValue);
    for (NSValue *v in parts) {
        CGRect r = v.rectValue;
        if (r.size.width >= FIRST_WIDE && r.size.height >= FIRST_TALL && area(r) < all * PART_OF_ALL) return YES;
    }
    return NO;
}

// Where a picture changes, added up along its rows and its columns, so that how
// much it does along any stretch is one subtraction.
@implementation VladMap {
    int _w, _h;
    // From one pixel to the next one across, by rows; from one to the one under
    // it, by columns; and each of them the other way.
    uint16_t *_acrossRow, *_downColumn, *_downRow, *_acrossColumn;
}
- (instancetype)initWithImage:(CGImageRef)image size:(CGSize)size {
    if (!(self = [super init])) return nil;
    _w = (int)lround(size.width), _h = (int)lround(size.height);
    if (!image || _w < 2 || _h < 2 || _w > 16000 || _h > 16000) return nil;
    size_t n = (size_t)(_w + 1) * (_h + 1);
    uint8_t *px = calloc((size_t)_w * _h, 4);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef to = px ? CGBitmapContextCreate(px, _w, _h, 8, _w * 4, rgb, (CGBitmapInfo)kCGImageAlphaNoneSkipLast) : NULL;
    CGColorSpaceRelease(rgb);
    _acrossRow = calloc(n, 2), _downColumn = calloc(n, 2), _downRow = calloc(n, 2), _acrossColumn = calloc(n, 2);
    if (!to || !_acrossRow || !_downColumn || !_downRow || !_acrossColumn) {
        if (to) CGContextRelease(to);
        free(px);
        return nil;
    }
    CGContextSetInterpolationQuality(to, kCGInterpolationMedium);
    CGContextDrawImage(to, CGRectMake(0, 0, _w, _h), image);
    CGContextRelease(to);
    int w = _w, h = _h;
    BOOL (^differ)(const uint8_t *, const uint8_t *) = ^BOOL(const uint8_t *a, const uint8_t *b) {
        // More than the slow change of a gradient, less than the faintest line.
        return abs(a[0] - b[0]) > 5 || abs(a[1] - b[1]) > 5 || abs(a[2] - b[2]) > 5;
    };
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
        const uint8_t *here = px + ((size_t)y * w + x) * 4;
        BOOL across = x && differ(here, here - 4), down = y && differ(here, here - (size_t)w * 4);
        size_t at = (size_t)y * (w + 1) + x, turned = (size_t)x * (h + 1) + y;
        _acrossRow[at + 1] = _acrossRow[at] + across;
        _downRow[at + 1] = _downRow[at] + down;
        _downColumn[turned + 1] = _downColumn[turned] + down;
        _acrossColumn[turned + 1] = _acrossColumn[turned] + across;
    }
    free(px);
    return self;
}
- (void)dealloc {
    free(_acrossRow);
    free(_downColumn);
    free(_downRow);
    free(_acrossColumn);
}

// Of a row ("i" counts down) or a column, from "a" to "b" along it: whether it is
// all of one colour, and whether an edge goes along it.
- (BOOL)blank:(int)i row:(BOOL)row from:(int)a to:(int)b {
    const uint16_t *line = row ? _acrossRow + (size_t)i * (_w + 1) : _downColumn + (size_t)i * (_h + 1);
    // The first one compares with what is out of the stretch.
    return b - a < 2 || line[b] == line[a + 1];
}
- (BOOL)edge:(int)i row:(BOOL)row from:(int)a to:(int)b {
    if (i <= 0 || i >= (row ? _h : _w)) return NO;
    const uint16_t *line = row ? _downRow + (size_t)i * (_w + 1) : _acrossColumn + (size_t)i * (_h + 1);
    return (line[b] - line[a]) >= 0.85 * (b - a);
}

// The stretch of [*lo, *hi) that holds "at", between edges, or between airs of
// "gap" or more. "a" and "b" are the other way. Whether it is less than it was.
- (BOOL)cut:(int)at row:(BOOL)row from:(int)a to:(int)b gap:(int)gap low:(int *)lo high:(int *)hi {
    int from = *lo, to = *hi;
    if (!gap) {
        for (int i = at; i > *lo; i--) if ([self edge:i row:row from:a to:b]) { from = i; break; }
        for (int i = at + 1; i < *hi; i++) if ([self edge:i row:row from:a to:b]) { to = i; break; }
    } else {
        // The round corners of a card are not something in its air.
        int start = a, end = b;
        if ([self edge:start row:!row from:*lo to:*hi]) a += CORNER;
        if ([self edge:end row:!row from:*lo to:*hi]) b -= CORNER;
        if (b - a < PART_LEAST) a = start, b = end;
        // In the air itself there is nothing to go around, but between two lines of
        // a paragraph one is still in it.
        if ([self blank:at row:row from:a to:b]) {
            int first = at, last = at;
            while (first > *lo && at - first < gap && [self blank:first - 1 row:row from:a to:b]) first--;
            while (last < *hi - 1 && last - at < gap && [self blank:last + 1 row:row from:a to:b]) last++;
            if (last - first + 1 >= gap || first == *lo || last == *hi - 1) return NO;
        }
        int run = 0;
        for (int i = at - 1; i >= *lo; i--) {
            run = [self blank:i row:row from:a to:b] ? run + 1 : 0;
            if (run >= gap || (i == *lo && run)) { from = i + run; break; }
        }
        run = 0;
        for (int i = at + 1; i < *hi; i++) {
            run = [self blank:i row:row from:a to:b] ? run + 1 : 0;
            if (run >= gap || (i == *hi - 1 && run)) { to = i - run + 1; break; }
        }
    }
    if (to - from < PART_LEAST || (from == *lo && to == *hi)) return NO;
    *lo = from, *hi = to;
    return YES;
}

// The parts at a point, inside out, without the window.
- (NSArray<NSValue *> *)partsAt:(CGPoint)p {
    int px = (int)floor(p.x), py = (int)floor(p.y);
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    if (px < 0 || py < 0 || px >= _w || py >= _h) return out;
    int left = 0, right = _w, top = 0, bottom = _h;
    // First what lines part, and then what the air does, from more to less.
    int gaps[] = {0, 28, 0, 14, 0, 8};
    // The air each side was left with: that of a line has none.
    int air[4] = {0};
    for (int g = 0; g < 6; g++) {
        BOOL more = YES;
        for (int turn = 0; more && turn < 12; turn++) {
            int was[] = {left, right, top, bottom};
            BOOL rows = [self cut:py row:YES from:left to:right gap:gaps[g] low:&top high:&bottom];
            BOOL columns = [self cut:px row:NO from:top to:bottom gap:gaps[g] low:&left high:&right];
            more = rows || columns;
            if (!more) break;
            int now[] = {left, right, top, bottom};
            for (int i = 0; i < 4; i++) if (now[i] != was[i]) air[i] = gaps[g] ? MIN(8, abs(now[i] - was[i])) : 0;
            // What stands on the air gets a little of it; what has an edge does not.
            CGFloat l = left, r = right, t = top, b = bottom;
            if (![self edge:left row:NO from:top to:bottom]) l -= air[0];
            if (![self edge:right row:NO from:top to:bottom]) r += air[1];
            if (![self edge:top row:YES from:left to:right]) t -= air[2];
            if (![self edge:bottom row:YES from:left to:right]) b += air[3];
            [out insertObject:[NSValue valueWithRect:NSMakeRect(l, t, r - l, b - t)] atIndex:0];
        }
    }
    return out;
}
@end

// ---- asking ----

static dispatch_queue_t parts_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("vlad.parts", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0)); });
    return queue;
}

// The frames of what an app has at a point, inside out, up to its window.
static NSArray<NSValue *> *parts_asked(pid_t pid, CGPoint p) {
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    double until = NSProcessInfo.processInfo.systemUptime + ALL_MOST;
    id app = CFBridgingRelease(AXUIElementCreateApplication(pid));
    AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)app, ASK_MOST);
    AXUIElementRef found = NULL;
    if (AXUIElementCopyElementAtPosition((__bridge AXUIElementRef)app, p.x, p.y, &found) != kAXErrorSuccess || !found) return out;
    id one = CFBridgingRelease(found);
    NSArray *what = @[(id)kAXRoleAttribute, (id)kAXPositionAttribute, (id)kAXSizeAttribute, (id)kAXParentAttribute];
    for (int i = 0; one && i < DEEPEST && NSProcessInfo.processInfo.systemUptime < until; i++) {
        AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)one, ASK_MOST);
        CFArrayRef got = NULL;
        if (AXUIElementCopyMultipleAttributeValues((__bridge AXUIElementRef)one, (__bridge CFArrayRef)what, 0, &got) != kAXErrorSuccess || !got) break;
        NSArray *said = CFBridgingRelease(got);
        if (said.count != 4 || [said[0] isEqual:(id)kAXWindowRole] || [said[0] isEqual:(id)kAXApplicationRole]) break;
        CGRect r = CGRectZero;
        // What it does not say comes as an error in its place.
        if (CFGetTypeID((__bridge CFTypeRef)said[1]) == AXValueGetTypeID() && CFGetTypeID((__bridge CFTypeRef)said[2]) == AXValueGetTypeID()
            && AXValueGetValue((__bridge AXValueRef)said[1], kAXValueCGPointType, &r.origin)
            && AXValueGetValue((__bridge AXValueRef)said[2], kAXValueCGSizeType, &r.size)) [out addObject:[NSValue valueWithRect:r]];
        one = CFGetTypeID((__bridge CFTypeRef)said[3]) == AXUIElementGetTypeID() ? said[3] : nil;
    }
    return out;
}

// What each window looked like when it was first pointed at; NSNull while its
// picture is on its way, or if there was none. On the main thread.
static NSMutableDictionary<NSNumber *, id> *parts_maps;
// Only one point is asked at a time, and the last one waits.
static BOOL parts_busy;
static void (^parts_next)(void);
static uint64_t parts_turn;

static void parts_picture(uint32_t window, CGSize size, void (^then)(void)) {
    parts_maps = parts_maps ?: [NSMutableDictionary dictionary];
    parts_maps[@(window)] = NSNull.null;
    uint64_t turn = parts_turn;
    vlad_shot_into(NSZeroRect, window, ^(NSString *file) {
        dispatch_async(parts_queue(), ^{
            @autoreleasepool {
                NSData *data = [NSData dataWithContentsOfFile:file];
                [NSFileManager.defaultManager removeItemAtPath:file error:nil];
                CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
                CGImageRef image = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
                VladMap *map = image ? [[VladMap alloc] initWithImage:image size:size] : nil;
                if (image) CGImageRelease(image);
                if (from) CFRelease(from);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (turn != parts_turn || !map) return;
                    parts_maps[@(window)] = map;
                    then();
                });
            }
        });
    });
}

// The parts of a window at a point, inside out, the window last. "then" is
// called on the main thread, and once more if its picture had to be taken.
void vlad_parts_at(CGPoint p, uint32_t window, pid_t pid, CGRect frame, void (^then)(CGPoint p, uint32_t window, NSArray<NSValue *> *parts)) {
    if (parts_busy) {
        parts_next = ^{ vlad_parts_at(p, window, pid, frame, then); };
        return;
    }
    parts_busy = YES;
    uint64_t turn = parts_turn;
    id kept = parts_maps[@(window)];
    VladMap *map = [kept isKindOfClass:VladMap.class] ? kept : nil;
    // Vlad does not ask itself: it would wait for its own main thread.
    BOOL asks = pid != getpid() && vlad_reaches();
    dispatch_async(parts_queue(), ^{
        @autoreleasepool {
            NSArray<NSValue *> *parts = vlad_parts_chain(asks ? parts_asked(pid, p) : @[], frame, p);
            BOOL tells = parts_tell(parts);
            if (!tells && map) {
                NSMutableArray<NSValue *> *seen = [NSMutableArray array];
                for (NSValue *v in [map partsAt:CGPointMake(p.x - frame.origin.x, p.y - frame.origin.y)])
                    [seen addObject:[NSValue valueWithRect:NSOffsetRect(v.rectValue, frame.origin.x, frame.origin.y)]];
                parts = vlad_parts_chain(seen, frame, p);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (turn != parts_turn) return;
                parts_busy = NO;
                then(p, window, parts);
                void (^next)(void) = parts_next;
                parts_next = nil;
                if (next) next();
                if (!tells && !kept && !parts_maps[@(window)]) parts_picture(window, frame.size, ^{ vlad_parts_at(p, window, pid, frame, then); });
            });
        }
    });
}

// Nothing is kept of the windows, and what is on its way is not told.
void vlad_parts_end(void) {
    parts_turn++;
    parts_busy = NO;
    parts_next = nil;
    parts_maps = nil;
}
