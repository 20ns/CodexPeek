#!/bin/zsh
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)
APP_NAME="FuelPeek"
APP_DIR="$ROOT_DIR/.build/${APP_NAME}.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"
MASTER_ICON_PNG="$ROOT_DIR/.build/AppIcon-1024.png"

for tool in swift sips iconutil codesign; do
  command -v "$tool" >/dev/null || {
    echo "Missing required tool: $tool" >&2
    exit 1
  }
done

cd "$ROOT_DIR"
# Universal, so the same download runs on Apple Silicon and Intel Macs.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BUILD_DIR=$(swift build -c release "${ARCHS[@]}" --show-bin-path)

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/AppResources/Info.plist" "$CONTENTS_DIR/Info.plist"

rm -rf "$ICONSET_DIR" "$MASTER_ICON_PNG"
mkdir -p "$ICONSET_DIR"
# Render with AppKit, not qlmanage: Quick Look fills the transparent corners around the tile with white.
cat > "$ROOT_DIR/.build/render_icon.swift" <<'SWIFT'
import AppKit
let args = CommandLine.arguments
guard let image = NSImage(contentsOfFile: args[1]),
      let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
SWIFT
if ! swift "$ROOT_DIR/.build/render_icon.swift" "$ROOT_DIR/AppResources/AppLogo.svg" "$MASTER_ICON_PNG"; then
  echo "Failed to generate app icon from AppLogo.svg" >&2
  exit 1
fi

sips -z 16 16     "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
sips -z 32 32     "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
sips -z 64 64     "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -z 256 256   "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -z 512 512   "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$MASTER_ICON_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
cp "$MASTER_ICON_PNG" "$ICONSET_DIR/icon_512x512@2x.png"

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
if [[ ! -f "$RESOURCES_DIR/AppIcon.icns" ]]; then
  echo "Failed to generate AppIcon.icns" >&2
  exit 1
fi

chmod +x "$MACOS_DIR/$APP_NAME"

# Ad-hoc sign the whole bundle. Without a sealed signature, a downloaded copy is reported as "damaged".
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$CONTENTS_DIR/Info.plist")
codesign --force --sign - --identifier "$BUNDLE_ID" "$APP_DIR"
codesign --verify --strict "$APP_DIR"

echo "Built $APP_DIR"
