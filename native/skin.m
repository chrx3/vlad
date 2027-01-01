// What was chosen in "Apariencia", for the layers of the island: see "skin_of"
// in skin.blood. With nothing chosen they are exactly what Vlad came with.
#import <AppKit/AppKit.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>

#import "vlad.h"

static VladSkin vlad_skin_kept = VLAD_SKIN_ORIGINAL;

VladSkin vlad_skin_now(void) { return vlad_skin_kept; }

// in: the colour as 0xRRGGBB, its strength, the frost and the darkness from 0
// to 1, the pace and whether it rests as a pill.
uint64_t vlad_skin(const float *in, size_t cap) {
    if (!in || cap < 5) return 0;
    VladSkin skin = VLAD_SKIN_ORIGINAL;
    uint32_t colour = (uint32_t)in[0];
    // The original is written as it always was, not rounded to a byte.
    if (colour != VLAD_RED) {
        skin.red = (colour >> 16 & 255) / 255.0;
        skin.green = (colour >> 8 & 255) / 255.0;
        skin.blue = (colour & 255) / 255.0;
    }
    // Back to whole hundredths: 0.42 as a float is not the 0.42 of before.
    skin.tint = round(in[1] * 100) / 100.0;
    skin.frost = round(in[2] * 100) / 100.0;
    skin.dim = round(in[3] * 100) / 100.0;
    skin.pace = (int)in[4];
    skin.pill = cap > 5 && in[5] > 0.5f;
    vlad_skin_kept = skin;
    return 1;
}

// The whole of each body frosted, from clear glass to none of it showing
// through. "panes" are those of "vlad_glass": the edge and the drop come first.
// It goes right over the glass, under what is painted on it.
void vlad_frost_bodies(NSView *root, NSView *glasses, const float *panes) {
    static NSView *box;
    // All but the bar of the filters, which has its own: see vlad_pads.
    enum { BODIES = 6, FILTERS = 2 };
    static NSVisualEffectView *frost[BODIES];
    CGFloat chosen = vlad_skin_kept.frost;
    // Nothing chosen: nothing is even built.
    if (!root || (!box && chosen <= 0)) return;
    if (!box) {
        box = [[NSView alloc] initWithFrame:root.bounds];
        box.wantsLayer = YES;
        for (int i = 0; i < BODIES; i++) {
            if (i == FILTERS) continue;
            NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
            v.material = NSVisualEffectMaterialHUDWindow;
            v.blendingMode = NSVisualEffectBlendingModeBehindWindow;
            v.state = NSVisualEffectStateActive;
            v.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
            v.wantsLayer = YES;
            v.layer.masksToBounds = YES;
            [box addSubview:v];
            frost[i] = v;
        }
    }
    if (box.superview != root) {
        box.frame = root.bounds;
        box.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [root addSubview:box positioned:glasses ? NSWindowAbove : NSWindowBelow relativeTo:glasses];
    }
    box.hidden = chosen <= 0;
    CGFloat height = root.bounds.size.height;
    for (int i = 0; i < BODIES; i++) {
        if (i == FILTERS) continue;
        const float *g = panes + i * 7;
        CGFloat strength = chosen * MIN(g[5], 1);
        frost[i].hidden = strength <= 0.01 || g[2] < 2 || g[3] < 2;
        if (frost[i].hidden) continue;
        frost[i].frame = NSMakeRect(g[0], height - g[1] - g[3], g[2], g[3]);
        frost[i].layer.cornerRadius = g[4];
        frost[i].alphaValue = strength;
    }
}
