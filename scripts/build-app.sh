#!/bin/zsh
# Builds dist/Kumori.app. Signs with "Orbit Local Signing" if present (see make-signing-cert.sh), else ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
APP=dist/Kumori.app

if [[ ! -f Packaging/Kumori.icns ]]; then
  TMP=$(mktemp -d)
  swift scripts/make-icon.swift "$TMP/Kumori.iconset"
  iconutil -c icns "$TMP/Kumori.iconset" -o Packaging/Kumori.icns
  rm -rf "$TMP"
fi

# UNIVERSAL=1 builds one binary for both Apple silicon and Intel (used by package-release.sh).
ARCH_FLAGS=()
[[ "${UNIVERSAL:-0}" == 1 ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)
swift build -c release --product Kumori "${ARCH_FLAGS[@]}"
BIN="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)/Kumori"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM's default build system records the deployment target as the binary's SDK version (minos 15.0 → sdk
# 15.0), so macOS 26+ would run Kumori in its "linked against macOS 15" compatibility mode and skip the current
# system look. Record the SDK it was really built with, as the linker normally does. The app is re-signed below.
MINOS=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Packaging/Info.plist)
SDK=$(xcrun --sdk macosx --show-sdk-version)
vtool -set-build-version macos "$MINOS" "$SDK" -replace -output "$APP/Contents/MacOS/Kumori" "$BIN"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp Packaging/Kumori.icns "$APP/Contents/Resources/Kumori.icns"
# Declares the app's languages (en, zh-Hans, zh-Hant) and translates Info.plist text; see Sources/KumoriCore/Language.swift.
cp -R Packaging/*.lproj "$APP/Contents/Resources/"

HASH=$(security find-certificate -c "Orbit Local Signing" -Z 2>/dev/null | awk '/SHA-1 hash:/ {print $3; exit}' || true)
if [[ -n "${HASH:-}" ]]; then
  codesign --force --deep --timestamp=none -s "$HASH" "$APP"
  echo "signed with Orbit Local Signing ($HASH)"
else
  codesign --force --deep -s - "$APP"
  echo "WARNING: 'Orbit Local Signing' not found — ad-hoc signed; macOS permissions will reset on every rebuild."
fi
echo "built $ROOT/$APP"
