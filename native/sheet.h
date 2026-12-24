// The family of controls of Vlad's own windows of glass: the settings (sheet.m,
// where they are) and the image editor (mark.m).
#import "vlad.h"

// The round corners of these windows.
static const CGFloat ROUND = 28;

// The focus shows once the keyboard is what moves it.
extern BOOL vlad_by_keys;
/// What the system asks for: less motion, less transparency, more contrast.
BOOL vlad_calm(void);
BOOL vlad_solid(void);
BOOL vlad_contrasty(void);

NSColor *vlad_white(CGFloat alpha);
NSColor *vlad_rgb(uint32_t colour, CGFloat alpha);
NSBezierPath *vlad_capsule(NSRect r);
void vlad_fill(NSRect r, NSColor *colour);
/// A line of words in the middle of a place.
void vlad_words(NSString *text, NSRect in, CGFloat size, NSFontWeight weight, CGFloat alpha);
NSTextField *vlad_label(Class kind, NSString *text, CGFloat size, NSFontWeight weight, CGFloat alpha, CGFloat width);

typedef struct { CGFloat x, v, to; } VladSpring;
/// Advances it; NO once it is still.
BOOL vlad_spring(VladSpring *s, CGFloat dt);
void vlad_snap(VladSpring *s, CGFloat to);

/// Escape on any of them cancels its window.
@interface VladControl : NSView
@property NSInteger ident;
@property(nonatomic) BOOL enabled;
@property(copy) NSString *name;
@property(copy) NSString *about;
@property(strong) CADisplayLink *link;
@property CFTimeInterval last;
- (BOOL)step:(CGFloat)dt;
- (BOOL)key:(unsigned short)code;
- (void)move;
- (void)rest;
- (void)ring:(NSRect)around;
@end

// One of several: segments, or colours.
@class VladChoices;

@interface VladOption : NSView
@property NSInteger at;
@property(copy) NSString *name;
@property(weak) VladChoices *of;
@end

@interface VladChoices : VladControl {
    VladSpring pill;
}
@property NSInteger chosen;
@property(copy) NSArray<NSString *> *titles;
@property(copy) NSArray<NSNumber *> *colours;
// What picking one does; otherwise it is told.
@property(copy) void (^picked)(NSInteger at);
/// Its options, by name, and the one chosen: -1 is none.
- (void)offer:(NSArray<NSString *> *)names chosen:(NSInteger)chosen;
- (NSRect)cell:(NSInteger)at;
- (void)choose:(NSInteger)at;
@end

@interface VladButton : VladControl {
    BOOL held;
}
@property(copy) NSString *title;
@property(copy) void (^fire)(void);
/// A dot of this colour before the title; 0 none.
@property NSInteger dot;
@property BOOL marked;
@end

@interface VladFlipped : NSView
@end

// Words that are dragged through: the header moves the window.
@interface VladTitle : NSTextField
@end

/// Makes a view the pane of glass of a window. "picture" is without the glass,
/// which only a real window has.
void vlad_glaze(NSView *view, BOOL picture);
// Over the glass, so that the words read on anything behind.
@interface VladShade : VladFlipped
@property BOOL whole;
@end
