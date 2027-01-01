# Vlad's design rules

Every change to what is seen or how it moves has to follow them. `blood test`
checks the ones marked **[test]**; the rest are checked by looking.

## 1. Glass and content are one piece

- Content is placed from the edges of its body (`spots` in `motion.blood`),
  never at fixed coordinates of the window. **[test]**
- It appears while the body grows and leaves while it shrinks. Nothing stays in
  sight outside its glass, not for a single frame. **[test]**
- While there is no room for something yet, it waits (`Spots.show`). Nothing
  overlaps, and nothing ends up under the notch. **[test]**
- Glass, colour and content move in the same frame: a single `step` per draw,
  inside `Native.hold`.
- The screen marks the time: a step for each of its refreshes while something
  moves and none at rest (`native/beat.m`). A timer drifts against it and every few
  frames one lasts twice as long. **[test]** (`tools/check_beat.m`)
- Nothing slow happens between two steps. Images are read elsewhere, and Blood
  only takes those that are ready (`vlad_thumb_ask`). **[test]**
- Edges fall on whole points. Between pixels they shimmer.
- Glass and colour that have not changed since the last step are not set again
  (`vlad_glass`, `vlad_fall`).

## 2. There are two bodies, and they melt into each other

- The **edge** (top centre, or the notch) and the **drop**. One is born from the
  other and goes back to it; they are never swapped all at once. **[test]**
- Joining: the edge peeks out, the drop loses its colour, a neck of glass shows
  up and the edge takes it in with a small bounce.
- Coming off: the same backwards. The neck holds up to `TEAR` and breaks.
- The button, dragging and the magnet follow that same path.
- Any path can be caught halfway. **[test]**
- The filter bar also comes out of the body and goes back into it.
- The panel opens where the island is: hanging from the edge, one with the
  notch, or around the drop. So do files held over it. **[test]**
- The launcher always opens in the middle of the screen. Docked, it comes out of
  the edge for it and goes back in: it is still a docked island. Called with the
  history open, the edge closes as the drop leaves with it, or the floating panel
  slides there; what they hold changes hands unseen. **[test]**
- The bar of the launcher has three drops of its own at its end, which come off
  it and go back in as the filter bar does (see §14). **[test]**
- The history called from the launcher stays in the middle until it closes.
  **[test]**
- Pulled by a side it stays where it is until it closes; dragged, the drop goes
  with it. **[test]**
- Under the pointer the closed island swells at once. If the pointer stays 0.3 s,
  the docked one comes out more and says the last copy: icon, one line and when.
  Crossing the menu bar is not asking, and it never opens by itself. **[test]**
- The words are over the black of the notch, which goes down behind them; only
  the lower edge keeps its colour. Where there is no notch in the way, they go in
  the middle of it.
- With a timer running (§14) the closed island under a notch grows 52 pt at
  each side, for an hourglass and the figure, and goes back with it. **[test]**

### At rest it is a notch

- Closed, it is black. Colour and glass come only as it swells or opens, and go
  with it. **[test]**
- On a screen without a notch it passes for one: 184 pt wide, as tall as the menu
  bar (24 to 32), round corners and small shoulders. There the black lets go as
  it opens; under a real notch it stays. **[test]**
- The edge goes in and out at the top of the screen, and is never cut by its
  window: the window holds it and the panel in the middle at once. **[test]**

- There is one island. Going up to the middle of the top of another screen
  brings it there, closed; open, it stays. **[test]**

### The pill

- Chosen in Appearance: 140×30, round at both ends, 6 pt under the top of the
  screen or under the notch, and as black as it.
- It hides whole, past the top or behind the notch, and then nothing moves.
  **[test]**
- It comes out when the pointer goes up to the menu bar over it, never from the
  windows below, and hides 0.45 s after it leaves. **[test]**
- A copy makes it peek, and it beats once it is out. It stays while there is
  something to say, a file held over it or the settings open. **[test]**
- Everything else is the same: it swells, says the last copy, the drop is born
  from it and goes back into it. **[test]** Below it is a screen whose top is a
  little lower (`resting_as`), so no movement has a version of its own.

## 3. Legibility over clear glass

| Element | Treatment |
|---|---|
| Chosen filter | A pad: white fill at 26 % over the bar |
| Buttons and search field | A frosted pad: blur and white fill at 20 % |
| Filter bar | The same clear glass as the body. Frosted and darkened (black at 42 %, or what was chosen in Appearance) only in the middle, where the words are; its edges stay clear and bend what is behind |
| History | Frosted and darkened (the same) only behind it; the edges of the glass stay clear |
| Cards | A white veil at 13 %, and 22 % under the pointer |
| Pointer on a button | A white veil at 16 % |

- White icons and text, with no shadow of their own: the contrast comes from
  what is behind.
- macOS draws the icons (`icons_of` and `vlad_icons`), on whole pixels.
  Blood's come out blurry on screens that are not Retina.
- Never glass over glass. Over the glass go fills and blur. The only exception
  is the knob of a control **while it is being touched** (see §6), and the pad of
  the chosen filter is one of them.
- The colour of the body (red as it comes) is also that of what is on in
  Settings. It is not used to mark a selection.

## 4. The history

- As many columns as fit (cards of 180 pt or more, from 2 to 6), always from
  edge to edge; the newest first and grouped by day. Cards do not overlap.
  **[test]**
- Every card is the same height and they line up in rows, read from left to
  right; only a new day starts a row early. What does not fit ends in an
  ellipsis: the preview shows it whole. **[test]**
- Every card ends in the same foot: the icon and the name of the app it came
  from, and the hour on the right. Nothing is written over a picture. An app
  that is not on this Mac shows only its name.
- Another filter, a search, a deletion, a pin or a new copy moves the cards, it
  does not swap them. One that stays in its row or its column slides; one that
  changes both leaves by the side of its row and comes in by that of the new
  one, or fades. Two never cross. **[test]**
- It can be caught halfway, and goes on from what is seen. With Reduce Motion
  nothing slides: it fades. A panel that opens has its cards in place. **[test]**
- Images and icons fade in when they are ready, and so does what the panel holds
  when it changes for something else.
- Cards widen with the glass as it grows; their text does not change lines. At
  the top and bottom they fade out, they are not cut.
- A click copies and says so on the card itself. Nothing moves under the
  pointer: what was copied goes up the next time it opens. **[test]**
- Moving more than 5 pt with the button down takes the card out: it neither
  copies nor detaches the island. **[test]** It always copies, never moves, and
  what comes out has a readable name.
- While dragging, the panel gets out of the way as soon as the pointer leaves
  it, to show what is behind, and closing by time waits. **[test]**
- Right click or Control-click opens the menu of the card. What each kind offers
  is decided by `menu_of`. **[test]** With the menu open the panel does not
  close.
- The buttons of a card show only under the pointer, in a row from the right:
  delete, pin and what its kind is most used for (`tools_of`): edit, view, copy
  the text and save for an image; view and open for a link; view and show in the
  Finder for files; view for a text. All of it is in the menu too, with the same
  name, and all fit on the narrowest card. **[test]** What deletes many things
  asks first. **[test]**
- A deletion can be undone: the "Deleted · Undo" pill lasts 6 s, and nothing
  leaves the disk until it goes, something else is deleted, the panel closes or
  Vlad quits. All of it undoes, and it sits on the strip that fades. **[test]**
- Pinned cards go on top, under "Pinned", with a pin before the hour, and the
  clean-up leaves them alone. The pin is drawn by Blood: native icons do not
  move with the cards. **[test]**
- The keyboard is taken when it opens with ⌃⌥V or on a click on "Search";
  opening it with the pointer does not: the person may be typing in another app.
  On closing it always goes back to the app from before. **[test]**
- A press on anything that is not Vlad closes the panel at once, however it was
  opened. With the settings, a menu or Quick Look open it stays. **[test]**
- What a password manager marks as secret is neither read nor saved.
- Nothing deletes itself and nothing leaves the Mac, but for a search in the web,
  a translation or an address that was asked for (see §14 and §18), and the
  question of whether there is a newer Vlad, with nothing else in it (see §7).
- Nothing is read from an ignored app: neither its text nor its images.
- A card whose files were moved or deleted copies nothing and says so: "Copied"
  is only said when it is true. **[test]**
- If something cannot be saved, the panel says so and Vlad goes on. Half a copy
  is not saved as if it were whole. **[test]**

### With the keyboard

- Typing searches at once, without losing the first letter. Esc undoes one step
  at a time: preview, search, settings, selection, panel. **[test]**
- The chosen one has a thin white frame and a slight veil, which slide from card
  to card on springs; with Reduce Motion, they jump. It only exists while the
  keyboard is in use: moving the pointer does not change it. **[test]**
- The numbers of ⌘1 to ⌘9 show only while ⌘ is held.

### Preview

- The card grows from its place until it fills the area of the mosaic and goes
  back to it, never leaving the glass. **[test]**
- It shows all the content. Of a huge text, the beginning (200 KB or 3,000
  lines), and it says so; copying gives the whole text. **[test]**
- An image is never enlarged beyond one point per pixel.
- The text of an image is chosen as on a page: over it the pointer is that of
  text; dragging takes words in reading order, two clicks a word, three a line
  and ⌘A all of it. ⌘C, Enter and the button copy what is chosen; with nothing
  chosen, the image as always. **[test]**
- What is chosen is dyed with the colour of Appearance over the image, one bar a
  line, with an edge of the same colour: it shows on white and on black. The
  foot says how many words and what copies them.
- A click lets go of it, and so does Esc before it closes the preview. Nothing is
  chosen by a click alone, and choosing neither drags the card nor tears the
  island off. While the button is down the panel does not close by time.
  **[test]**
- Held still on a subject of the image, it lifts (§20).

### What is written in the images

- Every image is read once, after it is saved, and those already there little by
  little: one at a time, the newest first and with the lowest priority. Never
  while something moves or is held, in the first seconds, in Low Power Mode or
  on a Mac that is too hot. An image with no text is not read again. **[test]**
- What was read is looked for as any text is, here and in the launcher, whose
  row says the line where it was found. **[test]** "Copy Text from Image" has it
  at once if it was read; of a long one only the start is kept, and then it is
  read again. **[test]**
- A second Vlad with no window does the reading (`native/read.m`), and goes 20 s
  after the last one. The model takes over 100 MB, and one that could not be
  readied leaves its process unable to read: if that happens, or if an image
  brings it down, another one takes its place. **[test]** (`tools/check_read.m`)
- The system misses text in images of more than some 1,400 pixels a side: they
  are read in pieces that share a border. **[test]** (`tools/check_read.m`)
- Spanish and English are read first, that of the interface before the other,
  and the system notices the rest: other languages in our letters, Russian,
  Chinese, Japanese, Korean and Arabic. **[test]** (`tools/check_read.m`)
- The model is readied after opening Vlad even with nothing to read, or whoever
  first asked for a text would wait for it.
- **A code never opens by itself.** The menu of the image offers "Open Link" only
  for a plain address of the web or of mail, and says where it goes: anyone can
  print a code. If its name is long, what is seen is its end, which says whose it
  is. Anything else (`javascript:`, `file:`, a user before the "@") can only be
  copied. **[test]**

## 5. Text with emoji

- Blood paints emoji as silhouettes. A card that shows one is drawn with
  CoreText into an image (`native/letters.m`), at exact pixels.
- What each line says and where it goes is decided only once (`text_lines`),
  for Blood and for the image: same font, baseline, weight and opacity.
- Colour emoji count; "1", "#", "©", "→" and accents do not. **[test]**

## 6. Settings

### The window

- A single window of glass apart, floating, beside the island and without
  bringing Vlad to the front (`native/sheet.m`). It moves by its header. It
  opens with the gear or ⌘, and closes with ✕, Esc or ⌘W.
- Sections: General, Appearance, History and Shortcuts (⌘1 to ⌘4).
- While it is open the island does not close by itself, to show every change at
  once. **[test]** On closing it, the island gets the keyboard back if it had
  it. **[test]**
- Blood decides what it shows (`sheet_text` in `settings.blood`); the native
  side only draws and reports. A new row is added there. **[test]**
- In groups, each on its veil (white at 11 %): a name and, under it, what it
  does. No text is cut or reaches a control (`tools/check_sheet.m`).
- General has the one switch of the sounds (§17).
- History has that of "Search Text in Images", on as it comes. Off, only the
  image in the preview is read, and none of it is kept; what had been read is
  forgotten, in memory and on disk. **[test]**
- General has a row for the quicker translator of macOS (§19), which says how it
  stands and has its button only while there is something to download. It is looked
  at on opening the settings and once the window of macOS closes. **[test]**
- The version goes at the foot of General, discreet. Above it, "Updates": a
  switch to stop asking and one row that says how it stands, with its button.
  **[test]**

### Switches and sliders: one family

- The knob is a wide capsule (31×20), white and solid at rest.
- Pressed or dragged it grows and turns into glass, showing the track that
  passes under it; let go, it is white again, on a spring. A tap shows it for a
  moment too.
- The glass is **a single one for all** and exists only on the knob being
  touched: at rest there is no glass over glass and nothing that draws.
- A switch that is on: a track filled with the colour of Appearance and the
  knob on the right. Off: a hollow track with a light edge and the knob on the
  left. They differ without colour, by place and fill; with Differentiate
  Without Color they also carry "|" and "○".
- The pad of the chosen filter is of the family (`lens.blood`): touched, dragged
  or on its way to another filter it grows past the bar and turns into a drop of
  glass; there, it is a pad again. Dragged, it chooses on letting go. It bends
  the bar and never the words. **[test]**
- It is tapped, dragged, or used with Space and Return. What is not available is
  dimmed and says why.
- Slider: a click on the track jumps there; with the keyboard, arrows, Home,
  End, Page Up and Page Down.

### Appearance

- Everything is seen live and there is "Restore Defaults". With the defaults,
  Vlad looks exactly as it did without these settings. **[test]**
- The colour is never lighter than what lets white text be read (5 to 1 on the
  plain colour): a very light one is darkened, and it says so. **[test]**
- The shading behind the words goes from 30 % to 80 %; never less, and it always
  comes with its frost. **[test]**
- Frosting is a material over the whole body, not another glass; at zero it is
  not built.
- Another size of text breaks the lines of the cards again, and moves none of
  them; the saved line breaks are not touched. **[test]**
- "Motion" changes the speed and the bounce; Reduce Motion rules over it.
  **[test]**

- The shortcuts that answer in any app are changed in Shortcuts by pressing the
  new one: a click on it, and it waits. Esc leaves it as it was, Delete takes it
  off, and a click elsewhere gives up. Meanwhile none of Vlad's answers, so that
  pressing one is heard and not obeyed. **[test]** (`tools/check_sheet.m`)
- It has to hold two or more of ⌃ ⌥ ⇧ ⌘, and not only ⌥⇧, or be an F key: the rest
  belong to apps or write characters. One that Vlad already has is not taken, and
  one of macOS or another app is; either way its row says so. **[test]**
- What names a shortcut reads the one chosen: the hub, the welcome and the
  settings. Held to talk also follows it. **[test]**

## 7. Notices

- With the panel closed, a saved copy makes the edge peek out halfway and lets
  it go (floating, a pulse of the drop). It lasts under a second, can be turned
  off and does not exist with Reduce Motion. **[test]**
- The welcome of the first time is the tour (§16). Where it cannot be painted,
  the panel greets with three steps and "Got It". **[test]**
- A newer Vlad (`update.blood`, `native/update.m`) is told by the closed notch
  once per version, for 5 s and without opening anything. After that it is only
  a pill of the panel, "Vlad 0.5.0 is out · Update", which goes when the panel
  closes and comes back another day. **[test]**
- It gives way to undoing and to "Couldn't save", and does not show over the
  preview, the converter or the welcome. **[test]**
- What a version brought is offered by the same pill, "What's new in Vlad · See",
  until it is seen: it opens nothing by itself and takes no keyboard from
  anybody. It goes when the panel closes and comes back another day; a newer
  version goes before it, and it never shows over the launcher, which opens as a
  bar. Whoever has just come has no news. Settings → General has it for later.
  **[test]**
- Nothing is brought or installed without a click. Then the pill says how much of
  it is here, with the panel free to use or to close; Vlad closes by itself, asks
  about the images with something to lose, opens again and the notch says which
  one it is now. **[test]** (`tools/check_update.m`)
- What came is only put in place if its sum, its name, its version and its
  signature are the ones announced. If anything fails the one there was stays and
  it says so; where Vlad cannot be changed, the page to download it opens.
  **[test]**
- Asking by itself fails in silence; asked by hand, it always answers. **[test]**

## 8. Size

- The open panel is pulled by its sides, its bottom edge and the two bottom
  corners (8 pt; 20 at the corners). Not by the header: that is where it closes
  and detaches. The filter bar stays out of the zone. **[test]**
- Docked, it grows evenly from the centre. Floating, the opposite side and the
  top edge stay put. **[test]**
- From 460×320 (wider if the notch asks for it) to the lesser of 1240×900 and
  what fits on the screen with the bar. Past a limit it resists like a rubber
  band and comes back; with Reduce Motion, a hard stop. **[test]**
- ⌘+, ⌘- and ⌘0 (with the keyboard taken) and a double click on a corner change
  the size on the same spring. **[test]**
- While pulling, cards only change place and what shows is clipped. The first
  card in view does not move. **[test]**
- It shows with a short arc inside the corner nearest the pointer, and with the
  arrows of the pointer. Nothing else.
- The window grows in steps, or to the most while pulling; never on every frame.

## 9. What is remembered

- In `ajustes`, inside the folder of the history: a `key=value` per line
  (`ancho`, `alto`, `modo`, `gota_x`, `gota_y`, `latido`, `bienvenida`, `novedades_vistas`,
  `sonidos`, `idioma` (`en` or `es`), an `ignorar.<bundle>=<name>` per app and, from
  Appearance, `color`, `intensidad`, `degradado`, `vidrio`, `oscurecido`,
  `letra`, `movimiento` and `isla` (`pildora`); `lanzador`, the shortcut of §14; `marca`,
  `resaltador`, `tapado` and `grosor`, the colours and the thickness of §18; and
  `leer` (`no`), for the text of the images; `novedades` (`no`), not to look for
  updates, and `avisada`, the last version the notch told about). What is not
  understood is kept. It is written when a change ends. **[test]**
- In `costumbres`, beside it, what the launcher learned (see §14). With nothing
  learned there is no file. **[test]**
- In `favoritos`, beside them, the favorites and aliases of the launcher (see
  §14). With none there is no file. **[test]**
- In `atajos`, beside them, the web shortcuts of one's own (see §14): the word
  and the address on each line, 100 at most, written aside and swapped. A broken
  line is left out, and with none there is no file. **[test]**
- In `temporizadores`, beside them, the timers: end, length and name on each
  line, written like `atajos`. A broken line is left out, one ended more than a
  day ago is dropped, and with none there is no file. **[test]**
- In `recordatorios`, beside them and apart so that an older Vlad leaves them
  alone, the reminders: the moment, what the clock was to read and the name, 100
  at most, written like `atajos`. **[test]**
- In `conversiones`, beside them, the last 100 conversions: a line for each with
  when, from, to, how many files, the name and where the results are. Cleared,
  there is no file. **[test]**
- What is as it came is not written. A value that is broken or out of range
  leaves only its own setting as it came. **[test]**
- The line breaks in the log are always those of the original card (172 pt of
  text). Those for other widths are worked out in memory and not saved: so the
  format does not change and old histories read the same.
- What is new in the log goes on lines of its own (`*` pin, `@` app of a copy,
  `#` what was read in an image and `%` what a code of it says), which older
  versions skip. A half line is sealed before another is written. **[test]**
- An image has a `#` line even if there was nothing to read; one without it is
  still to be read. Deleting the image takes both out of the disk. **[test]**
- The names on disk are in Spanish and stay so, whatever the language of the
  interface: `historial.log`, `ajustes` and its keys and values, `costumbres`,
  `favoritos`,
  `conversiones`,
  `atajos`, `conversiones`, `temporizadores`, `recordatorios`, `notas`,
  `images/`, `texts/` and `arrastre/`.

## 10. Accessibility

- Reduce Motion: no bounces or stretching; knobs jump.
- Reduce Transparency: regular glass instead of clear, and more colour. The
  knob grows but stays solid.
- Increase Contrast: the shading behind the words goes to 80 % at least, and the
  tracks in Settings are marked more.
- VoiceOver: every control has a name and a role in the language of the
  interface, switches say their state and notices are announced without moving
  the focus. **[test]**
- The card of an image says how its text begins, and no more; the preview, all
  of it. What is chosen there is announced once the button is up. **[test]**

## 11. Searching the Mac

- It is the same "Search" field. The **Mac** filter shows the whole list, in
  groups (Apps, Settings, Folders, Documents, Images, Other). In **All**, with 2
  letters or more, the copies go first and under them "On Your Mac" with 6
  results and "Show N More Results". The other filters do not search. **[test]**
- Rows, not cards: 44 pt, with no fill until the pointer is on one (white veil
  at 11 %). The chosen one has the same frame as a card. They are in the same
  list as the cards: they scroll and fade with them.
- Each row: the real icon of the file (32 pt, drawn by macOS), the name with
  what was found in bold over a veil, and the folder as the Finder names it,
  with the date. An app's date is not shown.
- ↑ and ↓ go from the cards to the rows and back. ⌘1 to ⌘9 stay with the copies.
  **[test]**
- It opens on release; pulling a row takes the file with it. A pane of System
  Settings only opens: it is not copied, dragged or previewed. **[test]**
- Results arrive in batches and do not move the choice: the chosen row stays
  chosen even if it changes place. A new letter lets it go. **[test]**
- "Searching", "no results", "type 2 letters" and "Spotlight Is Off" each have
  their own text, in the middle of the panel. With copies in view, "Searching"
  and "Spotlight Is Off" go under them. **[test]**
- `mac_rank` decides the order: how the name matches (whole, start, word, part,
  loose letters; ignoring case and accents), and apps, settings, what was used
  lately and the user's folders go up; caches, libraries, dependencies and what
  is hidden go down. **[test]**
- Nothing searched for here is saved or leaves the Mac (the launcher learns: see
  §14), and Vlad does not open files to read them. Of one, the panel beside the
  launcher's list (§14) only asks macOS for its thumbnail or icon, size, date
  and, of an image, pixels; and one that moves, it plays. Quick Look only when
  asked.

## 12. Converting

- The "Convert" view takes the body, in place of the history; it is neither a
  window nor glass over glass. It goes with "Back", Esc, a filter or a search,
  and the work goes on. **[test]**
- With files over it, the island opens and shows "Drop to Convert", and does not
  close while they are there. The empty part of the window lets them through, as
  it does clicks. A photo with no file, as from Photos or a web page, counts as
  one, and what comes out goes to Downloads. A card of Vlad's dropped on the panel does nothing. **[test]**
- A picture of the screen carried back to the docked island is as any file over it:
  the same panel opens, closes if it leaves, and stays once it is dropped. Blood does
  not run meanwhile, so it opens unseen before and `native/stage.m` plays how it did.
  It has to leave the island first. Nothing else black stays over it. **[test]**
- While an image or a file of Vlad's is dragged, or a picture of the screen with the
  island floating, a black plate comes out of the island with "Drop to Convert", and
  takes the colour of Vlad under the pointer. It goes when the button is let go. A
  text, or what has no other format, brings none out. **[test]** (`tools/check_convert.m`)
- The formats are pills of 96×40 in centred rows; all of them fit at 460×320.
  **[test]**
- What loses something says so in the pill itself. What cannot be done is not
  offered. **[test]** (`tools/check_convert.m`)
- A TIFF of several pages becomes, in the formats of one image, one image per
  page in a folder, as a PDF does, and says "Per page". A PDF takes them all in
  one; an icon (ICNS, ICO) only the first, and says so. A damaged page fails the
  whole file. **[test]** (`tools/check_convert.m`)
- Several pictures, or several PDFs, can become one file, and say "All together".
  A workbook of several sheets gives one file per sheet in a folder, and says
  "Per sheet". Only what is a number whichever way it is read goes to Excel as
  one: 007, 1,5 and long numbers stay as written. **[test]**
  (`tools/check_convert.m`)
- What opens another app on the screen says so: "Opens Pages". It is given a
  copy, only that copy is closed, and the app is left as it was found. Offered
  only where LibreOffice, which opens nothing, is not there. **[test]** (the
  offer, in `tools/check_convert.m`; the rest by hand)
- A video that would not get 5 % smaller as a light MP4 says so, and makes
  nothing. **[test]**
- Progress is a single bar with its percentage and "Cancel"; no animations run
  by themselves: at rest nothing is drawn. It moves for as long as the work does, also
  while another program does it (`vlad_film`). **[test]**
  (`tools/check_convert.m`)
- "Done" says where it ended up, with a card that can be dragged and "Show in
  Finder". If it ends with nobody watching, the island peeks out and shows it on
  opening, once. **[test]**
- The original is not touched, nothing is overwritten and no half file is left:
  not with a full disk, nor on cancelling or quitting. **[test]**
  (`tools/check_convert.m`)

### What was converted

- "History", in the converter, lists the last 100: the format it was, the name
  and, after an arrow, the format it became, with when under the name. Files of
  several formats say "Mixed". Only what made something is there, also if nobody
  was watching when it ended. **[test]**
- A click shows the result in the Finder and a pull takes it. What is no longer
  where it was left is dimmed and says so.
- "Clear" asks first, forgets the list and touches no file. **[test]**
- Rows of 46 pt on a card veil, and only those in view are drawn. Where they
  are is looked at once, on opening the list. **[test]**

### The hub

- A click on the island opens the hub, on the edge and on the drop, and so does
  opening Vlad again. ⌃⌥V goes straight to the copies, with the keyboard. What is
  being converted, or ended unseen, goes first. **[test]**
- It has a size of its own (560×376) and no filters: they come out with the
  copies. It is not pulled by its edges. **[test]**
- The latest copies in a large tile, each one copied with a click or pulled out as
  its card is; beside it, the converter, with how far it is, over what it did
  last; under them, screenshot, read the screen and launcher with their shortcuts. The tiles
  never touch each other nor the pill. **[test]**
- They come in one after the other as the island opens.
- A tile that leads to a page grows until it is the body, pushing the others
  away, while the glass goes to its new size; back, it shrinks into its place.
  One spring moves all of it (`State.zoom`) and it can be caught halfway. The words
  of the hub and those of the page are never seen at once. **[test]**
- The cards have their places from the start: the glass widens over them and
  nothing is dealt again. **[test]**
- With Reduce Motion nothing grows or is pushed: it fades. **[test]**
- Esc and "Back" undo one step, down to the hub, and there Esc closes. Opened with
  ⌃⌥V, Esc closes from the copies. The button of the four squares goes to the
  hub, and there it is that of the copies. **[test]**
- "Convert" asks for files with the system's panel; if one is being converted, it
  shows that one. **[test]**

### Improving an image

- "Improve Image", in the menu of an image and of its preview, holds it all:
  Remove Background, Add Backdrop, Resize to 75, 50 and 25 %, and Compress. One
  click each, with no window and nothing to choose. A size says the pixels it
  leaves, and is not offered if it changes nothing. **[test]**
- What comes out is a new copy, on the clipboard and in the history, unless
  something else was copied meanwhile: then it is only in the history. The
  original is not touched. **[test]** (`tools/check_polish.m`)
- The card says what is going on and how it ended ("Removing background…",
  "72% smaller"), and so does the foot of the preview. It goes on if the panel
  closes; then the docked island tells it. **[test]**
- One thing at a time is done to an image, and the others wait. Until the card
  is seen to be still there nothing is written: deleting it or quitting leaves
  nothing behind. **[test]**
- What cannot be done is said, and makes nothing: no subject to keep, or a file
  that would not get 5 % smaller. **[test]**
- All of it keeps the colour profile, the pixels to the point and what is
  see-through, and leaves out where and when it was taken. **[test]**
  (`tools/check_polish.m`)
- A backdrop has the same margin on the four sides, corners and a shadow in
  proportion to the picture, and comes in the colour of Appearance. Not a pixel
  of the picture changes but at its corners. A subject already cut out keeps its
  shape and throws its own shadow. **[test]**
- Compressing takes the smallest file that looks the same: a PNG with at most
  256 colours or, if nothing is see-through and it is smaller, a JPEG. Not a
  HEIC, which most web pages refuse. **[test]**
- What is pasted, dragged and saved is that very file, with the ending that goes
  with it. **[test]** On disk it is still called `images/<id>.png`: what it is, is
  read from its first bytes. So the log does not change, and old histories and
  older versions read the same.

## 13. Two languages

- English as it comes; Spanish from Settings → General → Language. The island,
  the window of the settings, the menus and what VoiceOver says change at once,
  with no restart. **[test]**
- **Every new text carries both**, side by side where it is used:
  `say(tongue, "English", "Español")` in Blood (`tongue.blood`) and
  `vlad_say(@"English", @"Español")` in the native side (`native/tongue.m`);
  `vlad_both` for what is kept and read later, such as why a conversion failed.
  No keys, translation files or libraries.
- `tongue_tests.blood` walks the screens in each language and fails on a word
  of the other. **[test]** A new screen is added to its walk.
- English is short and written as a Mac app writes it, with Apple's
  capitalisation; it is not a word for word translation.
- "English" and "Español" are each named in its own language.
- Dates, numbers, sizes and plurals follow the language ("Yesterday", "3.4 MB",
  "42%"; "Ayer", "3,4 MB", "42 %"). Time is on 24 hours in both. **[test]**
- Both languages fit at 460×320. A width that comes from words depends on the
  language: the filter bar has its own for each, with the same total.
- Names on disk do not change (see §9), and the log is written in English.
- What macOS draws by itself follows the language of the Mac, not Vlad's: the
  permission questions, the buttons of system panels, Quick Look and the names
  of files and folders that Spotlight gives.

## 14. The launcher

- ⌥Space opens the same island as a launcher; again, or Esc, closes it. ⌃⌥V
  opens the history as always, and with the launcher open goes to it without
  closing. **[test]**
- It opens as a bar: only its field, 442×56, and at its end three drops of glass
  of 56 pt, 10 pt apart: emoji, files and the history. Together they are as wide
  as the whole launcher and are where its top will be. What Vlad has to say opens
  it whole. **[test]**
- The end of the bar swells and lets go of a string of glass that parts into the
  three drops, each born from the one before. They get longer the faster they go,
  losing in height what they gain, and tremble as they stop; the bar springs back
  as the first is torn off. What they hold grows with them. While they move,
  glass melts from further away. **[test]**
- A drop has no glass over the body nor colour over the one it comes from: the two
  would add up. **[test]**
- They go in without a wobble, and the launcher takes them one by one as it grows
  over them. With less motion they are there or are not. **[test]**
- Closing is the same backwards: the bar waits where it is, less than a tenth of a
  second, while it takes the string of drops in, and only then goes. Called again
  meanwhile, it opens again. **[test]**
- Past closed, a body is a drop that trembles, thinner and as much taller: the
  bounce of its panel never flattens it. **[test]**
- Under the pointer or the arrows a drop swells 4 pt. **[test]**
- The first letter makes it grow down and to the right, without its field moving,
  and take the drops in; erased, it is a bar again. The arrows bring the whole of
  it with nothing typed. As a bar no row is chosen, so Enter in the field does nothing.
  **[test]**
- As a bar, → and ← go from the field to the drops and back, and Enter opens the
  one they are on, which has the frame of a chosen card. Typing goes back to the
  field. VoiceOver says each. **[test]**
- Each drop answers a click, and ⌘1 to ⌘3 while it is a bar. The one of the files
  lists the last ones used, without apps or what is in a Library, and only looks
  for files; Esc goes back to the bar. **[test]**
- Grown, it is one list of rows, with a large field above (40 pt) and a foot (36 pt).
  No cards, filter bar, buttons or grips. Under a notch, the field goes below
  it. **[test]**
- A row is one line of 34 pt, so that about ten show at its own size: the icon
  at 22 pt, the name, after it and quieter what adds to it, and at the end what
  kind of thing it is; with ⌘ held, its number. **[test]** The name leads: what
  comes after it is cut first, and goes when little room is left. A long path
  keeps the folder it ends in.
- Nothing is said twice: no "Applications" for an app that is there, nor what
  the name or the kind already say. **[test]** VoiceOver says all of it.
  **[test]**
- In a list narrower than 380 pt only the name and the number show. A row that
  asks to be chosen again always says why, under its name if both do not fit.
  **[test]**
- It has a size of its own, 640×520 or what fits; the one chosen for the history
  is left alone. **[test]**
- Between the history and the launcher everything flows and nothing jumps: the
  field goes down first and the buttons leave, and then it widens, never over a
  button nor behind the notch. What the body holds changes while it cannot be
  seen. It can turn back halfway. **[test]**
- Empty and whole: the five last used apps, few enough for what follows to show under them
  without scrolling; **Try…**, and the commands. **[test]**
- **Try…** holds three examples as they would be typed, others each day and as
  unlike as they can be, and the way to all of them. Enter writes one in the field and
  runs nothing: its answer shows. One goes away once it was tried or what it
  shows was used, and the section with the last. None deletes, quits or asks for
  permission by being written. Which ones were used is in `ajustes`; forgetting
  what was learned offers them again. **[test]**
- `?` lists by group what the launcher can do, each with its example, and
  `? word` those about it, in either language. The Welcome Tour is its last row.
  The command Help types it, and the empty field says so. Every example gets its
  answer in both languages. An example has no favorite nor alias and is not
  learned. **[test]**
- Typing: an address, a sum, the best 7, up
  to 4 copies, the rest of the Mac and, always last, **Use “…” with**: Google
  first, then YouTube, Google Maps, Wikipedia and the Dictionary of macOS, which
  needs no network and says so. **[test]**
- A web shortcut is a word, a space and what is looked for: `gh vlad`. Vlad
  brings `g`, `yt`, `gh`, `w`, `maps`, `tr`, `ddg` and `so`; Wikipedia and the
  translator follow the language. With words it is the first row, asked for by
  name, and the row says which site it goes to. The bare word says what it does
  and opens the site, after the apps that answer. **[test]**
- A shortcut of one's own has no form: `word https://site/?q={}` offers to save
  it, and without `{}` it keeps a fixed address. Enter saves, the row says so and
  the launcher stays. One's own takes the place of Vlad's with that word, and
  "Delete Shortcut" in its menu brings Vlad's back. Typing "shortcut" says how.
  **[test]**
- Only `http` and `https`, with `{}` after the name of the site, and what is
  typed always goes escaped: nothing typed changes where it leads. **[test]**
- An address opens as it was typed, with `https://` if it says nothing. Only what
  ends like a site counts: `main.rs` is looked for. **[test]**
- It learns: what was chosen after typing something comes first the next time,
  and a change of mind wins after a few times. Copies, sums, the web and what
  was written to make a shortcut are not learned. Only what was typed (40 letters at most) and a number for the row are
  kept, on this Mac, up to 400; General says how many and forgets them.
  **[test]**
- What is not a file has a white symbol on a veil for an icon.
- The first row is chosen, and follows the results until the arrows are used.
  **[test]** ↑ from the first goes to the last.
- The foot says at the left what is chosen and has at the right only two
  buttons: what Enter does with it (Open, Copy, Run or Search) and "Actions ⌘K".
  Between them goes "Paste in Safari ⌘⏎" where Enter copies, if the app one was
  in is known and it fits; a long name is cut. The rest of what can be done is in
  ⌘K, with its key. Only what is a file can be shown in the Finder or dragged.
  **[test]**
- ⌘⏎ on a row that copies (a sum, a copy, an emoji, a colour, a snippet) pastes: it copies
  as Enter does, closes and presses ⌘V in the app one was in, once that app has
  the keyboard and no modifier is held, within a second. With secure input on,
  another app in front or no Accessibility it presses nothing and says that it
  was copied. The clipboard keeps it. ⌘K lists it and the foot says it where it
  fits, both with the name of that app, read as the launcher opens and never
  while drawing. **[test]** (`tools/check_search.m`)
- What Enter does in the launcher is chosen in General, "Copy" (as it comes) or
  "Paste". With Paste the two trade places on the rows that copy text: Enter, a
  click and ⌘ with a number paste, and ⌘⏎ copies and closes. The foot, ⌘K, the
  menu of a right click and VoiceOver say so: "Paste in Safari" on the button of
  Enter, the name cut or left out if "Copy ⌘⏎" would not fit. Meetings, files,
  apps, commands and the history stay as they are, and Enter still answers a
  note that asks to be deleted. Anything else in the file is Copy. **[test]**
- A snippet is a text with a name, made with no form: ⌘K on a text copy, and the
  field asks for the name. Typed whole, its name is the first row; by its start
  it goes after the apps. After its name goes the start of its text. "snippet" or
  "fragmento" lists them and says how to make one. It has no favorite nor alias.
  **[test]**
- ⌘K edits its text or its name in the field of the menu. The text goes on one
  line, with what it holds between braces as written; the line breaks and the
  blank ends outside what changed stay. An empty text or name is not kept, nor a
  name another snippet has, and the menu says why. The one edited stays chosen
  and its row says it was saved, even renamed away from what was typed.
  **[test]**
- `{date}`, `{time}` and `{clipboard}`, or their names in Spanish, are filled in
  when it is used, once: what the clipboard brings stays as it is. **[test]**
- Snippets live in "fragmentos", whole or not at all, for this user only, up to
  200 of up to 10,000 characters. A broken line is left out alone. **[test]** Vlad
  never listens to the keyboard: nothing expands in other apps.
- ⌘C copies the chosen row and the panel stays, with "Copied" on the row: a file
  or an app itself, a sum its answer, a copy its content, an address or a search
  its address, which opens nothing. A command or a setting has nothing to copy.
  With text selected in the field, ⌘C copies that text, as anywhere. **[test]**
- The shortcut is chosen in General: Space with ⌥, ⌥⇧, ⌃⌥ or ⌘, or none. If
  macOS or another app has it, it says so right there and what to do. **[test]**
- What is typed leaves the Mac only when a web row or that of an address is
  run. While there are results to come the web is never chosen by itself: Enter
  cannot send a file name out by surprise. The one exception is a shortcut's word
  with words after it, which names its site. **[test]**
- Commands are a closed list. Nothing is deleted: uninstalling an app only moves
  it to the Trash, after showing the list and asking twice (see Uninstalling
  apps). **[test]** (`tools/check_search.m`, `tools/check_uninstall.m`)
- Sound, microphone, appearance, hidden files, disks, Trash, screen saver, other
  apps, keeping awake and turning off show only once something is typed, found by
  words of both languages. The empty launcher stays as it was. **[test]**
- Restarting, shutting down and logging out always ask in their own row: Enter
  again, and not at once. A held Enter is one press; any other key, ⌘ with a
  number, moving the pointer or closing takes it back. **[test]** They go the
  way of the Apple menu, so apps can ask to save.
- What is not seen by itself is told: in the notch once the panel is closed, and
  on the row where there is no notch, on a floating drop. **[test]**
- The Mac is kept awake, screen included, by an assertion of Vlad's own process:
  it goes when its time is up, when it is let go or with Vlad. While it lasts the
  rows say how long is left and offer to let it sleep. **[test]**
- Ejecting never takes an internal or a network disk. **[test]**
  (`tools/check_search.m`) Nor does it force one in use.
- The window in front moves and resizes by commands: halves, quarters, thirds,
  maximize, almost, center, next display and restore, shown once something is
  typed. **[test]** Single letters alone do not bring them by their other words.
  **[test]**
- They stay inside the screen that had most of the window, less the menu bar and
  the Dock; an app with a least size is moved back in. Restore gives the frame it
  had before Vlad first moved it, kept in memory only, for up to 64 windows.
  **[test]** (`tools/check_place.m`)
- One that works says nothing: it is seen. No window, one in full screen or
  fixed, a single display and nothing to restore are told on the notch.
  **[test]** Accessibility is asked for only when one is chosen.
- One switch in General, off as it comes, gives fifteen of them ⌃⌥ shortcuts:
  arrows for the halves, ⏎ maximize, C center, U I J K the quarters, D G T the
  thirds, N next display and ⌫ restore. They are Vlad's only while it is on, and
  turning it on asks for Accessibility; starting never does. **[test]**
- One that is pressed moves the window of the user and nothing of Vlad's opens or
  closes. A row says its shortcut while it answers, and Shortcuts lists them.
  **[test]**
- Those that another app or macOS has are counted under the switch, and the rest
  work. **[test]** (the count)
- The shortcuts of the Shortcuts app show by name once something is typed, apps
  first on a tie, as "Apple Shortcut". The list is read off the main thread when
  the launcher opens, at most once a minute, for 5 s at most, and kept in memory
  only: without it there are no rows and nothing is said. **[test]**
  (`tools/check_recipe.m`) Favorites and aliases go by their identifier, so a
  new name keeps them, and show before the list is read. **[test]**
- Enter closes and runs one by its identifier, with no shell, no limit of time
  and its output dropped; while it runs, choosing it again does nothing, and
  quitting Vlad does not stop it. It says nothing if it ends well within 3 s,
  "Shortcut finished" after that and "The shortcut failed" if it does not. On a
  floating drop the launcher stays and the row says it. ⌘K opens it in
  Shortcuts. **[test]**
- Sums read and write numbers as the language of the interface does. What is not
  a whole sum shows nothing. **[test]**
- ⌘K opens a small menu over the results, in the lower right corner: 300 pt wide
  and 300 tall at most, never out of the island, with no window nor glass of its
  own: what is under it blurred and darkened enough to be read over. The results
  stay behind as they were, dimmed, the chosen row still marked, and neither the
  pointer nor VoiceOver reach them. **[test]**
- In it: the name of what was chosen, everything that can be done with it in
  lines of 30 pt, each with its key, the groups apart by a hairline and last what
  deletes or forces, and under them the field, which filters them while what was
  typed above stays. A longer list scrolls on its own and shows half a line at
  its edge. ↑ and ↓ choose, Enter does it, and Esc goes back one step without
  closing the launcher; a press outside only closes it. It grows out of its
  corner; with Reduce Motion it is simply there. **[test]**
- ⌘⇧F makes an app, a folder, a file, a setting or a command a favorite. With the
  field empty, "Favorites" goes first and none of them is repeated below. ⌥⌘↑ and
  ⌥⌘↓ order them. One that is gone from the disk stays until it is taken out.
  **[test]**
- A row may have an alias: up to 16 small letters and numbers, written in the
  same field, never that of another row. Typed whole, the row is first; its
  start takes it up; loose letters do not count. It is found even if the search
  of the Mac does not bring it, and shows as a small label after its name.
  **[test]**
- Favorites and aliases are in `favoritos`, in the folder of the history, up to
  100 rows; a broken line is left out. **[test]**
- The calculator also answers in words, in both languages: units, the
  percentages of every day, roots, rounding, π, other bases, days and the time of
  other places. All of the field has to be the question: the name of an app or a
  file is never one. **[test]** Beside the answer, what was understood. **[test]**
- A time that falls on another day says so. **[test]** The zones and their summer
  time are those of macOS (`tools/check_search.m`); no money, weather or network.

- Days are also called by name, in both languages: "next friday", "viernes
  pasado", "in 3 weeks", "hace 2 meses", "pasado mañana", "end of month",
  "primer lunes de marzo", "what day is aug 15", "semana 32". Their card says
  the whole date and how far off it is, and they count in "days until" and in
  sums of days. **[test]**
- What is ambiguous is decided one way. "Next", "próximo", "que viene" and a day
  of the week alone are the first one after today, so said on that day they are a
  week off; "last" and "pasado" the last one before it; "this" and "este" may be
  today. Without a year, a date and "primer lunes de marzo" are the next one, and
  "semana 32" that of this year until it is over. Weeks are those of ISO 8601,
  Monday to Sunday. **[test]**
- A day of the week by itself may be the name of something, so its card goes
  after everything else that answers, under "Date". A month alone says nothing.
  **[test]**
- Working days are Monday to Friday, and the card says that holidays are not
  skipped. **[test]**

- A duration is a timer: "10 min pasta", "timer 5", "1:30". The first row
  offers it and Enter starts it and closes. All of the field has to be it, so a
  conversion, a sum or the name of a file never is. From 1 s to 24 h, ten at
  once, a name of 40 letters at most. **[test]**
- "timer" lists those running, with what is left; Enter cancels one without
  asking and ⌘K adds a minute. They are not learned, nor favorites. **[test]**
- While one runs the closed island shows what is left of the next, small and in
  tabular figures, and gives way to anything else it has to say. It wakes once a
  second, once a minute from an hour up, only for the end while the figure
  cannot be seen, and never with no timer. **[test]**
- At the end the notch says "Time's up" and one sound plays (§17); floating, the
  drop beats and a pill says it. By the clock of the wall: one that ended during
  sleep is told once on waking, saying how long ago. No system notification.
  **[test]** (`tools/check_timer.m`)

- A note is jotted down by "note buy bread" or "nota comprar pan": only the word
  at the start, a space and something after it. "Save Note" is the first row,
  but for a file whose name starts with all that was typed. Enter saves, the row
  says so and the launcher waits for another. **[test]**
- "notes" or "notas" lists them, the pinned first and then the newest, each with
  when it was written; alone, after an app of that name, and with a space, first.
  What follows filters. A search finds at most 3 by their text, under apps, files
  and copies. **[test]** A note has no favorite nor alias.
- Enter copies a note and ⌘⏎ pastes it. ⌘K edits it in the field of the menu,
  pins it or deletes it, and deleting asks on the row. **[test]**
- The field is one line: the line breaks of a pasted text show as spaces and come
  back on saving if it is what was last copied. Editing keeps those outside what
  changed. **[test]**
- Notes live in "notas", whole or not at all, for this user only, up to 500 of up
  to 5,000 characters. A broken line is left out alone, none is deleted to make
  room and clearing the history leaves them. **[test]**

### Reminders

- A day or an hour with "recuérdame", "recordar", "recordarme" or "remind me" is
  a reminder, at one end of the phrase or at both, and the rest is what it is
  about. Without any of those words, or without a when, it is not one. **[test]**
- The row says all of when before Enter takes it: "Tomorrow, Tuesday, December
  29, 09:00", under the name if both do not fit. With no hour it proposes 09:00
  and says it is a suggestion. An hour gone goes to the next day; a date gone,
  or more than a year ahead, is not offered. **[test]**
- "At 9" is 09:00 on the clock of that day, also across a change of hour
  **[test]** (`tools/check_timer.m`) The moment is fixed then: it does not move
  if the Mac changes of zone.
- Once kept, the notch says "Reminder set" and for when. A far one does not take
  the island: only in its last hour is it counted down as a timer is, and it
  does not use up any of the ten timers. **[test]**
- "reminders" or "recordatorios" lists them under what else answers by that word,
  as the app of the Mac; "timer" lists them after the timers. Enter cancels, and
  ⌘K and the menu of the row put it off 10 minutes, an hour or to the next day at
  the same time. **[test]**
- They sound as timers do. One that was due while Vlad was closed is told when it
  opens, however long ago, saying when it was, and the pill of the panel keeps
  saying it until it closes. **[test]** No system notification, no other app and
  no permission.

### The calendar

- With the calendar allowed, the empty launcher, once whole, is topped by "Next Meeting": one
  row with the title, the time and how long is left, or "now, until 11:00". It is
  what starts within 15 minutes; if not, what is going on; if not, the first of
  the next 12 hours. All day, canceled and declined events do not count. With
  none, the launcher is as without it. **[test]**
- Enter joins the call and the foot says "Join"; with no link it shows the event
  in Calendar. ⌘⏎ and ⌘C copy the link, and ⌘K has both. Only `http` and `https`
  of Meet, Zoom, Teams and Webex, by their exact host, which the row shows.
  **[test]** (`tools/check_meeting.m`)
- "My Schedule" lists what is left of today and tomorrow, by day, in the same
  list, which the field filters; Esc goes back. It and its words are found from 3
  letters, never by loose ones, and a query never brings an event. **[test]**
- A title longer than 32 letters is cut, so that the time shows; VoiceOver hears
  it whole. **[test]**
- The site of a call stays in view: in a narrow panel the word at the end of the
  row gives way to it, and then the time.
- The permission is asked for only by running "My Schedule", never by opening the
  launcher. Denied, the row on top says so and Enter opens System Settings.
  **[test]**
- It is read off the main thread as the launcher opens and when the calendar
  changes, never for a key typed; the count goes on only while it is open, and on
  closing all is let go. None of it is written, learned or logged. **[test]**
  (`tools/check_meeting.m`)

### Answers

- An answer (a sum, a unit, a day, an hour or a colour typed) is not one more
  line but a card of 96 pt as wide as the list, on a soft veil, with the round
  corners of the frame of the chosen one. **[test]**
- What was asked is on the left and the answer on the right, large and bold, with
  an arrow between them and under each what it is: the name of a unit, a city,
  the whole date and how far off it is. With nothing useful to say there is no
  label. **[test]**
- The number gets smaller before it is cut, a long question is cut in the middle,
  and a date too long for its half lets its weekday go.
- It is a row like any other: Enter, ⌘⏎, ⌘C, ⌘1, the frame, "Copied" and
  VoiceOver, which hears the question, the answer and what is under them. What is
  copied is the whole answer, however short it shows. **[test]**
- While there is an answer it is the same card: another letter changes its words
  and nothing comes in anew. **[test]**

### The panel beside the list

- With a copy, a snippet, a note or a file chosen for 0.12 s the list narrows to the
  left of 270 pt and the panel shows it on the right. Between two of those it
  changes at once; on any other row the list is whole again. Running down the
  list does not open and shut it. The frame of the chosen row changes width
  with the list, not after. **[test]**
- The list moves with the spring of the house; with Reduce Motion it changes
  with no travel. **[test]** The window keeps its size.
- None on a body under 560 pt, or in the lists of windows and menus. The menu of
  ⌘K neither brings it nor takes it away: what is behind stays still. **[test]**
- On top, what it holds: the lines of a text, as code if it is, with an ellipsis
  for what does not fit **[test]**; an image within its room; a colour large,
  with how it was copied; of a file its thumbnail or icon, and its name.
- Under it up to 5 lines of data, a label on the left and its value on the
  right, with thin rules, only those that exist: source, type, dimensions, size
  or characters, folder, and copied or modified. **[test]** Where it is low,
  the last give way to the content. **[test]**
- A copy shows what the history already holds. What is of other apps, on another
  disk or not yet downloaded shows its icon: asking for a thumbnail could bring
  a question of macOS or a download. **[test]** (`tools/check_search.m`)
- A video, a GIF or another picture that moves plays over its thumbnail, in the
  same place: by itself, silent and round and round. It fades in once its first
  frame is ready, waits under the menu of ⌘K and with Quick Look, and goes with
  its row or as the panel closes. With Reduce Motion it stays still. What only
  gets its icon is not opened. **[test]** (`tools/check_search.m`)
- A press on the picture shows it large in Quick Look, as ⌘Y does, with its
  controls and its sound. A copied image too, and ⌘K lists it. **[test]**
- Pictures are asked for off the main thread, one at a time, never while
  typing, and are let go of when the row changes and when it closes.
- It is one description for a screen reader, of its data: the row already said
  its name. **[test]** Its picture is a button, "Quick Look".

### Emoji and signs

- After ":" there are only emoji and signs, found in English and in Spanish, with
  or without accents, and they are a grid, not rows. ":" alone shows the most
  chosen, up to two lines, and then all the rest by group, each with its name;
  none is there twice. Words show what answers them, the best first, 320 cells at
  most: all the flags fit, and past that one types another letter. **[test]**
- Square cells in 8 columns, fewer where the list is narrow (52 pt at least),
  spread from edge to edge with 6 pt between them. The emoji, at 40 pt, is in the
  middle of a soft veil (8 %, and more under the pointer); the chosen one has the
  frame of a row around it. Pictures are only loaded near what is in view.
  **[test]**
- A cell has no words: the foot says the name of the chosen one, cut short if
  long, and VoiceOver reads it on the cell. "Copied" is a tick over the cell.
- While the grid shows, ← → ↑ ↓ are its own: up and down go to the nearest cell
  of the next line, of its group or another, Page Up and Page Down by what fits,
  and the edges go round. With no grid, ← → move in the text of the field as
  anywhere. ⌘1 to ⌘9 go to the first cells in view. **[test]**
- Without it, a whole word of theirs or its start, of 3 letters or more, adds at
  most 3 after the best results. Enter never takes one of those by itself: a
  word still goes to the web. **[test]**
- Enter copies and closes. What is chosen is learned as any row. **[test]**
- Among other results the emoji is the icon of its row, in its colours and with
  no plate; a sign is white on the plate of the symbols. In a cell, which is a
  plate already, a sign has none. Whole at 1x and 2x. **[test]**
  (`tools/check_search.m`)
- The table (`emoji.blood`) has every emoji macOS 26 draws, but for skin tones:
  Vlad's own names first, and for the rest those of Unicode (`LICENSE-UNICODE`).
  The flags are made from the code of each country. **[test]**
- One skin tone, yellow or one of Unicode's five, for every emoji that takes
  one: the rows, Enter and ⌘⏎ use it. A sequence that Unicode does not have is
  never made: two people holding hands or with a heart take the same, families
  stay yellow. **[test]** Each is drawn as one picture (`tools/check_search.m`).
- It is chosen in ⌘K of such an emoji: "Skin Tone…" turns the menu into the six,
  drawn with it, the present one marked and chosen. Enter keeps it and goes back,
  copying nothing; Esc goes back one step. What was learned stays with the emoji,
  whatever its tone. **[test]**

### A colour typed

- `#RGB`, `#RRGGBB`, `rgb()`, `hsl()` or six hexadecimal digits with a letter:
  the first row is a card with a large sample of it, its hexadecimal and, under
  it, RGB and HSL, and it copies the hexadecimal. There is one row for each other
  way of writing it (§19). Six digits with no letter are a number. **[test]**
- The sample has a light ring, so that black is told from the glass. **[test]**
  (`tools/check_search.m`) What is see-through shows squares under it.

### Windows and menus of other apps

- "Switch Windows" and "Search Menu Items" show once something is typed, or as a
  favorite. Choosing one turns the list into only that, in the same island with
  the field filtering it; Esc clears the text and then goes back. **[test]**
- Windows: those of every app with a place in the Dock, minimised ones too,
  front first and the minimised last; never Vlad's. The title, the app after it
  and its icon; without a title, the name of the app. Enter raises that one.
- Menus: every item that can be run of the app in front, not the Apple menu,
  with the menus it is under and, at the end, its shortcut. Enter closes the
  launcher and presses it once the app has the keyboard. It is found again by
  its menus and name, never by its place alone; if it is gone or off, it says so
  and nothing is pressed. **[test]** (`tools/check_reach.m`)
- A list is read once, when it opens, away from the main thread and with a limit
  of time, depth and rows; typing only filters what was read. It says when it is
  reading, when there is nothing and when nothing matches. **[test]**
- Their titles are of others: cleaned and cut short, never written to disk nor
  learned, and their rows are not favorites, have no alias and are not copied.
  **[test]**
- They need Accessibility, asked for only when one of the two is chosen; without
  it nothing opens. **[test]** (`tools/check_reach.m`)

### Quitting apps

- "quit", "cerrar" or "salir de" and a name bring, on top, "Quit …" for the open
  apps that answer it, up to 5; the verb alone lists them all, the one in front
  first. Only apps with a place in the Dock, never Vlad nor the Finder. While
  "cerrar ses…" is typed, logging out stays first. **[test]**
- Enter asks the app to quit as its menu does, so it can ask to save; one that
  quits says nothing, and one still open after 5 seconds is said so. ⌘K on the
  row of an open app offers it too. **[test]** (`tools/check_quit.m`)
- Forcing is only in ⌘K of those rows and always asks twice, in the row, like
  restarting, with "Unsaved changes are lost" beside it. **[test]** "quit all" or
  "cerrar todas" offers to quit all of them, and asks twice too. **[test]**
- An app is the one that was read: same process, start and bundle, or nothing is
  done and it is said to be closed. **[test]** (`tools/check_quit.m`) These rows
  are not learned, favorites nor aliases, except "Quit All Apps". **[test]**

### Processes and ports

- "processes" or "procesos", typed whole, is the command that opens the list in
  the launcher: the user's processes, the busiest first, each with its app's icon
  if it has one, "CPU 38% · 1.2 GB" and at the end its PID. The field filters by
  name, PID or port; Esc goes back. **[test]**
- "processes node", "port 3000" and "ports" lead the results with their rows.
  ":3000" stays with the emoji, and no other query brings a process. **[test]**
- A port says who listens ("node · port 3000"), that nobody uses it, or that
  another user or macOS has it: what cannot be read is said, not made up.
  "ports" lists by port and says that those of others are not seen. **[test]**
  (`tools/check_process.m`)
- Enter asks twice in the row, like restarting, with "Unsaved changes are lost"
  beside it, and sends SIGTERM. An app with a place in the Dock is asked to quit
  as in "Quitting apps" instead, after the same question: the rows change places
  by themselves, and Enter must not fall on the one that just came up. Only one
  still running after 5 s is offered to be forced, in the row and in ⌘K, asking
  twice. **[test]**
- Only the user's own. Never Vlad nor its children; what runs from /System,
  /usr/libexec, /usr/sbin or /sbin, the Finder, the Dock and their like show
  but cannot be ended and say "Part of macOS". A process is its number, start
  and executable, looked at again right before the signal, which never goes to
  a group. **[test]** (`tools/check_process.m`)
- ⌘K copies the PID and the path and shows it in the Finder. These rows are not
  learned, favorites nor aliases. **[test]**
- They are read with libproc, without running anything, off the main thread,
  only while such a list is in sight, every 2 s. Arguments are never read, and
  nothing is written. **[test]** (`tools/check_process.m`)
- A new reading sorts only while the list is untouched: once the arrows, the
  pointer, the scroll or a question are on it, rows keep their place and only
  their figures change. **[test]**

### Uninstalling apps

- "uninstall" or "desinstalar" and a name bring, on top, "Uninstall …" for the
  apps that answer it, up to 5, never by loose letters; the verb alone brings
  nothing. ⌘K on an app has it too, last, with what ends something. **[test]**
- Enter deletes nothing: it turns the list into that app, in the same island as
  "My Schedule", with Esc to go back. The total on top; "Move All to the Trash"
  with how many and how much; then the app and what it left, each with its path,
  its size and, in Application Support, Containers and Group Containers, "May
  hold your data". While the field filters it, the row that moves is not there.
  **[test]**
- Enter on a thing takes it out of the list or puts it back: its icon, its words
  and what VoiceOver says change. The app itself always goes. **[test]**
- Moving asks twice, in its row, like restarting. An open app, or one with
  anything of it running, says "Close it first" and does nothing. **[test]**
- Only apps in `/Applications` and `~/Applications`, or a folder right inside.
  Never one of Apple, Vlad, a link, one of the system or one whose identifier is
  not a plain one of two words or more. **[test]** (`tools/check_uninstall.m`)
- What it left is looked for only in Application Support, Caches, Preferences,
  Logs, Containers, Group Containers, Saved Application State, HTTPStorages,
  WebKit, Application Scripts and LaunchAgents of `~/Library`, and only what is
  named exactly as its bundle (with `.plist`, `.savedState` or `.binarycookies`);
  a group, only the bundle itself or after "group." or the team. In Application
  Support, Caches and Logs also what has exactly its name, of four letters or
  more, if no other app could claim it: those come left out, and say "by its
  name". Links are never followed. With another app of the same bundle, nothing
  it left is offered. **[test]** (`tools/check_uninstall.m`)
- It is read and measured only once asked for, off the main thread, for 6 s at
  most ("over 12 MB" past that), and let go on closing. A folder macOS will not
  let be read is said. **[test]** (`tools/check_uninstall.m`)
- Before moving, everything is looked at again. The app goes first: if it cannot,
  nothing goes. All of it goes to the Trash, with no password and nothing ever
  deleted or emptied; what cannot be moved stays and is counted. The notch says
  "Foo is in the Trash". **[test]** (`tools/check_uninstall.m`)

## 15. Pictures of the screen

- An area or a window, all of it, what scrolls or only the text of an area: four
  commands of the launcher, and ⌃⌥S for the first. The system's own tool takes them.
- Under the crosshair the section of the window it is on lights up, and a click
  takes it. The wheel, or ↑ and ↓, go to what holds it, up to the whole window and
  then the screen, or to what it holds; where there is no window it is the screen.
  The screen is not dyed: a line goes along its edge. How much larger or smaller
  stays as the pointer moves. What is offered darkens nothing around it: dragging
  is as ready as ever. **[test]** (`tools/check_parts.m`)
- One section turns into the next: its sides go there on a spring with no bounce,
  which can be caught halfway, and across screens. The colour and the dark fade.
  With Reduce Motion it jumps. What is dragged goes with the hand. **[test]**
- What is lit does not blink: between two lines of a paragraph one is still in it,
  and what holds a section never takes its place while the pointer is on it, nor
  in the first 140 ms out of it. What is inside or beside does at once. **[test]**
- The app says where its parts are, with Accessibility if it is already allowed: it
  is never asked for here. Where that says nothing, they are told from a picture
  of the window, by the lines across it and the air between things. Only places
  and sizes are read, on this Mac and off the main thread, and nothing of it is
  kept once the choosing is over.
- What goes in is chosen with a crosshair on every screen: dragging dyes the
  area with the colour of Appearance, darkens the rest and says its size. Space
  changes to windows, or moves the area while dragging; Esc or a right click
  give up, also with another app come to the front, and so does a change of
  screens. It goes from one screen to another, and so does what lights up; one of
  them says its size. **[test]** The frame goes on the outside and the dye leaves before the picture
  is taken: neither is ever in it.
- What scrolls is taken with ⇧, held at any moment of the click or the drag, or with
  its command. It may stay held: macOS turns the wheel of a mouse sideways with it, so
  meanwhile Vlad takes it off the wheel, or, without Accessibility, the foot asks to
  let it go. **[test]** **One scrolls it, never Vlad**, up or down from where it
  began, as far and as fast as one likes. The pieces are joined by what they look like, to the pixel; what stays still, as a bar
  on top or at the foot, is there once. Where one had already been adds nothing. **[test]**
  (`tools/check_long.m`)
- Meanwhile what there is shows small beside it, under a button that ends it, and
  the foot says how tall it is. Presses go to the app behind. Neither stopping nor
  going too fast ends it: where a piece does not follow, the foot asks to go back
  a little, and it goes on from there. **[test]**
- A video that plays in it, or a page that changes, is not taken for scrolling:
  only what follows a turn of the wheel or a drag counts, and the pieces are joined
  by the rows that follow from end to end. None is cut through a video that is all
  in sight. However small what was chosen, all the height of the window tells how
  far it went, and only what was in the part goes in. **[test]**
- It ends with that button, ↩ or the shortcut, and what is seen at that moment is in
  it; Esc gives up. By itself, only at 16,000 pixels, where the window or the Space
  goes, or forgotten for three minutes. The window is taken by itself: nothing over
  it is in the picture. What flies is what was seen first. **[test]**
- Taken, it flies to the notch of its screen, or to the middle of the top edge.
  The black comes out to meet it, runs into it and holds it, with only its lower
  edge in the colour of Vlad.
- What is looked at goes first: it flies as soon as it is read, and the PNG that is
  copied and kept is made meanwhile, away from the main thread. **[test]**
- There it hangs for 6 s, and longer under the pointer. It is dragged anywhere
  as a copy, a click opens the panel and its ✕ sends it in. Dropped somewhere,
  it is gone; let go of where nobody takes it, it hangs again. It gives way to
  the panel and to the next picture. **[test]**
- There is one island: the pointer on what hangs is not on the closed island behind
  it, which neither swells nor says the last copy until that goes. **[test]**
- Beside the ✕ there is a pencil, which opens it in the editor (§18). While it is
  open those 6 s do not count, and then they start again. **[test]**
- The camera at the top of the panel does the same as ⌃⌥S. Beside a notch it is
  the first button to go if there is no room for the five, and then the gear: both
  are in the hub, which never goes. **[test]**
- The panel leaves before, so as not to be in the picture. ⌃⌥S leaves it
  as it is: it may be what is wanted. **[test]**
- What comes out is a copy like any other: on the clipboard and in the history,
  as "Screenshot". No file is left anywhere else.
- The system's own shutter is silenced; with Sounds on it has Vlad's soft glass
  (§17). What went wrong, and the text of an area, are told by the docked
  island. Given up, it says nothing. **[test]**
- With Reduce Motion it does not fly: it fades in where it hangs, and leaves
  after its time as the others do.
- Once it hangs it is read, away from the main thread, and under it, inside the
  same black, come those that apply of Copy Text, Search, Translate and Open
  Link, or Copy Code and Open Link for a code, with where it goes in sight. Translate
  here goes to the web, and says so. With
  nothing to say it hangs as before. The picture does not move for them, and
  they give it as long again to be used. **[test]**
- Neither the flight nor anything about the picture changes. The buttons rise in
  one after another and then stay where they are; with Reduce Motion they only
  fade.
- Copy Text takes the picture's place on the clipboard and says so; the picture
  stays in the history. Search and Translate send only the text, and only http,
  https and mail open, as when the screen is read (§19). Once it goes, what was
  read goes with it, and one already gone is not read. **[test]**
- Its permission is asked for at the end of the tour, after those of the Desktop,
  Documents and Downloads, so that all of it is answered at once. Skipped, or if
  it is missing later, it is asked for when one is taken. System Settings opens on its list, and beside it goes a card with Vlad's icon to be
  dragged there. The card is of the glass of the settings, never covers the
  list, follows that window, hides when another app comes to the front and
  leaves when it is allowed, when the window closes or with its ✕. **[test]**
- macOS ties a permission to the build it was given to. If Vlad is not allowed,
  its old entry is taken off the list first: turned on, it would do nothing.

## 16. The tour

- It covers the whole screen, once, the first time; Settings → General shows it
  again. The island waits closed. **[test]**
- One story: clear water covers the desktop and a drop of ink falls into it from
  the notch. It opens in clouds, sinks and settles, and the V of the icon comes
  out of it. With each step another drop falls and the ink comes up a little, so
  it says how much is left; when all is dyed everything goes back into the
  notch, and the panel opens with what was copied on the way.
- The ink is a real fluid, not a film: the glass that passes and the pointer stir
  it, and it is never twice the same.
- It is blood: one dark hue, dull where it is thin and next to black where it is
  thick, never bright. It falls in thin threads that sink and open, not as a ball,
  and what has settled is calm: it hardly moves unless something stirs it. The
  site paints it the same (`site/ink.js`).
- The words are always over settled ink, white on red, never on clear water.
- It promises nothing that Vlad does not do: its picture of the screen has the
  same frame and the same flight as a real one (`native/pick.m`,
  `native/catch.m`), and what is drawn on an image is painted by the editor itself
  (`native/mark_draw.m`, `native/polish.m`).
- Each tool has its step, in the order one meets them: copy, open, find, capture,
  edit an image, read the screen, convert a file. What has no shortcut of its own,
  like picking a color or copying text from the screen, is shown where it is found.
- **Then all of them, in one stop**: before the end there is a list with every
  tool of Vlad, its icon, its name and what it is for, and none has to be tried.
  A click, the arrows or its own shortcut choose one, and its glass shows what it
  does, once, with its keys or what is typed. Going on is the main button there
  from the first moment. A new tool of Vlad goes into the list of
  `native/tour_tools.h`, not into a step of its own; what the launcher answers
  there is what it answers. **[test]**
- The list is legible from 1024 × 640 to an upright screen: its words get smaller
  before they are cut, and what is shown goes beside it, or over it. **[test]**
- The shortcuts it shows and takes are those that were chosen in Settings. With
  one taken off, its step is tried with a click on a key that says so. **[test]**
- **The voice shakes the water.** Dictation is a drop that speaks as an underwater
  speaker would: rings leave it, higher the louder the voice, bend what is behind
  them, push the ink and die away, and the words come up under it. The rings are
  worked out with the noises, on the wide cells of `drift`, from the last fifteen
  levels; the pixels only read them. Their crest never gets so bright that white
  is not read on it. With Reduce Motion there are no rings: still bars, and all
  the words. **[test]**
- That voice is made up. The microphone is opened only by whoever presses "Try It
  with My Voice" or the shortcut of dictation there, never on arrival; the words
  stay in the tour and are pasted nowhere, and finishing, another tool, another
  step or leaving closes it. While macOS asks for its permission the tour goes
  under the question. **[test]**, except the question.
- **Each step is tried, not told**: its real shortcut does it, a click on the
  keys does too, and one can go on without either. The shortcuts do nothing else
  meanwhile. What is done with the hand is done with the hand: the file is dragged
  to the notch, goes back to its place if it is let go halfway, and a click on it
  does the same. **[test]**
- The V is that of the icon, wings, ears and drop: its numbers are the same in
  `tools/icon.m`, `native/tour_ink.h` and `site/ink.js`, and change together.
- It is always red, whatever the colour chosen in Appearance: it is the icon.
- The glass is red and bends the water that is behind it. What is written on it
  shows only once it is all inside (§1).
- Skip, Esc and ⌘Q leave at once and open nothing. **[test]**
- The launcher comes as it does in the app (§14): a bar, its three drops, each out
  of the one before it, and with the first letter it drinks them and grows. The
  drops are two numbers more for the glass, in `native/tour_ink.h` and in
  `site/ink.js`, and cost nothing while there are none.
- **What is new is told here too**: the same water with only the steps of this
  version, three at most, in `native/tour_news.h`. Each shows by itself after a
  moment, and can be tried. Every version with something to see changes that list
  and `NEWS` in `update.blood`; one that only mends things changes neither. It has
  its sounds, but not the music. **[test]**
- With Reduce Motion nothing falls, flows or flies: the ink only comes up, the
  glass is in its place and the words fade.
- It has its own sound, whatever the switch of §17. When the drop breaks the
  water something deep wakes up, and under it come strings and a piano, even and low,
  that go on for as long as it is read. Every drop is heard, the last step beats
  with the notch, and at the end the first drop is heard backwards as all goes
  back in.
- While a real voice is listened to, the sound is off.
- The speaker beside Skip mutes it, and so does M. It comes in under what is
  usual, and with nowhere to play it the tour is the same in silence. **[test]**
- To start a sound never holds the picture: it has a queue of its own, in
  `native/sound.m`. The sounds are in `sounds`.
- It never gets stuck. The keyboard and the buttons do not wait for the graphics
  card: if a picture is not ready, the last one stays and the water goes slower,
  but it never does more to catch up.
- It is painted at its best where the Mac can. Where it cannot, first it is a
  little less fine and then less often, in steps nobody should notice, chosen
  before the drop falls: `EASE` in `native/tour.m`. **[test]**
- At any rate of the screen the ink goes at the same speed. The fluid does up to
  some 75 steps a second and what is in between is carried on by its movement.
- What is wide (noise, colour of the ink) is worked out on few cells and what is
  thin (the glass, the surface) at every pixel. Nothing new goes at every pixel
  if it can go in the others.
- `native/tour.m` moves the glass; `native/tour_ink.h` moves the water and paints
  it all with Metal, which comes with macOS.

## 17. Everyday sounds

- **Off until turned on**: one switch, Settings → General → Sounds. Turned on,
  one drop says what it is. Settings saved before it load with it off. **[test]**
- The drops of the tour, no new files, and six moments only: a copy kept (the
  drip), the island opening and closing, a picture of the screen (the glass), and
  a file dropped on it or converted (the bead), and the end of a timer (the
  bead too). **[test]**
- Silent: what is not kept (secrets, ignored apps, paused), what Vlad copies back,
  what was on the clipboard when it started, and all of it during the tour.
  **[test]**
- A picture of the screen has the glass and not the drip as well. **[test]**
- Soft: to the ear, a little under the sounds of macOS itself, and that of a copy
  the softest. **[test]**
- A burst is one sound: two equal ones are at least 150 ms apart. **[test]** The
  newest cuts the one before; opening and closing cut each other.
- Closing is played from 0.45 s in: its file swells to its end, and whole it
  would be heard after the island has gone.
- Nothing at rest and nothing when off: each file is read the first time it is
  needed, the music never, and the engine is let go 2 s after the last sound so
  that no audio device stays awake. **[test]** With no device, silence.

## 18. Drawing on an image

- Three ways in: the pencil of a picture that hangs from the notch, "Edit" in the
  menu of an image, and ⌘E on the chosen one or in the preview. The panel closes
  so as not to be over it. **[test]**
- A window of the glass of Settings for each image, moved by its bars, as large as
  the image down to what the screen has room for, and never past one point for
  each pixel. **[test]** The image comes to it from where it was, on a short
  spring; with Reduce Motion it is simply there. A press lands it at once.
- It never waits: it opens with the small copy, and the whole image is read away
  from the main thread and shown at the pixels of the screen. **[test]**
- Eight tools in a row, in the segments of the family: arrow (A), rectangle (R),
  pen (P), highlighter (H), text (T), numbered steps (N), cover (C) and crop (X).
  It opens with the arrow. The letters do nothing while a text is written, nor
  with ⌘, ⌃ or ⌥. **[test]**
- It is seen from nearer with a pinch, ⌘ and a scroll, ⌘+ and ⌘−, or the buttons at
  the bottom, that say how large it is: up to eight points for each pixel. What is
  under the fingers stays under them, and the window stays as large as it was. A
  scroll goes over it, or the hand with the space bar held; two taps of two
  fingers go near and back, and ⌘0 shows all of it. **[test]**
- Only the keys, the buttons and the two taps move on their own, for 0.18 s and
  without a bounce; not with Reduce Motion. The next gesture lands it at once.
  **[test]**
- The screen makes the image larger, and its detail comes once it stops: a step
  of the zoom paints nothing but the marks. From four times on its pixels are
  seen as squares, to cover and to cut well. Handles are as large from near.
- What is drawn, moved or written past the edge brings the rest into view. What
  comes out, flies to the notch or is dragged is always all of the image,
  however near it was seen. **[test]**
- What is seen while it is drawn is what comes out: the screen and the result are
  painted by the same code, at another scale. **[test]**
- Red first, and five more; three thicknesses. The highlighter and the cover have
  a colour of their own. What was used last is there the next time. **[test]**
- Each mark has a thin edge, white around the dark ones and black around the light
  ones, so that it reads over any image. Not the highlighter, which is to be seen
  through, nor the cover, which is one colour up to its last pixel.
- What was just drawn stays chosen: its handles are there, a colour or a thickness
  goes to it, the arrows move it (10 pixels with ⇧) and Backspace takes it away.
  Any mark is chosen with a click; only the pen and the highlighter write over
  the others. **[test]** Shift makes it straight or square.
- Everything undoes with ⌘Z and is done again with ⇧⌘Z, the crop as well. A run of
  small moves is one step. **[test]**
- **What is covered is gone.** The cover is one solid colour, on whole pixels, that
  takes the place of those of the image. Never a blur or a mosaic: text can be
  guessed from them. Two images that differ only under it come out as the same
  file, and the file says nothing but its size, its colours and its pixels.
  **[test]**
- The wand after the tools (I) improves the whole image, with what there is in the
  menu of a card: its background goes, one of six backdrops goes behind, and it
  comes out at 75, 50 or 25 %. Its bar takes the place of the one below, and says
  how many pixels come out. Drawing, a tool or Esc closes it. **[test]**
- Each press shows on the image, with nothing to accept, and starts from the image
  as it was: a backdrop takes the place of another, also with marks drawn since.
  All that is tried in a row is one step of undoing, and what is tried and taken
  away is none. The marks stay on what they were. **[test]**
- It is made away from the main thread and never blinks: the image and its marks
  change at once. After a quarter of a second it says "One moment…"; Esc calls it
  off, and Return waits for it. If no subject is found it says so. **[test]**
- What is covered stays untold there too: a backdrop takes its colours from the
  image with its covers on, and it is made smaller with its marks already painted.
  **[test]**
- The result has the size, the colour profile and the depth of the original, and
  what has no mark over it stays as it was, bit by bit. **[test]**
- Return, ⌘C and "Done" leave it on the clipboard and as a new copy, and it goes up
  to the notch as a picture of the screen does. The original stays as it was.
  With nothing drawn there is no second copy. **[test]** ⌘S saves a file, and
  the handle at the bottom right is dragged into any app; the window fades
  meanwhile, as it is often over where it is going.
- Esc undoes one thing at a time: the text, what is chosen, the crop, the window.
  With something to lose it asks once, in the window itself, and Esc again is
  yes. **[test]**
- If it cannot be saved it says so and stays open with all that was drawn.
  **[test]**
- Quitting Vlad, from its button or because the Mac shuts down, asks the same about
  each image with something to lose. Esc and Return are a no, and Vlad stays.
  What is being copied is given the time to be. **[test]**
- Tab goes from mark to mark and then through the controls. VoiceOver reads each
  mark, chooses it and takes it away. **[test]**
- Once closed nothing of it stays in memory. **[test]**
- The marks and undoing (`native/mark_model.m`), how they are painted
  (`native/mark_draw.m`), the hand (`native/mark_canvas.m`), what is done to the
  whole image (`native/mark_whole.m`) and the window (`native/mark.m`) do not know
  more of each other than `native/mark.h` says. What is done to a whole image is
  one more step of undoing (`turnInto`), with its place after the tools
  (`whole`). It is all checked in `tools/check_mark.m`.

## 19. Read the screen, and colours

- ⌃⌥F or its command. The picture is taken before there is anything of Vlad's on
  the screen and stays frozen and darker, so that what can be selected stands out.
  The island hides for it, and neither the darkness nor the light is in what
  comes out. **[test]**
- A line of light in the colour of Appearance goes down it once, in 0.6 s, and
  the words are lit as it passes, with the light they had and a thin edge that is
  seen on a dark page too; those read later fade in. **[test]**
  While something is still to be read it goes on, calmer, and never looks stuck.
  With Reduce Motion there is no light. **[test]**
- All of it is read on the Mac, in bands that share their edges: what is read
  first can be selected at once, what comes after joins it, and nothing comes
  twice where two meet. **[test]**
  Each band is read once, at a pixel and a half per point, whatever the screen
  has: larger or in more pieces takes twice as long and reads no better, and
  smaller misreads. **[test]** Only those over 3,840 pixels wide go in pieces.
- With several screens, the one with the pointer is read first. In it, the band
  the pointer is on goes before the rest, and its words are lit as soon as they
  are read, without waiting for the light. **[test]** The Mac reads one thing at
  a time: more or thinner bands only take longer.
- The main thread never waits for the reading.
- Text is selected as on a page: a drag goes word by word in the order of
  reading, a column or a side bar whole before the next, so that a drag down one
  takes nothing of another; two clicks take the word, three its paragraph, Shift
  and a click go on, ⌘A takes all and a click on nothing lets go. The pointer is
  that of text over words. **[test]**
- A drag that starts outside any word takes a rectangle: the words with their
  middle in it, and its picture too (Copy Image). **[test]** Held still instead
  on a person or a thing, that lifts (§20).
- Links, mail addresses and codes are marked from the start, with a line or a
  frame, and a click offers to open one, with its real host in sight. Nothing
  opens by surprise, and only http, https and mail do. **[test]**
- With something selected comes the card: below, above or at a side, never over
  it where there is room, never out of the screen or behind the notch, and
  without changing sides as it grows. **[test]**
- What is most likely wanted has the colour: Open Link, or Copy, or Copy Image
  where there is no text. Each has a key of one letter, and Return and ⌘C copy.
  **[test]**
- Translate (T, or its command) puts the text into another language **in its
  place**: on the colour it was on, with the colour of its letters, their size and
  the air between rows. With nothing selected it is all of the screen, which then
  gets its own light back. A sentence goes whole though it takes several rows, and
  each item of a list or a menu by itself. What is longer takes the free air at its
  right or gets smaller, and never goes over the edge of a button. **[test]**
- It goes to the language of the interface, and what is in it stays; where hardly
  anything is in another, all of it goes to the other of the two. The translator is
  the one of macOS, **on this Mac**, in a program of its own that leaves with the
  screen (`native/translate.swift`). It takes some 0.3 s for a few words and 1 s for
  a paragraph, so what is by the pointer goes first and each comes as soon as it is
  ready; what is to come breathes in the colour of Appearance.
- T again shows the original, and back, with nothing asked again. What is selected
  over a translation is the translation. Where the Mac does not know a language, or
  has not downloaded it, the foot says so and W takes it to the web. **[test]**
- What can be downloaded is offered there with D: a language that is not on the Mac,
  or the quicker translator of macOS where only the slow one is, said already while
  one waits. The launcher has it too, once typed. macOS asks and downloads, in a
  window of its own; Vlad never does by itself. **[test]**
- The first time that the slow one is used a card over the foot says it with words,
  with Download and Not Now. It holds nothing up, a press on the screen takes it
  away, and it never comes again. **[test]**
- Only the text leaves the Mac, and only with Search, as in the launcher, or with
  that W. The picture never does:
  the reader gets it in a file only this user can read, gone as soon as it is
  read. A text that is still being read cannot be sent. **[test]**
- White words over the card have 4.5 to 1 on a white page, whatever the glass
  does; with Increase Contrast or without transparency, 7 to 1. **[test]**
- Esc and a right click end it, and so do another app, another desktop and the
  panel; the keyboard is back at once. Given up it says nothing, and nothing of
  it stays in memory. **[test]**
- A colour is taken with the magnifier of the system, which needs no permission,
  and kept as `#RRGGBB` in sRGB: what a wide screen shows beyond that goes to the
  nearest. **[test]**
- Copy As, in the menu of a colour, shows what each way will copy. It goes to the
  clipboard only: the colour is in the history already. **[test]**

## 20. Lifting a subject

Holding on a person or a thing in a picture cuts it out, as in Photos. It is one
piece (`native/lift.m`) for any view that shows an image: the preview, the
picture that hangs from the notch (§15) and the frozen screen (§19).

- Held still for 350 ms, what is under the press comes away, and only that one of
  several. It is looked for from the moment of the press, away from the main
  thread; the first time, if it takes longer, a ring says so where it is held.
  **[test]** (`tools/check_lift.m`)
- It is never in the way of what the press did before: moving more than 4 pt,
  letting go sooner, a key, or holding where there is nothing leave the press to
  the picture, and nothing shows. A press with a modifier or a second click is
  not looked at. **[test]**
- A light of the colour of Appearance goes once round its real edge and leaves it
  lit, the rest of the picture dims, and it lifts: 3 % larger, with a shadow.
  With Reduce Motion the edge and the dimming fade in and nothing grows. It all
  moves without Vlad drawing a frame, and then it rests. **[test]**
- Let go, a small card comes beside it, never over it where there is room: Copy
  Sticker (C, the one with the colour), Search Image (S) and Save… (D). Escape
  or a press elsewhere puts it back, and that press does nothing else. The panel
  does not close by time meanwhile. **[test]**
- Dragged once it is up, it leaves as a see-through PNG, also as a file, and out
  of the island the panel gets out of the way as for a card. **[test]**
- What is copied, saved or dragged is cut from the picture at its own size,
  trimmed to the subject, with its profile and pixels to the point, and soft
  clean edges, as "Remove Background". Only the part around it is worked on. A
  copy goes to the clipboard and the history. **[test]**
- **A picture never leaves the Mac by itself.** Search Image copies the cut and
  opens `https://images.google.com/`, with nothing in the address, and says
  "Paste it there with ⌘V": nothing is sent until the person pastes it. No
  upload and no address of a service that takes it, however handy. **[test]**
- Who cannot hold has "Lift Subject": a named action on the image for VoiceOver
  and an entry in the menu of an image. It takes the largest subject, and says so
  if there is none. **[test]**
- On a whole screen a photo is too small to stand out: what is around the press
  is looked at by itself. **[test]**
- A subject has not the straight sides of a picture. When all that comes away has
  them, as with a collage or a busy drawing, what is under the press is looked at
  from nearer and nearer, and what comes out the same at several distances is what
  lifts. **[test]** Only if nothing does, all of it.
- What hangs from the notch waits while something of it is up, and goes in once
  that is copied, searched, saved or dragged; put back, it hangs again. The
  frozen screen goes then too, and gets out of the way of a drag. **[test]**
- While it is dragged, the window it came from stays, out of sight, whatever
  else happens: another desktop, full screen or another picture. macOS ends the
  drag through it; closed before, the picture was left on the screen. **[test]**
- Nothing of it stays in memory once it is put back. **[test]**

## 21. Dictation

- ⌃⌥M or its command. The shortcut starts it and ends it; held for half a second
  or more, it ends when it is let go. The panel closes first. **[test]**
- While it listens the island stays out, as when it tells something: four bars
  that follow the voice and the last words, cut at their start. With no voice
  nothing moves, and the bars settle as everything does. **[test]**
- At the end the words are pasted where one was typing, and are the last copy.
  Where they cannot be pasted, the notch says to do it with ⌘V. **[test]**
- Esc drops it, and is only taken from the other apps while it listens.
  **[test]** It also ends after 60 s without a new word, and when the Mac goes to
  sleep: a microphone is never left open. **[test]** (`tools/check_dictate.m`)
- Headphones over Bluetooth go from music to a call as it opens: the microphone
  stays open through it. If it is lost, or nothing comes from it, the one there is
  then is opened. Only when none opens in two seconds does it end, with what was
  said so far. **[test]** (`tools/check_dictate.m`)
- The system recognizes the speech **on this Mac**, with Siri and Dictation on or
  off. The first time, macOS downloads the model of the language: the island says
  how much of it is here, and what is said meanwhile is not lost. The voice never
  goes to a server and the sound is not kept.
- It hears the language of the interface, as it is spoken where this Mac is if
  macOS has that. No word is lost between the microphone and the text.
  **[test]** (`tools/check_dictate.m`)
- The recognition is a program of its own, `native/dictate.swift`, since only
  Swift reaches it. It is open while one dictates, and its memory leaves with it.
- The microphone is asked for the first time it is used, never before, and it is
  the only permission.

## Where it comes from

From Apple:

- Clear glass needs a layer that dims what is behind it; on small elements, only
  where it is needed.
- Glass is not put over glass, and tint is kept for what matters most.
- Glass transforms; it does not appear and disappear. Elements that are close
  melt together inside one container.
- Movement is brief, follows the gesture and can be interrupted.

Sources: [Materials](https://developer.apple.com/design/human-interface-guidelines/materials),
[Motion](https://developer.apple.com/design/human-interface-guidelines/motion),
[Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons),
[Applying Liquid Glass to custom views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)
and [Meet Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/219/).

The exact measures (20 %, 30 %, `TEAR`, bounces, sizes) and the rule of one pad
per chosen element are Vlad's decisions, not Apple's figures.
