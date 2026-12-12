import Foundation

/// User settings, stored as JSON in ~/Library/Application Support/LyricWall/config.json.
/// Any key may be left out; missing keys fall back to the defaults below.
struct Config: Codable {
    var port: Int = 47321
    var fontSize: Double = 100              // current line, in points
    var otherLineScale: Double = 0.5        // (unused since 1.1, kept so old files still load)
    var nearLineScale: Double = 0.8         // (unused since 1.1.1)
    var nextLineScale: Double = 0.6         // size of the lines around the current one
    var leadTime: Double = 0.6              // seconds a line lights up before it is sung
    var karaokeFill: Bool = true            // fill the current line as it is sung
    var fontWeight: String = "bold"         // ultraLight … black
    var fontDesign: String = "rounded"      // default, rounded, serif, monospaced
    var textColor: String = "#FFFFFF"
    var dimOpacity: Double = 0.45           // opacity of the lines around the current one
    var shadow: Bool = true
    var linesBefore: Int = 2
    var linesAfter: Int = 2
    var lyricsOffset: Double = 0            // seconds; positive shows lines earlier
    var snapChrome: Bool = true             // put Chrome on the left third of the ultrawide
    var chromeFraction: Double = 1.0 / 3.0
    var ultrawideMinAspect: Double = 2.0    // width/height at or above this counts as ultrawide
    var onlyOnUltrawide: Bool = false       // hide lyrics when no ultrawide is connected
    var hideAfterPausedSeconds: Double = 8
    var showTitleWhenNoLyrics: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? d.port
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? d.fontSize
        otherLineScale = try c.decodeIfPresent(Double.self, forKey: .otherLineScale) ?? d.otherLineScale
        nearLineScale = try c.decodeIfPresent(Double.self, forKey: .nearLineScale) ?? d.nearLineScale
        nextLineScale = try c.decodeIfPresent(Double.self, forKey: .nextLineScale) ?? d.nextLineScale
        leadTime = try c.decodeIfPresent(Double.self, forKey: .leadTime) ?? d.leadTime
        karaokeFill = try c.decodeIfPresent(Bool.self, forKey: .karaokeFill) ?? d.karaokeFill
        fontWeight = try c.decodeIfPresent(String.self, forKey: .fontWeight) ?? d.fontWeight
        fontDesign = try c.decodeIfPresent(String.self, forKey: .fontDesign) ?? d.fontDesign
        textColor = try c.decodeIfPresent(String.self, forKey: .textColor) ?? d.textColor
        dimOpacity = try c.decodeIfPresent(Double.self, forKey: .dimOpacity) ?? d.dimOpacity
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? d.shadow
        linesBefore = try c.decodeIfPresent(Int.self, forKey: .linesBefore) ?? d.linesBefore
        linesAfter = try c.decodeIfPresent(Int.self, forKey: .linesAfter) ?? d.linesAfter
        lyricsOffset = try c.decodeIfPresent(Double.self, forKey: .lyricsOffset) ?? d.lyricsOffset
        snapChrome = try c.decodeIfPresent(Bool.self, forKey: .snapChrome) ?? d.snapChrome
        chromeFraction = try c.decodeIfPresent(Double.self, forKey: .chromeFraction) ?? d.chromeFraction
        ultrawideMinAspect = try c.decodeIfPresent(Double.self, forKey: .ultrawideMinAspect) ?? d.ultrawideMinAspect
        onlyOnUltrawide = try c.decodeIfPresent(Bool.self, forKey: .onlyOnUltrawide) ?? d.onlyOnUltrawide
        hideAfterPausedSeconds = try c.decodeIfPresent(Double.self, forKey: .hideAfterPausedSeconds) ?? d.hideAfterPausedSeconds
        showTitleWhenNoLyrics = try c.decodeIfPresent(Bool.self, forKey: .showTitleWhenNoLyrics) ?? d.showTitleWhenNoLyrics
    }
}

final class ConfigStore {
    let url: URL
    private(set) var config = Config()
    private var lastModified: Date?

    init() {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/LyricWall", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("config.json")
        load()
    }

    /// Loads the file. A missing file is created with defaults; a file with a typo is left alone.
    @discardableResult
    func load() -> Bool {
        guard let data = try? Data(contentsOf: url) else {
            save()
            return true
        }
        do {
            config = try JSONDecoder().decode(Config.self, from: data)
            save()   // adds any keys the file did not have yet
            return true
        } catch {
            NSLog("LyricWall: config.json could not be read, keeping previous settings: \(error)")
            lastModified = modificationDate()
            return false
        }
    }

    /// Reloads when the file was edited by hand. Returns true when settings changed.
    func reloadIfChanged() -> Bool {
        let m = modificationDate()
        guard let m, m != lastModified else { return false }
        return load()
    }

    func update(_ change: (inout Config) -> Void) {
        change(&config)
        save()
    }

    func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(config) {
            try? data.write(to: url, options: .atomic)
        }
        lastModified = modificationDate()
    }

    private func modificationDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
