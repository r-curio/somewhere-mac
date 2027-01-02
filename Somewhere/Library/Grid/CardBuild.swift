import Foundation
import Observation

/// Which of the grid's cards are built. Making a card takes a good part of the time between two frames, so a row
/// of them at once is a visible jerk. They are made one at a time, before they scroll into view, and kept for a
/// while after, so scrolling back makes nothing.
@MainActor
final class CardBuild {
    /// Each card's place in the grid watches only its own, so building one leaves the others alone.
    @Observable
    final class Slot {
        fileprivate(set) var isBuilt = false
        /// How often the grid asked for the card while it was being drawn. Handed on to the card's place, so that is
        /// drawn along with the grid. What is observed may only be drawn a moment later, and leave a gap until then.
        @ObservationIgnored fileprivate(set) var asked = 0
    }

    struct Place {
        let id: UUID
        /// In the grid.
        let frame: CGRect
    }

    /// How far outside the window cards are made, and how far they are kept, in windows.
    private static let ahead: CGFloat = 1, kept: CGFloat = 2
    /// Between one card and the next: at most one for each frame of a 120 Hz screen.
    private static let pause = Duration.milliseconds(8)

    private var slots: [UUID: Slot] = [:]
    /// The same as in the slots. Reading those while the grid is drawn would draw it again for each card built.
    private(set) var built: Set<UUID> = []
    private var places: [Place] = []
    private var visible = CGRect.zero
    private var held: CGRect?
    private var aim: AnyHashable?
    private var buildsAhead = false
    private var building: Task<Void, Never>?

    func slot(_ id: UUID) -> Slot {
        if let slot = slots[id] { return slot }
        let slot = Slot()
        slots[id] = slot
        return slot
    }

    /// What the grid has places for now. The cards in view are built at once, and those around `held`.
    ///
    /// `target` is the card the grid may be about to scroll to. What is around it is built at once too, but only
    /// when `aim` changes: after that, it can be scrolled away from like any other.
    func show(_ places: [Place], visible: CGRect, held: CGRect?, target: CGRect?, aim: AnyHashable, buildsAhead: Bool) {
        self.places = places
        self.visible = visible
        self.held = held.map(around)
        self.buildsAhead = buildsAhead
        let ids = Set(places.map(\.id))
        built.formIntersection(ids)
        slots = slots.filter { ids.contains($0.key) }
        let isNewAim = aim != self.aim
        self.aim = aim
        let goingTo = isNewAim ? target.flatMap { $0.intersects(visible) ? nil : around($0) } : nil
        let needed = [visible, self.held, goingTo].compactMap { $0 }
        for place in places where !built.contains(place.id) && needed.contains(where: place.frame.intersects) {
            slot(place.id).asked += 1
            set(place.id, true)
        }
        buildTheRest()
    }

    func scrolled(to visible: CGRect) {
        self.visible = visible
        // Only after a jump, or faster than they can be made.
        for place in places where place.frame.intersects(visible) { set(place.id, true) }
        buildTheRest()
    }

    /// Makes the nearest card that is still missing, and lets go of the one furthest away. `false` once there is
    /// nothing left to do. Before cards are built ahead, the grid may still be on its way to another part of it, so
    /// none are let go either.
    func step() -> Bool {
        guard buildsAhead else { return false }
        var next: (id: UUID, distance: CGFloat)?, last: (id: UUID, distance: CGFloat)?
        for place in places {
            let distance = max(place.frame.minY - visible.maxY, visible.minY - place.frame.maxY, 0)
            if built.contains(place.id) {
                guard distance > visible.height * Self.kept, distance > last?.distance ?? 0 else { continue }
                if held.map(place.frame.intersects) != true { last = (place.id, distance) }
            } else if distance < visible.height * Self.ahead, distance < next?.distance ?? .infinity {
                next = (place.id, distance)
            }
        }
        if let next { set(next.id, true) }
        if let last { set(last.id, false) }
        return next != nil || last != nil
    }

    private func buildTheRest() {
        guard building == nil else { return }
        building = Task { [weak self] in
            while true {
                try? await Task.sleep(for: Self.pause)
                guard let self else { return }
                if !step() { return building = nil }
            }
        }
    }

    private func set(_ id: UUID, _ isBuilt: Bool) {
        guard built.contains(id) != isBuilt else { return }
        if isBuilt { built.insert(id) } else { built.remove(id) }
        slot(id).isBuilt = isBuilt
    }

    /// Everything that could be in view along with `card`.
    private func around(_ card: CGRect) -> CGRect {
        CGRect(x: 0, y: card.midY - visible.height, width: .greatestFiniteMagnitude, height: visible.height * 2)
    }
}
