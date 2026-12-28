// ⌘V into the app in use, for what the launcher pastes: see paste.blood. It only
// presses it once that app has the keyboard back and no modifier is held, and
// otherwise says that what was copied is to be pasted by hand. Vlad never
// listens to the keyboard.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

#import "vlad.h"

// How long the keyboard and the modifiers are waited for, how often they are
// looked at, and the moment the app has to notice that it has them.
static const double WAIT = 1.0;
static const double LOOK = 0.02;
static const double SETTLE = 0.03;

static VladPasteWorld (^pretend_see)(void);
static void (^pretend_act)(NSString *what);

void vlad_paste_pretend(VladPasteWorld (^see)(void), void (^act)(NSString *what)) {
    pretend_see = [see copy];
    pretend_act = [act copy];
}

static VladPasteWorld seen_now(void) {
    if (pretend_see) return pretend_see();
    CGEventFlags held = CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState);
    return (VladPasteWorld){
        .reaches = vlad_reaches(),
        .secure = IsSecureEventInputEnabled(),
        .front = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier,
        .me = getpid(),
        .keyed = NSApp.keyWindow != nil || vlad_panel().isKeyWindow,
        .held = (held & (kCGEventFlagMaskCommand | kCGEventFlagMaskShift | kCGEventFlagMaskAlternate | kCGEventFlagMaskControl)) != 0,
    };
}

VladPasteStep vlad_paste_step(VladPasteWorld now, BOOL late) {
    if (!now.reaches) return VLAD_PASTE_ASK;
    // A password may be being written, or there is no app of the user's to paste in.
    if (now.secure || now.target <= 0 || now.target == now.me || now.front != now.target) return VLAD_PASTE_TELL;
    if (now.keyed || now.held) return late ? VLAD_PASTE_TELL : VLAD_PASTE_WAIT;
    return VLAD_PASTE_POST;
}

// The key that writes "v" in a layout with those modifiers, UINT16_MAX if none.
static uint16_t key_in(TISInputSourceRef source, UInt32 modifiers) {
    CFDataRef data = source ? TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) : NULL;
    if (!data) return UINT16_MAX;
    const UCKeyboardLayout *layout = (const UCKeyboardLayout *)CFDataGetBytePtr(data);
    for (uint16_t code = 0; code < 128; code++) {
        UniChar letters[4];
        UniCharCount n = 0;
        UInt32 dead = 0;
        if (UCKeyTranslate(layout, code, kUCKeyActionDown, modifiers, LMGetKbdType(), kUCKeyTranslateNoDeadKeysMask,
                &dead, 4, &n, letters) == noErr && n == 1 && letters[0] == 'v') return code;
    }
    return UINT16_MAX;
}

uint16_t vlad_key_of_v(void *given) {
    TISInputSourceRef source = given ? (TISInputSourceRef)CFRetain(given) : TISCopyCurrentKeyboardLayoutInputSource();
    // With ⌘ first: some layouts go back to QWERTY for the shortcuts.
    uint16_t code = key_in(source, cmdKey >> 8);
    if (code == UINT16_MAX) code = key_in(source, 0);
    if (source) CFRelease(source);
    if (code == UINT16_MAX) {
        // One that cannot write it: the one the Mac writes Latin letters with.
        TISInputSourceRef latin = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
        code = key_in(latin, cmdKey >> 8);
        if (latin) CFRelease(latin);
    }
    return code == UINT16_MAX ? kVK_ANSI_V : code;
}

static void press(void) {
    uint16_t code = vlad_key_of_v(NULL);
    if (pretend_see) {
        pretend_act([NSString stringWithFormat:@"v %u", code]);
        return;
    }
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStatePrivate);
    for (int down = 1; down >= 0; down--) {
        CGEventRef key = CGEventCreateKeyboardEvent(source, code, down);
        if (!key) continue;
        CGEventSetFlags(key, kCGEventFlagMaskCommand);
        CGEventPost(kCGSessionEventTap, key);
        CFRelease(key);
    }
    if (source) CFRelease(source);
}

static void look(pid_t target, double until, BOOL ready);

static void later(double seconds, pid_t target, double until, BOOL ready) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        look(target, until, ready);
    });
}

static void look(pid_t target, double until, BOOL ready) {
    VladPasteWorld now = seen_now();
    now.target = target;
    switch (vlad_paste_step(now, NSProcessInfo.processInfo.systemUptime >= until)) {
        case VLAD_PASTE_WAIT:
            later(LOOK, target, until, NO);
            break;
        case VLAD_PASTE_POST:
            // Seen ready twice, a moment apart.
            if (ready) press();
            else later(SETTLE, target, until, YES);
            break;
        case VLAD_PASTE_TELL:
            vlad_tell(VLAD_DEED, VLAD_DEED_PASTE_BY_HAND * 1000, 0);
            break;
        case VLAD_PASTE_ASK:
            vlad_tell(VLAD_DEED, VLAD_DEED_NO_REACH * 1000, 0);
            if (pretend_see) pretend_act(@"ask");
            else vlad_ask_reach();
            break;
    }
}

uint64_t vlad_app_name(NSString *name, pid_t pid, uint8_t *out, size_t cap) {
    if (!name.length || pid <= 0 || pid == getpid()) return 0;
    NSUInteger used = 0;
    [name getBytes:out maxLength:cap usedLength:&used encoding:NSUTF8StringEncoding options:0
        range:NSMakeRange(0, name.length) remainingRange:NULL];
    return used;
}

uint64_t vlad_front_app(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
        return vlad_app_name(front.localizedName, front.processIdentifier, out, cap);
    }
}

uint64_t vlad_paste(void) {
    @autoreleasepool {
        // Taken at once, while the launcher still has the keyboard and has not
        // brought anything of its own to the front.
        look(seen_now().front, NSProcessInfo.processInfo.systemUptime + WAIT, NO);
        return 1;
    }
}
