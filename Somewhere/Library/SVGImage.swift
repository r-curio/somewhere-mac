import AppKit
import UniformTypeIdentifiers

/// SVG drawings. ImageIO, which reads every other picture, can't read them, but AppKit can.
/// It only draws: scripts in the file don't run and nothing is fetched from the web.
enum SVGImage {
    static func isSVG(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "svg"
    }

    /// Whether a file whose name doesn't say holds an SVG: its outermost element is `<svg>`. A web page
    /// or a code file with a drawing somewhere inside doesn't count.
    static func looksLikeSVG(_ url: URL) -> Bool {
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        guard let start = try? file.read(upToCount: 16_384) else { return false }
        // Not `String(data:encoding:)`, which fails when the cut lands inside a character.
        var rest = String(decoding: start, as: UTF8.self)[...]
        if rest.first == "\u{FEFF}" { rest.removeFirst() }
        while true {
            rest = rest.drop(while: \.isWhitespace)
            let lead = rest.prefix(9).lowercased()
            if lead.hasPrefix("<svg") { return rest.dropFirst(4).first.map { $0.isWhitespace || $0 == ">" } ?? false }
            // What may come before it, each of which is skipped whole.
            let end: String
            if lead.hasPrefix("<?") {
                end = "?>"
            } else if lead.hasPrefix("<!--") {
                end = "-->"
            } else if lead.hasPrefix("<!doctype") {
                guard rest.dropFirst(9).drop(while: \.isWhitespace).prefix(3).lowercased() == "svg" else { return false }
                // Its own definitions come in brackets, and have ">" in them.
                let tagEnd = rest.firstIndex(of: ">") ?? rest.endIndex
                let pattern = rest[..<tagEnd].contains("[") ? #"\]\s*>"# : ">"
                guard let close = rest.range(of: pattern, options: .regularExpression) else { return false }
                rest = rest[close.upperBound...]
                continue
            } else {
                return false
            }
            guard let close = rest.dropFirst(2).range(of: end) else { return false }
            rest = rest[close.upperBound...]
        }
    }

    /// The size the drawing asks for.
    static func pixelSize(of url: URL) -> PixelSize? {
        guard let size = drawing(at: url)?.size else { return nil }
        return PixelSize(width: max(1, Int(size.width.rounded())), height: max(1, Int(size.height.rounded())))
    }

    /// The file can ask for any size at all, so ones no picture has are refused.
    private static func drawing(at url: URL) -> NSImage? {
        guard let drawing = NSImage(contentsOf: url) else { return nil }
        let sides = 0.01...1_000_000.0
        return sides.contains(drawing.size.width) && sides.contains(drawing.size.height) ? drawing : nil
    }

    /// Drawn so its longest side is `maxPixelSize`. A drawing is sharp at any size, so small ones are enlarged.
    static func image(at url: URL, maxPixelSize: Int) -> CGImage? {
        guard let drawing = drawing(at: url) else { return nil }
        let scale = CGFloat(maxPixelSize) / max(drawing.size.width, drawing.size.height)
        let width = max(1, Int((drawing.size.width * scale).rounded()))
        let height = max(1, Int((drawing.size.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawing.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
