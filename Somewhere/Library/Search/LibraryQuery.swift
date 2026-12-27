import Foundation

/// What to find in the library: words, a colour and filters. They all have to match.
struct LibraryQuery: Hashable, Sendable {
    var text = ""
    var type: ItemType?
    /// Items in any of these Spaces.
    var spaceIDs: Set<UUID> = []
    var tag: String?
    var source: Source?
    var date: DateRange?
    var orientation: Orientation?
    var size: SizeRange?
    /// `#RRGGBB`.
    var colour: String?
    var inboxOnly = false

    enum Source: Hashable, Sendable {
        case app(String)
        case site(String)
    }

    /// How long ago something was saved, in whole days.
    enum DateRange: CaseIterable, Sendable {
        case today, week, month, year

        func start(now: Date, calendar: Calendar) -> Date {
            let today = calendar.startOfDay(for: now)
            return switch self {
            case .today: today
            case .week: calendar.date(byAdding: .day, value: -6, to: today) ?? today
            case .month: calendar.date(byAdding: .month, value: -1, to: today) ?? today
            case .year: calendar.date(byAdding: .year, value: -1, to: today) ?? today
            }
        }
    }

    enum Orientation: CaseIterable, Sendable {
        case landscape, portrait, square

        init(_ size: PixelSize) {
            // Within a tenth looks square.
            let ratio = Double(size.width) / Double(size.height)
            self = ratio > 1.1 ? .landscape : ratio < 1 / 1.1 ? .portrait : .square
        }
    }

    /// By the longest side in pixels: up to a web thumbnail, up to a laptop screen, and beyond.
    enum SizeRange: CaseIterable, Sendable {
        case small, medium, large

        init(_ size: PixelSize) {
            let longest = max(size.width, size.height)
            self = longest < 1000 ? .small : longest < 2400 ? .medium : .large
        }
    }

    /// False for empty text and for text with nothing to look up, such as "&".
    var hasText: Bool { SearchQuery.match(for: text) != nil }

    var isActive: Bool { hasText || hasFilters }
    var hasFilters: Bool { Filter.allCases.contains(where: has) }

    /// The matching items. The closest colour comes first, else the best word match, else the
    /// order they came in. `ranked` is what the index found for `text`, best first; ids it has
    /// that are no longer in the library are skipped.
    func matches(
        in items: [Item], ranked: [UUID]?, pixelSizes: [UUID: PixelSize], now: Date = .now, calendar: Calendar = .current
    ) -> [Item] {
        var found = items
        if hasText, let ranked {
            let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
            found = ranked.compactMap { byID[$0] }
        }
        let start = date?.start(now: now, calendar: calendar)
        found = found.filter { item in
            let pixels = pixelSizes[item.id]
            return (type == nil || item.type == type)
                && (spaceIDs.isEmpty || !spaceIDs.isDisjoint(with: item.spaceIDs))
                && (tag.map { tag in item.tags.contains { Tags.matches($0, tag) } } ?? true)
                && (source.map { $0.matches(item.source) } ?? true)
                && (start.map { item.createdAt >= $0 } ?? true)
                && (orientation == nil || pixels.map(Orientation.init) == orientation)
                && (size == nil || pixels.map(SizeRange.init) == size)
                && (!inboxOnly || item.inInbox)
        }
        return colour.map { ColourSearch.rank(found, by: $0) } ?? found
    }

    // MARK: - Filters

    /// Everything but the words, in the order the filters are offered.
    enum Filter: CaseIterable, Sendable {
        case type, space, tag, source, date, colour, orientation, size, inbox
    }

    func has(_ filter: Filter) -> Bool {
        switch filter {
        case .type: type != nil
        case .space: !spaceIDs.isEmpty
        case .tag: tag != nil
        case .source: source != nil
        case .date: date != nil
        case .colour: colour != nil
        case .orientation: orientation != nil
        case .size: size != nil
        case .inbox: inboxOnly
        }
    }

    mutating func clear(_ filter: Filter) {
        switch filter {
        case .type: type = nil
        case .space: spaceIDs = []
        case .tag: tag = nil
        case .source: source = nil
        case .date: date = nil
        case .colour: colour = nil
        case .orientation: orientation = nil
        case .size: size = nil
        case .inbox: inboxOnly = false
        }
    }
}

extension LibraryQuery.Source {
    var name: String {
        switch self {
        case .app(let name), .site(let name): name
        }
    }

    func matches(_ source: ItemSource) -> Bool {
        switch self {
        case .app(let name): source.appName == name
        case .site(let name): source.site == name
        }
    }
}

extension ItemSource {
    /// The website, without the "www." everyone skips.
    var site: String? {
        guard let host = url?.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
