#!/usr/bin/env bash
# PetTimer.app を作成する（通知を使うには .app として起動する必要がある）
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP="build/PetTimer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/PetTimer "$APP/Contents/MacOS/PetTimer"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>PetTimer</string>
  <key>CFBundleDisplayName</key><string>PetTimer</string>
  <key>CFBundleIdentifier</key><string>local.pettimer.app</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ja</string></array>
  <key>CFBundleExecutable</key><string>PetTimer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null
echo "✅ $APP を作成しました"
echo "   起動: open $APP"
echo "   インストール: cp -R $APP /Applications/"
