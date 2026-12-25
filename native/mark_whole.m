// What the editor does to a whole image: takes its background away, puts another
// behind, and the colours that are offered for it. How it is done is in polish.m;
// here is what an image made that way was made of, so that it can be done another
// way later without piling one on the other.
#import "mark.h"

// The colour of Vlad as it is in Appearance.
static VladBackdrop whole_look(VladBack back) {
    VladBackdrop look = VLAD_BACKDROP_USUAL;
    VladSkin skin = vlad_skin_now();
    look.back = back;
    look.colour = (uint32_t)lround(skin.red * 255) << 16 | (uint32_t)lround(skin.green * 255) << 8 | (uint32_t)lround(skin.blue * 255);
    return look;
}

@implementation VladMaker {
    // The last one without its background, and what it was of.
    CGImageRef _cut;
    VladPhoto *_of;
    NSRect _part;
}
- (void)dealloc { CGImageRelease(_cut); }
- (void)forget {
    CGImageRelease(_cut);
    _cut = NULL;
    _of = nil;
}

- (CGImageRef)cut:(CGImageRef)image of:(VladStart *)start how:(VladPolished *)how {
    if (_cut && _of == start.photo && NSEqualRects(_part, start.crop)) return _cut;
    [self forget];
    // All of its place stays, or the marks would not be over what they were.
    _cut = vlad_cut_out(image, NO, how);
    _of = start.photo;
    _part = start.crop;
    return _cut;
}

- (VladPhoto *)make:(VladWhole)want of:(CGImageRef)image from:(VladStart *)start marks:(NSArray<VladMark *> *)marks how:(VladPolished *)how {
    *how = VLAD_POLISH_FAILED;
    NSRect all = NSMakeRect(0, 0, CGImageGetWidth(image), CGImageGetHeight(image));
    CGImageRef part = image ? NSEqualRects(start.crop, all) ? CGImageRetain(image) : CGImageCreateWithImageInRect(image, start.crop) : NULL;
    CGImageRef on = part && want.cut ? [self cut:part of:start how:how] : part, out = NULL;
    if (on && want.back == VLAD_BACK_NONE) out = CGImageRetain(on);
    else if (on) {
        NSMutableArray *covers = [NSMutableArray array];
        for (VladMark *m in marks) if (m.kind == VLAD_COVER) [covers addObject:[m moved:NSMakeSize(-start.crop.origin.x, -start.crop.origin.y)]];
        CGImageRef as = covers.count ? vlad_image_marked(on, covers, (NSRect){NSZeroPoint, start.crop.size}) : CGImageRetain(on);
        out = vlad_backdrop_as(on, as, whole_look(want.back));
        CGImageRelease(as);
    }
    VladPhoto *made = out ? [[VladPhoto alloc] initWithImage:out] : nil;
    made.from = start.photo;
    made.taken = start.crop;
    made.put = out ? NSMakePoint((CGImageGetWidth(out) - start.crop.size.width) / 2, (CGImageGetHeight(out) - start.crop.size.height) / 2) : NSZeroPoint;
    made.cut = want.cut;
    made.back = want.back;
    if (made) *how = VLAD_POLISH_DONE;
    CGImageRelease(out);
    CGImageRelease(part);
    return made;
}
@end

// ---- what is offered ----

VladBack vlad_back(NSInteger at) {
    static const VladBack all[VLAD_BACKS] = {VLAD_BACK_NONE, VLAD_BACK_OWN, VLAD_BACK_VLAD, VLAD_BACK_DUSK, VLAD_BACK_SEA, VLAD_BACK_NIGHT, VLAD_BACK_SAND};
    return all[at];
}

NSString *vlad_back_name(NSInteger at) {
    switch (vlad_back(at)) {
        case VLAD_BACK_OWN: return vlad_say(@"Colors of the Image", @"Colores de la imagen");
        case VLAD_BACK_VLAD: return @"Vlad";
        case VLAD_BACK_DUSK: return vlad_say(@"Dusk", @"Atardecer");
        case VLAD_BACK_SEA: return vlad_say(@"Sea", @"Mar");
        case VLAD_BACK_NIGHT: return vlad_say(@"Night", @"Noche");
        case VLAD_BACK_SAND: return vlad_say(@"Sand", @"Arena");
        default: return vlad_say(@"No Backdrop", @"Sin fondo agregado");
    }
}

// Nothing is over them: only the colours are seen.
NSArray *vlad_back_dots(CGImageRef image) {
    CGColorSpaceRef colours = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, 48, 48, 8, 0, colours, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colours);
    CGImageRef clear = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    NSMutableArray *out = [NSMutableArray array];
    for (NSInteger at = 0; at < VLAD_BACKS; at++) {
        VladBackdrop look = whole_look(vlad_back(at));
        look.margin = look.corner = look.shadow = 0;
        CGImageRef dot = vlad_backdrop_as(clear, image, look);
        [out addObject:dot ? CFBridgingRelease(dot) : NSNull.null];
    }
    CGImageRelease(clear);
    return out;
}
