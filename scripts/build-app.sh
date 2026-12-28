#!/usr/bin/env bash
# Builds dist/Claude Usage.app (release, ad-hoc signed, Sparkle embedded).
#
#   scripts/build-app.sh               build for this Mac
#   scripts/build-app.sh --install     build, replace /Applications/Claude Usage.app, relaunch
#   scripts/build-app.sh --release     universal build (Apple Silicon + Intel) and dist/Claude-Usage-<version>.zip
#
# VERSION (env) overrides the VERSION file; CI passes the tag. Needs Xcode for SwiftUI's macro plugins.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

MODE="${1:-}"
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
VERSION="${VERSION#v}"
IFS=. read -r MAJ MIN PAT <<< "$VERSION"
BUILD=$(( ${MAJ:-0} * 10000 + ${MIN:-0} * 100 + ${PAT:-0} ))   # monotonic, what Sparkle compares
FEED_URL="https://github.com/abidino/claude-usage/releases/latest/download/appcast.xml"
PUBLIC_ED_KEY="9c3Ahobu7jS0IIUZ/eqxOi0zYn8UeVEsKWc/1VrkGVs="

ARCH_FLAGS=()
if [[ "$MODE" == "--release" ]]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi
swift build -c release "${ARCH_FLAGS[@]}"
BIN_DIR="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)"

APP="dist/Claude Usage.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/ClaudeUsage" "$APP/Contents/MacOS/ClaudeUsage"
strip -x "$APP/Contents/MacOS/ClaudeUsage"
SPARKLE="$(find .build/artifacts -path '*Sparkle.xcframework/macos-*/Sparkle.framework' -maxdepth 6 | head -1)"
ditto "$SPARKLE" "$APP/Contents/Frameworks/Sparkle.framework"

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
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>SUFeedURL</key><string>${FEED_URL}</string>
  <key>SUPublicEDKey</key><string>${PUBLIC_ED_KEY}</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUScheduledCheckInterval</key><integer>86400</integer>
</dict></plist>
PLIST

# Ad-hoc signature, inside out: Sparkle's helpers, the framework, then the app.
codesign --force --sign - --deep "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - "$APP"
echo "built: $APP v${VERSION} (${BUILD}) $(du -sh "$APP" | cut -f1)"

if [[ "$MODE" == "--release" ]]; then
  ZIP="dist/Claude-Usage-${VERSION}.zip"
  rm -f "$ZIP"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
  echo "zip: $ZIP $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
fi

if [[ "$MODE" == "--install" ]]; then
  pkill -f "/Contents/MacOS/ClaudeUsage" || true
  sleep 1
  rm -rf "/Applications/Claude Usage.app"
  mv "$APP" /Applications/
  open "/Applications/Claude Usage.app"
  echo "installed: /Applications/Claude Usage.app"
fi
