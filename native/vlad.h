// What the native files share with each other.
#import <AppKit/AppKit.h>
#import <CoreMedia/CoreMedia.h>
#import <QuartzCore/QuartzCore.h>
#include <stddef.h>
#include <stdint.h>

// How a copy is carried: the kinds of clips.blood, and links apart.
enum { VLAD_TEXT = 1, VLAD_IMAGE = 2, VLAD_FILES = 3, VLAD_LINK = 4 };
// News for Blood: see "hear" in carry.blood.
// VLAD_SHEET is about the settings, VLAD_MAC_NEWS about the search of the Mac
// (see mac.m), the four after it about the converter, VLAD_SHOT about a picture
// of the screen (see shot.m), VLAD_TOUR about the tour (see tour.m) and VLAD_NEAR
// says the pointer came: 1 onto the island, 2 to where it would be elsewhere, 3
// that the screens changed and 4 that something that is not Vlad was pressed.
// VLAD_POLISHED is about an image made better from its menu (see polish.m).
// VLAD_SEEN says how the reading of the image of a copy ended (see read.m).
enum { VLAD_MENU_AT = 1, VLAD_MENU_DONE = 2, VLAD_DRAG_DONE = 3, VLAD_READ_DONE = 4, VLAD_UNSAVED = 5,
    VLAD_SHEET = 6, VLAD_MAC_NEWS = 7,
    VLAD_CONVERTING = 8, VLAD_CONVERTED = 9, VLAD_DROP_OVER = 10, VLAD_DROPPED = 11,
    VLAD_LEAVE = 12, VLAD_SHOT = 13, VLAD_TOUR = 14, VLAD_NEAR = 15,
    VLAD_SEEN = 16,
    // The image editor: 1 is that another colour or thickness is in use.
    VLAD_EDIT = 18,
    VLAD_CIRCLE = 20, VLAD_POLISHED = 22,
    // About a newer Vlad: one of those below, see update.m.
    VLAD_UPDATE = 24,
    // What was asked of the windows or the menus is read: see reach.m.
    VLAD_REACH = 26,
    // Apps opened or closed: see quit.m.
    VLAD_RUNNING = 36,
    // How a command of the launcher went: see system.m.
    VLAD_DEED = 30,
    VLAD_RECIPES = 32,
    // It is time to look at the timers: see timer.m.
    VLAD_TIMER = 34,
    // A subject came away from the image of the preview, or went back: see lift.m.
    VLAD_LIFT = 41,
    // The calendar was read, or it changed or the permission did: see meeting.m.
    VLAD_MEETING = 42, VLAD_MEETING_CHANGED = 43,
    // The apps that may be uninstalled, and what one left: see uninstall.m.
    VLAD_UNINSTALL_APPS = 45, VLAD_UNINSTALL = 46,
    // Dictation: one of those below, see dictate.m.
    VLAD_DICTATE = 44,
    // The processes were read again: see process.m.
    VLAD_PROCESS = 47,
    // The quicker translator of macOS: one of those below, see translate.m.
    VLAD_TONGUES = 48 };
// Its languages are on this Mac, they can be downloaded, this macOS has none
// quicker, and that it was offered over the screen.
enum { VLAD_TONGUES_HERE = 1, VLAD_TONGUES_THERE = 2, VLAD_TONGUES_OLD = 3, VLAD_TONGUES_OFFERED = 4 };
// It listens, the words changed, how loud it is (0 to 100), the words are ready
// to be pasted, and it ended with none.
enum { VLAD_DICTATE_ON = 1, VLAD_DICTATE_WORDS = 2, VLAD_DICTATE_LEVEL = 3, VLAD_DICTATE_DONE = 4, VLAD_DICTATE_NONE = 5,
    VLAD_DICTATE_LOADING = 6 };
// What is told of one, as a thousand times this and a number; and with it, until
// when the Mac is kept awake, 0 until it is let go. As in deeds.blood.
enum { VLAD_DEED_VOLUME = 1, VLAD_DEED_MUTED = 2, VLAD_DEED_UNMUTED = 3, VLAD_DEED_NO_VOLUME = 4,
    VLAD_DEED_MIC_MUTED = 5, VLAD_DEED_MIC_ON = 6, VLAD_DEED_NO_MIC = 7, VLAD_DEED_SHOWN = 8, VLAD_DEED_HIDDEN = 9,
    VLAD_DEED_FINDER_LATER = 10, VLAD_DEED_EJECTED = 11, VLAD_DEED_NO_DISKS = 12, VLAD_DEED_DISK_BUSY = 13,
    VLAD_DEED_AWAKE = 14, VLAD_DEED_SLEEPS = 15, VLAD_DEED_NOT_AWAKE = 16, VLAD_DEED_NOT_ALLOWED = 17,
    VLAD_DEED_NO_APPEARANCE = 18, VLAD_DEED_FAILED = 19, VLAD_DEED_NO_REACH = 20,
    VLAD_DEED_NO_WINDOW = 21, VLAD_DEED_FIXED_WINDOW = 22, VLAD_DEED_ONE_DISPLAY = 23, VLAD_DEED_NOTHING_TO_RESTORE = 24,
    VLAD_DEED_PASTE_BY_HAND = 25,
    // Of the windows and the menus: see reach.m.
    VLAD_DEED_WINDOW_GONE = 30, VLAD_DEED_NO_ITEM = 31, VLAD_DEED_NO_READ = 32,
    // Of the Shortcuts app: see recipe.m.
    VLAD_DEED_RECIPE_DONE = 45, VLAD_DEED_RECIPE_FAILED = 46,
    // Of quitting apps: see quit.m.
    VLAD_DEED_STILL_OPEN = 40, VLAD_DEED_APP_GONE = 41,
    // Of dictation: see dictate.m.
    VLAD_DEED_NOT_HEARD = 50, VLAD_DEED_NO_EAR = 51, VLAD_DEED_NO_VOICE = 52, VLAD_DEED_NO_SOUND = 53, VLAD_DEED_NO_MODEL = 54,
    // Of uninstalling: see uninstall.m.
    VLAD_DEED_UNINSTALLED = 60, VLAD_DEED_UNINSTALL_OPEN = 61, VLAD_DEED_UNINSTALL_STAYED = 62, VLAD_DEED_UNINSTALL_CHANGED = 63,
    // Of ending a process: see process.m.
    VLAD_DEED_PROCESS_GONE = 65, VLAD_DEED_PROCESS_STILL = 66 };
// Out, with its version as one number; none newer; nobody answered; how much of it
// is here, of 100; it could not be; only by hand, and its page is open; and that
// this one is the new one.
enum { VLAD_UPDATE_OUT = 1, VLAD_UPDATE_LATEST = 2, VLAD_UPDATE_UNREACHED = 3, VLAD_UPDATE_PART = 4,
    VLAD_UPDATE_FAILED = 5, VLAD_UPDATE_BY_HAND = 6, VLAD_UPDATE_DONE = 7 };
// What to do with the text that was read on the screen or in a picture of it,
// and how many bytes it has: see circle.blood. BACK is a translation from the language of the interface.
enum { VLAD_CIRCLE_SEARCH = 1, VLAD_CIRCLE_TRANSLATE = 2, VLAD_CIRCLE_BACK = 3 };
// How a picture of the screen ended: see "shot_heard" in glance.blood. One that
// was given up says nothing. HELD hangs from the notch, and OPEN is a click there.
enum { VLAD_SHOT_DONE = 1, VLAD_SHOT_NO_TEXT = 2, VLAD_SHOT_NOT_ALLOWED = 3, VLAD_SHOT_FAILED = 4, VLAD_SHOT_HELD = 5, VLAD_SHOT_OPEN = 6,
    // It is about to be carried, and it was let go of anywhere but on the island: see stage.m.
    VLAD_SHOT_CARRIED = 7, VLAD_SHOT_BACK = 8 };

// How a reading of an image ended. ROUGHLY is with the simpler reader, and
// NOT_NOW that the model failed, which says nothing about the image.
enum { VLAD_NOTHING = 0, VLAD_FOUND = 1, VLAD_UNREADABLE = 2, VLAD_ROUGHLY = 3, VLAD_NOT_NOW = 4 };

// tongue.m: the language of the interface, English or Spanish.
uint64_t vlad_tongue(uint64_t spanish);
BOOL vlad_in_spanish(void);
/// The one of the two for the language of now.
NSString *vlad_say(NSString *english, NSString *spanish);
/// The same, chosen whenever it is read: for what is kept and shown later.
NSString *vlad_both(NSString *english, NSString *spanish);
/// One language of a text of "vlad_both"; any other text as it is.
NSString *vlad_in(NSString *said, BOOL spanish);
/// "name: why", in both languages.
NSString *vlad_about(NSString *name, NSString *why);

// skin.m: what was chosen in Appearance.
enum { VLAD_RED = 0xD90D21 };
typedef struct { CGFloat red, green, blue, tint, frost, dim; int pace; BOOL pill; } VladSkin;
#define VLAD_SKIN_ORIGINAL ((VladSkin){0.85, 0.05, 0.13, 1, 0, 0.42, 1, NO})
VladSkin vlad_skin_now(void);
uint64_t vlad_skin(const float *in, size_t cap);
void vlad_frost_bodies(NSView *root, NSView *glasses, const float *panes);

// sheet.m: the window of the settings.
BOOL vlad_is_sheet(NSWindow *window);
// A lens of clear glass that lets clicks through. Nil before macOS 26.
NSView *vlad_lens_new(void);
// For tools/check_sheet.m and the pictures: built and never put on screen.
NSWindow *vlad_sheet_unseen(NSString *all, NSInteger tab, CGFloat tall);
void vlad_sheet_pretend(int calm, int solid);

// pointer.m
NSPanel *vlad_panel(void);
BOOL vlad_over(NSPoint p, CGFloat margin);
/// The body in use, on the screen. Its top can be past the edge.
NSRect vlad_body(void);
/// The island is open, as history or as launcher.
BOOL vlad_is_open(void);
/// From here on Vlad may change the pointer without being the app in front.
void vlad_allow_cursor(void);
uint64_t vlad_hold(uint64_t on);

// beat.m: Blood is drawing at the pace of the screen, and will look again soon.
BOOL vlad_beating(void);

// clips.m
NSString *vlad_string(const uint8_t *text, size_t n);
void vlad_poke(void);
NSInteger vlad_changes(void);
void vlad_keep_text(NSString *text, NSInteger asked);
/// Says the stamp it has in the history.
uint64_t vlad_keep_shot(NSData *png);
uint64_t vlad_keep_marked(NSData *png, void (^over)(BOOL saved));
BOOL vlad_put_png(NSData *png);
/// An image that Vlad itself made, kept as the file it is: see "vlad_keep_text".
void vlad_keep_picture(NSData *data, NSInteger asked);
/// A picture of the screen to be dragged, with a file of its own.
NSPasteboardItem *vlad_shot_item(NSData *png, uint64_t stamp);
NSString *vlad_shot_file(NSData *png, uint64_t stamp);
NSString *vlad_shot_name(uint64_t stamp);
uint64_t vlad_now(void);
// menu.m: where to save an image.
void vlad_save_as(NSString *suggested, NSData *(^read)(void), void (^over)(BOOL written, BOOL failed));
/// Only what a browser or the mail app takes: nil for any other address.
NSURL *vlad_address(NSString *text);
// read.m: what is written in an image. These look and keep nothing, on any
// thread; a box is in fractions of the image, from its top left.
@interface VladWordBox : NSObject
@property(copy) NSString *text;
/// Words with the same one were written on one line.
@property NSInteger line;
@property CGRect box;
@end
@interface VladCodeBox : NSObject
@property(copy) NSString *text;
@property CGRect box;
@end
/// The words in reading order; "spanish" says which of the two languages comes
/// first. Nil if the model fails; with "rough", then a simpler reader does it,
/// which gets more letters wrong, and says so there.
NSArray<VladWordBox *> *vlad_words_in(CGImageRef image, BOOL spanish, BOOL *rough);
/// What its QR and bar codes say, each once. Whoever uses it decides what may be
/// opened: see "vlad_address".
NSArray<VladCodeBox *> *vlad_codes_in(CGImageRef image);
/// The words as one text, line by line.
NSString *vlad_text_of(NSArray<VladWordBox *> *words);
/// The text in the image of a file, nil if it is not one. It waits for it: never
/// on the main thread.
NSString *vlad_ocr(NSString *path);
/// The words of a picture that is in no file, for who is looking at it. It waits
/// as well, and nil is that it could not be read.
NSArray<VladWordBox *> *vlad_words_soon(CGImageRef image);
/// The same for a band of the screen, low and wide: read in one go, without its
/// codes, in less than half the time.
NSArray<VladWordBox *> *vlad_words_of_band(CGImageRef image);
NSArray<VladWordBox *> *vlad_seen_soon(CGImageRef image, NSArray<VladCodeBox *> *__autoreleasing *codes);
/// Being the reader and not Vlad: see "vlad_reader" and tools/check_read.m.
uint64_t vlad_reader(void);
uint64_t vlad_read_start(void);
uint64_t vlad_read_ask(uint64_t id, const uint8_t *path, size_t n, uint64_t hurry);
uint64_t vlad_read_take(uint64_t id, uint8_t *out, size_t cap);
// system.m: the other commands of the launcher. 0 if it is not one.
uint64_t vlad_system(NSString *what);
// For tools/check_search.m.
void vlad_system_pretend(BOOL (^with)(NSString *what));
float vlad_volume_step(float now, int way);
BOOL vlad_may_eject(NSDictionary<NSURLResourceKey, id> *is, NSString *path);
uint32_t vlad_power_event(NSString *what);
BOOL vlad_awake(void);

// paste.m: ⌘V into the app in use, once it has the keyboard back: see
// paste.blood. 1 that it was taken on; how it ends is told as a VLAD_DEED.
uint64_t vlad_paste(void);
// The name of the app in front, which it would paste into: nothing if none or
// Vlad. The bytes written, never half a letter.
uint64_t vlad_front_app(uint8_t *out, size_t cap);
uint64_t vlad_app_name(NSString *name, pid_t pid, uint8_t *out, size_t cap);
// The rest is for tools/check_search.m. What is seen at each look: whether Vlad
// may press keys, secure input, the app in front at the start and now, Vlad
// itself, whether Vlad still has the keyboard and whether a modifier is held.
typedef struct { BOOL reaches, secure; pid_t target, front, me; BOOL keyed, held; } VladPasteWorld;
typedef enum { VLAD_PASTE_WAIT, VLAD_PASTE_POST, VLAD_PASTE_TELL, VLAD_PASTE_ASK } VladPasteStep;
VladPasteStep vlad_paste_step(VladPasteWorld now, BOOL late);
/// The key that writes "v" with ⌘ in a layout; in the one in use with NULL.
uint16_t vlad_key_of_v(void *layout);
/// Blocks take the place of what is seen, and of the keys and the question.
void vlad_paste_pretend(VladPasteWorld (^see)(void), void (^act)(NSString *what));

// place.m: moving the window in front. 0 if it is not one of its commands.
uint64_t vlad_place_run(NSString *what);
// The rest is for tools/check_place.m. Frames count from the top left.
void vlad_place_pretend(BOOL (^with)(NSString *what));
CGRect vlad_place_flip(CGRect r, CGFloat tall);
NSInteger vlad_place_screen(CGRect window, const CGRect *areas, NSInteger n);
NSInteger vlad_place_next(NSInteger at, const CGRect *areas, NSInteger n);
CGRect vlad_place_inside(CGRect r, CGRect area);
CGRect vlad_place_frame(NSString *what, CGRect window, CGRect area);
CGRect vlad_place_moved(CGRect window, CGRect from, CGRect to);
@interface VladPlaces : NSObject
- (instancetype)initWithRoom:(NSUInteger)room;
@property(readonly) NSUInteger count;
- (void)keep:(CGRect)frame of:(id)window;
- (BOOL)frame:(CGRect *)frame of:(id)window;
- (void)forget:(id)window;
- (void)prune:(BOOL (^)(id window))gone;
@end
uint64_t vlad_place_window(AXUIElementRef app, id window, NSString *what, const CGRect *areas, NSInteger n, VladPlaces *kept);

// shot.m: "area", "words" or "screen".
uint64_t vlad_shoot(NSString *what);
/// What the system's tool is told, for a place of the screen or for a window.
NSArray<NSString *> *vlad_shot_args(NSRect r, uint32_t window, NSString *file);
/// Takes it into a file, which is of whoever asked; there is none if it failed.
void vlad_shot_into(NSRect r, uint32_t window, void (^over)(NSString *file));
/// Reads that file, away from the main thread: first the picture as it flies, that
/// is NULL if it cannot be made, and then the PNG that is kept. NO if it is none.
BOOL vlad_shot_read(NSString *file, void (^seen)(CGImageRef light), void (^kept)(NSData *png));
/// A picture of the screen, kept and flown to the notch from where it was.
void vlad_shot_keep(NSData *png, NSRect from);

// pick.m: choosing what goes in it. A window of these is never the island.
@interface VladAside : NSPanel
- (instancetype)initWithFrame:(NSRect)frame;
@property BOOL keys;
@end
BOOL vlad_is_aside(NSWindow *window);
/// The frame around what is chosen, for a layer that counts from the top.
@interface VladFrame : CALayer
- (instancetype)initWithScale:(CGFloat)scale;
/// Without the dark around it: what it is on is only offered.
@property BOOL light;
/// Without its size: another screen, with the rest of it, says it.
@property BOOL quiet;
/// Where it is on its way to, if it is: its size is that one's, and the colour
/// leaves from the start if it is all of a screen.
@property NSRect goal;
- (void)surround:(NSRect)r within:(NSRect)all dyed:(BOOL)dyed;
@end
void vlad_pick(BOOL words, void (^over)(NSRect r, uint32_t window));
void vlad_pick_end(void);
BOOL vlad_picking(void);
/// To be taken as far as one scrolls it: asked for from the start, or with Shift.
void vlad_pick_long(void (^over)(NSRect r, uint32_t window));
BOOL vlad_picked_long(void);
/// What was chosen stays framed, and all presses go to what is behind.
void vlad_pick_through(void);
/// The window of an app under a point, and where it is, both from the bottom left.
uint32_t vlad_window_at(NSPoint p, NSRect *frame, pid_t *pid);
/// For tools/check_parts.m: what is under a point, in the place of this Mac. It
/// gives the window, its frame and its parts, inside out, from the bottom left.
void vlad_pick_pretend(NSArray<NSValue *> *(^with)(NSPoint p, uint32_t *window, NSRect *frame));
/// What can be done, for the foot of a screen of this size.
NSView *vlad_foot_hint(NSString *said, NSSize all);

// parts.m: the parts of a window, from the top left of the first screen.
void vlad_parts_at(CGPoint p, uint32_t window, pid_t pid, CGRect frame, void (^then)(CGPoint p, uint32_t window, NSArray<NSValue *> *parts));
void vlad_parts_end(void);
NSArray<NSValue *> *vlad_parts_chain(NSArray<NSValue *> *frames, CGRect window, CGPoint p);
/// Which of them is offered first.
NSUInteger vlad_parts_first(NSArray<NSValue *> *parts);
BOOL vlad_parts_stays(CGRect lit, CGRect now, CGPoint p);
/// Where a picture changes, and the parts that tells at a point of it.
@interface VladMap : NSObject
- (instancetype)initWithImage:(CGImageRef)image size:(CGSize)size;
- (NSArray<NSValue *> *)partsAt:(CGPoint)p;
@end

// long.m: a picture longer than the screen, of something that scrolls.
@interface VladJoin : NSObject
/// How much of each one, over and under what goes in the picture, only tells where it
/// is: from 0 to 1.
@property CGFloat over, under;
@property (readonly) size_t width, tall;
/// How tall what goes in is each time, how far down of what there is the last one
/// is, and which row what there is begins at: as "tops", it counts from the first one.
@property (readonly) size_t seen;
@property (readonly) NSInteger at, top;
- (VladJoin *)now;
/// What was new each time, and at which row it goes: a later one covers what is under.
@property (readonly) NSArray *strips;
@property (readonly) NSArray<NSNumber *> *tops;
@property (readonly) BOOL full;
- (NSInteger)add:(CGImageRef)image;
- (CGImageRef)image CF_RETURNS_RETAINED;
@end
BOOL vlad_long(NSRect r, void (^over)(CGImageRef whole, CGImageRef first, CGFloat scale));
void vlad_long_end(BOOL keep);
BOOL vlad_long_on(void);
/// With Shift held the wheel of a mouse goes sideways. How far it turned, whichever
/// way it went; and an event of it without its Shift.
CGFloat vlad_wheel_turned(NSEvent *e);
void vlad_wheel_straight(CGEventRef e);
void vlad_long_pretend(CGImageRef (^take)(void));

// circle.m: "Read the Screen". Asked for again while it is on show, it goes.
uint64_t vlad_circle(void);
uint64_t vlad_circle_translate(void);
void vlad_circle_end(void);
/// A word, or a code, of a picture: what it says and where, from the top left.
/// Those of a line as it was read share its number.
@interface VladSpot : NSObject
@property (copy) NSString *text;
@property NSRect at;
@property NSInteger line;
@property BOOL code;
/// Its place as on a page, given by page.m: its row and its block, and whether
/// that block is a paragraph of several rows.
@property NSInteger row, block;
@property BOOL paragraph;
/// Where it leads, if it is an address or a code that may be opened.
@property (copy) NSURL *link;
@end
/// Read on this Mac, in pixels of a picture with "scale" of them in a point. Nil
/// if it could not be read.
NSArray<VladSpot *> *vlad_circle_words(CGImageRef image, CGFloat scale);
NSArray<VladSpot *> *vlad_circle_codes(CGImageRef image, CGFloat scale);
/// Both at once, by the reader: nil if it could not be read.
NSArray<VladSpot *> *vlad_circle_seen(CGImageRef image, CGFloat scale, NSArray<VladSpot *> *__autoreleasing *codes);
/// The text of a search or of a translation, which Blood takes and sends; and an
/// address that was asked for, only http, https or mail.
void vlad_circle_send(NSString *text, BOOL translate);
void vlad_circle_open(NSURL *link);
/// The first address in a text that may be opened, and what is shown of it.
NSURL *vlad_link_in(NSString *text);
NSString *vlad_host_of(NSURL *url);
BOOL vlad_reads_as(NSString *text, BOOL spanish);

// page.m: the words of a picture as those of a page, in the order they are read.
@interface VladPage : NSObject
@property (readonly) NSArray<VladSpot *> *words, *codes;
/// Takes in what was read, but what it had already; returns what it took.
- (NSArray<VladSpot *> *)add:(NSArray<VladSpot *> *)spots;
/// The word or code under a point.
- (VladSpot *)at:(NSPoint)p;
/// Where a drag has got to, in the block that is preferred if it can be.
- (VladSpot *)near:(NSPoint)p block:(NSInteger)prefer;
- (NSArray<VladSpot *> *)from:(VladSpot *)a to:(VladSpot *)b;
- (NSArray<VladSpot *> *)paragraph:(VladSpot *)of;
- (NSArray<VladSpot *> *)within:(NSRect)r;
- (NSArray<VladSpot *> *)codesWithin:(NSRect)r;
@end
/// The text of words that were taken, as it is copied.
NSString *vlad_page_text(NSArray<VladSpot *> *words);

// translate.m: what is put into another language at once, where it is, and how it
// looks: its rows, the size of its letters and from one row to the next. "room" is
// how wide it may get.
@interface VladPhrase : NSObject
@property (copy) NSString *text, *other;
@property NSRect at;
@property (copy) NSArray<VladSpot *> *words;
@property NSInteger rows;
@property CGFloat size, pitch, room;
@property NSColor *paper, *ink;
@end
NSArray<VladPhrase *> *vlad_pieces(NSArray<VladSpot *> *words);
void vlad_piece_look(VladPhrase *one, CGImageRef still, NSSize size);
CGFloat vlad_piece_fit(VladPhrase *one, NSRect *place);
CALayer *vlad_piece_layer(VladPhrase *one, CGFloat scale);
/// The program that knows the other languages, and what it is asked: see
/// translate.swift.
NSString *vlad_translate_tongue(void);
NSTask *vlad_translate(NSString *tongue, NSArray<NSString *> *texts, BOOL spanish, void (^line)(NSDictionary *told));
/// Asks macOS to download a pair of languages, the quick ones if there are.
uint64_t vlad_translate_get(NSString *from, NSString *to);
/// 0 looks at how they stand, told as VLAD_TONGUES; 1 asks for them; 2 says that they
/// were offered already.
uint64_t vlad_tongues(uint64_t want);
/// Whether to offer them: only the first time it is asked.
BOOL vlad_tongues_offer(void);
void vlad_tongues_pretend(NSString *program);
void vlad_translate_get_pretend(void (^with)(NSString *from, NSString *to));
void vlad_translate_pretend(NSTask *(^with)(NSArray<NSString *> *texts, void (^line)(NSDictionary *told)));

// shot_more.m: what can be done with what a picture of the screen holds, under it
// as it hangs. Nil if it holds no text and no code. Its buttons send "copyText",
// "search", "translate" and "openLink" to the target.
@interface VladMore : NSView
+ (instancetype)moreFor:(NSArray<VladSpot *> *)words codes:(NSArray<VladSpot *> *)codes width:(CGFloat)width target:(id)target;
@property (readonly) NSString *text;
@property (readonly) NSURL *link;
@property (readonly) NSArray<NSButton *> *buttons;
@property (readonly) NSArray<NSAccessibilityCustomAction *> *custom;
- (void)appear:(BOOL)calm;
- (void)copied;
@end

// The rest of circle.m is for tools/check_circle.m and the pictures. Where the
// card goes, from the top left: "most" is the tallest it may get.
NSRect vlad_circle_place(NSRect around, NSSize card, CGFloat most, NSRect room);
/// Built over a made-up picture and never put on screen: its view, and its card.
NSView *vlad_circle_unseen(CGImageRef still, NSSize size, CGFloat top);
NSWindow *vlad_circle_card(void);
/// What it would have opened, once.
NSString *vlad_circle_opened(void);
void vlad_circle_pretend(int calm, int solid, int strong);

// colour.m: a colour of the screen, as "#RRGGBB" in sRGB. Nil if it is none.
uint64_t vlad_dropper(void);
NSString *vlad_hex_of(NSColor *colour);

// Where the island rests on a screen: in its notch, as the black tab that passes
// for one, nowhere to be seen (it floats) or as a pill that hides.
typedef enum { VLAD_NOTCH, VLAD_TAB, VLAD_BARE, VLAD_PILL } VladRest;
VladRest vlad_rest_on(NSScreen *screen);
/// The notch of a screen, or what it would be there.
NSSize vlad_notch_of(NSScreen *screen);

// catch.m: how it flies to the notch and hangs there. The last two are for the
// checks and the pictures.
/// "from" is where it was, from the bottom left. "held" is one that is to be taken
/// from there; if not, as in the tour, it is only seen. Its number, to give it its
/// file once there is one, or 0 if it cannot be shown.
uint64_t vlad_catch(CGImageRef image, NSRect from, BOOL held);
/// What is dragged and drawn on, for the one with that number if it still hangs.
void vlad_catch_file(uint64_t one, NSData *png, uint64_t stamp);
/// The most pixels it takes to fly, on its longest side.
enum { VLAD_FLIES = 3000 };
/// Whether a point of the screen is on the one that hangs, and so not on the closed
/// island behind it.
BOOL vlad_catch_over(NSPoint p);
void vlad_catch_off(void);
void vlad_catch_ready(void);
id vlad_catch_unseen(CGImageRef image, NSRect from, NSSize screen, NSSize notch, VladRest rest);
uint64_t vlad_catch_hang(id it);
NSData *vlad_catch_pass(id it, double seconds, BOOL leave, NSSize screen);

// mark.m: the image editor. "ident" is the copy it is of, "first" what there is of
// it to show meanwhile and "from" where it was on the screen, empty if nowhere.
// NO if it cannot be read. "over" is called when it closes.
BOOL vlad_is_edit(NSWindow *window);
BOOL vlad_edit_image(uint64_t ident, NSData *png, CGImageRef first, NSRect from, void (^over)(void));
/// Before Vlad quits: asks about each image with something that is not saved, and
/// goes on once nothing is left to lose. If the answer is no, it never does.
void vlad_edit_leave(void (^then)(void));

// allow.m: the permissions that are given in System Settings.
BOOL vlad_is_allow(NSWindow *window);
// Accessibility: whether Vlad has it, and asking for it.
BOOL vlad_reaches(void);
void vlad_ask_reach(void);
BOOL vlad_sees_screen(void);
void vlad_ask_screen(void);
void vlad_ask_all(void);
// For tools/check_sheet.m: built and never put on screen, and where it would go.
NSWindow *vlad_allow_new(NSString *why);
NSRect vlad_allow_place(NSRect window, NSRect screen);

// tour.m: the tour of the first time. The rest is for tools/check_sheet.m and
// the pictures: built, moved by hand and never put on screen.
uint64_t vlad_tour(uint64_t what, uint64_t with);
/// One of the shortcuts before it starts, as in chords.blood: which, its key with
/// what is held from the bit 16, and how that key is written.
uint64_t vlad_tour_chord(uint64_t which, uint64_t how, const uint8_t *sign, size_t len);
NSWindow *vlad_tour_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm);
// The same with only what is new.
NSWindow *vlad_news_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm);
void vlad_tour_pass(NSWindow *window, double seconds);
// 0 presses the keys of the step, 1 goes on, 2 skips it all.
void vlad_tour_do(NSWindow *window, int what);
// Whether what the step asks for was done.
BOOL vlad_tour_tried(NSWindow *window);
NSInteger vlad_tour_step(NSWindow *window);
NSBitmapImageRep *vlad_tour_picture(NSWindow *window);
// The tools: how many there are, choosing one, which one it is, and the voice of
// that of dictation, made up.
NSInteger vlad_tour_tools(void);
void vlad_tour_choose(NSWindow *window, NSInteger which);
NSInteger vlad_tour_chosen(NSWindow *window);
void vlad_tour_hear(NSWindow *window, uint64_t how, uint64_t value, NSString *words);
BOOL vlad_tour_listens(NSWindow *window);
double vlad_tour_ease(double seconds, double refresh, int pictures, int *changes);

// sound.m: what the tour sounds like. The last two are for the checks.
void vlad_sound_on(void);
void vlad_sound(NSString *name, float loud);
// The music from its first hit, or from after it.
void vlad_sound_song(BOOL whole);
void vlad_sound_mute(BOOL muted);
BOOL vlad_sound_muted(void);
void vlad_sound_off(double seconds, NSString *last);
NSArray<NSString *> *vlad_sound_names(void);
BOOL vlad_sound_reads(NSString *name, NSString *folder, double *seconds);

// The everyday sounds, those of ring.blood: 0 lets go of all of it. The rest is
// for the checks: an engine that renders and is never heard, what it plays in so
// many seconds, and which files it holds and whether its engine is there.
enum { VLAD_CHIME_OFF = 0, VLAD_CHIME_COPY = 1, VLAD_CHIME_OPEN = 2, VLAD_CHIME_CLOSE = 3, VLAD_CHIME_SHOT = 4, VLAD_CHIME_FILE = 5 };
uint64_t vlad_chime(uint64_t what);
void vlad_chime_unseen(NSString *folder);
void vlad_chime_render(double seconds, double *peak, double *rms);
NSArray<NSString *> *vlad_chime_held(BOOL *engine);

// reach.m: a title of another app as it travels, one line and not too long.
NSString *vlad_reach_clean(NSString *text);

// drag.m
/// The source of the drags out of the island: it gets out of their way.
id<NSDraggingSource> vlad_drag_source(void);
void vlad_tell(uint64_t what, uint64_t a, uint64_t b);
void vlad_later(void (^what)(void));
NSString *vlad_named(NSString *from, NSString *to);
uint64_t vlad_drag(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m, const uint8_t *preview, size_t k);

// polish.m: what can be done to a picture. None of these has a window or keeps
// anything, and they run on any thread: they can follow a control as it moves. What
// they give is upright, in the colours of the picture (its profile), without where
// or when it was taken, and to be let go of by who asked. The picture given is
// never changed. To follow a control, give them "vlad_resize_to" of the picture
// once, and the picture itself for the result.
/// How it went. NO_GAIN: its file cannot be made smaller and look the same.
typedef enum { VLAD_POLISH_FAILED = 0, VLAD_POLISH_DONE = 1, VLAD_NO_SUBJECT = 2, VLAD_NO_GAIN = 3 } VladPolished;
/// The picture of a file, upright, and its pixels to 72 points (0 if it does not
/// say). NULL if it is not one, is damaged or has over 100 million pixels.
CGImageRef vlad_picture_open(NSString *path, double *dpi) CF_RETURNS_RETAINED;
/// A picture as a PNG, with the "dpi" it had and nothing else about it.
NSData *vlad_picture_png(CGImageRef image, double dpi);
/// What stands out in a picture, as Vision sees it, with the request that saw it.
/// Nil, and why, if it finds nothing or cannot look.
@class VNInstanceMaskObservation, VNImageRequestHandler;
VNInstanceMaskObservation *vlad_subjects(CGImageRef image, VNImageRequestHandler **used, VladPolished *how);
/// Some of them as a mask of the size of "image", from 0 to 1.
CVPixelBufferRef vlad_subject_mask(VNInstanceMaskObservation *seen, VNImageRequestHandler *used, NSIndexSet *which, CGImageRef image) CF_RETURNS_RETAINED;
/// What a mask leaves of a picture, with clean edges; "trim" keeps only the box it
/// takes, which "box" says in pixels from the top left.
CGImageRef vlad_cut_mask(CGImageRef image, CVPixelBufferRef mask, BOOL trim, CGRect *box, VladPolished *how) CF_RETURNS_RETAINED;
/// The subjects of a picture with soft clean edges, and nothing around them;
/// "trim" leaves only the box they take. NULL, and why, if it finds none.
CGImageRef vlad_cut_out(CGImageRef image, BOOL trim, VladPolished *how) CF_RETURNS_RETAINED;
/// A picture at "part" of its size (0.5 is half), or with its longest side as told.
/// It is only made larger if "larger": otherwise it stays as it is.
CGImageRef vlad_resize(CGImageRef image, double part, BOOL larger) CF_RETURNS_RETAINED;
CGImageRef vlad_resize_to(CGImageRef image, size_t longest, BOOL larger) CF_RETURNS_RETAINED;
/// What is asked of a smaller file: the bytes it has now, to beat by 5 % at least
/// (0, any will do); the most it may have (0, the least that looks the same); and
/// whether it may be a HEIC, half as large but unknown to most web pages.
typedef struct { size_t before, under; BOOL heic; double dpi; } VladSqueeze;
/// What came of it. "same" is whether it still looks the same: under a size that is
/// too little for it, it loses quality first, and then pixels.
typedef struct { VladPolished how; size_t bytes, wide, high; BOOL same; } VladSqueezed;
/// The smallest file of a picture: a PNG with fewer colours if it holds up, or a
/// JPEG if nothing in it is see-through. Nil, and why, if there is nothing to gain.
NSData *vlad_compress(CGImageRef image, VladSqueeze want, VladSqueezed *got);
// What goes behind a picture: nothing, one colour, the colours it has itself, or
// one of these. VLAD goes from a light to a dark one of "colour".
typedef enum { VLAD_BACK_NONE = 0, VLAD_BACK_PLAIN = 1, VLAD_BACK_OWN = 2, VLAD_BACK_VLAD = 3, VLAD_BACK_DUSK = 4, VLAD_BACK_SEA = 5,
    VLAD_BACK_NIGHT = 6, VLAD_BACK_SAND = 7 } VladBack;
/// "colour" is 0xRRGGBB. The rest is a part of the size of the picture, and so the
/// same at any size: how much margin there is around it (0.09) and how round its
/// corners are (0.014). "shadow" goes from 0 to 1.
typedef struct { VladBack back; uint32_t colour; double margin, corner, shadow; } VladBackdrop;
#define VLAD_BACKDROP_USUAL ((VladBackdrop){VLAD_BACK_VLAD, VLAD_RED, 0.09, 0.014, 1})
/// A picture in the middle of a backdrop, with not a pixel of it changed but at
/// its corners. One cut out keeps its shape, and throws its own shadow. NULL if it
/// would be too large.
CGImageRef vlad_backdrop(CGImageRef image, VladBackdrop look) CF_RETURNS_RETAINED;
/// The same, with the colours that go with another picture: the same one with
/// something covered, that is not to be told by what is behind it.
CGImageRef vlad_backdrop_as(CGImageRef image, CGImageRef as, VladBackdrop look) CF_RETURNS_RETAINED;
// Every image of the history is called ".png", and one made smaller may hold a JPEG:
// what leaves Vlad goes by what it is.
/// "png", "jpg" or "heic", from its first bytes. Nil if it is something else.
NSString *vlad_picture_kind(NSData *data);
NSPasteboardType vlad_picture_type(NSString *kind);
/// The name with the ending that goes with what it holds.
NSString *vlad_picture_named(NSString *name, NSData *data);
/// From the menu of a card: works on its image and tells VLAD_POLISHED. The second
/// keeps the result, or drops it. For Blood and the checks.
uint64_t vlad_polish(uint64_t id, const uint8_t *path, size_t n, uint64_t what, uint64_t percent);
uint64_t vlad_polished(uint64_t id, uint64_t keep);

// drop.m and convert_ui.m
void vlad_land_on(NSView *view);
void vlad_select_files(NSArray<NSString *> *paths);
void vlad_select_loose(NSArray<NSString *> *paths);
BOOL vlad_carries(NSPasteboard *board, NSInteger settled);
/// There is some format these can go to.
BOOL vlad_converts(NSArray<NSString *> *paths);

// landing.m: where what is dragged out of Vlad is dropped to be converted. With
// no screen, it comes out of the panel.
void vlad_landing_show(NSArray<NSPasteboardItem *> *items, BOOL loose, NSScreen *screen);
BOOL vlad_landing_landed(void);
void vlad_landing_end(void);
/// For tools/check_convert.m too: nil if none of it can be converted.
NSView *vlad_landing_new(NSArray<NSPasteboardItem *> *items, BOOL loose, NSSize size, CGFloat top, BOOL apart);
BOOL vlad_landing_take(NSView *view);

// stage.m: the island, while a picture of the screen is carried.
/// Has it ready to open with the picture over it, and then says whether it is: not
/// if it floats or is open.
void vlad_stage_ask(void (^ready)(BOOL));
void vlad_stage_begin(void);
void vlad_stage_end(void);
/// It is out, and takes what is dropped.
BOOL vlad_stage_open(void);
BOOL vlad_stage_takes(void);
void vlad_stage_dropped(void);
/// For pointer.m: what lays the panel out is kept, or left out, and not done now.
BOOL vlad_staged(void);
BOOL vlad_stage_keep(BOOL first, CGFloat w, CGFloat h, void (^again)(void));
/// For tools/check_convert.m too.
uint64_t vlad_stage(uint64_t what);
double vlad_stage_next(double at, double seconds, BOOL out, int full, int count);

// beside.m: whether what is in a file may be asked for, by its place and its flags.
BOOL vlad_beside_reads(NSString *path, uint32_t flags);
// film.m: the video or moving picture of that panel. For tools/check_search.m too.
uint64_t vlad_film_in(NSView *root, NSString *path, const float *at, BOOL show);
uint64_t vlad_film_state(void);

// lift.m: holding on what a picture shows, it comes away from it (DESIGN.md §20).
// What the host hears: OFF, nothing came away and the press is still its own; UP,
// something did, and the gesture is no longer its own; DONE, it went back; SAVING,
// where to save it is about to be asked, and DRAGGED, it is in the hand: a host
// over the screen steps aside; TAKEN, it was copied or searched. DONE comes last.
typedef enum { VLAD_LIFT_OFF = 0, VLAD_LIFT_UP = 1, VLAD_LIFT_DONE = 2, VLAD_LIFT_SAVING = 3, VLAD_LIFT_DRAGGED = 4, VLAD_LIFT_TAKEN = 5 } VladLiftSaid;
/// The left button went down at "at", on a picture seen whole at "shown" (screen
/// points, corners of "radius") in the window "over". "image" is what is seen,
/// upright; "file", if any, is read away from the main thread and gives the pixels
/// that are copied. Either may be nil. From here on it watches the events itself:
/// one that moves or lets go soon is left to the host.
void vlad_lift_press(CGImageRef image, NSString *file, NSRect shown, CGFloat radius, NSPoint at, NSWindow *over, void (^said)(VladLiftSaid));
/// The same, in the coordinates of a view.
void vlad_lift_press_in(CGImageRef image, NSString *file, NSView *view, NSRect shown, CGFloat radius, NSPoint at, void (^said)(VladLiftSaid));
/// Without holding, for who cannot: the largest subject comes away with its card.
void vlad_lift_show(CGImageRef image, NSString *file, NSRect shown, CGFloat radius, NSWindow *over, void (^said)(VladLiftSaid));
void vlad_lift_end(void);
/// What came away is being dragged. macOS lets go of it through the window it came
/// from: closed meanwhile, the picture would stay on the screen for good. So
/// "vlad_lift_end" does nothing until then, and the window has to stay, unseen.
BOOL vlad_lift_carrying(void);
/// The card of what came away has the keyboard.
BOOL vlad_lifting(void);
/// For the preview of the history: see "vlad_lift_zone" in lift.m.
uint64_t vlad_lift_zone(const uint8_t *path, size_t n, const float *place, size_t cap, uint64_t show);
// The rest is for tools/check_lift.m and the pictures: nothing is put on screen,
// dragged or opened from here on.
void vlad_lift_unseen(int calm, int solid, int strong);
NSEvent *vlad_lift_take(NSEvent *e);
id vlad_lift_current(void);
NSWindow *vlad_lift_stage(void);
NSWindow *vlad_lift_card(void);
NSWindow *vlad_lift_notice(void);
NSRect vlad_lift_subject(void);
NSString *vlad_lift_opened(void);
NSString *vlad_lift_toasted(void);
NSPasteboardItem *vlad_lift_carried(void);
/// From here on a drag lasts until "vlad_lift_drop", which is also for one that
/// macOS never said was over.
void vlad_lift_carry(BOOL lasts);
void vlad_lift_drop(void);

// dictate.m: 0 drops the dictation, 1 starts or ends it; and the words so far.
// The rest is for tools/check_dictate.m.
uint64_t vlad_dictate(uint64_t what, uint64_t spanish);
uint64_t vlad_dictate_text(uint8_t *out, size_t cap);
/// Who is told of it instead of Blood, nil for Blood: one of VLAD_DICTATE_… and its
/// value, which with VLAD_DICTATE_NONE is what went wrong, or 0.
void vlad_dictate_to(void (^heard)(uint64_t how, uint64_t value));
/// Whether macOS would ask for the microphone.
BOOL vlad_dictate_asks(void);
NSFileHandle *vlad_dictate_ear(NSString *path, BOOL spanish, NSTask **opened, void (^line)(NSDictionary *told));
/// How the sound of the microphone is asked for, what a piece of it has, and how
/// loud that is, from 0 to 100.
NSDictionary *vlad_dictate_format(void);
NSData *vlad_dictate_sound(CMSampleBufferRef buffer);
uint64_t vlad_dictate_level(NSData *sound);
/// The microphone was lost under a dictation.
void vlad_dictate_changed(void);
/// For tools/check_dictate.m: an ear, and what opens in the place of the microphone.
void vlad_dictate_pretend(NSString *path, BOOL (^open)(void));

// meeting.m: the calendar. "do" 1 asks for it, 2 opens where it is allowed and 3
// shows an event. The rest is for tools/check_meeting.m.
uint64_t vlad_meeting_ask(void);
uint64_t vlad_meeting_take(uint8_t *out, size_t cap);
uint64_t vlad_meeting_forget(void);
uint64_t vlad_meeting_do(uint64_t what, const uint8_t *text, size_t n);
NSString *vlad_meeting_link(NSString *url, NSString *location, NSString *notes);
NSString *vlad_meeting_lines(NSArray *events);
void vlad_meeting_pretend(NSInteger (^status)(void), NSArray *(^events)(void), void (^done)(NSString *what));

// timer.m: milliseconds of UTC, and a single wake by the clock of the wall.
uint64_t vlad_timer_now(void);
uint64_t vlad_timer_arm(uint64_t tick, uint64_t end);
