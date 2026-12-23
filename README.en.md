<p align="center">
  <img src="docs/assets/cover.png" alt="Vlad open under the notch, with copied texts and images in a mosaic" width="860">
</p>

<p align="center">
  <a href="https://github.com/chrx3/vlad/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/chrx3/vlad?label=release&color=b3161f"></a>
  <img alt="macOS 26 or later, Apple Silicon" src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-1f2a37">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-1f2a37"></a>
</p>

<p align="center"><a href="README.md">Español</a> · <b>English</b></p>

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

It needs **macOS 26 or later** on **Apple Silicon**. There is no Windows version. The
interface is in Spanish only.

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

Vlad does not show in the Dock: look for it at the top edge of the screen.

## Good to know

- **Your data** is in `~/Library/Application Support/Vlad/`, readable only by your user and
  **not encrypted**. Nothing leaves your Mac.
- **Passwords** are skipped only when their app marks them as secret.
- **Terminals** may run a text of several lines when you drop it, just as when you paste it.
- **The glass** uses a macOS option Apple does not document, so a system update could
  change how it looks.
- This is an early version.

The full list of shortcuts is in the [Spanish README](README.md#atajos).

## Build

Vlad is written in [Blood](https://github.com/anomalyco/blood), with Objective-C in
`native/` for the glass and everything specific to macOS. With Blood in `~/.blood` and the
Xcode tools:

```sh
sh tools/app.sh          # builds build/Vlad.app, signed ad hoc
sh tools/dmg.sh          # and the .dmg as well
blood check && blood test
sh tools/check.sh        # the native side, on a private pasteboard
```

## License

[MIT](LICENSE)
