// More of what the system can do, for the commands of the launcher: the sound and
// the microphone, a few switches of macOS, ejecting disks, keeping the Mac awake
// and turning it off. A closed list, as in deeds.blood; none of them deletes
// anything. What does not show by itself is told back: see VLAD_DEED.
#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/pwr_mgt/IOPMLib.h>

#import "vlad.h"

static void told(uint64_t what, uint64_t number, uint64_t until) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000 + number, until); });
}

// ---- the sound and the microphone ----

static AudioObjectID audio_device(BOOL input) {
    AudioObjectPropertyAddress at = {input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioObjectID device = kAudioObjectUnknown;
    UInt32 size = sizeof device;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &at, 0, NULL, &size, &device) != noErr) return kAudioObjectUnknown;
    return device;
}

static BOOL audio_settable(AudioObjectID device, AudioObjectPropertyAddress at) {
    Boolean can = false;
    return AudioObjectHasProperty(device, &at) && AudioObjectIsPropertySettable(device, &at, &can) == noErr && can;
}

// The mute of a device, whole or by channel. Says how many places took it.
static int audio_mute(AudioObjectID device, BOOL input, const UInt32 *set, UInt32 *now) {
    int places = 0;
    for (UInt32 element = 0; element <= 2; element++) {
        AudioObjectPropertyAddress at = {kAudioDevicePropertyMute,
            input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput, element};
        if (!audio_settable(device, at)) continue;
        UInt32 value = 0, size = sizeof value;
        if (set) {
            if (AudioObjectSetPropertyData(device, &at, 0, NULL, sizeof *set, set) != noErr) continue;
        } else if (AudioObjectGetPropertyData(device, &at, 0, NULL, &size, &value) != noErr) {
            continue;
        }
        if (now && !places) *now = value;
        places++;
        // The whole of it answers for its channels.
        if (element == 0) break;
    }
    return places;
}

// The volume, from 0 to 1: that of the menu bar for an output, the gain of each
// place for an input.
static int audio_volume(AudioObjectID device, BOOL input, const Float32 *set, Float32 *now) {
    int places = 0;
    for (UInt32 element = 0; element <= 2; element++) {
        AudioObjectPropertyAddress at = {input ? kAudioDevicePropertyVolumeScalar : kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput, element};
        if (!audio_settable(device, at)) continue;
        Float32 value = 0;
        UInt32 size = sizeof value;
        if (set) {
            if (AudioObjectSetPropertyData(device, &at, 0, NULL, sizeof *set, set) != noErr) continue;
        } else if (AudioObjectGetPropertyData(device, &at, 0, NULL, &size, &value) != noErr) {
            continue;
        }
        if (now && !places) *now = value;
        places++;
        if (element == 0) break;
    }
    return places;
}

// The next of the sixteen steps of the keys of the keyboard.
float vlad_volume_step(float now, int way) {
    float step = roundf(now * 16) + way;
    return MIN(16, MAX(0, step)) / 16;
}

// "up", "down", "mute" or a part of 100.
static void sound(NSString *how) {
    AudioObjectID device = audio_device(NO);
    UInt32 muted = 0, off = 0, on = 1;
    Float32 level = 0;
    BOOL can_mute = audio_mute(device, NO, NULL, &muted) > 0;
    BOOL can_turn = audio_volume(device, NO, NULL, &level) > 0;
    if ([how isEqualToString:@"mute"]) {
        static Float32 before = 0.5;
        BOOL silent = can_mute ? muted != 0 : level <= 0;
        if (can_mute) {
            audio_mute(device, NO, silent ? &off : &on, NULL);
        } else if (can_turn) {
            Float32 to = silent ? before : 0;
            if (!silent) before = level;
            audio_volume(device, NO, &to, NULL);
        } else {
            told(VLAD_DEED_NO_VOLUME, 0, 0);
            return;
        }
        told(silent ? VLAD_DEED_UNMUTED : VLAD_DEED_MUTED, 0, 0);
        return;
    }
    if (!can_turn) {
        told(VLAD_DEED_NO_VOLUME, 0, 0);
        return;
    }
    BOOL up = [how isEqualToString:@"up"];
    Float32 to = up ? vlad_volume_step(level, 1) : [how isEqualToString:@"down"] ? vlad_volume_step(level, -1) : how.intValue / 100.0f;
    audio_volume(device, NO, &to, NULL);
    // As with the keys, changing it is asking to hear it.
    if (can_mute && muted && to > 0) audio_mute(device, NO, &off, NULL);
    told(VLAD_DEED_VOLUME, (uint64_t)lroundf(to * 100), 0);
}

// The microphone in use. One that cannot be muted has its gain taken to nothing.
static void microphone(void) {
    AudioObjectID device = audio_device(YES);
    UInt32 muted = 0, off = 0, on = 1;
    if (audio_mute(device, YES, NULL, &muted) > 0) {
        if (!audio_mute(device, YES, muted ? &off : &on, NULL)) told(VLAD_DEED_NO_MIC, 0, 0);
        else told(muted ? VLAD_DEED_MIC_ON : VLAD_DEED_MIC_MUTED, 0, 0);
        return;
    }
    Float32 level = 0;
    if (audio_volume(device, YES, NULL, &level) == 0) {
        told(VLAD_DEED_NO_MIC, 0, 0);
        return;
    }
    static Float32 before = 0.75;
    BOOL silent = level <= 0;
    Float32 to = silent ? before : 0;
    if (!silent) before = level;
    audio_volume(device, YES, &to, NULL);
    told(silent ? VLAD_DEED_MIC_ON : VLAD_DEED_MIC_MUTED, 0, 0);
}

// ---- switches of macOS ----

// There is no public call to change between light and dark: System Events is asked
// to, which macOS only allows once the person says so. Without waiting for it.
static void appearance(void) {
    NSTask *task = [NSTask new];
    NSPipe *errors = [NSPipe pipe];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/osascript"];
    task.arguments = @[@"-e", @"tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"];
    task.standardError = errors;
    task.terminationHandler = ^(NSTask *over) {
        NSData *data = [errors.fileHandleForReading readDataToEndOfFile];
        if (over.terminationStatus == 0) return;
        NSString *why = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        told([why containsString:@"-1743"] ? VLAD_DEED_NOT_ALLOWED : VLAD_DEED_NO_APPEARANCE, 0, 0);
    };
    if (![task launchAndReturnError:nil]) told(VLAD_DEED_NO_APPEARANCE, 0, 0);
}

static NSString *const FINDER = @"com.apple.finder";

// Waits for the Finder to be gone and opens it again, for five seconds at most.
static void finder_back(NSURL *app, uint64_t said, int tries) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if ([NSRunningApplication runningApplicationsWithBundleIdentifier:FINDER].count == 0) {
            NSWorkspaceOpenConfiguration *how = [NSWorkspaceOpenConfiguration configuration];
            how.activates = NO;
            [NSWorkspace.sharedWorkspace openApplicationAtURL:app configuration:how completionHandler:nil];
            told(said, 0, 0);
        } else if (tries > 0) {
            finder_back(app, said, tries - 1);
        } else {
            told(VLAD_DEED_FINDER_LATER, 0, 0);
        }
    });
}

// The Finder reads it as it starts. It is asked to quit and never killed: one
// that is copying stays, and takes the change the next time.
static void hidden_files(void) {
    CFStringRef key = CFSTR("AppleShowAllFiles"), app = (__bridge CFStringRef)FINDER;
    CFPreferencesAppSynchronize(app);
    Boolean shown = CFPreferencesGetAppBooleanValue(key, app, NULL);
    CFPreferencesSetAppValue(key, shown ? kCFBooleanFalse : kCFBooleanTrue, app);
    if (!CFPreferencesAppSynchronize(app)) {
        told(VLAD_DEED_FAILED, 0, 0);
        return;
    }
    uint64_t said = shown ? VLAD_DEED_HIDDEN : VLAD_DEED_SHOWN;
    NSRunningApplication *finder = [NSRunningApplication runningApplicationsWithBundleIdentifier:FINDER].firstObject;
    if (!finder) told(said, 0, 0);
    else if (![finder terminate]) told(VLAD_DEED_FINDER_LATER, 0, 0);
    else finder_back(finder.bundleURL, said, 50);
}

// ---- disks ----

// Whether a volume is one to eject: mounted where disks are, on this Mac, and
// outside it. What does not say it is external has to say it comes out.
BOOL vlad_may_eject(NSDictionary<NSURLResourceKey, id> *is, NSString *path) {
    if (![path hasPrefix:@"/Volumes/"]) return NO;
    if (![is[NSURLVolumeIsLocalKey] boolValue] || [is[NSURLVolumeIsRootFileSystemKey] boolValue]) return NO;
    NSNumber *internal = is[NSURLVolumeIsInternalKey];
    if (internal) return !internal.boolValue;
    return [is[NSURLVolumeIsEjectableKey] boolValue] || [is[NSURLVolumeIsRemovableKey] boolValue];
}

static NSArray<NSURL *> *ejectable(void) {
    NSArray *keys = @[NSURLVolumeIsLocalKey, NSURLVolumeIsRootFileSystemKey, NSURLVolumeIsInternalKey,
        NSURLVolumeIsEjectableKey, NSURLVolumeIsRemovableKey];
    NSMutableArray *out = [NSMutableArray array];
    for (NSURL *volume in [NSFileManager.defaultManager mountedVolumeURLsIncludingResourceValuesForKeys:keys
             options:NSVolumeEnumerationSkipHiddenVolumes]) {
        if (vlad_may_eject([volume resourceValuesForKeys:keys error:nil], volume.path)) [out addObject:volume];
    }
    return out;
}

// One after another, and never by force: one in use stays.
static void eject(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<NSURL *> *disks = ejectable();
        if (!disks.count) {
            told(VLAD_DEED_NO_DISKS, 0, 0);
            return;
        }
        for (NSURL *disk in disks) {
            // Gone already, with another part of the same disk.
            if (![NSFileManager.defaultManager fileExistsAtPath:disk.path]) continue;
            dispatch_semaphore_t over = dispatch_semaphore_create(0);
            [NSFileManager.defaultManager unmountVolumeAtURL:disk
                options:NSFileManagerUnmountAllPartitionsAndEjectDisk | NSFileManagerUnmountWithoutUI
                completionHandler:^(NSError *error) { dispatch_semaphore_signal(over); }];
            dispatch_semaphore_wait(over, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC));
        }
        NSUInteger left = 0;
        NSSet *still = [NSSet setWithArray:[ejectable() valueForKey:@"path"]];
        for (NSURL *disk in disks) left += [still containsObject:disk.path];
        if (left) told(VLAD_DEED_DISK_BUSY, MIN(left, 999), 0);
        else told(VLAD_DEED_EJECTED, MIN(disks.count, 999), 0);
    });
}

// ---- the windows ----

static void hide_others(void) {
    NSRunningApplication *me = NSRunningApplication.currentApplication;
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front || [front isEqual:me]) front = NSWorkspace.sharedWorkspace.menuBarOwningApplication;
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular || [app isEqual:front] || [app isEqual:me]) continue;
        [app hide];
    }
}

static void open_at(NSString *path) {
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path]
        configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
}

// ---- keeping it awake ----

// An assertion of this process: it goes when its time is up, when it is let go or
// with Vlad. The screen stays on as well.
static IOPMAssertionID awake;
static uint64_t awake_turn;

static BOOL let_sleep(void) {
    awake_turn++;
    if (!awake) return NO;
    IOPMAssertionRelease(awake);
    awake = 0;
    return YES;
}

BOOL vlad_awake(void) { return awake != 0; }

// For so many hours, or with 0 until it is let go.
static void keep_awake(uint64_t hours) {
    let_sleep();
    uint64_t seconds = hours * 3600;
    IOReturn made = IOPMAssertionCreateWithDescription(kIOPMAssertPreventUserIdleDisplaySleep, CFSTR("Vlad keeps the Mac awake"),
        NULL, NULL, NULL, (CFTimeInterval)seconds, seconds ? kIOPMAssertionTimeoutActionRelease : NULL, &awake);
    if (made != kIOReturnSuccess) {
        awake = 0;
        told(VLAD_DEED_NOT_AWAKE, 0, 0);
        return;
    }
    if (seconds) {
        // By the clock on the wall too, as what the launcher says is left.
        uint64_t mine = awake_turn;
        dispatch_after(dispatch_walltime(NULL, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (mine == awake_turn) let_sleep();
        });
    }
    told(VLAD_DEED_AWAKE, hours, seconds ? vlad_now() + seconds * 1000 : 0);
}

// ---- turning it off ----

// The events of the Apple menu, without its question: the launcher has asked
// already. Apps are asked to quit as always, so those with changes can say so.
uint32_t vlad_power_event(NSString *what) {
    if ([what isEqualToString:@"restart"]) return kAERestart;
    if ([what isEqualToString:@"shutdown"]) return kAEShutDown;
    if ([what isEqualToString:@"logout"]) return kAEReallyLogOut;
    return 0;
}

static void power(uint32_t event) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        ProcessSerialNumber system = {0, kSystemProcess};
        NSAppleEventDescriptor *to = [NSAppleEventDescriptor descriptorWithDescriptorType:typeProcessSerialNumber
            bytes:&system length:sizeof system];
        NSAppleEventDescriptor *say = [NSAppleEventDescriptor appleEventWithEventClass:kCoreEventClass eventID:event
            targetDescriptor:to returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
        NSError *error = nil;
        [say sendEventWithOptions:NSAppleEventSendWaitForReply timeout:60 error:&error];
        // With no answer it may be on its way already.
        if (!error || error.code == errAETimeout) return;
        told(error.code == errAEEventNotPermitted ? VLAD_DEED_NOT_ALLOWED : VLAD_DEED_FAILED, 0, 0);
    });
}

// ---- the list ----

static BOOL (^instead)(NSString *);

// For tools/check_search.m, which must change nothing on this Mac: with a block
// here, the commands of the list go to it and nothing is done.
void vlad_system_pretend(BOOL (^with)(NSString *)) { instead = [with copy]; }

uint64_t vlad_system(NSString *what) {
    static NSSet *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = [NSSet setWithArray:@[@"volume.up", @"volume.down", @"volume.mute", @"volume.0", @"volume.25", @"volume.50",
            @"volume.75", @"volume.100", @"mic", @"appearance", @"hidden", @"eject", @"trash", @"saver", @"hide",
            @"awake.1", @"awake.4", @"awake.on", @"awake.off", @"restart", @"shutdown", @"logout"]];
    });
    if (![list containsObject:what]) return 0;
    if (instead) return instead(what);
    if ([what hasPrefix:@"volume."]) sound([what substringFromIndex:7]);
    else if ([what isEqualToString:@"mic"]) microphone();
    else if ([what isEqualToString:@"appearance"]) appearance();
    else if ([what isEqualToString:@"hidden"]) hidden_files();
    else if ([what isEqualToString:@"eject"]) eject();
    else if ([what isEqualToString:@"trash"]) open_at([NSHomeDirectory() stringByAppendingPathComponent:@".Trash"]);
    else if ([what isEqualToString:@"saver"]) open_at(@"/System/Library/CoreServices/ScreenSaverEngine.app");
    else if ([what isEqualToString:@"hide"]) hide_others();
    else if ([what isEqualToString:@"awake.1"]) keep_awake(1);
    else if ([what isEqualToString:@"awake.4"]) keep_awake(4);
    else if ([what isEqualToString:@"awake.on"]) keep_awake(0);
    else if ([what isEqualToString:@"awake.off"]) {
        let_sleep();
        told(VLAD_DEED_SLEEPS, 0, 0);
    } else {
        power(vlad_power_event(what));
    }
    return 1;
}
