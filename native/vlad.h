// What the native files share with each other.
#import <AppKit/AppKit.h>
#include <stddef.h>
#include <stdint.h>

// How a copy is carried: the kinds of clips.blood, and links apart.
enum { VLAD_TEXT = 1, VLAD_IMAGE = 2, VLAD_FILES = 3, VLAD_LINK = 4 };
// News for Blood: see "hear" in carry.blood.
enum { VLAD_MENU_AT = 1, VLAD_MENU_DONE = 2, VLAD_DRAG_DONE = 3, VLAD_READ_DONE = 4, VLAD_UNSAVED = 5,
    VLAD_CONVERTING = 6, VLAD_CONVERTED = 7, VLAD_DROP_OVER = 8, VLAD_DROPPED = 9 };

// How a reading of an image ended.
enum { VLAD_NOTHING = 0, VLAD_FOUND = 1, VLAD_UNREADABLE = 2 };

// pointer.m
NSPanel *vlad_panel(void);
BOOL vlad_over(NSPoint p, CGFloat margin);
uint64_t vlad_hold(uint64_t on);

// clips.m
NSString *vlad_string(const uint8_t *text, size_t n);
void vlad_poke(void);
NSInteger vlad_changes(void);
void vlad_keep_text(NSString *text, NSInteger asked);

// drag.m
void vlad_tell(uint64_t what, uint64_t a, uint64_t b);
void vlad_later(void (^what)(void));
NSString *vlad_named(NSString *from, NSString *to);
uint64_t vlad_drag(uint64_t kind, const uint8_t *what, size_t n, const uint8_t *named, size_t m, const uint8_t *preview, size_t k);

// drop.m and convert_ui.m
void vlad_land_on(NSView *view);
void vlad_select_files(NSArray<NSString *> *paths);
