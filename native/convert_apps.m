// A PDF as faithful as the program that knows the document: Pages for Word's and
// Keynote for PowerPoint's. Not Word itself, which asks for access to every new
// folder. They are given a copy, and only that copy is closed.
#import <AppKit/AppKit.h>
#include <unistd.h>

#import "convert.h"
#import "zip.h"

/// Long enough to start it and answer what macOS asks the first time.
static const NSTimeInterval APP_MOST = 180;

static NSString *vlad_app_of(NSString *source) {
    return vlad_kind(source) == VladSlides ? @"com.apple.Keynote" : @"com.apple.Pages";
}

NSUInteger vlad_apps(void) {
    NSWorkspace *all = NSWorkspace.sharedWorkspace;
    return ([all URLForApplicationWithBundleIdentifier:@"com.apple.Pages"] ? VLAD_PAGES : 0)
        | ([all URLForApplicationWithBundleIdentifier:@"com.apple.Keynote"] ? VLAD_KEYNOTE : 0);
}

// Asked before anything is opened: the first thing Keynote is told must not come
// while it opens a document, or it loses count of them until it is closed.
static NSArray<NSString *> *vlad_ready(NSString *app) {
    return @[@"-e", [NSString stringWithFormat:@"with timeout of %.0f seconds\n"
        "tell application id \"%@\"\n"
        "repeat 80 times\n"
        "try\n"
        "count of documents\n"
        "return\n"
        "on error said number n\n"
        "if n is -1743 then error said number n\n"
        "end try\n"
        "delay 0.25\n"
        "end repeat\n"
        "end tell\nend timeout\nerror \"not ready\"", APP_MOST, app]];
}

// Closes the copy, named like no other, once it is open: after a PDF of it if
// "out" is said. The names come as arguments, never as part of the script.
static NSArray<NSString *> *vlad_script(NSString *app, NSString *called, NSString *out) {
    NSString *script = [NSString stringWithFormat:@"on run argv\n"
        "with timeout of %.0f seconds\n"
        "tell application id \"%@\"\n"
        "set d to missing value\n"
        "repeat %d times\n"
        "repeat with one in (get documents)\n"
        "if name of one starts with (item 1 of argv) then set d to contents of one\n"
        "end repeat\n"
        "if d is not missing value then exit repeat\n"
        "delay 0.25\n"
        "end repeat\n"
        "if d is not missing value then\n"
        "if item 2 of argv is not \"\" then export d to (POSIX file (item 2 of argv)) as PDF\n"
        "close d saving no\n"
        "else if item 2 of argv is not \"\" then\n"
        "error \"it never opened\"\n"
        "end if\n"
        "end tell\nend timeout\nend run", APP_MOST, app, out ? 360 : 24];
    return @[@"-e", script, called, out ?: @""];
}

// Fails if something stays open in it: what is there now is someone's.
static NSArray<NSString *> *vlad_idle(NSString *app) {
    return @[@"-e", [NSString stringWithFormat:@"with timeout of 5 seconds\n"
        "tell application id \"%@\"\n"
        "repeat 12 times\n"
        "if (count of documents) is 0 then return\n"
        "delay 0.25\n"
        "end repeat\n"
        "end tell\nend timeout\nerror \"in use\"", app]];
}

static BOOL vlad_open(NSString *app) { return [NSRunningApplication runningApplicationsWithBundleIdentifier:app].count > 0; }

// Asks it to leave, and waits: the next one must not find it leaving. Asked again
// now and then, as busy closing the copy it lets the first time pass.
static void vlad_leave_app(NSString *app) {
    for (int i = 0; i < 40 && vlad_open(app); i++) {
        if (i % 6 == 0) for (NSRunningApplication *one in [NSRunningApplication runningApplicationsWithBundleIdentifier:app]) [one terminate];
        usleep(250000);
    }
}

// Starts it with nothing open or, with a file, has the system open it there, which
// lets the app read it; a script could not. Out of sight if it was not there.
static BOOL vlad_launch(NSString *app, NSURL *file, BOOL hidden) {
    NSWorkspace *all = NSWorkspace.sharedWorkspace;
    NSURL *program = [all URLForApplicationWithBundleIdentifier:app];
    if (!program) return NO;
    NSWorkspaceOpenConfiguration *quiet = [NSWorkspaceOpenConfiguration configuration];
    quiet.activates = NO;
    quiet.hides = hidden;
    quiet.addsToRecentItems = NO;
    // Its panel to choose a file would leave it deaf.
    quiet.arguments = @[@"-NSShowAppCentricOpenPanelInsteadOfUntitledFile", @"NO"];
    dispatch_semaphore_t opened = dispatch_semaphore_create(0);
    __block BOOL right = NO;
    void (^done)(NSRunningApplication *, NSError *) = ^(NSRunningApplication *running, NSError *wrong) {
        right = running != nil;
        dispatch_semaphore_signal(opened);
    };
    if (file) [all openURLs:@[file] withApplicationAtURL:program configuration:quiet completionHandler:done];
    else [all openApplicationAtURL:program configuration:quiet completionHandler:done];
    return !dispatch_semaphore_wait(opened, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC)) && right;
}

NSString *vlad_faithful(VladJob *job, NSString *source, NSString *out, NSString *scratch) {
    NSString *app = vlad_app_of(source), *name = vlad_kind(source) == VladSlides ? @"Keynote" : @"Pages", *run = @"/usr/bin/osascript";
    // One that is damaged or has a password would leave it asking, with nobody to see.
    if ([@[@"docx", @"pptx"] containsObject:vlad_format_of(source)] && ![VladZip open:source]) return vlad_unopened(source);
    NSString *called = [@"vlad-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSString *copy = [[scratch stringByAppendingPathComponent:called] stringByAppendingPathExtension:source.pathExtension];
    NSError *error = nil;
    if (![NSFileManager.defaultManager copyItemAtPath:source.stringByResolvingSymlinksInPath toPath:copy error:&error]) {
        return vlad_why(error, vlad_both(@"Couldn't read the file", @"No se pudo leer el archivo"));
    }
    // One at a time: another job would find the app leaving.
    static dispatch_semaphore_t turn;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ turn = dispatch_semaphore_create(1); });
    while (dispatch_semaphore_wait(turn, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4))) {
        if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    }
    BOOL was = vlad_open(app), started = was || vlad_launch(app, nil, YES), asked = NO;
    NSString *unopened = vlad_both([@"Couldn't open " stringByAppendingString:name], [@"No se pudo abrir " stringByAppendingString:name]);
    NSString *why = started ? vlad_run(job, run, vlad_ready(app), scratch, APP_MOST) : unopened;
    if (!why) {
        [job report:0.3];
        asked = YES;
        why = vlad_launch(app, [NSURL fileURLWithPath:copy], !was) ? vlad_run(job, run, vlad_script(app, called, out), scratch, APP_MOST) : unopened;
        // Stopped halfway, the copy may still be open, or about to: taken away before
        // that, the app would stay complaining. A job of its own: this one may be cancelled.
        if (why) vlad_run([VladJob new], run, vlad_script(app, called, nil), scratch, 12);
    } else if (started && !job.cancelled) {
        NSString *said = [NSString stringWithContentsOfFile:[scratch stringByAppendingPathComponent:@"vlad-errores.txt"]
            encoding:NSUTF8StringEncoding error:nil];
        if ([said containsString:@"-1743"]) {
            why = vlad_both([NSString stringWithFormat:@"Allow Vlad to use %@ in Settings → Privacy → Automation", name],
                [NSString stringWithFormat:@"Permite que Vlad use %@ en Ajustes → Privacidad → Automatización", name]);
        }
    }
    // Left as it was found, unless someone opened something meanwhile.
    if (!was && started && (!asked || !vlad_run([VladJob new], run, vlad_idle(app), scratch, 8))) vlad_leave_app(app);
    dispatch_semaphore_signal(turn);
    // Its name, and not that of what carries the order.
    return [vlad_in(why, NO) hasPrefix:@"osascript"]
        ? vlad_both([name stringByAppendingString:@" couldn't convert it"], [name stringByAppendingString:@" no pudo convertirlo"]) : why;
}
