#!/bin/bash
# Double-click: publishes the Homebrew cask and test-installs it, in a visible Terminal window.
cd "$(dirname "$0")" && bash ./scripts/publish-brew.sh
echo; echo "Done — you can close this window."
