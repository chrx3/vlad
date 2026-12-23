#!/bin/sh
# Redraws the window of the disk image: tools/dmg/back.tiff and tools/dmg/DS_Store.
# Only needed when the picture or the places of the icons change. Finder does the
# arranging, so macOS asks once for permission to control it.
set -eu
cd "$(dirname "$0")/../.."

app=build/Vlad.app
[ -d "$app" ] || { echo "run tools/app.sh first" >&2; exit 1; }
[ ! -e /Volumes/Vlad ] || { echo "eject the disk called Vlad first" >&2; exit 1; }

work=$(mktemp -d)
trap 'hdiutil detach -quiet /Volumes/Vlad 2>/dev/null || true; rm -rf "$work"' EXIT

clang -fobjc-arc tools/dmg/back.m -framework AppKit -o "$work/back"
"$work/back" tools/dmg/back.tiff

mkdir -p "$work/disk/.background"
ditto "$app" "$work/disk/Vlad.app"
ln -s /Applications "$work/disk/Applications"
cp tools/dmg/back.tiff "$work/disk/.background/back.tiff"
hdiutil create -quiet -volname Vlad -srcfolder "$work/disk" -fs HFS+ -format UDRW "$work/disk.dmg"
hdiutil attach -quiet -noautoopen "$work/disk.dmg"

# Finder takes a moment to notice a new disk.
i=0
until osascript -e 'tell application "Finder" to get disk "Vlad"' >/dev/null 2>&1; do
    i=$((i + 1))
    [ $i -lt 40 ] || { echo "Finder does not see the disk" >&2; exit 1; }
    sleep 0.5
done
osascript <<'EOF'
tell application "Finder"
    tell disk "Vlad"
        open
        set w to container window
        set current view of w to icon view
        set toolbar visible of w to false
        set statusbar visible of w to false
        set bounds of w to {240, 160, 900, 612}
        set o to icon view options of w
        set arrangement of o to not arranged
        set icon size of o to 112
        set text size of o to 13
        set background picture of o to file ".background:back.tiff"
        set position of item "Vlad.app" of w to {170, 186}
        set position of item "Applications" of w to {490, 186}
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF

i=0
while [ ! -s /Volumes/Vlad/.DS_Store ] && [ $i -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
sync
cp /Volumes/Vlad/.DS_Store tools/dmg/DS_Store
echo "tools/dmg: redrawn"
