#!/usr/bin/env bash
# Builds dist/Claude Usage.app (release, ad-hoc signed). Needs Xcode (for the SwiftUI macro plugins).
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release
APP="dist/Claude Usage.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ClaudeUsage "$APP/Contents/MacOS/ClaudeUsage"
strip -x "$APP/Contents/MacOS/ClaudeUsage"
ICONSET="$(mktemp -d)/AppIcon.iconset"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.abidino.claude-usage</string>
  <key>CFBundleName</key><string>Claude Usage</string>
  <key>CFBundleDisplayName</key><string>Claude Usage</string>
  <key>CFBundleExecutable</key><string>ClaudeUsage</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "built: $APP ($(du -sh "$APP" | cut -f1))"

# --install: replace /Applications/Claude Usage.app and relaunch it.
if [[ "${1:-}" == "--install" ]]; then
  pkill -f "/Contents/MacOS/ClaudeUsage" || true
  sleep 1
  rm -rf "/Applications/Claude Usage.app"
  mv "$APP" /Applications/
  open "/Applications/Claude Usage.app"
  echo "installed: /Applications/Claude Usage.app"
fi
