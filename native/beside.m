// What the panel beside the list of the launcher shows of a file (see
// beside.blood): the thumbnail macOS makes of it, or its icon, and what the
// system tells of it, which is its size, when it changed and, of an image, its
// pixels. Vlad does not read the file, and one is asked for at a time.
#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#include <string.h>
#include <sys/stat.h>

#import "vlad.h"

// The largest icon, in pixels: the system has none that says more.
static const size_t ICON_MOST = 256;

// What is handed to Blood about one, in this order.
enum { WIDE, HIGH, THUMB, BYTES, CHANGED, PIXELS_WIDE, PIXELS_HIGH, FOLDER, FACTS };

@interface VladBeside : NSObject {
@public
    uint64_t facts[FACTS];
}
@property (copy) NSString *key;
@property BOOL done, found;
@property (strong) NSData *pixels;
@property (strong) QLThumbnailGenerationRequest *request;
@end
@implementation VladBeside
@end

// The one asked for. The variable is only for the main thread.
static VladBeside *vlad_beside_one;

// Whether a thumbnail may be asked of it. What is of other apps, what is on
// another disk and what is still only in the cloud get their icon: asking would
// bring a question of macOS, or a download.
BOOL vlad_beside_reads(NSString *path, uint32_t flags) {
    if (flags & SF_DATALESS) return NO;
    if ([path hasPrefix:@"/Volumes/"]) return NO;
    NSString *library = [NSHomeDirectory() stringByAppendingPathComponent:@"Library"];
    if (![path hasPrefix:[library stringByAppendingString:@"/"]]) return YES;
    // iCloud Drive is the person's own.
    return [path hasPrefix:[library stringByAppendingString:@"/Mobile Documents/com~apple~CloudDocs/"]];
}

// An image within "w" by "h" pixels, never blown up, as straight RGBA.
static NSData *vlad_beside_drawn(CGImageRef image, size_t w, size_t h, uint64_t *wide, uint64_t *high) {
    CGFloat iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    if (iw < 1 || ih < 1) return nil;
    CGFloat k = MIN(1, MIN(w / iw, h / ih));
    size_t tw = MAX(1, (size_t)floor(iw * k)), th = MAX(1, (size_t)floor(ih * k));
    NSMutableData *data = [NSMutableData dataWithLength:tw * th * 4];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(data.mutableBytes, tw, th, 8, tw * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!to) return nil;
    CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
    CGContextDrawImage(to, CGRectMake(0, 0, tw, th), image);
    CGContextRelease(to);
    uint8_t *p = data.mutableBytes;
    for (size_t i = 0; i < tw * th * 4; i += 4) {
        unsigned a = p[i + 3];
        if (!a || a == 255) continue;
        for (int c = 0; c < 3; c++) p[i + c] = (uint8_t)MIN(255u, (p[i + c] * 255u + a / 2) / a);
    }
    *wide = tw;
    *high = th;
    return data;
}

// Its icon, square and as large as there is room for.
static NSData *vlad_beside_icon(NSString *path, size_t w, size_t h, uint64_t *wide, uint64_t *high) {
    size_t side = MIN(MIN(w, h), ICON_MOST);
    NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:path];
    NSRect r = NSMakeRect(0, 0, side, side);
    CGImageRef image = [icon CGImageForProposedRect:&r context:nil hints:nil];
    return image ? vlad_beside_drawn(image, side, side, wide, high) : nil;
}

// It is done, from any thread: the rest of it is only read after this.
static void vlad_beside_over(VladBeside *one, NSData *pixels, uint64_t wide, uint64_t high, BOOL thumb) {
    @synchronized (one) {
        one.pixels = pixels;
        one->facts[WIDE] = wide;
        one->facts[HIGH] = high;
        one->facts[THUMB] = thumb;
        one.done = YES;
    }
    // While something moves it looks at every frame.
    dispatch_async(dispatch_get_main_queue(), ^{ if (!vlad_beating()) vlad_poke(); });
}

static void vlad_beside_work(VladBeside *one, NSString *path, size_t w, size_t h) {
    struct stat at;
    if (stat(path.fileSystemRepresentation, &at)) {
        vlad_beside_over(one, nil, 0, 0, NO);
        return;
    }
    BOOL folder = S_ISDIR(at.st_mode);
    uint64_t bytes = folder ? 0 : (uint64_t)at.st_size;
    uint64_t changed = (uint64_t)at.st_mtimespec.tv_sec * 1000;
    // The pixels of an image are in the index of the system.
    uint64_t across = 0, down = 0;
    MDItemRef item = folder ? NULL : MDItemCreate(NULL, (__bridge CFStringRef)path);
    if (item) {
        NSNumber *pw = CFBridgingRelease(MDItemCopyAttribute(item, kMDItemPixelWidth));
        NSNumber *ph = CFBridgingRelease(MDItemCopyAttribute(item, kMDItemPixelHeight));
        across = pw.unsignedLongLongValue;
        down = ph.unsignedLongLongValue;
        CFRelease(item);
    }
    one.found = YES;
    one->facts[BYTES] = bytes;
    one->facts[CHANGED] = changed;
    one->facts[PIXELS_WIDE] = across;
    one->facts[PIXELS_HIGH] = down;
    one->facts[FOLDER] = folder;
    void (^icon)(void) = ^{
        uint64_t wide = 0, high = 0;
        NSData *pixels = vlad_beside_icon(path, w, h, &wide, &high);
        vlad_beside_over(one, pixels, wide, high, NO);
    };
    if (folder || !vlad_beside_reads(path, at.st_flags)) {
        icon();
        return;
    }
    [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:one.request
        completionHandler:^(QLThumbnailRepresentation *got, NSError *error) {
            @autoreleasepool {
                uint64_t wide = 0, high = 0;
                NSData *pixels = got.CGImage ? vlad_beside_drawn(got.CGImage, w, h, &wide, &high) : nil;
                if (pixels) vlad_beside_over(one, pixels, wide, high, YES);
                else icon();
            }
        }];
}

uint64_t vlad_beside_forget(void) {
    if (vlad_beside_one.request && !vlad_beside_one.done) {
        [QLThumbnailGenerator.sharedGenerator cancelRequest:vlad_beside_one.request];
    }
    vlad_beside_one = nil;
    return 1;
}

// The picture of a file, at most "w" by "h" pixels, and what the system tells of
// it in "info" (see FACTS). 1 when it is ready, which is then let go of; 2 while
// it is on its way, and then Blood is woken; 0 if there is no such file. Asking
// for another one leaves the one before behind.
uint64_t vlad_beside(const uint8_t *path, size_t n, uint64_t w, uint64_t h, uint64_t *info, size_t room, uint8_t *out, size_t cap) {
    if (!w || !h || w > 2048 || h > 2048 || !info || room < FACTS || !out || cap < w * h * 4) return 0;
    @autoreleasepool {
        NSString *file = vlad_string(path, n);
        if (![file hasPrefix:@"/"]) return 0;
        NSString *key = [NSString stringWithFormat:@"%llu %llu %@", w, h, file];
        VladBeside *one = vlad_beside_one;
        if ([one.key isEqualToString:key]) {
            @synchronized (one) {
                if (!one.done) return 2;
            }
            vlad_beside_one = nil;
            if (!one.found) return 0;
            memcpy(info, one->facts, sizeof one->facts);
            if (one.pixels) memcpy(out, one.pixels.bytes, one.pixels.length);
            return 1;
        }
        vlad_beside_forget();
        one = [VladBeside new];
        one.key = key;
        one.request = [[QLThumbnailGenerationRequest alloc] initWithFileAtURL:[NSURL fileURLWithPath:file]
            size:CGSizeMake(w, h) scale:1 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
        vlad_beside_one = one;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool { vlad_beside_work(one, file, w, h); }
        });
        return 2;
    }
}
