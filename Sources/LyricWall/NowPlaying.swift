import Foundation

/// Reads macOS "Now Playing" — what Chrome (YouTube), Spotify, Music… report to Control Center.
/// Uses mediaremote-adapter (https://github.com/ungive/mediaremote-adapter), which runs under
/// /usr/bin/perl so it keeps working on macOS 15.4 and later. No Chrome extension needed.
final class NowPlayingSource {
    struct Info {
        var bundleId: String
        var title: String
        var artist: String
        var duration: Double
        var elapsed: Double
        var timestamp: Date
        var playing: Bool
        var rate: Double

        func position(at now: Date) -> Double {
            guard playing else { return max(0, elapsed) }
            let p = elapsed + now.timeIntervalSince(timestamp) * (rate > 0 ? rate : 1)
            return duration > 0 ? min(max(0, p), duration) : max(0, p)
        }
    }

    /// Latest info, updated on the main thread.
    private(set) var info: Info?
    private(set) var available = false

    private var process: Process?
    private var buffer = Data()
    private var state: [String: Any] = [:]
    private var lastInfo: Info?
    private let queue = DispatchQueue(label: "lyricwall.nowplaying")

    func start() {
        guard let res = Bundle.main.resourceURL else { return }
        let script = res.appendingPathComponent("mediaremote-adapter.pl")
        let framework = res.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath: script.path),
              FileManager.default.fileExists(atPath: framework.path) else {
            NSLog("LyricWall: mediaremote-adapter is not bundled; Now Playing is off")
            return
        }
        available = true
        launch(script: script, framework: framework)
    }

    private func launch(script: URL, framework: URL) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path, "stream", "--micros", "--no-artwork", "--debounce=100"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.queue.async { self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in
            out.fileHandleForReading.readabilityHandler = nil
            NSLog("LyricWall: Now Playing helper exited; restarting in 3 s")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self?.launch(script: script, framework: framework)
            }
        }
        do {
            try p.run()
            process = p
        } catch {
            NSLog("LyricWall: cannot start Now Playing helper: \(error)")
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 10) {
            let line = buffer.subdata(in: buffer.startIndex..<nl)
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty,
                  let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            let diff = (obj["diff"] as? NSNumber)?.boolValue ?? false
            if let payload = obj["payload"] as? [String: Any] {
                if diff {
                    for (k, v) in payload {
                        if v is NSNull { state.removeValue(forKey: k) } else { state[k] = v }
                    }
                } else {
                    state = payload
                }
            } else if !diff {
                state = [:]   // nothing is playing
            }
            let next = NowPlayingSource.makeInfo(state)
            let now = Date()
            if let a = lastInfo, let b = next, a.title == b.title,
               abs(a.position(at: now) - b.position(at: now)) > 1.5 {
                NSLog("LyricWall: position jumped %.1f s -> %.1f s (seek)", a.position(at: now), b.position(at: now))
            }
            lastInfo = next
            DispatchQueue.main.async { [weak self] in self?.info = next }
        }
    }

    private static func makeInfo(_ s: [String: Any]) -> Info? {
        guard let title = s["title"] as? String, !title.isEmpty else { return nil }
        func num(_ k: String) -> Double { (s[k] as? NSNumber)?.doubleValue ?? 0 }
        let bundle = (s["parentApplicationBundleIdentifier"] as? String)
            ?? (s["bundleIdentifier"] as? String) ?? ""
        let ts = num("timestampEpochMicros")
        return Info(
            bundleId: bundle,
            title: title,
            artist: (s["artist"] as? String) ?? "",
            duration: num("durationMicros") / 1_000_000,
            elapsed: num("elapsedTimeMicros") / 1_000_000,
            timestamp: ts > 0 ? Date(timeIntervalSince1970: ts / 1_000_000) : Date(),
            playing: (s["playing"] as? NSNumber)?.boolValue ?? false,
            rate: (s["playbackRate"] as? NSNumber)?.doubleValue ?? 1)
    }
}
