import Foundation

/// Sort order. The same in every place.
struct LibraryViewOptions: Equatable {
    enum Order: String, CaseIterable {
        case newest, oldest, name
    }

    var order = Order.newest
    private static let orderKey = "LibraryOrder"
    init() {}

    init(_ defaults: UserDefaults) {
        order = defaults.string(forKey: Self.orderKey).flatMap(Order.init) ?? order
    }

    func save(to defaults: UserDefaults) {
        defaults.set(order.rawValue, forKey: Self.orderKey)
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
