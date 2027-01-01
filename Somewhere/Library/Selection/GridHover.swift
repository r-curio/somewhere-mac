import Foundation
import Observation

/// Which card the pointer is over. The grid follows the pointer in one place and looks up the card there. With
/// trackers on every card, macOS goes through all of them for each step scrolled.
@MainActor
final class GridHover {
    /// Each card watches only its own, so moving from one to the next redraws those two.
    @Observable
    final class Card {
        fileprivate(set) var isHovered = false
    }

    private let frames: CardFrames
    private var cards: [UUID: Card] = [:]
    private var current: UUID?
    /// In the scroll view, from its top left.
    private var pointer: CGPoint?

    init(frames: CardFrames) { self.frames = frames }

    func card(_ id: UUID) -> Card {
        if let card = cards[id] { return card }
        let card = Card()
        cards[id] = card
        return card
    }

    /// `nil` when it has left the grid.
    func pointerMoved(to point: CGPoint?) {
        pointer = point
        update()
    }

    /// Call when cards move under a pointer that is still, as they do while scrolling.
    func update() {
        let place = place
        // Most steps stay on the same card, and looking through them all takes longer in a large library.
        if let current, let place, frames.frames[current]?.contains(place) == true { return }
        let next = place.flatMap(frames.card)
        guard next != current else { return }
        if let current { cards[current]?.isHovered = false }
        if let next { card(next).isHovered = true }
        current = next
    }

    /// Where the pointer is on a card, from the card's top left. While a menu is open, that is where it was opened.
    func pointer(on id: UUID) -> CGPoint? {
        guard let place, let frame = frames.frames[id] else { return nil }
        return CGPoint(x: place.x - frame.minX, y: place.y - frame.minY)
    }

    /// The pointer among everything that scrolls.
    private var place: CGPoint? { pointer.map { CGPoint(x: $0.x, y: $0.y + frames.visible.minY) } }
}
