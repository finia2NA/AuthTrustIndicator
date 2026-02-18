#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="AuthTrustIndicator"
APP_PATH="$ROOT_DIR/dist/$APP_NAME.app"
ZIP_PATH="$ROOT_DIR/dist/$APP_NAME-notarization.zip"

SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
NOTARY_KEYCHAIN_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-}"

if [[ -z "$SIGNING_IDENTITY" ]]; then
  echo "SIGNING_IDENTITY is required." >&2
  echo "Expected format: Developer ID Application: Example, Inc. (TEAMID)" >&2
  exit 1
fi

if [[ "$SIGNING_IDENTITY" != Developer\ ID\ Application:* ]]; then
  echo "SIGNING_IDENTITY must be a Developer ID Application certificate for distribution." >&2
  echo "Provided: $SIGNING_IDENTITY" >&2
  exit 1
fi

if [[ -z "$NOTARY_KEYCHAIN_PROFILE" ]]; then
  echo "NOTARY_KEYCHAIN_PROFILE is required." >&2
  echo "Create one first with xcrun notarytool store-credentials." >&2
  exit 1
fi

if ! command -v xcrun >/dev/null 2>&1; then
  echo "xcrun is required for notarization." >&2
  exit 1
fi

SIGNING_IDENTITY="$SIGNING_IDENTITY" "$ROOT_DIR/scripts/build_app.sh" release

rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "Submitting for notarization..."
xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait

echo "Stapling notarization ticket..."
xcrun stapler staple "$APP_PATH"

xcrun stapler validate "$APP_PATH"
spctl -a -vv "$APP_PATH"

echo "Notarized app ready: $APP_PATH"
