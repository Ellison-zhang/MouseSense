#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MouseSense"
SRC_APP="$ROOT_DIR/dist/$APP_NAME.app"
LABEL="com.mousesense.app"
PLIST_PATH="$HOME/Library/LaunchAgents/$LABEL.plist"

if [ ! -d "$SRC_APP" ]; then
  bash "$ROOT_DIR/scripts/build_app.sh"
fi

if [ -w "/Applications" ]; then
  DEST_DIR="/Applications"
else
  DEST_DIR="$HOME/Applications"
  mkdir -p "$DEST_DIR"
fi

DEST_APP="$DEST_DIR/$APP_NAME.app"
EXEC_PATH="$DEST_APP/Contents/MacOS/$APP_NAME"

echo "==> Installing $APP_NAME.app to $DEST_APP..."
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 1
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
xattr -cr "$DEST_APP" 2>/dev/null || true
codesign --force --deep --sign - "$DEST_APP"
codesign --verify --verbose "$DEST_APP"

echo "==> Configuring LaunchAgent at $PLIST_PATH..."
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>KeepAlive</key>
    <false/>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>ProgramArguments</key>
    <array>
        <string>${EXEC_PATH}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
PLIST
plutil -lint "$PLIST_PATH" >/dev/null

UID_VAL="$(id -u)"
launchctl bootout "gui/${UID_VAL}/${LABEL}" 2>/dev/null || true
if launchctl bootstrap "gui/${UID_VAL}" "$PLIST_PATH" 2>/dev/null; then
  echo "==> Registered and launched via launchctl bootstrap (gui/${UID_VAL}/${LABEL})"
else
  echo "==> LaunchAgent saved; opening $DEST_APP..."
  open "$DEST_APP"
fi

echo ""
echo "✅ Installed: $DEST_APP"
echo "✅ LaunchAgent: $PLIST_PATH"
