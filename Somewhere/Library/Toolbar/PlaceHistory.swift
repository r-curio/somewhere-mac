/// The places opened in the library window, in order, and which one is open now.
struct PlaceHistory: Equatable {
    private(set) var places: [LibrarySection]
    init(startingAt place: LibrarySection = .inbox) {
        places = [place]
    }
    private(set) var index = 0

    /// Enough to retrace an afternoon.
    private static let limit = 50

    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index < places.count - 1 }

    /// Opening a place drops whatever was ahead, as in a browser.
    mutating func open(_ place: LibrarySection) {
        guard !places.indices.contains(index) || places[index] != place else { return }
        places = places.prefix(index + 1) + [place]
        places = places.suffix(Self.limit)
        index = places.count - 1
    }

    mutating func goBack() -> LibrarySection? { step(-1) }
    mutating func goForward() -> LibrarySection? { step(1) }

    private mutating func step(_ offset: Int) -> LibrarySection? {
        guard places.indices.contains(index + offset) else { return nil }
        index += offset
        return places[index]
    }

    /// Drops places that no longer exist, and repeats that leaves side by side.
    mutating func keep(where exists: (LibrarySection) -> Bool) {
        var kept: [LibrarySection] = []
        var newIndex = 0
        for (offset, place) in places.enumerated() {
            if exists(place), kept.last != place { kept.append(place) }
            if offset == index { newIndex = max(kept.count - 1, 0) }
        }
        places = kept
        index = newIndex
    }
}
