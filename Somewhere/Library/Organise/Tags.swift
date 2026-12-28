import Foundation

/// Tag rules: how typed text becomes a tag, and what to suggest while typing.
/// Tags added by hand and by AI are the same strings, so nothing here tells them apart.
enum Tags {
    /// A tag and how many items have it.
    struct Count: Equatable, Sendable {
        var name: String
        var count: Int
    }

    /// The typed text without its "#" and stray spaces, or `nil` if nothing is left.
    static func normalised(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = String(words.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    static func matches(_ lhs: String, _ rhs: String) -> Bool {
        lhs.compare(rhs, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// Adds a tag unless the item already has it in any spelling.
    static func adding(_ tag: String, to tags: [String]) -> [String] {
        tags.contains { matches($0, tag) } ? tags : tags + [tag]
    }

    static func removing(_ tag: String, from tags: [String]) -> [String] {
        tags.filter { !matches($0, tag) }
    }

    static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Every tag in the library, most used first. Spellings that differ only in case count as one.
    static func counts(in items: [Item]) -> [Count] {
        var counts: [String: Count] = [:]
        for item in items {
            for tag in item.tags {
                let key = key(tag)
                counts[key, default: Count(name: tag, count: 0)].count += 1
            }
        }
        return counts.values.sorted {
            $0.count != $1.count ? $0.count > $1.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Existing tags to offer for `text`, leaving out ones the item has. Tags that start
    /// with the text come before tags that only contain it; each group keeps its order.
    static func suggestions(for text: String, from all: [String], excluding current: [String], limit: Int = 5) -> [String] {
        let available = all.filter { tag in !current.contains { matches($0, tag) } }
        guard let query = normalised(text) else { return Array(available.prefix(limit)) }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let starting = available.filter { $0.range(of: query, options: options.union(.anchored)) != nil }
        let containing = available.filter { $0.range(of: query, options: options) != nil && !starting.contains($0) }
        return Array((starting + containing).prefix(limit))
    }
}
