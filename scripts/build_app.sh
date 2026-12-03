#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MouseSense"
APP_VERSION="1.2.0"
APP_BUILD="3"
BUILD_DIR="$ROOT_DIR/.build/direct"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/arm64" "$BUILD_DIR/x86_64" "$DIST_DIR"

build_arch() {
  local ARCH="$1"
  local TRIPLE="${ARCH}-apple-macosx14.0"
  local OUT="$BUILD_DIR/$ARCH"

  echo "  -> Compiling CIOKitHID ($ARCH)..."
  xcrun clang -O2 -target "$TRIPLE" \
    -I "$ROOT_DIR/Sources/CIOKitHID/include" \
    -c "$ROOT_DIR/Sources/CIOKitHID/IOKitHIDBridge.c" \
    -o "$OUT/IOKitHIDBridge.o"

  echo "  -> Compiling MouseSenseCore ($ARCH)..."
  xcrun swiftc -O -whole-module-optimization \
    -target "$TRIPLE" \
    -parse-as-library -module-name MouseSenseCore \
    -emit-module -emit-module-path "$OUT/MouseSenseCore.swiftmodule" \
    -I "$ROOT_DIR/Sources/CIOKitHID/include" \
    -c "$ROOT_DIR"/Sources/MouseSenseCore/*.swift \
    -o "$OUT/MouseSenseCore.o"

  echo "  -> Compiling $APP_NAME ($ARCH)..."
  xcrun swiftc -O -whole-module-optimization \
    -target "$TRIPLE" \
    -parse-as-library \
    -I "$OUT" \
    -I "$ROOT_DIR/Sources/CIOKitHID/include" \
    "$ROOT_DIR"/Sources/MouseSense/*.swift \
    "$OUT/MouseSenseCore.o" \
    "$OUT/IOKitHIDBridge.o" \
    -framework IOKit \
    -framework CoreFoundation \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -framework Carbon \
    -framework ApplicationServices \
    -o "$OUT/$APP_NAME"
}

echo "==> [1/5] Building Universal Binary (arm64 + x86_64)..."
build_arch "arm64"
build_arch "x86_64"

echo "==> [2/5] Running MouseSenseCore unit tests (arm64)..."
xcrun swiftc \
  -target "arm64-apple-macosx14.0" \
  -I "$BUILD_DIR/arm64" \
  -I "$ROOT_DIR/Sources/CIOKitHID/include" \
  "$ROOT_DIR/Tests/MouseSenseCoreTests/main.swift" \
  "$BUILD_DIR/arm64/MouseSenseCore.o" \
  "$BUILD_DIR/arm64/IOKitHIDBridge.o" \
  -framework IOKit \
  -framework CoreFoundation \
  -framework AppKit \
  -framework Carbon \
  -framework ApplicationServices \
  -o "$BUILD_DIR/arm64/MouseSenseCoreTests"

"$BUILD_DIR/arm64/MouseSenseCoreTests"

echo "==> [3/5] Merging Universal Binary with lipo..."
lipo -create \
  "$BUILD_DIR/arm64/$APP_NAME" \
  "$BUILD_DIR/x86_64/$APP_NAME" \
  -output "$BUILD_DIR/$APP_NAME"
lipo -info "$BUILD_DIR/$APP_NAME"

echo "==> [4/5] Packaging $APP_NAME.app bundle (v$APP_VERSION)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

ICON_WORK="$BUILD_DIR/icon-gen"
ICONSET_DIR="$ICON_WORK/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
MASTER_PNG="$ICON_WORK/AppIcon-1024.png"
xcrun swift -target "arm64-apple-macosx14.0" "$ROOT_DIR/scripts/generate_icon.swift" "$MASTER_PNG"

for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$MASTER_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  sz2=$((sz * 2))
  sips -z "$sz2" "$sz2" "$MASTER_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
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
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_BUILD}</string>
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
codesign --verify --verbose "$APP_BUNDLE"

echo ""
echo "✅ Universal Build complete: $APP_BUNDLE (v$APP_VERSION)"
