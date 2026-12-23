// What the native files share with each other.
#import <AppKit/AppKit.h>
#include <stddef.h>
#include <stdint.h>

// How a copy is carried: the kinds of clips.blood, and links apart.
enum { VLAD_TEXT = 1, VLAD_IMAGE = 2, VLAD_FILES = 3, VLAD_LINK = 4 };
// News for Blood: see "hear" in carry.blood.
// VLAD_MAC_NEWS is about the search of the Mac: see mac.m.
enum { VLAD_MENU_AT = 1, VLAD_MENU_DONE = 2, VLAD_DRAG_DONE = 3, VLAD_READ_DONE = 4, VLAD_UNSAVED = 5, VLAD_MAC_NEWS = 6 };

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
