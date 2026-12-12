# LyricWall

Synced lyrics for whatever you're playing on YouTube, rolling on your Mac's wallpaper. Built for ultrawide monitors.

- When an ultrawide monitor is connected and a song starts in Chrome, Chrome moves to the **left third** of that monitor.
- The lyrics roll in the **other two thirds**, drawn straight onto the wallpaper. Every app window opens above them. Minimise your windows and the lyrics are there.
- Move Chrome to another monitor or minimise it, and the lyrics **re-centre** across the whole ultrawide.
- It works with any monitor setup. It picks the widest screen, or a screen without Chrome on it, and it follows plugging and unplugging.
- Works on **YouTube** and **YouTube Music**. Lyrics come from [LRCLIB](https://lrclib.net) (free, time-synced).

## How it works

```
YouTube tab ──(content script)──► LyricWall Bridge extension ──POST 127.0.0.1:47321──► LyricWall.app
   title, time, paused                 + Chrome window bounds          ◄── "snap to left third"
                                                                       │
                                               lrclib.net ◄────────────┤ finds synced lyrics
                                                                       ▼
                                          borderless window at desktop level (above the wallpaper,
                                          below everything else, clicks pass through)
```

- `Sources/LyricWall`: the menu-bar app (Swift, AppKit + SwiftUI, no dependencies).
- `extension/`: the Chrome extension (Manifest V3). It reads the playing video and moves the Chrome window with `chrome.windows.update`, so no Accessibility permission is needed.

## Install

Needs macOS 13+, Xcode Command Line Tools and Google Chrome.

```bash
git clone https://github.com/a6h15hek/lyricwall.git ~/Projects/lyricwall
bash ~/Projects/lyricwall/setup.sh
```

`setup.sh` builds the app, installs it to `~/Applications`, starts it at login (LaunchAgent), pushes the repo to GitHub, and opens `chrome://extensions`. To finish, load the extension in Chrome:
**Developer mode → Load unpacked → `~/Projects/lyricwall/extension`**.

Remove everything with `bash uninstall.sh`.

## Menu bar (♪)

Show/hide lyrics · Snap Chrome to the left third · Lyrics earlier/later (±0.5 s) · Search lyrics again · Bigger/smaller text · Open settings file · Quit

## Settings

`~/Library/Application Support/LyricWall/config.json` is reloaded automatically when you save it.

| key | default | meaning |
|---|---|---|
| `fontSize` | `100` | current line size (points) |
| `otherLineScale` | `0.5` | size of the surrounding lines |
| `textColor` | `#FFFFFF` | hex, optional alpha (`#FFFFFFCC`) |
| `fontWeight` / `fontDesign` | `bold` / `rounded` | SF font weight / design (`default`, `rounded`, `serif`, `monospaced`) |
| `dimOpacity` | `0.45` | opacity of the surrounding lines |
| `linesBefore` / `linesAfter` | `2` / `2` | how many lines around the current one |
| `lyricsOffset` | `0` | seconds; positive shows lines earlier |
| `snapChrome` | `true` | move Chrome to the left part of the ultrawide |
| `chromeFraction` | `0.3333` | how much of the ultrawide Chrome gets |
| `ultrawideMinAspect` | `2.0` | width ÷ height that counts as ultrawide |
| `onlyOnUltrawide` | `false` | hide lyrics when no ultrawide is connected |
| `hideAfterPausedSeconds` | `8` | fade out after pausing this long |
| `showTitleWhenNoLyrics` | `true` | show the song title when no lyrics are found |
| `port` | `47321` | local port (also change it in `extension/manifest.json` and `background.js`) |

Chrome is snapped once per window. It is snapped again only when your monitors change, or when you click **Snap Chrome** in the menu. If you drag Chrome somewhere else, it stays there.

## Debug

```bash
curl -s http://127.0.0.1:47321/status | python3 -m json.tool
tail -f /tmp/lyricwall.log
```

MIT licensed.
