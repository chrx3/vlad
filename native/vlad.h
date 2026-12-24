// What the native files share with each other.
#import <AppKit/AppKit.h>
#include <stddef.h>
#include <stdint.h>

// How a copy is carried: the kinds of clips.blood, and links apart.
enum { VLAD_TEXT = 1, VLAD_IMAGE = 2, VLAD_FILES = 3, VLAD_LINK = 4 };
// News for Blood: see "hear" in carry.blood.
// VLAD_SHEET is about the settings, VLAD_MAC_NEWS about the search of the Mac
// (see mac.m), the four after it about the converter and VLAD_SHOT about a
// picture of the screen (see shot.m).
enum { VLAD_MENU_AT = 1, VLAD_MENU_DONE = 2, VLAD_DRAG_DONE = 3, VLAD_READ_DONE = 4, VLAD_UNSAVED = 5,
    VLAD_SHEET = 6, VLAD_MAC_NEWS = 7,
    VLAD_CONVERTING = 8, VLAD_CONVERTED = 9, VLAD_DROP_OVER = 10, VLAD_DROPPED = 11,
    VLAD_LEAVE = 12, VLAD_SHOT = 13 };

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
typedef struct { CGFloat red, green, blue, tint, frost, dim; int pace; } VladSkin;
#define VLAD_SKIN_ORIGINAL ((VladSkin){0.85, 0.05, 0.13, 1, 0, 0.42, 1})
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
uint64_t vlad_hold(uint64_t on);

// clips.m
NSString *vlad_string(const uint8_t *text, size_t n);
void vlad_poke(void);
NSInteger vlad_changes(void);
void vlad_keep_text(NSString *text, NSInteger asked);
void vlad_keep_shot(NSData *png);
// menu.m: the text in an image.
NSString *vlad_ocr(NSString *path);
// shot.m: "area", "words" or "screen".
uint64_t vlad_shoot(NSString *what);
NSArray<NSString *> *vlad_shot_args(NSString *what, NSString *file);

// allow.m: the permissions that are given in System Settings.
BOOL vlad_is_allow(NSWindow *window);
BOOL vlad_sees_screen(void);
void vlad_ask_screen(void);
// For tools/check_sheet.m: built and never put on screen, and where it would go.
NSWindow *vlad_allow_new(NSString *why);
NSRect vlad_allow_place(NSRect window, NSRect screen);

// drag.m
void vlad_tell(uint64_t what, uint64_t a, uint64_t b);
void vlad_later(void (^what)(void));
NSString *vlad_named(NSString *from, NSString *to);
uint64_t vlad_drag(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m, const uint8_t *preview, size_t k);

// drop.m and convert_ui.m
void vlad_land_on(NSView *view);
void vlad_select_files(NSArray<NSString *> *paths);
