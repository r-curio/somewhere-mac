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
        guard let wanted = LabColour(hex: hex) else { return [] }
        let cutOff = cutOff(for: wanted)
        return items.enumerated()
            .compactMap { offset, item in score(item.palette, against: wanted, cutOff: cutOff).map { (offset, item, $0) } }
            .sorted { ($0.2, $0.0) < ($1.2, $1.0) }
            .map(\.1)
    }

    private static func score(_ palette: [String], against wanted: LabColour, cutOff: Double) -> Double? {
        palette.enumerated().compactMap { place, hex -> Double? in
            guard let distance = LabColour(hex: hex)?.distance(to: wanted), distance <= cutOff else { return nil }
            return distance + Double(place) * stepDown
        }.min()
    }
}
