import Foundation

/// Turns whatever is typed in the search field into an FTS5 query that can't be a syntax error.
enum SearchQuery {
    /// Every word must match, the last one by its beginning. `nil` when there is nothing to look for.
    ///
    /// Each word is quoted, which makes FTS5 read operators and punctuation inside it as plain
    /// text. A word like `example.com` becomes a phrase, so its parts must be next to each other.
    static func match(for text: String) -> String? {
        let words = text.unicodeScalars
            // Control characters too: a NUL would cut the query short in the middle of a quote.
            .split { $0.properties.isWhitespace || $0.properties.generalCategory == .control }
            // A word with nothing to look up, such as "&" or an emoji, is ignored rather than never found.
            .filter { $0.contains(where: isSearchable) }
            .map(quoted)
        return words.isEmpty ? nil : words.joined(separator: " ") + "*"
    }

    /// Doubles quotes one scalar at a time: to `String`, a quote followed by a combining accent
    /// is a different character and would slip through.
    private static func quoted(_ word: Substring.UnicodeScalarView) -> String {
        var result = String.UnicodeScalarView("\"".unicodeScalars)
        for scalar in word {
            if scalar == "\"" { result.append(scalar) }
            result.append(scalar)
        }
        result.append("\"")
        return String(result)
    }

    /// The characters the index's `unicode61` tokenizer keeps: letters, numbers and private use.
    private static func isSearchable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber, .privateUse:
            true
        default:
            false
        }
    }
}
