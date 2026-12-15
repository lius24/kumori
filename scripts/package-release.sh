#!/bin/zsh
# Builds a universal (Apple silicon + Intel) Kumori.app and packs it for a GitHub Release:
#   dist/release/Kumori-<version>.dmg   drag-to-Applications disk image (what people download)
#   dist/release/Kumori-<version>.zip   the bare app, for scripts / a future Homebrew cask
#   dist/release/SHA256SUMS.txt
# The app is signed with the self-signed "Orbit Local Signing" certificate (see make-signing-cert.sh), not a
# Developer ID, and is not notarized, so macOS blocks the first open: see "Install" in README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Packaging/Info.plist)
OUT=dist/release
NAME="Kumori-$VERSION"

UNIVERSAL=1 scripts/build-app.sh
lipo -info dist/Kumori.app/Contents/MacOS/Kumori
codesign --verify --deep --strict dist/Kumori.app

rm -rf "$OUT"; mkdir -p "$OUT"
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
ditto dist/Kumori.app "$STAGE/Kumori.app"
ln -s /Applications "$STAGE/Applications"
cp Packaging/first-open.txt "$STAGE/If Kumori won't open - 打不开时看这里.txt"
hdiutil create -quiet -volname "Kumori $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT/$NAME.dmg"
ditto -c -k --keepParent dist/Kumori.app "$OUT/$NAME.zip"
(cd "$OUT" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt && cat SHA256SUMS.txt)
echo "packed $PWD/$OUT"
