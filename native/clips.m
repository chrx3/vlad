// The system side of the clipboard history: noticing copies, saving images and
// making their thumbnails, breaking text into lines, and taking the keyboard.
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/file.h>
#include <unistd.h>

#import "vlad.h"

enum { TEXT = 1, IMAGE = 2, FILES = 3 };

// In app.m: asks the Vlad that holds this folder to show itself.
void vlad_knock(NSString *folder);

@interface VladClip : NSObject
@property uint64_t kind, bytes, wide, high, stamp, print;
@property(copy) NSString *app, *bundle;
@property(copy) NSData *text;
/// Says whether an image could be saved.
@property(copy) void (^over)(BOOL saved);
// Vlad itself made it: its image is kept as the file it is.
@property BOOL made;
@end
@implementation VladClip
@end

static NSString *vlad_folder;
static NSMutableArray<VladClip *> *vlad_ready;
static VladClip *vlad_current;
static int vlad_pipe[2] = {-1, -1};
static NSInteger vlad_seen = -1;
static BOOL vlad_paused;
// Bundles whose copies are not kept.
static NSSet<NSString *> *vlad_ignored;
// The stamp of the latest copy.
static uint64_t vlad_last;

// The clipboard, or a private one for trying things out: see VLAD_HOME too.
static NSPasteboard *vlad_board(void) {
    NSString *name = NSProcessInfo.processInfo.environment[@"VLAD_BOARD"];
    return name.length ? [NSPasteboard pasteboardWithName:name] : NSPasteboard.generalPasteboard;
}

static uint64_t vlad_copy_out(NSData *data, uint8_t *out, size_t cap) {
    size_t n = MIN(data.length, cap);
    if (out && n) memcpy(out, data.bytes, n);
    return n;
}

NSString *vlad_string(const uint8_t *text, size_t n) {
    if (!text || !n) return @"";
    return [[NSString alloc] initWithBytes:text length:n encoding:NSUTF8StringEncoding] ?: @"";
}

// Milliseconds as the clock on the wall reads them, counted like UTC.
uint64_t vlad_now(void) {
    @autoreleasepool {
        NSDate *now = NSDate.date;
        return (uint64_t)((now.timeIntervalSince1970 + [NSTimeZone.localTimeZone secondsFromGMTForDate:now]) * 1000);
    }
}

// Each copy gets its own stamp, later than the one before.
static uint64_t vlad_stamp(void) {
    uint64_t now = vlad_now();
    vlad_last = now > vlad_last ? now : vlad_last + 1;
    return vlad_last;
}

// The history already holds copies up to this stamp: should the clock go back,
// new ones still do not take their names.
uint64_t vlad_since(uint64_t stamp) {
    if (stamp > vlad_last) vlad_last = stamp;
    return 1;
}

// One bundle per line.
uint64_t vlad_ignore(const uint8_t *list, size_t n) {
    @autoreleasepool {
        NSMutableSet *bundles = [NSMutableSet setWithArray:[vlad_string(list, n) componentsSeparatedByString:@"\n"]];
        [bundles removeObject:@""];
        vlad_ignored = [bundles copy];
        return 1;
    }
}

// The folder of the history. Only this user can open it. More than cap if
// another Vlad has it: two would write over each other.
uint64_t vlad_home(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSString *path = NSProcessInfo.processInfo.environment[@"VLAD_HOME"];
        if (!path.length) {
            path = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject
                stringByAppendingPathComponent:@"Vlad"];
        }
        NSDictionary *mine = @{NSFilePosixPermissions: @0700};
        for (NSString *name in @[@"", @"images", @"small", @"texts"]) {
            NSString *each = [path stringByAppendingPathComponent:name];
            if (![NSFileManager.defaultManager createDirectoryAtPath:each withIntermediateDirectories:YES attributes:mine error:nil]) return 0;
        }
        [NSFileManager.defaultManager setAttributes:mine ofItemAtPath:path error:nil];
        int lock = open([path stringByAppendingPathComponent:@"en-uso"].fileSystemRepresentation, O_CREAT | O_RDWR | O_CLOEXEC, 0600);
        if (lock >= 0 && flock(lock, LOCK_EX | LOCK_NB)) {
            vlad_knock(path);
            close(lock);
            return cap + 1;
        }
        vlad_folder = path;
        return vlad_copy_out([path dataUsingEncoding:NSUTF8StringEncoding], out, cap);
    }
}

static BOOL vlad_write(NSData *data, NSString *path) {
    return [data writeToFile:path options:NSDataWritingAtomic error:nil]
        && [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0600} ofItemAtPath:path error:nil];
}

static NSData *vlad_png(CGImageRef image) {
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypePNG.identifier, 1, NULL);
    if (!to) return nil;
    CGImageDestinationAddImage(to, image, NULL);
    BOOL done = CGImageDestinationFinalize(to);
    CFRelease(to);
    return done ? data : nil;
}

static CGImageRef vlad_reduced(CGImageSourceRef from, size_t longest) CF_RETURNS_RETAINED {
    return CGImageSourceCreateThumbnailAtIndex(from, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(longest),
    });
}

static void vlad_deliver(VladClip *clip) {
    [vlad_ready addObject:clip];
    char one = 1;
    (void)write(vlad_pipe[1], &one, 1);
}

// Saves the image and a small copy, away from the main thread.
static void vlad_save_image(VladClip *clip, NSData *(^read)(void)) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("vlad.images", DISPATCH_QUEUE_SERIAL); });
    NSString *folder = vlad_folder;
    // With no folder there is nowhere to put it.
    if (!folder) return;
    dispatch_async(queue, ^{
        @autoreleasepool {
            NSData *data = read();
            CGImageSourceRef from = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
            if (!from) return;
            NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
            size_t w = [about[(id)kCGImagePropertyPixelWidth] unsignedLongValue], h = [about[(id)kCGImagePropertyPixelHeight] unsignedLongValue];
            // Turned on its side by its orientation.
            if ([about[(id)kCGImagePropertyOrientation] intValue] >= 5) { size_t was = w; w = h; h = was; }
            BOOL png = [(__bridge NSString *)CGImageSourceGetType(from) isEqualToString:UTTypePNG.identifier];
            // Made smaller as a JPEG, a PNG of it would undo it.
            NSData *whole = png || clip.made ? data : nil;
            if (!whole && w && h) {
                CGImageRef image = vlad_reduced(from, MAX(w, h));
                if (image) { whole = vlad_png(image); CGImageRelease(image); }
            }
            // Twice the width of the widest card, for Retina screens.
            CGImageRef image = w && h ? vlad_reduced(from, MIN(MAX(w, h), MAX((size_t)560, (size_t)(560.0 * h / w)))) : NULL;
            NSData *small = image ? vlad_png(image) : nil;
            if (image) CGImageRelease(image);
            CFRelease(from);
            NSString *name = [NSString stringWithFormat:@"%llu.png", clip.stamp];
            // Not an image after all: there is nothing to keep.
            if (!whole || !small) {
                if (clip.over) dispatch_async(dispatch_get_main_queue(), ^{ clip.over(NO); });
                return;
            }
            NSString *image_file = [[folder stringByAppendingPathComponent:@"images"] stringByAppendingPathComponent:name];
            NSString *small_file = [[folder stringByAppendingPathComponent:@"small"] stringByAppendingPathComponent:name];
            if (!vlad_write(whole, image_file) || !vlad_write(small, small_file)) {
                [NSFileManager.defaultManager removeItemAtPath:image_file error:nil];
                [NSFileManager.defaultManager removeItemAtPath:small_file error:nil];
                fprintf(stderr, "vlad: could not save an image\n");
                dispatch_async(dispatch_get_main_queue(), ^{
                    vlad_tell(VLAD_UNSAVED, 0, 0);
                    if (clip.over) clip.over(NO);
                });
                return;
            }
            uint64_t hash = 14695981039346656037ull;
            const uint8_t *bytes = data.bytes;
            for (size_t i = 0; i < data.length; i++) hash = (hash ^ bytes[i]) * 1099511628211ull;
            clip.print = hash;
            clip.bytes = whole.length + small.length;
            clip.wide = w;
            clip.high = h;
            dispatch_async(dispatch_get_main_queue(), ^{
                vlad_deliver(clip);
                if (clip.over) clip.over(YES);
            });
        }
    });
}

// "from" is the app the copy is taken to come from.
static void vlad_grab_from(NSRunningApplication *from) {
    NSPasteboard *board = vlad_board();
    if (board.changeCount == vlad_seen) return;
    vlad_seen = board.changeCount;
    if (vlad_paused) return;
    // An ignored app's copy is not even looked at.
    NSString *bundle = from.bundleIdentifier ?: @"";
    if ([vlad_ignored containsObject:bundle]) return;
    // What password managers and the like mark as private is not even read.
    NSArray *private = @[
        @"org.nspasteboard.ConcealedType", @"org.nspasteboard.TransientType", @"org.nspasteboard.AutoGeneratedType",
        @"com.agilebits.onepassword", @"com.typeit4me.clipping", @"de.petermaurer.TransientPasteboardType",
    ];
    NSArray<NSPasteboardType> *types = board.types;
    if ([types firstObjectCommonWithArray:private]) return;

    VladClip *clip = [VladClip new];
    clip.stamp = vlad_stamp();
    clip.app = from.localizedName ?: @"";
    clip.bundle = bundle;

    NSArray<NSURL *> *files = [board readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    if (files.count) {
        NSURL *only = files.count == 1 ? files.firstObject.filePathURL : nil;
        UTType *type;
        [only getResourceValue:&type forKey:NSURLContentTypeKey error:nil];
        if (only && [type conformsToType:UTTypeImage] && ![type conformsToType:UTTypeSVG]) {
            clip.kind = IMAGE;
            vlad_save_image(clip, ^{ return [NSData dataWithContentsOfURL:only]; });
            return;
        }
        NSMutableArray *paths = [NSMutableArray array];
        for (NSURL *each in files) {
            NSString *path = each.filePathURL.path;
            if (path) [paths addObject:path];
        }
        clip.kind = FILES;
        clip.text = [[paths componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        if (clip.text.length) vlad_deliver(clip);
        return;
    }

    NSString *text = [board stringForType:NSPasteboardTypeString];
    NSString *bare = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSPasteboardType picture = [board availableTypeFromArray:@[
        NSPasteboardTypePNG, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, NSPasteboardTypeTIFF,
    ]];
    // Spreadsheets add a picture of the text, and browsers the address of a
    // picture: the text wins in the first case only.
    BOOL address = [bare rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound
        && ([bare hasPrefix:@"http"] || [bare hasPrefix:@"data:"] || [bare hasPrefix:@"file:"]);
    if (picture && (!bare.length || address)) {
        NSData *data = [board dataForType:picture];
        if (data) {
            clip.kind = IMAGE;
            vlad_save_image(clip, ^{ return data; });
            return;
        }
    }
    if (!bare.length) return;
    clip.kind = TEXT;
    clip.text = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (clip.text.length) vlad_deliver(clip);
}

static void vlad_grab(void) { vlad_grab_from(NSWorkspace.sharedWorkspace.frontmostApplication); }

// Starts looking for copies. Returns the descriptor that becomes readable when
// there is one: nobody has to wake up to find nothing.
int32_t vlad_watch(void) {
    if (vlad_pipe[0] >= 0) return vlad_pipe[0];
    if (pipe(vlad_pipe)) return -1;
    for (int i = 0; i < 2; i++) {
        fcntl(vlad_pipe[i], F_SETFL, O_NONBLOCK);
        fcntl(vlad_pipe[i], F_SETFD, FD_CLOEXEC);
    }
    vlad_ready = [NSMutableArray array];
    // There is no notification for this: asking for a counter is all there is.
    NSTimer *look = [NSTimer timerWithTimeInterval:0.4 repeats:YES block:^(NSTimer *t) {
        (void)t;
        @autoreleasepool { vlad_grab(); }
    }];
    look.tolerance = 0.1;
    [NSRunLoop.mainRunLoop addTimer:look forMode:NSRunLoopCommonModes];
    // Copied and switched away at once: it belongs to the app just left, not to
    // the one in front by the next look.
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidDeactivateApplicationNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            @autoreleasepool { vlad_grab_from(note.userInfo[NSWorkspaceApplicationKey]); }
        }];
    // A screen unplugged or with another resolution: the island has to find its
    // place again, and nothing else would tell Blood.
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { vlad_tell(VLAD_NEAR, 3, 0); }];
    vlad_grab();
    return vlad_pipe[0];
}

uint64_t vlad_pause(uint64_t on) {
    // Whatever was copied while paused and not looked at yet is looked at now,
    // or listening again would take it.
    if (!on && vlad_paused) {
        @autoreleasepool { vlad_grab(); }
    }
    vlad_paused = on != 0;
    return 1;
}

// Takes the next copy. info: kind, bytes of text or of its files, pixels wide
// and high, stamp, hash, and bytes of what goes to app: the app's name, a tab
// and its bundle.
uint64_t vlad_next(uint64_t *info, size_t n, uint8_t *app, size_t cap) {
    char spent[64];
    while (vlad_pipe[0] >= 0 && read(vlad_pipe[0], spent, sizeof spent) > 0) {}
    vlad_current = vlad_ready.firstObject;
    if (!vlad_current || !info || n < 7) return 0;
    [vlad_ready removeObjectAtIndex:0];
    VladClip *c = vlad_current;
    info[0] = c.kind;
    info[1] = c.kind == IMAGE ? c.bytes : c.text.length;
    info[2] = c.wide;
    info[3] = c.high;
    info[4] = c.stamp;
    info[5] = c.print;
    NSString *name = [c.app ?: @"" stringByReplacingOccurrencesOfString:@"\t" withString:@" "];
    NSString *who = [NSString stringWithFormat:@"%@\t%@", name, c.bundle ?: @""];
    info[6] = vlad_copy_out([who dataUsingEncoding:NSUTF8StringEncoding], app, cap);
    return 1;
}

// The text of the copy last taken.
uint64_t vlad_text(uint8_t *out, size_t cap) { return vlad_copy_out(vlad_current.text, out, cap); }

// An image goes on the clipboard as what it is. Not every app takes a JPEG from
// there, but they all take a file: it goes with one, as when it is dragged.
static BOOL vlad_put_picture(NSPasteboard *board, NSData *data, uint64_t stamp) {
    NSString *kind = vlad_picture_kind(data) ?: @"png";
    NSPasteboardItem *item = [kind isEqualToString:@"png"] ? nil : vlad_shot_item(data, stamp);
    [board clearContents];
    return item ? [board writeObjects:@[item]] : [board setData:data forType:vlad_picture_type(kind)];
}

// Puts something back on the clipboard: text, the path of an image, or paths.
uint64_t vlad_put(uint64_t kind, const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *s = vlad_string(text, n);
        NSPasteboard *board = vlad_board();
        BOOL done = NO;
        if (kind == IMAGE) {
            NSData *data = [NSData dataWithContentsOfFile:s];
            if (!data) return 0;
            done = vlad_put_picture(board, data, strtoull(s.lastPathComponent.UTF8String, NULL, 10));
        } else if (kind == FILES) {
            NSMutableArray *urls = [NSMutableArray array];
            // A name with a line break leaves empty pieces, which are no path. What
            // was moved or deleted since would be pasted as nothing.
            for (NSString *path in [s componentsSeparatedByString:@"\n"]) {
                if (path.length && [NSFileManager.defaultManager fileExistsAtPath:path]) [urls addObject:[NSURL fileURLWithPath:path]];
            }
            if (!urls.count) return 0;
            [board clearContents];
            done = [board writeObjects:urls];
        } else {
            [board clearContents];
            done = [board setString:s forType:NSPasteboardTypeString];
        }
        // This copy is ours: it is already in the history.
        vlad_seen = board.changeCount;
        return done;
    }
}

// A paragraph is typeset in pieces of at most this: CoreText gets very slow with
// a long one, such as a minified file.
enum { PIECE = 1200 };

// Breaks text into at most half of cap lines, as pairs of byte offsets. Says how
// many lines, and whether there is more.
static size_t vlad_break(const uint8_t *text, size_t n, float width, float size, uint64_t mono, uint32_t *out, size_t cap,
                         BOOL *more) {
    *more = NO;
    @autoreleasepool {
        NSString *s = vlad_string(text, n);
        if (!s.length || !out) return 0;
        NSFont *font = mono ? [NSFont monospacedSystemFontOfSize:size weight:NSFontWeightRegular] : [NSFont systemFontOfSize:size];
        NSDictionary *face = @{NSFontAttributeName: font};
        NSCharacterSet *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
        CFIndex at = 0, end = (CFIndex)s.length;
        // NSString drops a byte order mark at the start; the offsets are of the
        // bytes given, or they would fall inside a character.
        size_t lines = 0, bytes = n - [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        while (at < end && lines < cap / 2) {
            // Up to the end of the paragraph, or a piece of a long one.
            NSUInteger stop = MIN((NSUInteger)(at + PIECE), (NSUInteger)end);
            NSRange newline = [s rangeOfString:@"\n" options:NSLiteralSearch range:NSMakeRange(at, stop - at)];
            BOOL whole = newline.length || stop == (NSUInteger)end;
            if (newline.length) stop = NSMaxRange(newline);
            else if (!whole) stop = [s rangeOfComposedCharacterSequenceAtIndex:stop].location;
            NSString *piece = [s substringWithRange:NSMakeRange(at, stop - at)];
            NSAttributedString *styled = [[NSAttributedString alloc] initWithString:piece attributes:face];
            CTTypesetterRef setter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)styled);
            CFIndex in = 0, most = (CFIndex)piece.length;
            while (in < most && lines < cap / 2) {
                CFIndex count = CTTypesetterSuggestLineBreak(setter, in, width);
                if (count <= 0) break;
                // The last line of a cut piece may go on: it starts the next one.
                if (!whole && in > 0 && in + count >= most) break;
                NSUInteger last = in + count;
                while (last > (NSUInteger)in && [blank characterIsMember:[piece characterAtIndex:last - 1]]) last--;
                size_t shown = [[piece substringWithRange:NSMakeRange(in, last - in)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
                out[lines * 2] = (uint32_t)bytes;
                out[lines * 2 + 1] = (uint32_t)(bytes + shown);
                bytes += [[piece substringWithRange:NSMakeRange(in, count)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
                lines++;
                in += count;
            }
            CFRelease(setter);
            if (!in) break;
            at += in;
        }
        *more = at < end;
        return lines;
    }
}

// The lines of a card: how many, plus 1000 if there is more.
uint64_t vlad_wrap(const uint8_t *text, size_t n, float width, float size, uint64_t mono, uint32_t *out, size_t cap) {
    BOOL more;
    size_t lines = vlad_break(text, n, width, size, mono, out, cap, &more);
    return lines + (more ? 1000 : 0);
}

// The lines of a whole text, for the preview: twice how many, plus one if there
// is more.
uint64_t vlad_flow(const uint8_t *text, size_t n, float width, float size, uint64_t mono, uint32_t *out, size_t cap) {
    BOOL more;
    size_t lines = vlad_break(text, n, width, size, mono, out, cap, &more);
    return lines * 2 + (more ? 1 : 0);
}

// How wide an image file is, in pixels, without reading it all.
static uint64_t vlad_pixels(NSString *file) {
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:file];
        CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (!from) return 0;
        NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, 0, NULL));
        CFRelease(from);
        return [about[(id)kCGImagePropertyPixelWidth] unsignedLongLongValue];
    }
}

// An image at exactly w by h pixels, as straight RGBA. It fills the space and is
// cut to fit, unless it is smaller: then it sits in the middle at its own size.
static BOOL vlad_thumb(NSString *file, uint64_t w, uint64_t h, float scale, uint8_t *out) {
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:file];
        CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        CGImageRef image = from ? CGImageSourceCreateImageAtIndex(from, 0, NULL) : NULL;
        if (from) CFRelease(from);
        if (!image) return 0;
        memset(out, 0, w * h * 4);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef to = CGBitmapContextCreate(out, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(space);
        if (to) {
            CGFloat iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
            CGFloat grow = MAX(w / iw, h / ih);
            // Never blown up past one point per pixel.
            if (grow > scale) grow = MIN(MIN(w / iw, h / ih), scale);
            iw *= grow;
            ih *= grow;
            CGContextSetInterpolationQuality(to, kCGInterpolationHigh);
            CGContextDrawImage(to, CGRectMake(round((w - iw) / 2), round((h - ih) / 2), iw, ih), image);
            CGContextRelease(to);
            for (size_t i = 0; i < w * h * 4; i += 4) {
                unsigned a = out[i + 3];
                if (a == 0 || a == 255) continue;
                for (int c = 0; c < 3; c++) out[i + c] = (uint8_t)MIN(255u, (out[i + c] * 255u + a / 2) / a);
            }
        }
        CGImageRelease(image);
        return to != NULL;
    }
}

// The images that are ready, by what they were asked for, the oldest first; and
// those on their way. Only for the main thread.
static NSMutableDictionary<NSString *, id> *vlad_thumbs;
static NSMutableArray<NSString *> *vlad_thumbs_in;
static NSMutableSet<NSString *> *vlad_thumbs_coming;

static NSString *vlad_thumb_key(NSString *small, uint64_t w, uint64_t h, float scale) {
    return [NSString stringWithFormat:@"%llu %llu %g %@", w, h, scale, small];
}

// Asks for an image at exactly w by h pixels: 1 if it is ready to be taken, 2 if
// it is on its way, and then Blood is woken up when it arrives, and 0 if it cannot
// be made. Reading one takes longer than a frame lasts, so it is done elsewhere.
// The small copy serves if it is at least this wide ("needed"): it is quicker.
uint64_t vlad_thumb_ask(const uint8_t *small, size_t n, const uint8_t *whole, size_t m, uint64_t needed, uint64_t w, uint64_t h, float scale) {
    // More than this were asked for and left behind.
    enum { KEPT = 6 };
    if (!w || !h) return 0;
    @autoreleasepool {
        static dispatch_queue_t reader;
        if (!reader) {
            reader = dispatch_queue_create("com.chrsx3.vlad.thumbs",
                dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_CONCURRENT, QOS_CLASS_USER_INITIATED, 0));
            vlad_thumbs = [NSMutableDictionary dictionary];
            vlad_thumbs_in = [NSMutableArray array];
            vlad_thumbs_coming = [NSMutableSet set];
        }
        NSString *quick = vlad_string(small, n), *all = vlad_string(whole, m), *key = vlad_thumb_key(quick, w, h, scale);
        id ready = vlad_thumbs[key];
        if (ready == NSNull.null) {
            [vlad_thumbs removeObjectForKey:key];
            [vlad_thumbs_in removeObject:key];
            return 0;
        }
        if (ready) return 1;
        if ([vlad_thumbs_coming containsObject:key]) return 2;
        [vlad_thumbs_coming addObject:key];
        dispatch_async(reader, ^{
            @autoreleasepool {
                NSMutableData *rgba = [NSMutableData dataWithLength:w * h * 4];
                BOOL done = rgba && vlad_thumb(vlad_pixels(quick) < needed ? all : quick, w, h, scale, rgba.mutableBytes);
                dispatch_async(dispatch_get_main_queue(), ^{
                    [vlad_thumbs_coming removeObject:key];
                    vlad_thumbs[key] = done ? rgba : NSNull.null;
                    [vlad_thumbs_in addObject:key];
                    while (vlad_thumbs_in.count > KEPT) {
                        [vlad_thumbs removeObjectForKey:vlad_thumbs_in[0]];
                        [vlad_thumbs_in removeObjectAtIndex:0];
                    }
                    // While something moves it looks at every frame.
                    if (!vlad_beating()) vlad_poke();
                });
            }
        });
        return 2;
    }
}

// The pixels of one that is ready, as straight RGBA, which is then let go of.
uint64_t vlad_thumb_take(const uint8_t *small, size_t n, uint64_t w, uint64_t h, float scale, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSString *key = vlad_thumb_key(vlad_string(small, n), w, h, scale);
        NSData *ready = vlad_thumbs[key];
        if (![ready isKindOfClass:NSData.class] || !out || cap < ready.length) return 0;
        memcpy(out, ready.bytes, ready.length);
        [vlad_thumbs removeObjectForKey:key];
        [vlad_thumbs_in removeObject:key];
        return 1;
    }
}

// The panel closed: nobody will take those that are left.
uint64_t vlad_thumb_forget(void) {
    [vlad_thumbs removeAllObjects];
    [vlad_thumbs_in removeAllObjects];
    return 1;
}

// Wakes Blood: there is news besides the copies. See vlad_heard.
void vlad_poke(void) {
    char one = 1;
    if (vlad_pipe[1] >= 0) (void)write(vlad_pipe[1], &one, 1);
}

// How many times the clipboard has changed.
NSInteger vlad_changes(void) { return vlad_board().changeCount; }

// An image that is already in the history goes back on the clipboard.
BOOL vlad_put_png(NSData *png) {
    NSPasteboard *board = vlad_board();
    BOOL done = vlad_put_picture(board, png, vlad_now());
    vlad_seen = board.changeCount;
    return done;
}

static uint64_t vlad_keep_png(NSData *png, NSString *app, NSString *bundle, void (^over)(BOOL saved)) {
    uint64_t stamp = vlad_stamp();
    if (vlad_paused || !vlad_ready) {
        if (over) over(YES);
        return stamp;
    }
    VladClip *clip = [VladClip new];
    clip.kind = IMAGE;
    clip.stamp = stamp;
    clip.app = app;
    clip.bundle = bundle;
    clip.over = over;
    vlad_save_image(clip, ^{ return png; });
    return stamp;
}

// A picture of the screen: it goes to the clipboard and, unless saving is
// paused, to the history, whatever app is in front.
uint64_t vlad_keep_shot(NSData *png) {
    vlad_put_png(png);
    return vlad_keep_png(png, vlad_say(@"Screenshot", @"Captura de pantalla"), @"com.apple.screenshot.launcher", nil);
}

// The same for one that was drawn on: 0 if the clipboard does not take it. "over"
// says whether it is in the history as well.
uint64_t vlad_keep_marked(NSData *png, void (^over)(BOOL saved)) { return vlad_put_png(png) ? vlad_keep_png(png, @"Vlad", @"", over) : 0; }

NSString *vlad_shot_name(uint64_t stamp) {
    NSDateFormatter *how = [NSDateFormatter new];
    how.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    how.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    how.dateFormat = @"yyyy-MM-dd HH.mm";
    return [NSString stringWithFormat:@"%@ %@.png", vlad_say(@"Image", @"Imagen"), [how stringFromDate:[NSDate dateWithTimeIntervalSince1970:stamp / 1000.0]]];
}

// In the place and with the name its card would give it (see "named_path" in
// keeper.blood): so it goes with the copy when that is deleted.
NSString *vlad_shot_file(NSData *png, uint64_t stamp) {
    if (!vlad_folder || !png.length) return nil;
    NSString *folder = [vlad_folder stringByAppendingPathComponent:[NSString stringWithFormat:@"arrastre/%llu", stamp]], *file = [folder stringByAppendingPathComponent:vlad_picture_named(vlad_shot_name(stamp), png)];
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:nil];
    return [png writeToFile:file atomically:YES] ? file : nil;
}

NSPasteboardItem *vlad_shot_item(NSData *png, uint64_t stamp) {
    NSString *file = vlad_shot_file(png, stamp);
    if (!file) return nil;
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setString:[NSURL fileURLWithPath:file].absoluteString forType:NSPasteboardTypeFileURL];
    [item setData:png forType:vlad_picture_type(vlad_picture_kind(png))];
    return item;
}

void vlad_keep_picture(NSData *data, NSInteger asked) {
    NSPasteboard *board = vlad_board();
    uint64_t stamp = vlad_stamp();
    if (board.changeCount == asked) {
        vlad_put_picture(board, data, stamp);
        vlad_seen = board.changeCount;
    }
    if (vlad_paused || !vlad_ready) return;
    VladClip *clip = [VladClip new];
    clip.kind = IMAGE;
    clip.stamp = stamp;
    clip.app = @"Vlad";
    clip.made = YES;
    vlad_save_image(clip, ^{ return data; });
}

// Text that Vlad itself made: it goes to the clipboard and, unless saving is
// paused, to the history. It took a while: something copied since it was asked
// for is not written over.
void vlad_keep_text(NSString *text, NSInteger asked) {
    NSPasteboard *board = vlad_board();
    if (board.changeCount == asked) {
        [board clearContents];
        [board setString:text forType:NSPasteboardTypeString];
        vlad_seen = board.changeCount;
    }
    if (vlad_paused || !vlad_ready) return;
    VladClip *clip = [VladClip new];
    clip.kind = TEXT;
    clip.stamp = vlad_stamp();
    clip.app = @"Vlad";
    clip.text = [text dataUsingEncoding:NSUTF8StringEncoding];
    vlad_deliver(clip);
}

// Whether Command is held down right now: the cards show their numbers.
uint64_t vlad_cmd(void) { return ([NSEvent modifierFlags] & NSEventModifierFlagCommand) != 0; }

// The panel takes the keyboard only when asked: by the shortcut or a click on
// the search. Returns 2 if it had it and a click elsewhere took it away.
uint64_t vlad_keys(uint64_t on) {
    static BOOL typing, had;
    NSPanel *panel = vlad_panel();
    if (typing == (on != 0)) {
        if (!typing) return 1;
        // Lent for a moment, to choose what goes in a picture or to the card of
        // what was lifted from one.
        if (panel.isKeyWindow || vlad_picking() || vlad_lifting()) {
            had = YES;
            return 1;
        }
        return had ? 2 : 0;
    }
    typing = on != 0;
    had = NO;
    if (![panel respondsToSelector:NSSelectorFromString(@"setAllowsKey:")]) return 0;
    [panel setValue:@(typing) forKey:@"allowsKey"];
    if (typing) {
        [panel makeKeyWindow];
        for (NSView *view in panel.contentView.subviews) {
            if ([view.layer isKindOfClass:NSClassFromString(@"CAMetalLayer")]) [panel makeFirstResponder:view];
        }
        had = panel.isKeyWindow;
        return had;
    }
    // Out and back in one go: the app in front gets the keyboard back.
    if (panel.isKeyWindow) {
        [panel orderOut:nil];
        [panel orderFrontRegardless];
    }
    return 1;
}
