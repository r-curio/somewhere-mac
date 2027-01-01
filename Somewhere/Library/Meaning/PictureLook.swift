import Foundation
import Vision

/// What Vision makes of a picture. It runs on the Mac and sends nothing away.
struct PictureLook: Sendable {
    /// What it shows, such as "beach" or "poster", the surest first. Empty when nothing is sure enough.
    var labels: [String]
    /// How it looks as a whole, to compare with other pictures.
    var embedding: Embedding

    private static let labelLimit = 8
    /// Embeddings can only be compared with others of the same revision.
    static let revision = VNGenerateImageFeaturePrintRequestRevision2

    enum Failure: Error { case nothingSeen }

    private static let recent = RecentResults<PictureLook>()

    /// The same, but for a picture looked at a moment ago without looking again.
    static func of(imageAt url: URL) throws -> PictureLook { try recent.value(for: url) { try PictureLook(imageAt: $0) } }

    init(labels: [String], embedding: Embedding) {
        self.labels = labels
        self.embedding = embedding
    }

    init(imageAt url: URL) throws {
        let classify = VNClassifyImageRequest()
        let describe = VNGenerateImageFeaturePrintRequest()
        describe.revision = Self.revision
        try VNImageRequestHandler(url: url).perform([classify, describe])
        guard let embedding = Embedding(data: describe.results?.first?.data) else { throw Failure.nothingSeen }
        self.embedding = embedding
        // Vision scores all of its thousand or so labels. This keeps those it is right about four times in five,
        // without the ones it is barely sure of itself.
        labels = (classify.results ?? []).filter { $0.confidence >= 0.1 && $0.hasMinimumRecall(0.01, forPrecision: 0.8) }
            .prefix(Self.labelLimit)
            .map { $0.identifier.replacing("_", with: " ") }
    }
}
