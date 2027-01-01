// What is new in Vlad, as the tour shows it: see "Newer" in update.blood. With
// each version that brings something to see, its steps and its words are changed
// here, and the version in update.blood. It starts where the tour does.

static const NSInteger NEWS[] = {HELLO, FIND, PLAY, CONVERT};
enum { NEWS_COUNT = sizeof NEWS / sizeof *NEWS };

static NSArray<NSString *> *news_words(NSInteger step) {
    switch (step) {
        case HELLO: return @[vlad_say(@"What's new in Vlad", @"Novedades de Vlad"), vlad_say(@"Three things, in half a minute.", @"Tres cosas, en medio minuto.")];
        case FIND: return @[vlad_say(@"A new launcher", @"Un lanzador nuevo"), vlad_say(@"A bar with three drops: emoji, files and your history. Type, or go to them with →.", @"Una barra con tres gotas: emoji, archivos y tu historial. Escribe, o ve a ellas con →.")];
        case PLAY: return @[vlad_say(@"Your videos play", @"Tus videos se reproducen"), vlad_say(@"Videos and GIFs move beside the list, and ⌘Y shows them large.", @"Los videos y GIF se mueven junto a la lista, y ⌘Y los muestra en grande.")];
        default: return @[vlad_say(@"Convert a screenshot", @"Convierte una captura"), vlad_say(@"Drag it back up to me and choose a format. The original stays as it is.", @"Arrástrala de vuelta hasta mí y elige un formato. El original queda como estaba.")];
    }
}

// The step before or after one of them, or -1.
static NSInteger news_beside(NSInteger step, NSInteger way) {
    for (NSInteger i = 0; i < NEWS_COUNT; i++) {
        if (NEWS[i] == step) return i + way < 0 || i + way >= NEWS_COUNT ? -1 : NEWS[i + way];
    }
    return -1;
}

// The launcher on a video, which plays beside its list and then over all of it.
static void paint_film(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    pane.typed = @"";
    pane.hint = vlad_say(@"Search your files", @"Busca en tus archivos");
    paint_field(pane);
    CGFloat left = NSWidth(r) * 0.44;
    NSArray *rows = @[@[@"symbol:film", vlad_say(@"Sunset.mov", @"Atardecer.mov"), @""], @[@"symbol:photo", vlad_say(@"Waves.gif", @"Olas.gif"), @""],
        @[@"symbol:doc", vlad_say(@"Report.pdf", @"Informe.pdf"), @""], @[@"symbol:photo", vlad_say(@"Hills.png", @"Colinas.png"), @""]];
    paint_rows(pane, NSMakeRect(0, 0, left, NSHeight(r)), rows);
    // It plays all the while, and grows once it has been seen small.
    double t = pane.far, k = tour_smooth((t - 0.45) / 0.10);
    NSRect from = NSMakeRect(left + 2 * g, 68 * g, NSWidth(r) - left - 16 * g, (NSWidth(r) - left - 16 * g) * 0.60), to = NSInsetRect(r, 12 * g, 12 * g);
    NSRect now = NSMakeRect(from.origin.x + (to.origin.x - from.origin.x) * k, from.origin.y + (to.origin.y - from.origin.y) * k,
        from.size.width + (to.size.width - from.size.width) * k, from.size.height + (to.size.height - from.size.height) * k);
    paint_dusk(now, 14 * g, t);
    NSRect line = NSMakeRect(NSMinX(now) + 14 * g, NSMaxY(now) - 16 * g, NSWidth(now) - 28 * g, 4 * g);
    tour_pad(line, 2 * g, tour_white(0.38));
    line.size.width = MAX(4 * g, NSWidth(line) * t);
    tour_pad(line, 2 * g, NSColor.whiteColor);
}
