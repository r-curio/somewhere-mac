import Foundation

/// Finds saved items by colour.
enum ColourSearch {
    /// How far a palette colour can be from the one asked for and still count as that colour.
    /// Orange reaches amber and tangerine but stops before brown, red and tan. Greys get less room,
    /// because a little blue in a grey is far easier to see than a little more blue in a blue.
    static func cutOff(for wanted: LabColour) -> Double {
        min(0.15, 0.08 + 0.7 * wanted.chroma)
    }

    /// Added to the distance for each place down the palette. Small, so closeness leads: the last
    /// of six colours loses to the first only when their shades are about as close.
    private static let stepDown = 0.008

    /// The items with a colour close to `hex`, closest first. A match high in the palette covers
    /// more of the picture, so it comes before an equally close match further down.
    /// Equal matches keep the order they came in.
    static func rank(_ items: [Item], by hex: String) -> [Item] {
        rank(items, by: [hex])
    }

    /// A save matching multiple colours appears once, at its best palette distance.
    static func rank(_ items: [Item], by hexes: [String]) -> [Item] {
        let targets = hexes.compactMap(LabColour.init(hex:)).map { ($0, cutOff(for: $0)) }
        var cache: [String: Double] = [:]
        var scores: [(offset: Int, item: Item, score: Double)] = []
        for (offset, item) in items.enumerated() {
            var best = Double.infinity
            for (position, hex) in item.palette.enumerated() {
                if cache[hex] == nil, let colour = LabColour(hex: hex) {
                    var closest = Double.infinity
                    for (target, limit) in targets {
                        let distance = colour.distance(to: target)
                        if distance <= limit { closest = min(closest, distance) }
                    }
                    cache[hex] = closest
                }
                best = min(best, (cache[hex] ?? .infinity) + Double(position) * stepDown)
            }
            if best.isFinite { scores.append((offset, item, best)) }
        }
        return scores.sorted { ($0.score, $0.offset) < ($1.score, $1.offset) }.map(\.item)
    }
}
