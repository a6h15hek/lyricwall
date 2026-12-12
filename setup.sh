#!/usr/bin/env bash
# LyricWall setup: build the app and its Now Playing helper, install it, and start it at login.
#
#   bash setup.sh             # build + install + start
#   bash setup.sh --github    # …and push to GitHub (see scripts/publish.sh)
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

cd "$(dirname "$0")"
ROOT="$(pwd)"
APP_NAME="LyricWall"
BUNDLE_ID="com.a6h15hek.lyricwall"
PORT=47321
DO_GITHUB=0
[[ "${1:-}" == "--github" ]] && DO_GITHUB=1

exec > >(tee "$ROOT/setup.log") 2>&1
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }
ok()   { printf "\033[1;32m✓ %s\033[0m\n" "$*"; }

step "Checking tools"
if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are missing — starting the installer."
  xcode-select --install || true
  echo "Run this script again when the install finishes."
  exit 1
fi
swift --version | head -1
if ! command -v cmake >/dev/null 2>&1; then
  echo "cmake not found — installing with Homebrew"
  brew install cmake
fi
cmake --version | head -1

step "Building the Now Playing helper (mediaremote-adapter)"
VENDOR="$ROOT/vendor/mediaremote-adapter"
if [[ ! -d "$VENDOR/.git" ]]; then
  git clone --depth 1 https://github.com/ungive/mediaremote-adapter.git "$VENDOR"
else
  git -C "$VENDOR" pull --ff-only || true
fi
cmake -S "$VENDOR" -B "$VENDOR/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$VENDOR/build" --config Release
FRAMEWORK="$VENDOR/build/MediaRemoteAdapter.framework"
ADAPTER_PL="$VENDOR/bin/mediaremote-adapter.pl"
[[ -d "$FRAMEWORK" && -f "$ADAPTER_PL" ]] || { echo "mediaremote-adapter build output missing"; exit 1; }
ok "helper built"
echo "Currently playing (Now Playing):"
/usr/bin/perl "$ADAPTER_PL" "$FRAMEWORK" get --no-artwork --now || true
echo

step "Building $APP_NAME (release)"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/$APP_NAME"
ok "built $BIN"

step "Packaging $APP_NAME.app"
rm -rf "build/$APP_NAME.app"
mkdir -p "build/$APP_NAME.app/Contents/MacOS" "build/$APP_NAME.app/Contents/Resources"
cp "$BIN" "build/$APP_NAME.app/Contents/MacOS/$APP_NAME"
cp Support/Info.plist "build/$APP_NAME.app/Contents/Info.plist"
iconutil -c icns Support/AppIcon.iconset -o "build/$APP_NAME.app/Contents/Resources/AppIcon.icns"
cp -R "$FRAMEWORK" "build/$APP_NAME.app/Contents/Resources/"
cp "$ADAPTER_PL" "build/$APP_NAME.app/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md "build/$APP_NAME.app/Contents/Resources/"
codesign --force --deep --sign - "build/$APP_NAME.app"
ok "build/$APP_NAME.app"

step "Installing to ~/Applications and starting at login"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 1
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$HOME/Applications/$APP_NAME.app"
cp -R "build/$APP_NAME.app" "$HOME/Applications/"
PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
sed -e "s#__APP__#$HOME/Applications/$APP_NAME.app/Contents/MacOS/$APP_NAME#" \
    -e "s#__STATUS__#$ROOT/status.json#" \
    -e "s#__LOG__#$ROOT/lyricwall.log#" \
    Support/launchagent.plist > "$PLIST"
launchctl bootstrap "gui/$(id -u)" "$PLIST"
sleep 3
if curl -fsS "http://127.0.0.1:$PORT/status" >/dev/null; then
  ok "LyricWall is running (♪ in the menu bar)"
  curl -s "http://127.0.0.1:$PORT/status"; echo
else
  echo "LyricWall did not answer yet — log: $ROOT/lyricwall.log"
fi

if [[ $DO_GITHUB == 1 ]]; then
  bash "$ROOT/scripts/publish.sh"
fi

cat <<EOF

Play a song on YouTube in Chrome: the lyrics roll on your wallpaper.
The first time, macOS asks to let LyricWall control Google Chrome. Click OK so it can
put Chrome on the left third of the ultrawide.
Optional: the Chrome extension in $ROOT/extension gives exact tab info (Load unpacked).
EOF
ok "Setup finished"
