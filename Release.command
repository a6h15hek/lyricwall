#!/bin/bash
# Double-click: build, publish the GitHub release and update the Homebrew tap, in a visible Terminal window.
cd "$(dirname "$0")"
bash ./setup.sh && bash ./scripts/publish.sh && bash ./scripts/publish-brew.sh
echo; echo "Done — you can close this window."
