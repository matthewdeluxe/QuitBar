#!/bin/zsh
# Builds QuitBar.app into ./build. Usage: ./build-app.sh [--install]
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/QuitBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/QuitBar "$APP/Contents/MacOS/QuitBar"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>QuitBar</string>
  <key>CFBundleDisplayName</key><string>QuitBar</string>
  <key>CFBundleIdentifier</key><string>io.github.matthewdeluxe.quitbar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>QuitBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
if [[ "${1:-}" == "--install" ]]; then
  pkill -x QuitBar 2>/dev/null || true
  rm -rf /Applications/QuitBar.app
  cp -R "$APP" /Applications/
  open /Applications/QuitBar.app
  echo "Installed to /Applications"
fi
