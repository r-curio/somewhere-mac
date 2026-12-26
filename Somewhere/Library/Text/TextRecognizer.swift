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

    /// The words in the picture, a line each from the top. Empty when there are none.
    static func text(inImageAt url: URL) throws -> String {
        guard let image = image(at: url) else { throw Failure.unreadable }
        return try text(in: image)
    }

    static func text(in image: CGImage) throws -> String {
        try pieces(height: image.height).flatMap { piece -> [String] in
            try autoreleasepool {
                let area = CGRect(x: 0, y: piece.seen.lowerBound, width: image.width, height: piece.seen.count)
                guard let part = image.cropping(to: area) else { throw Failure.unreadable }
                return try lines(in: part).compactMap { line -> String? in
                    // From Vision's share of the piece, measured from the bottom, to rows of the picture.
                    let middle = Double(piece.seen.lowerBound) + (1 - line.middle) * Double(piece.seen.count)
                    return piece.owned.contains(Int(middle)) ? line.text : nil
                }
            }
        }.joined(separator: "\n")
    }

    /// A stretch of rows. Neighbours see some of the same ones, but each row is owned by one piece,
    /// which is the one that reports a line there.
    struct Piece: Equatable {
        var seen: Range<Int>
        var owned: Range<Int>
    }

    static func pieces(height: Int) -> [Piece] {
        guard height > pieceHeight + overlap else { return [Piece(seen: 0..<height, owned: 0..<height)] }
        return stride(from: 0, to: height, by: pieceHeight).map { start in
            let end = min(start + pieceHeight, height)
            return Piece(seen: max(0, start - overlap)..<min(height, end + overlap), owned: start..<end)
        }
    }

    private struct Line {
        var text: String
        /// Its share of the way up the picture.
        var middle: Double
    }

    private static func lines(in image: CGImage) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { found -> Line? in
            guard let best = found.topCandidates(1).first, best.confidence >= minConfidence else { return nil }
            return Line(text: best.string, middle: Double(found.boundingBox.midY))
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
