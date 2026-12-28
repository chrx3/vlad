// Checks the native side of the calendar (native/meeting.m) without ever asking
// for it, reading it or opening anything: the permission and the events are made
// up here, objects of its own that answer as those of EventKit do.
//
//   sh tools/check.sh
#import <EventKit/EventKit.h>
#include <stdint.h>

#import "vlad.h"

uint64_t vlad_heard(uint64_t *out, size_t cap);

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

@interface Guest : NSObject
@property BOOL isCurrentUser;
@property NSInteger participantStatus;
@end
@implementation Guest
@end

@interface Made : NSObject
@property NSDate *startDate, *endDate;
@property NSString *title, *location, *notes, *calendarItemIdentifier, *eventIdentifier;
@property NSURL *URL;
@property (getter=isAllDay) BOOL allDay;
@property BOOL hasRecurrenceRules, isDetached;
@property NSInteger status;
@property NSArray *attendees;
@end
@implementation Made
@end

static Made *event(NSString *name, double minutes) {
    Made *made = [Made new];
    made.title = name;
    made.calendarItemIdentifier = made.eventIdentifier = [name stringByAppendingString:@"-id"];
    made.startDate = [NSDate dateWithTimeIntervalSinceNow:minutes * 60];
    made.endDate = [made.startDate dateByAddingTimeInterval:1800];
    return made;
}

// The fields of the line of an event, nil if it is not listed.
static NSArray<NSString *> *line(NSString *all, NSString *title) {
    for (NSString *one in [all componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *f = [one componentsSeparatedByString:@"\t"];
        if (f.count == 9 && [f[8] isEqualToString:title]) return f;
    }
    return nil;
}

static void links(void) {
    for (NSString *good in @[@"https://meet.google.com/abc-defg-hij", @"https://us02web.zoom.us/j/5550100?pwd=x", @"https://zoom.us/my/room",
             @"http://zoom.us/j/1", @"https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0",
             @"https://teams.live.com/meet/934", @"https://acme.webex.com/acme/j.php?MTID=m1", @"https://acme.webex.com/meet/room",
             @"HTTPS://MEET.GOOGLE.COM/abc"]) {
        check([vlad_meeting_link(good, nil, nil) isEqualToString:good], good.UTF8String);
    }
    for (NSString *bad in @[@"https://meet.google.com.malo.example/abc", @"https://malomeet.google.com/abc", @"https://meet-google.com/abc",
             @"https://meet.google.com@malo.example/abc", @"https://malo.example@meet.google.com/abc", @"https://malo.example/https://",
             @"https://zoom.us.malo.example/j/1", @"https://evilzoom.us/j/1", @"https://zoom.us/pricing", @"https://meet.google.com/",
             @"https://m\u0435et.google.com/abc", @"https://malo.example\\@meet.google.com/abc", @"https://malo.example%2F.zoom.us/j/1",
             @"javascript://meet.google.com/%0Aalert(1)", @"file://meet.google.com/abc", @"ftp://zoom.us/j/1", @"meet.google.com/abc",
             @"https://teams.microsoft.com/downloads", @"https://webex.com.malo.example/meet/x"]) {
        check(vlad_meeting_link(bad, bad, bad) == nil, bad.UTF8String);
    }
    check([vlad_meeting_link(nil, @"Room 4, https://zoom.us/j/2.", @"https://zoom.us/j/3") isEqualToString:@"https://zoom.us/j/2"],
        "the place goes before the notes, without the full stop after it");
    check([vlad_meeting_link(@"https://example.com/agenda", nil,
              @"Agenda: https://docs.example.com/x\nJoin: <https://teams.microsoft.com/l/meetup-join/a?b=1&amp;c=2>")
              isEqualToString:@"https://teams.microsoft.com/l/meetup-join/a?b=1&c=2"],
        "another address is passed over, and one of HTML notes is read");
    check(vlad_meeting_link(nil, nil, nil) == nil, "with nothing there is no link");
}

static void lines(void) {
    Made *plain = event(@"Plain", 30), *call = event(@"Call", 10), *over = event(@"Over", -90), *whole = event(@"Whole", 5);
    Made *off = event(@"Off", 20), *no = event(@"No", 25), *weekly = event(@"Weekly", 40);
    call.notes = @"https://meet.google.com/abc-defg-hij";
    call.title = @"Call\twith\na tab\u202E";
    whole.allDay = YES;
    off.status = EKEventStatusCanceled;
    Guest *me = [Guest new], *them = [Guest new];
    me.isCurrentUser = YES;
    me.participantStatus = EKParticipantStatusDeclined;
    them.participantStatus = EKParticipantStatusAccepted;
    no.attendees = @[them, me];
    plain.attendees = @[them];
    weekly.hasRecurrenceRules = YES;
    NSString *all = vlad_meeting_lines(@[plain, call, over, whole, off, no, weekly]);
    check([all hasPrefix:@"1\n"] && !line(all, @"Over"), "a first line, and what has ended is not there");
    NSArray<NSString *> *p = line(all, @"Plain");
    check([p[0] isEqualToString:@"Plain-id"] && llabs(p[1].longLongValue - (long long)(plain.startDate.timeIntervalSince1970 * 1000)) < 2
        && p[2].longLongValue - p[1].longLongValue == 1800000, "when it starts and ends, in UTC");
    check(p[3].longLongValue - p[1].longLongValue == [NSTimeZone.localTimeZone secondsFromGMTForDate:plain.startDate] * 1000,
        "and by the clock here");
    check([p[5] isEqualToString:@"0"] && [p[6] isEqualToString:@""] && [p[7] isEqualToString:@"ical://ekevent/Plain-id?method=show&options=more"],
        "one with nothing has no mark nor link, and says where Calendar shows it");
    NSArray *c = nil;
    for (NSString *one in [all componentsSeparatedByString:@"\n"]) {
        NSArray *f = [one componentsSeparatedByString:@"\t"];
        if (f.count == 9 && [f[0] isEqualToString:@"Call-id"]) c = f;
    }
    check([c[6] isEqualToString:@"https://meet.google.com/abc-defg-hij"] && [c[8] rangeOfString:@"\u202E"].length == 0,
        "the link of its notes, and a title on one line with nothing that turns it");
    check([line(all, @"Whole")[5] isEqualToString:@"1"] && [line(all, @"Off")[5] isEqualToString:@"2"] && [line(all, @"No")[5] isEqualToString:@"4"],
        "all day, canceled and declined are marked");
    check([line(all, @"Weekly")[7] rangeOfString:@"Z/Weekly-id?"].length > 0, "one that repeats is shown at its day");
    check([all rangeOfString:@"Call-id"].location < [all rangeOfString:@"Plain-id"].location, "the soonest first");
}

// Waits for news of that kind.
static BOOL heard(uint64_t kind, double seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    do {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        uint64_t news[3];
        while (vlad_heard(news, 3)) if (news[0] == kind) return YES;
    } while (until.timeIntervalSinceNow > 0);
    return NO;
}

static NSString *taken(void) {
    NSMutableData *data = [NSMutableData dataWithLength:vlad_meeting_take(NULL, 0)];
    vlad_meeting_take(data.mutableBytes, data.length);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static uint64_t done(uint64_t what, NSString *text) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_meeting_do(what, data.bytes, data.length);
}

static void reading(void) {
    __block NSInteger status = 0;
    __block int reads = 0;
    NSMutableArray *said = [NSMutableArray array];
    vlad_meeting_pretend(^{ return status; }, ^{ reads++; return @[event(@"Soon", 15)]; }, ^(NSString *what) { [said addObject:what]; });

    check(vlad_meeting_ask() == 0 && !heard(VLAD_MEETING, 0.2) && !reads && !said.count,
        "not asked yet: nothing is read, and opening asks for nothing");
    status = 2;
    check(vlad_meeting_ask() == 2 && !reads && !vlad_meeting_take(NULL, 0), "denied: nothing is read");
    status = 1;
    check(vlad_meeting_ask() == 1 && heard(VLAD_MEETING, 2) && line(taken(), @"Soon") != nil, "allowed: it is read and told");
    [NSNotificationCenter.defaultCenter postNotificationName:EKEventStoreChangedNotification object:nil];
    check(heard(VLAD_MEETING_CHANGED, 2), "a change of the calendar is told while it is held");
    vlad_meeting_forget();
    check(!vlad_meeting_take(NULL, 0), "closing lets go of what was read");
    [NSNotificationCenter.defaultCenter postNotificationName:EKEventStoreChangedNotification object:nil];
    check(!heard(VLAD_MEETING_CHANGED, 0.3), "and a change then wakes nothing");
    vlad_meeting_ask();
    vlad_meeting_forget();
    check(!heard(VLAD_MEETING, 0.3) && !vlad_meeting_take(NULL, 0), "what arrives after closing is dropped");

    check(done(1, @"") && done(2, @"") && done(3, @"ical://ekevent/a?method=show&options=more"), "asking, System Settings and Calendar");
    check([said isEqualToArray:@[@"ask", @"x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars",
        @"ical://ekevent/a?method=show&options=more"]], "each to its place");
    check(!done(3, @"https://example.com") && !done(9, @"") && said.count == 3, "and nothing else is opened");
    vlad_meeting_pretend(nil, nil, nil);
}

int main(void) {
    @autoreleasepool {
        links();
        lines();
        reading();
    }
    printf("%s\n", failed ? "FAILED" : "all good");
    return failed != 0;
}
