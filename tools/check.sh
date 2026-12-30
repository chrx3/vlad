#!/bin/sh
# Checks the native side: the history (ignored apps, broken images, many copies
# at once…) with a private pasteboard and a temporary folder, the pace of the
# drawing with a clear panel of two points, the window of the
# settings without ever showing it, the editor of images the same way, the search
# of the Mac against the index of the system, reading the screen over pictures made
# there, what is read in the images, what improves an image or converts a file, and
# how a newer version takes the place of this one.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
cleanup() {
    for disk in "$work"/convert/lleno "$work"/convert/tarjeta; do
        hdiutil detach -quiet -force "$disk" 2>/dev/null || :
    done
    chmod -R u+w "$work"
    rm -rf "$work"
}
trap cleanup EXIT
frameworks="-framework AppKit -framework QuartzCore -framework CoreText -framework ImageIO
    -framework UniformTypeIdentifiers -framework ServiceManagement -framework Vision
    -framework PDFKit -framework AVFoundation -framework CoreMedia -framework CoreVideo
    -framework CoreServices -framework Quartz -framework QuickLookThumbnailing -framework Carbon
    -framework NaturalLanguage -framework Security -framework CoreAudio
    -framework AudioToolbox -framework IOKit -framework EventKit -lz"
clang -fobjc-arc -Inative tools/check_clips.m native/*.m -o "$work/check" $frameworks
VLAD_HOME="$work/history" VLAD_BOARD="vlad-check-$$" "$work/check"
clang -fobjc-arc -Inative tools/check_beat.m native/*.m -o "$work/beat" $frameworks
"$work/beat"
clang -fobjc-arc -Inative tools/check_sheet.m native/*.m -o "$work/sheet" $frameworks
"$work/sheet"
clang -fobjc-arc -Inative tools/check_mark.m native/*.m -o "$work/mark" $frameworks -framework Metal
VLAD_HOME="$work/marks" VLAD_BOARD="vlad-mark-$$" "$work/mark"
clang -fobjc-arc -Inative tools/check_search.m native/*.m -o "$work/search" $frameworks
"$work/search"
# The windows and the menus of other apps: made up, nothing of them is read.
clang -fobjc-arc -Inative tools/check_reach.m native/*.m -o "$work/reach" $frameworks
"$work/reach"
# The shortcuts of the Shortcuts app: scripts of its own in place of the tool.
clang -fobjc-arc -Inative tools/check_recipe.m native/*.m -o "$work/recipe" $frameworks
"$work/recipe"
# Moving windows: the arithmetic, and only windows of its own.
clang -fobjc-arc -Inative tools/check_place.m native/*.m -o "$work/place" $frameworks
"$work/place"
# The parts of a window, for a picture of one: one drawn there, and no picture.
clang -fobjc-arc -Inative tools/check_parts.m native/*.m -o "$work/parts" $frameworks -framework Metal
"$work/parts"
# A page longer than the screen, made there: nothing is taken nor scrolled here.
clang -fobjc-arc -Inative tools/check_long.m native/*.m -o "$work/long" $frameworks -framework Metal
VLAD_HOME="$work/longer" VLAD_BOARD="vlad-check-long-$$" "$work/long"
# Quitting apps: made up ones, and two tiny ones of its own.
clang -fobjc-arc -Inative tools/check_quit.m native/*.m -o "$work/quit" $frameworks
mkdir "$work/quitting"
VLAD_WORK="$work/quitting" "$work/quit"
# The processes: only children of its own are ever signaled.
clang -fobjc-arc -Inative tools/check_process.m native/*.m -o "$work/process" $frameworks
"$work/process"
# What wakes the timers: once for what is armed, and again after sleep.
clang -fobjc-arc -Inative tools/check_timer.m native/*.m -o "$work/timer" $frameworks
"$work/timer"
# The calendar: events and a permission of its own, never those of this Mac.
clang -fobjc-arc -Inative tools/check_meeting.m native/*.m -o "$work/meeting" $frameworks
"$work/meeting"
# Uninstalling: a home, apps and a Trash of its own, never those of this Mac.
clang -fobjc-arc -Inative tools/check_uninstall.m native/*.m -o "$work/uninstall" $frameworks
mkdir "$work/uninstalling"
VLAD_WORK="$work/uninstalling" "$work/uninstall"
# Dictation: a voice made there goes in and its words come out. It never listens.
clang -fobjc-arc -Inative tools/check_dictate.m native/*.m -o "$work/dictate" $frameworks
swiftc -parse-as-library -O -target arm64-apple-macos26.0 native/dictate.swift -o "$work/vlad-ear"
VLAD_EAR="$work/vlad-ear" "$work/dictate"
# What improves an image, by itself and from the menu of a card.
clang -fobjc-arc -Inative tools/check_polish.m native/*.m -o "$work/polish" $frameworks
mkdir "$work/polished"
VLAD_HOME="$work/polished/history" VLAD_WORK="$work/polished" VLAD_BOARD="vlad-check-polish-$$" "$work/polish"
# Holding on a subject of a picture: pictures made there, nothing shown or opened.
# With VLAD_SHOTS set it also draws PNGs into that folder.
clang -fobjc-arc -Inative tools/check_lift.m native/*.m -o "$work/lift" $frameworks -framework Metal
mkdir "$work/lifted"
VLAD_HOME="$work/lifted/history" VLAD_WORK="$work/lifted" VLAD_BOARD="vlad-check-lift-$$" "$work/lift"
# With VLAD_SHOTS set, reading the screen also draws PNGs into that folder.
clang -fobjc-arc -Inative tools/check_circle.m native/*.m -o "$work/check_circle" $frameworks
swiftc -parse-as-library -O -target arm64-apple-macos26.0 native/translate.swift -o "$work/vlad-tongue"
VLAD_TONGUE="$work/vlad-tongue" VLAD_HOME="$work/circle" VLAD_BOARD="vlad-circle-$$" "$work/check_circle"
# Small apps of its own in that folder: nothing is asked of the network.
clang -fobjc-arc -Inative tools/check_update.m native/*.m -o "$work/check_update" $frameworks -framework Metal
mkdir "$work/update"
VLAD_WORK="$work/update" "$work/check_update"
# Slow to start: the system readies the model of every new build.
clang -fobjc-arc -Inative tools/check_read.m native/*.m -o "$work/read" $frameworks
"$work/read"
# The converter, on files of its own; a tiny disk image is filled and let go.
clang -fobjc-arc -Inative tools/check_convert.m native/*.m -o "$work/check-convert" $frameworks
mkdir "$work/convert"
VLAD_WORK="$work/convert" VLAD_DOWNLOADS="$work/convert/Descargas" "$work/check-convert"
