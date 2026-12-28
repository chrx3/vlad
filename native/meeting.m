// The calendar, for the next meeting and "My Schedule": see meeting.blood. It is
// only read while the launcher is open, away from the main thread, and let go of
// when it closes. Nothing of it is written to disk or to a log. macOS is only
// asked for permission when "vlad_meeting_do" is told to.
#import <EventKit/EventKit.h>

#import "vlad.h"

// As in meeting.blood.
enum { MEET_NOT_ASKED = 0, MEET_ALLOWED = 1, MEET_DENIED = 2 };
enum { MEET_ALL_DAY = 1, MEET_CANCELED = 2, MEET_DECLINED = 4 };
enum { MEET_ASK = 1, MEET_SETTINGS = 2, MEET_SHOW = 3 };
static const NSUInteger MEET_MOST = 200, MEET_NOTES = 20000;

// All of this is the main thread's, but the store, which is the queue's.
static NSData *listed;
static id watching;
static uint64_t turn;
static dispatch_queue_t queue;
static EKEventStore *store;

static NSInteger (^pretend_status)(void);
static NSArray *(^pretend_events)(void);
static void (^pretend_done)(NSString *what);

// For tools/check_meeting.m, which must never ask for the calendar nor read it:
// with blocks here these are the permission and the events, and what would be
// asked or opened is told instead. Nil puts the real ones back.
void vlad_meeting_pretend(NSInteger (^status)(void), NSArray *(^events)(void), void (^done)(NSString *)) {
    pretend_status = [status copy];
    pretend_events = [events copy];
    pretend_done = [done copy];
}

static NSInteger meet_status(void) {
    if (pretend_status) return pretend_status();
    switch ([EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent]) {
        case EKAuthorizationStatusNotDetermined: return MEET_NOT_ASKED;
        case EKAuthorizationStatusFullAccess: return MEET_ALLOWED;
        default: return MEET_DENIED;
    }
}

// ---- the link of a call ----

// The link as it is opened, or nil if it is not one of a call: http or https,
// with a plain host that is that of the service and nothing before it.
static NSString *meet_call(NSString *text) {
    while (text.length && [@".,;:!?)" rangeOfString:[text substringFromIndex:text.length - 1]].location != NSNotFound)
        text = [text substringToIndex:text.length - 1];
    if (text.length > 2000) return nil;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        // A browser may read "\" as "/", and letters of other alphabets pass for ours.
        if (c <= 32 || c > 126 || c == '\\') return nil;
    }
    NSURL *url = vlad_address(text);
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"http"]) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    if (parts.user || parts.password) return nil;
    NSString *host = parts.percentEncodedHost.lowercaseString, *path = parts.percentEncodedPath;
    NSCharacterSet *plain = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789.-"];
    if (!host.length || [host rangeOfCharacterFromSet:plain.invertedSet].location != NSNotFound) return nil;
    BOOL (^of)(NSString *) = ^BOOL(NSString *site) { return [host isEqualToString:site] || [host hasSuffix:[@"." stringByAppendingString:site]]; };
    BOOL (^at)(NSArray<NSString *> *) = ^BOOL(NSArray<NSString *> *starts) {
        for (NSString *start in starts) if ([path hasPrefix:start] && path.length > start.length) return YES;
        return NO;
    };
    BOOL call = NO;
    if ([host isEqualToString:@"meet.google.com"]) call = path.length > 1;
    else if (of(@"zoom.us") || of(@"zoomgov.com")) call = at(@[@"/j/", @"/my/", @"/w/", @"/wc/", @"/s/"]);
    else if ([host isEqualToString:@"teams.microsoft.com"] || [host isEqualToString:@"teams.microsoft.us"])
        call = at(@[@"/l/meetup-join/", @"/meet/"]);
    else if ([host isEqualToString:@"teams.live.com"]) call = at(@[@"/meet/"]);
    else if (of(@"webex.com")) {
        for (NSString *mark in @[@"/j.php", @"/meet/", @"/join/", @"/m/", @"/wbxmjs/"]) if ([path containsString:mark]) call = YES;
    }
    return call ? text : nil;
}

// The first link of a call in the address, the place or the notes, in that order.
NSString *vlad_meeting_link(NSString *url, NSString *location, NSString *notes) {
    static NSRegularExpression *web;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        web = [NSRegularExpression regularExpressionWithPattern:@"https?://[^\\s<>\"'`{}|^\\[\\]]+" options:NSRegularExpressionCaseInsensitive error:nil];
    });
    if (notes.length > MEET_NOTES) notes = [notes substringToIndex:MEET_NOTES];
    for (NSString *text in @[url ?: @"", location ?: @"", notes ?: @""]) {
        NSString *read = [text stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
        for (NSTextCheckingResult *found in [web matchesInString:read options:0 range:NSMakeRange(0, read.length)]) {
            NSString *call = meet_call([read substringWithRange:found.range]);
            if (call) return call;
        }
    }
    return nil;
}

// ---- the events as Blood reads them ----

// Milliseconds on the clock of the wall here, as "vlad_now".
static uint64_t meet_local(NSDate *date) {
    return (uint64_t)((date.timeIntervalSince1970 + [NSTimeZone.localTimeZone secondsFromGMTForDate:date]) * 1000);
}

static NSString *meet_field(NSString *text) {
    return [[text ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@""];
}

// Where Calendar shows that event.
static NSString *meet_place(EKEvent *event) {
    NSCharacterSet *plain = NSCharacterSet.URLPathAllowedCharacterSet;
    BOOL again = event.hasRecurrenceRules || event.isDetached;
    NSString *ident = again ? event.calendarItemIdentifier : event.eventIdentifier;
    if (!ident.length) return @"";
    NSString *when = @"";
    if (again) {
        NSDateFormatter *utc = [NSDateFormatter new];
        utc.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        utc.dateFormat = @"yyyyMMdd'T'HHmmss'Z'";
        when = [[utc stringFromDate:event.startDate] stringByAppendingString:@"/"];
    }
    return [NSString stringWithFormat:@"ical://ekevent/%@%@?method=show&options=more", when,
        [ident stringByAddingPercentEncodingWithAllowedCharacters:plain]];
}

// A first line and then one per event: what tells it apart, when it starts and
// ends in UTC and by the clock here, what rules it out, the link of its call,
// where Calendar shows it and its title. The soonest first.
NSString *vlad_meeting_lines(NSArray *events) {
    NSMutableString *out = [NSMutableString stringWithString:@"1\n"];
    NSArray *sorted = [events sortedArrayUsingComparator:^NSComparisonResult(EKEvent *a, EKEvent *b) { return [a.startDate compare:b.startDate]; }];
    NSDate *now = NSDate.date;
    NSUInteger count = 0;
    for (EKEvent *event in sorted) {
        if (!event.startDate || !event.endDate || [event.endDate compare:now] != NSOrderedDescending) continue;
        if (count++ == MEET_MOST) break;
        int flags = (event.allDay ? MEET_ALL_DAY : 0) | (event.status == EKEventStatusCanceled ? MEET_CANCELED : 0);
        for (EKParticipant *one in event.attendees)
            if (one.isCurrentUser && one.participantStatus == EKParticipantStatusDeclined) flags |= MEET_DECLINED;
        [out appendFormat:@"%@\t%llu\t%llu\t%llu\t%llu\t%d\t%@\t%@\t%@\n", meet_field(event.calendarItemIdentifier),
            (unsigned long long)(event.startDate.timeIntervalSince1970 * 1000), (unsigned long long)(event.endDate.timeIntervalSince1970 * 1000),
            meet_local(event.startDate), meet_local(event.endDate), flags,
            vlad_meeting_link(event.URL.absoluteString, event.location, event.notes) ?: @"", meet_place(event), vlad_reach_clean(event.title ?: @"")];
    }
    return out;
}

// ---- reading ----

static void meet_publish(uint64_t mine, NSString *text) {
    if (mine != turn) return;
    listed = [text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    vlad_tell(VLAD_MEETING, 0, 0);
}

// Reads today and tomorrow, if it is allowed, and says how that stands. It never
// asks. From then on a change in the calendar is told, until "forget".
uint64_t vlad_meeting_ask(void) {
    @autoreleasepool {
        NSInteger status = meet_status();
        if (status != MEET_ALLOWED) {
            listed = nil;
            return status;
        }
        uint64_t mine = ++turn;
        if (!watching) watching = [NSNotificationCenter.defaultCenter addObserverForName:EKEventStoreChangedNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { vlad_tell(VLAD_MEETING_CHANGED, 0, 0); }];
        if (pretend_events) {
            NSArray *events = pretend_events();
            dispatch_async(dispatch_get_main_queue(), ^{ meet_publish(mine, vlad_meeting_lines(events)); });
            return status;
        }
        if (!queue) queue = dispatch_queue_create("vlad.meeting", DISPATCH_QUEUE_SERIAL);
        dispatch_async(queue, ^{
            @autoreleasepool {
                if (!store) store = [EKEventStore new];
                NSCalendar *here = NSCalendar.currentCalendar;
                NSDate *from = [here startOfDayForDate:NSDate.date];
                NSDate *to = [here dateByAddingUnit:NSCalendarUnitDay value:2 toDate:from options:0];
                NSString *text = vlad_meeting_lines([store eventsMatchingPredicate:[store predicateForEventsWithStartDate:from endDate:to calendars:nil]]);
                dispatch_async(dispatch_get_main_queue(), ^{ meet_publish(mine, text); });
            }
        });
        return status;
    }
}

// Writes what was read into "out" and says how many bytes it has, fitting or not.
uint64_t vlad_meeting_take(uint8_t *out, size_t cap) {
    if (listed.length && listed.length <= cap) memcpy(out, listed.bytes, listed.length);
    return listed.length;
}

uint64_t vlad_meeting_forget(void) {
    @autoreleasepool {
        turn++;
        listed = nil;
        if (watching) [NSNotificationCenter.defaultCenter removeObserver:watching];
        watching = nil;
        if (queue) dispatch_async(queue, ^{ store = nil; });
        return 1;
    }
}

// ---- what is done ----

static void meet_ask_access(void) {
    EKEventStore *asking = [EKEventStore new];
    [asking requestFullAccessToEventsWithCompletion:^(BOOL granted, NSError *error) {
        // The store lives until the answer.
        (void)asking;
        dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_MEETING_CHANGED, 0, 0); });
    }];
}

// Asks for the calendar, opens the place where it is allowed, or shows an event
// of "meet_place" in Calendar.
uint64_t vlad_meeting_do(uint64_t what, const uint8_t *text, size_t n) {
    @autoreleasepool {
        NSString *said = vlad_string(text, n);
        if (what == MEET_ASK) {
            if (pretend_done) pretend_done(@"ask");
            else if (meet_status() == MEET_NOT_ASKED) meet_ask_access();
            return 1;
        }
        NSString *address = what == MEET_SETTINGS ? @"x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars" : said;
        if (what != MEET_SETTINGS && (what != MEET_SHOW || (said.length && ![said hasPrefix:@"ical://ekevent/"]))) return 0;
        if (pretend_done) {
            pretend_done(address);
            return 1;
        }
        NSURL *url = address.length ? [NSURL URLWithString:address] : nil;
        if (url && [NSWorkspace.sharedWorkspace openURL:url]) return 1;
        NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.iCal"];
        if (what != MEET_SHOW || !app) return 0;
        [NSWorkspace.sharedWorkspace openApplicationAtURL:app configuration:NSWorkspaceOpenConfiguration.configuration completionHandler:nil];
        return 1;
    }
}
