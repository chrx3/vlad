// Dictation: what is said to the microphone, turned into words by the speech
// recognition of macOS, on this Mac and never on a server. The microphone is
// opened here; the words come from "vlad-ear" (dictate.swift), beside the program.
// Nothing of the sound is kept. See dictate.blood, which shows the words and
// pastes them.
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <fcntl.h>

#import "vlad.h"

// How long the last words are waited for with nothing new, how long without a new
// word ends it, and how long the shortcut has to be down to be held to talk, and
// not pressed.
static const double LAST = 15.0, SILENCE = 60.0, HOLD = 0.5;

// All of this is the main thread's. "turn" tells one dictation from the next.
static uint64_t turn;
static BOOL on, ending;
static AVAudioEngine *engine;
static NSTask *ear;
static NSFileHandle *into;
static NSString *closed = @"", *live = @"";
static double loaded = -1;
// When it last heard a word, or something of the model came.
static double spoke;

// Who is told instead of Blood: the tour, which keeps the words to itself.
static void (^listener)(uint64_t how, uint64_t value);
void vlad_dictate_to(void (^heard)(uint64_t how, uint64_t value)) { listener = [heard copy]; }
static void dictate_tell(uint64_t how, uint64_t value) {
    // It may stop listening right then.
    void (^to)(uint64_t, uint64_t) = listener;
    if (to) to(how, value);
    else vlad_tell(VLAD_DICTATE, how, value);
}

// ---- the words ----

static NSString *dictate_words(void) {
    return [[closed stringByAppendingString:live] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

// The sound goes to the ear in order and off the thread that records it.
static dispatch_queue_t dictate_line(void) {
    static dispatch_queue_t line;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ line = dispatch_queue_create("vlad.dictate", dispatch_queue_attr_make_with_qos_class(NULL, QOS_CLASS_USER_INITIATED, 0)); });
    return line;
}

static void dictate_watch(uint64_t mine);

// ---- the end ----

static void dictate_quiet(void) {
    if (engine) {
        [engine.inputNode removeTapOnBus:0];
        [engine stop];
    }
    engine = nil;
}

// Over: the words go to Blood if they are wanted, and nothing else is left.
static void dictate_over(BOOL wanted, uint64_t why) {
    if (!on) return;
    turn++;
    on = ending = NO;
    dictate_quiet();
    into = nil;
    if (ear.running) [ear terminate];
    ear = nil;
    closed = dictate_words();
    live = @"";
    BOOL some = wanted && closed.length;
    if (!some) closed = @"";
    uint64_t trouble = some || !wanted ? 0 : why ?: VLAD_DEED_NOT_HEARD;
    BOOL ours = !listener;
    dictate_tell(some ? VLAD_DICTATE_DONE : VLAD_DICTATE_NONE, ours ? 0 : trouble);
    if (trouble && ours) vlad_tell(VLAD_DEED, trouble * 1000, 0);
}

// No more sound: the last words are still on their way.
static void dictate_finish(void) {
    if (!on || ending) return;
    if (!ear) {
        dictate_over(NO, 0);
        return;
    }
    ending = YES;
    dictate_quiet();
    // Closed once what was said is written: the ear tells the rest and leaves.
    NSFileHandle *last = into;
    into = nil;
    dispatch_async(dictate_line(), ^{ [last closeAndReturnError:nil]; });
    dictate_tell(VLAD_DICTATE_LEVEL, 0);
    spoke = NSProcessInfo.processInfo.systemUptime;
    dictate_watch(turn);
}

// ---- hearing ----

// The first channel alone, one sample after the other.
NSData *vlad_dictate_sound(AVAudioPCMBuffer *buffer) {
    float *const *all = buffer.floatChannelData;
    if (!all) return [NSData data];
    NSMutableData *one = [NSMutableData dataWithLength:buffer.frameLength * sizeof(float)];
    float *to = one.mutableBytes;
    for (AVAudioFrameCount i = 0; i < buffer.frameLength; i++) to[i] = all[0][i * buffer.stride];
    return one;
}

// From 0 to 100, by ear and not by the numbers: a low voice shows too.
static uint64_t dictate_level(AVAudioPCMBuffer *buffer) {
    float *const *all = buffer.floatChannelData;
    if (!all || !buffer.frameLength) return 0;
    double sum = 0;
    for (AVAudioFrameCount i = 0; i < buffer.frameLength; i++) {
        float x = all[0][i * buffer.stride];
        sum += x * x;
    }
    double loud = 10 * log10(sum / buffer.frameLength + 1e-9);
    return (uint64_t)(fmin(fmax((loud + 50) / 40, 0), 1) * 100);
}

// One line of the ear: see dictate.swift.
static void dictate_heard(uint64_t mine, NSDictionary *told) {
    if (mine != turn || ![told isKindOfClass:NSDictionary.class]) return;
    double now = NSProcessInfo.processInfo.systemUptime;
    NSString *kept = told[@"closed"], *guess = told[@"live"], *wrong = told[@"error"];
    NSNumber *part = told[@"loading"];
    if (kept && guess) {
        if ([kept isEqualToString:closed] && [guess isEqualToString:live]) return;
        closed = kept;
        live = guess;
        spoke = now;
        dictate_tell(VLAD_DICTATE_WORDS, 0);
    } else if (part) {
        // Only what moves counts as life: a download that is stuck ends too.
        if (part.doubleValue != loaded) spoke = now;
        loaded = part.doubleValue;
        dictate_tell(VLAD_DICTATE_LOADING, (uint64_t)(fmin(fmax(loaded, 0), 1) * 100));
    } else if (wrong) {
        dictate_over(YES, [wrong isEqualToString:@"model"] ? VLAD_DEED_NO_MODEL : [wrong isEqualToString:@"sound"] ? VLAD_DEED_NO_SOUND : VLAD_DEED_NO_VOICE);
    } else if (told[@"done"]) {
        dictate_over(YES, 0);
    }
}

// Ends it if nobody has spoken for long, as a microphone is never left open, and
// gives up on the last words if they do not come.
static void dictate_watch(uint64_t mine) {
    double left = spoke + (ending ? LAST : SILENCE) - NSProcessInfo.processInfo.systemUptime;
    if (left <= 0) {
        if (ending) dictate_over(YES, 0);
        else dictate_finish();
        return;
    }
    BOOL last = ending;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((left + 0.1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine == turn && last == ending) dictate_watch(mine);
    });
}

// Opens the ear: "line" gets each thing it tells, on the main thread, and nil when
// it has left. What it returns takes the sound; nil if it could not be opened.
NSFileHandle *vlad_dictate_ear(NSString *path, BOOL spanish, NSTask **opened, void (^line)(NSDictionary *)) {
    NSTask *task = [NSTask new];
    NSPipe *in = [NSPipe pipe], *out = [NSPipe pipe];
    task.executableURL = [NSURL fileURLWithPath:path];
    task.arguments = @[spanish ? @"es" : @"en"];
    task.standardInput = in;
    task.standardOutput = out;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil]) return nil;
    // It may leave before all is written: that is an error here, not a signal.
    fcntl(in.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1);
    NSFileHandle *from = out.fileHandleForReading;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableData *rest = [NSMutableData data];
        NSData *end = [NSData dataWithBytes:"\n" length:1];
        for (;;) {
            @autoreleasepool {
                NSData *some = [from availableData];
                if (!some.length) break;
                [rest appendData:some];
                for (NSRange at; (at = [rest rangeOfData:end options:0 range:NSMakeRange(0, rest.length)]).length;) {
                    id told = [NSJSONSerialization JSONObjectWithData:[rest subdataWithRange:NSMakeRange(0, at.location)] options:0 error:nil];
                    [rest replaceBytesInRange:NSMakeRange(0, NSMaxRange(at)) withBytes:NULL length:0];
                    if (told) dispatch_async(dispatch_get_main_queue(), ^{ line(told); });
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ line(nil); });
    });
    *opened = task;
    return in.fileHandleForWriting;
}

// The rate the ear was told, 0 before; and how many times in a row the microphone
// has been opened again.
static uint32_t ear_rate;
static int tries;
static const int TRIES = 8;
static const double AGAIN = 0.25, STEADY = 2.0;

// For tools/check_dictate.m, which never opens the microphone: "open" says whether
// it could be, and "path" is the ear.
static BOOL (^instead)(void);
static NSString *instead_ear;
void vlad_dictate_pretend(NSString *path, BOOL (^open)(void)) {
    instead_ear = [path copy];
    instead = [open copy];
}

// One channel at a rate, taken to another one. "by" goes from the one to the other
// and keeps what is between two pieces.
NSData *vlad_dictate_at(AVAudioConverter *by, NSData *sound) {
    AVAudioFrameCount count = (AVAudioFrameCount)(sound.length / sizeof(float));
    AVAudioPCMBuffer *in = count ? [[AVAudioPCMBuffer alloc] initWithPCMFormat:by.inputFormat frameCapacity:count] : nil;
    AVAudioPCMBuffer *out = in ? [[AVAudioPCMBuffer alloc] initWithPCMFormat:by.outputFormat
        frameCapacity:(AVAudioFrameCount)(count * by.outputFormat.sampleRate / by.inputFormat.sampleRate) + 1024] : nil;
    if (!out) return [NSData data];
    in.frameLength = count;
    memcpy(in.floatChannelData[0], sound.bytes, count * sizeof(float));
    __block BOOL fed = NO;
    AVAudioConverterOutputStatus how = [by convertToBuffer:out error:nil withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount wanted, AVAudioConverterInputStatus *state) {
        *state = fed ? AVAudioConverterInputStatus_NoDataNow : AVAudioConverterInputStatus_HaveData;
        if (fed) return nil;
        fed = YES;
        return in;
    }];
    return how == AVAudioConverterOutputStatus_Error ? [NSData data] : vlad_dictate_sound(out);
}

// Opens the microphone there is, for the ear that is already listening.
static BOOL dictate_microphone(uint64_t mine) {
    if (instead) return instead();
    engine = [AVAudioEngine new];
    AVAudioInputNode *input = engine.inputNode;
    AVAudioFormat *format = [input outputFormatForBus:0];
    if (format.sampleRate <= 0 || !format.channelCount) {
        engine = nil;
        return NO;
    }
    // The tap runs on a thread of the sound: it only touches what is its own.
    NSFileHandle *to = into;
    uint32_t rate = (uint32_t)format.sampleRate;
    AVAudioConverter *by = nil;
    if (!ear_rate) {
        ear_rate = rate;
        dispatch_async(dictate_line(), ^{ [to writeData:[NSData dataWithBytes:&rate length:4] error:nil]; });
    } else if (ear_rate != rate) {
        // The ear was told another one, and goes on with it.
        by = [[AVAudioConverter alloc] initFromFormat:[[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:1]
            toFormat:[[AVAudioFormat alloc] initStandardFormatWithSampleRate:ear_rate channels:1]];
        if (!by) {
            engine = nil;
            return NO;
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations" // The new one is only in macOS 27.
    [input installTapOnBus:0 bufferSize:2048 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        NSData *sound = vlad_dictate_sound(buffer);
        dispatch_async(dictate_line(), ^{ [to writeData:by ? vlad_dictate_at(by, sound) : sound error:nil]; });
        uint64_t level = dictate_level(buffer);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (mine == turn && !ending) dictate_tell(VLAD_DICTATE_LEVEL, level);
        });
    }];
#pragma clang diagnostic pop
    [engine prepare];
    if ([engine startAndReturnError:nil]) return YES;
    dictate_quiet();
    return NO;
}

static void dictate_again(uint64_t mine);
static void dictate_open(uint64_t mine) {
    if (!dictate_microphone(mine)) {
        dictate_again(mine);
        return;
    }
    // Once it lasts, the next change starts from none.
    int now = tries;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(STEADY * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (mine == turn && now == tries) tries = 0; });
}

// In a moment, once the change is over. With none that opens, what was said so far
// is kept.
static void dictate_again(uint64_t mine) {
    if (++tries > TRIES) {
        if (dictate_words().length) dictate_finish();
        else dictate_over(YES, VLAD_DEED_NO_SOUND);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(AGAIN * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (mine == turn && on && !ending) dictate_open(mine); });
}

// The microphone is another one, or works another way: headphones over Bluetooth
// go from music to a call just as it opens, and that stops it. It is opened again.
void vlad_dictate_changed(void) {
    if (!on || ending || !ear) return;
    dictate_quiet();
    dictate_again(turn);
}

static void dictate_listen(BOOL spanish) {
    uint64_t mine = turn;
    NSString *path = instead_ear ?: [NSBundle.mainBundle.executablePath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"vlad-ear"];
    NSTask *opened = nil;
    into = vlad_dictate_ear(path, spanish, &opened, ^(NSDictionary *told) {
        if (told) dictate_heard(mine, told);
        else if (mine == turn) dictate_over(YES, VLAD_DEED_NO_VOICE);
    });
    if (!into) {
        dictate_over(YES, VLAD_DEED_NO_VOICE);
        return;
    }
    ear = opened;
    ear_rate = 0;
    tries = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:AVAudioEngineConfigurationChangeNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { if (note.object == engine) vlad_dictate_changed(); }];
    });
    spoke = NSProcessInfo.processInfo.systemUptime;
    dictate_watch(mine);
    dictate_tell(VLAD_DICTATE_ON, 0);
    dictate_open(mine);
}

// ---- the permission ----

BOOL vlad_dictate_asks(void) { return [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusNotDetermined; }

// Asks for the microphone if it has not been asked for, and then listens.
static void dictate_allowed(uint64_t mine, BOOL spanish) {
    if (mine != turn || !on) return;
    if (instead) {
        dictate_listen(spanish);
        return;
    }
    AVAuthorizationStatus ear = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (ear == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) {
            dispatch_async(dispatch_get_main_queue(), ^{ dictate_allowed(mine, spanish); });
        }];
        return;
    }
    if (ear != AVAuthorizationStatusAuthorized) {
        BOOL shows = !listener;
        dictate_over(YES, VLAD_DEED_NO_EAR);
        if (shows) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"]];
        return;
    }
    dictate_listen(spanish);
}

// ---- what Blood asks for ----

// The shortcut that started it: what is held, as vlad_hotkey_used reads it, and
// its key, that only counts where nothing is held with it.
static uint64_t with, on_key;

static BOOL dictate_held(void) {
    if (!with) return CGEventSourceKeyState(kCGEventSourceStateCombinedSessionState, (CGKeyCode)on_key);
    CGEventFlags all = (with & 1 ? kCGEventFlagMaskControl : 0) | (with & 2 ? kCGEventFlagMaskAlternate : 0)
        | (with & 4 ? kCGEventFlagMaskShift : 0) | (with & 8 ? kCGEventFlagMaskCommand : 0);
    return (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & all) == all;
}

// Held to talk: it ends when the shortcut is let go. Released early, it was only
// a press.
static void dictate_hold(uint64_t mine, double since) {
    if (mine != turn || ending) return;
    if (!dictate_held()) {
        // With no ear the permission is being asked for.
        if (ear && NSProcessInfo.processInfo.systemUptime - since >= HOLD) dictate_finish();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ dictate_hold(mine, since); });
}

// 0 drops it, 1 starts or ends it: with its shortcut, what is held from the bit
// 8 and the key from the bit 16. 0 if it cannot be: outside the app macOS ends
// a process that asks for the microphone.
uint64_t vlad_dictate(uint64_t what, uint64_t spanish) {
    @autoreleasepool {
        if (on) {
            if (what) dictate_finish();
            else dictate_over(NO, 0);
            return 1;
        }
        if (!what) return 1;
        if (!instead && !NSBundle.mainBundle.infoDictionary[@"NSMicrophoneUsageDescription"]) return 0;
        uint64_t mine = ++turn;
        on = YES;
        closed = live = @"";
        loaded = -1;
        with = what >> 8 & 15;
        on_key = what >> 16;
        if (what > 1) dictate_hold(mine, NSProcessInfo.processInfo.systemUptime);
        dictate_allowed(mine, spanish != 0);
        return 1;
    }
}

// Writes the words so far into "out" and says how many bytes they have, fitting
// or not.
uint64_t vlad_dictate_text(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSData *text = [dictate_words() dataUsingEncoding:NSUTF8StringEncoding];
        if (text.length && text.length <= cap) memcpy(out, text.bytes, text.length);
        return text.length;
    }
}
