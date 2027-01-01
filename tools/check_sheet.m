// Checks the window of the settings without ever putting it on screen: what a
// screen reader finds, what the keyboard and the pointer do to its controls and
// that nothing is cut off. See tools/check.sh.
#import <AppKit/AppKit.h>
#include <stdint.h>

#import "vlad.h"

uint64_t vlad_heard(uint64_t *out, size_t cap);

// What the controls of sheet.m answer to.
@interface NSView (Checks)
- (NSRect)knob;
- (BOOL)performKeyEquivalent:(NSEvent *)e;
- (void)show:(NSString *)all;
- (void)showOn:(NSScreen *)screen calm:(BOOL)calm stays:(double)stays;
- (void)gone;
@end

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

// As "sheet_text" in settings.blood writes it, with its longest words.
static NSString *const SHEET =
    @"look\t14224673\t1\n"
    @"page\tGeneral\ngroup\t\n"
    @"switch\t1\t0\t0\tAbrir al iniciar sesión\tDisponible al instalarlo en Aplicaciones.\n"
    @"switch\t3\t1\t1\tLatido al guardar\tEl borde se asoma cuando entra una copia.\n"
    @"switch\t21\t0\t1\tSonidos\tGotas suaves al copiar o al abrir la isla.\n"
    @"switch\t2\t0\t1\tGuardar lo que copias\tNo se puede escribir en el disco: al salir se pierde.\n"
    @"group\tLanzador\nsegments\t6\t3\tAtajo: Espacio con…\t⌥|⌥⇧|⌃⌥|⌘|Ninguno\n"
    @"note\t⌘Espacio está ocupado\tLo usa macOS. Desactívalo en Ajustes del Sistema › Teclado › Funciones rápidas de teclado, o elige otro.\n"
    @"switch\t24\t1\t1\tMover ventanas con el teclado\t⌃⌥ con flechas y letras. Necesita Accesibilidad.\n"
    @"note\t15 atajos de ventanas están ocupados\tLos usa macOS u otra app. Los demás funcionan.\n"
    @"button\t7\tOlvidar\tOlvidar lo que aprendió el lanzador\tLo que aprendió de ti\t400 búsquedas, solo en este Mac.\n"
    @"group\t\nsegments\t5\t1\tIdioma\tEnglish|Español\n"
    @"button\t26\tDescargar\tDescargar la traducción más rápida\tTraducción más rápida\tmacOS descarga inglés y español una sola vez.\n"
    @"group\tActualizaciones\nswitch\t22\t1\t1\tBuscar actualizaciones\tPregunta a GitHub al abrir y una vez al día.\n"
    @"button\t23\tActualizar\tActualizar Vlad\tSalió Vlad 0.10.12\tDescárgala de la página que se abrió.\n"
    @"foot\tVlad 0.6.1 · Todo se queda en este Mac.\n"
    @"page\tApariencia\ngroup\tColor\n"
    @"swatches\t10\t0\t14224673\t14224673,13179504,11750661,881991,28800,1204697,7551193,6054251\tRojo,Frambuesa,Naranja,Verde,Turquesa,Azul,Violeta,Grafito\n"
    @"note\tEse color es muy claro\tVlad lo oscurece para que el texto se lea.\n"
    @"slider\t12\t100\t0\t100\t5\tIntensidad del color\t100 %\t\t\n"
    @"slider\t15\t42\t30\t80\t2\tOscurecido detrás de las palabras\t42 %\tClaro\tOscuro\n"
    @"group\tTexto y movimiento\n"
    @"segments\t16\t1\tTexto de las tarjetas\tChico|Normal|Grande\n"
    @"action\t18\t0\tVolver al original\n"
    @"page\tHistorial\ngroup\t\n"
    @"button\t4\tSí, borrar\tSí, borrar imágenes antiguas\tImágenes de hace más de 30 días\t¿Borrar 9999 imágenes? Se liberan 999,0 GB.\n"
    @"note\t25 copias · 3,4 MB\tLo marcado como secreto no se guarda.\n"
    @"group\tApps que no se guardan\n"
    @"button\t100\tQuitar\tQuitar Llavero de la oficina central de Santiago\tLlavero de la oficina central de Santiago\t\n"
    @"page\tAtajos\ngroup\t\n"
    @"chord\t30\t⌃⌥V\tAbrir y cerrar\tEl portapapeles, con el teclado.\n"
    @"chord\t31\t⌃⌥⇧⌘Espacio\tCapturar la pantalla\tLo usa macOS u otra app: elige otro.\n"
    @"chord\t33\t\tDictar\t⌃⌥⇧⌘Espacio ya es «Capturar la pantalla».\n"
    @"action\t34\t1\tVolver al original\ngroup\t\n"
    @"key\t⌃⌥←→↑↓\tMueve la ventana; también con ⏎ C U I J K D G T N ⌫\n"
    @"key\tArrastrar\tSaca una tarjeta; desde arriba, despega\n";

// The same in English.
static NSString *const SHEET_EN =
    @"look\t14224673\t1\n"
    @"page\tGeneral\ngroup\t\n"
    @"switch\t1\t0\t0\tOpen at Login\tAvailable once it's installed in Applications.\n"
    @"switch\t3\t1\t1\tPulse on Save\tThe edge peeks out when a copy comes in.\n"
    @"switch\t21\t0\t1\tSounds\tSoft drops when you copy or open the island.\n"
    @"switch\t2\t0\t1\tSave What You Copy\tCan't write to disk: it will be lost when you quit.\n"
    @"group\tLauncher\nsegments\t6\t3\tShortcut: Space with…\t⌥|⌥⇧|⌃⌥|⌘|None\n"
    @"note\t⌘Space Is Taken\tmacOS uses it. Turn it off in System Settings › Keyboard › Keyboard Shortcuts, or choose another.\n"
    @"switch\t24\t1\t1\tMove Windows with the Keyboard\t⌃⌥ with arrows and letters. Needs Accessibility.\n"
    @"note\t15 Window Shortcuts Are Taken\tmacOS or another app uses them. The rest work.\n"
    @"button\t7\tForget\tForget what the launcher learned\tLearned from You\t400 searches, only on this Mac.\n"
    @"group\t\nsegments\t5\t0\tLanguage\tEnglish|Español\n"
    @"button\t26\tDownload\tDownload the faster translation\tFaster Translation\tmacOS downloads English and Spanish once.\n"
    @"group\tUpdates\nswitch\t22\t1\t1\tLook for Updates\tAsks GitHub on opening and once a day.\n"
    @"button\t23\tUpdate\tUpdate Vlad\tVlad 0.10.12 is out\tDownload it from the page that opened.\n"
    @"foot\tVlad 0.6.1 · Everything stays on this Mac.\n"
    @"page\tAppearance\ngroup\tColor\n"
    @"swatches\t10\t0\t14224673\t14224673,13179504,11750661,881991,28800,1204697,7551193,6054251\tRed,Raspberry,Orange,Green,Teal,Blue,Violet,Graphite\n"
    @"note\tThat color is very light\tVlad darkens it so the text can be read.\n"
    @"slider\t12\t100\t0\t100\t5\tColor Intensity\t100%\t\t\n"
    @"slider\t15\t42\t30\t80\t2\tShading Behind Text\t42%\tLight\tDark\n"
    @"group\tText and Motion\n"
    @"segments\t16\t1\tCard Text\tSmall|Default|Large\n"
    @"action\t18\t0\tRestore Defaults\n"
    @"page\tHistory\ngroup\t\n"
    @"button\t4\tYes, Delete\tYes, Delete old images\tImages older than 30 days\tDelete 9999 images? Frees 999.0 GB.\n"
    @"note\t25 copies · 3.4 MB\tWhat's marked as secret isn't saved.\n"
    @"group\tIgnored Apps\n"
    @"button\t100\tRemove\tRemove Head Office Keychain of San Francisco\tHead Office Keychain of San Francisco\t\n"
    @"page\tShortcuts\ngroup\t\n"
    @"chord\t30\t⌃⌥V\tOpen and Close\tThe clipboard, with the keyboard.\n"
    @"chord\t31\t⌃⌥⇧⌘Space\tTake a Screenshot\tmacOS or another app uses it: choose another.\n"
    @"chord\t33\t\tDictate\t⌃⌥⇧⌘Space is already “Take a Screenshot”.\n"
    @"action\t34\t1\tRestore Defaults\ngroup\t\n"
    @"key\t⌃⌥←→↑↓\tMove the window; also with ⏎ C U I J K D G T N ⌫\n"
    @"key\tDrag\tTake a card out; from the top, detach\n";

// Every view under one, itself too.
static void walk(NSView *view, NSMutableArray<NSView *> *out) {
    [out addObject:view];
    for (NSView *sub in view.subviews) walk(sub, out);
}

static NSArray<NSView *> *all_of(NSWindow *window) {
    NSMutableArray<NSView *> *out = [NSMutableArray array];
    walk(window.contentView, out);
    return out;
}

static BOOL ours(NSView *view) { return [NSStringFromClass(view.class) hasPrefix:@"Vlad"]; }

static NSView *named(NSWindow *window, NSString *label) {
    for (NSView *view in all_of(window)) {
        if (ours(view) && [view.accessibilityLabel isEqualToString:label]) return view;
    }
    return nil;
}

static NSUInteger lenses(NSWindow *window) {
    NSUInteger n = 0;
    for (NSView *view in all_of(window)) n += [NSStringFromClass(view.class) isEqualToString:@"VladLens"];
    return n;
}

// The oldest news, as "id:value"; empty if there is none.
static NSString *heard(void) {
    uint64_t news[3];
    if (!vlad_heard(news, 3)) return @"";
    if (news[0] != VLAD_SHEET) return @"other";
    return [NSString stringWithFormat:@"%llu:%llu", news[1], news[2]];
}

static NSString *last_heard(void) {
    NSString *last = @"", *next;
    while ((next = heard()).length) last = next;
    return last;
}

static NSEvent *key(unsigned short code, NSEventModifierFlags held, NSString *chars) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held timestamp:0
        windowNumber:0 context:nil characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:code];
}

static void press_key(NSView *view, unsigned short code) { [view keyDown:key(code, 0, @"")]; }

// A pointer event at a point of the view. Handed to it, not to the system.
static NSEvent *pointer(NSEventType type, NSView *view, CGFloat x) {
    NSPoint at = [view convertPoint:NSMakePoint(x, view.bounds.size.height / 2) toView:nil];
    return [NSEvent mouseEventWithType:type location:at modifierFlags:0 timestamp:0 windowNumber:0 context:nil
        eventNumber:0 clickCount:1 pressure:1];
}

static void drag(NSView *view, CGFloat from, CGFloat to) {
    [view mouseDown:pointer(NSEventTypeLeftMouseDown, view, from)];
    if (to != from) [view mouseDragged:pointer(NSEventTypeLeftMouseDragged, view, to)];
    [view mouseUp:pointer(NSEventTypeLeftMouseUp, view, to)];
}

// Each control says its name, its role and how it stands.
static void names(void) {
    BOOL all = YES;
    NSUInteger controls = 0;
    for (NSInteger tab = 0; tab < 4; tab++) {
        NSWindow *window = vlad_sheet_unseen(SHEET, tab, 0);
        for (NSView *view in all_of(window)) {
            if (!ours(view) || !view.isAccessibilityElement) continue;
            controls++;
            if (!view.accessibilityLabel.length || !view.accessibilityRole) {
                all = NO;
                printf("     no name: %s\n", NSStringFromClass(view.class).UTF8String);
            }
        }
        all = all && named(window, @"Cerrar ajustes") && named(window, @"Secciones");
    }
    expect(all && controls > 30, "every control has a name for VoiceOver");
}

static void switches(void) {
    NSWindow *window = vlad_sheet_unseen(SHEET, 0, 0);
    NSView *beat = named(window, @"Latido al guardar"), *keep = named(window, @"Guardar lo que copias");
    NSView *login = named(window, @"Abrir al iniciar sesión");
    expect([beat.accessibilitySubrole isEqualToString:NSAccessibilitySwitchSubrole] && [beat.accessibilityValue boolValue]
        && ![keep.accessibilityValue boolValue] && beat.accessibilityHelp.length, "a switch says it is one, and whether it is on");
    expect(NSMidX([beat knob]) - NSMidX([keep knob]) >= 17, "on and off differ by the place of the knob");
    expect([beat knob].size.width > [beat knob].size.height * 1.4, "the knob is a wide capsule");
    expect(lenses(window) == 0, "at rest there is no glass on any knob");
    last_heard();

    press_key(keep, 49);
    expect([heard() isEqualToString:@"2:1"] && [keep.accessibilityValue boolValue], "space turns a switch on and tells");
    press_key(keep, 36);
    expect([heard() isEqualToString:@"2:0"] && ![keep.accessibilityValue boolValue], "Return turns it off");
    expect([beat accessibilityPerformPress] && [heard() isEqualToString:@"3:0"], "VoiceOver can press it");
    expect(!login.isAccessibilityEnabled && ![login accessibilityPerformPress] && !login.acceptsFirstResponder
        && !heard().length, "one that is not available does nothing");
    press_key(login, 49);
    drag(login, 20, 20);
    expect(!heard().length, "nor by the keyboard or the pointer");
    NSView *moves = named(window, @"Mover ventanas con el teclado");
    expect([moves.accessibilityValue boolValue] && [moves accessibilityPerformPress] && [heard() isEqualToString:@"24:0"],
        "the switch of the window shortcuts tells");

    drag(keep, 20, 20);
    expect([heard() isEqualToString:@"2:1"], "a click turns it over");
    drag(keep, 40, 6);
    expect([heard() isEqualToString:@"2:0"], "and it can be dragged to the other side");
    drag(keep, 20, 26);
    expect(!heard().length && ![keep.accessibilityValue boolValue], "a short drag stays where it was");
    drag(keep, 20, 200);
    expect([heard() isEqualToString:@"2:1"], "a long one past the end stays on that side");

    // The glass of the knob, with the springs still so that it is there at once.
    [keep mouseDown:pointer(NSEventTypeLeftMouseDown, keep, 45)];
    expect(lenses(window) == 1 && [keep knob].size.height > 24, "pressed, the knob grows and turns to glass");
    [keep mouseUp:pointer(NSEventTypeLeftMouseUp, keep, 45)];
    expect(lenses(window) == 0 && [keep knob].size.height == 20, "let go, it is solid again");
    [beat mouseDown:pointer(NSEventTypeLeftMouseDown, beat, 20)];
    [keep mouseDown:pointer(NSEventTypeLeftMouseDown, keep, 45)];
    expect(lenses(window) == 1, "one glass for all of them");
    [keep mouseUp:pointer(NSEventTypeLeftMouseUp, keep, 45)];
    [beat mouseUp:pointer(NSEventTypeLeftMouseUp, beat, 20)];
    last_heard();

    vlad_sheet_pretend(1, 1);
    [keep mouseDown:pointer(NSEventTypeLeftMouseDown, keep, 45)];
    expect(lenses(window) == 0 && [keep knob].size.height > 24, "with less transparency it grows and stays solid");
    [keep mouseUp:pointer(NSEventTypeLeftMouseUp, keep, 45)];
    vlad_sheet_pretend(1, 0);
    last_heard();
}

static void sliders(void) {
    NSWindow *window = vlad_sheet_unseen(SHEET, 1, 0);
    NSView *dim = named(window, @"Oscurecido detrás de las palabras");
    expect([dim.accessibilityRole isEqualToString:NSAccessibilitySliderRole] && [dim.accessibilityValue integerValue] == 42
        && [dim.accessibilityMinValue integerValue] == 30 && [dim.accessibilityMaxValue integerValue] == 80
        && [dim.accessibilityValueDescription isEqualToString:@"42 %"], "a slider says its value and its ends");
    last_heard();
    press_key(dim, 124);
    expect([heard() isEqualToString:@"15:44"] && [heard() isEqualToString:@"19:0"], "an arrow moves a step, and is written down");
    press_key(dim, 123);
    expect([heard() isEqualToString:@"15:42"], "and back");
    press_key(dim, 119);
    expect([last_heard() isEqualToString:@"19:0"] && [dim.accessibilityValue integerValue] == 80, "End goes to the end");
    press_key(dim, 124);
    expect([dim.accessibilityValue integerValue] == 80, "never past it");
    press_key(dim, 115);
    expect([dim.accessibilityValue integerValue] == 30, "Home to the start");
    press_key(dim, 116);
    expect([dim.accessibilityValue integerValue] == 40, "Page Up moves five steps");
    expect([dim accessibilityPerformIncrement] && [dim.accessibilityValue integerValue] == 42
        && [dim accessibilityPerformDecrement] && [dim.accessibilityValue integerValue] == 40, "VoiceOver moves it");
    last_heard();
    CGFloat width = dim.bounds.size.width;
    [dim mouseDown:pointer(NSEventTypeLeftMouseDown, dim, width - 2)];
    expect([dim.accessibilityValue integerValue] == 80 && lenses(window) == 1, "a click on the track goes there, under glass");
    // Blood answers while the hand is still on it, with a value already old.
    [window.contentView show:SHEET];
    expect(named(window, @"Oscurecido detrás de las palabras") == dim && [dim.accessibilityValue integerValue] == 80
        && lenses(window) == 1, "what Blood says meanwhile does not take it from the hand");
    [dim mouseDragged:pointer(NSEventTypeLeftMouseDragged, dim, -40)];
    expect([dim.accessibilityValue integerValue] == 30, "and it follows the hand");
    [dim mouseUp:pointer(NSEventTypeLeftMouseUp, dim, -40)];
    expect([last_heard() isEqualToString:@"19:0"] && lenses(window) == 0, "letting go writes it down");
}

static void choices(void) {
    NSWindow *window = vlad_sheet_unseen(SHEET, 1, 0);
    NSView *size = named(window, @"Texto de las tarjetas"), *colour = named(window, @"Color");
    NSView *large = named(window, @"Grande"), *normal = named(window, @"Normal");
    expect([size.accessibilityRole isEqualToString:NSAccessibilityRadioGroupRole]
        && [large.accessibilityRole isEqualToString:NSAccessibilityRadioButtonRole]
        && [normal.accessibilityValue boolValue] && ![large.accessibilityValue boolValue], "segments are a group of options");
    last_heard();
    press_key(size, 124);
    expect([heard() isEqualToString:@"16:2"] && [large.accessibilityValue boolValue], "an arrow chooses the next");
    press_key(size, 124);
    expect(!heard().length, "and stops at the last");
    expect([named(window, @"Color Azul") accessibilityPerformPress] && [heard() isEqualToString:@"10:5"], "a colour is chosen");
    press_key(colour, 123);
    expect([heard() isEqualToString:@"10:4"], "and the arrows go along them");
    expect(named(window, @"Otro color…") != nil, "another colour has its button");
    NSView *back = named(window, @"Volver al original");
    expect(!back.isAccessibilityEnabled && ![back accessibilityPerformPress], "with nothing chosen there is nothing to undo");
}

// A shortcut is chosen by pressing it.
static void chords(void) {
    NSWindow *window = vlad_sheet_unseen(SHEET, 3, 0);
    NSView *open = named(window, @"Abrir y cerrar"), *dictate = named(window, @"Dictar");
    expect([open.accessibilityValue isEqualToString:@"⌃⌥V"] && [dictate.accessibilityValue isEqualToString:@"Ninguno"], "a shortcut says which one it is, or none");
    last_heard();
    press_key(open, 49);
    expect([heard() isEqualToString:@"35:1"] && !heard().length, "pressed, it waits, and the others let go of the keyboard");
    [open keyDown:key(1, NSEventModifierFlagControl | NSEventModifierFlagOption, @"s")];
    // 1 | 3 << 16, and what the key writes, which a made up event may not say.
    NSString *told = heard();
    expect([told hasPrefix:@"30:"] && (([told substringFromIndex:3].longLongValue & 0xFFFFFF) == (1 | 3 << 16))
        && [heard() isEqualToString:@"35:0"], "what is pressed is told, and it stops waiting");
    press_key(open, 49);
    press_key(open, 53);
    expect([heard() isEqualToString:@"35:1"] && [heard() isEqualToString:@"35:0"] && !heard().length, "Escape leaves it as it was, and the window open");
    press_key(open, 49);
    press_key(open, 51);
    expect([heard() isEqualToString:@"35:1"] && [heard() isEqualToString:@"30:65535"] && [heard() isEqualToString:@"35:0"], "Delete takes it off");
    press_key(open, 49);
    [open accessibilityPerformPress];
    expect([last_heard() isEqualToString:@"35:0"], "pressing it again gives up");
    press_key(open, 49);
    press_key(dictate, 49);
    expect([heard() isEqualToString:@"35:1"] && [heard() isEqualToString:@"35:0"] && [heard() isEqualToString:@"35:1"] && !heard().length, "only one waits at a time");
    [window makeFirstResponder:open];
    expect([last_heard() isEqualToString:@"35:0"], "going elsewhere gives up too");
}

static void closing(void) {
    NSWindow *window = vlad_sheet_unseen(SHEET, 2, 0);
    last_heard();
    expect([named(window, @"Quitar Llavero de la oficina central de Santiago") accessibilityPerformPress]
        && [heard() isEqualToString:@"100:0"], "an ignored app can be taken off");
    press_key(named(window, @"Sí, borrar imágenes antiguas"), 49);
    expect([heard() isEqualToString:@"4:0"], "space presses a button");
    press_key(named(window, @"Sí, borrar imágenes antiguas"), 53);
    expect([heard() isEqualToString:@"0:0"], "Escape closes the window");
    expect([window performKeyEquivalent:key(13, NSEventModifierFlagCommand, @"w")] && [heard() isEqualToString:@"0:0"], "and Command W");
    expect([window performKeyEquivalent:key(43, NSEventModifierFlagCommand, @",")] && !heard().length, "Command comma opens no other");
    expect([named(window, @"Cerrar ajustes") accessibilityPerformPress] && [heard() isEqualToString:@"0:0"], "and its button");
    expect([window performKeyEquivalent:key(21, NSEventModifierFlagCommand, @"4")] && named(window, @"Atajos")
        && [named(window, @"Atajos").accessibilityValue boolValue], "Command and a number go to a section");
    expect(window.canBecomeKeyWindow && !window.visible, "it takes the keyboard, and was never shown");
}

// Nothing is cut off, and nothing sits on top of something else.
static void layout(void) {
    BOOL whole = YES, apart = YES, inside = YES;
    for (NSInteger page = 0; page < 8; page++) {
        NSInteger tab = page % 4;
        vlad_tongue(page < 4);
        NSWindow *window = vlad_sheet_unseen(page < 4 ? SHEET : SHEET_EN, tab, 0);
        NSMutableArray<NSView *> *things = [NSMutableArray array];
        for (NSView *view in all_of(window)) {
            if (![view isKindOfClass:NSTextField.class] && ![NSStringFromClass(view.superview.class) isEqualToString:@"VladFlipped"]) continue;
            if ([NSStringFromClass(view.class) isEqualToString:@"VladCard"]) continue;
            [things addObject:view];
        }
        for (NSView *view in things) {
            NSView *page = view.superview;
            if (NSMinX(view.frame) < 0 || NSMaxX(view.frame) > page.bounds.size.width) inside = NO;
            if ([view isKindOfClass:NSTextField.class]) {
                NSTextField *label = (NSTextField *)view;
                NSSize fits = [label.cell cellSizeForBounds:NSMakeRect(0, 0, label.frame.size.width, 1000)];
                if (ceil(fits.height) > label.frame.size.height + 0.5) whole = NO;
            }
            for (NSView *other in things) {
                if (other == view || other.superview != page) continue;
                // The air around a switch or a slider, for its glass to grow into, holds no words.
                NSRect mine = NSInsetRect(view.frame, 6, 6), theirs = NSInsetRect(other.frame, 6, 6);
                if (NSIntersectsRect(mine, theirs)) {
                    apart = NO;
                    printf("     overlap in section %ld: %s on %s\n", (long)tab, NSStringFromRect(view.frame).UTF8String,
                        NSStringFromRect(other.frame).UTF8String);
                }
            }
        }
    }
    vlad_tongue(1);
    expect(whole, "no words are cut off, in either language");
    expect(inside, "nothing sticks out of the window");
    expect(apart, "nothing sits on top of something else");
}

// What the window says by itself follows the language, also while it is open.
static void tongues(void) {
    vlad_tongue(0);
    NSWindow *window = vlad_sheet_unseen(SHEET_EN, 0, 0);
    expect(named(window, @"Close Settings") && named(window, @"Sections") && [window.title isEqualToString:@"Vlad Settings"],
        "in English it names itself in English");
    last_heard();
    NSView *language = named(window, @"Language"), *spanish = named(window, @"Español");
    expect([language.accessibilityRole isEqualToString:NSAccessibilityRadioGroupRole] && named(window, @"English")
        && [spanish accessibilityPerformPress] && [heard() isEqualToString:@"5:1"], "a language is chosen like any option");
    vlad_tongue(1);
    [window.contentView show:SHEET];
    expect(named(window, @"Cerrar ajustes") && named(window, @"Secciones") && [window.title isEqualToString:@"Ajustes de Vlad"]
        && named(window, @"Idioma"), "and it turns to Spanish while open");
    last_heard();
}

// What Blood sends with nothing chosen (see "skin_of") gives the very numbers
// the layers were painted with before there was anything to choose.
static void original(void) {
    const float came[5] = {VLAD_RED, 1, 0, 0.42f, 1};
    vlad_skin(came, 5);
    VladSkin a = vlad_skin_now();
    expect(a.red == 0.85 && a.green == 0.05 && a.blue == 0.13 && a.tint == 1 && a.frost == 0 && a.dim == 0.42 && a.pace == 1,
        "with nothing chosen the layers are painted as they always were");
}

// The card to drag to a list of permissions.
static void allowing(void) {
    for (int spanish = 0; spanish < 2; spanish++) {
        vlad_tongue(spanish);
        NSWindow *card = vlad_allow_new(vlad_say(@"So it can take screenshots.", @"Así podrá capturar la pantalla."));
        BOOL fits = YES;
        for (NSView *v in card.contentView.subviews) {
            if (![v isKindOfClass:NSTextField.class]) continue;
            NSSize needs = [((NSTextField *)v).cell cellSizeForBounds:NSMakeRect(0, 0, v.frame.size.width, 1000)];
            fits = fits && needs.height <= v.frame.size.height;
        }
        expect(fits, spanish ? "the card of a permission fits in Spanish" : "the card of a permission fits in English");
        expect(vlad_is_allow(card) && !card.canBecomeKeyWindow && named(card, vlad_say(@"Close", @"Cerrar"))
            && vlad_panel() != card, "it is not the island, takes no focus and can be closed");
    }
    NSRect screen = NSMakeRect(0, 70, 1470, 850);
    BOOL clear = YES, inside = YES;
    for (CGFloat x = 0; x <= 600; x += 50) {
        for (CGFloat y = 70; y <= 300; y += 10) {
            NSRect window = NSMakeRect(x, y, 865, 620), list = NSMakeRect(x + 270, y, 595, 620), card = vlad_allow_place(window, screen);
            clear = clear && !NSIntersectsRect(card, list);
            inside = inside && NSContainsRect(screen, card) && card.size.height == 146;
        }
    }
    expect(clear && inside, "it goes beside the list, on the screen and never over it");
}

// The tour, walked from end to end without ever showing it.
static void touring(void) {
    NSSize sizes[] = {{1470, 956}, {1280, 720}, {2560, 1440}, {1024, 640}};
    for (int i = 0; i < 8; i++) {
        vlad_tongue(i % 2);
        NSSize size = sizes[i / 2];
        NSWindow *w = vlad_tour_unseen(size, i / 2 ? NSZeroSize : NSMakeSize(185, 32), 0.25, i == 3);
        if (!w) {
            printf("skip the tour: nothing here to paint it with\n");
            return;
        }
        vlad_tour_pass(w, 5);
        BOOL walks = vlad_tour_step(w) == 0 && named(w, i % 2 ? @"Empezar" : @"Start") && named(w, i % 2 ? @"Saltar" : @"Skip") && named(w, i % 2 ? @"Silenciar" : @"Mute"), fits = YES, tries = YES;
        for (int step = 1; step < 10; step++) {
            vlad_tour_do(w, 1);
            // Long enough for what was there before to be gone.
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
            vlad_tour_pass(w, 1);
            walks = walks && vlad_tour_step(w) == step;
            CGFloat last = -1;
            NSArray *all = [w.contentView.subviews sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) { return NSMinY(a.frame) < NSMinY(b.frame) ? -1 : 1; }];
            for (NSView *v in all) {
                // What was there before may still be fading, unseen.
                if (v.alphaValue < 0.01 || NSMinY(v.frame) < size.height * 0.6) continue;
                fits = fits && NSContainsRect(w.contentView.bounds, v.frame);
                // One under the other in the middle, without touching.
                if (fabs(NSMidX(v.frame) - size.width / 2) > 3) continue;
                fits = fits && NSMinY(v.frame) >= last;
                last = NSMaxY(v.frame);
            }
            if (step < 9) vlad_tour_do(w, 0);
            tries = tries && vlad_tour_tried(w) == (step < 9);
            vlad_tour_pass(w, 0.6);
        }
        expect(walks, "the tour goes through its steps, in each language");
        expect(fits, "its words and buttons fit, one under the other");
        expect(tries, "each step can be tried");
        vlad_tour_do(w, 2);
        vlad_tour_pass(w, 1.2);
    }
    // What is new: only its steps, which show by themselves, and then it is over.
    for (int i = 0; i < 3; i++) {
        vlad_tongue(i % 2);
        NSWindow *w = vlad_news_unseen(i ? NSMakeSize(1024, 640) : NSMakeSize(1470, 956), NSMakeSize(185, 32), 0.25, i == 2);
        vlad_tour_pass(w, 5);
        BOOL goes = vlad_tour_step(w) == 0 && named(w, i % 2 ? @"Ver" : @"Show Me"), fits = YES, shows = YES;
        NSInteger steps[] = {3, 10, 7};
        for (int n = 0; n < 3; n++) {
            vlad_tour_do(w, 1);
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
            vlad_tour_pass(w, 2.2);
            goes = goes && vlad_tour_step(w) == steps[n];
            shows = shows && vlad_tour_tried(w) == (n < 2);
            for (NSView *v in w.contentView.subviews) if (v.alphaValue > 0.01 && NSMinY(v.frame) > NSHeight(w.contentView.bounds) * 0.6) fits = fits && NSContainsRect(w.contentView.bounds, v.frame);
        }
        goes = goes && named(w, i % 2 ? @"Listo" : @"Done");
        expect(goes, "what is new goes through its steps and ends, in each language");
        expect(shows, "each shows by itself, but what is done with the hand");
        expect(fits, "and its words fit");
        vlad_tour_do(w, 1);
        vlad_tour_pass(w, 1.2);
    }
    vlad_tongue(1);
    BOOL sounds = YES;
    double lasts;
    for (NSString *name in vlad_sound_names()) sounds = sounds && vlad_sound_reads(name, @"sounds", &lasts) && (lasts > 60) == [name isEqualToString:@"music"];
    expect(sounds, "it has all its sounds, and they can be played");
    // Macs from the fastest to a slow one, on screens from 60 to 144 Hz.
    BOOL quick = YES, fits = YES, calm = YES;
    int changes;
    for (int hz = 60; hz <= 144; hz += 12) {
        for (double ms = 0.5; ms < 24; ms *= 1.3) {
            double share = vlad_tour_ease(ms / 1000, 1.0 / hz, 6000, &changes);
            if (ms * hz < 500) quick = quick && !changes && fabs(share - ms * hz / 1000) < 1e-6;
            fits = fits && share < 0.9;
            calm = calm && changes <= 6;
        }
    }
    expect(quick, "a fast Mac paints the water at its best, and stays there");
    expect(fits, "a slower one paints it so that it always has time to spare");
    expect(calm, "and seldom changes its way of painting it");
}

// The hand on the tour: at a point counted from the top, as it is painted.
static void hand(NSWindow *w, NSEventType what, NSPoint p) {
    NSEvent *e = [NSEvent mouseEventWithType:what location:NSMakePoint(p.x, NSHeight(w.contentView.bounds) - p.y) modifierFlags:0 timestamp:0
        windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    if (what == NSEventTypeLeftMouseDown) [w.contentView mouseDown:e];
    else if (what == NSEventTypeLeftMouseDragged) [w.contentView mouseDragged:e];
    else [w.contentView mouseUp:e];
    vlad_tour_pass(w, 0.1);
}

static NSEvent *typed(NSWindow *w, unsigned short code, NSString *key, NSEventModifierFlags held) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held timestamp:0 windowNumber:w.windowNumber context:nil
        characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:code];
}

// The steps that are tried with the hand, or with a shortcut of their own.
static void trying(void) {
    NSWindow *w = vlad_tour_unseen(NSMakeSize(1470, 956), NSMakeSize(185, 32), 0.25, NO);
    if (!w) return;
    vlad_tour_pass(w, 5);
    while (vlad_tour_step(w) < 5) vlad_tour_do(w, 1);
    [w.contentView performKeyEquivalent:typed(w, 8, @"c", NSEventModifierFlagCommand)];
    BOOL other = vlad_tour_tried(w);
    [w.contentView performKeyEquivalent:typed(w, 14, @"e", NSEventModifierFlagCommand)];
    expect(!other && vlad_tour_tried(w), "an image is edited with its shortcut, and with no other");
    vlad_tour_do(w, 1);
    [w.contentView keyDown:typed(w, 1, @"s", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    other = vlad_tour_tried(w);
    [w.contentView keyDown:typed(w, 3, @"f", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    expect(!other && vlad_tour_tried(w), "and reading the screen, with its own");
    vlad_tour_do(w, 1);
    vlad_tour_pass(w, 1.5);
    NSPoint file = NSMakePoint(735, 330);
    hand(w, NSEventTypeLeftMouseDown, NSMakePoint(300, 330));
    hand(w, NSEventTypeLeftMouseDragged, NSMakePoint(735, 40));
    hand(w, NSEventTypeLeftMouseUp, NSMakePoint(735, 40));
    expect(!vlad_tour_tried(w), "a hand with no file in it converts nothing");
    hand(w, NSEventTypeLeftMouseDown, file);
    hand(w, NSEventTypeLeftMouseDragged, NSMakePoint(500, 420));
    BOOL goes = named(w, @"Convertir Atardecer.png") && fabs(NSMidX(named(w, @"Convertir Atardecer.png").frame) - 500) < 2;
    hand(w, NSEventTypeLeftMouseUp, NSMakePoint(500, 420));
    vlad_tour_pass(w, 1.5);
    expect(goes && !vlad_tour_tried(w) && fabs(NSMidX(named(w, @"Convertir Atardecer.png").frame) - 735) < 8, "the file goes with the hand, and back to its place if it is let go halfway");
    hand(w, NSEventTypeLeftMouseDown, file);
    hand(w, NSEventTypeLeftMouseDragged, NSMakePoint(735, 120));
    BOOL early = vlad_tour_tried(w);
    hand(w, NSEventTypeLeftMouseUp, NSMakePoint(735, 120));
    expect(!early && vlad_tour_tried(w), "over the notch it is converted, once it is let go");
    // Back and here again, to try it another way.
    [w.contentView keyDown:typed(w, 123, @"", 0)];
    [w.contentView keyDown:typed(w, 124, @"", 0)];
    vlad_tour_pass(w, 1.5);
    early = vlad_tour_tried(w);
    hand(w, NSEventTypeLeftMouseDown, file);
    hand(w, NSEventTypeLeftMouseDragged, NSMakePoint(file.x + 2, file.y));
    hand(w, NSEventTypeLeftMouseUp, file);
    expect(!early && vlad_tour_tried(w), "and a click on it does the same");
    vlad_tour_do(w, 2);
    vlad_tour_pass(w, 1.2);
}

static NSWindow *at_step(NSSize size, NSInteger step, BOOL calm) {
    NSWindow *w = vlad_tour_unseen(size, size.width == 1470 ? NSMakeSize(185, 32) : NSZeroSize, 0.25, calm);
    if (!w) return nil;
    vlad_tour_pass(w, 5);
    while (vlad_tour_step(w) < step) vlad_tour_do(w, 1);
    // What was there before goes in its own time.
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
    vlad_tour_pass(w, 0.6);
    return w;
}

static NSArray<NSView *> *of_class(NSWindow *w, NSString *name) {
    return [w.contentView.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSView *v, NSDictionary *more) { return [v isKindOfClass:NSClassFromString(name)]; }]];
}

// All the tools in one stop: seen at once, tried or not.
static void gallery(void) {
    NSSize sizes[] = {{1470, 956}, {1280, 720}, {1024, 640}, {1080, 1920}, {2560, 1440}};
    BOOL seen = YES, fits = YES, apart = YES, drawn = YES, free = YES, goes = YES;
    for (int i = 0; i < 10; i++) {
        vlad_tongue(i % 2);
        NSWindow *w = at_step(sizes[i / 2], 8, NO);
        if (!w) return;
        NSArray<NSView *> *rows = of_class(w, @"VladTourRow");
        // The one of the step before has the same name while it fades.
        NSView *on = [w.contentView valueForKey:@"next"];
        free = free && [on.accessibilityLabel isEqual:i % 2 ? @"Continuar" : @"Continue"] && !vlad_tour_tried(w) && [[on valueForKey:@"kind"] integerValue] == 0;
        seen = seen && rows.count == 35 && vlad_tour_tools() == 35;
        for (NSView *one in rows) {
            id tool = [one valueForKey:@"tool"];
            seen = seen && [[tool valueForKey:@"name"] length] && [[tool valueForKey:@"line"] length] && [one.accessibilityHelp length] && NSContainsRect(w.contentView.bounds, one.frame);
            for (NSView *two in rows) apart = apart && (one == two || !NSIntersectsRect(one.frame, two.frame));
            apart = apart && !NSIntersectsRect(one.frame, on.frame);
            NSMutableArray *symbols = [NSMutableArray arrayWithObject:[tool valueForKey:@"symbol"]];
            for (NSArray *scene in [tool valueForKey:@"scenes"]) for (NSArray *row in scene[1]) if ([row[0] hasPrefix:@"symbol:"]) [symbols addObject:[row[0] substringFromIndex:7]];
            for (NSString *symbol in symbols) if (![NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil]) {
                drawn = NO;
                printf("     no symbol %s\n", symbol.UTF8String);
            }
        }
        for (int n = 0; n < 35; n++) {
            vlad_tour_choose(w, n);
            goes = goes && vlad_tour_chosen(w) == n && vlad_tour_tried(w);
            for (NSView *v in [w.contentView valueForKey:@"told"]) {
                fits = fits && NSContainsRect(w.contentView.bounds, v.frame) && !NSIntersectsRect(v.frame, on.frame);
                for (NSView *one in rows) fits = fits && !NSIntersectsRect(v.frame, one.frame);
            }
        }
        vlad_tour_pass(w, 0.2);
        vlad_tour_do(w, 1);
        goes = goes && vlad_tour_step(w) == 9;
    }
    expect(seen, "the tour shows every tool at once, with its name and what it is for, in each language");
    expect(apart, "each in its place, on small, large and upright screens");
    expect(drawn, "every one has its icon");
    expect(free, "one can go on from the first moment, with none of them tried");
    expect(goes, "choosing one shows it, and one can go on from any");
    expect(fits, "what is said of each fits beside the list");
    vlad_tongue(1);
    NSWindow *w = at_step(NSMakeSize(1470, 956), 8, NO);
    void (^key)(unsigned short) = ^(unsigned short code) { [w.contentView keyDown:typed(w, code, @"", 0)]; };
    key(125);
    BOOL walks = vlad_tour_chosen(w) == 15;
    key(126), key(123);
    walks = walks && vlad_tour_chosen(w) == 2;
    key(124), key(124);
    walks = walks && vlad_tour_chosen(w) == 26 && vlad_tour_step(w) == 8;
    key(124);
    walks = walks && vlad_tour_step(w) == 9;
    key(123), key(123), key(123), key(123);
    expect(walks && vlad_tour_step(w) == 7, "the arrows go through the list, and past it to the next step or the one before");
    vlad_tour_do(w, 1);
    [w.contentView keyDown:typed(w, 1, @"s", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    BOOL shows = vlad_tour_chosen(w) == 5;
    [w.contentView keyDown:typed(w, 49, @" ", NSEventModifierFlagOption)];
    expect(shows && vlad_tour_chosen(w) == 15, "a real shortcut shows its tool");
    // The last column is shorter: from the foot of the one before, to its last one.
    vlad_tour_choose(w, 23);
    key(124);
    BOOL last = vlad_tour_chosen(w) == 34;
    key(125);
    last = last && vlad_tour_chosen(w) == 24;
    key(126);
    expect(last && vlad_tour_chosen(w) == 34, "and there is no hole at the end of the list");
    vlad_tour_do(w, 2);
}

// The shortcuts are those that were chosen, or none.
static void chosen_chords(void) {
    vlad_tongue(1);
    vlad_tour_chord(1, 0xFFFF, (const uint8_t *)"", 0);
    vlad_tour_chord(2, 15 | 9 << 16, (const uint8_t *)"R", 1);
    NSWindow *w = at_step(NSMakeSize(1470, 956), 4, NO);
    if (!w) return;
    [w.contentView keyDown:typed(w, 1, @"s", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    BOOL none = named(w, @"Capturar: Pruébalo") && !vlad_tour_tried(w);
    [named(w, @"Capturar: Pruébalo") accessibilityPerformPress];
    expect(none && vlad_tour_tried(w), "a step whose shortcut was taken off is tried with a click");
    vlad_tour_do(w, 1);
    vlad_tour_do(w, 1);
    BOOL says = named(w, @"Leer la pantalla: Control Comando R") != nil;
    [w.contentView keyDown:typed(w, 3, @"f", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    BOOL old = vlad_tour_tried(w);
    [w.contentView performKeyEquivalent:typed(w, 15, @"r", NSEventModifierFlagControl | NSEventModifierFlagCommand)];
    expect(says && !old && vlad_tour_tried(w), "and one that was changed is shown and answers as it was chosen");
    vlad_tour_do(w, 2);
    vlad_tour_chord(1, 1 | 3 << 16, (const uint8_t *)"S", 1);
    vlad_tour_chord(2, 3 | 3 << 16, (const uint8_t *)"F", 1);
}

// How much the water goes up and down to the right of the drop that speaks, where
// there is nothing written.
static double waves(NSWindow *w) {
    vlad_tour_pass(w, 0.02);
    NSBitmapImageRep *rep = vlad_tour_picture(w);
    NSRect stage = [[w.contentView valueForKey:@"stage"] rectValue];
    double fine = rep.pixelsWide / NSWidth(w.contentView.bounds), x = NSMidX(stage), y = NSMinY(stage) + NSHeight(stage) * 0.4, last = -1, before = 0, all = 0;
    for (double r = 80; r < 230; r += 6) {
        double sum = 0;
        for (int i = -6; i <= 6; i++) {
            const uint8_t *p = rep.bitmapData + (NSInteger)((y + sin(i * 0.06) * r) * fine) * rep.bytesPerRow + (NSInteger)((x + cos(i * 0.06) * r) * fine) * rep.samplesPerPixel;
            sum += p[0];
        }
        sum /= 13;
        // What turns, and not what only gets darker.
        if (last >= 0) {
            all += fabs(sum - last - before);
            before = sum - last;
        }
        last = sum;
    }
    return all;
}

static NSString *said(NSWindow *w) {
    NSString *most = @"";
    for (NSView *v in of_class(w, @"VladTourPane")) if (v.alphaValue > 0) {
        NSString *one = [v valueForKey:@"typed"];
        if (one.length > most.length) most = one;
    }
    return most;
}

// The voice in the water, always made up: no microphone is opened here.
static void speaking(void) {
    vlad_tongue(1);
    NSWindow *w = at_step(NSMakeSize(1470, 956), 8, NO), *calm = at_step(NSMakeSize(1470, 956), 8, YES);
    if (!w || !calm) return;
    vlad_tour_pass(w, 2.4);
    vlad_tour_pass(calm, 1);
    BOOL first = vlad_tour_chosen(w) == 14 && said(w).length > 5 && !vlad_tour_listens(w);
    expect(first, "dictation speaks with a voice that is made up, and listens to nobody");
    expect([said(calm) hasSuffix:@"café"], "with Reduce Motion its words are all there");
    // Their own, with its levels and its words written here.
    [w.contentView keyDown:typed(w, 46, @"m", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    BOOL listens = vlad_tour_listens(w) && named(w, @"Detener") && !said(w).length;
    vlad_tour_pass(w, 3);
    double still = waves(w), soft, loud, none;
    vlad_tour_hear(w, VLAD_DICTATE_LEVEL, 30, nil);
    vlad_tour_pass(w, 2);
    soft = waves(w);
    vlad_tour_hear(w, VLAD_DICTATE_LEVEL, 100, nil);
    vlad_tour_pass(w, 2);
    loud = waves(w);
    vlad_tour_hear(w, VLAD_DICTATE_WORDS, 0, @"uno dos tres");
    BOOL words = [said(w) isEqualToString:@"uno dos tres"];
    none = waves(calm);
    printf("     waves: %.1f still, %.1f soft, %.1f loud, %.1f calm\n", still, soft, loud, none);
    expect(loud > soft && soft > still * 1.5 && loud > still * 3, "the louder the voice, the more the water shakes");
    expect(none * 3 < soft, "and with Reduce Motion it does not");
    vlad_tour_hear(w, VLAD_DICTATE_DONE, 0, @"uno dos tres cuatro");
    vlad_tour_pass(w, 1);
    expect(listens && words && [said(w) isEqualToString:@"uno dos tres cuatro"] && !vlad_tour_listens(w) && named(w, @"Probar con mi voz"), "one's own is only listened to when asked for, and its words stay there");
    void (^again)(void) = ^{
        vlad_tour_choose(w, 14);
        vlad_tour_pass(w, 1);
        [w.contentView keyDown:typed(w, 46, @"m", NSEventModifierFlagControl | NSEventModifierFlagOption)];
    };
    again();
    vlad_tour_hear(w, VLAD_DICTATE_NONE, VLAD_DEED_NO_EAR, nil);
    vlad_tour_pass(w, 1);
    expect(!vlad_tour_listens(w) && [said(w) containsString:@"Ajustes del Sistema"], "without permission it says so, and goes on");
    again();
    BOOL on = vlad_tour_listens(w);
    vlad_tour_choose(w, 2);
    BOOL shut = !vlad_tour_listens(w);
    again();
    on = on && vlad_tour_listens(w);
    vlad_tour_do(w, 1);
    shut = shut && !vlad_tour_listens(w);
    [w.contentView keyDown:typed(w, 123, @"", 0)];
    again();
    on = on && vlad_tour_listens(w);
    vlad_tour_do(w, 2);
    expect(on && shut && !vlad_tour_listens(w), "another tool, another step or leaving always closes the microphone");
    vlad_tour_do(calm, 2);
}

// The everyday sounds, on an engine that renders: nothing is heard.
static void wait_for(double seconds) { [NSThread sleepForTimeInterval:seconds]; }

static void ringing(void) {
    BOOL engine = YES;
    expect(!vlad_chime_held(&engine).count && !engine, "until one is asked for, no file is read and there is no engine");
    vlad_chime_unseen(@"sounds");
    vlad_chime(VLAD_CHIME_OFF);
    expect(!vlad_chime_held(&engine).count && !engine, "turned off, the same");
    const char *names[] = {"copy (drip)", "open", "close", "screenshot (glass)", "file (bead)"};
    BOOL soft = YES, heard_all = YES;
    for (int what = VLAD_CHIME_COPY; what <= VLAD_CHIME_FILE; what++) {
        double peak = 0, rms = 0;
        // Its own engine, so that nothing of the one before is in it.
        vlad_chime(VLAD_CHIME_OFF);
        vlad_chime(what);
        vlad_chime_render(1.0, &peak, &rms);
        printf("     %s: peak %.1f dBFS, rms %.1f dBFS over 1 s\n", names[what - 1], 20 * log10(peak), 20 * log10(rms));
        heard_all = heard_all && peak > 0.01;
        // The sounds of macOS peak between -14 and -8 dBFS.
        soft = soft && peak < 0.3;
    }
    expect(heard_all, "each moment has its sound");
    expect(soft, "all of them well under the tour");
    vlad_chime(VLAD_CHIME_OFF);
    vlad_chime(VLAD_CHIME_COPY);
    NSArray *held = vlad_chime_held(&engine);
    expect([held isEqualToArray:@[@"drip"]] && engine, "only the file it needs is read");
    double once, twice;
    // Past its strike, as it dies away.
    vlad_chime_render(0.3, NULL, NULL);
    vlad_chime(VLAD_CHIME_COPY);
    vlad_chime_render(0.1, &once, NULL);
    wait_for(0.2);
    vlad_chime(VLAD_CHIME_COPY);
    vlad_chime_render(0.1, &twice, NULL);
    // Started again it strikes again; too soon, it goes on dying away.
    expect(twice > once * 2, "a burst gives one sound, and a later copy another");
    wait_for(1.5);
    vlad_chime_held(&engine);
    expect(engine, "the engine stays a moment after the sound");
    wait_for(2.0);
    held = vlad_chime_held(&engine);
    expect(!engine && held.count == 1, "and then it is let go, the file kept");
    vlad_chime(VLAD_CHIME_OFF);
    expect(!vlad_chime_held(&engine).count && !engine, "turned off, nothing is left");
}

// A picture of the screen on its way to the notch, without ever showing it.
static void catching(void) {
    NSSize screen = NSMakeSize(900, 600);
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:200 bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    memset(rep.bitmapData, 255, rep.bytesPerRow * 200);
    // In a notch, as the tab, floating, and as a pill with and without a notch.
    struct { VladRest rest; NSSize notch; int from; } each[] = {
        {VLAD_NOTCH, {185, 32}, 0}, {VLAD_TAB, {184, 25}, 0}, {VLAD_BARE, {184, 25}, 0}, {VLAD_PILL, {185, 32}, 38}, {VLAD_PILL, {0, 0}, 6}};
    for (int i = 0; i < 5; i++) {
        int from = each[i].from;
        id it = vlad_catch_unseen(rep.CGImage, NSMakeRect(500, 350, 300, 200), screen, each[i].notch, each[i].rest);
        if (!it) {
            printf("skip the flight: nothing here to paint it with\n");
            return;
        }
        const uint8_t *(^at)(NSData *, int, int) = ^(NSData *d, int x, int y) { return (const uint8_t *)d.bytes + (y * 900 + x) * 4; };
        NSData *d = vlad_catch_pass(it, 0.05, NO, screen);
        expect(at(d, 650, 450)[3] == 255 && at(d, 450, 120)[3] < 90, "it starts from where it was taken");
        d = vlad_catch_pass(it, 3, NO, screen);
        expect(at(d, 650, 450)[3] == 0 && at(d, 450, 90)[1] > 200, "it hangs from the top of the screen");
        // Around it, the black it is held by, from the edge of the screen or apart.
        expect(at(d, 450, from + 3)[3] == 255 && at(d, 450, from + 3)[1] < 30 && at(d, 100, from + 3)[3] < 20, "held by the black, and by nothing else");
        expect(!from || at(d, 450, from - 4)[3] < 120, "a pill holds it apart from the edge");
        d = vlad_catch_pass(it, 1.6, YES, screen);
        int left = 0;
        for (int y = 40; y < 600; y++) for (int x = 0; x < 900; x++) left += at(d, x, y)[3] > 12;
        expect(left == 0, "and nothing of it is left once it goes in");
    }
    // Calm, and with no turn of the run loop, its window is never put on screen.
    __weak NSView *gone;
    __weak NSWindow *held;
    BOOL unseen = NO;
    @autoreleasepool {
        NSView *it = vlad_catch_unseen(rep.CGImage, NSMakeRect(500, 350, 300, 200), screen, NSMakeSize(185, 32), VLAD_NOTCH);
        [it showOn:NSScreen.mainScreen calm:YES stays:6];
        held = it.window;
        unseen = held && !held.visible;
        NSRect all = held.frame;
        NSPoint top = NSMakePoint(NSMidX(all), NSMaxY(all) - 1);
        BOOL before = vlad_catch_over(top);
        vlad_catch_hang(it);
        expect(!before && vlad_catch_over(top) && vlad_catch_over(NSMakePoint(top.x + 100, top.y)) && !vlad_catch_over(NSMakePoint(top.x + 200, top.y))
            && !vlad_catch_over(NSMakePoint(top.x, NSMinY(all))), "while it hangs the island behind it is out of reach, and only there");
        [it gone];
        expect(!vlad_catch_over(top), "and is back in reach once it goes");
        gone = it;
    }
    expect(unseen && !gone && !held, "once gone, neither it nor its window stays in memory");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        // Still springs: what a press does is there to be looked at at once.
        vlad_sheet_pretend(1, 0);
        // The sheet above is the Spanish one: see "tongues" for English.
        vlad_tongue(1);
        names();
        switches();
        sliders();
        choices();
        chords();
        closing();
        layout();
        tongues();
        original();
        allowing();
        touring();
        trying();
        gallery();
        chosen_chords();
        speaking();
        ringing();
        catching();
        printf("%d failed\n", failures);
    }
    return failures != 0;
}
