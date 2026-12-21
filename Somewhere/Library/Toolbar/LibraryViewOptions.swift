import Foundation

/// How the library is shown: card size, order and layout. The same in every place.
struct LibraryViewOptions: Equatable {
    enum Order: String, CaseIterable {
        case newest, oldest, name
    }

    enum Layout: String, CaseIterable {
        case grid, list
    }

    /// The narrowest a column may be.
    var cardSize = LibraryMetrics.defaultCardSize
    var order = Order.newest
    var layout = Layout.grid

    private static let cardSizeKey = "LibraryCardSize"
    private static let orderKey = "LibraryOrder"
    private static let layoutKey = "LibraryLayout"

    init() {}

    init(_ defaults: UserDefaults) {
        if defaults.object(forKey: Self.cardSizeKey) != nil {
            cardSize = Self.clamped(defaults.double(forKey: Self.cardSizeKey))
        }
        order = defaults.string(forKey: Self.orderKey).flatMap(Order.init) ?? order
        layout = defaults.string(forKey: Self.layoutKey).flatMap(Layout.init) ?? layout
    }

    func save(to defaults: UserDefaults) {
        defaults.set(Double(cardSize), forKey: Self.cardSizeKey)
        defaults.set(order.rawValue, forKey: Self.orderKey)
        defaults.set(layout.rawValue, forKey: Self.layoutKey)
    }

    static func clamped(_ size: CGFloat) -> CGFloat {
        let sizes = LibraryMetrics.cardSizes
        return min(max(size, sizes.lowerBound), sizes.upperBound)
    }

    /// Where the slider's thumb is, from zero to one.
    var sliderValue: CGFloat {
        let sizes = LibraryMetrics.cardSizes
        return (cardSize - sizes.lowerBound) / (sizes.upperBound - sizes.lowerBound)
    }

    static func cardSize(at sliderValue: CGFloat) -> CGFloat {
        let sizes = LibraryMetrics.cardSizes
        return sizes.lowerBound + sliderValue * (sizes.upperBound - sizes.lowerBound)
    }
}

extension LibraryViewOptions.Order {
    var name: String {
        switch self {
        case .newest: String(localized: "Newest first")
        case .oldest: String(localized: "Oldest first")
        case .name: String(localized: "Name")
        }
    }

    /// `items` come in newest first, as the library reads them.
    func sorted(_ items: [Item]) -> [Item] {
        switch self {
        case .newest: return items
        case .oldest: return items.reversed()
        case .name:
            let titles = items.map(\.displayTitle)
            return items.indices.sorted { first, second in
                switch titles[first].localizedStandardCompare(titles[second]) {
                case .orderedAscending: true
                case .orderedDescending: false
                case .orderedSame: first < second
                }
            }.map { items[$0] }
        }
    }
}

extension LibraryViewOptions.Layout {
    var name: String {
        switch self {
        case .grid: String(localized: "Grid")
        case .list: String(localized: "List")
        }
    }

    var symbol: SomewhereIconName {
        switch self {
        case .grid: .gridLine
        case .list: .listCheckLine
        }
    }
}
