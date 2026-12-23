#!/bin/sh
# Checks the native side of the history (ignored apps, broken images, many
# copies at once…) with a private pasteboard and a temporary folder, and the
# window of the settings without ever showing it.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'chmod -R u+w "$work"; rm -rf "$work"' EXIT
clang -fobjc-arc -Inative tools/check_clips.m native/*.m -o "$work/check" \
    -framework AppKit -framework QuartzCore -framework CoreText -framework ImageIO \
    -framework UniformTypeIdentifiers -framework ServiceManagement -framework Vision
VLAD_HOME="$work/history" VLAD_BOARD="vlad-check-$$" "$work/check"
clang -fobjc-arc -Inative tools/check_sheet.m native/*.m -o "$work/sheet" \
    -framework AppKit -framework QuartzCore -framework CoreText -framework ImageIO \
    -framework UniformTypeIdentifiers -framework ServiceManagement -framework Vision
"$work/sheet"
