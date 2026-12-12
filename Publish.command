#!/bin/bash
# Double-click: publishes LyricWall to GitHub (master, public, release) in a visible Terminal window.
cd "$(dirname "$0")"
osascript scripts/show-apps.applescript >/dev/null 2>&1   # un-hide anything a demo recording left hidden
bash ./scripts/publish.sh
echo; echo "Done — you can close this window."
