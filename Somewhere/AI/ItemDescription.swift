import Foundation
import PDFKit

/// A save in words, for a language model to read.
struct ItemDescription: Equatable, Sendable {
    /// For everything below together. Enough to name something by, quick to read for a small model, and little
    /// to pay for.
    static let maxLength = 2_000

    /// A line for each thing known. `nil` when there is nothing to go on but its type.
    let text: String?

    /// `document` is what a PDF says.
    init(_ item: Item, document: String? = nil) {
        let page = item.source.url.flatMap { $0.isFileURL ? nil : ($0.host(percentEncoded: false) ?? "") + $0.path(percentEncoded: false) }
        var room = Self.maxLength
        // What says most in the fewest words comes first, as the last ones are cut short.
        let known = [
            ("Title", item.title), ("Page", page), ("The picture shows", item.ai.imageLabels.joined(separator: ", ")), ("Note", item.note),
            ("Text", item.text ?? document), ("Words in the picture", item.ai.ocrText),
        ].compactMap { name, value -> String? in
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(room), !value.isEmpty else { return nil }
            room -= value.count
            return "\(name): \(value)"
        }
        text = known.isEmpty ? nil : (["Type: \(item.type.rawValue)"] + known).joined(separator: "\n")
    }

    /// Something to try a model with.
    static let sample = ItemDescription(Item(type: .note, text: "Lemon cake: three eggs, two lemons, flour and sugar"))

    /// The words at the start of a PDF, a little over `length` of them. `nil` for one that is locked, damaged or
    /// only pictures.
    static func words(inPDFAt url: URL, length: Int = maxLength) -> String? {
        guard let document = PDFDocument(url: url), !document.isLocked else { return nil }
        var words = ""
        for index in 0..<document.pageCount where words.count < length {
            words += (document.page(at: index)?.string ?? "") + "\n"
        }
        return words.contains { !$0.isWhitespace } ? words : nil
    }
}
