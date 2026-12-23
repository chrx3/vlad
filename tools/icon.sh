#!/bin/sh
# Draws tools/Vlad.icns again from tools/icon.m. "tools/app.sh" uses the one
# already there: this is only needed after changing the drawing.
set -eu
tools=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

clang -fobjc-arc -O2 -Wall "$tools/icon.m" -framework Foundation -framework CoreGraphics -framework ImageIO -o "$tmp/icon"
"$tmp/icon" "$tmp/Vlad.iconset"
iconutil -c icns "$tmp/Vlad.iconset" -o "$tools/Vlad.icns"
echo "$tools/Vlad.icns"
