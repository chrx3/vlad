// A colour of the screen, taken with the magnifier of the system. macOS shows it
// and reads the pixel itself, so it needs no permission to record the screen.
#import "vlad.h"

// Any colour, of a wide screen too, as the web and most apps write it. What
// sRGB cannot show goes to the nearest it can, channel by channel.
NSString *vlad_hex_of(NSColor *colour) {
    NSColor *plain = [colour colorUsingColorSpace:NSColorSpace.extendedSRGBColorSpace];
    // A pattern, or a colour of a list that is gone.
    if (!plain) return nil;
    CGFloat part[] = {plain.redComponent, plain.greenComponent, plain.blueComponent};
    int byte[3];
    for (int i = 0; i < 3; i++) byte[i] = (int)lround(MIN(MAX(part[i], 0), 1) * 255);
    return [NSString stringWithFormat:@"#%02X%02X%02X", byte[0], byte[1], byte[2]];
}

// Copied like any other text: its card in the history shows the colour. Given
// up, it says nothing.
uint64_t vlad_dropper(void) {
    vlad_later(^{
        // It keeps itself until something is chosen.
        [[NSColorSampler new] showSamplerWithSelectionHandler:^(NSColor *chosen) {
            if (!chosen) return;
            NSString *hex = vlad_hex_of(chosen);
            if (!hex) {
                NSBeep();
                return;
            }
            vlad_keep_text(hex, vlad_changes());
            vlad_tell(VLAD_SHOT, VLAD_SHOT_DONE, 0);
        }];
    });
    return 1;
}
