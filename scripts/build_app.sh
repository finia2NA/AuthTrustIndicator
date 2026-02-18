#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="AuthTrustIndicator"
BUNDLE_ID="com.authtrustindicator.app"
CONFIGURATION="${1:-debug}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:--}"

BIN_DIR="$(cd "$ROOT_DIR" && swift build -c "$CONFIGURATION" --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Expected executable not found at: $BIN_PATH" >&2
  exit 1
fi

APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMultipleInstancesProhibited</key>
  <true/>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
PLIST

if command -v codesign >/dev/null 2>&1; then
  if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "Signing with ad-hoc identity (-)."
    echo "For Apple Developer signing, set SIGNING_IDENTITY to your Developer ID Application certificate."
    codesign --force --deep --sign - "$APP_DIR"
  else
    echo "Signing with identity: $SIGNING_IDENTITY"
    codesign --force --deep --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP_DIR"
  fi

  codesign --verify --deep --strict "$APP_DIR"
fi

echo "Built app bundle: $APP_DIR"
if command -v codesign >/dev/null 2>&1; then
  echo "Signature summary:"
  codesign -dv --verbose=2 "$APP_DIR" 2>&1 | grep -E "Identifier=|TeamIdentifier=|Authority="
fi
