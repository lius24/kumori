#!/bin/zsh
# Builds dist/Kumori.app from the current sources, installs it to ~/Applications/Kumori.app (replacing a previous
# Kumori install) and launches it. Always builds first: installing a stale dist/ once shipped an old build.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="$HOME/Applications/Kumori.app"
scripts/build-app.sh
if pgrep -x Kumori >/dev/null; then osascript -e 'tell application id "local.kumori.app" to quit' || pkill -x Kumori; sleep 1; fi
# Kumori was called Orbit until 2026-12-07. Two copies would both answer every Shift-drag, so quit the old one.
# Its app bundle is left where it is; delete ~/Applications/Orbit.app yourself once Kumori works.
if pgrep -x Orbit >/dev/null; then osascript -e 'tell application id "local.orbit.app" to quit' || pkill -x Orbit; sleep 1; fi
mkdir -p "$HOME/Applications"
if [[ -d "$DEST" ]]; then
  /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$DEST/Contents/Info.plist" | grep -qx local.kumori.app \
    || { echo "refusing: $DEST is not Kumori"; exit 1; }
  rm -rf "$DEST"
fi
ditto dist/Kumori.app "$DEST"
open "$DEST"
echo "installed $DEST"
