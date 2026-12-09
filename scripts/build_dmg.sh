#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/DeskVeil.app"
DMG="$DIST/DeskVeil.dmg"
ICON_SRC="${1:-$ROOT/Resources/icon_source.jpg}"

echo "==> 1. Building release binaries with Swift..."
cd "$ROOT"
swift build --disable-sandbox -c release

BIN_DIR="$(swift build --disable-sandbox -c release --show-bin-path)"
echo "    Binaries in: $BIN_DIR"

echo "==> 2. Generating macOS AppIcon.icns..."
ICONSET="$DIST/AppIcon.iconset"
rm -rf "$ICONSET" "$DIST/icon_1024.png"
mkdir -p "$ICONSET"

if [ -f "$ICON_SRC" ]; then
  swift -e '
import AppKit
let args = CommandLine.arguments
let src = URL(fileURLWithPath: args[1])
let dst = URL(fileURLWithPath: args[2])
guard let img = NSImage(contentsOf: src) else { exit(1) }
let size = NSSize(width: 1024, height: 1024)
let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let rect = NSRect(x: 82, y: 82, width: 860, height: 860)
let path = NSBezierPath(roundedRect: rect, xRadius: 192, yRadius: 192)
path.addClip()
img.draw(in: NSRect(x: 42, y: 42, width: 940, height: 940), from: .zero, operation: .copy, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .png, properties: [:])!
try data.write(to: dst)
' "$ICON_SRC" "$DIST/icon_1024.png"

  for sz in 16 32 128 256 512; do
    sips -z $sz $sz "$DIST/icon_1024.png" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
    sz2=$((sz * 2))
    sips -z $sz2 $sz2 "$DIST/icon_1024.png" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$DIST/AppIcon.icns"
fi

echo "==> 3. Assembling DeskVeil.app bundle..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/DeskVeil" "$APP/Contents/MacOS/DeskVeil"
cp "$BIN_DIR/deskveil-status" "$APP/Contents/MacOS/deskveil-status"
chmod +x "$APP/Contents/MacOS/DeskVeil" "$APP/Contents/MacOS/deskveil-status"
cp "$ROOT/Resources/integrate.md" "$APP/Contents/Resources/integrate.md"
if [ -f "$DIST/AppIcon.icns" ]; then
  cp "$DIST/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh-Hans</string>
  <key>CFBundleDisplayName</key>
  <string>DeskVeil</string>
  <key>CFBundleExecutable</key>
  <string>DeskVeil</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>local.deskveil.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>DeskVeil</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "==> 4. Ad-hoc signing DeskVeil.app..."
codesign --force --deep --sign - "$APP"

echo "==> 5. Packaging DeskVeil.dmg..."
STAGE="$DIST/dmg_stage"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/DeskVeil.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "DeskVeil" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE" "$ICONSET"

echo "==> Done!"
echo "    App: $APP"
echo "    DMG: $DMG"
