#!/bin/sh
# Builds build/Vlad.app: the program, its icon and its Info.plist, signed.
#
#   sh tools/app.sh
#   VLAD_SIGN="Apple Development: ..." sh tools/app.sh
#
# Without VLAD_SIGN it is signed ad hoc, good for this Mac only. It installs
# nothing and opens nothing.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
app=build/Vlad.app

blood=$(command -v blood || echo "$HOME/.blood/bin/blood")
version=$(sed -n 's/^ *version: *"\([^"]*\)".*/\1/p' package.blood | head -n 1)
if [ -z "$version" ]; then
    echo "app.sh: no version in package.blood" >&2
    exit 1
fi
[ -f tools/Vlad.icns ] || sh tools/icon.sh

"$blood" build vlad.main --release -o build/vlad

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp build/vlad "$app/Contents/MacOS/Vlad"
cp tools/Vlad.icns "$app/Contents/Resources/Vlad.icns"

# The glass Vlad is made of (NSGlassEffectView) starts with macOS 26.
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>es</string>
    <key>CFBundleLocalizations</key><array><string>es</string></array>
    <key>CFBundleExecutable</key><string>Vlad</string>
    <key>CFBundleIconFile</key><string>Vlad</string>
    <key>CFBundleIdentifier</key><string>com.chrsx3.vlad</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Vlad</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSDesktopFolderUsageDescription</key><string>Para guardar en el historial las imágenes que copias desde el Escritorio y convertir archivos que están ahí.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>Para guardar en el historial las imágenes que copias desde Documentos y convertir archivos que están ahí.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>Para guardar en el historial las imágenes que copias desde Descargas y convertir archivos que están ahí.</string>
</dict>
</plist>
PLIST

codesign --force --sign "${VLAD_SIGN:--}" "$app"

plutil -lint "$app/Contents/Info.plist"
codesign --verify --deep --strict "$app"
echo "$app $version, $(du -sh "$app" | cut -f1 | tr -d ' ')"
