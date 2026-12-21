import Foundation

extension Space {
    /// Closer than this and two positions are too near to fit another between them reliably.
    private static let smallestGap = 1e-6

    static func sidebarOrder(_ lhs: Space, _ rhs: Space) -> Bool {
        let (left, right) = (lhs.position ?? .infinity, rhs.position ?? .infinity)
        if left != right { return left < right }
        // Two Macs can give two Spaces the same position; fall back to something both agree on.
        let names = lhs.name.localizedStandardCompare(rhs.name)
        return names == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : names == .orderedAscending
    }

    /// A position between two neighbours, or `nil` when there is no room left.
    static func position(between lower: Double?, and upper: Double?) -> Double? {
        switch (lower, upper) {
        case (nil, nil): return 0
        case (nil, let upper?): return upper - 1
        case (let lower?, nil): return lower + 1
        case (let lower?, let upper?):
            return upper - lower > smallestGap ? (lower + upper) / 2 : nil
        }
    }
}
