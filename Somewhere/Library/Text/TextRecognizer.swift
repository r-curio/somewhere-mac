import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Reads the words in a picture with Vision, which runs on every Mac Somewhere does and sends nothing away.
enum TextRecognizer {
    enum Failure: Error { case unreadable }

    /// Vision shrinks a very tall picture until its words can't be read, so one is read a piece at a time.
    static let pieceHeight = 3_000
    /// How much of its neighbours each piece also sees, so no line is cut in half.
    static let overlap = 200
    /// Larger pictures are shrunk to this first, to keep memory in check.
    private static let maxPixelCount = 40_000_000.0
    /// Below this Vision is mostly guessing, as with leaves and brickwork.
    private static let minConfidence: Float = 0.4

    private static let recent = RecentResults<String>()

    /// The same as `text(inImageAt:)`, but for a picture read a moment ago without reading it again.
    static func recentText(inImageAt url: URL) throws -> String { try recent.value(for: url) { try text(inImageAt: $0) } }

    /// The words in the picture, a line each from the top. Empty when there are none.
    static func text(inImageAt url: URL) throws -> String {
        guard let image = image(at: url) else { throw Failure.unreadable }
        return try text(in: image)
    }

    static func text(in image: CGImage) throws -> String {
        let found = try pieces(height: image.height).map { piece -> [Line] in
            try autoreleasepool {
                let area = CGRect(x: 0, y: piece.seen.lowerBound, width: image.width, height: piece.seen.count)
                guard let part = image.cropping(to: area) else { throw Failure.unreadable }
                return try lines(in: part, at: area).filter { piece.keeps($0) }
            }
        }
        return joined(found).map(\.text).joined(separator: "\n")
    }

    /// A line of words, and where it is in the picture, measured from the top.
    struct Line: Equatable {
        var text: String
        var frame: CGRect
    }

    /// A stretch of rows, `owned` by this piece alone, and what it can see around them.
    struct Piece: Equatable {
        var seen: Range<Int>
        var owned: Range<Int>

        /// Keeps lines a little past its own rows too. Vision places the same line slightly differently
        /// in each piece, so with a sharp edge one that sits on it could be kept by neither.
        func keeps(_ line: Line) -> Bool {
            let slack = CGFloat(overlap / 2)
            return line.frame.midY >= CGFloat(owned.lowerBound) - slack && line.frame.midY < CGFloat(owned.upperBound) + slack
        }
    }

    static func pieces(height: Int) -> [Piece] {
        guard height > pieceHeight + overlap else { return [Piece(seen: 0..<height, owned: 0..<height)] }
        return stride(from: 0, to: height, by: pieceHeight).map { start -> Piece in
            let end = min(start + pieceHeight, height)
            return Piece(seen: max(0, start - overlap)..<min(height, end + overlap), owned: start..<end)
        }
    }

    /// The pieces' lines in order, without those the piece before has already given.
    static func joined(_ pieces: [[Line]]) -> [Line] {
        var all: [Line] = []
        var previous: [Line] = []
        for piece in pieces {
            all += piece.filter { line in
                !previous.contains { $0.frame.contains(CGPoint(x: line.frame.midX, y: line.frame.midY)) }
            }
            previous = piece
        }
        return all
    }

    private static func lines(in image: CGImage, at area: CGRect) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { found -> Line? in
            guard let best = found.topCandidates(1).first, best.confidence >= minConfidence else { return nil }
            // Vision gives shares of the piece, measured from the bottom.
            let box = found.boundingBox
            let frame = CGRect(
                x: area.minX + box.minX * area.width, y: area.minY + (1 - box.maxY) * area.height,
                width: box.width * area.width, height: box.height * area.height
            )
            return Line(text: best.string, frame: frame)
        }
    }

    /// The picture upright and near its full size, where small print is still sharp. A GIF's first frame.
    private static func image(at url: URL) -> CGImage? {
        if SVGImage.isSVG(url) { return SVGImage.image(at: url, maxPixelSize: 2_000) }
        guard let size = ImageMetrics.pixelSize(of: url) else { return nil }
        let scale = min(1, (maxPixelCount / (Double(size.width) * Double(size.height))).squareRoot())
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(Double(max(size.width, size.height)) * scale)),
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
