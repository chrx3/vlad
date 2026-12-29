// Dictation: what is said to the microphone, turned into words by the speech
// recognition of macOS, on this Mac and never on a server: without the model of
// the language here, it does not start. Nothing of the sound is kept. See
// dictate.blood, which shows the words and pastes them.
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <Speech/Speech.h>

#import "vlad.h"

// How long the last words are waited for, how long without a new word ends it,
// and how long ⌃⌥ has to be down to be held to talk, and not pressed.
static const double LAST = 2.0, SILENCE = 60.0, HOLD = 0.5;

// All of this is the main thread's. "turn" tells one dictation from the next.
static uint64_t turn;
static BOOL on, ending;
static AVAudioEngine *engine;
static SFSpeechRecognizer *hearer;
static SFSpeechAudioBufferRecognitionRequest *request;
static SFSpeechRecognitionTask *task;
static NSString *closed = @"", *live = @"";
static double spoke;

// ---- the words ----

// Only letters and figures, in lower case: the marks change as it hears more.
static NSString *dictate_bare(NSString *text) {
    NSArray *parts = [text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet];
    return [parts componentsJoinedByString:@""];
}

static NSString *dictate_both(NSString *a, NSString *b) {
    if (!a.length) return b;
    return b.length ? [NSString stringWithFormat:@"%@ %@", a, b] : a;
}

// After a pause the system may start again from nothing, or go on with all that
// was said. What was closed is kept, and never said twice.
void vlad_dictate_join(NSString **kept, NSString **now, NSString *heard, BOOL ends) {
    heard = [heard stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *bare = dictate_bare(heard), *had = dictate_bare(*kept), *was = dictate_bare(*now);
    if (!bare.length) return;
    if (had.length && [bare hasPrefix:had]) {
        // All of it again, from the start.
        *kept = @"";
    } else if (was.length > 12 && bare.length * 2 < was.length && ![was hasPrefix:bare]) {
        // It started again without closing what it had.
        *kept = dictate_both(*kept, *now);
    }
    *now = heard;
    if (!ends) return;
    *kept = dictate_both(*kept, *now);
    *now = @"";
}

// The locale to hear with: the language of Vlad as it is spoken where this Mac
// is, or else another of the same language, of those "ready" has here.
NSString *vlad_dictate_locale(BOOL spanish, NSString *region, BOOL (^ready)(NSString *)) {
    NSString *tongue = spanish ? @"es" : @"en";
    NSMutableArray *tried = [NSMutableArray array];
    if (region.length) [tried addObject:[NSString stringWithFormat:@"%@-%@", tongue, region]];
    [tried addObjectsFromArray:spanish ? @[@"es-ES", @"es-MX", @"es-US", @"es-CL", @"es-419"] : @[@"en-US", @"en-GB", @"en-AU", @"en-CA"]];
    for (NSString *one in tried) if (ready(one)) return one;
    return nil;
}

static SFSpeechRecognizer *dictate_hearer(BOOL spanish) {
    __block SFSpeechRecognizer *found = nil;
    vlad_dictate_locale(spanish, NSLocale.currentLocale.countryCode, ^BOOL(NSString *name) {
        SFSpeechRecognizer *one = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:name]];
        if (!one.supportsOnDeviceRecognition) return NO;
        found = one;
        return YES;
    });
    return found;
}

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
    [task cancel];
    task = nil;
    request = nil;
    hearer = nil;
    closed = dictate_both(closed, live);
    live = @"";
    BOOL some = wanted && closed.length;
    if (!some) closed = @"";
    vlad_tell(VLAD_DICTATE, some ? VLAD_DICTATE_DONE : VLAD_DICTATE_NONE, 0);
    if (!some && wanted) vlad_tell(VLAD_DEED, (why ?: VLAD_DEED_NOT_HEARD) * 1000, 0);
}

// No more sound: the last words are still on their way.
static void dictate_finish(void) {
    if (!on || ending) return;
    if (!request) {
        dictate_over(NO, 0);
        return;
    }
    ending = YES;
    dictate_quiet();
    [request endAudio];
    vlad_tell(VLAD_DICTATE, VLAD_DICTATE_LEVEL, 0);
    uint64_t mine = turn;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(LAST * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine == turn) dictate_over(YES, 0);
    });
}

// ---- hearing ----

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

static void dictate_heard(uint64_t mine, SFSpeechRecognitionResult *result, NSError *error) {
    if (mine != turn) return;
    if (result) {
        NSString *kept = closed, *now = live;
        vlad_dictate_join(&kept, &now, result.bestTranscription.formattedString, result.isFinal || result.speechRecognitionMetadata != nil);
        if (![kept isEqualToString:closed] || ![now isEqualToString:live]) {
            closed = kept;
            live = now;
            spoke = NSProcessInfo.processInfo.systemUptime;
            vlad_tell(VLAD_DICTATE, VLAD_DICTATE_WORDS, 0);
        }
    }
    if (error || result.isFinal) {
        // 201: Dictation is off in System Settings.
        BOOL off = [error.domain isEqualToString:@"kLSRErrorDomain"] && error.code == 201;
        dictate_over(YES, off ? VLAD_DEED_DICTATION_OFF : 0);
        if (off) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.Keyboard-Settings.extension"]];
    }
}

// Ends it if nobody has spoken for long: a microphone is never left open.
static void dictate_watch(uint64_t mine) {
    double left = spoke + SILENCE - NSProcessInfo.processInfo.systemUptime;
    if (left <= 0) {
        dictate_finish();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((left + 0.1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine == turn && !ending) dictate_watch(mine);
    });
}

static void dictate_listen(BOOL spanish) {
    uint64_t mine = turn;
    hearer = dictate_hearer(spanish);
    if (!hearer) {
        dictate_over(YES, VLAD_DEED_NO_VOICE);
        return;
    }
    request = [SFSpeechAudioBufferRecognitionRequest new];
    request.requiresOnDeviceRecognition = YES;
    request.shouldReportPartialResults = YES;
    request.addsPunctuation = YES;
    request.taskHint = SFSpeechRecognitionTaskHintDictation;
    engine = [AVAudioEngine new];
    AVAudioInputNode *input = engine.inputNode;
    AVAudioFormat *format = [input outputFormatForBus:0];
    if (format.sampleRate <= 0 || !format.channelCount) {
        engine = nil;
        dictate_over(YES, VLAD_DEED_NO_SOUND);
        return;
    }
    // The tap runs on a thread of the sound: it only touches what is its own.
    SFSpeechAudioBufferRecognitionRequest *into = request;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations" // The new one is only in macOS 27.
    [input installTapOnBus:0 bufferSize:2048 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        [into appendAudioPCMBuffer:buffer];
        uint64_t level = dictate_level(buffer);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (mine == turn && !ending) vlad_tell(VLAD_DICTATE, VLAD_DICTATE_LEVEL, level);
        });
    }];
#pragma clang diagnostic pop
    [engine prepare];
    if (![engine startAndReturnError:nil]) {
        dictate_over(YES, VLAD_DEED_NO_SOUND);
        return;
    }
    task = [hearer recognitionTaskWithRequest:request resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ dictate_heard(mine, result, error); });
    }];
    spoke = NSProcessInfo.processInfo.systemUptime;
    dictate_watch(mine);
    // Another microphone, or none: what was said so far is kept.
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:AVAudioEngineConfigurationChangeNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { if (note.object == engine) dictate_finish(); }];
    });
    vlad_tell(VLAD_DICTATE, VLAD_DICTATE_ON, 0);
}

// ---- the permissions ----

static void dictate_refused(NSString *pane) {
    dictate_over(YES, VLAD_DEED_NO_EAR);
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:[@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:pane]]];
}

// Asks for what has not been asked, one after the other, and then listens.
static void dictate_allowed(uint64_t mine, BOOL spanish) {
    if (mine != turn || !on) return;
    AVAuthorizationStatus ear = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (ear == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) {
            dispatch_async(dispatch_get_main_queue(), ^{ dictate_allowed(mine, spanish); });
        }];
        return;
    }
    if (ear != AVAuthorizationStatusAuthorized) {
        dictate_refused(@"Privacy_Microphone");
        return;
    }
    SFSpeechRecognizerAuthorizationStatus words = SFSpeechRecognizer.authorizationStatus;
    if (words == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
            dispatch_async(dispatch_get_main_queue(), ^{ dictate_allowed(mine, spanish); });
        }];
        return;
    }
    if (words != SFSpeechRecognizerAuthorizationStatusAuthorized) {
        dictate_refused(@"Privacy_SpeechRecognition");
        return;
    }
    dictate_listen(spanish);
}

// ---- what Blood asks for ----

static BOOL dictate_held(void) {
    CGEventFlags both = kCGEventFlagMaskControl | kCGEventFlagMaskAlternate;
    return (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & both) == both;
}

// Held to talk: it ends when ⌃⌥ are let go. Released early, it was only a press.
static void dictate_hold(uint64_t mine, double since) {
    if (mine != turn || ending) return;
    if (!dictate_held()) {
        // With no request a permission is being asked for.
        if (request && NSProcessInfo.processInfo.systemUptime - since >= HOLD) dictate_finish();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ dictate_hold(mine, since); });
}

// 0 drops it, 1 starts or ends it. 0 if it cannot be: outside the app macOS ends
// a process that asks for the microphone.
uint64_t vlad_dictate(uint64_t what, uint64_t spanish) {
    @autoreleasepool {
        if (on) {
            if (what) dictate_finish();
            else dictate_over(NO, 0);
            return 1;
        }
        if (!what) return 1;
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        if (!info[@"NSMicrophoneUsageDescription"] || !info[@"NSSpeechRecognitionUsageDescription"]) return 0;
        uint64_t mine = ++turn;
        on = YES;
        closed = live = @"";
        dictate_hold(mine, NSProcessInfo.processInfo.systemUptime);
        dictate_allowed(mine, spanish != 0);
        return 1;
    }
}

// Writes the words so far into "out" and says how many bytes they have, fitting
// or not.
uint64_t vlad_dictate_text(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSData *text = [dictate_both(closed, live) dataUsingEncoding:NSUTF8StringEncoding];
        if (text.length && text.length <= cap) memcpy(out, text.bytes, text.length);
        return text.length;
    }
}
