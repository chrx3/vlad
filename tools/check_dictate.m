// Checks how the voice of a dictation gets to the ear and comes back as words,
// with a voice made here by "say". It never opens the microphone nor asks for
// permission, and downloads nothing: a language that is not on this Mac is left out.
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>

#import "vlad.h"

static int bad;
static void check(BOOL ok, NSString *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    bad += !ok;
}

static NSData *run(NSString *path, NSArray *args) {
    NSTask *task = [NSTask new];
    NSPipe *out = [NSPipe pipe];
    task.executableURL = [NSURL fileURLWithPath:path];
    task.arguments = args;
    task.standardOutput = out;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil]) return nil;
    NSData *all = [out.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return all;
}

// The words of what is written into the ear, or nil if it did not finish. "news"
// counts the times it told words.
static NSString *heard(NSString *ear, BOOL spanish, NSData *sound, int *news) {
    __block NSString *words = @"";
    __block BOOL done = NO, left = NO;
    __block int told = 0;
    NSTask *task = nil;
    NSFileHandle *into = vlad_dictate_ear(ear, spanish, &task, ^(NSDictionary *line) {
        if (!line) left = YES;
        else if (line[@"done"]) done = YES;
        else if (line[@"closed"]) {
            words = [line[@"closed"] stringByAppendingString:line[@"live"]];
            told++;
        }
    });
    if (!into) return nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // In uneven pieces, with samples cut in two.
        for (NSUInteger at = 0; at < sound.length; at += 7001) {
            if (![into writeData:[sound subdataWithRange:NSMakeRange(at, MIN(7001, sound.length - at))] error:nil]) break;
        }
        [into closeAndReturnError:nil];
    });
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!left && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    if (!left) [task terminate];
    *news = told;
    return done && left ? words : nil;
}

static NSData *spoken(NSString *text, NSString *voice) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"vlad-voice-%d.wav", getpid()]];
    run(@"/usr/bin/say", @[@"-v", voice, @"-o", path, @"--data-format=LEF32@44100", text]);
    AVAudioFile *file = [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:path] error:nil];
    AVAudioPCMBuffer *buffer = file.length ? [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:(AVAudioFrameCount)file.length] : nil;
    BOOL read = buffer && [file readIntoBuffer:buffer error:nil];
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    if (!read) return nil;
    uint32_t rate = (uint32_t)buffer.format.sampleRate;
    NSMutableData *all = [NSMutableData dataWithBytes:&rate length:4];
    [all appendBytes:buffer.floatChannelData[0] length:buffer.frameLength * sizeof(float)];
    return all;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// A microphone that is taken away as it opens, one that goes and comes back, and
// one that does not.
static void changes(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"vlad-ear-%d.sh", getpid()]];
    [@"#!/bin/sh\ncat >/dev/null\necho '{\"done\": true}'\n" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0700} ofItemAtPath:path error:nil];
    __block int opened = 0, begun = 0, ended = 0;
    __block uint64_t why = 0;
    __block BOOL opens = YES;
    vlad_dictate_pretend(path, ^BOOL { opened++; return opens; });
    vlad_dictate_to(^(uint64_t how, uint64_t value) {
        if (how == VLAD_DICTATE_ON) begun++;
        if (how == VLAD_DICTATE_DONE || how == VLAD_DICTATE_NONE) ended++;
        if (how == VLAD_DICTATE_NONE) why = value;
    });
    check(vlad_dictate(1, 1) == 1 && opened == 1 && begun == 1, @"it starts to listen");
    vlad_dictate_changed();
    pump(0.6);
    check(opened == 2 && begun == 1 && !ended, @"a microphone that is lost is opened again, and it goes on");
    opens = NO;
    vlad_dictate_changed();
    pump(0.7);
    check(opened >= 4 && !ended, @"while there is no microphone it waits for one");
    opens = YES;
    pump(0.4);
    int now = opened;
    pump(0.6);
    check(opened == now && !ended, @"and the one that comes back is opened once");
    vlad_dictate(1, 1);
    pump(1);
    check(ended == 1, @"and it ends when asked to");
    opens = NO;
    opened = 0, ended = 0;
    vlad_dictate(1, 1);
    pump(3);
    check(ended == 1 && opened > 1 && opened < 12 && why == VLAD_DEED_NO_SOUND, @"with none at all it gives up, and says it is the microphone");
    opens = YES;
    ended = 0;
    vlad_dictate(1, 1);
    [NSWorkspace.sharedWorkspace.notificationCenter postNotificationName:NSWorkspaceWillSleepNotification object:nil];
    pump(1);
    check(ended == 1, @"and it does not go on through a sleep");
    vlad_dictate_pretend(nil, nil);
    vlad_dictate_to(nil);
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
}

// A piece of sound as a microphone gives it, at a rate.
static NSData *given(const float *all, int count, double rate) {
    AudioStreamBasicDescription how = {rate, kAudioFormatLinearPCM, kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, 4, 1, 4, 1, 32, 0};
    size_t size = count * sizeof(float);
    CMFormatDescriptionRef format = NULL;
    CMBlockBufferRef block = NULL;
    CMSampleBufferRef buffer = NULL;
    CMAudioFormatDescriptionCreate(NULL, &how, 0, NULL, 0, NULL, NULL, &format);
    CMBlockBufferCreateWithMemoryBlock(NULL, NULL, size, NULL, NULL, 0, size, kCMBlockBufferAssureMemoryNowFlag, &block);
    CMBlockBufferReplaceDataBytes(all, block, 0, size);
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(NULL, block, format, count, kCMTimeZero, NULL, &buffer);
    NSData *one = vlad_dictate_sound(buffer);
    CFRelease(buffer);
    CFRelease(block);
    CFRelease(format);
    return one;
}

static void sound(void) {
    float all[480];
    for (int i = 0; i < 480; i++) all[i] = 0.5f * sinf(i * 2 * (float)M_PI / 48);
    NSData *one = given(all, 480, 48000);
    check(one.length == sizeof all && !memcmp(one.bytes, all, sizeof all), @"what the microphone gives goes whole");
    check(given(all, 480, 16000).length == 0, @"and nothing that is not as it was asked for");
    check(vlad_dictate_level(one) > 90 && vlad_dictate_level([NSMutableData dataWithLength:400]) == 0 && vlad_dictate_level([NSData data]) == 0,
        @"a voice shows, and silence does not");
    BOOL taken = YES;
    @try { [AVCaptureAudioDataOutput new].audioSettings = vlad_dictate_format(); } @catch (NSException *wrong) { taken = NO; }
    check(taken, @"macOS takes how it is asked for");
}

int main(void) {
    @autoreleasepool {
        check(vlad_dictate(0, 0) == 1 && vlad_dictate_text(NULL, 0) == 0, @"dropping what never started does nothing");
        check(vlad_dictate(1, 1) == 0, @"outside the app it does not ask for the microphone");
        changes();
        sound();
        NSTask *none = nil;
        check(!vlad_dictate_ear(@"/nowhere/vlad-ear", YES, &none, ^(NSDictionary *line) {}), @"with no ear it says so");

        NSString *ear = NSProcessInfo.processInfo.environment[@"VLAD_EAR"];
        int news = 0;
        for (NSString *tongue in ear ? @[@"es", @"en"] : @[]) {
            BOOL spanish = [tongue isEqualToString:@"es"];
            NSData *line = run(ear, @[tongue, @"ready"]);
            NSDictionary *ready = line.length ? [NSJSONSerialization JSONObjectWithData:line options:0 error:nil] : nil;
            if (![ready[@"installed"] boolValue]) {
                printf("--   %s is not on this Mac: left out\n", tongue.UTF8String);
                continue;
            }
            check([ready[@"locale"] hasPrefix:tongue], [NSString stringWithFormat:@"%@ is heard as %@", tongue, ready[@"locale"]]);
            NSData *voice = spoken(spanish ? @"Nos vemos mañana en la oficina. Trae el computador." : @"See you tomorrow at the office. Bring the computer.", spanish ? @"Mónica" : @"Samantha");
            if (!voice) {
                printf("--   no voice to speak %s with: left out\n", tongue.UTF8String);
                continue;
            }
            NSString *words = heard(ear, spanish, voice, &news).lowercaseString;
            check([words containsString:spanish ? @"mañana en la oficina" : @"tomorrow at the office"] && [words containsString:spanish ? @"computador" : @"computer"],
                [NSString stringWithFormat:@"what is said comes back whole: %@", words]);
            check(news > 2, @"and it comes while it is said");
            uint32_t rate = 48000;
            check([heard(ear, spanish, [NSData dataWithBytes:&rate length:4], &news) isEqualToString:@""], @"with nothing said it ends, and says nothing");
            check([heard(ear, spanish, [NSData data], &news) isEqualToString:@""], @"nor with no sound at all");
        }
        if (!ear) printf("--   VLAD_EAR is not set: the ear was not checked\n");
        printf("%s\n", bad ? "failed" : "all good");
    }
    return bad != 0;
}
