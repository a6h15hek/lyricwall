#!/usr/bin/env bash
# Records demo clips of LyricWall on the ultrawide: one clean Chrome window playing a song on
# YouTube (left third) and the lyrics rolling on the wallpaper (right two thirds).
# Your Chrome windows are minimised and other apps hidden while recording, then restored.
#
#   bash scripts/record-demo.sh
#   DISPLAY_INDEX=2 SECONDS_PER_SONG=24 bash scripts/record-demo.sh
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
OUT="$ROOT/docs/recordings"
mkdir -p "$OUT"
exec > >(tee "$ROOT/record.log") 2>&1

DISPLAY_INDEX="${DISPLAY_INDEX:-2}"          # 1 = main display, 2 = second (the ultrawide)
SECONDS_PER_SONG="${SECONDS_PER_SONG:-28}"
# Chrome window position for the demo: left third of the ultrawide (top-left origin, points)
BOUNDS="${BOUNDS:-1470, 31, 2617, 1440}"

RES="$HOME/Applications/LyricWall.app/Contents/Resources"
np() { /usr/bin/perl "$RES/mediaremote-adapter.pl" "$RES/MediaRemoteAdapter.framework" "$@"; }
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }

step "Checking screen recording permission"
if ! screencapture -x -D "$DISPLAY_INDEX" "$OUT/permission-check.png" 2>/dev/null; then
  echo "Terminal is not allowed to record the screen."
  echo "System Settings → Privacy & Security → Screen & System Audio Recording → turn on Terminal,"
  echo "then quit Terminal (⌘Q) and run this again."
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
  exit 1
fi
echo "ok"

rm -f "$OUT"/*.mov   # fresh takes only

step "Pausing whatever is playing"
np send 1 >/dev/null 2>&1 || true   # 1 = Pause

restore() {
  osascript -e 'tell application "Google Chrome" to set minimized of every window to false' >/dev/null 2>&1
  osascript "$ROOT/scripts/show-apps.applescript" >/dev/null 2>&1
}
trap restore EXIT

step "Minimising your Chrome windows (they come back at the end)"
CHROME_IDS=$(osascript -e 'tell application "Google Chrome" to get id of every window whose minimized is false' 2>/dev/null | tr -d ' ')
echo "windows: ${CHROME_IDS:-none}"
for id in ${CHROME_IDS//,/ }; do
  osascript -e "tell application \"Google Chrome\" to set minimized of window id $id to true" >/dev/null 2>&1
done

step "Hiding other apps (they come back at the end)"
HIDDEN=$(osascript "$ROOT/scripts/hide-apps.applescript" 2>&1)
echo "hidden: ${HIDDEN:-none}"

record_song() {
  local url="$1" name="$2"
  step "Recording $name"
  open -na "Google Chrome" --args --app="$url"
  sleep 4
  osascript -e "tell application \"Google Chrome\" to set bounds of front window to {$BOUNDS}" >/dev/null 2>&1
  sleep 6   # autoplay, LyricWall finds the lyrics
  np get --no-artwork 2>/dev/null | python3 -c 'import sys,json; d=json.load(sys.stdin) or {}; print("now playing:", d.get("title"), "| playing:", d.get("playing"))' || true
  screencapture -v -x -D "$DISPLAY_INDEX" -V "$SECONDS_PER_SONG" "$OUT/$name.mov"
  ls -la "$OUT/$name.mov" 2>/dev/null || echo "recording failed"
  np send 1 >/dev/null 2>&1 || true
  osascript -e 'tell application "Google Chrome" to close (every window whose minimized is false)' >/dev/null 2>&1
  sleep 2
}

record_song "https://www.youtube.com/watch?v=Ddm7VUgw5Vw&t=35s" "dilruba-dilnasheen"
record_song "https://www.youtube.com/watch?v=hBvJyi3fbtA&t=18s" "boulevard-of-broken-dreams"


step "Restoring your windows"
restore
trap - EXIT
echo "restored"
printf "\n\033[1;32m✓ Recordings in %s\033[0m\n" "$OUT"
ls -la "$OUT"
