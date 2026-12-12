#!/usr/bin/env bash
# LyricWall installer — downloads the latest release, installs it to ~/Applications and
# starts it at login.
#
#   curl -fsSL https://raw.githubusercontent.com/a6h15hek/lyricwall/master/install.sh | bash
set -euo pipefail

REPO="a6h15hek/lyricwall"
APP="LyricWall"
BUNDLE_ID="com.a6h15hek.lyricwall"
DEST="$HOME/Applications"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say() { printf "\033[1;36m==> %s\033[0m\n" "$*"; }

[[ "$(uname)" == "Darwin" ]] || { echo "LyricWall runs on macOS only."; exit 1; }
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 13 )) || { echo "LyricWall needs macOS 13 or newer."; exit 1; }

say "Finding the latest release"
URL="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*LyricWall-[^"]*-macOS\.zip"' | head -1 | cut -d'"' -f4)"
[[ -n "$URL" ]] || { echo "Could not find a release download."; exit 1; }
echo "$URL"

say "Downloading"
curl -fL --progress-bar "$URL" -o "$TMP/$APP.zip"
ditto -x -k "$TMP/$APP.zip" "$TMP"

say "Installing to $DEST"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$APP" 2>/dev/null || true
mkdir -p "$DEST" "$HOME/Library/LaunchAgents"
rm -rf "$DEST/$APP.app"
cp -R "$TMP/$APP.app" "$DEST/"
xattr -dr com.apple.quarantine "$DEST/$APP.app" 2>/dev/null || true

say "Starting at login"
PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$BUNDLE_ID</string>
    <key>ProgramArguments</key><array><string>$DEST/$APP.app/Contents/MacOS/$APP</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ProcessType</key><string>Interactive</string>
    <key>StandardErrorPath</key><string>/tmp/lyricwall.log</string>
</dict>
</plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$PLIST"

printf "\n\033[1;32m✓ LyricWall is running — look for ♪ in the menu bar.\033[0m\n"
echo "Play a song on YouTube (or Spotify / Apple Music) and the lyrics roll on your wallpaper."
echo "The first time, macOS asks to let LyricWall control Google Chrome: click OK so it can"
echo "place Chrome on the left third of an ultrawide monitor."
