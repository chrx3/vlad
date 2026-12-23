#!/bin/sh
# Checks the native side: the history (ignored apps, broken images, many copies
# at once…) with a private pasteboard and a temporary folder, and the search of
# the Mac against the index of the system.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'chmod -R u+w "$work"; rm -rf "$work"' EXIT
frameworks="-framework AppKit -framework QuartzCore -framework CoreText -framework ImageIO
    -framework UniformTypeIdentifiers -framework ServiceManagement -framework Vision
    -framework CoreServices -framework Quartz"
clang -fobjc-arc -Inative tools/check_clips.m native/*.m -o "$work/check" $frameworks
VLAD_HOME="$work/history" VLAD_BOARD="vlad-check-$$" "$work/check"
clang -fobjc-arc -Inative tools/check_search.m native/*.m -o "$work/search" $frameworks
"$work/search"
