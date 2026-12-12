#!/usr/bin/env bash
# LyricWall setup — build the app, install it, start it at login,
# publish the repo to GitHub and open Chrome's extension page.
#
#   bash setup.sh            # everything
#   bash setup.sh --no-github
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(pwd)"
APP_NAME="LyricWall"
BUNDLE_ID="com.a6h15hek.lyricwall"
REPO="${LYRICWALL_REPO:-a6h15hek/lyricwall}"
PORT=47321
DO_GITHUB=1
[[ "${1:-}" == "--no-github" ]] && DO_GITHUB=0

exec > >(tee "$ROOT/setup.log") 2>&1
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }
ok()   { printf "\033[1;32m✓ %s\033[0m\n" "$*"; }

step "Checking the Swift toolchain"
if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are missing — starting the installer."
  xcode-select --install || true
  echo "Run this script again when the install finishes."
  exit 1
fi
swift --version

step "Building $APP_NAME (release)"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/$APP_NAME"
ok "built $BIN"

step "Packaging $APP_NAME.app"
rm -rf "build/$APP_NAME.app"
mkdir -p "build/$APP_NAME.app/Contents/MacOS" "build/$APP_NAME.app/Contents/Resources"
cp "$BIN" "build/$APP_NAME.app/Contents/MacOS/$APP_NAME"
cp Support/Info.plist "build/$APP_NAME.app/Contents/Info.plist"
codesign --force --deep --sign - "build/$APP_NAME.app"
ok "build/$APP_NAME.app"

step "Installing to ~/Applications and starting at login"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$APP_NAME" 2>/dev/null || true
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$HOME/Applications/$APP_NAME.app"
cp -R "build/$APP_NAME.app" "$HOME/Applications/"
PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
sed "s#__APP__#$HOME/Applications/$APP_NAME.app/Contents/MacOS/$APP_NAME#" Support/launchagent.plist > "$PLIST"
launchctl bootstrap "gui/$(id -u)" "$PLIST"
sleep 2
if curl -fsS "http://127.0.0.1:$PORT/status" >/dev/null; then
  ok "LyricWall is running (menu bar ♪ icon) — status: http://127.0.0.1:$PORT/status"
  curl -s "http://127.0.0.1:$PORT/status"; echo
else
  echo "LyricWall did not answer yet — log: /tmp/lyricwall.log"
fi

if [[ $DO_GITHUB == 1 ]]; then
  step "GitHub: $REPO"
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    [[ -d .git ]] || git init -q -b main
    git add -A
    git commit -q -m "LyricWall: synced YouTube lyrics rolling on the wallpaper" || echo "(nothing new to commit)"
    if gh repo view "$REPO" >/dev/null 2>&1; then
      git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$REPO.git"
      git push -u origin main
    else
      gh repo create "$REPO" --private --source . --remote origin --push \
        --description "Synced YouTube lyrics rolling on your Mac wallpaper — made for ultrawide monitors"
    fi
    ok "https://github.com/$REPO"
  else
    echo "GitHub CLI is not signed in — skipped. Run: gh auth login, then bash setup.sh"
  fi
fi

step "Chrome extension (one-time)"
printf '%s' "$ROOT/extension" | pbcopy
osascript <<'APPLESCRIPT' || true
tell application "Google Chrome"
  activate
  if (count of windows) = 0 then make new window
  tell front window to make new tab with properties {URL:"chrome://extensions"}
end tell
APPLESCRIPT
cat <<EOF
In the Chrome tab that just opened:
  1. Turn on "Developer mode" (top right).
  2. Click "Load unpacked".
  3. Press ⌘⇧G, paste (the folder path is on your clipboard): $ROOT/extension
  4. Click "Open".
Then play any song on YouTube.
EOF
ok "Setup finished"
