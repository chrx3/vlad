// The tools of Vlad as the tour shows them: what each one is called, what it is
// for, and what to paint of it on the glass. tour.m puts them in their place.
// What the launcher answers here is what it answers: see shots.blood.

// What is painted of a tool.
enum { LAUNCH, PAST, WHOLE_ONE, ON_TOP, IN_IMAGE, PILL, AREA, LONG, EDIT, BACKDROP, ANSWER, TONGUE, STICKER, FORMATS, DONE, VOICE, HALVES };
// The shortcuts, in the order of chords.blood, and that of the launcher.
enum { CHORD_OPEN, CHORD_SHOOT, CHORD_READ, CHORD_DICTATE, CHORDS, BY_LAUNCHER = CHORDS, BY_HAND = -1 };

@interface VladTourTool : NSObject
@property NSString *symbol, *name, *line, *more;
@property int demo, chord;
// Keys of its own, inside Vlad; and what is done after those of its shortcut.
@property NSString *keys, *then;
// What is typed, one thing after the other: the words, what is found with them
// and, with no words, what the field says.
@property NSArray<NSArray *> *scenes;
@end
@implementation VladTourTool
@end

static VladTourTool *tour_tool(NSString *symbol, int demo, int chord, NSString *name, NSString *line, NSString *more, NSArray *scenes) {
    VladTourTool *t = [VladTourTool new];
    t.symbol = symbol, t.demo = demo, t.chord = chord, t.name = name, t.line = line, t.more = more, t.scenes = scenes;
    return t;
}
static VladTourTool *tour_keys(VladTourTool *t, NSString *keys) { t.keys = keys; return t; }
static VladTourTool *tour_then(VladTourTool *t, NSString *then) { t.then = then; return t; }

// Three columns of twelve, each of two groups; the last one is a tool shorter.
enum { TOOL_COLUMN = 12, TOOL_COLUMNS = 3, TOOLS = 35, TOOL_DICTATE = 14 };
static const int GROUPS[] = {0, 5, 12, 15, 24, 29};
static NSArray<NSString *> *tour_groups(void) {
    return @[vlad_say(@"Your Copies", @"Tus copias"), vlad_say(@"Screen and Images", @"Pantalla e imágenes"), vlad_say(@"Files and Voice", @"Archivos y voz"),
        vlad_say(@"Launcher", @"Lanzador"), vlad_say(@"Launcher: Your Day", @"Lanzador: tu día"), vlad_say(@"Launcher: Your Mac", @"Lanzador: tu Mac")];
}

static NSArray<VladTourTool *> *tour_tools(void) {
    NSString *command = vlad_say(@"Command", @"Comando"), *calendar = vlad_say(@"Meeting", @"Reunión"), *window = vlad_say(@"Window", @"Ventana");
    NSString *edit = @"com.apple.TextEdit", *notes = @"com.apple.Notes", *notes_name = vlad_say(@"Notes", @"Notas");
    return @[
        // ---- your copies ----
        tour_tool(@"doc.on.clipboard", PAST, CHORD_OPEN, vlad_say(@"Clipboard History", @"Historial de copias"), vlad_say(@"Everything you copy, with no limit", @"Todo lo que copias, sin límite"),
            vlad_say(@"Texts, images, links and files. Type to search them; click one, or press Enter, to copy it again.", @"Textos, imágenes, enlaces y archivos. Escribe para buscar; haz clic en una, o pulsa Enter, y se copia de nuevo."), nil),
        tour_keys(tour_tool(@"eye", WHOLE_ONE, BY_HAND, vlad_say(@"Preview", @"Vista completa"), vlad_say(@"The whole copy, large", @"La copia entera, en grande"),
            vlad_say(@"Choose a card and press the space bar: a long text, code or an image opens over the rest. In the launcher, videos and GIFs play.", @"Elige una tarjeta y pulsa Espacio: un texto largo, código o una imagen se abre sobre las demás. En el lanzador, los videos y GIF se reproducen."), nil), @" "),
        tour_keys(tour_tool(@"pin", ON_TOP, BY_HAND, vlad_say(@"Pin", @"Fijar"), vlad_say(@"What you always use, on top", @"Lo que siempre usas, arriba"),
            vlad_say(@"Pinned cards go before the rest. The pin also shows when the pointer is over a card.", @"Las tarjetas fijadas van antes que las demás. El alfiler también sale al pasar el puntero por una."), nil), @"⌘P"),
        tour_tool(@"text.viewfinder", IN_IMAGE, BY_HAND, vlad_say(@"Text in Images", @"Texto en imágenes"), vlad_say(@"Search it, select it, copy it", @"Búscalo, selecciónalo, cópialo"),
            vlad_say(@"Vlad reads your images on this Mac. Find one by its words, select them in its preview, and open its links and QR codes.", @"Vlad lee tus imágenes en este Mac. Encuentra una por sus palabras, selecciónalas en su vista completa y abre sus enlaces y códigos QR."), nil),
        tour_tool(@"capsule", PILL, BY_HAND, vlad_say(@"Floating Pill", @"Píldora flotante"), vlad_say(@"It hides until you go up to it", @"Se esconde hasta que te acercas"),
            vlad_say(@"Turn it on in Settings › Appearance. Or pull the open panel off the edge, and it floats wherever you leave it.", @"Actívala en Ajustes › Apariencia. O tira del panel abierto para soltarlo del borde, y flota donde lo dejes."), nil),
        // ---- screen and images ----
        tour_tool(@"camera.viewfinder", AREA, CHORD_SHOOT, vlad_say(@"Screenshots", @"Capturas"), vlad_say(@"An area, a window or all of it", @"Un área, una ventana o todo"),
            vlad_say(@"Click the section that lights up, or drag. It hangs from the notch to be dragged anywhere, with buttons for its text and links.", @"Haz clic en la sección que se ilumina, o arrastra. Queda colgando del notch para llevarla donde quieras, con botones para su texto y sus enlaces."), nil),
        tour_then(tour_tool(@"arrow.down.doc", LONG, CHORD_SHOOT, vlad_say(@"Scrolling Screenshot", @"Captura con desplazamiento"), vlad_say(@"Longer than the screen", @"Más larga que la pantalla"),
            vlad_say(@"Hold ⇧ as you click or drag. Then you scroll, up or down, and it all ends up in one picture.", @"Mantén ⇧ al hacer clic o arrastrar. Después te desplazas tú, arriba o abajo, y todo queda en una sola imagen."), nil), vlad_say(@"and ⇧ as you click", @"y ⇧ al hacer clic")),
        tour_keys(tour_tool(@"pencil.and.outline", EDIT, BY_HAND, vlad_say(@"Image Editor", @"Editor de imágenes"), vlad_say(@"Arrows, text, steps and a cover", @"Flechas, texto, pasos y tapar"),
            vlad_say(@"Press ⌘E on any image, or the pencil of a screenshot. What you cover can't be recovered from what you share.", @"Pulsa ⌘E en una imagen, o el lápiz de una captura. Lo que tapas no se puede recuperar de lo que compartes."), nil), @"⌘E"),
        tour_tool(@"wand.and.stars", BACKDROP, BY_HAND, vlad_say(@"Improve an Image", @"Mejorar una imagen"), vlad_say(@"Backdrop, no background, smaller", @"Con fondo, sin fondo, más liviana"),
            vlad_say(@"Right-click an image: put a backdrop behind it, remove its background, resize it or make its file smaller.", @"Clic derecho en una imagen: ponle un fondo, quítale el suyo, cambia su tamaño o haz más liviano el archivo."), nil),
        tour_tool(@"doc.text.viewfinder", ANSWER, CHORD_READ, vlad_say(@"Read the Screen", @"Leer la pantalla"), vlad_say(@"Select, copy and search", @"Selecciona, copia y busca"),
            vlad_say(@"The screen freezes, and any text on it can be selected. It is read on this Mac, and only goes out if you send it to the web.", @"La pantalla se congela y puedes seleccionar cualquier texto. Se lee en este Mac, y solo sale si lo envías a la web."), nil),
        tour_then(tour_tool(@"translate", TONGUE, CHORD_READ, vlad_say(@"Translate the Screen", @"Traducir la pantalla"), vlad_say(@"In its place, on this Mac", @"En su sitio, en este Mac"),
            vlad_say(@"The words change where they are, and T again shows the original. A faster translator can be downloaded in Settings › General.", @"Las palabras cambian en su sitio, y T de nuevo muestra el original. En Ajustes › General puedes descargar una traducción más rápida."), nil), vlad_say(@"and then T", @"y luego T")),
        tour_tool(@"person.and.background.dotted", STICKER, BY_HAND, vlad_say(@"Lift a Subject", @"Recortar un sujeto"), vlad_say(@"Hold on it: it is a sticker", @"Mantenlo presionado: es un sticker"),
            vlad_say(@"Hold on a person, an animal or a thing in a picture: it comes off its background, to be copied, searched for or dragged out.", @"Mantén presionada una persona, un animal o una cosa en una imagen: sale de su fondo para copiarla, buscarla o arrastrarla."), nil),
        // ---- files and voice ----
        tour_tool(@"arrow.triangle.2.circlepath", FORMATS, BY_HAND, vlad_say(@"Convert Files", @"Convertir archivos"), vlad_say(@"Images, documents, audio, video", @"Imágenes, documentos, audio, video"),
            vlad_say(@"Drop one or more on the island and choose a format. The originals stay as they are, and it all happens on this Mac.", @"Suelta uno o varios sobre la isla y elige un formato. Los originales quedan como estaban, y todo pasa en este Mac."), nil),
        tour_tool(@"clock.arrow.circlepath", DONE, BY_HAND, vlad_say(@"Conversions", @"Conversiones"), vlad_say(@"What you converted, at hand", @"Lo que convertiste, a mano"),
            vlad_say(@"In the start panel, the four squares: click one to find its file, or drag it out.", @"En el inicio, los cuatro cuadros: haz clic en una para encontrar su archivo, o arrástrala."), nil),
        tour_tool(@"mic", VOICE, CHORD_DICTATE, vlad_say(@"Dictate", @"Dictar"), vlad_say(@"You speak and Vlad writes it", @"Hablas y Vlad lo escribe"),
            vlad_say(@"Press it, speak and press it again, or hold it while you speak. macOS turns your voice into text on this Mac, where you were typing.", @"Púlsalo, habla y púlsalo otra vez, o mantenlo mientras hablas. macOS convierte tu voz en texto en este Mac, donde estabas escribiendo."), nil),
        // ---- the launcher ----
        tour_tool(@"square.grid.2x2", LAUNCH, BY_LAUNCHER, vlad_say(@"Apps and Files", @"Apps y archivos"), vlad_say(@"And folders and settings", @"Y carpetas y ajustes"),
            vlad_say(@"Two or three letters are enough. It learns which one you choose and looks inside documents. The folder next to the bar has the last files you used.", @"Bastan dos o tres letras. Aprende cuál eliges y busca dentro de los documentos. La carpeta junto a la barra tiene tus últimos archivos."),
            @[@[@"cal", @[@[@"com.apple.calculator", vlad_say(@"Calculator", @"Calculadora"), @"App"], @[@"com.apple.iCal", vlad_say(@"Calendar", @"Calendario"), @"App"],
                @[@"symbol:doc", vlad_say(@"Calendar 2027.pdf", @"Calendario 2027.pdf"), vlad_say(@"Document", @"Documento"), vlad_say(@"Downloads", @"Descargas")]]]]),
        tour_tool(@"plus.forwardslash.minus", LAUNCH, BY_LAUNCHER, vlad_say(@"Sums", @"Cálculos"), vlad_say(@"Percentages, tips and days too", @"También porcentajes, propinas y días"),
            vlad_say(@"Enter copies the answer. It also knows about roots, other bases and the days until a date.", @"Enter copia la respuesta. También sabe de raíces, otras bases y los días que faltan para una fecha."),
            @[@[vlad_say(@"12*1.19", @"12*1,19"), @[@[@"→", @"12 × 1.19", vlad_say(@"Calculation", @"Cálculo"), vlad_say(@"14.28", @"14,28"), vlad_say(@"Result", @"Resultado")]]],
              @[vlad_say(@"20% off 80", @"20% de descuento en 80"), @[@[@"→", vlad_say(@"80 − 20%", @"80 − 20 %"), vlad_say(@"Discount", @"Descuento"), @"64", vlad_say(@"You save 16", @"Ahorras 16")]]]]),
        tour_tool(@"ruler", LAUNCH, BY_LAUNCHER, vlad_say(@"Units and World Time", @"Unidades y hora mundial"), vlad_say(@"Feet, degrees, data, cities", @"Pies, grados, datos, ciudades"),
            vlad_say(@"Write it as you would ask it. Nothing is sent anywhere to answer.", @"Escríbelo como lo preguntarías. No se envía nada a ninguna parte para responder."),
            @[@[vlad_say(@"1.5 GB in MB", @"1,5 GB en MB"), @[@[@"→", vlad_say(@"1.5 GB", @"1,5 GB"), @"Gigabytes", @"1500 MB", @"Megabytes"]]],
              @[vlad_say(@"5pm london in santiago", @"17:00 Londres en Santiago"), @[@[@"→", @"17:00", vlad_say(@"London", @"Londres"), @"14:00", @"Santiago"]]]]),
        tour_tool(@"eyedropper", LAUNCH, BY_LAUNCHER, vlad_say(@"Pick a Color", @"Tomar un color"), @"HEX, RGB, HSL, SwiftUI",
            vlad_say(@"From any point of the screen. Type a color, or right-click its card, to copy it another way.", @"De cualquier punto de la pantalla. Escribe un color, o haz clic derecho en su tarjeta, para copiarlo de otra forma."),
            @[@[vlad_say(@"pick", @"tomar"), @[@[@"symbol:eyedropper", vlad_say(@"Pick a Color", @"Tomar un color"), command]]],
              @[@"#FF5733", @[@[@"#FF5733", @"#FF5733", @"Color"], @[@"#FF5733", @"rgb(255, 87, 51)", @"Color"], @[@"#FF5733", @"hsl(11, 100%, 60%)", @"Color"]]]]),
        tour_tool(@"hand.thumbsup", LAUNCH, BY_LAUNCHER, vlad_say(@"Emoji and Symbols", @"Emoji y símbolos"), vlad_say(@"Type : and a word", @"Escribe : y una palabra"),
            vlad_say(@"Only the colon shows them all by group. Arrows, signs and currencies are there too.", @"Con solo los dos puntos salen todos, por grupos. También hay flechas, signos y monedas."),
            @[@[vlad_say(@":fire", @":fuego"), @[@[@"🔥"], @[@"❤️‍🔥"], @[@"💥"], @[@"🎆"], @[@"🎇"], @[@"🧨"]]]]),
        tour_tool(@"globe", LAUNCH, BY_LAUNCHER, vlad_say(@"Web Shortcuts", @"Atajos web"), vlad_say(@"gh, yt, maps, or your own", @"gh, yt, maps o los tuyos"),
            vlad_say(@"A short word and what to look for. Make one with a word and an address, with {} where the words go.", @"Una palabra corta y lo que buscas. Crea uno con una palabra y una dirección, con {} donde van las palabras."),
            @[@[@"gh vlad", @[@[@"symbol:globe", vlad_say(@"Search “vlad” on GitHub", @"Buscar “vlad” en GitHub"), @"Web", @"github.com"]]]]),
        tour_tool(@"square.stack.3d.up", LAUNCH, BY_LAUNCHER, vlad_say(@"Apple Shortcuts", @"Atajos de Apple"), vlad_say(@"Yours, by their name", @"Los tuyos, por su nombre"),
            vlad_say(@"Those of the Shortcuts app. They run in the background, and the notch tells you how it went.", @"Los de la app Atajos. Se ejecutan en segundo plano y el notch te dice cómo salió."),
            @[@[vlad_say(@"resize", @"reducir"), @[@[@"symbol:square.stack.3d.up", vlad_say(@"Resize Photos", @"Reducir fotos"), vlad_say(@"Apple Shortcut", @"Atajo de Apple"), vlad_say(@"Runs in the background", @"Se ejecuta en segundo plano")]]]]),
        tour_tool(@"star", LAUNCH, BY_LAUNCHER, vlad_say(@"Aliases and Favorites", @"Alias y favoritos"), vlad_say(@"Short names, and yours on top", @"Nombres cortos, y lo tuyo arriba"),
            vlad_say(@"Give anything a short name, and it is always first. ⌘⇧F keeps it in Favorites, on top of the empty launcher.", @"Dale un nombre corto a lo que quieras y siempre sale primero. ⌘⇧F lo deja en Favoritos, arriba del lanzador vacío."),
            @[@[@"m", @[@[@"com.apple.Maps", vlad_say(@"Maps", @"Mapas"), @"App", vlad_say(@"alias: m", @"alias: m")], @[@"com.apple.mail", @"Mail", @"App"], @[@"com.apple.Music", vlad_say(@"Music", @"Música"), @"App"]]]]),
        tour_keys(tour_tool(@"command", LAUNCH, BY_LAUNCHER, vlad_say(@"Actions", @"Acciones"), vlad_say(@"All a row can do, with ⌘K", @"Todo lo que hace una fila, con ⌘K"),
            vlad_say(@"Open, show, copy its path, give it an alias, uninstall it… Type to filter them.", @"Abrir, mostrar, copiar su ruta, darle un alias, desinstalar… Escribe para filtrarlas."),
            @[@[@"", @[@[@"symbol:arrow.up.right.square", vlad_say(@"Open", @"Abrir"), @"⏎"], @[@"symbol:folder", vlad_say(@"Show in Finder", @"Mostrar en el Finder"), @"⌘⏎"], @[@"symbol:text.alignleft", vlad_say(@"Copy Path", @"Copiar ruta"), @"⌥⌘C"]],
                vlad_say(@"Filter actions", @"Filtra las acciones")]]), @"⌘K"),
        // ---- your day ----
        tour_tool(@"timer", LAUNCH, BY_LAUNCHER, vlad_say(@"Timers", @"Temporizadores"), vlad_say(@"The notch counts them down", @"El notch lleva la cuenta"),
            vlad_say(@"With a name if you like. “timer” lists those running.", @"Con nombre, si quieres. «temporizador» muestra los que están en marcha."),
            @[@[@"10 min pasta", @[@[@"symbol:timer", vlad_say(@"Start Timer: 10 min · pasta", @"Iniciar temporizador: 10 min · pasta"), vlad_say(@"Timer", @"Temporizador")]]]]),
        tour_tool(@"bell", LAUNCH, BY_LAUNCHER, vlad_say(@"Reminders", @"Recordatorios"), vlad_say(@"Written as you would say it", @"Escritos como los dirías"),
            vlad_say(@"The row says when before you press Enter. No permission and no other app needed.", @"La fila dice cuándo antes de que pulses Enter. Sin permisos y sin otra app."),
            @[@[vlad_say(@"remind me to call Ana tomorrow at 9", @"recuérdame llamar a Ana mañana a las 9"), @[@[@"symbol:bell", vlad_say(@"Remind me: call Ana", @"Recordarme: llamar a Ana"), vlad_say(@"Reminder", @"Recordatorio"), vlad_say(@"Tomorrow, 09:00", @"Mañana, 09:00")]]]]),
        tour_tool(@"note.text", LAUNCH, BY_LAUNCHER, notes_name, vlad_say(@"Plain text, on this Mac only", @"Texto simple, solo en este Mac"),
            vlad_say(@"“notes” lists them, and what you type next filters them.", @"«notas» las muestra, y lo que escribas después las filtra."),
            @[@[vlad_say(@"note buy bread", @"nota comprar pan"), @[@[@"symbol:note.text", vlad_say(@"Save Note", @"Guardar nota"), vlad_say(@"Note", @"Nota"), vlad_say(@"buy bread", @"comprar pan")]]]]),
        tour_tool(@"text.quote", LAUNCH, BY_LAUNCHER, vlad_say(@"Snippets", @"Fragmentos"), vlad_say(@"Your texts, by a name", @"Tus textos, por un nombre"),
            vlad_say(@"Save one from a copied text, with ⌘K. {date}, {time} and {clipboard} are filled in when you use it.", @"Guarda uno desde un texto copiado, con ⌘K. {date}, {time} y {clipboard} se rellenan al usarlo."),
            @[@[vlad_say(@"greeting", @"saludo"), @[@[@"symbol:text.quote", vlad_say(@"greeting", @"saludo"), vlad_say(@"Snippet", @"Fragmento"), vlad_say(@"Hello: Thanks for writing…", @"Hola: Gracias por escribir…")]]]]),
        tour_tool(@"calendar", LAUNCH, BY_LAUNCHER, vlad_say(@"Meetings", @"Reuniones"), vlad_say(@"The next one, and your schedule", @"La próxima, y tu agenda"),
            vlad_say(@"Choose My Schedule to allow the calendar. Then the next one tops the launcher, and Enter joins its call.", @"Elige Mi agenda para permitir el calendario. Desde ahí la próxima encabeza el lanzador, y Enter entra a la llamada."),
            @[@[@"", @[@[@"symbol:video", vlad_say(@"Design review", @"Revisión de diseño"), calendar, vlad_say(@"10:12 · in 12 min", @"10:12 · en 12 min")], @[@"symbol:calendar", vlad_say(@"Lunch with the team", @"Almuerzo con el equipo"), calendar, @"13:00 – 14:00"],
                @[@"symbol:video", vlad_say(@"Weekly sync", @"Sincronización semanal"), calendar, @"15:30 – 16:00"]], vlad_say(@"Search today and tomorrow", @"Busca en hoy y mañana")]]),
        // ---- your Mac ----
        tour_tool(@"rectangle.lefthalf.filled", HALVES, BY_LAUNCHER, vlad_say(@"Move Windows", @"Mover ventanas"), vlad_say(@"Halves, thirds, the next display", @"Mitades, tercios, otra pantalla"),
            vlad_say(@"From the launcher, or with ⌃⌥ and an arrow if you turn it on in Settings. It asks for Accessibility.", @"Desde el lanzador, o con ⌃⌥ y una flecha si lo activas en Ajustes. Pide permiso de Accesibilidad."),
            @[@[vlad_say(@"left half", @"mitad izquierda"), @[]]]),
        tour_tool(@"macwindow.on.rectangle", LAUNCH, BY_LAUNCHER, vlad_say(@"Windows and Menus", @"Ventanas y menús"), vlad_say(@"Go to any of them by typing", @"Ve a cualquiera escribiendo"),
            vlad_say(@"Switch Windows and Search Menu Items, for the app in front. They ask for Accessibility.", @"Cambiar de ventana y Buscar en los menús de la app de delante. Piden permiso de Accesibilidad."),
            @[@[vlad_say(@"switch", @"cambiar"), @[@[@"symbol:macwindow.on.rectangle", vlad_say(@"Switch Windows", @"Cambiar de ventana"), command]]],
              @[@"", @[@[edit, vlad_say(@"Annual report", @"Informe anual"), window, @"TextEdit"], @[notes, notes_name, window]], vlad_say(@"Search open windows", @"Busca entre las ventanas")],
              @[@"", @[@[edit, @"PDF…", @"⇧⌘E", vlad_say(@"File › Export", @"Archivo › Exportar")], @[edit, vlad_say(@"Save", @"Guardar"), @"⌘S", vlad_say(@"File", @"Archivo")]], vlad_say(@"Search menu items", @"Busca en los menús")]]),
        tour_tool(@"xmark.square", LAUNCH, BY_LAUNCHER, vlad_say(@"Quit Apps", @"Cerrar apps"), vlad_say(@"One, or all at once", @"Una, o todas a la vez"),
            vlad_say(@"They can ask you to save first. If one doesn't answer, ⌘K forces it, asking twice.", @"Pueden pedirte que guardes antes. Si una no responde, ⌘K la fuerza, y pide confirmar."),
            @[@[vlad_say(@"quit", @"cerrar"), @[@[edit, vlad_say(@"Quit TextEdit", @"Cerrar TextEdit"), @"App"], @[notes, vlad_say(@"Quit Notes", @"Cerrar Notas"), @"App"], @[@"symbol:xmark.square", vlad_say(@"Quit All Apps", @"Cerrar todas las apps"), command]]]]),
        tour_tool(@"trash", LAUNCH, BY_LAUNCHER, vlad_say(@"Uninstall", @"Desinstalar"), vlad_say(@"An app and what it left", @"Una app y lo que dejó"),
            vlad_say(@"You see the list first, with sizes, and take out what you want to keep. It goes to the Trash.", @"Antes ves la lista, con tamaños, y quitas lo que quieras conservar. Va a la Papelera."),
            @[@[vlad_say(@"uninstall palette", @"desinstalar paleta"), @[@[@"symbol:paintpalette", vlad_say(@"Uninstall Palette", @"Desinstalar Paleta"), @"App", vlad_say(@"You see the list first", @"Antes verás la lista")]]],
              @[@"", @[@[@"symbol:trash", vlad_say(@"Move to the Trash · 6 items", @"Mover a la Papelera · 6 elementos"), vlad_say(@"378.5 MB", @"378,5 MB")], @[@"symbol:paintpalette", vlad_say(@"Palette.app", @"Paleta.app"), vlad_say(@"318.0 MB", @"318,0 MB")], @[@"symbol:checkmark.circle", @"~/Library/Caches", vlad_say(@"12.4 MB", @"12,4 MB")]], vlad_say(@"Palette", @"Paleta")]]),
        tour_tool(@"cpu", LAUNCH, BY_LAUNCHER, vlad_say(@"Processes and Ports", @"Procesos y puertos"), vlad_say(@"What is busy, and who listens", @"Qué consume, y quién escucha"),
            vlad_say(@"“processes” lists yours, the busiest first. Enter ends one, asking twice.", @"«procesos» muestra los tuyos, primero los que más gastan. Enter termina uno, y pide confirmar."),
            @[@[vlad_say(@"port 3000", @"puerto 3000"), @[@[@"symbol:terminal", @"node", @"PID 4101", vlad_say(@"port 3000 · CPU 12% · 96 MB", @"puerto 3000 · CPU 12 % · 96 MB")]]]]),
        tour_tool(@"switch.2", LAUNCH, BY_LAUNCHER, vlad_say(@"System Commands", @"Comandos del sistema"), vlad_say(@"Volume, dark mode, sleep…", @"Volumen, modo oscuro, reposo…"),
            vlad_say(@"Keep your Mac awake, mute the microphone, eject disks, lock it. Restarting asks twice.", @"Mantén despierto el Mac, silencia el micrófono, expulsa discos, bloquéalo. Reiniciar pide confirmar."),
            @[@[vlad_say(@"awake", @"despierto"), @[@[@"symbol:cup.and.saucer", vlad_say(@"Keep Awake for 1 Hour", @"Mantener despierto 1 hora"), command], @[@"symbol:cup.and.saucer.fill", vlad_say(@"Keep Awake Until Stopped", @"Mantener despierto sin límite"), command]]],
              @[vlad_say(@"dark", @"oscuro"), @[@[@"symbol:circle.lefthalf.filled", vlad_say(@"Switch Light or Dark Mode", @"Cambiar entre modo claro y oscuro"), command]]]]),
    ];
}

// ---- what is painted of them ----

// The rows a scene takes: an answer and the emoji are as tall as two.
static NSUInteger found_rows(NSArray<NSArray *> *rows) {
    BOOL one = [rows.firstObject[0] isEqualToString:@"→"] || rows.firstObject.count == 1;
    return one ? 2 : rows.count;
}

// The launcher with what a scene finds.
static void paint_found(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    paint_field(pane);
    NSArray *first = pane.rows.firstObject;
    NSRect c = NSMakeRect(12 * g, 68 * g, NSWidth(r) - 24 * g, 90 * g);
    if (first.count == 1) {
        for (NSUInteger i = 0; i < pane.rows.count; i++) {
            CGFloat side = MIN(80 * g, (NSWidth(c) - 40 * g) / pane.rows.count);
            NSRect tile = NSMakeRect(NSMinX(c) + i * (side + 8 * g), NSMidY(c) - side / 2, side, side);
            tour_pad(tile, 14 * g, tour_white(i ? 0.1 : 0.24));
            NSDictionary *look = tour_look(side * 0.48, NSFontWeightRegular, NSColor.whiteColor);
            NSSize s = [pane.rows[i][0] sizeWithAttributes:look];
            [pane.rows[i][0] drawAtPoint:NSMakePoint(NSMidX(tile) - s.width / 2, NSMidY(tile) - s.height / 2) withAttributes:look];
        }
    } else if ([first[0] isEqualToString:@"→"]) {
        tour_pad(c, 14 * g, tour_white(0.2));
        for (int i = 0; i < 2; i++) {
            NSDictionary *look = tour_look((i ? 27 : 22) * g, i ? NSFontWeightBold : NSFontWeightMedium, NSColor.whiteColor), *small = tour_look(12 * g, NSFontWeightRegular, tour_white(0.8));
            NSSize s = [first[1 + 2 * i] sizeWithAttributes:look], n = [first[2 + 2 * i] sizeWithAttributes:small];
            CGFloat x = NSMinX(c) + NSWidth(c) * (i ? 0.76 : 0.24);
            [first[1 + 2 * i] drawAtPoint:NSMakePoint(x - s.width / 2, NSMinY(c) + 35 * g - s.height / 2) withAttributes:look];
            [first[2 + 2 * i] drawAtPoint:NSMakePoint(x - n.width / 2, NSMinY(c) + 58 * g) withAttributes:small];
        }
        tour_symbol(@"arrow.right", 13 * g, tour_white(0.9), NSMakePoint(NSMidX(c), NSMidY(c)));
    } else {
        paint_rows(pane, r, pane.rows);
        // A color is its own icon.
        for (NSUInteger i = 0; i < pane.rows.count; i++) {
            NSString *what = pane.rows[i][0];
            unsigned int rgb = 0;
            if (![what hasPrefix:@"#"] || ![[NSScanner scannerWithString:[what substringFromIndex:1]] scanHexInt:&rgb]) continue;
            NSRect dot = NSMakeRect(NSMinX(c) + 13 * g, NSMinY(c) + (9 + 46 * i) * g, 26 * g, 26 * g);
            tour_pad(dot, 8 * g, [NSColor colorWithSRGBRed:(rgb >> 16 & 255) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1]);
        }
    }
}

// The preview of a card, over the rest: it grows from it.
static void paint_whole_one(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    paint_history(pane, r);
    double k = tour_smooth(pane.far);
    if (k <= 0) return;
    NSRect from = NSMakeRect(236 * g, 60 * g, 200 * g, 100 * g), to = NSMakeRect(18 * g, 56 * g, NSWidth(r) - 36 * g, NSHeight(r) - 74 * g);
    NSRect now = NSMakeRect(from.origin.x + (to.origin.x - from.origin.x) * k, from.origin.y + (to.origin.y - from.origin.y) * k,
        from.size.width + (to.size.width - from.size.width) * k, from.size.height + (to.size.height - from.size.height) * k);
    tour_pad(NSInsetRect(now, -3 * g, -3 * g), 17 * g, [tour_ink(1) colorWithAlphaComponent:0.7 * k]);
    paint_view(now, 14 * g);
}

// The last card goes to the first place, with its pin on.
static void paint_on_top(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit, w = (NSWidth(r) - 54 * g) / 3, h = (NSHeight(r) - 87 * g) / 2;
    double k = tour_smooth(pane.far), up = tour_smooth(pane.far - 1);
    paint_copies(pane, r, up);
    if (k <= 0) return;
    NSRect c = NSMakeRect(18 * g + 2 * (w + 9 * g) * (1 - up), 60 * g + (h + 9 * g) * (1 - up), w, h);
    CGContextSaveGState(NSGraphicsContext.currentContext.CGContext);
    CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, k);
    NSPoint m = NSMakePoint(NSMaxX(c) - 18 * g, NSMaxY(c) - 17 * g);
    tour_pad(NSMakeRect(m.x - 11 * g, m.y - 11 * g, 22 * g, 22 * g), 11 * g, NSColor.whiteColor);
    tour_symbol(@"pin.fill", 10.5 * g, vlad_rgb(VLAD_RED, 1), m);
    CGContextRestoreGState(NSGraphicsContext.currentContext.CGContext);
}

// The words of an image, selected on it: they are where "paint_order" puts them.
static void paint_in_image(VladTourPane *pane, NSRect r, NSImage *shot) {
    CGFloat g = pane.unit;
    NSRect p = NSInsetRect(r, 12 * g, 12 * g);
    paint_marks(pane, r, shot, nil);
    double k = NSWidth(p) / SHOT_W;
    NSString *said = vlad_say(@"1234 Los Aromos Ave.", @"Av. Los Aromos 1234");
    CGFloat wide = [said sizeWithAttributes:tour_look(11, NSFontWeightRegular, NSColor.whiteColor)].width;
    NSRect words = NSMakeRect(p.origin.x + 97 * k, p.origin.y + 210 * k, (wide + 2) * k * tour_smooth(pane.age - 0.4), 17 * k);
    tour_pad(words, 3 * k, vlad_rgb(VLAD_RED, 0.34));
    double said_in = tour_smooth((pane.age - 0.9) / 0.2);
    if (said_in <= 0) return;
    NSDictionary *look = tour_look(12 * g, NSFontWeightSemibold, tour_white(said_in));
    NSString *copy = vlad_say(@"Copy", @"Copiar");
    NSSize s = [copy sizeWithAttributes:look];
    NSRect pill = NSMakeRect(NSMaxX(words) + 9 * g, NSMidY(words) - 12 * g, s.width + 24 * g, 24 * g);
    tour_pad(pill, 12 * g, [tour_ink(1) colorWithAlphaComponent:said_in]);
    [copy drawAtPoint:NSMakePoint(NSMidX(pill) - s.width / 2, NSMidY(pill) - s.height / 2) withAttributes:look];
}

static double tour_far(double from, double to, double k) { return from + (to - from) * tour_smooth(k); }
static NSRect tour_between(NSRect a, NSRect b, double k) {
    return NSMakeRect(tour_far(a.origin.x, b.origin.x, k), tour_far(a.origin.y, b.origin.y, k), tour_far(a.size.width, b.size.width, k), tour_far(a.size.height, b.size.height, k));
}

// A small screen, to show what happens on the whole of it.
static NSRect paint_screen(VladTourPane *pane, NSRect r) {
    NSRect p = NSInsetRect(r, 12 * pane.unit, 12 * pane.unit);
    paint_view(p, 12 * pane.unit);
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithRoundedRect:p xRadius:12 * pane.unit yRadius:12 * pane.unit] addClip];
    return p;
}
static void paint_pointer(NSPoint at, CGFloat g) {
    tour_symbol(@"cursorarrow", 21 * g, NSColor.whiteColor, NSMakePoint(at.x + 6 * g, at.y + 9 * g));
    tour_symbol(@"cursorarrow", 17 * g, NSColor.blackColor, NSMakePoint(at.x + 6 * g, at.y + 9 * g));
}

// Up to 1 the area grows, and up to 2 its picture goes to the notch.
static void paint_area(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSRect p = paint_screen(pane, r), all = NSMakeRect(NSMinX(p) + 150 * g, NSMinY(p) + 92 * g, 210 * g, 130 * g), hung = NSMakeRect(NSMidX(p) - 42 * g, NSMinY(p) + 9 * g, 84 * g, 52 * g);
    double k = tour_smooth(pane.far), go = pane.far - 1;
    if (go <= 0) {
        NSRect now = NSMakeRect(all.origin.x, all.origin.y, all.size.width * k, all.size.height * k);
        NSBezierPath *rest = [NSBezierPath bezierPathWithRect:p];
        [rest appendBezierPathWithRect:now];
        rest.windingRule = NSWindingRuleEvenOdd;
        [[NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.34 * MIN(1, pane.far * 6)] setFill];
        [rest fill];
        if (k > 0) {
            tour_pad(now, 0, vlad_rgb(VLAD_RED, 0.3));
            [NSColor.whiteColor setStroke];
            NSBezierPath *edge = [NSBezierPath bezierPathWithRect:now];
            edge.lineWidth = 1.5 * g;
            [edge stroke];
            paint_pointer(NSMakePoint(NSMaxX(now), NSMaxY(now)), g);
        }
    }
    double held = tour_smooth(go * 1.4 - 0.4);
    NSRect notch = NSMakeRect(NSMidX(p) - (44 + 6 * held) * g, NSMinY(p) - 12 * g, (88 + 12 * held) * g, (12 + 15 + 53 * held) * g);
    tour_pad(notch, 9 * g, NSColor.blackColor);
    if (go > 0) {
        NSRect now = tour_between(all, hung, go);
        [NSGraphicsContext saveGraphicsState];
        [[NSBezierPath bezierPathWithRoundedRect:now xRadius:6 * g yRadius:6 * g] addClip];
        // What was in the area, as large as it was.
        double fine = NSWidth(now) / NSWidth(all);
        paint_view(NSMakeRect(NSMinX(now) - (NSMinX(all) - NSMinX(p)) * fine, NSMinY(now) - (NSMinY(all) - NSMinY(p)) * fine, NSWidth(p) * fine, NSHeight(p) * fine), 0);
        [NSGraphicsContext restoreGraphicsState];
    }
    [NSGraphicsContext restoreGraphicsState];
}

// A page longer than its window, as wide as "wide": only its paper, its words as
// bars and its pictures, to be told apart as it goes by.
enum { PAGE_W = 250, PAGE_H = 620, PAGE_SEEN = 226 };
static void paint_page(NSPoint at, CGFloat wide) {
    CGFloat k = wide / PAGE_W;
    NSRect (^in)(CGFloat, CGFloat, CGFloat, CGFloat) = ^(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { return NSMakeRect(at.x + x * k, at.y + y * k, w * k, h * k); };
    tour_pad(in(0, 0, PAGE_W, PAGE_H), 0, [NSColor colorWithSRGBRed:0.985 green:0.965 blue:0.955 alpha:1]);
    [vlad_say(@"Three days of hills", @"Tres días de colinas") drawAtPoint:in(18, 14, 0, 0).origin withAttributes:tour_look(17 * k, NSFontWeightBold, tour_ink(1))];
    void (^rows)(CGFloat, int) = ^(CGFloat y, int n) {
        for (int i = 0; i < n; i++) tour_pad(in(18, y + 14 * i, 214 * (i == n - 1 ? 0.55 : i % 2 ? 0.9 : 1), 6), 3 * k, [tour_ink(1) colorWithAlphaComponent:0.16]);
    };
    rows(46, 3);
    paint_view(in(18, 94, 214, 104), 8 * k);
    rows(214, 4);
    // Two together, so that it is not the same twice.
    paint_view(in(18, 280, 103, 82), 8 * k);
    paint_view(in(129, 280, 103, 82), 8 * k);
    tour_pad(in(129, 280, 103, 82), 8 * k, [NSColor colorWithSRGBRed:0.36 green:0.01 blue:0.05 alpha:0.5]);
    rows(378, 5);
    paint_view(in(18, 460, 214, 134), 8 * k);
    tour_pad(in(18, 460, 214, 134), 8 * k, [NSColor colorWithSRGBRed:0.36 green:0.01 blue:0.05 alpha:0.34]);
}

// Up to 1 it is chosen, and up to 2 it goes by and what there is of it grows beside
// it, as in long.m.
static void paint_long(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit, side = 82 * g;
    NSRect p = paint_screen(pane, r), seen = NSMakeRect(NSMinX(p) + 62 * g, NSMinY(p) + 20 * g, PAGE_W * g, PAGE_SEEN * g);
    double on = tour_smooth(pane.far), gone = tour_smooth(pane.far - 1), past = gone * (PAGE_H - PAGE_SEEN);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(seen);
    paint_page(NSMakePoint(NSMinX(seen), NSMinY(seen) - past * g), PAGE_W * g);
    [NSGraphicsContext restoreGraphicsState];
    if (on > 0) {
        NSBezierPath *rest = [NSBezierPath bezierPathWithRect:p];
        [rest appendBezierPathWithRect:seen];
        rest.windingRule = NSWindingRuleEvenOdd;
        [[NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:0.34 * on] setFill];
        [rest fill];
        [tour_white(on) setStroke];
        NSBezierPath *edge = [NSBezierPath bezierPathWithRect:NSInsetRect(seen, -g, -g)];
        edge.lineWidth = 2 * g;
        [edge stroke];
    }
    CGContextRef c = NSGraphicsContext.currentContext.CGContext;
    double beside = tour_smooth(pane.far * 2 - 1);
    if (beside > 0) {
        CGFloat x = NSMaxX(seen) + 15 * g;
        CGContextSaveGState(c);
        CGContextSetAlpha(c, beside);
        CGContextBeginTransparencyLayer(c, NULL);
        NSRect done = NSMakeRect(x, NSMinY(seen), side, 26 * g);
        tour_pad(done, 13 * g, vlad_rgb(VLAD_RED, 1));
        NSDictionary *look = tour_look(12 * g, NSFontWeightSemibold, NSColor.whiteColor);
        NSString *said = vlad_say(@"Done", @"Listo");
        NSSize s = [said sizeWithAttributes:look];
        [said drawAtPoint:NSMakePoint(NSMidX(done) - s.width / 2, NSMidY(done) - s.height / 2) withAttributes:look];
        // All of it fits under the button.
        CGFloat small = 78 * g, k = small / PAGE_W;
        NSRect strip = NSMakeRect(x + (side - small) / 2, NSMaxY(done) + 7 * g, small, (PAGE_SEEN + past) * k);
        [NSGraphicsContext saveGraphicsState];
        [[NSBezierPath bezierPathWithRoundedRect:strip xRadius:6 * g yRadius:6 * g] addClip];
        paint_page(strip.origin, small);
        [NSGraphicsContext restoreGraphicsState];
        [tour_white(0.75) setStroke];
        NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:strip xRadius:6 * g yRadius:6 * g];
        edge.lineWidth = 1.2 * g;
        [edge stroke];
        CGContextEndTransparencyLayer(c);
        CGContextRestoreGState(c);
    }
    paint_pointer(NSMakePoint(NSMidX(seen) + 44 * g, NSMidY(seen) + 30 * g), g);
    [NSGraphicsContext restoreGraphicsState];
}

// Each piece waits under a light and is then in the other language, where it was:
// "far" says how many are. As in circle.m, into the language of the interface.
enum { PHRASES = 4 };
static void paint_tongue(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSRect p = paint_screen(pane, r), page = NSMakeRect(NSMinX(p) + 58 * g, NSMinY(p) + 20 * g, NSWidth(p) - 116 * g, 198 * g);
    tour_pad(page, 12 * g, [NSColor colorWithSRGBRed:0.985 green:0.965 blue:0.955 alpha:1]);
    NSArray<NSArray<NSString *> *> *all = @[@[@"The night market", @"El mercado nocturno"], @[@"Every Friday until midnight,\nby the old harbor", @"Cada viernes hasta medianoche,\njunto al puerto antiguo"],
        @[@"Bring a bag and some change", @"Trae una bolsa y algo de cambio"], @[@"Plan your visit", @"Planifica tu visita"]];
    static const CGFloat top[] = {18, 56, 104, 144}, size[] = {23, 14, 14, 13};
    for (int i = 0; i < PHRASES; i++) {
        double k = MIN(1, MAX(0, pane.far - i)), now = tour_smooth(k * 2 - 1), light = MIN(1, k * 4) * (1 - now);
        BOOL button = i == PHRASES - 1;
        NSColor *ink = button ? NSColor.whiteColor : tour_ink(1);
        NSRect was = NSZeroRect;
        // The button is as wide as the longer one: neither goes over its edge.
        CGFloat wide = 0;
        for (NSString *one in all[i]) wide = MAX(wide, [one sizeWithAttributes:tour_look(size[i] * g, NSFontWeightSemibold, ink)].width);
        if (button) tour_pad(NSMakeRect(NSMinX(page) + 22 * g, NSMinY(page) + (top[i] - 8) * g, wide + 28 * g, 34 * g), 10 * g, vlad_rgb(VLAD_RED, 1));
        for (int other = 0; other < 2; other++) {
            double seen = other ? now : 1 - now;
            NSString *said = all[i][vlad_in_spanish() ? other : 1 - other];
            NSDictionary *look = tour_look(size[i] * g, !i ? NSFontWeightBold : button ? NSFontWeightSemibold : NSFontWeightRegular, [ink colorWithAlphaComponent:seen]);
            NSPoint at = NSMakePoint(NSMinX(page) + (button ? 36 : 22) * g, NSMinY(page) + top[i] * g);
            if (!other) was = (NSRect){at, [said sizeWithAttributes:look]};
            if (seen > 0) [said drawAtPoint:at withAttributes:look];
        }
        if (light > 0) tour_pad(NSInsetRect(was, -4 * g, -2 * g), 5 * g, button ? tour_white(0.4 * light) : vlad_rgb(VLAD_RED, 0.3 * light));
    }
    double told = tour_smooth(pane.far - PHRASES + 0.6);
    if (told > 0) {
        NSString *said = vlad_say(@"Translated from Spanish on this Mac  ·  T: the original", @"Traducido del inglés en este Mac  ·  T: el original");
        NSDictionary *look = tour_look(11.5 * g, NSFontWeightMedium, tour_white(told));
        NSSize s = [said sizeWithAttributes:look];
        NSRect chip = NSMakeRect(NSMidX(p) - s.width / 2 - 14 * g, NSMaxY(p) - 38 * g, s.width + 28 * g, 27 * g);
        tour_pad(chip, 13.5 * g, [NSColor colorWithSRGBRed:0.07 green:0.01 blue:0.02 alpha:0.9 * told]);
        [said drawAtPoint:NSMakePoint(NSMidX(chip) - s.width / 2, NSMidY(chip) - s.height / 2) withAttributes:look];
    }
    [NSGraphicsContext restoreGraphicsState];
}

// Up to 1 the pointer goes up, up to 2 the pill comes out, and then both leave.
static void paint_pill(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSRect p = paint_screen(pane, r);
    double up = tour_smooth(pane.far) - tour_smooth(pane.far - 3), out = tour_smooth(pane.far - 0.8) - tour_smooth(pane.far - 3);
    NSRect pill = NSMakeRect(NSMidX(p) - 74 * g, NSMinY(p) + (-34 + 44 * out) * g, 148 * g, 30 * g);
    tour_pad(pill, 15 * g, [NSColor colorWithSRGBRed:0.05 green:0 blue:0.01 alpha:1]);
    tour_symbol(@"text.alignleft", 10.5 * g, NSColor.whiteColor, NSMakePoint(NSMinX(pill) + 18 * g, NSMidY(pill)));
    [vlad_say(@"Good ideas…", @"Las buenas…") drawAtPoint:NSMakePoint(NSMinX(pill) + 31 * g, NSMidY(pill) - 8 * g) withAttributes:tour_look(12 * g, NSFontWeightMedium, NSColor.whiteColor)];
    paint_pointer(NSMakePoint(NSMidX(p) + (96 - 62 * up) * g, NSMinY(p) + (196 - 164 * up) * g), g);
    [NSGraphicsContext restoreGraphicsState];
}

// A window goes from one place to the next: "far" says how many it has been in.
static void paint_halves(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit;
    NSRect p = paint_screen(pane, r), in = NSInsetRect(p, 6 * g, 6 * g);
    CGFloat w = NSWidth(in), h = NSHeight(in);
    NSRect at[] = {NSMakeRect(NSMinX(in) + w * 0.24, NSMinY(in) + h * 0.2, w * 0.46, h * 0.56), NSMakeRect(NSMinX(in), NSMinY(in), w / 2 - 3 * g, h),
        NSMakeRect(NSMinX(in) + w * 2 / 3 + 3 * g, NSMinY(in), w / 3 - 3 * g, h), in};
    NSArray *names = @[@"", vlad_say(@"Left Half", @"Mitad izquierda"), vlad_say(@"Right Third", @"Tercio derecho"), vlad_say(@"Maximize", @"Maximizar")];
    int from = MIN(2, MAX(0, (int)floor(pane.far)));
    NSRect one = tour_between(at[from], at[from + 1], pane.far - from);
    tour_pad(one, 10 * g, [NSColor colorWithSRGBRed:0.985 green:0.965 blue:0.955 alpha:0.97]);
    for (int i = 0; i < 3; i++) tour_pad(NSMakeRect(NSMinX(one) + (12 + 13 * i) * g, NSMinY(one) + 11 * g, 8 * g, 8 * g), 4 * g, [tour_ink(1) colorWithAlphaComponent:0.22]);
    for (int i = 0; i < 4; i++) tour_pad(NSMakeRect(NSMinX(one) + 16 * g, NSMinY(one) + (38 + 17 * i) * g, (NSWidth(one) - 32 * g) * (i == 3 ? 0.55 : i == 1 ? 0.86 : 1), 7 * g), 3.5 * g, [tour_ink(1) colorWithAlphaComponent:0.13]);
    NSString *said = names[MIN(3, (int)ceil(pane.far))];
    if (said.length) {
        NSDictionary *look = tour_look(13 * g, NSFontWeightSemibold, NSColor.whiteColor);
        NSSize s = [said sizeWithAttributes:look];
        NSRect chip = NSMakeRect(NSMidX(p) - s.width / 2 - 15 * g, NSMaxY(p) - 44 * g, s.width + 30 * g, 30 * g);
        tour_pad(chip, 15 * g, [NSColor colorWithSRGBRed:0.10 green:0.01 blue:0.03 alpha:0.94]);
        [said drawAtPoint:NSMakePoint(NSMidX(chip) - s.width / 2, NSMidY(chip) - s.height / 2) withAttributes:look];
    }
    [NSGraphicsContext restoreGraphicsState];
}

// The image alone, and what comes from behind it.
static void paint_backdrop(VladTourPane *pane, NSRect r, NSImage *shot, NSImage *whole) {
    // As "paint_marks" does it at its end, with nothing drawn on it.
    double far = pane.far;
    NSRect p = NSInsetRect(r, 12 * pane.unit, 12 * pane.unit);
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithRoundedRect:p xRadius:12 * pane.unit yRadius:12 * pane.unit] addClip];
    NSImage *seen = far > 0 && whole ? whole : shot;
    double near = NSWidth(p) / shot.size.width, away = MAX(NSWidth(p) / whole.size.width, NSHeight(p) / whole.size.height), k = seen == whole ? tour_far(near, away, far) : near;
    tour_image(seen, NSMakeRect(NSMidX(p) - seen.size.width * k / 2, NSMidY(p) - seen.size.height * k / 2, seen.size.width * k, seen.size.height * k));
    [NSGraphicsContext restoreGraphicsState];
}

static void paint_chosen(VladTourPane *pane, NSRect r, NSString *words) {
    CGFloat g = pane.unit * 1.2;
    NSSize s = [words sizeWithAttributes:tour_look(13 * g, NSFontWeightRegular, NSColor.whiteColor)];
    tour_pad(NSMakeRect(15 * g, 12 * g, (s.width + 6 * g) * tour_smooth(pane.far), s.height + 4 * g), 5 * g, vlad_rgb(VLAD_RED, 0.62));
    paint_answer(pane, r, words);
}

// What a sticker is of, and the same all white, for its edge.
static NSImage *tour_subject(CGFloat side, BOOL white) {
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:YES drawingHandler:^BOOL(NSRect r) {
        NSDictionary *look = @{NSFontAttributeName: [NSFont systemFontOfSize:side * 0.8]};
        NSSize s = [@"🐈" sizeWithAttributes:look];
        [@"🐈" drawAtPoint:NSMakePoint((side - s.width) / 2, (side - s.height) / 2) withAttributes:look];
        if (white) {
            [NSColor.whiteColor setFill];
            NSRectFillUsingOperation(r, NSCompositingOperationSourceAtop);
        }
        return YES;
    }];
}

// Up to 1 it is held and its edge lights up, and up to 2 it comes off.
static void paint_sticker(VladTourPane *pane, NSRect r, NSImage *subject, NSImage *edge) {
    CGFloat g = pane.unit;
    NSRect p = paint_screen(pane, r);
    double held = tour_smooth(pane.far), off = tour_smooth(pane.far - 1);
    CGFloat side = (150 + 14 * off) * g;
    NSRect at = NSMakeRect(NSMidX(p) - side / 2 + 30 * off * g, NSMinY(p) + (96 - 34 * off) * g, side, side), was = NSMakeRect(NSMidX(p) - 75 * g, NSMinY(p) + 96 * g, 150 * g, 150 * g);
    if (off > 0) {
        tour_pad(p, 0, [NSColor colorWithSRGBRed:0.08 green:0 blue:0.02 alpha:0.42 * off]);
        [edge drawInRect:was fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:0.16 * off respectFlipped:YES hints:nil];
    }
    for (int i = 0; i < 24 && held > 0; i++) {
        CGFloat a = i * M_PI / 12, far = 4.5 * g * held;
        [edge drawInRect:NSOffsetRect(at, cos(a) * far, sin(a) * far) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:held respectFlipped:YES hints:nil];
    }
    tour_image(subject, at);
    paint_pointer(NSMakePoint(NSMidX(at) + 12 * g, NSMidY(at) + 16 * g), g);
    [NSGraphicsContext restoreGraphicsState];
}

static void paint_done(VladTourPane *pane, NSRect r) {
    CGFloat g = pane.unit, side = 16 * g;
    [vlad_say(@"Conversions", @"Conversiones") drawAtPoint:NSMakePoint(side + 4 * g, 13 * g) withAttributes:tour_look(15 * g, NSFontWeightSemibold, NSColor.whiteColor)];
    NSArray *rows = @[@[@"PNG", vlad_say(@"Sunset", @"Atardecer"), vlad_say(@"Today, 10:42", @"Hoy, 10:42"), @"JPG"], @[@"PPTX", vlad_say(@"Quarterly report", @"Informe trimestral"), vlad_say(@"Yesterday, 23:20", @"Ayer, 23:20"), @"PDF"],
        @[@"WAV", vlad_say(@"Interview", @"Entrevista"), vlad_say(@"Yesterday, 18:10", @"Ayer, 18:10"), @"M4A"]];
    void (^chip)(NSString *, NSRect, CGFloat) = ^(NSString *words, NSRect c, CGFloat lit) {
        NSDictionary *look = tour_look(11 * g, NSFontWeightSemibold, NSColor.whiteColor);
        NSSize s = [words sizeWithAttributes:look];
        tour_pad(c, 7 * g, tour_white(lit));
        [words drawAtPoint:NSMakePoint(NSMidX(c) - s.width / 2, NSMidY(c) - s.height / 2) withAttributes:look];
    };
    for (int i = 0; i < 3; i++) {
        double k = tour_smooth((pane.age - 0.08 * i) / 0.32);
        if (k <= 0) continue;
        CGContextSaveGState(NSGraphicsContext.currentContext.CGContext);
        CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, k);
        NSRect c = NSMakeRect(side, (44 + 56 * i + 10 * (1 - k)) * g, NSWidth(r) - 2 * side, 50 * g);
        tour_pad(c, 12 * g, tour_white(0.13));
        chip(rows[i][0], NSMakeRect(NSMinX(c) + 12 * g, NSMidY(c) - 13 * g, 54 * g, 26 * g), 0.14);
        [rows[i][1] drawAtPoint:NSMakePoint(NSMinX(c) + 80 * g, NSMinY(c) + 7 * g) withAttributes:tour_look(14 * g, NSFontWeightMedium, NSColor.whiteColor)];
        [rows[i][2] drawAtPoint:NSMakePoint(NSMinX(c) + 80 * g, NSMinY(c) + 27 * g) withAttributes:tour_look(11.5 * g, NSFontWeightRegular, tour_white(0.76))];
        tour_symbol(@"arrow.right", 11 * g, tour_white(0.8), NSMakePoint(NSMaxX(c) - 84 * g, NSMidY(c)));
        chip(rows[i][3], NSMakeRect(NSMaxX(c) - 66 * g, NSMidY(c) - 13 * g, 54 * g, 26 * g), 0.34);
        CGContextRestoreGState(NSGraphicsContext.currentContext.CGContext);
    }
}

// ---- the voice ----

// The bars of the island: see "dictate_view" in dictate.blood.
static void paint_bars(NSPoint middle, CGFloat wide, CGFloat gap, CGFloat low, CGFloat high, double loud) {
    static const double parts[] = {0.55, 1, 0.75, 0.45};
    for (int i = 0; i < 4; i++) {
        CGFloat h = low + (high - low) * loud * parts[i];
        tour_pad(NSMakeRect(middle.x + (i - 1.5) * (wide + gap) - wide / 2, middle.y - h / 2, wide, h), wide / 2, tour_white(0.95));
    }
}

static NSString *tour_waits(void) { return vlad_say(@"Listening…", @"Escuchando…"); }

// What the notch says while it listens: the bars and the last words, cut at their
// start.
static void paint_hearing(VladTourPane *pane, NSRect r, CGFloat top) {
    CGFloat g = pane.unit, y = top + (NSHeight(r) - top) / 2 - 2 * g;
    paint_bars(NSMakePoint(26 * g, y), 3 * g, 2 * g, 3 * g, 14 * g, pane.far);
    NSMutableParagraphStyle *cut = [NSMutableParagraphStyle new];
    cut.lineBreakMode = NSLineBreakByTruncatingHead;
    NSMutableDictionary *look = tour_look(12.5 * g, NSFontWeightMedium, tour_white(pane.typed.length ? 0.95 : 0.76)).mutableCopy;
    look[NSParagraphStyleAttributeName] = cut;
    NSString *words = pane.typed.length ? pane.typed : tour_waits();
    CGFloat h = [words sizeWithAttributes:look].height;
    [words drawInRect:NSMakeRect(44 * g, y - h / 2, NSWidth(r) - 62 * g, h) withAttributes:look];
}

// All that was said, or the end of it that fits.
static void paint_said(VladTourPane *pane, NSRect r) {
    NSMutableParagraphStyle *centre = [NSMutableParagraphStyle new];
    centre.alignment = NSTextAlignmentCenter;
    NSMutableDictionary *look = tour_look(21 * pane.unit, NSFontWeightMedium, NSColor.whiteColor).mutableCopy;
    look[NSParagraphStyleAttributeName] = centre;
    NSString *words = pane.typed ?: @"";
    for (;;) {
        CGFloat h = NSHeight([words boundingRectWithSize:NSMakeSize(NSWidth(r), 1e5) options:NSStringDrawingUsesLineFragmentOrigin attributes:look]);
        if (h <= NSHeight(r)) break;
        NSRange gap = [words rangeOfString:@" " options:0 range:NSMakeRange(MIN(2, words.length), words.length - MIN(2, words.length))];
        if (!gap.length) break;
        words = [@"… " stringByAppendingString:[words substringFromIndex:NSMaxRange(gap)]];
    }
    [words drawWithRect:r options:NSStringDrawingUsesLineFragmentOrigin attributes:look];
}

static NSString *tour_speech(void) { return vlad_say(@"Tell Ana to bring the photos on Thursday, and buy some coffee", @"Dile a Ana que traiga las fotos el jueves, y compra café"); }

// A voice that was never there: how loud it is so long after it starts, with
// "said" how much of the phrase it has said, whole words. Less than 0 once it is
// over. Each word rises and falls with its syllables, and not all are as loud.
static double tour_voice(NSString *phrase, double t, NSUInteger *said) {
    static const double force[] = {0.95, 0.5, 0.85, 0.45, 0.8, 0.5, 1, 0.55, 0.75, 0.6, 0.9, 0.7};
    double at = 0.35;
    NSUInteger from = 0, n = 0;
    *said = 0;
    for (NSString *word in [phrase componentsSeparatedByString:@" "]) {
        double lasts = 0.13 + 0.052 * word.length, rests = [word hasSuffix:@","] ? 0.42 : 0.06;
        if (t < at) return 0;
        if (t < at + lasts) {
            double k = (t - at) / lasts, beats = MAX(1, round(word.length / 2.8));
            return force[n % 12] * (0.35 + 0.65 * fabs(sin(k * beats * M_PI))) * MIN(1, sin(k * M_PI) * 2.4);
        }
        from += word.length + (from ? 1 : 0);
        *said = from;
        at += lasts + rests;
        n++;
    }
    return t < at + 0.5 ? 0 : -1;
}
