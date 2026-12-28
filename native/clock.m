// How far from UTC the clock of a place is, for the calculator of the launcher:
// the zones and their summer time are the system's. See "dates.blood".
#import <Foundation/Foundation.h>
#include <stdint.h>

// Minutes ahead of UTC in the zone "name" (empty: where the Mac is) at "when",
// milliseconds since 1970, plus 1440 so that none is negative. With "wall",
// "when" is what the clock of that zone reads and not a moment. 0 for a zone
// that macOS does not know.
uint64_t vlad_zone(const uint8_t *name, size_t n, uint64_t when, uint64_t wall) {
    @autoreleasepool {
        NSTimeZone *zone = NSTimeZone.localTimeZone;
        if (n) {
            NSString *named = [[NSString alloc] initWithBytes:name length:n encoding:NSUTF8StringEncoding];
            zone = named ? [NSTimeZone timeZoneWithName:named] : nil;
        }
        if (!zone) return 0;
        NSTimeInterval at = when / 1000.0;
        NSInteger ahead = [zone secondsFromGMTForDate:[NSDate dateWithTimeIntervalSince1970:at]];
        // The moment at which its clock reads so is that much earlier.
        for (int i = 0; wall && i < 2; i++) ahead = [zone secondsFromGMTForDate:[NSDate dateWithTimeIntervalSince1970:at - ahead]];
        return (uint64_t)(ahead / 60 + 1440);
    }
}
