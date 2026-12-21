import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Works out what a file is from how it starts, for files whose name doesn't say.
enum FileSniffer {
    static func type(of url: URL) -> UTType? {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let identifier = CGImageSourceGetType(source) as String?,
           let type = UTType(identifier) {
            return type
        }
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let start = try? file.read(upToCount: 1024) else { return nil }
        // Some PDFs have a few stray bytes first, which readers put up with.
        if start.range(of: Data("%PDF-".utf8)) != nil { return .pdf }
        return videoType(start) ?? (SVGImage.looksLikeSVG(url) ? .svg : nil)
    }

    /// A video's container. Only the ones that macOS or WebKit can play.
    static func videoType(_ start: Data) -> UTType? {
        let start = Data(start)
        func word(_ offset: Int) -> String {
            start.count >= offset + 4 ? String(decoding: start[offset..<offset + 4], as: UTF8.self) : ""
        }
        switch word(4) {
        case "ftyp":
            let brand = word(8)
            if brand == "qt  " { return .quickTimeMovie }
            // Pictures and sound use the same container.
            let others = ["M4A ", "M4B ", "avif", "avis", "heic", "heix", "hevc", "mif1", "msf1"]
            return others.contains(brand) ? nil : .mpeg4Movie
        case "moov", "mdat", "wide", "skip":
            return .quickTimeMovie
        default:
            break
        }
        if start.starts(with: [0x1A, 0x45, 0xDF, 0xA3]), start.prefix(64).range(of: Data("webm".utf8)) != nil {
            return UTType(filenameExtension: "webm")
        }
        return word(0) == "RIFF" && word(8) == "AVI " ? .avi : nil
    }
}
