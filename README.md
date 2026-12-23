<p align="center">
  <img src="docs/assets/cover.png" alt="Vlad open under the notch, with copied texts and images in a mosaic" width="860">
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

## What it does

- **Unlimited history** of texts, images, links, colours and files, in a mosaic.
- **All from the keyboard:** Control + Option + V, type to search, Enter to copy.
- **Drag a card** into another app, the Finder or a terminal.
- **Preview** with the space bar, and copy the text inside an image.
- **Pin** what you use all the time and **undo** a deletion.
- **Private:** everything stays on your Mac. What password managers mark as secret is not
  kept, and you can ignore any app.
- **Light:** 3 MB, and next to no processor use at rest.

| Floating | Preview |
|---|---|
| ![Vlad as a floating panel](docs/assets/flotante.png) | ![A copied image, enlarged](docs/assets/vista.png) |

## Install

It needs **macOS 26 or later** on **Apple Silicon**. There is no Windows version.
The interface of 0.1.0 is in Spanish; English comes with the next release.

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
**Abrir al iniciar sesión** (open at login) in its settings; it comes turned off.

## Shortcuts

| Action | How |
|---|---|
| Open or close | Control + Option + V (⌃⌥V), or click the island |
| Copy again | Click a card |
| Delete a copy | ✕, when the pointer is over it; you have 6 s to undo |
| Pin or unpin | The pin, when the pointer is over it, or right click |
| Stop keeping what an app copies | Right click one of its cards; undone in the settings |
| Resize the panel | Drag its corners or edges |
| See a whole copy | Right click, first entries of the menu |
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
| Pin or unpin the chosen one | ⌘P |
| Undo a deletion | ⌘Z |
| Change the filter | Tab and ⇧Tab |
| Settings | ⌘, |
| Size | ⌘+, ⌘- and ⌘0 |
| One step back, or close | Esc |
| Close the panel (Vlad stays open) | ⌘W or ⌘Q |

## Good to know

- **Your data** is in `~/Library/Application Support/Vlad/`, readable only by your user and
  **not encrypted**. The error log is `~/Library/Logs/Vlad.log` (64 KB at most). Nothing
  leaves your Mac.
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
Objective-C, in `native/`, for the glass and everything specific to macOS. GitHub does not
know Blood yet, so its language bar leaves it out. With Blood in `~/.blood` and the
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

## License

[MIT](LICENSE)
