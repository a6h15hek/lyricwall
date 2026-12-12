#!/usr/bin/env bash
# Opens a pull request adding LyricWall to serhii-londar/open-source-mac-os-apps
# (the "Awesome macOS open source applications" list), from a fork on a6h15hek's account.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
exec > >(tee "$ROOT/lists.log") 2>&1
step() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }

UPSTREAM="serhii-londar/open-source-mac-os-apps"
FORK="a6h15hek/open-source-mac-os-apps"
BRANCH="add-lyricwall"
WORK="$ROOT/.lists/open-source-mac-os-apps"

step "Already listed or proposed?"
if gh search prs --repo "$UPSTREAM" "LyricWall" --json url --jq '.[].url' | grep -q .; then
  echo "A LyricWall pull request already exists:"; gh search prs --repo "$UPSTREAM" "LyricWall" --json url,state
  exit 0
fi

step "Fork + clone"
gh repo fork "$UPSTREAM" --clone=false >/dev/null 2>&1 || true
sleep 3
rm -rf "$WORK"; mkdir -p "$(dirname "$WORK")"
gh repo clone "$FORK" "$WORK" -- --depth 1 -q
cd "$WORK"
git remote add upstream "https://github.com/$UPSTREAM.git" 2>/dev/null || true
DEFAULT="$(gh repo view "$UPSTREAM" --json defaultBranchRef --jq .defaultBranchRef.name)"
git fetch -q --depth 1 upstream "$DEFAULT"
git checkout -q -B "$BRANCH" "upstream/$DEFAULT"

step "Add the entry to applications.json (alphabetical by title)"
python3 - <<'PY'
import json, re
path = "applications.json"
text = open(path, encoding="utf-8").read()
data = json.loads(text)
apps = data["applications"]
if any(a.get("title", "").lower() == "lyricwall" for a in apps):
    raise SystemExit("LyricWall is already listed")
entry = {
    "categories": ["music", "wallpaper", "menubar"],
    "icon_url": "https://raw.githubusercontent.com/a6h15hek/lyricwall/master/docs/icon.png",
    "languages": ["swift"],
    "official_site": "https://github.com/a6h15hek/lyricwall",
    "repo_url": "https://github.com/a6h15hek/lyricwall",
    "screenshots": ["https://raw.githubusercontent.com/a6h15hek/lyricwall/master/docs/screenshot.jpg"],
    "short_description": "Synced lyrics for whatever you play (YouTube in Chrome, Spotify, Apple Music), rolling on your wallpaper, made for ultrawide monitors.",
    "title": "LyricWall",
}
# Insert as text, in the file's own style (sorted keys, 2-space indent), before the next title.
nxt = next((a["title"] for a in apps if a.get("title", "").lower() > "lyricwall"), None)
lines = text.split("\n")
if nxt is None:
    raise SystemExit("no later title found")
want = re.compile(r'^\s*"title"\s*:\s*' + re.escape(json.dumps(nxt, ensure_ascii=False)) + r'\s*$')
t = next(i for i, l in enumerate(lines) if want.match(l))
colon = " : " if re.search(r'"title" : ', text) else ": "
s = t
while lines[s].strip() != "{":
    s -= 1
indent = lines[s][: len(lines[s]) - len(lines[s].lstrip())]
block = json.dumps(entry, indent=2, sort_keys=True, ensure_ascii=False, separators=(",", colon)).split("\n")
block = [indent + l for l in block]
block[-1] += ","
lines[s:s] = block
new = "\n".join(lines)
json.loads(new)  # still valid JSON
open(path, "w", encoding="utf-8").write(new)
print(f"inserted before {nxt!r} at line {s + 1}")
PY
git --no-pager diff --stat
CHANGED=$(git diff --numstat | awk '{print $1+$2}')
if (( CHANGED > 40 )); then
  echo "The diff is larger than one entry ($CHANGED lines): formatting differs. Stopping without a PR."
  exit 1
fi

step "Commit + push + pull request"
git add applications.json
git commit -q -m "Add LyricWall"
git push -q -u origin "$BRANCH" --force
gh pr create --repo "$UPSTREAM" --head "a6h15hek:$BRANCH" --base "$DEFAULT" \
  --title "Add LyricWall" \
  --body "$(cat <<'EOF'
Adds **[LyricWall](https://github.com/a6h15hek/lyricwall)**: synced lyrics for whatever you play (YouTube in Chrome, Spotify, Apple Music), rolling on your Mac wallpaper. Made for ultrawide monitors.

- Open source (MIT), native Swift / SwiftUI
- Categories: Music, Wallpaper, Menubar
- Install: `brew install --cask a6h15hek/tap/lyricwall` or the release zip

![LyricWall](https://raw.githubusercontent.com/a6h15hek/lyricwall/master/docs/screenshot.jpg)

- [x] Edited `applications.json` (not README.md)
- [x] One app per pull request
- [x] Searched for duplicates
- [x] Description ends with a period
EOF
)"
printf "\n\033[1;32m✓ Pull request opened\033[0m\n"
