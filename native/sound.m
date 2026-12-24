// The sounds: those of the tour (its music, and what is heard when the ink
// moves) and, further down, the everyday ones. They come with the app, in
// "sounds"; without them, or with nowhere to play them, everything goes on in
// silence.
//
// To start a sound takes longer than to paint a picture of the water: all of it
// is done in a queue of its own, one thing after another.
#import "vlad.h"
#import <AVFoundation/AVFoundation.h>

// What macOS 27 has instead is not in 26.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// Under what is usual: nobody asked for it, and it comes all at once.
static const float LOUD = 0.7;
// The music, in seconds: where it starts to be music, after its first hit, and
// where it goes back to at its end. The file is cut so that it is not heard.
static const double COMES_IN = 3.2, AGAIN = 19.2;
enum { HANDS = 8 };

static dispatch_queue_t sound_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("vlad.sound", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0)); });
    return queue;
}

@interface VladSounds : NSObject
@property (nonatomic) BOOL muted;
@end
@implementation VladSounds {
    AVAudioEngine *_engine;
    AVAudioPlayerNode *_music, *_hands[HANDS];
    AVAudioPCMBuffer *_song;
    NSMutableDictionary<NSString *, AVAudioPCMBuffer *> *_all;
    dispatch_source_t _fade;
    id _moved;
    int _hand;
    BOOL _playing;
}

+ (NSURL *)folder { return [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"sounds"]; }

+ (AVAudioPCMBuffer *)read:(NSString *)name from:(NSURL *)folder {
    AVAudioFile *file = [[AVAudioFile alloc] initForReading:[folder URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"m4a"]] error:nil];
    if (!file.length) return nil;
    AVAudioPCMBuffer *all = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:(AVAudioFrameCount)file.length];
    return [file readIntoBuffer:all error:nil] ? all : nil;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _all = [NSMutableDictionary dictionary];
    for (NSString *name in vlad_sound_names()) {
        AVAudioPCMBuffer *all = [VladSounds read:name from:VladSounds.folder];
        if (!all) return nil;
        _all[name] = all;
    }
    _song = _all[@"music"];
    _engine = [AVAudioEngine new];
    _music = [AVAudioPlayerNode new];
    [self join:_music];
    for (int i = 0; i < HANDS; i++) [self join:_hands[i] = [AVAudioPlayerNode new]];
    _engine.mainMixerNode.outputVolume = LOUD;
    if (![_engine startAndReturnError:nil]) return nil;
    // Headphones that come or go stop it all: the music goes on where it can.
    __weak VladSounds *me = self;
    _moved = [NSNotificationCenter.defaultCenter addObserverForName:AVAudioEngineConfigurationChangeNotification object:_engine
        queue:nil usingBlock:^(NSNotification *note) { dispatch_async(sound_queue(), ^{ [me again]; }); }];
    return self;
}
- (void)dealloc {
    if (_moved) [NSNotificationCenter.defaultCenter removeObserver:_moved];
    if (_fade) dispatch_source_cancel(_fade);
    [_engine stop];
}

- (void)join:(AVAudioPlayerNode *)node {
    [_engine attachNode:node];
    [_engine connect:node to:_engine.mainMixerNode format:_song.format];
}

// It throws if what it plays on went away just now.
- (void)start:(AVAudioPlayerNode *)node {
    @try { [node play]; } @catch (NSException *gone) {}
}

- (void)again {
    if (!_engine || ![_engine startAndReturnError:nil] || !_playing) return;
    [_music stop];
    [self loop];
    [self start:_music];
}

// A part of the song, from a second of it to its end.
- (AVAudioPCMBuffer *)from:(double)second {
    double rate = _song.format.sampleRate;
    AVAudioFrameCount skip = MIN(_song.frameLength - 1, (AVAudioFrameCount)(second * rate)), many = _song.frameLength - skip;
    AVAudioPCMBuffer *part = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_song.format frameCapacity:many];
    part.frameLength = many;
    for (AVAudioChannelCount c = 0; c < _song.format.channelCount; c++) memcpy(part.floatChannelData[c], _song.floatChannelData[c] + skip, many * sizeof(float));
    return part;
}
- (void)loop { [_music scheduleBuffer:[self from:AGAIN] atTime:nil options:AVAudioPlayerNodeBufferLoops completionHandler:nil]; }

- (void)song:(BOOL)whole {
    if (!_engine.running) return;
    [_music stop];
    _playing = YES;
    // Without its first hit it comes in little by little.
    _music.volume = whole ? 0.32 : 0;
    [_music scheduleBuffer:whole ? _song : [self from:COMES_IN] completionHandler:nil];
    [self loop];
    [self start:_music];
    if (!whole) [self fade:@[_music] to:0.32 in:1.2];
}

- (void)play:(NSString *)name loud:(float)loud {
    AVAudioPCMBuffer *what = _all[name];
    if (!what || !_engine.running) return;
    AVAudioPlayerNode *hand = _hands[_hand];
    _hand = (_hand + 1) % HANDS;
    [hand stop];
    hand.volume = loud;
    [hand scheduleBuffer:what completionHandler:nil];
    [self start:hand];
}

- (void)fade:(NSArray<AVAudioPlayerNode *> *)nodes to:(float)to in:(double)seconds {
    if (_fade) dispatch_source_cancel(_fade);
    NSMutableArray *was = [NSMutableArray array];
    for (AVAudioPlayerNode *n in nodes) [was addObject:@(n.volume)];
    CFTimeInterval start = CACurrentMediaTime();
    dispatch_source_t fade = _fade = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, sound_queue());
    dispatch_source_set_timer(fade, DISPATCH_TIME_NOW, NSEC_PER_SEC / 60, NSEC_PER_MSEC);
    dispatch_source_set_event_handler(fade, ^{
        double k = MIN(1, (CACurrentMediaTime() - start) / seconds);
        for (NSUInteger i = 0; i < nodes.count; i++) nodes[i].volume = [was[i] floatValue] + (to - [was[i] floatValue]) * k;
        if (k >= 1) dispatch_source_cancel(fade);
    });
    dispatch_resume(fade);
}

// All of it goes quiet, but for one last sound.
- (void)leave:(double)seconds with:(NSString *)last {
    _playing = NO;
    NSMutableArray *quiet = [NSMutableArray arrayWithObject:_music];
    for (int i = 0; i < HANDS; i++) if (!last || i != _hand) [quiet addObject:_hands[i]];
    if (last) [self play:last loud:0.56];
    [self fade:quiet to:0 in:seconds];
}

- (void)setMuted:(BOOL)muted {
    _muted = muted;
    _engine.mainMixerNode.outputVolume = muted ? 0 : LOUD;
}
@end

// Only touched in its queue.
static VladSounds *sounds;
// And this, only out of it.
static BOOL sounds_muted;

NSArray<NSString *> *vlad_sound_names(void) { return @[@"music", @"wake", @"drop", @"drip", @"bead", @"open", @"close", @"glass", @"heart", @"home"]; }
BOOL vlad_sound_reads(NSString *name, NSString *folder, double *seconds) {
    AVAudioPCMBuffer *all = [VladSounds read:name from:[NSURL fileURLWithPath:folder]];
    if (seconds) *seconds = all ? all.frameLength / all.format.sampleRate : 0;
    return all && all.format.channelCount == 2 && all.format.sampleRate == 48000;
}

void vlad_sound_on(void) {
    BOOL muted = sounds_muted;
    dispatch_async(sound_queue(), ^{
        sounds = [VladSounds new];
        sounds.muted = muted;
    });
}
void vlad_sound(NSString *name, float loud) { dispatch_async(sound_queue(), ^{ [sounds play:name loud:loud]; }); }
void vlad_sound_song(BOOL whole) { dispatch_async(sound_queue(), ^{ [sounds song:whole]; }); }
void vlad_sound_mute(BOOL muted) {
    sounds_muted = muted;
    dispatch_async(sound_queue(), ^{ sounds.muted = muted; });
}
BOOL vlad_sound_muted(void) { return sounds_muted; }
void vlad_sound_off(double seconds, NSString *last) {
    dispatch_async(sound_queue(), ^{
        VladSounds *was = sounds;
        if (!was) return;
        sounds = nil;
        [was leave:seconds with:last];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds + 0.4) * NSEC_PER_SEC)), sound_queue(), ^{ (void)was; });
    });
}

// ---- the everyday sounds ----

// Drops of the tour. As loud to the ear, each is some 4 dB under the sounds of
// macOS itself, and that of a copy, the one that comes most often, some 7. Close
// is played from the middle: it swells to its end, and from its start it would
// be heard well after the island has gone.
static const struct { const char *file; float loud; double from; } RINGS[] = {
    [VLAD_CHIME_COPY] = {"drip", 0.16, 0}, [VLAD_CHIME_OPEN] = {"open", 0.32, 0}, [VLAD_CHIME_CLOSE] = {"close", 0.16, 0.45},
    [VLAD_CHIME_SHOT] = {"glass", 0.40, 0}, [VLAD_CHIME_FILE] = {"bead", 0.20, 0},
};
enum { RING_KINDS = sizeof RINGS / sizeof *RINGS };
// Two of the same are never closer than this, and this long after the last one
// ends the engine is let go: no device stays awake for them.
static const double APART = 0.15, LINGERS = 2;

// All of it only touched in the sound queue.
static AVAudioEngine *ring_engine;
static AVAudioPlayerNode *ring_hands[RING_KINDS];
// Read the first time each is needed, and kept while they are on.
static NSMutableDictionary<NSNumber *, AVAudioPCMBuffer *> *ring_read;
static CFTimeInterval ring_last[RING_KINDS], ring_until;
// The checks: where the files are, and nothing comes out.
static NSString *ring_folder;

static AVAudioPCMBuffer *ring_buffer(uint64_t what) {
    AVAudioPCMBuffer *all = ring_read[@(what)];
    if (all) return all;
    all = [VladSounds read:@(RINGS[what].file) from:ring_folder ? [NSURL fileURLWithPath:ring_folder] : VladSounds.folder];
    if (!all) return nil;
    AVAudioFrameCount skip = RINGS[what].from * all.format.sampleRate;
    if (skip && skip < all.frameLength) {
        AVAudioPCMBuffer *part = [[AVAudioPCMBuffer alloc] initWithPCMFormat:all.format frameCapacity:all.frameLength - skip];
        part.frameLength = all.frameLength - skip;
        // Coming in over 60 ms, or the cut would click.
        AVAudioFrameCount in = MIN(part.frameLength, (AVAudioFrameCount)(0.06 * all.format.sampleRate));
        for (AVAudioChannelCount c = 0; c < all.format.channelCount; c++) {
            memcpy(part.floatChannelData[c], all.floatChannelData[c] + skip, part.frameLength * sizeof(float));
            for (AVAudioFrameCount i = 0; i < in; i++) part.floatChannelData[c][i] *= (float)i / in;
        }
        all = part;
    }
    if (!ring_read) ring_read = [NSMutableDictionary dictionary];
    return ring_read[@(what)] = all;
}

static void ring_let_go(void) {
    [ring_engine stop];
    ring_engine = nil;
    for (int i = 0; i < RING_KINDS; i++) ring_hands[i] = nil;
}

// With no output device, silence.
static BOOL ring_start(AVAudioFormat *format) {
    @try {
        ring_engine = [AVAudioEngine new];
        if (ring_folder && ![ring_engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline format:format maximumFrameCount:4096 error:nil]) {
            ring_let_go();
            return NO;
        }
        for (int i = 0; i < RING_KINDS; i++) {
            [ring_engine attachNode:ring_hands[i] = [AVAudioPlayerNode new]];
            [ring_engine connect:ring_hands[i] to:ring_engine.mainMixerNode format:format];
        }
        if ([ring_engine startAndReturnError:nil]) return YES;
    } @catch (NSException *none) {}
    ring_let_go();
    return NO;
}

static void ring_play(uint64_t what) {
    if (what == VLAD_CHIME_OFF) {
        ring_let_go();
        ring_read = nil;
        memset(ring_last, 0, sizeof ring_last);
        return;
    }
    // Not over the tour.
    if (what >= RING_KINDS || sounds) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - ring_last[what] < APART) return;
    AVAudioPCMBuffer *buffer = ring_buffer(what);
    if (!buffer) return;
    // Stopped by a device that came or went: it starts anew on the one there is.
    if (ring_engine && !ring_engine.running) ring_let_go();
    if (!ring_engine && !ring_start(buffer.format)) return;
    // The newest wins; opening and closing also over each other.
    AVAudioPlayerNode *hand = ring_hands[what == VLAD_CHIME_CLOSE ? VLAD_CHIME_OPEN : what];
    @try {
        [hand stop];
        hand.volume = RINGS[what].loud;
        [hand scheduleBuffer:buffer completionHandler:nil];
        [hand play];
    } @catch (NSException *gone) {
        ring_let_go();
        return;
    }
    ring_last[what] = now;
    double lasts = buffer.frameLength / buffer.format.sampleRate + LINGERS;
    ring_until = MAX(ring_until, now + lasts);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(lasts * NSEC_PER_SEC)), sound_queue(), ^{
        if (CACurrentMediaTime() >= ring_until - 0.01) ring_let_go();
    });
}

uint64_t vlad_chime(uint64_t what) {
    dispatch_async(sound_queue(), ^{ ring_play(what); });
    return 1;
}

void vlad_chime_unseen(NSString *folder) {
    dispatch_sync(sound_queue(), ^{ ring_folder = [folder copy]; });
}

void vlad_chime_render(double seconds, double *peak, double *rms) {
    __block double most = 0, sum = 0, many = 0;
    dispatch_sync(sound_queue(), ^{
        if (!ring_folder || !ring_engine.running) return;
        AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:ring_engine.manualRenderingFormat frameCapacity:4096];
        double left = seconds * out.format.sampleRate;
        while (left >= 1) {
            if ([ring_engine renderOffline:(AVAudioFrameCount)MIN(left, 4096) toBuffer:out error:nil] != AVAudioEngineManualRenderingStatusSuccess || !out.frameLength) break;
            for (AVAudioChannelCount c = 0; c < out.format.channelCount; c++) {
                for (AVAudioFrameCount i = 0; i < out.frameLength; i++) {
                    double x = out.floatChannelData[c][i];
                    most = MAX(most, fabs(x));
                    sum += x * x;
                    many++;
                }
            }
            left -= out.frameLength;
        }
    });
    if (peak) *peak = most;
    if (rms) *rms = many ? sqrt(sum / many) : 0;
}

NSArray<NSString *> *vlad_chime_held(BOOL *engine) {
    NSMutableArray *files = [NSMutableArray array];
    __block BOOL there = NO;
    dispatch_sync(sound_queue(), ^{
        for (NSNumber *what in ring_read) [files addObject:@(RINGS[what.unsignedIntValue].file)];
        there = ring_engine != nil;
    });
    if (engine) *engine = there;
    return files;
}
