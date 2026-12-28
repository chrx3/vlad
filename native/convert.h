// The file converter: what each kind of file can become, and the job that does it
// away from the main thread. See convert.m.
#import <AppKit/AppKit.h>
#include <stddef.h>
#include <stdint.h>

#import "vlad.h"

// Programs that add formats when they are already installed. Never installed here.
enum { VLAD_FFMPEG = 1, VLAD_PANDOC = 2, VLAD_OFFICE = 4, VLAD_PAGES = 8, VLAD_KEYNOTE = 16 };

// How a job ended.
enum { VLAD_DONE_ALL = 0, VLAD_DONE_SOME = 1, VLAD_DONE_NONE = 2, VLAD_DONE_CANCELLED = 3 };

// What was chosen to convert: see "vlad_select".
enum { VLAD_FROM_TEXT = 1, VLAD_FROM_IMAGE = 2, VLAD_FROM_FILES = 3, VLAD_FROM_MARKDOWN = 5 };

typedef NS_ENUM(NSInteger, VladKind) {
    VladUnknown = 0, VladPicture, VladDrawing, VladRawPhoto, VladPlain, VladMarkdown, VladRich, VladWord,
    VladWeb, VladPDF, VladCSV, VladTSV, VladJSON, VladAudio, VladVideo, VladOtherVideo, VladOtherAudio, VladSheets, VladSlides,
};

@interface VladOffer : NSObject
/// The extension it becomes, and a mark when it takes another program or way.
@property(copy) NSString *format;
/// What the pill says, and under it what it costs: "Text only".
@property(copy) NSString *label, *note;
@end

@interface VladJob : NSObject
@property uint64_t number;
@property(atomic) BOOL cancelled;
@property(copy) NSArray<NSString *> *sources;
@property(copy) NSString *format;
/// The name results take when the source has no place of its own, and then
/// they go to Downloads.
@property(copy) NSString *hint;
@property(readonly) NSMutableArray<NSString *> *outputs, *failures;
@property BOOL moved;
@property(atomic) BOOL finished;
@property uint64_t status;
/// Temporary folders, gone when the job ends.
@property(readonly) NSMutableArray<NSString *> *scratch;
/// How to interrupt what is running right now.
- (void)onStop:(void (^)(void))stop;
- (void)cancel;
/// How much of the file in hand is done, from 0 to 1.
- (void)report:(double)part;
@end

// convert.m
VladKind vlad_kind(NSString *path);
NSString *vlad_format_of(NSString *path);
NSArray<VladOffer *> *vlad_offers(NSArray<NSString *> *paths, NSUInteger tools);
NSUInteger vlad_tools(void);
/// Of Pages and Keynote, which are there. Apart: these open on the screen.
NSUInteger vlad_apps(void);
NSString *vlad_tool(NSString *name);
void vlad_tool_dirs(NSArray<NSString *> *dirs);
/// Starts converting. "done" runs on the main thread.
VladJob *vlad_start(NSArray<NSString *> *sources, NSString *format, NSString *hint,
    void (^progress)(VladJob *, double), void (^done)(VladJob *));
/// Why something could not be read or written, in both languages.
NSString *vlad_why(NSError *error, NSString *otherwise);
/// Runs a program with its arguments apart, never through a shell. Nil if it
/// ended well.
NSString *vlad_run(VladJob *job, NSString *program, NSArray<NSString *> *arguments, NSString *folder, NSTimeInterval most);
// The same, looking at how it goes a few times a second.
NSString *vlad_run_seen(VladJob *job, NSString *program, NSArray<NSString *> *arguments, NSString *folder, NSTimeInterval most, void (^look)(void));

// Each one writes "out" from "source" and returns nil, or why it could not.
/// Whether a TIFF is one picture at its size and at twice it, for a Retina
/// screen, and not two pages. "larger" is which of the two that is.
BOOL vlad_retina(CGImageSourceRef from, size_t *larger);
NSString *vlad_picture(VladJob *job, NSString *source, NSString *format, NSString *out);
/// The image "at" of a file with its pixels read, or NULL if it is cut.
CGImageRef vlad_decoded(CGImageSourceRef from, size_t at, NSString *source) CF_RETURNS_RETAINED;
BOOL vlad_has_alpha(CGImageRef image);
/// The image as its orientation says it is seen, over white if "opaque" and in
/// sRGB if "standard".
CGImageRef vlad_upright(CGImageRef image, int orientation, BOOL opaque, BOOL standard) CF_RETURNS_RETAINED;
/// Images as a file of a type, with what "about" says of each.
NSData *vlad_encoded(NSArray *images, NSString *type, NSDictionary *about);
/// Writes what was made in memory: the only way a full disk is sure to be told,
/// as ImageIO and CoreGraphics call a cut file a success.
NSString *vlad_store(NSData *data, NSString *out);
NSString *vlad_pictures_pdf(VladJob *job, NSArray<NSString *> *sources, NSString *out);
/// Every image a file holds, upright and in sRGB if "standard": its pages, or the
/// only one there is to take. "k" is how many points each pixel is.
NSString *vlad_each_picture(NSString *source, VladJob *job, BOOL standard, NSString *(^take)(CGImageRef image, double k));
/// A presentation with a picture on each slide.
NSString *vlad_pictures_slides(VladJob *job, NSArray<NSString *> *sources, NSString *out);
NSString *vlad_document(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch);
NSString *vlad_from_pdf(VladJob *job, NSString *source, NSString *format, NSString *out);
/// Several PDFs, one after the other.
NSString *vlad_join_pdfs(VladJob *job, NSArray<NSString *> *sources, NSString *out);
/// An image for each page of "source", as "draw" makes it: of one page, "out";
/// of several, in a folder of their own beside it.
NSString *vlad_each_page(VladJob *job, NSString *source, NSString *format, NSString *out, NSUInteger count,
    NSString *(^draw)(NSUInteger page, NSString *to));
NSString *vlad_table(VladJob *job, NSString *source, NSString *format, NSString *out);
NSString *vlad_book(VladJob *job, NSString *source, NSString *format, NSString *out);
NSString *vlad_from_slides(VladJob *job, NSString *source, NSString *format, NSString *out);
NSString *vlad_media(VladJob *job, NSString *source, NSString *format, NSString *out);
NSString *vlad_faithful(VladJob *job, NSString *source, NSString *out, NSString *scratch);
NSString *vlad_external(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch);

/// The text of a file, whatever its encoding, and the name textutil knows it by.
NSString *vlad_decode(NSData *data, NSString **encoding);
/// The size of a page in points: Letter or A4, as the region uses.
CGSize vlad_paper(NSString *region);
/// A plain text to go inside Markdown, with what would be read as a mark escaped.
NSString *vlad_plain_md(NSString *s);
/// How many sheets with cells a workbook has; 0 if it cannot be read.
NSUInteger vlad_sheet_count(NSString *source);
/// The rows of each sheet that has any, as text and one sheet at a time.
NSString *vlad_each_sheet(VladJob *job, NSString *source, NSString *(^take)(NSString *name, NSMutableArray<NSArray<NSString *> *> *rows));
/// A workbook of one sheet.
NSString *vlad_write_book(VladJob *job, NSString *name, NSArray<NSArray<NSString *> *> *rows, NSString *out);

/// A presentation written slide by slide, each one filled by a picture.
@interface VladDeck : NSObject
/// "size" is that of the slides, in points.
+ (instancetype)to:(NSString *)out size:(CGSize)size;
- (void)add:(NSData *)picture png:(BOOL)png size:(CGSize)size named:(NSString *)name;
/// Nil if it was written, or why not.
- (NSString *)finish;
@end

/// Markdown as a whole page of HTML.
NSString *vlad_markdown_html(NSString *markdown, NSString *title);
