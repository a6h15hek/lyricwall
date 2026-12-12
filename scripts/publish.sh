#!/usr/bin/env bash
# Publishes LyricWall: master branch, repo details, public visibility, and a GitHub release
# with the built app. Run setup.sh first so build/LyricWall.app exists.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
REPO="a6h15hek/lyricwall"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)"
exec > >(tee "$ROOT/publish.log") 2>&1
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }

step "GitHub account"
gh auth status
[[ "$(gh api user --jq .login)" == "a6h15hek" ]] || { echo "Signed in as the wrong GitHub user"; exit 1; }

step "Commit on master"
[[ -d .git ]] || git init -q
git checkout -q -B master
git add -A
if ! git diff --cached --quiet; then
  git commit -q -F docs/commit-message.txt
fi
git log --oneline -3
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$REPO.git"
git push -u origin master

step "Repository details"
gh repo edit "$REPO" \
  --default-branch master \
  --description "Synced lyrics for whatever you play, rolling on your Mac wallpaper — built for ultrawide monitors. YouTube in Chrome, Spotify, Apple Music." \
  --homepage "https://github.com/$REPO#readme" \
  --enable-issues --enable-wiki=false \
  --add-topic macos --add-topic lyrics --add-topic synced-lyrics --add-topic karaoke \
  --add-topic ultrawide --add-topic wallpaper --add-topic youtube --add-topic swift \
  --add-topic swiftui --add-topic menubar-app --add-topic now-playing --add-topic lrclib
# The first push went to "main"; master is the only branch now.
git push origin --delete main 2>/dev/null || true

step "Making the repository public"
gh repo edit "$REPO" --visibility public --accept-visibility-change-consequences

step "Release v$VERSION"
rm -rf dist && mkdir -p dist
ditto -c -k --sequesterRsrc --keepParent build/LyricWall.app "dist/LyricWall-$VERSION-macOS.zip"
(cd extension && zip -qr "../dist/LyricWall-Bridge-Chrome-extension-$VERSION.zip" .)
shasum -a 256 dist/*.zip | tee dist/SHA256SUMS.txt
if gh release view "v$VERSION" -R "$REPO" >/dev/null 2>&1; then
  gh release upload "v$VERSION" dist/* -R "$REPO" --clobber
  gh release edit "v$VERSION" -R "$REPO" --notes-file docs/release-notes.md --latest
else
  gh release create "v$VERSION" dist/* -R "$REPO" --title "LyricWall $VERSION" \
    --notes-file docs/release-notes.md --latest
fi

printf "\n\033[1;32m✓ https://github.com/%s\033[0m\n" "$REPO"
gh repo view "$REPO" --json visibility,defaultBranchRef,url
