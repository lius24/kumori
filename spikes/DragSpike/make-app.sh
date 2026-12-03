#!/bin/zsh
# Throwaway spike: build and wrap into DragSpike.app (ad-hoc signed)
set -euo pipefail
cd "$(dirname "$0")"
swift build -c debug 2>&1 | tail -3
APP=DragSpike.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS
cp "$(swift build --show-bin-path)/DragSpike" $APP/Contents/MacOS/DragSpike
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.orbit.dragspike</string>
<key>CFBundleName</key><string>DragSpike</string>
<key>CFBundleExecutable</key><string>DragSpike</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - $APP
echo "built $APP"
