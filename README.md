<p align="center">
  <img src="docs/assets/cover.png" alt="Vlad open under the notch, with cards of copied texts and images in rows" width="860">
</p>

<p align="center">
  <a href="https://github.com/chrx3/vlad/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/chrx3/vlad?label=release&color=b3161f"></a>
  <img alt="macOS 26 or later, Apple Silicon" src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-1f2a37">
  <a href="https://github.com/anomalyco/blood"><img alt="Written in Blood" src="https://img.shields.io/badge/written%20in-Blood-b3161f"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-1f2a37"></a>
</p>

<p align="center"><a href="https://vlad.chrsx3.com">vlad.chrsx3.com</a> · <b>English</b> · <a href="README.es.md">Español</a></p>

Vlad keeps every text, image and file you copy, and copies it again with one click. It
lives in a glass island fused with the notch, or floats wherever you leave it.

<p align="center">
  <img src="docs/assets/movimiento.webp" alt="The island opens from the notch, comes loose as a drop, opens floating and goes back to the edge" width="620">
</p>

<p align="center">
  <img src="docs/assets/launcher.webp" alt="The launcher pours out of the notch as a bar of glass, three drops come out of its end, and with the first letter it drinks them and shows what it found" width="620">
</p>

## What it does

- **Unlimited history** of texts, images, links, colours and files, in an even grid, with
  the icon of the app each one came from.
- **All from the keyboard:** Control + Option + V, type to search, Enter to copy.
- **Drag a card** into another app, the Finder or a terminal.
- **Preview** with the space bar.
- **Lift a subject** by holding on it, in the preview, a screenshot or the frozen screen: copy it as a sticker, search for it
  or drag it out, with its background gone.
- **The text in images** can be searched, and selected right on the picture. Codes (QR and
  bars) can be copied, or opened once you see where they lead.
- **Pin** what you use all the time and **undo** a deletion.
- **Find anything on your Mac** from the same search: apps, folders, files, what is
  written inside documents, and system settings.
- **Launch things** with Option + Space: apps, files, copies, sums, commands and the web,
  in a bar with three drops for emoji, your last files and the history. Videos and GIFs play
  beside the list.
- **Take screenshots** with Control + Option + S, or just the text in them: they fly to the
  notch, hang there for you to drag, and stay in the history. If one holds text or a code,
  buttons under it copy the text, search it, translate it or open its link.
- **Mark up any image:** arrows, boxes, text, numbered steps, a crop, and a cover that hides
  data for good.
- **Read the screen** with Control + Option + F: it freezes, and any text on it can be
  selected as on a page, to copy, search or translate it, open its links and QR codes, or
  copy a piece of it as an image.
- **Pick a colour** from any point of the screen, and copy it as HEX, RGB, HSL or SwiftUI.
- **Notch or pill:** without a notch it draws one, and as a pill it hides until the pointer
  goes up to it.
- **Convert files** by dropping them on the island: images, documents, PDF, tables, audio
  and video.
- **Improve an image** from its right click: remove its background, give a screenshot a
  backdrop, resize it or make its file smaller. The result is ready to paste.
- **Make it yours:** colour, strength, glass, text size and motion, seen as you change them.
- **Dictate** anywhere with ⌃⌥M: macOS turns your voice into text on your Mac.
- **English and Spanish.**
- **Private:** everything stays on your Mac. What password managers mark as secret is not
  kept, and you can ignore any app.
- **Up to date:** the notch tells you when there is a new version, and one click installs it
  and opens it again.
- **Light:** about 7 MB, and next to no processor use at rest.

| Floating | Preview |
|---|---|
| ![Vlad as a floating panel](site/media/float-en.webp) | ![A copied image, enlarged, with some of its text selected](site/media/peek-en.webp) |
| **Mark up an image** | **Read the screen** |
| ![An order with an arrow, a box and its card number covered, in the editor](site/media/edit-en.webp) | ![Text selected on the screen, and what can be done with it](site/media/circle-en.webp) |
| **Find on your Mac** | **Convert** |
| ![Files of the Mac that match a word](site/media/find-en.webp) | ![The formats an image can become](site/media/convert-en.webp) |

## Install

It needs **macOS 26 or later** on **Apple Silicon**. There is no Windows version.

**With Homebrew**

```sh
brew tap chrx3/vlad https://github.com/chrx3/vlad
brew install --cask chrx3/vlad/vlad
```

**By hand**

1. Download the `.dmg` from the [latest release](https://github.com/chrx3/vlad/releases/latest).
2. Open it and drag Vlad to Applications.
3. Open Vlad. macOS will say it could not verify it, as the app is not notarized by Apple.
4. Go to **System Settings → Privacy & Security**, scroll down to Vlad and choose
   **Open Anyway**. Only the first time.

Instead of step 4 you can also remove the download mark:

```sh
xattr -dr com.apple.quarantine /Applications/Vlad.app
```

Vlad does not show in the Dock: look for it at the top edge of the screen. If it is
already open and you open it again, it shows its panel. To start it with your Mac, turn on
**Open at Login** in its settings; it comes turned off.

## Shortcuts

| Action | How |
|---|---|
| Open Vlad | Click the island: your latest copies, the converter and everything else. A click outside closes it |
| Open or close the clipboard | Control + Option + V (⌃⌥V) |
| See the last copy without opening | Rest the pointer on the docked island |
| Hide the island until you need it | Settings → Appearance → Floating Pill; it comes out when the pointer goes up to it |
| Change a shortcut | Settings → Shortcuts: click it and press the new one. Esc leaves it as it was and Delete takes it off |
| Hear a soft drop when you copy, open or close | Settings → General → Sounds (off until you turn it on) |
| See what is new | After an update, the pill of the panel; later, Settings → General → What's New |
| See the welcome tour again | Settings → General → Welcome Tour; it has sound, and M mutes it |
| Update | The notch tells you: open the panel and click **Update**. Or Settings → General → Updates |
| Take a screenshot | The camera at the top, or Control + Option + S (⌃⌥S); click the section that lights up (the wheel makes it larger or smaller, up to the whole screen), drag an area, or Space for a window. It hangs from the notch for a few seconds: drag it anywhere, or use the buttons under it for its text and links |
| Draw on an image | The pencil on a screenshot that hangs from the notch, or right click a card and Edit |
| Take a screenshot longer than the screen | ⌃⌥S and Shift + click a section, or drag with Shift. Scroll it yourself, up or down, and click **Done** or press Enter |
| Read the screen | Control + Option + F (⌃⌥F), then select text as on a page (double click a word, triple a paragraph, ⌘A all), or drag from an empty spot around an area. Then Enter or ⌘C copies, S searches, T translates, I copies the image of the area and O opens the link |
| Translate the screen in its place | ⌃⌥F and then T: with nothing selected, all of it. It is translated on your Mac; T again shows the original |
| Translate faster | D while it translates, Settings › General › Faster Translation, or type `faster translation` in the launcher: macOS asks to download its quick languages (macOS 26.4 or later) |
| Copy a colour as RGB, HSL or SwiftUI | Right click its card → Copy As |
| Go back to the start | The four squares at the top, or Esc |
| Open or close the launcher | Option + Space (⌥Space) |
| See all you can do with a row of the launcher | ⌘K |
| Set a timer | In the launcher, `10 min pasta`, `timer 5` or `1:30`; the notch counts it down and says when it is up. `timer` lists those running |
| Set a reminder | `remind me to call Ana tomorrow at 9`: the row says when before you press Enter, up to a year ahead, with no permission and no other app. `reminders` lists them |
| Dictate | Control + Option + M (⌃⌥M), speak, and again to finish; or hold it while you speak. The words show in the notch and are pasted where you were typing. Esc drops them. macOS turns them into text on your Mac, free and without sending your voice anywhere |
| See your next meeting | With the calendar allowed, it tops the launcher (press ↓ with nothing typed): Enter joins the call, ⌘⏎ copies its link. `My Schedule` lists today and tomorrow, and is the only thing that asks for permission |
| Copy again | Click a card |
| Delete a copy | ✕, when the pointer is over it; you have 6 s to undo |
| Pin or unpin | The pin, when the pointer is over it, or right click |
| Stop keeping what an app copies | Right click one of its cards; undone in the settings |
| Resize the panel | Drag its corners or edges |
| See a whole copy | Right click, first entries of the menu |
| Remove the background of an image, add a backdrop, resize or compress it | Right click → Improve Image |
| Search | Click the search field |
| Take it off the edge, or back | Drag its upper part |

Opened with ⌃⌥V, Vlad takes the keyboard. Opened with the pointer, it does not until you
click the search field. Closing gives it back, so ⌘V pastes where you were.

| With the keyboard | Key |
|---|---|
| Search | Type, or ⌘F |
| Choose a card | Arrows, Home, End, Page Up and Page Down |
| Copy the chosen one and close | Enter |
| Copy one of the nine latest in view | ⌘1 to ⌘9 (hold ⌘ to see the numbers) |
| Preview the chosen one | Space bar |
| Previous or next, in the preview | ← and → |
| Delete the chosen one | Backspace (with an empty search) or ⌘⌫ |
| Copy the chosen one without closing | ⌘C |
| Select text of an image, in the preview | Drag over it, or ⌘A; ⌘C copies it |
| Pin or unpin the chosen one | ⌘P |
| Draw on the chosen image | ⌘E |
| Undo a deletion | ⌘Z |
| Change the filter | Tab and ⇧Tab |
| Settings | ⌘, |
| Size | ⌘+, ⌘- and ⌘0 |
| One step back, or close | Esc |
| Close the panel (Vlad stays open) | ⌘W or ⌘Q |

## The launcher

Option + Space opens the island as a launcher: a bar with three buttons beside it, for emoji
(⌘1), your last used files (⌘2) and the clipboard history (⌘3); → and ← go to them and Enter opens one. Type and it grows into the
results; ↓ shows your last used apps, three things to try and the commands. Type `?` to see all it can do, by group and with an example of each.
Type and press Enter:

| What you type | What Enter does |
|---|---|
| An app, a folder, a file or a system setting | Opens it; ⌘Enter shows it in the Finder |
| A sum: `200+19%`, `(3+4)*2`, `sqrt(16)`, or one of the questions below | Copies the answer |
| Something you copied | Copies it again |
| The name of a snippet of yours, or its start | Copies its text, with what it has between braces filled in |
| `note buy bread` · `notes` | Saves a note; lists them, and what you type next filters them. ⌘K edits, pins or deletes one. Plain text, on your Mac only |
| An answer, a copy, an emoji, a color, a snippet or a note, with ⌘Enter | Copies it, closes and pastes it in the app you were in (needs Accessibility) |
| A web address: `github.com` | Opens it in your browser |
| `:fire` or `:fuego` | Shows the emoji and signs (`→`, `⌘`, `€`) in a grid to copy one; `:` alone shows them all by group. A plain word shows a few under the rest |
| ⌘K on an emoji of people or hands › Skin Tone… | Chooses one tone for all of them, kept for next time |
| A color: `#FF5733`, `#f53`, `rgb(255, 87, 51)`, `hsl(11, 100%, 60%)` | Shows it and copies it as HEX, RGB, HSL or SwiftUI |
| Take a Screenshot, Take a Full Screenshot, Copy Text from Screen, Pick a Color | Leaves it on the clipboard and in the history |
| Read the Screen | Freezes the screen so that any text on it can be selected |
| Switch Windows | Lists your open windows; type to filter, Enter goes to one. Asks for Accessibility |
| Search Menu Items | Lists the menus of the app in front; Enter runs one. Asks for Accessibility |
| The name of one of your Apple Shortcuts | Runs it in the background; ⌘K also opens it in Shortcuts |
| `quit chrome`, `quit`, `quit all` | Asks the app to quit, lists the open ones, or quits them all (twice). ⌘K forces one, asking twice |
| `processes`, `processes node`, `port 3000`, `ports` | Lists your processes by processor use, or says who listens on a port. Enter ends one, asking twice (an app in the Dock is asked to quit); if it stays after 5 s it can be forced. ⌘K copies its number or path. What is part of macOS only shows |
| `uninstall foo` | Lists the app and what it left, with sizes, and moves what you keep in the list to the Trash (twice). Also in ⌘K on an app |
| Lock Screen, Turn Off Display, Sleep, Clipboard History, Vlad Settings | Runs it |
| A shortcut and words: `gh vlad`, `yt lofi` | Searches them on that site |
| Anything else | **Use “…” with**, at the end of the list: Google, YouTube, Google Maps, Wikipedia or the Dictionary of your Mac |
| `mute`, `volume 50`, `mic`, `dark mode`, `hidden`, `eject`, `trash`, `screen saver`, `hide` | Sound, microphone, light or dark, the Finder's hidden files, external disks, the Trash, the screen saver and the other apps |
| `window`, `left half`, `top right`, `third`, `maximize`, `center`, `next display`, `restore` | Moves and resizes the window in front: halves, quarters, thirds and two thirds, maximize, almost maximize, center, the next display or back to how it was |
| ⌃⌥ and ←, →, ↑, ↓, Enter, C, U, I, J, K, D, G, T, N or Backspace, with **Settings → General → Move Windows with the Keyboard** on | The same without opening the launcher: the four halves, maximize, center, the four quarters, the three thirds, the next display and back to how it was. Asks for Accessibility |
| `awake` or `coffee` | Keeps your Mac and its screen awake for 1 hour, 4 hours or until you stop it |
| `restart`, `shut down`, `log out` | Asks you to press Enter again; any other key cancels |
| Anything else | Searches it on Google, always the last row |

**Settings → General → Return in the Launcher** chooses what Enter does with what is text (an
answer, a copy, an emoji, a color, a snippet or a note): **Copy**, as it comes, or **Paste**, and
then ⌘Enter copies.

**Snippets** are texts of your own found by a name. On a text copy, ⌘K has **Save as
Snippet…**: type a name and press Enter. Typing `snippet` lists them; ⌘K edits the text or the name of one, or deletes it. In a
snippet, `{date}`, `{time}` and `{clipboard}` (the text last copied) are filled in when it
is used; anything else between braces stays. Up to 200, of up to 10,000 characters, kept
on your Mac only. Nothing expands while you type in other apps: Vlad never listens to the
keyboard.

↑ and ↓ (or Tab) choose, ⌘1 to ⌘9 open one of those in view, ⌘Y is Quick Look (or click the picture beside the list, where videos and GIFs already play, silent), ⌘⌥C copies
the path and Esc clears the text and then closes. ⌘C copies the chosen row and leaves the
panel open: a file or an app itself, the answer of a sum, a copy, or the address of a site
or a search (with text selected in the field, that text). ⌃⌥V goes from the launcher to
the history.

⌘K lists everything you can do with the chosen row; type to filter it, and Esc goes back.
⌘⇧F keeps an app, a folder, a file, a setting or a command in **Favorites**, on top of the
empty launcher; ⌥⌘↑ and ⌥⌘↓ order them. From ⌘K you can also give it an alias, a short name
that always puts it first when you type it whole.

The calculator also answers, in English or Spanish and with nothing sent anywhere:

| Ask for | For example |
|---|---|
| Units (length, weight, temperature, volume, area, speed, time, data, px and rem) | `10 ft in m`, `72°F to °C`, `1.5 GB in MB`, `24 px in rem` |
| Percentages | `20% off 80`, `15% tip on 80`, `52 as % of 900` |
| Roots, rounding, π and other bases | `sqrt 16`, `round 3.7`, `2*pi`, `255 in hex`, `0xff in decimal` |
| Days | `today + 45 days`, `days until 31 mar`, `days between 1 jan and 15 mar`, `next friday`, `in 3 weeks`, `end of month`, `what week is it`, `today + 10 business days` |
| The time elsewhere | `time in New York`, `5pm london in santiago` |

**Web shortcuts.** Vlad brings `g` Google, `yt` YouTube, `gh` GitHub, `w` Wikipedia,
`maps` Google Maps, `tr` Google Translate, `ddg` DuckDuckGo and `so` Stack Overflow. Make your
own by typing a word, a space and an address with `{}` where the words go, such as
`mdn https://developer.mozilla.org/search?q={}`, and press Enter; without `{}` the word
opens that address. Right click its row to delete it. They stay on your Mac, and nothing you
type is sent until you run a web row.

These extra commands only show once you type. None of them deletes anything, and ejecting
never touches internal or network disks. Switching light and dark asks for the Automation
permission the first time. There is no play, pause or skip: macOS offers no reliable way
to do it without more permissions. Moving windows needs Vlad allowed in Accessibility; it asks
when you first choose one of those commands.

It learns from you: what you choose after typing something comes first the next time.
**Settings → General** forgets it all with one button, and there you also choose another
shortcut: Space with ⌥, ⌥⇧, ⌃⌥ or ⌘, or none. If macOS or another app already uses it, it
says so.

## Draw on an image

Each tool has its letter: arrow (A), rectangle (R), pen (P), highlighter (H), text (T),
numbered steps (N), cover (C) and crop (X). Shift keeps a line straight and a rectangle
square. Click a mark to move it, resize it, change its colour or delete it with Backspace,
and double click a text to write on it again.

Pinch, or hold ⌘ and scroll, to see it from nearer; ⌘+ and ⌘− do the same, and ⌘0 shows all
of it again. Scroll to go over it, or hold the space bar and drag.

The wand (I) improves the whole image: remove its background, put a backdrop behind it, or
make it come out smaller. Each choice shows at once and takes the place of the last one.

Enter leaves the result on the clipboard and in the history as a new copy; the original
stays as it was. ⌘S saves it as a file, and you can drag it straight into another app. Esc
closes, and asks first if you would lose something; so does quitting Vlad.

What you cover is replaced by a solid colour in the image itself, so it cannot be recovered
from what you share. The original, uncovered, is still in your history: delete it there if
you need to.

## Find things on your Mac

Type two letters or more. **All** shows your copies first and the best of your Mac below;
the **Mac** filter shows the whole list, in groups. From the third letter it also looks
inside documents.

| With a result chosen | Key or gesture |
|---|---|
| Open | Enter, or click |
| Quick Look | Space bar |
| Show in the Finder | ⌘Enter |
| Copy the file | ⌘C |
| Copy its path | ⌘⌥C |
| Take it to another app | Drag it |
| All of the above | Right click |

Vlad keeps no index of its own: it asks Spotlight, so it stays light, and it shares its
limits. Hidden files, `/opt` (Homebrew), `/private` and the inside of apps are not there,
nor what you exclude from Spotlight. If recent files are missing, `mdutil -s /` tells how
the index is doing. macOS may ask before letting it see Desktop, Documents or Downloads.
What you search here is neither kept nor sent anywhere. The launcher keeps, on your Mac,
what you typed before opening something, and sends it out only if you choose the row that
searches the web or opens an address.

## Convert files

Drop one or more files on the island and choose a format. A card or a screenshot dragged out of
Vlad can be dropped there too, on **Drop to Convert**. Or right click a card and go to
**Convert to**. **History** lists what you have converted: click a row to see the file in the
Finder, or drag it out. The list, with the names and places of the files, stays on your Mac.

| From | To |
|---|---|
| PNG, JPG, HEIC, TIFF, GIF, BMP, WebP, AVIF, SVG, RAW, ICNS, ICO, PSD, TGA, EXR | PNG, JPG, HEIC, TIFF, GIF, BMP, PDF, ICNS, AVIF, JPEG 2000, PSD, ICO, TGA; several images into one PDF, or a PPTX with one per slide |
| TXT, Markdown, RTF, RTFD, DOC, DOCX, ODT, HTML, webarchive | Each other, and PDF in pages |
| PDF | TXT, PNG and JPG by page, DOCX and RTF (text only), PPTX (each page as an image); several into one |
| CSV, TSV, JSON | Each other, an HTML table, and XLSX |
| XLSX | CSV and JSON, one per sheet (data only) |
| PPTX | TXT and Markdown (text only) |
| Audio | M4A, WAV, AIFF, CAF |
| Video | MOV, MP4, M4V, and its sound |

What gets lost is written under each format. In DOC and DOCX, lists, links and tables end
up as plain text. The result stays next to the original, or in Downloads when it cannot be
written there, and nothing is ever overwritten. With `ffmpeg`, `pandoc` or LibreOffice
installed, their formats show up too: a lighter MP4 (HEVC), Opus, or a GIF as an MP4 with
`ffmpeg`. Vlad installs nothing. It all happens on your Mac.
Without LibreOffice, Word and PowerPoint files become an exact PDF through Pages and
Keynote, if you have them: Vlad opens a copy there, and closes it when done. The first time
macOS asks whether Vlad may control them.
A TIFF of several pages gives one image per page, in a folder, as a PDF does.

## Good to know

- **Your data** is in `~/Library/Application Support/Vlad/`, readable only by your user and
  **not encrypted**. The error log is `~/Library/Logs/Vlad.log` (64 KB at most). Nothing of
  yours leaves your Mac but what you choose to search, translate or open on the web.
- **Updates:** on opening and once a day, Vlad asks GitHub which is the last version. The
  question carries nothing about you or your copies; GitHub sees what any web server does,
  such as your IP address. In **Settings → General** you can turn it off. Nothing is
  installed until you click. Until Vlad is signed with an Apple account, macOS may ask
  again for Screen Recording after an update.
- **The text of your images** is read on your Mac and kept with the rest. In
  **Settings → History** you can turn it off, which also forgets what had been read.
- **Passwords** are skipped only when their app marks them as secret.
- **Ignored apps:** what counts is the app in front when something is copied. Copies made by
  an app in the background cannot be told apart.
- **Terminals** may run a text of several lines when you drop it, just as when you paste it.
- **Apps that only take files** refuse a dragged text: copy and paste it instead.
- **The glass** uses a macOS option Apple does not document, so a system update could
  change how it looks.
- This is an early version.

## Build

About three quarters of Vlad are [Blood](https://github.com/anomalyco/blood). The rest is
Objective-C, in `native/`, for the glass and everything specific to macOS, but for one file
of Swift that dictation needs. GitHub does not know Blood yet, so its language bar leaves it out. With Blood in `~/.blood` and the
Xcode tools:

```sh
sh tools/app.sh          # builds build/Vlad.app, signed ad hoc
sh tools/dmg.sh          # and the .dmg as well
blood check && blood test
sh tools/check.sh        # the native side, on a private pasteboard
```

To sign with your own identity: `VLAD_SIGN="Apple Development: …" sh tools/app.sh`. With the
ad hoc signature, macOS may ask for permissions again after each build.

The icon is ready in `tools/Vlad.icns`; after changing `tools/icon.m`, `sh tools/icon.sh`
draws it again. Read [`DESIGN.md`](DESIGN.md) before touching the interface.

| Variable for testing | Effect |
|---|---|
| `VLAD_HOME` | Another folder for the history |
| `VLAD_BOARD` | A private pasteboard with that name |
| `VLAD_FLOAT` | Starts floating |
| `VLAD_SHOTS` | Draws PNGs into that folder, without a window |
| `VLAD_UPDATE_FROM` | An address or `file://` folder with a `vlad.rb` and its `.dmg`, instead of GitHub. With `VLAD_HOME` and without this one it does not look for updates by itself |
| `VLAD_DOWNLOADS` | Another folder instead of Downloads for what is converted |

## License

[MIT](LICENSE). The names of most emoji are from Unicode: [its license](LICENSE-UNICODE).
