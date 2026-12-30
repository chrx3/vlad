// What the files of the image editor share. The marks and what is done to them
// are in mark_model.m, how they are painted, on the screen and in the result, in
// mark_draw.m, the hand that draws them in mark_canvas.m, what is done to the whole
// image in mark_whole.m, and the window in mark.m. A new tool is a line or two in
// each, and none needs to know the others.
#import "sheet.h"

// What ends it all, in the colour of Vlad: white is always read on it.
@interface VladDone : VladButton
@end

// ---- mark_model.m ----

// The tools, in their order in the row. All but the last leave a mark.
typedef NS_ENUM(NSInteger, VladTool) { VLAD_ARROW, VLAD_BOX, VLAD_PEN, VLAD_GLOW, VLAD_WORDS, VLAD_STEP, VLAD_COVER, VLAD_CROP, VLAD_TOOLS };

// What was used last, which is what is offered: a colour for lines and letters,
// one to highlight and one to cover, by their place in the row, and a thickness.
typedef struct { NSInteger line, glow, cover, thick; } VladLook;
#define VLAD_LOOK_ORIGINAL ((VladLook){0, 1, 4, 1})
enum { VLAD_INKS = 6, VLAD_THICKS = 3 };
uint32_t vlad_ink(NSInteger at);
NSString *vlad_ink_name(NSInteger at);
/// The colour of a look that a tool uses. The one of the crop is of no use.
NSInteger *vlad_look_ink(VladLook *look, VladTool tool);
/// As one number, for Blood to remember: see "edit.blood". One that is broken
/// gives the look it came with.
uint64_t vlad_look_code(VladLook look);
VladLook vlad_look_from(uint64_t code);

/// One mark, in pixels of the image from its top left. Once in a VladWork it is
/// never changed: "with" gives another one, that takes its place.
@interface VladMark : NSObject <NSCopying>
@property NSUInteger ident;
@property VladTool kind;
@property uint32_t colour;
@property NSInteger thick;
/// Pixels of the image per point of thickness.
@property double unit;
/// Both ends, two opposite corners, all that the pen went through, the top left
/// of a text or the middle of a step.
@property(copy) NSData *points;
/// How tall its letters are, or the radius of a step.
@property double size;
@property(copy) NSString *text;
/// Where the lines of a text break; 0 is never.
@property double wide;
+ (instancetype)of:(VladTool)kind at:(NSPoint)p colour:(uint32_t)colour thick:(NSInteger)thick unit:(double)unit;
- (VladMark *)with:(void (^)(VladMark *m))change;
- (NSUInteger)count;
- (NSPoint)at:(NSUInteger)i;
/// The same with its last point there, or with one more.
- (VladMark *)ending:(NSPoint)p;
- (VladMark *)going:(NSPoint)p;
- (VladMark *)moved:(NSSize)by;
/// With another thickness: letters and steps take its size.
- (VladMark *)thickened:(NSInteger)thick;
/// How thick its line is.
- (double)line;
/// Where it is, without its thickness, and all that it paints.
- (NSRect)box;
- (NSRect)ink;
- (BOOL)hit:(NSPoint)p within:(double)slack;
/// The handles it is resized by; says how many. "even" keeps it straight, square
/// or in proportion.
- (NSUInteger)handles:(NSPoint *)out;
- (VladMark *)pulled:(NSUInteger)handle to:(NSPoint)p even:(BOOL)even;
@end

/// The end of a line that goes on or across, or halfway.
NSPoint vlad_straight(NSPoint from, NSPoint to);
NSPoint vlad_square(NSPoint from, NSPoint to);
/// A rectangle pulled by one of its eight handles, from the top left and around.
NSRect vlad_rect_pulled(NSRect r, NSUInteger handle, NSPoint p, BOOL even);
void vlad_rect_handles(NSRect r, NSPoint *out);
/// The number of a step: they count by themselves, in the order they were put.
NSUInteger vlad_step_number(NSArray<VladMark *> *marks, VladMark *mark);

/// What is done to all of an image: whether its background is gone, what is behind
/// it, and how large it comes out, in hundredths.
typedef struct { BOOL cut; VladBack back; NSInteger part; } VladWhole;
#define VLAD_WHOLE_ORIGINAL ((VladWhole){NO, VLAD_BACK_NONE, 100})
BOOL vlad_whole_same(VladWhole a, VladWhole b);

/// An image as something was done to all of it: without its background, say, or
/// with something behind.
@interface VladPhoto : NSObject
- (instancetype)initWithImage:(CGImageRef)image;
@property(readonly) CGImageRef image;
/// What it was made of (nil is the image of the work), the part of it that was
/// taken (none if it is not known) and where in this one that part begins.
@property(strong) VladPhoto *from;
@property NSRect taken;
@property NSPoint put;
@property BOOL cut;
@property VladBack back;
/// How all of it was seen the last time, so that going back to it does not blink.
@property(nonatomic) CGImageRef seen;
@property NSRect seenOf;
@end

/// Where doing something to the whole image starts from, so that one backdrop takes
/// the place of another: the image without what was done to it, the part of it that
/// is taken, and how far its places are from those of now.
@interface VladStart : NSObject
@property(strong) VladPhoto *photo;
@property NSRect crop;
@property NSSize off;
@end

@class VladMoment;

/// The marks over an image, from the lowest, how it is cropped, and all that can
/// be undone.
@interface VladWork : NSObject
- (instancetype)initWithSize:(NSSize)size;
@property(readonly) NSSize size;
/// The image in place of the one it began with; nil while it is that one.
@property(readonly) VladPhoto *photo;
@property(readonly) double unit;
@property(readonly) NSArray<VladMark *> *marks;
@property(readonly) NSRect crop;
/// What was done to all of it, and what it would start from again.
@property(readonly) VladWhole done;
@property(readonly) VladStart *start;
/// What there is now, to know it from what there was.
@property(readonly) VladMoment *now;
@property(readonly) BOOL canUndo, canRedo;
/// Nothing was done to the image, and there is something that is not saved.
@property(readonly) BOOL bare, unsaved;
- (VladMark *)mark:(NSUInteger)ident;
/// Adds a mark or takes the place of the one it comes from. "joined" goes on with
/// the last step instead of taking one of its own.
- (void)put:(VladMark *)mark joined:(BOOL)joined;
- (void)drop:(NSUInteger)ident;
- (void)cropTo:(NSRect)r;
/// What is done to the whole image goes through here: another image, with the
/// marks and the crop where they are to be in it, and how large it comes out. It is
/// one step, like any other.
- (void)turnInto:(VladPhoto *)photo marks:(NSArray<VladMark *> *)marks crop:(NSRect)crop part:(NSInteger)part joined:(BOOL)joined;
- (BOOL)undo;
- (BOOL)redo;
/// Undoes what was tried, and leaves nothing of it to do again.
- (void)takeBack;
/// What there was at that moment is safe somewhere.
- (void)kept:(VladMoment *)then;
@end

// ---- mark_draw.m ----

/// Paints some of the marks. The context counts pixels of the image, from its
/// top left.
void vlad_marks_draw(CGContextRef to, NSArray<VladMark *> *marks, NSRange which, NSRect dirty);
NSSize vlad_text_size(VladMark *mark);
NSDictionary *vlad_text_look(VladMark *mark);
/// The size of an image as it is seen, without reading it whole.
NSSize vlad_image_size(NSData *data);
CGImageRef vlad_image_read(NSData *data) CF_RETURNS_RETAINED;
/// A part of it, at so many pixels, for a screen.
CGImageRef vlad_image_shown(CGImageRef image, NSRect part, NSSize size) CF_RETURNS_RETAINED;
/// The result: the marks are part of its pixels, and nothing else of the image
/// goes along but its colours and how large it is on paper ("scale").
CGImageRef vlad_image_marked(CGImageRef image, NSArray<VladMark *> *marks, NSRect crop) CF_RETURNS_RETAINED;
NSData *vlad_image_png(CGImageRef image, double scale);
double vlad_image_scale(NSData *data);

// ---- mark_whole.m ----

/// Does it to an image, away from the main thread, and keeps the one without its
/// background: it is what takes longest, and the backdrops are tried over it.
@interface VladMaker : NSObject
/// "of" is the image that "photo" stands for, and "marks" are in its places: what
/// they cover is not told by the colours behind. Nil, and why, if it cannot be done.
- (VladPhoto *)make:(VladWhole)want of:(CGImageRef)image from:(VladStart *)start marks:(NSArray<VladMark *> *)marks how:(VladPolished *)how;
- (void)forget;
@end
/// What is offered to be behind, in its order, and each as a small square.
enum { VLAD_BACKS = 7 };
VladBack vlad_back(NSInteger at);
NSString *vlad_back_name(NSInteger at);
NSArray *vlad_back_dots(CGImageRef image);

// ---- mark_canvas.m ----

/// The image and its marks, and the hand that draws them.
@interface VladCanvas : NSView
- (instancetype)initWithWork:(VladWork *)work;
@property(readonly) VladWork *work;
@property(nonatomic) VladTool tool;
@property VladLook look;
/// The mark that is chosen, as it is now; nil if none is.
@property(readonly) VladMark *chosen;
@property(readonly) BOOL typing;
/// Something changed: the work, what is chosen, or the tool.
@property(copy) void (^changed)(void);
/// A part of the image has to be made for this many pixels: see "show".
@property(copy) void (^wanted)(NSRect part, NSSize pixels);
/// It is seen from nearer or farther.
@property(copy) void (^zoomed)(void);
/// Pixels of the image for each point it had on the screen: 1 is as large as then.
@property(nonatomic) double scale;
/// Takes the middle of a place of its window, all of it in view and never larger
/// than the image.
- (void)fit:(NSRect)room;
/// Where the image is, in the view that holds it, and where it is when all of it
/// is seen.
- (NSRect)place;
- (NSRect)home;
/// The place it was given, and the pixels of its screen for each point.
@property(readonly) NSSize room;
- (CGFloat)fine;
/// How large it is seen, in parts of the size it had on the screen, and whether it
/// can be more or less.
- (double)nearness;
- (BOOL)canNear;
- (BOOL)canFar;
/// To the next stop, nearer (1) or farther (-1); all of it; or as it was on the screen.
- (void)step:(int)way;
- (void)seeWhole;
- (void)seeReal;
/// The space bar is not held any more, or nobody will say when it is let go.
- (void)unhand;
- (void)show:(CGImageRef)image of:(NSRect)part;
/// All of it with its marks, at so many pixels for each point of "home".
- (CGImageRef)seen:(CGFloat)scale CF_RETURNS_RETAINED;
/// The work changed by other means than the hand.
- (void)follow;
/// Nothing is under way: neither a gesture, nor a text, nor a crop.
@property(readonly) BOOL resting;
/// Ends what is under way: a text is written, a gesture is dropped.
- (void)settle;
- (BOOL)letGo;
- (void)leaveCrop:(BOOL)taking;
- (void)recolour:(NSInteger)ink;
- (void)thicken:(NSInteger)thick;
- (void)erase;
- (BOOL)nudge:(NSSize)by;
- (void)undo;
- (void)redo;
/// The crop as it is in the hand.
- (NSRect)cropNow;
@end

/// How large an image is seen in a place, when all of it is.
NSSize vlad_home_size(NSSize image, NSSize room);

/// The names of the tools, their symbols and their keys.
NSString *vlad_tool_name(VladTool tool);
NSString *vlad_tool_symbol(VladTool tool);
NSString *vlad_tool_key(VladTool tool);
/// What a screen reader says of a mark.
NSString *vlad_mark_name(NSArray<VladMark *> *marks, VladMark *mark);

// ---- mark.m ----

// For tools/check_mark.m and the pictures: built and never put on screen, in a
// screen with this much room. What it has to read is there when it returns.
NSWindow *vlad_edit_unseen(NSData *png, NSSize room);
VladCanvas *vlad_edit_canvas(NSWindow *window);
/// Waits for whatever it is making.
void vlad_edit_wait(NSWindow *window);
