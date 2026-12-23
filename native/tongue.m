// The two languages: English unless Spanish was chosen in Settings. Blood says
// which (see "tell_tongue" in main.blood) and every text is written with both,
// side by side, where it is used. The converter and the search work away from
// the main thread, so the choice is atomic.
#import "vlad.h"
#include <stdatomic.h>

static atomic_bool vlad_spanish;

uint64_t vlad_tongue(uint64_t spanish) {
    atomic_store(&vlad_spanish, spanish != 0);
    return 1;
}

BOOL vlad_in_spanish(void) { return atomic_load(&vlad_spanish); }

NSString *vlad_say(NSString *english, NSString *spanish) {
    return vlad_in_spanish() ? spanish : english;
}

// A text that is read in the language of the moment, for what is kept and shown
// later: why a conversion failed is written by the job and read whenever the
// view asks, maybe after the language changed.
@interface VladSaid : NSString
- (instancetype)initWithEnglish:(NSString *)english spanish:(NSString *)spanish;
- (NSString *)inSpanish:(BOOL)spanish;
@end

@implementation VladSaid {
    NSString *_english, *_spanish;
}

- (instancetype)initWithEnglish:(NSString *)english spanish:(NSString *)spanish {
    if ((self = [super init])) {
        _english = [english copy];
        _spanish = [spanish copy];
    }
    return self;
}

- (NSString *)inSpanish:(BOOL)spanish { return spanish ? _spanish : _english; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (NSUInteger)length { return [self inSpanish:vlad_in_spanish()].length; }
- (unichar)characterAtIndex:(NSUInteger)at {
    NSString *now = [self inSpanish:vlad_in_spanish()];
    // The language can change between one character and the next.
    return at < now.length ? [now characterAtIndex:at] : ' ';
}
@end

NSString *vlad_both(NSString *english, NSString *spanish) {
    return [[VladSaid alloc] initWithEnglish:english spanish:spanish];
}

NSString *vlad_in(NSString *said, BOOL spanish) {
    return [said isKindOfClass:VladSaid.class] ? [(VladSaid *)said inSpanish:spanish] : said;
}

NSString *vlad_about(NSString *name, NSString *why) {
    return vlad_both([NSString stringWithFormat:@"%@: %@", name, vlad_in(why, NO)],
        [NSString stringWithFormat:@"%@: %@", name, vlad_in(why, YES)]);
}
