import Foundation

/// What matters about a product, book, film or recipe, as its page describes itself. Shown on the
/// link's card. Only what the page states: nothing is looked up elsewhere.
struct LinkDetails: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case product, book, film, recipe
    }

    var kind: Kind
    /// Ready to show, such as "£24.00".
    var price: String?
    /// The brand or shop, for a product.
    var shop: String?
    /// The author of a book, or the director of a film.
    var author: String?
    var year: String?
    /// A recipe's total time, such as "1 hr 15 min".
    var time: String?
    /// How much a recipe makes, such as "Serves 4".
    var yield: String?

    /// The two parts a card shows, most important first. Empty when there is nothing to show.
    var summary: [String] {
        let parts: [String?] = switch kind {
        case .product: [price, shop]
        case .book: [author, year]
        case .film: [year, author]
        case .recipe: [time, yield]
        }
        return parts.compactMap { $0 }
    }

    // MARK: - Reading a page

    private static let maxLength = 80

    /// From a page's JSON-LD blocks and its meta tags (names lower-cased), or `nil` for an ordinary page.
    static func read(structuredData: [String], meta: [String: String]) -> LinkDetails? {
        let things = structuredData.prefix(20).flatMap { text -> [[String: Any]] in
            // Many sites leave line breaks and tabs inside strings, which strict JSON doesn't allow.
            let text = text.replacing(/[\n\r\t]/, with: " ")
            guard let data = text.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return [] }
            return flattened(json)
        }
        for thing in things {
            if let details = details(of: thing, meta: meta), !details.summary.isEmpty { return details }
        }
        return fromMeta(meta)
    }

    /// Every object, including those in a `@graph` or a list.
    private static func flattened(_ json: Any, depth: Int = 0) -> [[String: Any]] {
        guard depth < 4 else { return [] }
        if let list = json as? [Any] { return list.flatMap { flattened($0, depth: depth + 1) } }
        guard let object = json as? [String: Any] else { return [] }
        return [object] + (object["@graph"].map { flattened($0, depth: depth + 1) } ?? [])
    }

    private static func types(of thing: [String: Any]) -> [String] {
        let value = thing["@type"]
        // Also written as "https://schema.org/Product" or "schema:Product".
        return ((value as? [Any]) ?? [value as Any]).compactMap { ($0 as? String)?.lowercased() }
            .map { String($0.split(whereSeparator: { $0 == "/" || $0 == ":" }).last ?? "") }
    }

    private static func details(of thing: [String: Any], meta: [String: String]) -> LinkDetails? {
        let types = types(of: thing)
        if types.contains(where: { ["product", "productgroup", "individualproduct"].contains($0) }) {
            let shop = name(thing["brand"]) ?? name(thing["manufacturer"]) ?? meta["og:site_name"].map(clean)
            return LinkDetails(kind: .product, price: price(thing["offers"]) ?? metaPrice(meta), shop: shop)
        }
        if types.contains("book") {
            return LinkDetails(kind: .book, author: names(thing["author"]), year: year(thing["datePublished"] ?? thing["copyrightYear"]))
        }
        if types.contains(where: { ["movie", "tvseries", "film"].contains($0) }) {
            return LinkDetails(kind: .film, author: names(thing["director"]), year: year(thing["datePublished"] ?? thing["dateCreated"] ?? thing["startDate"]))
        }
        if types.contains("recipe") {
            let duration = duration(thing["totalTime"]) ?? duration(thing["cookTime"])
            return LinkDetails(kind: .recipe, time: duration, yield: recipeYield(thing["recipeYield"]))
        }
        return nil
    }

    private static func fromMeta(_ meta: [String: String]) -> LinkDetails? {
        let type = meta["og:type"]?.lowercased() ?? ""
        if type.hasPrefix("product") || meta["product:price:amount"] != nil, let price = metaPrice(meta) {
            return LinkDetails(kind: .product, price: price, shop: meta["og:site_name"].map(clean))
        }
        if type == "video.movie", let year = year(meta["video:release_date"]) {
            return LinkDetails(kind: .film, year: year)
        }
        return nil
    }

    // MARK: - Values

    private static func clean(_ text: String) -> String {
        String(PageDetails.decoded(text).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(maxLength))
    }

    private static func name(_ value: Any?) -> String? {
        if let list = value as? [Any] { return list.lazy.compactMap { name($0) }.first }
        let text = (value as? String) ?? ((value as? [String: Any])?["name"] as? String)
        return text.map(clean).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func names(_ value: Any?) -> String? {
        let all = ((value as? [Any]) ?? [value as Any]).compactMap { name($0) }
        guard let first = all.first else { return nil }
        return all.count > 1 ? String(localized: "\(first) and others") : first
    }

    private static func year(_ value: Any?) -> String? {
        let text = (value as? String) ?? (value as? Int).map(String.init)
        return text?.firstMatch(of: /\b(1[0-9]{3}|20[0-9]{2})\b/).map { String($0.output.1) }
    }

    private static func price(_ value: Any?) -> String? {
        if let list = value as? [Any] { return list.lazy.compactMap { price($0) }.first }
        guard let offer = value as? [String: Any] else { return nil }
        let currency = offer["priceCurrency"] as? String
            ?? ((offer["priceSpecification"] as? [String: Any])?["priceCurrency"] as? String)
        let amounts = [offer["price"], offer["lowPrice"], (offer["priceSpecification"] as? [String: Any])?["price"]]
        if let shown = amounts.lazy.compactMap({ formatted($0, currency: currency) }).first { return shown }
        return price(offer["offers"])
    }

    private static func metaPrice(_ meta: [String: String]) -> String? {
        formatted(meta["product:price:amount"] ?? meta["og:price:amount"], currency: meta["product:price:currency"] ?? meta["og:price:currency"])
    }

    static func formatted(_ amount: Any?, currency: String?) -> String? {
        let number: Double? = switch amount {
        case let value as Double: value
        case let value as Int: Double(value)
        case let value as NSNumber: value.doubleValue
        case let value as String: number(value)
        default: nil
        }
        guard let number, number >= 0, number < 1e12 else { return nil }
        let style = FloatingPointFormatStyle<Double>.Currency(code: currency?.uppercased() ?? "USD")
        guard let currency, currency.count == 3 else {
            return number.formatted(.number.precision(.fractionLength(0...2)))
        }
        return number.formatted(style.precision(.fractionLength(number.rounded() == number ? 0 : 2)))
    }

    /// "1,234.50", "1.234,50" and "19,99" alike. With both marks the last is the decimal one. A point
    /// alone is always one, as schema.org asks, so "12.500" dinars stay 12.5. A comma alone is one
    /// when two digits or fewer follow it.
    static func number(_ text: String) -> Double? {
        var digits = text.trimmingCharacters(in: .whitespaces).filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        guard let last = digits.lastIndex(where: { $0 == "." || $0 == "," }) else { return Double(digits) }
        let after = digits.distance(from: last, to: digits.endIndex) - 1
        let hasBoth = digits.contains(".") && digits.contains(",")
        // Several of the same mark can only be separating thousands.
        let isOnly = digits.filter { $0 == digits[last] }.count == 1
        let isDecimal = hasBoth || (isOnly && (digits[last] == "." || after <= 2))
        let decimals = isDecimal ? String(digits[digits.index(after: last)...]) : ""
        if isDecimal { digits = String(digits[..<last]) }
        digits.removeAll { $0 == "." || $0 == "," }
        return Double(decimals.isEmpty ? digits : "\(digits).\(decimals)")
    }

    /// ISO 8601 durations such as "PT1H15M".
    static func duration(_ value: Any?) -> String? {
        guard let text = value as? String, let match = text.wholeMatch(of: /P(?:(\d{1,4})D)?T?(?:(\d{1,4})H)?(?:(\d{1,5})M)?(?:\d+S)?/) else { return nil }
        let minutes = (Int(match.output.1 ?? "") ?? 0) * 24 * 60 + (Int(match.output.2 ?? "") ?? 0) * 60 + (Int(match.output.3 ?? "") ?? 0)
        guard minutes > 0 else { return nil }
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return String(localized: "\(rest) min") }
        return rest == 0 ? String(localized: "\(hours) hr") : String(localized: "\(hours) hr \(rest) min")
    }

    private static func recipeYield(_ value: Any?) -> String? {
        let text = (value as? [Any])?.compactMap { ($0 as? String) ?? ($0 as? Int).map(String.init) }.first
            ?? (value as? String) ?? (value as? Int).map(String.init)
        guard let text = text.map(clean), !text.isEmpty else { return nil }
        if let count = Int(text) { return String(localized: "Serves \(count)") }
        return text
    }
}

extension LinkDetails.Kind {
    var symbol: SomewhereIconName {
        switch self {
        case .product: .shoppingBag1Line
        case .book: .book2Line
        case .film: .filmLine
        case .recipe: .forkSpoonLine
        }
    }
}
