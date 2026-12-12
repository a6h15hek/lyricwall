import Foundation

/// Bounds of a Chrome window, in Chrome's screen coordinates (points, origin at the
/// top-left of the main display, y grows downwards).
struct ChromeWindow {
    var left: Double
    var top: Double
    var width: Double
    var height: Double
    var state: String   // normal, maximized, minimized, fullscreen
}

/// What one YouTube / YouTube Music tab reported.
struct TabState {
    var tabId: Int
    var windowId: Int
    var site: String
    var videoId: String
    var title: String
    var artist: String
    var videoTitle: String
    var channel: String
    var duration: Double
    var currentTime: Double
    var paused: Bool
    var ad: Bool
    var rate: Double
    var receivedAt: Date
    var startedAt: Date
    var window: ChromeWindow?

    var isMusic: Bool { site == "ytmusic" }
    var songKey: String { "\(videoId)|\(title)" }
    var displayTitle: String { title.isEmpty ? videoTitle : title }

    func position(at now: Date) -> Double {
        if paused { return currentTime }
        let p = currentTime + now.timeIntervalSince(receivedAt) * rate
        return duration > 0 ? min(p, duration) : p
    }

    init?(json: [String: Any], now: Date) {
        func num(_ k: String) -> Double { (json[k] as? NSNumber)?.doubleValue ?? 0 }
        func str(_ k: String) -> String { (json[k] as? String) ?? "" }
        func flag(_ k: String) -> Bool { (json[k] as? NSNumber)?.boolValue ?? false }

        guard let tab = json["tabId"] as? NSNumber else { return nil }
        tabId = tab.intValue
        windowId = (json["windowId"] as? NSNumber)?.intValue ?? -1
        site = str("site")
        videoId = str("videoId")
        title = str("title").trimmingCharacters(in: .whitespacesAndNewlines)
        artist = str("artist").trimmingCharacters(in: .whitespacesAndNewlines)
        videoTitle = str("videoTitle").trimmingCharacters(in: .whitespacesAndNewlines)
        channel = str("channel").trimmingCharacters(in: .whitespacesAndNewlines)
        duration = max(0, num("duration"))
        currentTime = max(0, num("currentTime"))
        paused = flag("paused")
        ad = flag("ad")
        let r = num("rate")
        rate = r > 0 ? r : 1
        receivedAt = now
        startedAt = now
        if let w = json["window"] as? [String: Any] {
            window = ChromeWindow(
                left: (w["left"] as? NSNumber)?.doubleValue ?? 0,
                top: (w["top"] as? NSNumber)?.doubleValue ?? 0,
                width: (w["width"] as? NSNumber)?.doubleValue ?? 0,
                height: (w["height"] as? NSNumber)?.doubleValue ?? 0,
                state: (w["state"] as? String) ?? "normal")
        } else {
            window = nil
        }
    }
}

/// All tabs we have heard from recently, and which one is "the" player.
final class PlayerStore {
    private var tabs: [Int: TabState] = [:]
    private var activeTabId: Int?

    var count: Int { tabs.count }

    func tab(_ id: Int) -> TabState? { tabs[id] }

    func update(_ incoming: TabState) {
        var t = incoming
        let old = tabs[t.tabId]
        if t.ad {
            // During an ad keep the song we had, frozen.
            guard var o = old else { return }
            o.currentTime = o.position(at: t.receivedAt)
            o.paused = true
            o.ad = true
            o.receivedAt = t.receivedAt
            o.window = t.window
            tabs[t.tabId] = o
            return
        }
        if let old, old.songKey == t.songKey, !(old.paused && !t.paused) {
            t.startedAt = old.startedAt
        }
        tabs[t.tabId] = t
    }

    /// True when the Chrome extension (positive tab ids) reported recently.
    func hasExtensionTabs(within seconds: Double, now: Date) -> Bool {
        tabs.values.contains { $0.tabId >= 0 && now.timeIntervalSince($0.receivedAt) < seconds }
    }

    func remove(_ id: Int) {
        tabs.removeValue(forKey: id)
        if activeTabId == id { activeTabId = nil }
    }

    func prune(_ now: Date) {
        for (id, t) in tabs where now.timeIntervalSince(t.receivedAt) > 6 {
            remove(id)
        }
    }

    /// The tab that most recently started playing; otherwise the last active one (paused).
    func active() -> TabState? {
        let playing = tabs.values.filter { !$0.paused }
        if let p = playing.max(by: { $0.startedAt < $1.startedAt }) {
            activeTabId = p.tabId
            return p
        }
        if let id = activeTabId, let t = tabs[id] { return t }
        // Nothing has played yet since launch: use the most recent paused one (it fades out on its own).
        return tabs.values.max(by: { $0.receivedAt < $1.receivedAt })
    }
}
