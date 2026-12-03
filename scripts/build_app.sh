#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MouseSense"
BUILD_DIR="$ROOT_DIR/.build/direct"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
TARGET_TRIPLE="arm64-apple-macosx14.0"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR" "$DIST_DIR"

echo "==> [1/5] Compiling CIOKitHID C bridge..."
xcrun clang -O2 -target "$TARGET_TRIPLE" \
  -I "$ROOT_DIR/Sources/CIOKitHID/include" \
  -c "$ROOT_DIR/Sources/CIOKitHID/IOKitHIDBridge.c" \
  -o "$BUILD_DIR/IOKitHIDBridge.o"

echo "==> [2/5] Compiling MouseSenseCore & running unit tests..."
xcrun swiftc -O -whole-module-optimization \
  -target "$TARGET_TRIPLE" \
  -parse-as-library -module-name MouseSenseCore \
  -emit-module -emit-module-path "$BUILD_DIR/MouseSenseCore.swiftmodule" \
  -I "$ROOT_DIR/Sources/CIOKitHID/include" \
  -c "$ROOT_DIR"/Sources/MouseSenseCore/*.swift \
  -o "$BUILD_DIR/MouseSenseCore.o"

xcrun swiftc \
  -target "$TARGET_TRIPLE" \
  -I "$BUILD_DIR" \
  -I "$ROOT_DIR/Sources/CIOKitHID/include" \
  "$ROOT_DIR/Tests/MouseSenseCoreTests/main.swift" \
  "$BUILD_DIR/MouseSenseCore.o" \
  "$BUILD_DIR/IOKitHIDBridge.o" \
  -framework IOKit \
  -framework CoreFoundation \
  -framework AppKit \
  -o "$BUILD_DIR/MouseSenseCoreTests"

"$BUILD_DIR/MouseSenseCoreTests"

echo "==> [3/5] Compiling release $APP_NAME executable..."
xcrun swiftc -O -whole-module-optimization \
  -target "$TARGET_TRIPLE" \
  -parse-as-library \
  -I "$BUILD_DIR" \
  -I "$ROOT_DIR/Sources/CIOKitHID/include" \
  "$ROOT_DIR"/Sources/MouseSense/*.swift \
  "$BUILD_DIR/MouseSenseCore.o" \
  "$BUILD_DIR/IOKitHIDBridge.o" \
  -framework IOKit \
  -framework CoreFoundation \
  -framework AppKit \
  -framework SwiftUI \
  -framework Combine \
  -o "$BUILD_DIR/$APP_NAME"

echo "==> [4/5] Packaging $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Generate AppIcon.icns
ICON_WORK="$BUILD_DIR/icon-gen"
ICONSET_DIR="$ICON_WORK/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
MASTER_PNG="$ICON_WORK/AppIcon-1024.png"
xcrun swift -target "$TARGET_TRIPLE" "$ROOT_DIR/scripts/generate_icon.swift" "$MASTER_PNG"

for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$MASTER_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  sz2=$((sz * 2))
  sips -z "$sz2" "$sz2" "$MASTER_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>MouseSense</string>
    <key>CFBundleExecutable</key>
    <string>MouseSense</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.mousesense.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MouseSense</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> [5/5] Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo ""
echo "✅ Build complete: $APP_BUNDLE"
