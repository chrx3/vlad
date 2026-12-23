#!/bin/sh
# Checks the native side of the history (ignored apps, broken images, many
# copies at once…) with a private pasteboard and a temporary folder.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'chmod -R u+w "$work"; rm -rf "$work"' EXIT
clang -fobjc-arc -Inative tools/check_clips.m native/*.m -o "$work/check" \
    -framework AppKit -framework QuartzCore -framework CoreText -framework ImageIO \
    -framework UniformTypeIdentifiers -framework ServiceManagement -framework Vision
VLAD_HOME="$work/history" VLAD_BOARD="vlad-check-$$" "$work/check"
