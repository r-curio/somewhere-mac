import Foundation
import PDFKit

/// A save in words, for a language model to read.
struct ItemDescription: Equatable, Sendable {
    /// Apple's model has about 4,000 tokens for what it is told and what it answers. A character can be a
    /// whole one, as in Chinese, so this is for everything below together.
    static let maxLength = 2_000

    /// A line for each thing known. `nil` when there is nothing to go on but its type.
    let text: String?

    /// `labels` say what its picture shows, and `document` is what a PDF says.
    init(_ item: Item, labels: [String] = [], document: String? = nil) {
        let page = item.source.url.flatMap { $0.isFileURL ? nil : ($0.host(percentEncoded: false) ?? "") + $0.path(percentEncoded: false) }
        var room = Self.maxLength
        // What says most in the fewest words comes first, as the last ones are cut short.
        let known = [
            ("Title", item.title), ("Page", page), ("The picture shows", labels.joined(separator: ", ")), ("Note", item.note),
            ("Text", item.text ?? document), ("Words in the picture", item.ai.ocrText),
        ].compactMap { name, value -> String? in
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(room), !value.isEmpty else { return nil }
            room -= value.count
            return "\(name): \(value)"
        }
        text = known.isEmpty ? nil : (["Type: \(item.type.rawValue)"] + known).joined(separator: "\n")
    }

    /// The words at the start of a PDF. `nil` for one that is locked, damaged or only pictures.
    static func words(inPDFAt url: URL) -> String? {
        guard let document = PDFDocument(url: url), !document.isLocked else { return nil }
        var words = ""
        for index in 0..<document.pageCount where words.count < maxLength {
            words += (document.page(at: index)?.string ?? "") + "\n"
        }
        return words.contains { !$0.isWhitespace } ? words : nil
    }
}
