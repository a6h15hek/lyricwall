#!/usr/bin/env bash
# Publishes the LyricWall cask to the a6h15hek/homebrew-tap repo, then installs it with
# Homebrew to prove it works.
#
#   bash scripts/publish-brew.sh            # publish + test install
#   bash scripts/publish-brew.sh --no-test  # publish only
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
exec > >(tee "$ROOT/brew.log") 2>&1
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }

TEST=1
[[ "${1:-}" == "--no-test" ]] && TEST=0
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)"
TAP_REPO="a6h15hek/homebrew-tap"
URL="https://github.com/a6h15hek/lyricwall/releases/download/v$VERSION/LyricWall-$VERSION-macOS.zip"

step "Checksum of the released zip (v$VERSION)"
LOCAL_ZIP="dist/LyricWall-$VERSION-macOS.zip"   # the exact file publish.sh uploaded
if [[ -f "$LOCAL_ZIP" ]]; then
  SHA="$(shasum -a 256 "$LOCAL_ZIP" | cut -d' ' -f1)"
else
  curl -fL --max-time 120 --retry 3 -o "/tmp/lyricwall-$VERSION.zip" "$URL"
  SHA="$(shasum -a 256 "/tmp/lyricwall-$VERSION.zip" | cut -d' ' -f1)"
fi
echo "$SHA"

step "Tap repository $TAP_REPO"
if ! gh repo view "$TAP_REPO" >/dev/null 2>&1; then
  gh repo create "$TAP_REPO" --public \
    --description "Homebrew casks by Abhishek Yadav — brew install --cask a6h15hek/tap/lyricwall"
fi
WORK="$ROOT/.tap"
rm -rf "$WORK"
gh repo clone "$TAP_REPO" "$WORK" -- -q 2>/dev/null || { mkdir -p "$WORK"; git -C "$WORK" init -q; }
mkdir -p "$WORK/Casks"
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" \
  packaging/homebrew/lyricwall.rb.template > "$WORK/Casks/lyricwall.rb"
cp packaging/homebrew/README.md "$WORK/README.md"
cd "$WORK"
git checkout -q -B master
git add -A
git commit -q -m "lyricwall $VERSION" || echo "(cask already up to date)"
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$TAP_REPO.git"
git push -u origin master
gh repo edit "$TAP_REPO" --default-branch master --homepage "https://github.com/a6h15hek/lyricwall" \
  --add-topic homebrew --add-topic homebrew-tap --add-topic homebrew-cask --add-topic macos >/dev/null
cd "$ROOT"

if [[ $TEST == 1 ]]; then
  step "Testing: brew tap + audit"
  brew untap a6h15hek/tap >/dev/null 2>&1 || true
  brew tap a6h15hek/tap
  git -C "$(brew --repo a6h15hek/tap)" pull -q --ff-only   # an existing tap is not refreshed by "brew tap"
  brew trust a6h15hek/tap || true
  brew style a6h15hek/tap/lyricwall || true
  brew audit --cask --online a6h15hek/tap/lyricwall || true

  step "Testing: brew install --cask a6h15hek/tap/lyricwall"
  # Replace the copy that setup.sh put in ~/Applications with the Homebrew one in /Applications.
  launchctl bootout "gui/$(id -u)/com.a6h15hek.lyricwall" 2>/dev/null || true
  pkill -x LyricWall 2>/dev/null || true
  rm -rf "$HOME/Applications/LyricWall.app"
  rm -f "$HOME/Library/LaunchAgents/com.a6h15hek.lyricwall.plist"   # Homebrew installs use the login item
  brew uninstall --cask lyricwall >/dev/null 2>&1 || true
  brew install --cask a6h15hek/tap/lyricwall
  sleep 3
  brew info --cask a6h15hek/tap/lyricwall | head -5
  if curl -fsS http://127.0.0.1:47321/status >/dev/null; then
    printf "\033[1;32m✓ Installed with Homebrew and running from /Applications\033[0m\n"
  else
    echo "Installed, but LyricWall is not answering yet."
  fi
fi

printf "\n\033[1;32m✓ brew install --cask a6h15hek/tap/lyricwall\033[0m\n"
