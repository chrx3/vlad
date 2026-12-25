// What the native files share with each other.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stddef.h>
#include <stdint.h>

// How a copy is carried: the kinds of clips.blood, and links apart.
enum { VLAD_TEXT = 1, VLAD_IMAGE = 2, VLAD_FILES = 3, VLAD_LINK = 4 };
// News for Blood: see "hear" in carry.blood.
// VLAD_SHEET is about the settings, VLAD_MAC_NEWS about the search of the Mac
// (see mac.m), the four after it about the converter, VLAD_SHOT about a picture
// of the screen (see shot.m), VLAD_TOUR about the tour (see tour.m) and VLAD_NEAR
// says the pointer came: 1 onto the island, 2 to where it would be elsewhere.
enum { VLAD_MENU_AT = 1, VLAD_MENU_DONE = 2, VLAD_DRAG_DONE = 3, VLAD_READ_DONE = 4, VLAD_UNSAVED = 5,
    VLAD_SHEET = 6, VLAD_MAC_NEWS = 7,
    VLAD_CONVERTING = 8, VLAD_CONVERTED = 9, VLAD_DROP_OVER = 10, VLAD_DROPPED = 11,
    VLAD_LEAVE = 12, VLAD_SHOT = 13, VLAD_TOUR = 14, VLAD_NEAR = 15,
    VLAD_CIRCLE = 20 };
// What to do with the text that was circled, and how many bytes it has: see
// circle.blood. BACK is a translation from the language of the interface.
enum { VLAD_CIRCLE_SEARCH = 1, VLAD_CIRCLE_TRANSLATE = 2, VLAD_CIRCLE_BACK = 3 };
// How a picture of the screen ended: see "shot_heard" in glance.blood. One that
// was given up says nothing. HELD hangs from the notch, and OPEN is a click there.
enum { VLAD_SHOT_DONE = 1, VLAD_SHOT_NO_TEXT = 2, VLAD_SHOT_NOT_ALLOWED = 3, VLAD_SHOT_FAILED = 4, VLAD_SHOT_HELD = 5, VLAD_SHOT_OPEN = 6 };

// How a reading of an image ended.
enum { VLAD_NOTHING = 0, VLAD_FOUND = 1, VLAD_UNREADABLE = 2 };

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
/// The island is open, as history or as launcher.
BOOL vlad_is_open(void);
/// From here on Vlad may change the pointer without being the app in front.
void vlad_allow_cursor(void);
uint64_t vlad_hold(uint64_t on);

// clips.m
NSString *vlad_string(const uint8_t *text, size_t n);
void vlad_poke(void);
NSInteger vlad_changes(void);
void vlad_keep_text(NSString *text, NSInteger asked);
/// Says the stamp it has in the history.
uint64_t vlad_keep_shot(NSData *png);
/// A picture of the screen to be dragged, with a file of its own.
NSPasteboardItem *vlad_shot_item(NSData *png, uint64_t stamp);
// menu.m: the text in an image.
NSString *vlad_ocr(NSString *path);
/// Only what a browser or the mail app takes: nil for any other address.
NSURL *vlad_address(NSString *text);
// shot.m: "area", "words" or "screen".
uint64_t vlad_shoot(NSString *what);
/// What the system's tool is told, for a place of the screen or for a window.
NSArray<NSString *> *vlad_shot_args(NSRect r, uint32_t window, NSString *file);
/// Takes it into a file, which is of whoever asked; there is none if it failed.
void vlad_shot_file(NSRect r, uint32_t window, void (^over)(NSString *file));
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
- (void)surround:(NSRect)r within:(NSRect)all dyed:(BOOL)dyed;
@end
void vlad_pick(BOOL words, void (^over)(NSRect r, uint32_t window));
void vlad_pick_end(void);
BOOL vlad_picking(void);
/// What can be done, for the foot of a screen of this size.
NSView *vlad_foot_hint(NSString *said, NSSize all);

// circle.m: circle to search. Asked for again while it is on show, it goes.
uint64_t vlad_circle(void);
void vlad_circle_end(void);
/// A word, or a code, of a picture: what it says and where, from the top left.
/// Those of a line share its number.
@interface VladSpot : NSObject
@property (copy) NSString *text;
@property NSRect at;
@property NSInteger line;
@property BOOL code;
@end
/// Read on this Mac, in pixels. Nil if the picture could not be read.
NSArray<VladSpot *> *vlad_words_in(CGImageRef image);
NSArray<VladSpot *> *vlad_codes_in(CGImageRef image);
// The rest is for tools/check_circle.m and the pictures. What was drawn: a
// click, a drag along something or a loop around it, and what it takes.
typedef enum { VLAD_CLICKED, VLAD_ALONG, VLAD_AROUND } VladTrace;
VladTrace vlad_trace_of(const NSPoint *p, size_t n);
BOOL vlad_inside(const NSPoint *p, size_t n, NSPoint at);
NSArray<VladSpot *> *vlad_taken(NSArray<VladSpot *> *words, const NSPoint *p, size_t n);
NSString *vlad_said_by(NSArray<VladSpot *> *words);
/// The first address in a text that may be opened, and what is shown of it.
NSURL *vlad_link_in(NSString *text);
NSString *vlad_host_of(NSURL *url);
BOOL vlad_reads_as(NSString *text, BOOL spanish);
/// Where the card goes, from the top left: "most" is the tallest it may get.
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
BOOL vlad_catch(CGImageRef image, NSRect from, NSData *png, uint64_t stamp);
void vlad_catch_off(void);
void vlad_catch_ready(void);
id vlad_catch_unseen(CGImageRef image, NSRect from, NSSize screen, NSSize notch, VladRest rest);
NSData *vlad_catch_pass(id it, double seconds, BOOL leave, NSSize screen);

// allow.m: the permissions that are given in System Settings.
BOOL vlad_is_allow(NSWindow *window);
BOOL vlad_sees_screen(void);
void vlad_ask_screen(void);
// For tools/check_sheet.m: built and never put on screen, and where it would go.
NSWindow *vlad_allow_new(NSString *why);
NSRect vlad_allow_place(NSRect window, NSRect screen);

// tour.m: the tour of the first time. The rest is for tools/check_sheet.m and
// the pictures: built, moved by hand and never put on screen.
uint64_t vlad_tour(uint64_t what, uint64_t with);
NSWindow *vlad_tour_unseen(NSSize size, NSSize notch, CGFloat scale, BOOL calm);
void vlad_tour_pass(NSWindow *window, double seconds);
// 0 presses the keys of the step, 1 goes on, 2 skips it all.
void vlad_tour_do(NSWindow *window, int what);
NSInteger vlad_tour_step(NSWindow *window);
NSBitmapImageRep *vlad_tour_picture(NSWindow *window);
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

// drag.m
void vlad_tell(uint64_t what, uint64_t a, uint64_t b);
void vlad_later(void (^what)(void));
NSString *vlad_named(NSString *from, NSString *to);
uint64_t vlad_drag(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m, const uint8_t *preview, size_t k);

// drop.m and convert_ui.m
void vlad_land_on(NSView *view);
void vlad_select_files(NSArray<NSString *> *paths);
