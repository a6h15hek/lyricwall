import AppKit
import SwiftUI

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let configStore = ConfigStore()
    private let store = PlayerStore()
    private let model = LyricsModel()
    private let server = StateServer()
    private let lyrics = LyricsService()

    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var nowItem: NSMenuItem?
    private var showItem: NSMenuItem?
    private var timer: Timer?

    private var enabled = true
    private var generation = 0                 // bumps when monitors are plugged / unplugged
    private var screenSignature = ""
    private var snapped = Set<String>()        // "windowId#generation" already snapped
    private var currentKey: String?
    private var pendingKey: String?
    private var pendingSince = Date()
    private var lyricsTask: Task<Void, Never>?
    private var pausedSince: Date?
    private var lastConfigCheck = Date()
    private var lastStateAt: Date?

    private var config: Config { configStore.config }

    // MARK: - launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.apply(config)
        screenSignature = currentScreenSignature()
        setupWindow()
        setupMenu()

        server.onRequest = { [weak self] method, path, json in
            self?.handle(method: method, path: path, json: json) ?? [:]
        }
        server.start(port: config.port)

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.screensChanged() }
        }

        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        layout()
    }

    private func setupWindow() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        // Just above the wallpaper, below desktop icons and every app window.
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let host = NSHostingView(rootView: LyricsView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        host.autoresizingMask = [.width, .height]
        w.contentView = host
        w.orderFrontRegardless()
        window = w
    }

    // MARK: - extension requests

    private func handle(method: String, path: String, json: [String: Any]) -> [String: Any] {
        if method == "GET" { return statusJSON() }
        guard path.hasPrefix("/state") else { return ["ok": false] }
        lastStateAt = Date()

        if (json["closed"] as? NSNumber)?.boolValue == true {
            if let id = (json["tabId"] as? NSNumber)?.intValue { store.remove(id) }
            return ["ok": true]
        }
        guard let incoming = TabState(json: json, now: Date()) else { return ["ok": false] }
        store.update(incoming)
        var reply: [String: Any] = ["ok": true]
        if let tab = store.tab(incoming.tabId), let snap = snapRect(for: tab) {
            reply["snap"] = snap
        }
        return reply
    }

    private func statusJSON() -> [String: Any] {
        var s: [String: Any] = [
            "ok": true,
            "enabled": enabled,
            "tabs": store.count,
            "generation": generation,
            "lyrics": model.statusText,
            "offset": config.lyricsOffset,
        ]
        if let t = store.active() {
            s["title"] = t.displayTitle
            s["artist"] = t.artist
            s["paused"] = t.paused
            s["position"] = t.position(at: Date())
            if let w = t.window {
                s["chromeWindow"] = ["left": w.left, "top": w.top, "width": w.width, "height": w.height, "state": w.state]
            }
        }
        if let lastStateAt { s["lastStateSecondsAgo"] = Date().timeIntervalSince(lastStateAt) }
        if let w = window { s["lyricsFrame"] = [w.frame.minX, w.frame.minY, w.frame.width, w.frame.height].map { Double($0) } }
        s["screens"] = NSScreen.screens.map {
            "\(Int($0.frame.width))x\(Int($0.frame.height)) at \(Int($0.frame.minX)),\(Int($0.frame.minY))\(isUltrawide($0) ? " (ultrawide)" : "")"
        }
        return s
    }

    /// Chrome goes to the left third of the ultrawide once per window, and again only after
    /// monitors change — so moving it somewhere else by hand sticks.
    private func snapRect(for tab: TabState) -> [String: Int]? {
        guard enabled, config.snapChrome, !tab.paused, tab.windowId >= 0,
              let win = tab.window, win.state == "normal" || win.state == "maximized",
              store.active()?.tabId == tab.tabId,
              let screen = targetScreen(), isUltrawide(screen) else { return nil }
        let key = "\(tab.windowId)#\(generation)"
        guard !snapped.contains(key) else { return nil }
        snapped.insert(key)
        let vf = screen.visibleFrame
        let width = (vf.width * CGFloat(min(0.9, max(0.15, config.chromeFraction)))).rounded()
        return [
            "left": Int(vf.minX),
            "top": Int(primaryHeight() - vf.maxY),
            "width": Int(width),
            "height": Int(vf.height),
        ]
    }

    // MARK: - main loop

    private func tick() {
        let now = Date()
        if now.timeIntervalSince(lastConfigCheck) > 2 {
            lastConfigCheck = now
            if configStore.reloadIfChanged() { model.apply(config) }
        }
        store.prune(now)

        guard enabled, let tab = store.active() else {
            model.setVisible(false)
            layout()
            return
        }

        let key = tab.songKey
        if key != currentKey {
            if pendingKey != key { pendingKey = key; pendingSince = now }
            // Wait briefly for the duration so the lyrics match is better.
            if tab.duration > 0 || now.timeIntervalSince(pendingSince) > 2 {
                currentKey = key
                pausedSince = nil
                loadLyrics(for: tab, key: key)
            }
        }

        model.update(position: tab.position(at: now) + config.lyricsOffset)

        if tab.paused {
            if pausedSince == nil { pausedSince = now }
        } else {
            pausedSince = nil
        }
        let hide = pausedSince.map { now.timeIntervalSince($0) > config.hideAfterPausedSeconds } ?? false
        model.setVisible(!hide && model.hasLines)
        layout()
    }

    private func loadLyrics(for tab: TabState, key: String) {
        lyricsTask?.cancel()
        let title = tab.displayTitle
        model.showLoading(title: title)
        let q = SongQuery(videoTitle: tab.videoTitle, title: tab.title, artist: tab.artist,
                          channel: tab.channel, duration: tab.duration, isMusic: tab.isMusic, cacheKey: key)
        let service = lyrics
        let duration = tab.duration
        lyricsTask = Task { [weak self] in
            let result = await service.find(q)
            guard let self, !Task.isCancelled, self.currentKey == key else { return }
            self.model.setLyrics(result, title: title, duration: duration,
                                 showTitleWhenMissing: self.config.showTitleWhenNoLyrics)
        }
    }

    // MARK: - screens

    private func currentScreenSignature() -> String {
        NSScreen.screens.map { NSStringFromRect($0.frame) }.joined(separator: ";")
    }

    private func screensChanged() {
        let sig = currentScreenSignature()
        if sig != screenSignature {
            screenSignature = sig
            generation += 1     // a monitor was connected or removed: snap Chrome again
        }
        layout()
    }

    private func primaryHeight() -> CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    private func isUltrawide(_ s: NSScreen) -> Bool {
        s.frame.width / max(s.frame.height, 1) >= CGFloat(config.ultrawideMinAspect)
    }

    /// Chrome's window in Cocoa coordinates (origin bottom-left of the main display).
    private func chromeRect(_ w: ChromeWindow) -> NSRect {
        NSRect(x: w.left, y: Double(primaryHeight()) - (w.top + w.height), width: w.width, height: w.height)
    }

    /// The widest ultrawide if one is connected; otherwise a screen without Chrome on it.
    private func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        if let wide = screens.filter({ isUltrawide($0) }).max(by: { $0.frame.width < $1.frame.width }) {
            return wide
        }
        if config.onlyOnUltrawide { return nil }
        if screens.count > 1, let w = store.active()?.window, w.state != "minimized" {
            let cr = chromeRect(w)
            if let free = screens.first(where: { !$0.frame.intersects(cr) }) { return free }
        }
        return screens[0]
    }

    /// The part of the screen next to Chrome, or the whole screen when Chrome is elsewhere.
    private func lyricsArea(on screen: NSScreen) -> NSRect {
        let vf = screen.visibleFrame
        guard let w = store.active()?.window, w.state == "normal" || w.state == "maximized" else { return vf }
        let cr = chromeRect(w)
        let inter = vf.intersection(cr)
        guard !inter.isNull, inter.width * inter.height >= 0.5 * cr.width * cr.height else { return vf }
        let leftGap = cr.minX - vf.minX
        let rightGap = vf.maxX - cr.maxX
        let minGap = vf.width * 0.3
        if rightGap >= leftGap, rightGap >= minGap {
            return NSRect(x: cr.maxX, y: vf.minY, width: rightGap, height: vf.height)
        }
        if leftGap >= minGap {
            return NSRect(x: vf.minX, y: vf.minY, width: leftGap, height: vf.height)
        }
        return vf
    }

    private func layout() {
        guard let window else { return }
        guard enabled, let screen = targetScreen() else {
            if window.isVisible { window.orderOut(nil) }
            return
        }
        let area = lyricsArea(on: screen).integral
        if window.frame != area { window.setFrame(area, display: true) }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    // MARK: - menu bar

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let img = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: "LyricWall") {
            img.isTemplate = true
            item.button?.image = img
        } else {
            item.button?.title = "♪"
        }
        let menu = NSMenu()
        menu.delegate = self

        let now = NSMenuItem(title: "Nothing playing", action: nil, keyEquivalent: "")
        now.isEnabled = false
        menu.addItem(now)
        nowItem = now
        menu.addItem(NSMenuItem.separator())

        let show = addItem(menu, "Show lyrics", #selector(toggleShow))
        show.state = .on
        showItem = show
        addItem(menu, "Snap Chrome to the left third", #selector(snapNow))
        menu.addItem(NSMenuItem.separator())
        addItem(menu, "Lyrics earlier (+0.5 s)", #selector(earlier))
        addItem(menu, "Lyrics later (−0.5 s)", #selector(later))
        addItem(menu, "Reset timing", #selector(resetTiming))
        addItem(menu, "Search lyrics again", #selector(searchAgain))
        menu.addItem(NSMenuItem.separator())
        addItem(menu, "Bigger text", #selector(bigger))
        addItem(menu, "Smaller text", #selector(smaller))
        addItem(menu, "Open settings file", #selector(openSettings))
        menu.addItem(NSMenuItem.separator())
        addItem(menu, "Quit LyricWall", #selector(quit))

        item.menu = menu
        statusItem = item
    }

    @discardableResult
    private func addItem(_ menu: NSMenu, _ title: String, _ sel: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        menu.addItem(i)
        return i
    }

    func menuWillOpen(_ menu: NSMenu) {
        var text = "Nothing playing"
        if let t = store.active() {
            text = (t.paused ? "⏸ " : "▶︎ ") + t.displayTitle
            if !model.statusText.isEmpty { text += "  ·  " + model.statusText }
        }
        if config.lyricsOffset != 0 { text += String(format: "  ·  offset %+.1f s", config.lyricsOffset) }
        nowItem?.title = text
        showItem?.state = enabled ? .on : .off
    }

    @objc private func toggleShow() {
        enabled.toggle()
        if !enabled { model.setVisible(false) }
        layout()
    }

    @objc private func snapNow() {
        snapped.removeAll()
        generation += 1
    }

    @objc private func earlier() { configStore.update { $0.lyricsOffset += 0.5 } }
    @objc private func later() { configStore.update { $0.lyricsOffset -= 0.5 } }
    @objc private func resetTiming() { configStore.update { $0.lyricsOffset = 0 } }

    @objc private func searchAgain() {
        guard let key = currentKey else { return }
        let service = lyrics
        Task { [weak self] in
            await service.forget(key)
            self?.currentKey = nil
        }
    }

    @objc private func bigger() {
        configStore.update { $0.fontSize = min(300, $0.fontSize + 10) }
        model.apply(config)
    }

    @objc private func smaller() {
        configStore.update { $0.fontSize = max(20, $0.fontSize - 10) }
        model.apply(config)
    }

    @objc private func openSettings() {
        NSWorkspace.shared.open(configStore.url)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
