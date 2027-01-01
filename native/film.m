// A video or a moving picture of the panel beside the list of the launcher, over
// its still one: see "feed_film" in beside.blood. It goes round and round without
// a sound, and is let go of with its row. To hear it or see it large there is
// Quick Look. Of an image with a single frame there is nothing to do here.
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <sys/stat.h>

#import "vlad.h"

// The corners of the still picture ("beside_picture"), and how it takes its place.
static const CGFloat FILM_ROUND = 8;
static const double FILM_FADE = 0.18;
// A frame that says it lasts less than this lasts what browsers give it.
static const double FILM_LEAST = 0.011, FILM_GIVEN = 0.1;

@interface VladFilm : NSView
@property (copy) NSString *path;
@property (strong) AVPlayer *player;
@property (strong) CALayer *picture;
// Read from the thread that draws the frames of an image.
@property (atomic) BOOL over, runs, moves;
@end

@implementation VladFilm {
    BOOL _watching;
    id _ended;
}

// Presses are for what is under it.
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (BOOL)isAccessibilityElement { return NO; }

- (instancetype)initWithPath:(NSString *)path {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _path = [path copy];
    self.wantsLayer = YES;
    self.layer.cornerRadius = FILM_ROUND;
    self.layer.masksToBounds = YES;
    return self;
}

- (void)layout {
    [super layout];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.picture.frame = self.bounds;
    [CATransaction commit];
}

// Unseen until it has something to show: the still one stays under it.
- (void)hang:(CALayer *)picture {
    self.picture = picture;
    picture.frame = self.bounds;
    picture.opacity = 0;
    picture.contentsScale = self.window.backingScaleFactor;
    [self.layer addSublayer:picture];
}

- (void)appear {
    if (self.moves) return;
    self.moves = YES;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0;
    fade.toValue = @1;
    fade.duration = FILM_FADE;
    self.picture.opacity = 1;
    [self.picture addAnimation:fade forKey:@"fade"];
}

// ---- a video ----

- (void)play {
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:self.path]];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    player.muted = YES;
    player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    player.preventsDisplaySleepDuringVideoPlayback = NO;
    player.allowsExternalPlayback = NO;
    self.player = player;
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [self hang:layer];
    __weak AVPlayer *again = player;
    _ended = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:item
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [again seekToTime:kCMTimeZero]; }];
    [item addObserver:self forKeyPath:@"status" options:0 context:NULL];
    [layer addObserver:self forKeyPath:@"readyForDisplay" options:0 context:NULL];
    _watching = YES;
}

- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)of change:(NSDictionary *)change context:(void *)context {
    __weak VladFilm *weak = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [weak news]; });
}

- (void)news {
    if (self.over || !_watching) return;
    AVPlayerItem *item = self.player.currentItem;
    if (item.status != AVPlayerItemStatusReadyToPlay) return;
    // Muted it would still open the way to the speakers.
    for (AVPlayerItemTrack *track in item.tracks) if ([track.assetTrack.mediaType isEqualToString:AVMediaTypeAudio]) track.enabled = NO;
    if (self.runs && self.player.rate == 0) [self.player play];
    if (((AVPlayerLayer *)self.picture).readyForDisplay) [self appear];
}

// ---- a moving picture ----

// How long a frame lasts, zero if that image does not move.
static double film_lasts(CGImageSourceRef from, size_t i) {
    NSDictionary *all = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, i, NULL));
    NSArray<NSArray<NSString *> *> *kinds = @[
        @[(id)kCGImagePropertyGIFDictionary, (id)kCGImagePropertyGIFUnclampedDelayTime, (id)kCGImagePropertyGIFDelayTime],
        @[(id)kCGImagePropertyWebPDictionary, (id)kCGImagePropertyWebPUnclampedDelayTime, (id)kCGImagePropertyWebPDelayTime],
        @[(id)kCGImagePropertyPNGDictionary, (id)kCGImagePropertyAPNGUnclampedDelayTime, (id)kCGImagePropertyAPNGDelayTime],
    ];
    for (NSArray<NSString *> *kind in kinds) {
        NSDictionary *said = all[kind[0]];
        NSNumber *lasts = said[kind[1]] ?: said[kind[2]];
        if (lasts) return lasts.doubleValue < FILM_LEAST ? FILM_GIVEN : lasts.doubleValue;
    }
    return 0;
}

// Draws the frame "i" away from the main thread and, once it is its turn, the
// next one. Only one is ever held.
static void film_frame(__weak VladFilm *weak, dispatch_queue_t queue, id source, size_t i, size_t count, NSDictionary *how) {
    @autoreleasepool {
        VladFilm *film = weak;
        if (!film || film.over) return;
        CGImageSourceRef from = (__bridge CGImageSourceRef)source;
        CFTimeInterval began = CACurrentMediaTime();
        double lasts = FILM_GIVEN;
        // Out of sight it waits where it is.
        if (film.runs) {
            lasts = film_lasts(from, i) ?: FILM_GIVEN;
            id image = CFBridgingRelease(CGImageSourceCreateThumbnailAtIndex(from, i, (__bridge CFDictionaryRef)how));
            if (image) dispatch_async(dispatch_get_main_queue(), ^{
                VladFilm *on = weak;
                if (!on || on.over) return;
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                on.picture.contents = image;
                [CATransaction commit];
                [on appear];
            });
            i = (i + 1) % count;
        }
        double left = MAX(lasts - (CACurrentMediaTime() - began), 0.001);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(left * NSEC_PER_SEC)), queue, ^{ film_frame(weak, queue, source, i, count, how); });
    }
}

// ---- which one it is ----

- (void)startWithSide:(CGFloat)side {
    NSString *path = self.path;
    __weak VladFilm *weak = self;
    dispatch_queue_t queue = dispatch_queue_create("vlad.film", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    dispatch_async(queue, ^{
        @autoreleasepool {
            struct stat at;
            // The same that get a thumbnail, and no other: see beside.m.
            if (stat(path.fileSystemRepresentation, &at) || !S_ISREG(at.st_mode) || !vlad_beside_reads(path, at.st_flags)) return;
            UTType *type = [UTType typeWithFilenameExtension:path.pathExtension];
            if ([type conformsToType:UTTypeMovie]) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    VladFilm *film = weak;
                    if (film && !film.over) [film play];
                });
                return;
            }
            if (![type conformsToType:UTTypeGIF] && ![type conformsToType:UTTypePNG] && ![type conformsToType:UTTypeWebP]) return;
            id source = CFBridgingRelease(CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL));
            size_t count = source ? CGImageSourceGetCount((__bridge CGImageSourceRef)source) : 0;
            if (count < 2 || film_lasts((__bridge CGImageSourceRef)source, 0) <= 0) return;
            NSDictionary *how = @{
                (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceShouldCacheImmediately: @YES,
                (id)kCGImageSourceCreateThumbnailWithTransform: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(MAX(side, 1)),
            };
            dispatch_async(dispatch_get_main_queue(), ^{
                VladFilm *film = weak;
                if (!film || film.over) return;
                [film hang:[CALayer layer]];
                dispatch_async(queue, ^{ film_frame(weak, queue, source, 0, count, how); });
            });
        }
    });
}

- (void)show:(BOOL)on {
    if (self.runs == on) return;
    self.runs = on;
    self.hidden = !on;
    if (!on) [self.player pause];
    else if (self.player.currentItem.status == AVPlayerItemStatusReadyToPlay) [self.player play];
}

- (void)end {
    self.over = YES;
    self.runs = NO;
    [self.player pause];
    if (_watching) {
        _watching = NO;
        [self.player.currentItem removeObserver:self forKeyPath:@"status"];
        [self.picture removeObserver:self forKeyPath:@"readyForDisplay"];
        [NSNotificationCenter.defaultCenter removeObserver:_ended];
        ((AVPlayerLayer *)self.picture).player = nil;
    }
    self.player = nil;
    [self removeFromSuperview];
}
@end

// The one on show. Only for the main thread.
static VladFilm *film_now;

// 0 nothing, 1 it waits or does not move, 2 it moves.
uint64_t vlad_film_state(void) { return !film_now ? 0 : film_now.moves && film_now.runs ? 2 : 1; }

// Where it goes in "root", counting from its top left.
uint64_t vlad_film_in(NSView *root, NSString *path, const float *at, BOOL show) {
    if (!path.length || !root) {
        [film_now end];
        film_now = nil;
        return path.length == 0;
    }
    BOOL fresh = ![film_now.path isEqualToString:path];
    if (fresh) {
        [film_now end];
        film_now = nil;
        // Nothing is opened before it can be seen.
        if (!show) return 1;
        film_now = [[VladFilm alloc] initWithPath:path];
    }
    if (show) {
        NSRect r = NSMakeRect(at[0], NSHeight(root.bounds) - at[1] - at[3], at[2], at[3]);
        if (!NSEqualRects(film_now.frame, r)) film_now.frame = r;
        if (film_now.superview != root) [root addSubview:film_now positioned:NSWindowAbove relativeTo:nil];
    }
    [film_now show:show];
    if (fresh) [film_now startWithSide:MAX(at[2], at[3]) * (root.window.backingScaleFactor ?: 1)];
    return 1;
}

// What moves over the picture of the panel, asked on every turn: no path and it
// is let go of. at: x, y, width and height from the top left of the window. Not
// shown, it waits where it was.
uint64_t vlad_film(const uint8_t *path, size_t n, const float *at, size_t cap, uint64_t show) {
    if (!n && !film_now) return 1;
    if (n && (!at || cap < 4)) return 0;
    @autoreleasepool { return vlad_film_in(vlad_panel().contentView, n ? vlad_string(path, n) : @"", at, show != 0); }
}
