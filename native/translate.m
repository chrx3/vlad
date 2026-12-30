// The text of a screen in another language, in its place: what goes together,
// which colours and which size it has, and the words of the other one drawn there.
// The words themselves come from "vlad-tongue" (translate.swift), on this Mac.
// circle.m shows them.
#import "vlad.h"

@implementation VladPhrase
@end

static BOOL piece_starts(NSString *word) {
    if (!word.length) return NO;
    unichar first = [word characterAtIndex:0];
    if ([@"•·●○◦▪■–—*-" rangeOfString:[NSString stringWithCharacters:&first length:1]].length) return word.length == 1 || first != '-';
    // "1." and "2)".
    NSString *rest = [word stringByTrimmingCharactersInSet:NSCharacterSet.decimalDigitCharacterSet];
    return rest.length < word.length && ([rest isEqualToString:@"."] || [rest isEqualToString:@")"]);
}

static CGFloat piece_width(NSString *text, CGFloat size) { return [text sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:size]}].width; }

// Ends a piece: its text, its place, and the size of its letters, by how wide each
// row would be, and by how tall it is where that says something odd.
static VladPhrase *piece_of(NSArray<NSArray<VladSpot *> *> *rows) {
    VladPhrase *one = [VladPhrase new];
    NSMutableArray<VladSpot *> *words = [NSMutableArray array];
    NSMutableString *all = [NSMutableString string];
    NSMutableArray<NSNumber *> *sizes = [NSMutableArray array];
    NSRect at = NSZeroRect;
    CGFloat first = 0, last = 0;
    for (NSArray<VladSpot *> *row in rows) {
        NSRect r = NSZeroRect;
        for (VladSpot *word in row) r = NSUnionRect(r, word.at);
        NSString *said = [[row valueForKey:@"text"] componentsJoinedByString:@" "];
        // A word cut at the end of a row is one again.
        BOOL cut = all.length > 1 && [all hasSuffix:@"-"] && [NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:[all characterAtIndex:all.length - 2]];
        if (cut) [all deleteCharactersInRange:NSMakeRange(all.length - 1, 1)];
        else if (all.length) [all appendString:@" "];
        [all appendString:said];
        CGFloat wide = piece_width(said, 10), tall = NSHeight(r);
        [sizes addObject:@(MAX(tall * 0.62, MIN(tall * 0.95, wide > 0 ? 10 * NSWidth(r) / wide : tall * 0.8)))];
        if (row == rows.firstObject) first = NSMidY(r);
        last = NSMidY(r);
        at = NSUnionRect(at, r);
        [words addObjectsFromArray:row];
    }
    [sizes sortUsingSelector:@selector(compare:)];
    one.text = all;
    one.at = at;
    one.words = words;
    one.rows = (NSInteger)rows.count;
    one.size = sizes[sizes.count / 2].doubleValue;
    one.pitch = rows.count > 1 ? (last - first) / (rows.count - 1) : 0;
    return one;
}

// What is put into the other language at once: a sentence that goes on in the next
// row is one with it, and the items of a list are not. "words" in the order of a page.
NSArray<VladPhrase *> *vlad_pieces(NSArray<VladSpot *> *words) {
    NSMutableArray<NSMutableArray<VladSpot *> *> *rows = [NSMutableArray array];
    NSMutableDictionary<NSNumber *, NSNumber *> *ends = [NSMutableDictionary dictionary];
    for (VladSpot *word in words) {
        if (word.code) continue;
        VladSpot *last = rows.lastObject.lastObject;
        if (last && last.row == word.row && last.block == word.block) [rows.lastObject addObject:word];
        else [rows addObject:[NSMutableArray arrayWithObject:word]];
        ends[@(word.block)] = @(MAX(ends[@(word.block)].doubleValue, NSMaxX(word.at)));
    }
    // There was room up there for the first word of a row: the one before ended on
    // purpose. Where most did, as in a menu, each of them is on its own.
    BOOL (^room)(NSUInteger) = ^BOOL(NSUInteger i) {
        VladSpot *last = rows[i - 1].lastObject, *next = rows[i].firstObject;
        return next.block == last.block && NSMaxX(last.at) + NSWidth(next.at) + NSHeight(next.at) * 0.6 < ends[@(next.block)].doubleValue;
    };
    NSCountedSet<NSNumber *> *follow = [NSCountedSet set], *apart = [NSCountedSet set];
    for (NSUInteger i = 1; i < rows.count; i++) {
        NSNumber *block = @(rows[i].firstObject.block);
        if (rows[i - 1].firstObject.block != block.integerValue) continue;
        [follow addObject:block];
        if (room(i)) [apart addObject:block];
    }
    NSMutableArray<VladPhrase *> *pieces = [NSMutableArray array];
    NSMutableArray<NSArray<VladSpot *> *> *open = [NSMutableArray array];
    void (^close)(void) = ^{
        if (!open.count) return;
        VladPhrase *one = piece_of(open);
        [open removeAllObjects];
        // Neither a number nor an address says anything in another language.
        NSUInteger letters = 0;
        for (NSUInteger i = 0; i < one.text.length; i++) letters += [NSCharacterSet.letterCharacterSet characterIsMember:[one.text characterAtIndex:i]];
        if (letters >= 2 && !(one.words.count == 1 && one.words[0].link)) [pieces addObject:one];
    };
    for (NSUInteger i = 0; i < rows.count; i++) {
        VladSpot *next = rows[i].firstObject;
        NSNumber *block = @(next.block);
        if (i && (next.block != rows[i - 1].firstObject.block || room(i) || [apart countForObject:block] * 2 >= MAX([follow countForObject:block], 1u) || piece_starts(next.text))) close();
        [open addObject:rows[i]];
    }
    close();
    return pieces;
}

// ---- how it looks ----

typedef struct { double r, g, b; } VladInk;
static double ink_off(VladInk a, VladInk b) { return fabs(a.r - b.r) + fabs(a.g - b.g) + fabs(a.b - b.b); }
static double ink_light(VladInk c) {
    double v[] = {c.r / 255, c.g / 255, c.b / 255};
    for (int i = 0; i < 3; i++) v[i] = v[i] <= 0.04045 ? v[i] / 12.92 : pow((v[i] + 0.055) / 1.055, 2.4);
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
static double ink_contrast(VladInk a, VladInk b) {
    double x = ink_light(a), y = ink_light(b);
    return (MAX(x, y) + 0.05) / (MIN(x, y) + 0.05);
}
static NSColor *ink_colour(VladInk c) { return [NSColor colorWithSRGBRed:c.r / 255 green:c.g / 255 blue:c.b / 255 alpha:1]; }

// The colour there is most of around it, that of its letters, and how far to the
// right there is nothing but the first: the words of another language are longer.
void vlad_piece_look(VladPhrase *one, CGImageRef still, NSSize size) {
    CGFloat k = CGImageGetWidth(still) / size.width;
    NSRect r = NSInsetRect(one.at, -3, -2), wide = r;
    wide.size.width = MIN(NSWidth(r) * 2.2 + 40, size.width - NSMinX(r));
    CGRect px = CGRectIntersection(CGRectIntegral(CGRectMake(wide.origin.x * k, wide.origin.y * k, wide.size.width * k, wide.size.height * k)), CGRectMake(0, 0, CGImageGetWidth(still), CGImageGetHeight(still)));
    int w = (int)px.size.width, h = (int)px.size.height, own = MIN(w, (int)ceil(NSWidth(r) * k));
    one.paper = NSColor.blackColor, one.ink = NSColor.whiteColor, one.room = NSWidth(one.at);
    if (w < 2 || h < 2) return;
    uint8_t *all = calloc((size_t)w * h, 4);
    CGContextRef to = all ? CGBitmapContextCreate(all, w, h, 8, w * 4, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaNoneSkipLast) : NULL;
    CGImageRef part = to ? CGImageCreateWithImageInRect(still, px) : NULL;
    if (part) {
        CGContextDrawImage(to, CGRectMake(0, 0, w, h), part);
        static const int SIDE = 16;
        int count[16 * 16 * 16] = {0};
        for (int y = 0; y < h; y++) for (int x = 0; x < own; x++) {
            const uint8_t *p = all + ((size_t)y * w + x) * 4;
            count[p[0] / SIDE * 256 + p[1] / SIDE * 16 + p[2] / SIDE]++;
        }
        int most = 0;
        for (int i = 1; i < 4096; i++) if (count[i] > count[most]) most = i;
        VladInk paper = {0}, ink = {0};
        double n = 0, far = 0;
        for (int y = 0; y < h; y++) for (int x = 0; x < own; x++) {
            const uint8_t *p = all + ((size_t)y * w + x) * 4;
            if (p[0] / SIDE * 256 + p[1] / SIDE * 16 + p[2] / SIDE == most) paper.r += p[0], paper.g += p[1], paper.b += p[2], n++;
        }
        paper.r /= n, paper.g /= n, paper.b /= n;
        for (size_t i = 0; i < (size_t)w * h; i++) if ((int)(i % w) < own) far = MAX(far, ink_off((VladInk){all[i * 4], all[i * 4 + 1], all[i * 4 + 2]}, paper));
        n = 0;
        for (size_t i = 0; i < (size_t)w * h; i++) {
            VladInk c = {all[i * 4], all[i * 4 + 1], all[i * 4 + 2]};
            // The edges of a letter are half of each.
            if ((int)(i % w) < own && ink_off(c, paper) >= far * 0.8) ink.r += c.r, ink.g += c.g, ink.b += c.b, n++;
        }
        ink.r /= n, ink.g /= n, ink.b /= n;
        if (ink_contrast(ink, paper) < 3) ink = ink_light(paper) > 0.18 ? (VladInk){0, 0, 0} : (VladInk){255, 255, 255};
        one.paper = ink_colour(paper), one.ink = ink_colour(ink);
        int end = own;
        for (; end < w; end++) {
            BOOL bare = YES;
            for (int y = 0; y < h && bare; y++) {
                const uint8_t *p = all + ((size_t)y * w + end) * 4;
                bare = ink_off((VladInk){p[0], p[1], p[2]}, paper) < 24;
            }
            if (!bare) break;
        }
        // With a little air left before what stopped it.
        one.room = MAX(NSWidth(one.at), end / k - 3 - (end < w ? 6 : 0));
        CGImageRelease(part);
    }
    if (to) CGContextRelease(to);
    free(all);
}

static NSDictionary *piece_dress(VladPhrase *one, CGFloat size) {
    NSMutableParagraphStyle *how = [NSMutableParagraphStyle new];
    how.lineBreakMode = NSLineBreakByWordWrapping;
    if (one.pitch > 0) how.minimumLineHeight = how.maximumLineHeight = one.pitch * size / one.size;
    return @{NSFontAttributeName: [NSFont systemFontOfSize:size], NSForegroundColorAttributeName: one.ink ?: NSColor.whiteColor, NSParagraphStyleAttributeName: how};
}

// The size its other words go in, and the place they take: that of its own ones, a
// little to the right if there is room, and smaller rather than out of it.
CGFloat vlad_piece_fit(VladPhrase *one, NSRect *place) {
    NSRect r = one.at;
    CGFloat size = one.size, least = MAX(MIN(8, one.size), one.size * 0.6);
    if (one.rows == 1) {
        CGFloat need = ceil([one.other sizeWithAttributes:piece_dress(one, size)].width) + 2;
        if (need > NSWidth(r)) r.size.width = MIN(need, one.room);
        if (need > NSWidth(r)) size = MAX(least, size * NSWidth(r) / need);
    } else {
        for (; size > least; size -= 0.5) {
            NSRect took = [one.other boundingRectWithSize:NSMakeSize(NSWidth(r) + 2, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:piece_dress(one, size)];
            if (NSHeight(took) <= MAX(NSHeight(r), one.pitch * one.rows) + 2) break;
        }
    }
    *place = r;
    return size;
}

// Its other words on its own colour, over the ones there were.
CALayer *vlad_piece_layer(VladPhrase *one, CGFloat scale) {
    NSRect r;
    CGFloat size = vlad_piece_fit(one, &r);
    NSDictionary *dress = piece_dress(one, size);
    NSRect all = NSInsetRect(r, -3, -2);
    CALayer *layer = [CALayer layer];
    layer.frame = all;
    layer.contentsScale = scale;
    size_t w = (size_t)ceil(NSWidth(all) * scale), h = (size_t)ceil(NSHeight(all) * scale);
    CGContextRef to = CGBitmapContextCreate(NULL, w, h, 8, 0, NSColorSpace.sRGBColorSpace.CGColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!to) return layer;
    CGContextTranslateCTM(to, 0, h);
    CGContextScaleCTM(to, scale, -scale);
    NSGraphicsContext *was = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:to flipped:YES];
    [one.paper setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(0, 0, NSWidth(all), NSHeight(all)) xRadius:2 yRadius:2] fill];
    NSStringDrawingOptions how = NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine;
    CGFloat tall = NSHeight([one.other boundingRectWithSize:NSMakeSize(NSWidth(r) + 2, CGFLOAT_MAX) options:how attributes:dress]);
    // As high as they were: in the middle of the place.
    CGFloat y = MAX(0, (NSHeight(all) - tall) / 2);
    [one.other drawWithRect:NSMakeRect(3, y, NSWidth(r) + 2, NSHeight(all) - y) options:how attributes:dress context:nil];
    NSGraphicsContext.currentContext = was;
    CGImageRef image = CGBitmapContextCreateImage(to);
    layer.contents = (__bridge_transfer id)image;
    CGContextRelease(to);
    return layer;
}

// ---- asking ----

static NSTask *(^instead)(NSArray<NSString *> *, void (^)(NSDictionary *));
void vlad_translate_pretend(NSTask *(^with)(NSArray<NSString *> *texts, void (^line)(NSDictionary *told))) { instead = [with copy]; }

// macOS asks for them in a window of that program: one at a time, and the last one
// asked for is the one.
static void (^instead_get)(NSString *, NSString *);
void vlad_translate_get_pretend(void (^with)(NSString *from, NSString *to)) { instead_get = [with copy]; }
uint64_t vlad_translate_get(NSString *from, NSString *to) {
    static NSTask *getting;
    if (instead_get) {
        instead_get(from, to);
        return 1;
    }
    if (getting.running) [getting terminate];
    getting = [NSTask new];
    getting.executableURL = [NSURL fileURLWithPath:vlad_translate_tongue()];
    getting.arguments = @[vlad_in_spanish() ? @"es" : @"en", @"get", from, to];
    getting.standardOutput = getting.standardError = NSFileHandle.fileHandleWithNullDevice;
    // Downloaded or not, what the settings say of them may have changed.
    getting.terminationHandler = ^(NSTask *it) { dispatch_async(dispatch_get_main_queue(), ^{ vlad_tongues(0); }); };
    return [getting launchAndReturnError:nil];
}

static NSString *tongues_program;
static BOOL tongues_offered;
void vlad_tongues_pretend(NSString *program) {
    tongues_program = program;
    tongues_offered = NO;
}

BOOL vlad_tongues_offer(void) {
    BOOL first = !tongues_offered;
    tongues_offered = YES;
    if (first) vlad_tell(VLAD_TONGUES, VLAD_TONGUES_OFFERED, 0);
    return first;
}

uint64_t vlad_tongues(uint64_t want) {
    if (want == 1) return vlad_translate_get(@"en", @"es");
    if (want == 2) {
        tongues_offered = YES;
        return 1;
    }
    NSTask *task = [NSTask new];
    NSPipe *out = [NSPipe pipe];
    task.executableURL = [NSURL fileURLWithPath:tongues_program ?: vlad_translate_tongue()];
    task.arguments = @[@"en", @"ready", @"en", @"es"];
    task.standardOutput = out;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    // It does not even open where macOS is older than it.
    if (![task launchAndReturnError:nil]) {
        vlad_tell(VLAD_TONGUES, VLAD_TONGUES_OLD, 0);
        return 0;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *said = [out.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
        NSDictionary *told = said.length ? [NSJSONSerialization JSONObjectWithData:said options:0 error:nil] : nil;
        NSString *how = [told isKindOfClass:NSDictionary.class] ? told[@"ready"] : nil;
        uint64_t is = [how isEqual:@"here"] ? VLAD_TONGUES_HERE : [how isEqual:@"there"] ? VLAD_TONGUES_THERE : VLAD_TONGUES_OLD;
        dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_TONGUES, is, 0); });
    });
    return 1;
}

NSString *vlad_translate_tongue(void) {
    return [NSBundle.mainBundle.executablePath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"vlad-tongue"];
}

// Asks for them, to or from the language of the interface. "line" gets each thing
// that is told, on the main thread, and nil at the end. Ended early, it stops.
NSTask *vlad_translate(NSString *tongue, NSArray<NSString *> *texts, BOOL spanish, void (^line)(NSDictionary *told)) {
    // It may be changed from inside.
    NSTask *(^with)(NSArray<NSString *> *, void (^)(NSDictionary *)) = instead;
    if (with) return with(texts, line);
    NSTask *task = nil;
    NSFileHandle *into = vlad_dictate_ear(tongue, spanish, &task, line);
    NSData *all = into ? [NSJSONSerialization dataWithJSONObject:texts options:0 error:nil] : nil;
    if (!all) return nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [into writeData:all error:nil];
        [into closeAndReturnError:nil];
    });
    return task;
}
