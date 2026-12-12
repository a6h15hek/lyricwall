<div align="center">

<img src="docs/icon.png" width="128" alt="LyricWall icon">

# LyricWall

**Synced lyrics for whatever you play, rolling on your Mac wallpaper.**<br>
Made for ultrawide monitors. Works with YouTube in Chrome, Spotify and Apple Music.

[![Download](https://img.shields.io/github/v/release/a6h15hek/lyricwall?label=download&color=8b3fa0)](https://github.com/a6h15hek/lyricwall/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-1f1f1f?logo=apple)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-f05138?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

<img src="docs/demo-boulevard.gif" alt="LyricWall playing Boulevard of Broken Dreams: Chrome on the left third, lyrics rolling on the wallpaper" width="100%">

</div>

## What it does

Play a song and LyricWall finds its time-synced lyrics. It writes them **straight onto your wallpaper**, line by line, in time with the music:

- 🖥️ **Ultrawide layout.** Chrome slides to the **left third**, and the lyrics roll across the other **two thirds**.
- 🪟 **Lives on the wallpaper.** Every app opens above it. Minimise your windows and the lyrics are right there. Clicks pass through.
- 🎤 **Made for singing along.** Each line lights up a moment **before** it's sung. The next line stays readable, and a karaoke fill sweeps across the line being sung.
- 🌊 **Smooth teleprompter scrolling.** Lines glide, grow and fade without jumps, and seeking in the video re-syncs instantly.
- 🧠 **Follows your monitors.** Move Chrome to another screen and the lyrics re-centre. Unplug the ultrawide and LyricWall uses whichever screen is free.
- 🌏 **Any language.** Hindi, English, Punjabi and more, from the open [LRCLIB](https://lrclib.net) database. No account and no API key.

### Hindi, English, any language

<img src="docs/demo-dilruba.gif" alt="LyricWall with Hindi lyrics: Dilruba Dilnasheen by Rito Riba" width="100%">

<sub><b>Above:</b> Dilruba Dilnasheen, Rito Riba (Hindi) · <b>Top:</b> Boulevard of Broken Dreams, Green Day (English)</sub>

<sub>🎬 Full-quality clips: [Boulevard of Broken Dreams (MP4)](docs/demo-boulevard-of-broken-dreams.mp4) · [Dilruba Dilnasheen (MP4)](docs/demo-dilruba-dilnasheen.mp4)</sub>

## Install

**Homebrew:**

```bash
brew install --cask a6h15hek/tap/lyricwall
```

**Or with one line, without Homebrew** (downloads the latest release, installs it to `~/Applications` and starts it at login):

```bash
curl -fsSL https://raw.githubusercontent.com/a6h15hek/lyricwall/master/install.sh | bash
```

**Or download it.** Get `LyricWall-x.y.z-macOS.zip` from [Releases](https://github.com/a6h15hek/lyricwall/releases/latest) and move `LyricWall.app` to Applications. The app isn't notarised, so macOS will block it the first time. To allow it, open **System Settings → Privacy & Security → Open Anyway**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/LyricWall.app
```

The first time a song plays, macOS asks to let LyricWall control **Google Chrome**. Click **OK**: that's how it moves Chrome to the left third.

**Build from source** (needs Xcode Command Line Tools; installs `cmake` with Homebrew if missing):

```bash
git clone https://github.com/a6h15hek/lyricwall.git && cd lyricwall
bash setup.sh
```

## Using it

Look for **♪** in the menu bar.

| Menu item | What it does |
|---|---|
| Show lyrics | turn the wallpaper lyrics on or off |
| Snap Chrome to the left third | place Chrome again (it's done once per window automatically) |
| This song: lyrics earlier / later | nudge the timing ±0.5 s for this song only; it's remembered |
| Search lyrics again | retry the lyrics search for the current song |
| Bigger / Smaller text | change the size of the lyrics |
| Save screenshot to Desktop | save a PNG of your wallpaper with the lyrics on it |
| Open at login | start LyricWall when you log in (on by default) |
| Open settings file | edit all the options below |

### Settings

`~/Library/Application Support/LyricWall/config.json` is reloaded as soon as you save it.

| Key | Default | Meaning |
|---|---|---|
| `fontSize` | `100` | size of the line being sung, in points |
| `nextLineScale` | `0.6` | size of the surrounding lines |
| `leadTime` | `0.6` | seconds a line lights up before it's sung |
| `karaokeFill` | `true` | fill the current line as it's sung |
| `textColor` | `#FFFFFF` | hex colour, optional alpha (`#FFFFFFCC`) |
| `fontWeight` / `fontDesign` | `bold` / `rounded` | SF font weight and design (`default`, `rounded`, `serif`, `monospaced`) |
| `dimOpacity` | `0.45` | how visible the lines that were already sung are |
| `lyricsOffset` | `0` | timing shift for all songs, in seconds (+ shows lines earlier) |
| `snapChrome` | `true` | move Chrome to the left part of the ultrawide |
| `chromeFraction` | `0.3333` | how much of the ultrawide Chrome gets |
| `ultrawideMinAspect` | `2.0` | width ÷ height that counts as ultrawide |
| `onlyOnUltrawide` | `false` | hide the lyrics when no ultrawide is connected |
| `hideAfterPausedSeconds` | `8` | fade out after pausing this long |

## How it works

```
 YouTube in Chrome ─┐
 Spotify            ├─► macOS Now Playing ─► LyricWall ─► lrclib.net (synced lyrics)
 Apple Music       ─┘    (title, time)          │
                                                 ├─► window just above the wallpaper,
                                                 │   below every app, clicks pass through
                                                 └─► AppleScript: Chrome → left third
```

- **What's playing:** read from macOS Now Playing through [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter), which still works on macOS 15.4 and later.
- **Lyrics:** looked up on [LRCLIB](https://lrclib.net). Messy YouTube titles ("Full Video: …", "Song | Movie | Cast") are cleaned up, and matches are scored by title, artist and duration. Lyrics count as synced only when they carry real timestamps.
- **Drawing:** a borderless window at desktop level, on every Space, that ignores the mouse. The teleprompter is SwiftUI: the column slides so the current line sits in the middle.
- **Optional Chrome extension** (`extension/`): gives exact tab and window details. Load it unpacked if you want it; LyricWall works without it.

Debug: `curl -s http://127.0.0.1:47321/status | python3 -m json.tool`

## Uninstall

```bash
bash uninstall.sh   # or: launchctl bootout gui/$(id -u)/com.a6h15hek.lyricwall; rm -rf ~/Applications/LyricWall.app
```

## Credits

Made by **[Abhishek Yadav](https://github.com/a6h15hek)**.

- Lyrics from [LRCLIB](https://lrclib.net), the free, open lyrics database.
- Now Playing via [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg (BSD 3-Clause), bundled in the app. Its license is in `THIRD_PARTY_NOTICES.md`.
- Song clips in the demo are shown only to illustrate the app. All rights belong to their owners.

MIT License · © 2026 Abhishek Yadav
