import Foundation
import Vision

/// Names what a picture shows, such as "beach" or "poster", with Vision. It runs on the Mac and sends nothing away.
enum ImageLabeler {
    static let limit = 8

    /// The surest first. Empty when nothing is sure enough.
    static func labels(inImageAt url: URL) throws -> [String] {
        let request = VNClassifyImageRequest()
        try VNImageRequestHandler(url: url).perform([request])
        // Vision scores all of its thousand or so labels. This keeps those it is right about nine times in ten.
        return (request.results ?? []).filter { $0.hasMinimumRecall(0.01, forPrecision: 0.9) }
            .prefix(limit)
            .map { $0.identifier.replacing("_", with: " ") }
    }
}
