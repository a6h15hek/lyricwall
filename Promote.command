#!/bin/bash
# Double-click: opens the pull request that adds LyricWall to the open-source Mac apps list.
cd "$(dirname "$0")" && bash ./scripts/submit-lists.sh
echo; echo "Done — you can close this window."
