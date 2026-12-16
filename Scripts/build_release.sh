#!/bin/zsh
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)
APP_NAME="CodexPeek"
DIST_DIR="$ROOT_DIR/dist"
APP_PATH="$ROOT_DIR/.build/${APP_NAME}.app"
STAGING_DIR="$ROOT_DIR/.build/dmg-staging"

cd "$ROOT_DIR"
swift run CodexPeek --self-test
"$ROOT_DIR/Scripts/build_app.sh"

rm -rf "$DIST_DIR" "$STAGING_DIR"
mkdir -p "$DIST_DIR" "$STAGING_DIR"

ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$DIST_DIR/${APP_NAME}.zip"

ditto "$APP_PATH" "$STAGING_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DIST_DIR/${APP_NAME}.dmg" >/dev/null

echo "Built $DIST_DIR/${APP_NAME}.zip and $DIST_DIR/${APP_NAME}.dmg"
