import SwiftUI
import AppKit

struct LyricLine {
    let time: Double
    let text: String
}

struct LyricRowItem: Identifiable, Equatable {
    let id: Int
    let index: Int
    let text: String
}

struct LyricStyle: Equatable {
    var fontSize: CGFloat = 100
    var nearScale: CGFloat = 0.6          // size of the lines around the current one
    var weight: Font.Weight = .bold
    var design: Font.Design = .rounded
    var color: Color = .white
    var dim: Double = 0.45
    var shadow: Bool = true
    var karaoke: Bool = true

    init() {}

    init(_ c: Config) {
        fontSize = CGFloat(max(12, c.fontSize))
        nearScale = CGFloat(min(0.9, max(0.35, c.nextLineScale)))
        weight = LyricStyle.weight(c.fontWeight)
        design = LyricStyle.design(c.fontDesign)
        color = LyricStyle.color(hex: c.textColor)
        dim = min(1, max(0.05, c.dimOpacity))
        shadow = c.shadow
        karaoke = c.karaokeFill
    }

    static func weight(_ s: String) -> Font.Weight {
        switch s.lowercased() {
        case "ultralight": return .ultraLight
        case "thin": return .thin
        case "light": return .light
        case "regular": return .regular
        case "medium": return .medium
        case "semibold": return .semibold
        case "heavy": return .heavy
        case "black": return .black
        default: return .bold
        }
    }

    static func design(_ s: String) -> Font.Design {
        switch s.lowercased() {
        case "serif": return .serif
        case "monospaced": return .monospaced
        case "default": return .default
        default: return .rounded
        }
    }

    static func color(hex: String) -> Color {
        var s = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if s.count == 6 { s += "FF" }
        guard s.count == 8, let v = UInt64(s, radix: 16) else { return .white }
        return Color(.sRGB,
                     red: Double((v >> 24) & 0xFF) / 255,
                     green: Double((v >> 16) & 0xFF) / 255,
                     blue: Double((v >> 8) & 0xFF) / 255,
                     opacity: Double(v & 0xFF) / 255)
    }
}

final class LyricsModel: ObservableObject {
    @Published private(set) var rows: [LyricRowItem] = []
    @Published private(set) var currentIndex: Int = 0
    @Published private(set) var serial = 0
    @Published private(set) var visible = false
    @Published private(set) var style = LyricStyle()
    @Published private(set) var statusText = ""

    private var lines: [LyricLine] = []

    // Playback clock, read by the view on every frame (not published: no re-render at 10 Hz).
    private var anchorPosition: Double = 0
    private var anchorDate = Date()
    private var playing = false
    private var lead: Double = 0.6

    /// The grow animation takes about a second; starting it this much earlier means the line
    /// is already full size `leadTime` seconds before it is sung.
    static let growTime = 0.45

    var hasLines: Bool { !lines.isEmpty }
    var currentLineText: String { currentIndex < lines.count ? lines[currentIndex].text : "" }
    var currentLineTime: Double { currentIndex < lines.count ? lines[currentIndex].time : 0 }
    var lineCount: Int { lines.count }

    func apply(_ c: Config) {
        let s = LyricStyle(c)
        if s != style { style = s }
    }

    func setVisible(_ v: Bool) {
        if v != visible { visible = v }
    }

    func showLoading(title: String) {
        setLines([LyricLine(time: 0, text: "♪  " + title)], status: "finding lyrics…")
    }

    func setLyrics(_ r: LyricsResult, title: String, duration: Double, showTitleWhenMissing: Bool) {
        let intro = LyricLine(time: 0, text: "♪  " + title)
        if let synced = r.synced {
            var ls = LyricsModel.parseLRC(synced)
            if !ls.isEmpty {
                if let first = ls.first, first.time > 1.5 { ls.insert(intro, at: 0) }
                setLines(ls, status: "")
                return
            }
        }
        if let plain = r.plain {
            let texts = plain.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !LyricsModel.isSectionLabel($0) }
            if !texts.isEmpty {
                // No timestamps: spread the lines evenly over the song.
                let d = duration > 0 ? duration : 240
                let start = d * 0.06
                let span = d * 0.88
                var ls = [intro]
                for (i, t) in texts.enumerated() {
                    ls.append(LyricLine(time: start + span * Double(i) / Double(texts.count), text: t))
                }
                setLines(ls, status: "lyrics are not time-synced")
                return
            }
        }
        setLines(showTitleWhenMissing ? [intro] : [],
                 status: r.instrumental ? "instrumental" : "no lyrics found")
    }

    /// position: song time (with the user's offset). lead: how early a line becomes current,
    /// so a singer can read it before it is sung.
    func update(position: Double, playing: Bool, lead: Double) {
        anchorPosition = position
        anchorDate = Date()
        self.playing = playing
        self.lead = max(0, lead)
        let idx = index(for: position + self.lead + LyricsModel.growTime)
        if idx != currentIndex { currentIndex = idx }
    }

    func position(at date: Date) -> Double {
        playing ? anchorPosition + date.timeIntervalSince(anchorDate) : anchorPosition
    }

    /// 0…1: how much of line i has been sung at this moment.
    func progress(line i: Int, at date: Date) -> Double {
        guard i >= 0, i < lines.count else { return 0 }
        let start = lines[i].time
        let end = i + 1 < lines.count ? lines[i + 1].time : start + 5
        let p = (position(at: date) - start) / max(0.4, end - start)
        return min(1, max(0, p))
    }

    private func setLines(_ ls: [LyricLine], status: String) {
        lines = ls
        serial += 1
        statusText = status
        currentIndex = index(for: anchorPosition + lead + LyricsModel.growTime)
        rows = ls.enumerated().map { i, l in
            LyricRowItem(id: serial * 100_000 + i, index: i,
                         text: l.text.isEmpty ? "•  •  •" : l.text)
        }
    }

    private func index(for p: Double) -> Int {
        guard !lines.isEmpty else { return 0 }
        var lo = 0, hi = lines.count - 1, ans = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= p { ans = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return ans
    }

    func rowID(_ index: Int) -> Int { serial * 100_000 + index }

    /// "[Chorus]", "[Verse 1]", "(Hook)" — structure markers, not lyrics.
    static func isSectionLabel(_ s: String) -> Bool {
        s.range(of: #"^[\[\(][^\]\)]{1,30}[\]\)]$"#, options: .regularExpression) != nil
    }

    static func parseLRC(_ s: String) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#) else { return [] }
        var out: [LyricLine] = []
        for raw in s.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            if isSectionLabel(text) { continue }
            for m in matches {
                let mm = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let ss = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append(LyricLine(time: mm * 60 + ss, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }
}

// MARK: - Views

/// Where each row's centre sits inside the column.
struct RowCenterKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// Teleprompter: every line in one column. The column slides so the current line's measured
/// centre sits in the middle of the area (no ScrollView: it ignores programmatic scrolling
/// when user scrolling is off, and does not render in screenshots).
struct LyricsView: View {
    @ObservedObject var model: LyricsModel
    @State private var centers: [Int: CGFloat] = [:]

    /// Critically damped spring: slow, no bounce, and it blends smoothly when lines come quickly.
    private let glide = Animation.spring(response: 1.1, dampingFraction: 1.0)

    var body: some View {
        GeometryReader { geo in
            let s = model.style
            let target = centers[model.currentIndex] ?? 0
            VStack(spacing: s.fontSize * 0.34) {
                ForEach(model.rows) { row in
                    LyricRowView(row: row, current: model.currentIndex, model: model,
                                 style: s, maxWidth: geo.size.width * 0.9)
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(
                                    key: RowCenterKey.self,
                                    value: [row.index: g.frame(in: .named("lyricColumn")).midY])
                            })
                }
            }
            .frame(width: geo.size.width)
            .fixedSize(horizontal: false, vertical: true)
            .coordinateSpace(name: "lyricColumn")
            .onPreferenceChange(RowCenterKey.self) { value in centers = value }
            .offset(y: geo.size.height / 2 - target)
            .animation(glide, value: model.currentIndex)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .mask(
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.18),
                    .init(color: .black, location: 0.82),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            )
            .overlay(alignment: .bottom) { StatusLine(model: model) }
            .opacity(model.visible ? 1 : 0)
            .animation(.easeInOut(duration: 0.6), value: model.visible)
        }
    }
}

/// Fixed slice around the current line (used for screenshots, where scroll views don't render).
struct StaticLyricsView: View {
    @ObservedObject var model: LyricsModel

    var body: some View {
        GeometryReader { geo in
            let s = model.style
            let lo = max(0, model.currentIndex - 3)
            let hi = min(model.rows.count, model.currentIndex + 4)
            VStack(spacing: s.fontSize * 0.34) {
                ForEach(lo < hi ? Array(model.rows[lo..<hi]) : []) { row in
                    LyricRowView(row: row, current: model.currentIndex, model: model,
                                 style: s, maxWidth: geo.size.width * 0.9)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .bottom) { StatusLine(model: model) }
        }
    }
}

struct StatusLine: View {
    @ObservedObject var model: LyricsModel
    var body: some View {
        let s = model.style
        if !model.statusText.isEmpty {
            Text(model.statusText)
                .font(.system(size: max(14, s.fontSize * 0.16), weight: .medium, design: s.design))
                .foregroundColor(s.color.opacity(0.45))
                .shadow(color: .black.opacity(s.shadow ? 0.5 : 0), radius: 4)
                .padding(.bottom, 48)
        }
    }
}

/// Reports a scaled height for its child so smaller rows really take less room,
/// and animates that height together with the visual scale.
struct ScaledHeightLayout: Layout {
    var scale: CGFloat

    var animatableData: CGFloat {
        get { scale }
        set { scale = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let v = subviews.first else { return .zero }
        let size = v.sizeThatFits(proposal)
        return CGSize(width: size.width, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let v = subviews.first else { return }
        let size = v.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        v.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                proposal: ProposedViewSize(width: bounds.width, height: size.height))
    }
}

struct LyricRowView: View {
    let row: LyricRowItem
    let current: Int
    let model: LyricsModel
    let style: LyricStyle
    let maxWidth: CGFloat

    private var distance: Int { row.index - current }

    /// One clear current line; the next one readable but obviously "coming up"; the rest faint.
    private var fade: Double {
        switch distance {
        case 0: return 1
        case 1: return 0.42
        case 2: return 0.24
        case 3...: return 0.14
        case -1: return 0.2
        case -2: return 0.12
        default: return 0.07
        }
    }

    private var scale: CGFloat {
        switch abs(distance) {
        case 0: return 1
        case 1: return style.nearScale
        default: return style.nearScale * 0.88
        }
    }

    var body: some View {
        let isCurrent = distance == 0
        let text = Text(row.text)
            .font(.system(size: style.fontSize, weight: style.weight, design: style.design))
        ScaledHeightLayout(scale: scale) {
            ZStack {
                // Not yet sung: a step below the sung part (only on the current line).
                text.foregroundColor(style.color)
                    .opacity(isCurrent && style.karaoke ? 0.72 : 1)
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !(isCurrent && style.karaoke))) { ctx in
                    text
                        .foregroundColor(style.color)
                        .mask(KaraokeMask(progress: isCurrent && style.karaoke
                                          ? model.progress(line: row.index, at: ctx.date) : 0))
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: maxWidth)
            // A soft glow marks the line being sung; the others only get a light shadow for contrast.
            .shadow(color: isCurrent ? style.color.opacity(0.35) : .clear, radius: style.fontSize * 0.18)
            .shadow(color: .black.opacity(style.shadow ? (isCurrent ? 0.65 : 0.35) : 0),
                    radius: style.fontSize * 0.07, x: 0, y: style.fontSize * 0.02)
            .scaleEffect(scale)
            .opacity(fade)
        }
        .animation(.spring(response: 1.05, dampingFraction: 1.0), value: distance)
    }
}

/// Left-to-right soft-edged fill.
struct KaraokeMask: View {
    let progress: Double
    var body: some View {
        if progress <= 0 {
            Color.clear
        } else if progress >= 1 {
            Color.black
        } else {
            let e = 0.05
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: max(0, progress - e)),
                .init(color: .clear, location: min(1, progress + e)),
                .init(color: .clear, location: 1),
            ], startPoint: .leading, endPoint: .trailing)
        }
    }
}
