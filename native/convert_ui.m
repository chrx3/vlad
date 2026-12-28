// What Blood asks of the converter. Paths stay on this side: Blood says what was
// chosen and gets back names, formats and how the job goes.
#import <AppKit/AppKit.h>
#include <string.h>

#import "convert.h"

static NSArray<NSString *> *vlad_chosen;
// Copied text waiting to be a file, and whether it is Markdown.
static NSString *vlad_words;
static BOOL vlad_marked;
static NSString *vlad_hint;
// Jobs by number, the running one and those that ended.
static NSMutableDictionary<NSNumber *, VladJob *> *vlad_jobs;

static uint64_t vlad_give(NSString *text, uint8_t *out, size_t cap) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    // Cut at a whole line, or a half character would garble it all.
    size_t n = data.length;
    if (n > cap) {
        n = cap;
        while (n && ((const char *)data.bytes)[n - 1] != '\n') n--;
    }
    if (out && n) memcpy(out, data.bytes, n);
    return n;
}

static NSString *vlad_one_line(NSString *s) {
    s = [[s componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
    if (s.length > 90) {
        s = [[s substringWithRange:[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 90)]] stringByAppendingString:@"…"];
    }
    return s;
}

static NSArray<NSString *> *vlad_paths(NSString *lines) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *path in [lines componentsSeparatedByString:@"\n"]) if (path.length) [paths addObject:path];
    return paths;
}

// What a choice stands for, as names the offers can read.
static NSArray<NSString *> *vlad_like(uint64_t kind, NSString *what) {
    if (kind == VLAD_FROM_TEXT) return @[@"texto.txt"];
    if (kind == VLAD_FROM_MARKDOWN) return @[@"texto.md"];
    return vlad_paths(what);
}

static NSString *vlad_lines(NSArray<VladOffer *> *offers) {
    NSMutableString *out = [NSMutableString string];
    for (VladOffer *o in offers) [out appendFormat:@"%@\t%@\t%@\n", o.format, o.label, o.note];
    return out;
}

void vlad_select_files(NSArray<NSString *> *paths) {
    vlad_chosen = [paths copy];
    vlad_words = nil;
    vlad_hint = nil;
}

// The same for files with no folder of their own: what comes out goes to Downloads.
void vlad_select_loose(NSArray<NSString *> *paths) {
    vlad_select_files(paths);
    vlad_hint = paths.firstObject.lastPathComponent.stringByDeletingPathExtension;
}

// Chooses what to convert: copied text, the file of a copied image or some
// files. "named" is what results are called when they have no folder of their own.
uint64_t vlad_select(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m) {
    @autoreleasepool {
        NSString *content = vlad_string(what, n);
        if (!content.length) return 0;
        vlad_words = nil;
        vlad_marked = kind == VLAD_FROM_MARKDOWN;
        vlad_hint = nil;
        if (kind == VLAD_FROM_TEXT || kind == VLAD_FROM_MARKDOWN) {
            vlad_words = content;
            vlad_chosen = vlad_like(kind, content);
            vlad_hint = vlad_string(named, m);
        } else if (kind == VLAD_FROM_IMAGE) {
            vlad_chosen = @[content];
            vlad_hint = vlad_string(named, m);
        } else {
            vlad_chosen = vlad_paths(content);
        }
        return vlad_chosen.count;
    }
}

BOOL vlad_converts(NSArray<NSString *> *paths) { return vlad_offers(paths, vlad_tools() | vlad_apps()).count > 0; }

// What was chosen: "count<tab>name" and then "format<tab>label<tab>note" lines.
uint64_t vlad_offer(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (!vlad_chosen.count) return 0;
        NSString *name = vlad_hint.length ? vlad_hint : vlad_chosen[0].lastPathComponent;
        NSString *head = [NSString stringWithFormat:@"%lu\t%@\n", vlad_chosen.count, vlad_one_line(name)];
        return vlad_give([head stringByAppendingString:vlad_lines(vlad_offers(vlad_chosen, vlad_tools() | vlad_apps()))], out, cap);
    }
}

// The formats of a card's menu, choosing nothing.
uint64_t vlad_targets(uint64_t kind, const uint8_t *what, size_t n, uint8_t *out, size_t cap) {
    @autoreleasepool {
        return vlad_give(vlad_lines(vlad_offers(vlad_like(kind, vlad_string(what, n)), vlad_tools() | vlad_apps())), out, cap);
    }
}

// Starts converting what was chosen. Zero if there is nothing.
uint64_t vlad_convert(const uint8_t *format, size_t n) {
    @autoreleasepool {
        NSString *to = vlad_string(format, n);
        if (!vlad_chosen.count || !to.length) return 0;
        NSArray *sources = vlad_chosen;
        NSString *made = nil;
        if (vlad_words) {
            made = [NSTemporaryDirectory() stringByAppendingPathComponent:
                [@"vlad-texto-" stringByAppendingString:NSUUID.UUID.UUIDString]];
            [NSFileManager.defaultManager createDirectoryAtPath:made withIntermediateDirectories:YES
                attributes:@{NSFilePosixPermissions: @0700} error:nil];
            NSString *path = [made stringByAppendingPathComponent:vlad_marked ? @"texto.md" : @"texto.txt"];
            // If it cannot be written, the job says why.
            [vlad_words writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
            sources = @[path];
        }
        if (!vlad_jobs) vlad_jobs = [NSMutableDictionary dictionary];
        VladJob *job = vlad_start(sources, to, vlad_hint, ^(VladJob *j, double part) {
            vlad_tell(VLAD_CONVERTING, j.number, (uint64_t)(part * 100));
        }, ^(VladJob *j) {
            if (made) [NSFileManager.defaultManager removeItemAtPath:made error:nil];
            vlad_tell(VLAD_CONVERTED, j.number, j.status);
        });
        // Quitting halfway never reaches the end above: the copied text goes with
        // the rest of what the job made.
        if (made) @synchronized (job) { [job.scratch addObject:made]; }
        vlad_jobs[@(job.number)] = job;
        return job.number;
    }
}

uint64_t vlad_convert_cancel(uint64_t number) {
    [vlad_jobs[@(number)] cancel];
    return 1;
}

// How a job ended: "downloads<tab>count<tab>name of the first" and why it
// failed, if it did.
uint64_t vlad_convert_result(uint64_t number, uint8_t *out, size_t cap) {
    @autoreleasepool {
        VladJob *job = vlad_jobs[@(number)];
        if (!job.finished) return 0;
        NSString *why = job.failures.firstObject ?: @"";
        if (job.failures.count > 1) why = [why stringByAppendingFormat:vlad_say(@" (and %lu more)", @" (y %lu más)"), job.failures.count - 1];
        NSString *text = [NSString stringWithFormat:@"%d\t%lu\t%@\n%@\n", job.moved, job.outputs.count,
            vlad_one_line(job.outputs.firstObject.lastPathComponent ?: @""), vlad_one_line(why)];
        return vlad_give(text, out, cap);
    }
}

// The format of some files as a badge says it, empty if they are of several.
static NSString *vlad_badge(NSArray<NSString *> *paths) {
    NSString *one = nil;
    for (NSString *path in paths) {
        NSString *file = path;
        BOOL folder = NO;
        // The pages or sheets of one file are in a folder of their own.
        if ([NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&folder] && folder && !path.pathExtension.length) {
            file = [NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:nil].firstObject ?: path;
        }
        NSString *format = file.pathExtension.uppercaseString;
        if (one && ![one isEqualToString:format]) return @"";
        one = format;
    }
    return one ?: @"";
}

// What the list of converted files keeps of a job, in one line:
// "from<tab>to<tab>count<tab>name" and a path in each part after that. Nothing is
// written if it does not fit: it says how much room it takes.
uint64_t vlad_convert_record(uint64_t number, uint8_t *out, size_t cap) {
    @autoreleasepool {
        VladJob *job = vlad_jobs[@(number)];
        if (!job.finished || !job.outputs.count) return 0;
        NSString *name = job.hint.length ? job.hint : job.sources.firstObject.lastPathComponent.stringByDeletingPathExtension;
        NSString *to = vlad_badge(job.outputs);
        NSMutableString *line = [NSMutableString stringWithFormat:@"%@\t%@\t%lu\t%@", vlad_one_line(vlad_badge(job.sources)),
            to.length ? vlad_one_line(to) : @"—", job.sources.count, vlad_one_line(name)];
        // A name with a tab or a line break would be read as two.
        for (NSString *path in job.outputs) {
            if ([path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound) [line appendFormat:@"\t%@", path];
        }
        [line appendString:@"\n"];
        NSUInteger needed = [line lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        return needed > cap ? needed : vlad_give(line, out, cap);
    }
}

// Asks for files with the system's panel. What is chosen counts as dropped.
uint64_t vlad_convert_pick(void) {
    static BOOL asking;
    if (asking) return 0;
    asking = YES;
    vlad_later(^{
        NSRunningApplication *before = NSWorkspace.sharedWorkspace.frontmostApplication;
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.title = vlad_say(@"Convert Files", @"Convertir archivos");
        panel.message = vlad_say(@"Choose what to convert.", @"Elige lo que quieres convertir.");
        panel.prompt = vlad_say(@"Choose", @"Elegir");
        panel.allowsMultipleSelection = YES;
        panel.level = NSModalPanelWindowLevel;
        [NSApp activateIgnoringOtherApps:YES];
        [panel beginWithCompletionHandler:^(NSModalResponse said) {
            asking = NO;
            NSArray<NSString *> *paths = [panel.URLs valueForKey:@"path"];
            [before activateWithOptions:0];
            if (said != NSModalResponseOK || !paths.count) return;
            vlad_select_files(paths);
            vlad_tell(VLAD_DROPPED, paths.count, 0);
        }];
        [panel makeKeyAndOrderFront:nil];
    });
    return 1;
}

uint64_t vlad_convert_reveal(uint64_t number) {
    @autoreleasepool {
        NSMutableArray<NSURL *> *found = [NSMutableArray array];
        for (NSString *path in vlad_jobs[@(number)].outputs) {
            if ([NSFileManager.defaultManager fileExistsAtPath:path]) [found addObject:[NSURL fileURLWithPath:path]];
        }
        if (!found.count) return 0;
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:found];
        return 1;
    }
}

// The results leave the panel as any files of a card do.
uint64_t vlad_convert_drag(uint64_t number) {
    @autoreleasepool {
        NSData *paths = [[vlad_jobs[@(number)].outputs componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        if (!paths.length) return 0;
        return vlad_drag(VLAD_FILES, paths.bytes, paths.length, NULL, 0, NULL, 0);
    }
}
