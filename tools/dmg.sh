#!/bin/sh
# Builds build/Vlad_<version>_arm64.dmg: the app and a link to Applications, to
# drag one onto the other. It builds the app first.
#
#   sh tools/dmg.sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
sh tools/app.sh

version=$(sed -n 's/^ *version: *"\([^"]*\)".*/\1/p' package.blood | head -n 1)
dmg="build/Vlad_${version}_arm64.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

ditto build/Vlad.app "$stage/Vlad.app"
ln -s /Applications "$stage/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname "Vlad $version" -srcfolder "$stage" -fs HFS+ -format UDZO "$dmg"
hdiutil verify -quiet "$dmg"
shasum -a 256 "$dmg"
