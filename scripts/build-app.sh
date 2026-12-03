#!/bin/zsh
# Builds dist/Orbit.app. Signs with "Orbit Local Signing" if present (see make-signing-cert.sh), else ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
APP=dist/Orbit.app

if [[ ! -f Packaging/Orbit.icns ]]; then
  TMP=$(mktemp -d)
  swift scripts/make-icon.swift "$TMP/Orbit.iconset"
  iconutil -c icns "$TMP/Orbit.iconset" -o Packaging/Orbit.icns
  rm -rf "$TMP"
fi

swift build -c release --product Orbit
BIN="$(swift build -c release --show-bin-path)/Orbit"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Orbit"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp Packaging/Orbit.icns "$APP/Contents/Resources/Orbit.icns"

HASH=$(security find-certificate -c "Orbit Local Signing" -Z 2>/dev/null | awk '/SHA-1 hash:/ {print $3; exit}' || true)
if [[ -n "${HASH:-}" ]]; then
  codesign --force --deep --timestamp=none -s "$HASH" "$APP"
  echo "signed with Orbit Local Signing ($HASH)"
else
  codesign --force --deep -s - "$APP"
  echo "WARNING: 'Orbit Local Signing' not found — ad-hoc signed; macOS permissions will reset on every rebuild."
fi
echo "built $ROOT/$APP"
