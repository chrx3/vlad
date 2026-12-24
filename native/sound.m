// The sounds of the tour: its music, and what is heard when the ink moves. Only
// the tour has any. They come with the app, in "sounds"; without them, or with
// nowhere to play them, everything goes on in silence.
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
