#!/usr/bin/env bash
# Stops LyricWall and removes the app, the login item and its settings/cache.
set -uo pipefail
BUNDLE_ID="com.a6h15hek.lyricwall"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null
pkill -x LyricWall 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
rm -rf "$HOME/Applications/LyricWall.app"
rm -rf "$HOME/Library/Caches/LyricWall"
echo "LyricWall removed. Settings kept in ~/Library/Application Support/LyricWall (delete by hand if you like)."
echo "Remove the 'LyricWall Bridge' extension from chrome://extensions."
