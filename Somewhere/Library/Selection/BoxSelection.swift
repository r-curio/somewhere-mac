import SwiftUI

/// Where the cards are in the grid, and the part of it in view. Not observed: the grid reports both as it lays out.
@MainActor
final class CardFrames {
    nonisolated static let space = "library grid"

    var frames: [UUID: CGRect] = [:]
    var visible = CGRect.zero
    /// Where the grid starts, below anything above it such as Empty Trash.
    var top = LibraryMetrics.contentPadding

    /// Rebuilt when the items or their places change. The same places can hold other items.
    func place(_ items: [Item], _ placement: MasonryLayout.Placement) {
        frames = Dictionary(zip(items.map(\.id), placement.frames.map(inContent))) { $1 }
    }

    /// Forgets the cards that have left, before the grid lays out without them.
    func keep(only ids: Set<UUID>) { frames = frames.filter { ids.contains($0.key) } }

    /// From the grid's own coordinates to those of everything that scrolls.
    func inContent(_ frame: CGRect) -> CGRect { frame.offsetBy(dx: LibraryMetrics.contentPadding, dy: top) }

    /// The part of the grid in view, and a little more. Moves two windows at a time, as the grid goes through all
    /// its places for each move.
    static func inSteps(_ visible: CGRect) -> CGRect {
        let window = max(visible.height, 1), step = window * 2
        return CGRect(x: 0, y: (visible.minY / step).rounded(.down) * step, width: .greatestFiniteMagnitude, height: step + window)
    }

    /// The part of the grid to have places for: what is in view, as `inSteps` gives it, and three windows more above
    /// and below, which is further than `CardBuild` keeps cards.
    static func places(around seen: CGRect, windowHeight: CGFloat) -> CGRect {
        CGRect(x: 0, y: seen.minY - windowHeight * 3, width: seen.width, height: seen.height + windowHeight * 6)
    }

    func card(at point: CGPoint) -> UUID? { frames.first { $0.value.contains(point) }?.key }
    func cards(in box: CGRect) -> Set<UUID> { Set(frames.filter { $0.value.intersects(box) }.keys) }

    /// A card and where it sits in the window, so the grid can be put back around it.
    struct Held: Equatable {
        var id: UUID
        /// The point of the card that lies the same share of the way down the window, as `scrollTo` counts it.
        var anchor: UnitPoint

        /// What is in view once `card` is back in place.
        func visible(around card: CGRect, height: CGFloat) -> CGRect {
            CGRect(x: card.minX, y: card.minY - anchor.y * (height - card.height), width: card.width, height: height)
        }
    }

    /// The card nearest the middle of the window. `nil` at the top of the grid, which stays at the top.
    func cardToHold() -> Held? {
        guard visible.minY > top else { return nil }
        let inView = frames.filter { $0.value.intersects(visible) }
        return inView.min { abs($0.value.midY - visible.midY) < abs($1.value.midY - visible.midY) }.flatMap { hold($0.key) }
    }

    /// One card where it is now. `nil` if none of it is in view.
    func hold(_ id: UUID) -> Held? {
        guard let card = frames[id], card.intersects(visible) else { return nil }
        let room = visible.height - card.height
        let share = room == 0 ? 0.5 : (card.minY - visible.minY) / room
        return Held(id: id, anchor: UnitPoint(x: 0.5, y: min(max(share, 0), 1)))
    }
}

/// Dragging from an empty spot selects every card the box touches. Clicking one clears the selection.
struct BoxSelection: ViewModifier {
    let model: LibraryModel
    let frames: CardFrames

    private struct Drag {
        var box: CGRect
        /// What was selected before, kept while Shift or Command is held.
        var kept: Set<UUID>
    }

    @State private var drag: Drag?
    @State private var startedOnCard = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture {
                endTextEditing()
                model.clearSelection()
            }
            .gesture(
                DragGesture(minimumDistance: SomewhereSpacing.s1, coordinateSpace: .named(CardFrames.space))
                    .onChanged(update)
                    .onEnded { _ in
                        drag = nil
                        startedOnCard = false
                    }
            )
            .overlay(alignment: .topLeading) {
                if let box = drag?.box {
                    Rectangle()
                        .fill(SomewhereColor.brand.opacity(SomewhereOpacity.wash))
                        .overlay(Rectangle().strokeBorder(SomewhereColor.brand, lineWidth: SomewhereStroke.hairline))
                        .frame(width: box.width, height: box.height)
                        .offset(x: box.minX, y: box.minY)
                        .allowsHitTesting(false)
                        .transition(.somewhereFade)
                }
            }
            .coordinateSpace(.named(CardFrames.space))
    }

    private func update(_ value: DragGesture.Value) {
        guard !startedOnCard else { return }
        if drag == nil {
            startedOnCard = frames.card(at: value.startLocation) != nil
            guard !startedOnCard else { return }
            endTextEditing()
            let adds = !NSEvent.modifierFlags.isDisjoint(with: [.shift, .command])
            drag = Drag(box: .zero, kept: adds ? model.selection : [])
        }
        let start = value.startLocation, end = value.location
        let box = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
        drag?.box = box
        model.select(boxed: frames.cards(in: box), keeping: drag?.kept ?? [])
    }
}
