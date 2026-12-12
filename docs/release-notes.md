## LyricWall 1.1.0

Synced lyrics for whatever you play, rolling on your Mac wallpaper. Made for ultrawide monitors.

### Install
```bash
curl -fsSL https://raw.githubusercontent.com/a6h15hek/lyricwall/master/install.sh | bash
```
Or download **LyricWall-1.1.0-macOS.zip** below and move `LyricWall.app` to Applications. The app isn't notarised, so the first time you open it, go to System Settings → Privacy & Security → **Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/LyricWall.app`.

### What's in it
- Lyrics drawn on the wallpaper, under every window. Clicks pass through.
- Chrome moves to the left third of an ultrawide monitor, and the lyrics roll in the other two thirds. If Chrome moves to another screen, the lyrics re-centre.
- Works with YouTube in Chrome, Spotify and Apple Music, through macOS Now Playing. No browser extension needed.
- Made for singing along. Each line lights up before it's sung, the next line stays readable, and a karaoke fill sweeps across the current line.
- Smooth teleprompter scrolling. Seeking re-syncs instantly.
- Time-synced lyrics in any language from LRCLIB, with smart matching for messy YouTube titles.
- Per-song timing nudges, bigger/smaller text, and a "Save screenshot" menu item, all from the ♪ menu bar icon.

Requires macOS 13 or later (Apple Silicon build).

Made by Abhishek Yadav · MIT License
