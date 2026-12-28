// The converter: what each file can become, and jobs that run in the background,
// write beside the original (or in Downloads) and never over anything.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>

#import "convert.h"

@implementation VladOffer
@end

// ---- kinds ----

static NSString *vlad_extension(NSString *path) {
    NSString *e = path.pathExtension.lowercaseString;
    NSDictionary *same = @{@"jpeg": @"jpg", @"jpe": @"jpg", @"tif": @"tiff", @"heif": @"heic", @"htm": @"html",
        @"markdown": @"md", @"mdown": @"md", @"mkd": @"md", @"text": @"txt", @"aif": @"aiff", @"aifc": @"aiff"};
    return same[e] ?: e;
}

VladKind vlad_kind(NSString *path) {
    static NSDictionary<NSString *, NSNumber *> *known;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *all = [NSMutableDictionary dictionary];
        void (^put)(VladKind, NSString *) = ^(VladKind kind, NSString *list) {
            for (NSString *e in [list componentsSeparatedByString:@" "]) all[e] = @(kind);
        };
        put(VladPicture, @"png jpg heic tiff gif bmp webp avif jp2 psd tga ico icns exr");
        put(VladDrawing, @"svg");
        put(VladRawPhoto, @"dng cr2 cr3 crw nef nrw arw raf orf rw2 pef srw 3fr erf");
        put(VladPlain, @"txt log");
        put(VladMarkdown, @"md");
        put(VladRich, @"rtf rtfd");
        put(VladWord, @"doc docx odt");
        put(VladWeb, @"html webarchive");
        put(VladPDF, @"pdf");
        put(VladCSV, @"csv");
        put(VladTSV, @"tsv");
        put(VladJSON, @"json");
        put(VladAudio, @"m4a mp3 wav aiff caf aac flac m4b");
        put(VladVideo, @"mov mp4 m4v 3gp");
        put(VladOtherVideo, @"mkv webm avi wmv flv mpg mpeg");
        put(VladOtherAudio, @"ogg oga opus wma amr");
        put(VladSheets, @"xls xlsx ods");
        put(VladSlides, @"ppt pptx odp");
        known = all;
    });
    NSString *e = vlad_extension(path);
    if (known[e]) return known[e].integerValue;
    // Source code and the like: plain text by what the system knows of the name.
    UTType *type = e.length ? [UTType typeWithFilenameExtension:e] : nil;
    if (type && !type.dynamic && ([type conformsToType:UTTypeSourceCode] || [type conformsToType:UTTypePlainText])) return VladPlain;
    return VladUnknown;
}

/// The format a file already is, as offers name them. Every image of the history is
/// called ".png", and one made smaller is not one.
NSString *vlad_format_of(NSString *path) {
    NSString *e = vlad_extension(path);
    if (![e isEqualToString:@"png"]) return e;
    return vlad_picture_kind([NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil]) ?: e;
}

// ---- what each kind can become ----

static VladOffer *vlad_offer_of(NSString *format, NSString *label, NSString *note) {
    VladOffer *o = [VladOffer new];
    o.format = format;
    o.label = label;
    o.note = note;
    return o;
}

// The image types this Mac writes, among those worth offering, in order.
static NSArray<NSArray *> *vlad_writers(void) {
    static NSArray *found;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *can = CFBridgingRelease(CGImageDestinationCopyTypeIdentifiers());
        NSArray *wanted = @[
            @[@"png", @"PNG", @"public.png"], @[@"jpg", @"JPG", @"public.jpeg"], @[@"heic", @"HEIC", @"public.heic"],
            @[@"tiff", @"TIFF", @"public.tiff"], @[@"gif", @"GIF", @"com.compuserve.gif"], @[@"bmp", @"BMP", @"com.microsoft.bmp"],
            @[@"pdf", @"PDF", @"com.adobe.pdf"], @[@"icns", @"ICNS", @"com.apple.icns"], @[@"avif", @"AVIF", @"public.avif"],
            @[@"jp2", @"JPEG 2000", @"public.jpeg-2000"], @[@"psd", @"PSD", @"com.adobe.photoshop-image"],
            @[@"ico", @"ICO", @"com.microsoft.ico"], @[@"tga", @"TGA", @"com.truevision.tga-image"],
        ];
        NSMutableArray *kept = [NSMutableArray array];
        for (NSArray *one in wanted) if ([can containsObject:one[2]]) [kept addObject:one];
        found = kept;
    });
    return found;
}

// A scanned TIFF may hold several pages: a PDF takes them all, the formats of
// one image give one each, and an icon only the first.
static BOOL vlad_has_pages(NSString *path) {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    BOOL several = from && CGImageSourceGetCount(from) > 1 && !vlad_retina(from, NULL);
    if (from) CFRelease(from);
    return several;
}

static NSString *vlad_first_page(void) { return vlad_say(@"First page only", @"Solo la 1.ª página"); }
static NSString *vlad_per_sheet(void) { return vlad_say(@"Per sheet", @"Por hoja"); }
static NSString *vlad_per_page(void) { return vlad_say(@"Per page", @"Por página"); }

// Whether a GIF, still for the rest, has more than one frame.
static BOOL vlad_moves(NSString *path) {
    CGImageSourceRef from = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    BOOL moves = from && CGImageSourceGetCount(from) > 1;
    if (from) CFRelease(from);
    return moves;
}

/// The formats that take all that was chosen into a single file.
static BOOL vlad_joins(NSString *format) { return [@[@"pdf1", @"pptx1"] containsObject:format]; }

static NSArray<VladOffer *> *vlad_offers_of(NSString *path, NSUInteger tools) {
    VladKind kind = vlad_kind(path);
    NSString *own = vlad_format_of(path);
    NSMutableArray<VladOffer *> *all = [NSMutableArray array];
    void (^add)(NSString *, NSString *, NSString *) = ^(NSString *format, NSString *label, NSString *note) {
        if (![format isEqualToString:own]) [all addObject:vlad_offer_of(format, label, note)];
    };
    BOOL ffmpeg = (tools & VLAD_FFMPEG) != 0, pandoc = (tools & VLAD_PANDOC) != 0, office = (tools & VLAD_OFFICE) != 0;
    switch (kind) {
        case VladPicture: case VladDrawing: case VladRawPhoto: {
            BOOL clear = [@[@"png", @"gif", @"tiff", @"webp", @"avif", @"heic", @"svg", @"icns", @"ico", @"psd", @"tga", @"exr", @"jp2"]
                containsObject:own];
            BOOL moves = [@[@"gif", @"webp", @"avif"] containsObject:own];
            BOOL pages = [own isEqualToString:@"tiff"] && vlad_has_pages(path);
            for (NSArray *one in vlad_writers()) {
                NSString *format = one[0], *note = @"";
                if (([format isEqualToString:@"jpg"] || [format isEqualToString:@"bmp"]) && clear) note = vlad_say(@"White background", @"Fondo blanco");
                else if ([format isEqualToString:@"gif"]) note = vlad_say(@"256 colors", @"256 colores");
                else if ([format isEqualToString:@"icns"]) note = vlad_say(@"Square", @"Cuadrado");
                else if ([format isEqualToString:@"ico"]) note = vlad_say(@"Up to 256 px", @"Hasta 256 px");
                else if (moves && ![format isEqualToString:@"pdf"]) note = vlad_say(@"Still image", @"Imagen fija");
                // What is left out, or a folder coming out, matters more than how it looks.
                if (pages && ![format isEqualToString:@"pdf"]) {
                    note = [@[@"icns", @"ico"] containsObject:format] ? vlad_first_page() : vlad_per_page();
                }
                add(format, one[1], note);
            }
            if (ffmpeg && [own isEqualToString:@"gif"] && vlad_moves(path)) add(@"mp4", @"MP4", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
            break;
        }
        case VladPlain: case VladMarkdown: case VladRich: case VladWord: case VladWeb: {
            // What Cocoa's readers drop on the way in, said on every result.
            NSString *lost = kind == VladWord || kind == VladWeb || kind == VladMarkdown ? vlad_say(@"No images", @"Sin imágenes") : @"";
            add(@"pdf", @"PDF", lost);
            if (office && (kind == VladWord || kind == VladRich)) add(@"pdf+lo", vlad_say(@"Exact PDF", @"PDF fiel"), vlad_say(@"With LibreOffice", @"Con LibreOffice"));
            else if ((tools & VLAD_PAGES) && [@[@"docx", @"doc"] containsObject:own]) {
                add(@"pdf+app", vlad_say(@"Exact PDF", @"PDF fiel"), vlad_say(@"Opens Pages", @"Abre Pages"));
            }
            add(@"docx", @"DOCX", kind == VladPlain ? @"" : vlad_say(@"Basic formatting", @"Formato básico"));
            add(@"txt", @"TXT", kind == VladPlain ? @"" : vlad_say(@"Text only", @"Solo el texto"));
            add(@"md", @"Markdown", kind == VladPlain ? @"" : vlad_say(@"Basic formatting", @"Formato básico"));
            add(@"html", @"HTML", kind == VladMarkdown ? @"" : lost);
            add(@"rtf", @"RTF", kind == VladPlain ? @"" : vlad_say(@"No images", @"Sin imágenes"));
            add(@"rtfd", @"RTFD", lost);
            add(@"doc", @"DOC", kind == VladPlain ? @"" : vlad_say(@"Basic formatting", @"Formato básico"));
            add(@"odt", @"ODT", kind == VladPlain ? @"" : vlad_say(@"No images", @"Sin imágenes"));
            add(@"webarchive", @"Webarchive", lost);
            if (pandoc && kind != VladRich && ![own isEqualToString:@"doc"] && ![own isEqualToString:@"webarchive"]) {
                add(@"epub", @"EPUB", vlad_say(@"With pandoc", @"Con pandoc"));
            }
            break;
        }
        case VladPDF:
            add(@"txt", @"TXT", vlad_say(@"Text only", @"Solo el texto"));
            add(@"png", @"PNG", vlad_per_page());
            add(@"jpg", @"JPG", vlad_per_page());
            add(@"docx", @"DOCX", vlad_say(@"Text only", @"Solo el texto"));
            add(@"rtf", @"RTF", vlad_say(@"Text only", @"Solo el texto"));
            add(@"pptx", @"PPTX", vlad_say(@"As images", @"Como imágenes"));
            break;
        case VladCSV: case VladTSV: case VladJSON:
            add(@"csv", @"CSV", kind == VladJSON ? vlad_say(@"As a table", @"Como tabla") : @"");
            add(@"tsv", @"TSV", kind == VladJSON ? vlad_say(@"As a table", @"Como tabla") : @"");
            add(@"json", @"JSON", vlad_say(@"All as text", @"Todo como texto"));
            add(@"html", @"HTML", vlad_say(@"Table", @"Tabla"));
            add(@"xlsx", @"XLSX", kind == VladJSON ? vlad_say(@"As a table", @"Como tabla") : @"");
            break;
        case VladAudio: case VladVideo: {
            BOOL video = kind == VladVideo;
            if (video) {
                add(@"mp4", @"MP4", @"");
                if (ffmpeg) add(@"mp4+light", vlad_say(@"Light MP4", @"MP4 liviano"), vlad_say(@"HEVC, ffmpeg", @"HEVC, ffmpeg"));
                add(@"mov", @"MOV", @"");
                add(@"m4v", @"M4V", @"");
            }
            NSString *only = video ? vlad_say(@"Audio only", @"Solo el audio") : @"";
            add(@"m4a", @"M4A", only);
            add(@"wav", @"WAV", only);
            add(@"aiff", @"AIFF", only);
            add(@"caf", @"CAF", only);
            if (ffmpeg) {
                add(@"mp3", @"MP3", video ? vlad_say(@"Audio, ffmpeg", @"Audio, ffmpeg") : vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                if (!video) {
                    add(@"flac", @"FLAC", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                    add(@"opus", @"Opus", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                }
                if (video) {
                    add(@"webm", @"WebM", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                    add(@"gif", @"GIF", vlad_say(@"Silent, ffmpeg", @"Mudo, ffmpeg"));
                }
            }
            break;
        }
        case VladOtherVideo: case VladOtherAudio:
            if (!ffmpeg) break;
            if (kind == VladOtherVideo) {
                add(@"mp4", @"MP4", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                add(@"mp4+light", vlad_say(@"Light MP4", @"MP4 liviano"), vlad_say(@"HEVC, ffmpeg", @"HEVC, ffmpeg"));
                add(@"mov", @"MOV", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
                add(@"gif", @"GIF", vlad_say(@"Silent, ffmpeg", @"Mudo, ffmpeg"));
            }
            add(@"m4a", @"M4A", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
            add(@"mp3", @"MP3", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
            add(@"wav", @"WAV", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
            if (kind == VladOtherAudio) add(@"opus", @"Opus", vlad_say(@"With ffmpeg", @"Con ffmpeg"));
            break;
        case VladSheets: case VladSlides:
            if (office) add(@"pdf+lo", @"PDF", vlad_say(@"With LibreOffice", @"Con LibreOffice"));
            else if ((tools & VLAD_KEYNOTE) && [@[@"pptx", @"ppt"] containsObject:own]) add(@"pdf+app", @"PDF", vlad_say(@"Opens Keynote", @"Abre Keynote"));
            if ([own isEqualToString:@"xlsx"]) {
                BOOL several = vlad_sheet_count(path) > 1;
                add(@"csv", @"CSV", several ? vlad_per_sheet() : vlad_say(@"Data only", @"Solo los datos"));
                add(@"json", @"JSON", several ? vlad_per_sheet() : vlad_say(@"All as text", @"Todo como texto"));
            } else if (office && kind == VladSheets) add(@"csv", @"CSV", vlad_say(@"One sheet", @"Una hoja"));
            if ([own isEqualToString:@"pptx"]) {
                add(@"txt", @"TXT", vlad_say(@"Text only", @"Solo el texto"));
                add(@"md", @"Markdown", vlad_say(@"Text only", @"Solo el texto"));
            }
            break;
        case VladUnknown:
            break;
    }
    return all;
}

// What all of them can become. One already in that format is left as it is, so
// long as some other needs converting.
NSArray<VladOffer *> *vlad_offers(NSArray<NSString *> *paths, NSUInteger tools) {
    if (!paths.count) return @[];
    NSMutableArray<NSDictionary<NSString *, VladOffer *> *> *each = [NSMutableArray array];
    NSMutableArray<VladOffer *> *order = [NSMutableArray array];
    NSMutableSet *listed = [NSMutableSet set];
    BOOL pictures = YES, pdfs = YES;
    for (NSString *path in paths) {
        VladKind kind = vlad_kind(path);
        pictures = pictures && (kind == VladPicture || kind == VladDrawing || kind == VladRawPhoto);
        pdfs = pdfs && kind == VladPDF;
        NSMutableDictionary *mine = [NSMutableDictionary dictionary];
        for (VladOffer *o in vlad_offers_of(path, tools)) {
            mine[o.format] = o;
            if (![listed containsObject:o.format]) {
                [listed addObject:o.format];
                [order addObject:o];
            }
        }
        [each addObject:mine];
    }
    NSMutableArray<VladOffer *> *all = [NSMutableArray array];
    for (VladOffer *o in order) {
        NSString *note = @"";
        BOOL every = YES;
        for (NSUInteger i = 0; i < paths.count && every; i++) {
            VladOffer *mine = each[i][o.format];
            // Of several, what one of them loses is said before the folder of another.
            if (mine) {
                if (!note.length || [mine.note isEqualToString:vlad_first_page()]
                    || ([@[vlad_per_page(), vlad_per_sheet()] containsObject:note] && mine.note.length)) note = mine.note;
            }
            else every = each[i].count && [vlad_format_of(paths[i]) isEqualToString:o.format];
        }
        if (every) [all addObject:vlad_offer_of(o.format, o.label, note)];
    }
    if (pictures) {
        NSUInteger at = 0;
        for (NSUInteger i = 0; i < all.count; i++) if ([all[i].format isEqualToString:@"pdf"]) at = i + 1;
        [all insertObject:vlad_offer_of(@"pptx1", @"PPTX", vlad_say(@"One per slide", @"Una por lámina")) atIndex:at];
        if (paths.count > 1) [all insertObject:vlad_offer_of(@"pdf1", vlad_say(@"One PDF", @"Un PDF"), vlad_say(@"All together", @"Todas juntas")) atIndex:at];
    }
    if (pdfs && paths.count > 1) {
        [all insertObject:vlad_offer_of(@"pdf1", vlad_say(@"One PDF", @"Un PDF"), vlad_say(@"All together", @"Todos juntos")) atIndex:0];
    }
    return all;
}

// ---- programs already installed ----

static NSArray<NSString *> *vlad_dirs;

/// Only for the checks: where programs are looked for.
void vlad_tool_dirs(NSArray<NSString *> *dirs) { vlad_dirs = [dirs copy]; }

NSString *vlad_tool(NSString *name) {
    NSArray *dirs = vlad_dirs ?: @[@"/opt/homebrew/bin", @"/usr/local/bin", @"/opt/local/bin",
        @"/Applications/LibreOffice.app/Contents/MacOS"];
    for (NSString *dir in dirs) {
        NSString *path = [dir stringByAppendingPathComponent:name];
        BOOL folder = NO;
        if ([NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&folder] && !folder
            && [NSFileManager.defaultManager isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

NSUInteger vlad_tools(void) {
    return (vlad_tool(@"ffmpeg") ? VLAD_FFMPEG : 0) | (vlad_tool(@"pandoc") ? VLAD_PANDOC : 0)
        | (vlad_tool(@"soffice") ? VLAD_OFFICE : 0);
}

// ---- errors ----

NSString *vlad_why(NSError *error, NSString *otherwise) {
    for (NSError *e = error; e; e = e.userInfo[NSUnderlyingErrorKey]) {
        BOOL posix = [e.domain isEqualToString:NSPOSIXErrorDomain], cocoa = [e.domain isEqualToString:NSCocoaErrorDomain];
        if ((posix && (e.code == ENOSPC || e.code == EDQUOT)) || (cocoa && e.code == NSFileWriteOutOfSpaceError)) {
            return vlad_both(@"There's no space left on the disk", @"No queda espacio en el disco");
        }
        if ((posix && (e.code == EACCES || e.code == EPERM))
            || (cocoa && (e.code == NSFileReadNoPermissionError || e.code == NSFileWriteNoPermissionError))) {
            return vlad_both(@"No permission to use the file", @"No hay permiso para usar el archivo");
        }
    }
    return otherwise;
}

// ---- running a program ----

NSString *vlad_run(VladJob *job, NSString *program, NSArray<NSString *> *arguments, NSString *folder, NSTimeInterval most) {
    return vlad_run_seen(job, program, arguments, folder, most, nil);
}

NSString *vlad_run_seen(VladJob *job, NSString *program, NSArray<NSString *> *arguments, NSString *folder, NSTimeInterval most, void (^look)(void)) {
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:program];
    task.arguments = arguments;
    task.currentDirectoryURL = [NSURL fileURLWithPath:folder];
    NSDictionary *mine = NSProcessInfo.processInfo.environment;
    task.environment = @{@"PATH": @"/usr/bin:/bin:/usr/sbin:/sbin", @"HOME": NSHomeDirectory(),
        @"TMPDIR": mine[@"TMPDIR"] ?: NSTemporaryDirectory(), @"LANG": @"en_US.UTF-8"};
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    // To a file: a full pipe would leave the program waiting for ever.
    NSString *said = [folder stringByAppendingPathComponent:@"vlad-errores.txt"];
    [NSFileManager.defaultManager createFileAtPath:said contents:nil attributes:nil];
    task.standardError = [NSFileHandle fileHandleForWritingAtPath:said] ?: NSFileHandle.fileHandleWithNullDevice;
    dispatch_semaphore_t over = dispatch_semaphore_create(0);
    task.terminationHandler = ^(NSTask *t) { dispatch_semaphore_signal(over); };
    if (![task launchAndReturnError:nil]) return vlad_both([NSString stringWithFormat:@"Couldn't open %@", program.lastPathComponent],
        [NSString stringWithFormat:@"No se pudo abrir %@", program.lastPathComponent]);
    pid_t pid = task.processIdentifier;
    [job onStop:^{ [task terminate]; }];
    dispatch_time_t end = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(most * NSEC_PER_SEC));
    BOOL late = NO;
    if (look) {
        while (dispatch_semaphore_wait(over, MIN(end, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4)))) {
            if ((late = dispatch_time(DISPATCH_TIME_NOW, 0) >= end)) break;
            @autoreleasepool { look(); }
        }
    } else {
        late = dispatch_semaphore_wait(over, end) != 0;
    }
    if (late) [task terminate];
    // One that does not leave when asked is made to.
    if ((late || job.cancelled) && dispatch_semaphore_wait(over, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC))) kill(pid, SIGKILL);
    [task waitUntilExit];
    [job onStop:nil];
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    if (late) return vlad_both(@"It took too long and was stopped", @"Tardó demasiado y se detuvo");
    if (task.terminationStatus == 0 && task.terminationReason == NSTaskTerminationReasonExit) return nil;
    NSString *words = [NSString stringWithContentsOfFile:said encoding:NSUTF8StringEncoding error:nil];
    if (words.length > 600) words = [words substringFromIndex:words.length - 600];
    fprintf(stderr, "vlad: %s: %s\n", program.lastPathComponent.UTF8String, words.UTF8String ?: "");
    return vlad_both([NSString stringWithFormat:@"%@ couldn't convert it", program.lastPathComponent],
        [NSString stringWithFormat:@"%@ no pudo convertirlo", program.lastPathComponent]);
}

// ---- jobs ----

@implementation VladJob {
    void (^_stop)(void);
    void (^_progress)(VladJob *, double);
    NSUInteger _at, _count;
    int _told;
}

- (instancetype)initWithProgress:(void (^)(VladJob *, double))progress {
    if ((self = [super init])) {
        static uint64_t last;
        @synchronized (VladJob.class) { _number = ++last; }
        _outputs = [NSMutableArray array];
        _failures = [NSMutableArray array];
        _scratch = [NSMutableArray array];
        _progress = [progress copy];
        _told = -1;
    }
    return self;
}

- (void)onStop:(void (^)(void))stop {
    @synchronized (self) {
        _stop = [stop copy];
        if (self.cancelled && _stop) _stop();
    }
}

- (void)cancel {
    @synchronized (self) {
        self.cancelled = YES;
        if (_stop) _stop();
    }
}

- (void)at:(NSUInteger)at of:(NSUInteger)count {
    _at = at;
    _count = count;
    [self report:0];
}

- (void)report:(double)part {
    if (!_progress || !_count) return;
    double all = (_at + MIN(MAX(part, 0), 1)) / _count;
    int percent = (int)(all * 100);
    // Every few points: each one wakes the window.
    if (percent < _told + 3 && percent != 100) return;
    if (percent == _told) return;
    _told = percent;
    void (^progress)(VladJob *, double) = _progress;
    dispatch_async(dispatch_get_main_queue(), ^{ if (!self.finished) progress(self, all); });
}

@end

// Jobs still running, to stop them on the way out.
static NSMutableSet<VladJob *> *vlad_running;

static NSString *vlad_downloads(void) {
    NSString *other = NSProcessInfo.processInfo.environment[@"VLAD_DOWNLOADS"];
    if (other.length) return other;
    return NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject;
}

// A hidden folder inside "where", so that the result can be moved into place in
// one step. Nil if nothing can be written there.
static NSString *vlad_work_in(VladJob *job, NSString *where, NSError **error) {
    NSString *path = [where stringByAppendingPathComponent:
        [@".vlad-convertir-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    if (![NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:NO
            attributes:@{NSFilePosixPermissions: @0700} error:error]) return nil;
    @synchronized (job) { [job.scratch addObject:path]; }
    return path;
}

static void vlad_sweep(VladJob *job) {
    @synchronized (job) {
        for (NSString *path in job.scratch) [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        [job.scratch removeAllObjects];
    }
}

// Moves "from" to a name nobody has. Never over anything, not even when two jobs
// want the same name at once.
static NSString *vlad_claim(NSString *from, NSString *folder, NSString *base, NSString *extension) {
    // A name can be 255 bytes: room is left for the number and the extension.
    while ([base lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 200) {
        base = [base substringToIndex:[base rangeOfComposedCharacterSequenceAtIndex:base.length - 1].location];
    }
    if (!base.length) base = vlad_say(@"Converted", @"Convertido");
    for (int n = 1; n < 1000; n++) {
        NSString *name = n == 1 ? base : [NSString stringWithFormat:@"%@ %d", base, n];
        if (extension.length) name = [name stringByAppendingPathExtension:extension] ?: name;
        NSString *to = [folder stringByAppendingPathComponent:name];
        if (!renamex_np(from.fileSystemRepresentation, to.fileSystemRepresentation, RENAME_EXCL)) return to;
        if (errno == EEXIST) continue;
        if (errno != ENOTSUP && errno != EINVAL) return nil;
        // A disk that cannot say "only if free": one mover at a time, looking first.
        @synchronized (VladOffer.class) {
            struct stat there;
            if (!lstat(to.fileSystemRepresentation, &there)) continue;
            return rename(from.fileSystemRepresentation, to.fileSystemRepresentation) ? nil : to;
        }
    }
    return nil;
}

NSString *vlad_store(NSData *data, NSString *out) {
    NSError *error = nil;
    return [data writeToFile:out options:0 error:&error] ? nil : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
}

static BOOL vlad_full(NSString *folder) {
    struct statfs disk;
    return !statfs(folder.fileSystemRepresentation, &disk) && (uint64_t)disk.f_bavail * disk.f_bsize < 4 * 1024 * 1024;
}

// Why a source cannot be taken at all, before anything is written.
static NSString *vlad_unfit(NSString *source) {
    struct stat about;
    if (stat(source.fileSystemRepresentation, &about)) {
        return errno == EACCES || errno == EPERM ? vlad_both(@"No permission to read the file", @"No hay permiso para leer el archivo") : vlad_both(@"The file is gone", @"El archivo ya no está");
    }
    if (access(source.fileSystemRepresentation, R_OK)) return vlad_both(@"No permission to read the file", @"No hay permiso para leer el archivo");
    if (S_ISDIR(about.st_mode)) {
        return [source.pathExtension.lowercaseString isEqualToString:@"rtfd"] ? nil : vlad_both(@"Folders can't be converted", @"Las carpetas no se convierten");
    }
    if (!S_ISREG(about.st_mode)) return vlad_both(@"It's not a file", @"No es un archivo");
    return about.st_size ? nil : vlad_both(@"The file is empty", @"El archivo está vacío");
}

static NSString *vlad_convert_one(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *work) {
    if ([format isEqualToString:@"pdf+lo"] || [format isEqualToString:@"epub"]) {
        return vlad_external(job, source, format, out, work);
    }
    if ([format isEqualToString:@"pdf+app"]) return vlad_faithful(job, source, out, work);
    switch (vlad_kind(source)) {
        case VladPicture: case VladDrawing: case VladRawPhoto:
            if ([format isEqualToString:@"mp4"]) return vlad_external(job, source, format, out, work);
            return vlad_picture(job, source, format, out);
        case VladPlain: case VladMarkdown: case VladRich: case VladWord: case VladWeb:
            return vlad_document(job, source, format, out, work);
        case VladPDF:
            return vlad_from_pdf(job, source, format, out);
        case VladCSV: case VladTSV: case VladJSON:
            return vlad_table(job, source, format, out);
        case VladAudio: case VladVideo:
            if ([@[@"mp3", @"flac", @"opus", @"webm", @"gif", @"mp4+light"] containsObject:format]) return vlad_external(job, source, format, out, work);
            return vlad_media(job, source, format, out);
        case VladSheets: case VladSlides:
            if ([vlad_format_of(source) isEqualToString:@"xlsx"]) return vlad_book(job, source, format, out);
            if ([vlad_format_of(source) isEqualToString:@"pptx"]) return vlad_from_slides(job, source, format, out);
            return vlad_external(job, source, format, out, work);
        case VladOtherVideo: case VladOtherAudio:
            return vlad_external(job, source, format, out, work);
        case VladUnknown:
            break;
    }
    return vlad_both(@"This type can't be converted", @"Este tipo no se puede convertir");
}

static NSString *vlad_convert_all(VladJob *job, NSArray<NSString *> *sources, NSString *format, NSString *out) {
    if ([format isEqualToString:@"pptx1"]) return vlad_pictures_slides(job, sources, out);
    return vlad_kind(sources.firstObject) == VladPDF ? vlad_join_pdfs(job, sources, out) : vlad_pictures_pdf(job, sources, out);
}

// One source, or all of them into one file: converts into a hidden folder where
// the result goes and moves it into place. Nil if it worked.
static NSString *vlad_one(VladJob *job, NSArray<NSString *> *sources) {
    NSString *source = sources.firstObject;
    BOOL together = vlad_joins(job.format);
    for (NSString *each in sources) {
        NSString *why = vlad_unfit(each);
        if (why) return sources.count > 1 ? vlad_about(each.lastPathComponent, why) : why;
    }
    // Past the mark of the way it is made.
    NSString *extension = [job.format isEqualToString:@"pdf1"] ? @"pdf" : [job.format isEqualToString:@"pptx1"] ? @"pptx"
        : [job.format componentsSeparatedByString:@"+"].firstObject;
    // Beside the original, unless it has no place of its own or that cannot be written.
    NSError *error = nil;
    NSString *where = job.hint.length ? nil : source.stringByDeletingLastPathComponent;
    NSString *work = where ? vlad_work_in(job, where, &error) : nil;
    BOOL moved = !work;
    if (!work) {
        // A full disk is not helped by writing somewhere else on the quiet.
        if (where && vlad_full(where)) return vlad_both(@"There's no space left on the disk", @"No queda espacio en el disco");
        where = vlad_downloads();
        work = vlad_work_in(job, where, &error);
    }
    if (!work) return vlad_why(error, vlad_both(@"Couldn't write to Downloads", @"No se pudo escribir en Descargas"));

    NSString *out = [[work stringByAppendingPathComponent:@"salida"] stringByAppendingPathExtension:extension];
    NSString *why = together ? vlad_convert_all(job, sources, job.format, out) : vlad_convert_one(job, source, job.format, out, work);
    if (job.cancelled) why = vlad_both(@"Canceled", @"Cancelado");
    BOOL folder = NO;
    NSFileManager *files = NSFileManager.defaultManager;
    if (!why && ![files fileExistsAtPath:out isDirectory:&folder]) {
        // Pages of a PDF, or sheets, come as a folder of their own.
        NSString *pages = [work stringByAppendingPathComponent:@"paginas"];
        if ([files fileExistsAtPath:pages]) out = pages;
        else why = vlad_both(@"Couldn't convert", @"No se pudo convertir");
    }
    if (why) {
        if (!job.cancelled && vlad_full(where)) return vlad_both(@"There's no space left on the disk", @"No queda espacio en el disco");
        return why;
    }
    NSString *base = job.hint.length ? job.hint : source.lastPathComponent.stringByDeletingPathExtension;
    if (together && sources.count > 1) base = [base stringByAppendingFormat:vlad_say(@" and %lu more", @" y %lu más"), sources.count - 1];
    if (!out.pathExtension.length) {
        base = [base stringByAppendingString:vlad_kind(source) == VladSheets ? vlad_say(@" sheets", @" hojas") : vlad_say(@" pages", @" páginas")];
        extension = @"";
    }
    NSString *to = vlad_claim(out, where, base, extension);
    if (!to) return vlad_why([NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil], vlad_both(@"Couldn't save the result", @"No se pudo guardar el resultado"));
    @synchronized (job) {
        [job.outputs addObject:to];
        if (moved) job.moved = YES;
    }
    return nil;
}

static void vlad_work(VladJob *job) {
    NSArray<NSString *> *sources = job.sources;
    BOOL together = vlad_joins(job.format);
    NSMutableArray<NSString *> *wanted = [NSMutableArray array];
    // One already in that format stays as it is.
    for (NSString *source in sources) {
        if (together || ![vlad_format_of(source) isEqualToString:job.format]) [wanted addObject:source];
    }
    NSUInteger count = together ? 1 : wanted.count;
    for (NSUInteger i = 0; i < count && !job.cancelled; i++) {
        @autoreleasepool {
            [job at:i of:count];
            NSString *why = nil;
            @try {
                why = vlad_one(job, together ? wanted : @[wanted[i]]);
            } @catch (NSException *e) {
                fprintf(stderr, "vlad: convert: %s\n", e.reason.UTF8String ?: "");
                why = vlad_both(@"Couldn't convert", @"No se pudo convertir");
            }
            vlad_sweep(job);
            if (why && !job.cancelled) {
                [job.failures addObject:together || count == 1 ? why : vlad_about(wanted[i].lastPathComponent, why)];
            }
        }
    }
    vlad_sweep(job);
    job.status = job.cancelled ? VLAD_DONE_CANCELLED : !job.failures.count && job.outputs.count ? VLAD_DONE_ALL
        : job.outputs.count ? VLAD_DONE_SOME : VLAD_DONE_NONE;
}

VladJob *vlad_start(NSArray<NSString *> *sources, NSString *format, NSString *hint,
    void (^progress)(VladJob *, double), void (^done)(VladJob *)) {
    VladJob *job = [[VladJob alloc] initWithProgress:progress];
    job.sources = sources;
    job.format = format;
    job.hint = hint;
    @synchronized (VladJob.class) {
        if (!vlad_running) vlad_running = [NSMutableSet set];
        [vlad_running addObject:job];
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        vlad_work(job);
        @synchronized (VladJob.class) { [vlad_running removeObject:job]; }
        dispatch_async(dispatch_get_main_queue(), ^{
            job.finished = YES;
            if (done) done(job);
        });
    });
    return job;
}

/// Stops every job and takes their half-made files away: for quitting.
uint64_t vlad_convert_quit(void) {
    NSArray<VladJob *> *all;
    @synchronized (VladJob.class) { all = vlad_running.allObjects; }
    for (VladJob *job in all) [job cancel];
    for (VladJob *job in all) vlad_sweep(job);
    return 1;
}
