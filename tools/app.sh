#!/bin/sh
# Builds build/Vlad.app: the program, its icon and its Info.plist, signed.
#
#   sh tools/app.sh
#   VLAD_SIGN="Apple Development: ..." sh tools/app.sh
#
# Without VLAD_SIGN it is signed ad hoc: another Mac asks before opening it. It
# installs nothing and opens nothing.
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
# The ear of dictation, apart: only Swift reaches it (see the file).
swiftc -parse-as-library -O -target arm64-apple-macos26.0 native/dictate.swift -o "$app/Contents/MacOS/vlad-ear"
# And the tongue of "Read the Screen", for the same reason.
swiftc -parse-as-library -O -target arm64-apple-macos26.0 native/translate.swift -o "$app/Contents/MacOS/vlad-tongue"
cp tools/Vlad.icns "$app/Contents/Resources/Vlad.icns"
cp -R sounds "$app/Contents/Resources/sounds"
cp LICENSE-UNICODE "$app/Contents/Resources/LICENSE-UNICODE"

# The glass Vlad is made of (NSGlassEffectView) starts with macOS 26.
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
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
    <key>NSDesktopFolderUsageDescription</key><string>To save the images you copy, show what you search for and convert files on your Desktop.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>To save the images you copy, show what you search for and convert files in Documents.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>To save the images you copy, show what you search for and convert files in Downloads.</string>
    <key>NSMicrophoneUsageDescription</key><string>To write what you say, when you dictate. The sound is not kept.</string>
    <key>NSCalendarsFullAccessUsageDescription</key><string>To show your next meeting and what you have today and tomorrow, when you ask for your schedule.</string>
    <key>NSAppleEventsUsageDescription</key><string>To convert Word and PowerPoint files to PDF with Pages and Keynote, to switch light and dark, and to restart, shut down or log out, when you choose that.</string>
</dict>
</plist>
PLIST

# The same questions in each language of the system. They are macOS's own, so
# they follow the language of the Mac and not the one chosen in Vlad.
for lang in en es; do mkdir "$app/Contents/Resources/$lang.lproj"; done
cat > "$app/Contents/Resources/en.lproj/InfoPlist.strings" <<STRINGS
"NSDesktopFolderUsageDescription" = "To save the images you copy, show what you search for and convert files on your Desktop.";
"NSDocumentsFolderUsageDescription" = "To save the images you copy, show what you search for and convert files in Documents.";
"NSDownloadsFolderUsageDescription" = "To save the images you copy, show what you search for and convert files in Downloads.";
"NSMicrophoneUsageDescription" = "To write what you say, when you dictate. The sound is not kept.";
"NSCalendarsFullAccessUsageDescription" = "To show your next meeting and what you have today and tomorrow, when you ask for your schedule.";
"NSAppleEventsUsageDescription" = "To convert Word and PowerPoint files to PDF with Pages and Keynote, to switch light and dark, and to restart, shut down or log out, when you choose that.";
STRINGS
cat > "$app/Contents/Resources/es.lproj/InfoPlist.strings" <<STRINGS
"NSDesktopFolderUsageDescription" = "Para guardar las imágenes que copias, mostrar lo que buscas y convertir archivos en el Escritorio.";
"NSDocumentsFolderUsageDescription" = "Para guardar las imágenes que copias, mostrar lo que buscas y convertir archivos en Documentos.";
"NSDownloadsFolderUsageDescription" = "Para guardar las imágenes que copias, mostrar lo que buscas y convertir archivos en Descargas.";
"NSMicrophoneUsageDescription" = "Para escribir lo que dices, cuando dictas. El sonido no se guarda.";
"NSCalendarsFullAccessUsageDescription" = "Para mostrar tu próxima reunión y lo que tienes hoy y mañana, cuando pides tu agenda.";
"NSAppleEventsUsageDescription" = "Para convertir archivos de Word y PowerPoint a PDF con Pages y Keynote, cambiar entre modo claro y oscuro, y reiniciar, apagar o cerrar sesión, cuando tú lo eliges.";
STRINGS

codesign --force --sign "${VLAD_SIGN:--}" --identifier com.chrsx3.vlad.ear "$app/Contents/MacOS/vlad-ear"
codesign --force --sign "${VLAD_SIGN:--}" --identifier com.chrsx3.vlad.tongue "$app/Contents/MacOS/vlad-tongue"
codesign --force --sign "${VLAD_SIGN:--}" "$app"

plutil -lint "$app/Contents/Info.plist" "$app/Contents/Resources/en.lproj/InfoPlist.strings" \
    "$app/Contents/Resources/es.lproj/InfoPlist.strings"
codesign --verify --deep --strict "$app"
echo "$app $version, $(du -sh "$app" | cut -f1 | tr -d ' ')"
