import Foundation

/// Shows why a result was found: which words of it match, and the part of it they're in.
enum SearchMatch {
    /// Where an item's words matched, besides its title.
    enum Place: Equatable {
        case words(String)
        case address(String)
        case tag(String)
    }

    private static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    /// Longer than this and the beginning is cut, so the match is in view.
    private static let leadIn = 48

    /// The typed words, without punctuation around them.
    static func words(in query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .alphanumerics.inverted) }
            .filter { !$0.isEmpty }
    }

    /// Where the words start something in `text`. Matches inside a word aren't marked,
    /// because the index doesn't find those.
    static func ranges(of words: [String], in text: String) -> [Range<String.Index>] {
        words.flatMap { word in
            var found: [Range<String.Index>] = []
            var start = text.startIndex
            while let range = text.range(of: word, options: options, range: start..<text.endIndex) {
                let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
                if before.map({ !$0.isLetter && !$0.isNumber }) ?? true { found.append(range) }
                start = range.upperBound
            }
            return found
        }
    }

    /// What to show under the title: the first place the words match, or failing that (the title
    /// or a picture label matched) the first thing there is. The address only when it matches or is all there is.
    static func place(for words: [String], in item: Item, title: String) -> Place? {
        let text = [item.text, item.note, item.summary, item.ai.ocrText].compactMap { $0.map(singleLine) }.filter { !$0.isEmpty && $0 != title }
        var places = text.map(Place.words)
        if let url = item.source.url { places.append(.address(ItemDetailText.address(url))) }
        places += item.tags.map(Place.tag)
        let match = places.first { !ranges(of: words, in: $0.text).isEmpty }
        let fallback = places.first { if case .tag = $0 { false } else { true } }
        guard let place = match ?? fallback else { return nil }
        guard case .words(let text) = place else { return place }
        return .words(excerpt(of: text, around: ranges(of: words, in: text).map(\.lowerBound).min()))
    }

    static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func excerpt(of text: String, around match: String.Index?) -> String {
        guard let match, text.distance(from: text.startIndex, to: match) > leadIn else { return text }
        let cut = text.index(match, offsetBy: -leadIn / 2)
        let start = text[cut..<match].firstIndex(of: " ").map { text.index(after: $0) } ?? match
        return "…" + text[start...]
    }
}

extension SearchMatch.Place {
    var text: String {
        switch self {
        case .words(let text), .address(let text), .tag(let text): text
        }
    }
}
