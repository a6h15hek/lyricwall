import AppKit

/// One Chrome window as AppleScript reports it (points, top-left origin of the main display).
struct ChromeWin {
    let id: Int
    let left: Double
    let top: Double
    let right: Double
    let bottom: Double
    let minimized: Bool
    let hasYouTube: Bool
    let activeYouTube: Bool
}

/// Finds and moves Chrome windows with AppleScript (asks once for "control Google Chrome").
final class ChromeBridge {
    static let bundleId = "com.google.Chrome"
    private let queue = DispatchQueue(label: "lyricwall.chrome")
    private var busy = false
    private(set) var windows: [ChromeWin] = []
    private(set) var lastError: String?

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).isEmpty
    }

    /// The window playing YouTube: the one whose active tab is YouTube, else any with a YouTube tab.
    func playerWindow() -> ChromeWin? {
        windows.first { $0.activeYouTube && !$0.minimized }
            ?? windows.first { $0.hasYouTube && !$0.minimized }
            ?? windows.first { $0.hasYouTube }
            ?? windows.first { !$0.minimized }
    }

    func refresh() {
        guard ChromeBridge.isRunning else { windows = []; return }
        guard !busy else { return }
        busy = true
        queue.async {
            let result = ChromeBridge.osascript(ChromeBridge.listScript)
            DispatchQueue.main.async {
                self.busy = false
                if let out = result.output {
                    self.windows = ChromeBridge.parse(out)
                    self.lastError = nil
                } else {
                    self.lastError = result.error
                }
            }
        }
    }

    func move(windowId: Int, left: Int, top: Int, width: Int, height: Int) {
        guard ChromeBridge.isRunning else { return }
        let src = """
        tell application "Google Chrome"
          set bounds of window id \(windowId) to {\(left), \(top), \(left + width), \(top + height)}
        end tell
        """
        queue.async {
            let r = ChromeBridge.osascript(src)
            if let e = r.error { NSLog("LyricWall: could not move Chrome: \(e)") }
        }
    }

    private static let listScript = """
    set out to ""
    tell application "Google Chrome"
      repeat with w in windows
        set b to bounds of w
        set yt to "0"
        set act to "0"
        try
          set u to URL of active tab of w
          if u contains "youtube.com/watch" or u contains "music.youtube.com" then set act to "1"
        end try
        repeat with t in tabs of w
          set u to URL of t
          if u contains "youtube.com/watch" or u contains "music.youtube.com" then
            set yt to "1"
            exit repeat
          end if
        end repeat
        set out to out & (id of w as text) & "," & (item 1 of b as text) & "," & (item 2 of b as text) & "," & (item 3 of b as text) & "," & (item 4 of b as text) & "," & (minimized of w as text) & "," & yt & "," & act & linefeed
      end repeat
    end tell
    return out
    """

    private static func parse(_ s: String) -> [ChromeWin] {
        s.split(whereSeparator: \.isNewline).compactMap { line in
            let f = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard f.count >= 8, let id = Int(f[0]),
                  let l = Double(f[1]), let t = Double(f[2]), let r = Double(f[3]), let b = Double(f[4]) else { return nil }
            return ChromeWin(id: id, left: l, top: t, right: r, bottom: b,
                             minimized: f[5] == "true", hasYouTube: f[6] == "1", activeYouTube: f[7] == "1")
        }
    }

    private static func osascript(_ source: String) -> (output: String?, error: String?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", source]
        let out = Pipe()
        let err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do {
            try p.run()
        } catch {
            return (nil, "\(error)")
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let edata = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            return (nil, String(data: edata, encoding: .utf8) ?? "osascript failed")
        }
        return (String(data: data, encoding: .utf8) ?? "", nil)
    }
}
