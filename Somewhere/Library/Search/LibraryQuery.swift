import Foundation

/// Picks from one group broaden the search. Each additional group narrows it.
struct LibraryQuery: Hashable, Sendable {
    var text: String
    private(set) var picks: [Pick] = []

    init(text: String = "", tag: String? = nil, colour: String? = nil) {
        self.text = text
        if let tag { picks.append(.tag(tag)) }
        if let colour { picks.append(.colour(colour)) }
    }

    enum Filter: CaseIterable, Sendable {
        case type, tag, colour, space, date, source, status, has, orientation, size
    }

    enum Status: CaseIterable, Sendable {
        case unstarred, filed, sortedByAI, favorite, unsorted
    }

    enum Attribute: CaseIterable, Sendable {
        case tags, note, link, palette
    }

    enum Pick: Hashable, Sendable {
        case type(ItemType), space(UUID), tag(String), colour(String)
        case source(Source), date(DateRange), status(Status), has(Attribute)
        case orientation(Orientation), size(SizeRange)

        var filter: Filter {
            switch self {
            case .type: .type
            case .space: .space
            case .tag: .tag
            case .colour: .colour
            case .source: .source
            case .date: .date
            case .status: .status
            case .has: .has
            case .orientation: .orientation
            case .size: .size
            }
        }
    }

    mutating func toggle(_ pick: Pick) {
        if let index = picks.firstIndex(of: pick) { picks.remove(at: index) }
        else { picks.append(pick) }
    }

    mutating func clear(_ filter: Filter) { picks.removeAll { $0.filter == filter } }
    mutating func clearFilters() { picks.removeAll() }
    func has(_ filter: Filter) -> Bool { picks.contains { $0.filter == filter } }

    // Single-value entry points for callers that replace a whole group.
    var type: ItemType? {
        get { if case .type(let value) = picks.first(where: { $0.filter == .type }) { return value }; return nil }
        set { clear(.type); if let newValue { picks.append(.type(newValue)) } }
    }

    var tag: String? {
        get { if case .tag(let value) = picks.first(where: { $0.filter == .tag }) { return value }; return nil }
        set { clear(.tag); if let newValue { picks.append(.tag(newValue)) } }
    }

    var spaceIDs: Set<UUID> {
        get { Set(picks.compactMap { if case .space(let id) = $0 { return id }; return nil }) }
        set { clear(.space); picks.append(contentsOf: newValue.map(Pick.space)) }
    }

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
    var hasFilters: Bool { !picks.isEmpty }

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
        let groups = Dictionary(grouping: picks, by: \.filter)
        let colours = picks.compactMap { if case .colour(let hex) = $0 { return hex }; return nil }
        for (filter, choices) in groups where filter != .colour {
            let allowed = Set(choices)
            if filter == .tag {
                let names = Set(choices.compactMap { if case .tag(let tag) = $0 { return Tags.key(tag) }; return nil })
                found = found.filter { $0.tags.contains { names.contains(Tags.key($0)) } }
            } else if filter == .date {
                let starts = choices.compactMap { pick -> Date? in
                    if case .date(let date) = pick { return date.start(now: now, calendar: calendar) }
                    return nil
                }
                if let start = starts.min() { found = found.filter { $0.createdAt >= start } }
            } else {
                found = found.filter { item in
                    filter.values(for: item, pixels: pixelSizes[item.id]).contains(where: allowed.contains)
                }
            }
        }
        return colours.isEmpty ? found : ColourSearch.rank(found, by: colours)
    }
}

extension LibraryQuery.Filter {
    /// Used both to apply a filter and to tally its rows in one pass.
    func values(for item: Item, pixels: PixelSize?) -> [LibraryQuery.Pick] {
        switch self {
        case .type: return [.type(item.type)]
        case .space: return item.spaceIDs.map(LibraryQuery.Pick.space)
        case .tag: return item.tags.map { .tag(Tags.key($0)) }
        case .source:
            var sources: [LibraryQuery.Pick] = []
            if let app = item.source.appName { sources.append(.source(.app(app))) }
            if let site = item.source.site { sources.append(.source(.site(site))) }
            return sources
        case .status:
            var status: [LibraryQuery.Pick] = [.status(item.isFavorite ? .favorite : .unstarred)]
            if !item.spaceIDs.isEmpty { status.append(.status(.filed)) }
            if item.isSortedByAI { status.append(.status(.sortedByAI)) }
            if item.inInbox { status.append(.status(.unsorted)) }
            return status
        case .has:
            var attributes: [LibraryQuery.Pick] = []
            if !item.tags.isEmpty { attributes.append(.has(.tags)) }
            if item.note?.isEmpty == false || item.type == .note { attributes.append(.has(.note)) }
            if item.source.url != nil { attributes.append(.has(.link)) }
            if !item.palette.isEmpty { attributes.append(.has(.palette)) }
            return attributes
        case .orientation: return pixels.map { [.orientation(.init($0))] } ?? []
        case .size: return pixels.map { [.size(.init($0))] } ?? []
        case .date, .colour: return [] // Continuous ranges are compared separately.
        }
    }
}

extension LibraryQuery.Source {
    var name: String {
        switch self {
        case .app(let name), .site(let name): name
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
