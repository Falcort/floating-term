#!/usr/bin/env bash
# Builds GlassTerm.app, signs it ad hoc and installs it into ~/Applications.
# It does not launch the app. Run it from any directory.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

APP_NAME="GlassTerm"
APP_DIR="$PWD/.build/$APP_NAME.app"
INSTALL_DIR="$HOME/Applications"
INSTALLED_APP="$INSTALL_DIR/$APP_NAME.app"

# 1. Build
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
[[ -x "$BIN_DIR/$APP_NAME" ]] || { echo "Missing binary: $BIN_DIR/$APP_NAME" >&2; exit 1; }

# 2. Assemble the bundle from scratch
rm -rf -- "${APP_DIR:?}"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"
# SwiftPM resource bundles (for example SwiftTerm's) must sit in Contents/Resources,
# otherwise `Bundle.module` crashes at runtime.
shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
  cp -R "$bundle" "$APP_DIR/Contents/Resources/"
done
shopt -u nullglob

# 3. Sign ad hoc (no --deep: deprecated for signing since macOS 13, no nested code here)
codesign --force -s - "$APP_DIR"
codesign --verify --strict --verbose=2 "$APP_DIR"

# 4. Install. Quit a running instance first: pkill exit 1 only means "no process matched".
status=0
pkill -x "$APP_NAME" || status=$?
if [[ $status -ne 0 && $status -ne 1 ]]; then
  echo "pkill failed with exit code $status" >&2
  exit "$status"
fi
for _ in {1..50}; do
  pgrep -x "$APP_NAME" > /dev/null || break
  sleep 0.1
done
if pgrep -x "$APP_NAME" > /dev/null; then
  echo "$APP_NAME is still running after 5 s" >&2
  exit 1
fi
mkdir -p "$INSTALL_DIR"
rm -rf -- "${INSTALLED_APP:?}"
ditto "$APP_DIR" "$INSTALLED_APP"

# 5. Report
echo "Installed: $INSTALLED_APP"
echo "Launch it: open \"$INSTALLED_APP\""
echo "Stop it:   pkill -x $APP_NAME"
