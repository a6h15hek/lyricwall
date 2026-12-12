import AppKit
import SwiftUI

/// Renders what LyricWall draws, on top of the wallpaper, to PNG files.
/// No Screen Recording permission is needed: the lyrics come from our own view, the
/// background from the wallpaper image file.
@MainActor
enum Snapshot {
    struct Output {
        let composite: URL
        let layer: URL
    }

    static func save(model: LyricsModel, lyricsFrame: NSRect, screen: NSScreen, to dir: URL, baseName: String) -> Output? {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scale: CGFloat = 2

        // 1. The lyrics layer (transparent), exactly the size of the lyrics window.
        let renderer = ImageRenderer(content:
            StaticLyricsView(model: model)
                .frame(width: lyricsFrame.width, height: lyricsFrame.height))
        renderer.scale = scale
        guard let layer = renderer.cgImage else { return nil }
        let layerURL = dir.appendingPathComponent("\(baseName)-layer.png")
        writePNG(layer, to: layerURL)

        // 2. Wallpaper + lyrics, the size of the whole screen.
        let sf = screen.frame
        let w = Int(sf.width * scale), h = Int(sf.height * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if let url = NSWorkspace.shared.desktopImageURL(for: screen),
           let img = NSImage(contentsOf: url),
           let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            // aspect-fill like the Desktop does by default
            let iw = CGFloat(cg.width), ih = CGFloat(cg.height)
            let k = max(CGFloat(w) / iw, CGFloat(h) / ih)
            let dw = iw * k, dh = ih * k
            ctx.draw(cg, in: CGRect(x: (CGFloat(w) - dw) / 2, y: (CGFloat(h) - dh) / 2, width: dw, height: dh))
        }
        let lx = (lyricsFrame.minX - sf.minX) * scale
        let ly = (lyricsFrame.minY - sf.minY) * scale
        ctx.draw(layer, in: CGRect(x: lx, y: ly, width: lyricsFrame.width * scale, height: lyricsFrame.height * scale))
        guard let composite = ctx.makeImage() else { return nil }
        let compositeURL = dir.appendingPathComponent("\(baseName).png")
        writePNG(composite, to: compositeURL)

        // 3. Geometry, for anyone compositing the layer onto a real screen capture.
        let meta: [String: Any] = [
            "scale": Double(scale),
            "screen": [sf.minX, sf.minY, sf.width, sf.height].map { Double($0) },
            "lyrics": [lyricsFrame.minX, lyricsFrame.minY, lyricsFrame.width, lyricsFrame.height].map { Double($0) },
        ]
        if let data = try? JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted]) {
            try? data.write(to: dir.appendingPathComponent("\(baseName).json"))
        }
        return Output(composite: compositeURL, layer: layerURL)
    }

    private static func writePNG(_ image: CGImage, to url: URL) {
        let rep = NSBitmapImageRep(cgImage: image)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
