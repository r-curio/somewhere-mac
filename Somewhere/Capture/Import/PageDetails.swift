import Foundation

/// What a web page says about itself in its head, read without running or drawing the page.
struct PageDetails: Equatable, Sendable {
    var title = ""
    /// The page's own line or two about itself. Empty when it has none.
    var description = ""
    var image: URL?
    /// Best first.
    var icons: [URL] = []
    /// For a product, book, film or recipe.
    var details: LinkDetails?

    init(html: String, at address: URL) {
        var properties: [String: String] = [:]
        var base = address
        var found: [(url: URL, rank: Int)] = []

        let structuredData = Self.structuredData(in: html)
        // A page can show code or old markup that isn't its own.
        let html = html.replacing(Self.ignored, with: "")
        for match in html.matches(of: Self.tag) {
            let attributes = Self.attributes(String(match.output.2))
            switch match.output.1.lowercased() {
            case "base":
                if let url = attributes["href"].flatMap({ URL(string: $0, relativeTo: address) }) { base = url.absoluteURL }
            case "meta":
                guard let name = attributes["property"] ?? attributes["name"] ?? attributes["itemprop"], let content = attributes["content"], !content.isEmpty
                else { continue }
                // The first of each is the main one.
                if properties[name.lowercased()] == nil { properties[name.lowercased()] = content }
            default:
                let kinds = (attributes["rel"] ?? "").lowercased().split(separator: " ")
                guard let url = attributes["href"].flatMap({ Self.web($0, base: base) }) else { continue }
                if kinds.contains(where: { $0.hasPrefix("apple-touch-icon") }) {
                    found.append((url, 0))
                } else if kinds.contains("icon") {
                    found.append((url, 1))
                }
            }
        }

        let ownTitle = html.firstMatch(of: Self.titleTag).map { Self.decoded(String($0.output.1)) }
        title = (properties["og:title"] ?? properties["twitter:title"] ?? ownTitle ?? "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        description = properties["og:description"] ?? properties["description"] ?? ""
        image = ["og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src", "image"].lazy
            .compactMap { properties[$0].flatMap { Self.web($0, base: base) } }.first
        icons = found.sorted { $0.rank < $1.rank }.map(\.url)
        details = LinkDetails.read(structuredData: structuredData, meta: properties)
        if let standard = Self.web("/favicon.ico", base: address) { icons.append(standard) }
    }

    private static func web(_ address: String, base: URL) -> URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: base)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else { return nil }
        return url
    }

    /// The paragraphs of the page's text, without menus, buttons and other short lines around them.
    static func paragraphs(in html: String) -> [String] {
        let html = html.replacing(ignored, with: "")
        let text = html[(html.firstRange(of: /<(?i:article|main)\b/)?.lowerBound ?? html.startIndex)...]
        // Pages may leave out where a paragraph ends, so it also ends where something else starts.
        return text.split(separator: /<(?i:p)\b[^>]*>/, omittingEmptySubsequences: false).dropFirst().map { rest in
            let end = rest.firstRange(of: /<\/?(?i:p|div|section|article|main|aside|footer|nav|form|h[1-6]|[uod]l|table|pre|blockquote)\b/)?.lowerBound
            let words = rest[..<(end ?? rest.endIndex)].replacing(/<(?i:br)\b[^>]*>/, with: " ").replacing(/<[^>]*>/, with: "")
            return SearchMatch.singleLine(decoded(String(words)))
        }
        .filter { $0.count >= shortestParagraph }
    }

    private static let shortestParagraph = 40

    // MARK: - Reading HTML

    // Regular expressions aren't Sendable, so each is made when it is asked for.
    private static var ignored: Regex<Substring> { /<!--[\s\S]*?-->|<(?i:script|style|template|noscript|svg)\b[\s\S]*?<\/(?i:script|style|template|noscript|svg)\s*>/ }
    private static var tag: Regex<(Substring, Substring, Substring)> { /<((?i:meta|link|base))\b((?:[^>"']|"[^"]*"|'[^']*')*)>/ }
    /// Each script, comment and hidden part in the order they come, so a "<!--" inside a script
    /// starts no comment and a script inside a comment is skipped.
    private static var blocks: Regex<(Substring, Substring?, Substring?)> {
        /<(?i:script)\b([^>]*)>([\s\S]*?)<\/(?i:script)\s*>|<!--[\s\S]*?-->|<(?i:template|noscript)\b[\s\S]*?<\/(?i:template|noscript)\s*>/
    }

    /// The page's JSON-LD, leaving out any in comments or markup it doesn't show.
    private static func structuredData(in html: String) -> [String] {
        html.matches(of: blocks).lazy
            .filter { $0.output.1?.firstMatch(of: /(?i)type\s*=\s*["']?application\/ld\+json/) != nil }
            .compactMap { $0.output.2.map(String.init) }
            .prefix(20).map { $0 }
    }
    private static var titleTag: Regex<(Substring, Substring)> { /<(?i:title)\b[^>]*>([\s\S]*?)<\/(?i:title)\s*>/ }
    private static var attribute: Regex<(Substring, Substring, Substring?, Substring?, Substring?)> {
        /([a-zA-Z][a-zA-Z0-9:_\-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/
    }

    private static func attributes(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for match in text.matches(of: attribute) {
            let value = match.output.2 ?? match.output.3 ?? match.output.4 ?? ""
            result[match.output.1.lowercased()] = decoded(String(value))
        }
        return result
    }

    private static let names = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "hellip": "…",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "middot": "·", "bull": "•", "copy": "©", "reg": "®", "trade": "™",
        "laquo": "«", "raquo": "»", "eacute": "é", "egrave": "è", "agrave": "à", "uuml": "ü", "ouml": "ö", "auml": "ä", "ccedil": "ç",
    ]

    static func decoded(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(?:#[xX]([0-9a-fA-F]{1,6})|#([0-9]{1,7})|([a-zA-Z]{2,8}));/) { match in
            let code = match.output.1.flatMap { UInt32($0, radix: 16) } ?? match.output.2.flatMap { UInt32($0) }
            if let code { return Unicode.Scalar(code).map { String(Character($0)) } ?? String(match.output.0) }
            return match.output.3.flatMap { names[String($0)] } ?? String(match.output.0)
        }
    }
}
