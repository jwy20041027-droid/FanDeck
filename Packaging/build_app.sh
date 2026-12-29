#!/bin/zsh
# Builds the Swift products and assembles a self-contained, ad-hoc signed
# FanDeck.app (app + root helper + Control Center extension) in dist/.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD_DIR="$ROOT/.build"
TMPDIR="$BUILD_DIR/tmp" \
CLANG_MODULE_CACHE_PATH="$BUILD_DIR/clang-cache" \
SWIFT_MODULECACHE_PATH="$BUILD_DIR/swift-cache" \
swift build \
  -c release \
  --disable-sandbox \
  --scratch-path "$BUILD_DIR" \
  --cache-path "$BUILD_DIR/cache" \
  --config-path "$BUILD_DIR/config" \
  --security-path "$BUILD_DIR/security"

for PRODUCT in FanDeck FanDeckHelper FanDeckControl; do
  if [[ ! -x "$BUILD_DIR/release/$PRODUCT" ]]; then
    echo "缺少构建产物：$BUILD_DIR/release/$PRODUCT" >&2
    exit 1
  fi
done

if [[ ! -f Resources/AppIcon.icns ]]; then
  echo "缺少 Resources/AppIcon.icns；请先运行 python3 scripts/make_icon.py（需要 Pillow / numpy）" >&2
  exit 1
fi

SHORTCUTS=(Resources/Shortcuts/*.shortcut(N))
if (( ${#SHORTCUTS} != 4 )); then
  echo "缺少快捷指令；请在可访问用户 Shortcuts 支持目录的会话中运行 python3 scripts/make_shortcuts.py" >&2
  exit 1
fi

APP="$ROOT/dist/FanDeck.app"
APPEX="$APP/Contents/PlugIns/FanDeckControl.appex"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchServices"
mkdir -p "$APPEX/Contents/MacOS"

# Main app
cp "$BUILD_DIR/release/FanDeck" "$APP/Contents/MacOS/FanDeck"
cp Packaging/AppInfo.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
mkdir -p "$APP/Contents/Resources/Shortcuts"
cp Resources/Shortcuts/*.shortcut "$APP/Contents/Resources/Shortcuts/"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Root helper, staged inside the app so the first-run installer can copy it
# to /Library/PrivilegedHelperTools.
cp "$BUILD_DIR/release/FanDeckHelper" "$APP/Contents/Library/LaunchServices/FanDeckHelper"
chmod 755 "$APP/Contents/Library/LaunchServices/FanDeckHelper" "$APP/Contents/MacOS/FanDeck"

# Control Center extension
cp "$BUILD_DIR/release/FanDeckControl" "$APPEX/Contents/MacOS/FanDeckControl"
cp Packaging/ControlInfo.plist "$APPEX/Contents/Info.plist"
printf 'XPC!????' > "$APPEX/Contents/PkgInfo"
chmod 755 "$APPEX/Contents/MacOS/FanDeckControl"

# Ad-hoc signing, inside-out. The helper is signed so Gatekeeper / AMFI see
# consistent code; the widget extension carries its sandbox entitlements.
codesign --force --sign - --timestamp=none --identifier com.fandeck.FanDeck.helper \
  "$APP/Contents/Library/LaunchServices/FanDeckHelper"
codesign --force --sign - --timestamp=none --identifier com.fandeck.FanDeck.control \
  --entitlements Packaging/Control.entitlements "$APPEX"
codesign --force --sign - --timestamp=none --identifier com.fandeck.FanDeck "$APP"

codesign --verify --deep --strict --verbose=2 "$APP"
echo "Built $APP"
du -sh "$APP"
