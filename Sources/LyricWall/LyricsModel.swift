import SwiftUI
import AppKit

struct LyricLine {
    let time: Double
    let text: String
}

struct DisplayLine: Identifiable, Equatable {
    let id: Int
    let text: String
    let distance: Int   // 0 = current line, -1 = previous, +1 = next …
}

struct LyricStyle: Equatable {
    var fontSize: CGFloat = 100
    var otherScale: CGFloat = 0.5
    var weight: Font.Weight = .bold
    var design: Font.Design = .rounded
    var color: Color = .white
    var dim: Double = 0.45
    var shadow: Bool = true
    var before: Int = 2
    var after: Int = 2

    init() {}

    init(_ c: Config) {
        fontSize = CGFloat(max(12, c.fontSize))
        otherScale = CGFloat(min(1, max(0.2, c.otherLineScale)))
        weight = LyricStyle.weight(c.fontWeight)
        design = LyricStyle.design(c.fontDesign)
        color = LyricStyle.color(hex: c.textColor)
        dim = min(1, max(0.05, c.dimOpacity))
        shadow = c.shadow
        before = min(6, max(0, c.linesBefore))
        after = min(6, max(0, c.linesAfter))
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
    @Published private(set) var display: [DisplayLine] = []
    @Published private(set) var currentIndex: Int = Int.min
    @Published private(set) var visible = false
    @Published private(set) var style = LyricStyle()
    @Published private(set) var statusText = ""

    private var lines: [LyricLine] = []
    private var serial = 0
    private var lastPosition: Double = 0

    var hasLines: Bool { !lines.isEmpty }

    func apply(_ c: Config) {
        let s = LyricStyle(c)
        if s != style {
            style = s
            rebuild()
        }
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
                .filter { !$0.isEmpty }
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

    func update(position: Double) {
        lastPosition = position
        let idx = index(for: position)
        if idx != currentIndex {
            currentIndex = idx
            rebuild()
        }
    }

    private func setLines(_ ls: [LyricLine], status: String) {
        lines = ls
        serial += 1
        statusText = status
        currentIndex = index(for: lastPosition)
        rebuild()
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

    private func rebuild() {
        guard !lines.isEmpty else {
            if !display.isEmpty { display = [] }
            return
        }
        let idx = max(0, currentIndex)
        var out: [DisplayLine] = []
        for i in (idx - style.before)...(idx + style.after) {
            var text = ""
            if i >= 0 && i < lines.count {
                text = lines[i].text.isEmpty ? "♪" : lines[i].text
            }
            out.append(DisplayLine(id: serial * 100_000 + i + 1_000, text: text, distance: i - idx))
        }
        if out != display { display = out }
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
            for m in matches {
                let mm = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let ss = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append(LyricLine(time: mm * 60 + ss, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }
}

// MARK: - View

struct LyricsView: View {
    @ObservedObject var model: LyricsModel

    var body: some View {
        GeometryReader { geo in
            let s = model.style
            VStack(spacing: s.fontSize * 0.28) {
                ForEach(model.display) { line in
                    LineView(line: line, style: s, maxWidth: geo.size.width * 0.88)
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .bottom) {
                if !model.statusText.isEmpty {
                    Text(model.statusText)
                        .font(.system(size: max(14, s.fontSize * 0.16), weight: .medium, design: s.design))
                        .foregroundColor(s.color.opacity(0.45))
                        .shadow(color: .black.opacity(s.shadow ? 0.5 : 0), radius: 4)
                        .padding(.bottom, 48)
                }
            }
            .opacity(model.visible ? 1 : 0)
            .animation(.easeInOut(duration: 0.6), value: model.visible)
            .animation(.spring(response: 0.6, dampingFraction: 0.86), value: model.currentIndex)
        }
    }
}

struct LineView: View {
    let line: DisplayLine
    let style: LyricStyle
    let maxWidth: CGFloat

    var body: some View {
        let isCurrent = line.distance == 0
        let size = isCurrent ? style.fontSize : style.fontSize * style.otherScale
        let fade = isCurrent ? 1.0 : max(0.1, style.dim - Double(abs(line.distance) - 1) * 0.15)
        Text(line.text.isEmpty ? " " : line.text)
            .font(.system(size: size, weight: isCurrent ? style.weight : .semibold, design: style.design))
            .foregroundColor(style.color)
            .opacity(fade)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: maxWidth)
            .shadow(color: .black.opacity(style.shadow ? 0.55 : 0), radius: size * 0.08, x: 0, y: size * 0.02)
    }
}
