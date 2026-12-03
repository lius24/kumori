#!/bin/zsh
# Installs dist/Orbit.app to ~/Applications/Orbit.app (replacing a previous Orbit install) and launches it.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="$HOME/Applications/Orbit.app"
[[ -d dist/Orbit.app ]] || { echo "run scripts/build-app.sh first"; exit 1; }
if pgrep -x Orbit >/dev/null; then osascript -e 'tell application id "local.orbit.app" to quit' || pkill -x Orbit; sleep 1; fi
mkdir -p "$HOME/Applications"
if [[ -d "$DEST" ]]; then
  /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$DEST/Contents/Info.plist" | grep -qx local.orbit.app \
    || { echo "refusing: $DEST is not Orbit"; exit 1; }
  rm -rf "$DEST"
fi
ditto dist/Orbit.app "$DEST"
open "$DEST"
echo "installed $DEST"
