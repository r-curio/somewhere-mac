import Foundation

/// Words saved from a page, as the library shows them. Text wrapped in quotation marks, or signed with
/// a dash ("— Simone Weil"), is a quote; anything else is a highlight. Worked out from the saved text
/// each time, so it needs nothing stored and older saves are sorted the same way.
enum SavedWords: Equatable {
    case highlight(String)
    /// The words without their outer quotation marks, which the card draws itself.
    case quote(String, speaker: String?)

    init(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let (body, speaker) = Self.signature(of: text)
        if let words = Self.unquoted(body) {
            self = .quote(words, speaker: speaker)
        } else if let speaker, !body.isEmpty {
            // Signed but not in quotation marks, as in "Stay curious\n— Ada".
            self = .quote(body, speaker: speaker)
        } else {
            self = .highlight(text)
        }
    }

    var words: String {
        switch self {
        case .highlight(let words), .quote(let words, _): words
        }
    }

    /// Each opening mark, and the marks that may close it.
    private static let closers: [Character: Set<Character>] = [
        "\"": ["\""], "“": ["”", "“"], "„": ["“", "”"], "‘": ["’"], "'": ["'"],
        "«": ["»"], "»": ["«"], "‹": ["›"], "「": ["」"], "『": ["』"],
    ]
    private static let dashes: Set<Character> = ["—", "–", "―", "-", "~"]
    /// Longer than this, a signature is more likely a sentence.
    private static let longestSpeaker = 80

    /// Splits off who said it: a last line starting with a dash, or a dash just after the closing mark.
    private static func signature(of text: String) -> (body: String, speaker: String?) {
        if let lineBreak = text.lastIndex(where: \.isNewline),
           let speaker = speaker(text[text.index(after: lineBreak)...]) {
            let body = text[..<lineBreak]
            // In a list, every line starts with a dash and the last one is just the last item.
            let isList = body.split(whereSeparator: \.isNewline).contains { line in
                line.drop(while: \.isWhitespace).first.map(dashes.contains) == true
            }
            if !isList { return (body.trimmingCharacters(in: .whitespacesAndNewlines), speaker) }
        }
        // “…” — Name, on one line.
        let closing = Set(closers.values.joined())
        var index = text.endIndex
        while index > text.startIndex {
            index = text.index(before: index)
            guard closing.contains(text[index]) else { continue }
            let after = text[text.index(after: index)...]
            let rest = after.drop(while: { $0 == " " })
            guard rest.first.map(dashes.contains) == true, let speaker = speaker(rest) else { break }
            return (String(text[...index]), speaker)
        }
        return (text, nil)
    }

    private static func speaker(_ line: Substring) -> String? {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard let first = line.first, dashes.contains(first) else { return nil }
        let name = line.drop(while: dashes.contains).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= longestSpeaker, name.first?.isLetter == true else { return nil }
        return name
    }

    /// The words inside the outer quotation marks, or `nil` when they aren't wrapped in a matching pair.
    /// A full stop or comma just after the closing mark, as in “Done”., is kept with the words.
    private static func unquoted(_ text: String) -> String? {
        guard let open = text.first, let close = closers[open], text.count > 2 else { return nil }
        var inner = text.dropFirst()
        var after = ""
        if let last = inner.last, ".,;!?".contains(last), inner.dropLast().last.map(close.contains) == true {
            after = String(last)
            inner = inner.dropLast()
        }
        guard let last = inner.last, close.contains(last) else { return nil }
        let words = (inner.dropLast() + after).trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : words
    }
}
