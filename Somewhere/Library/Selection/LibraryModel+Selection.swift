import AppKit

/// Selecting items with the mouse and the keyboard.
extension LibraryModel {
    enum ClickKind {
        case plain
        /// Command: adds one item or takes it away.
        case toggle
        /// Shift: everything from the last clicked item to this one.
        case range

        init(_ modifiers: NSEvent.ModifierFlags) {
            self = modifiers.contains(.shift) ? .range : modifiers.contains(.command) ? .toggle : .plain
        }
    }

    func select(_ id: UUID, _ kind: ClickKind = .plain) {
        switch kind {
        case .plain:
            selection = [id]
            selectionAnchor = id
        case .toggle:
            selection.formSymmetricDifference([id])
            selectionAnchor = id
        case .range:
            let order = visibleItems.map(\.id)
            guard let to = order.firstIndex(of: id) else { return }
            let from = selectionAnchor.flatMap(order.firstIndex) ?? to
            selection = Set(order[min(from, to)...max(from, to)])
        }
        cursor = id
    }

    func selectAll() {
        selection = Set(visibleItems.map(\.id))
    }

    /// Also closes the inspector, which may be on a save that isn't selected.
    func clearSelection() {
        selection = []
        selectionAnchor = nil
        inspectedID = nil
    }

    /// Items that left the library, the place or the results aren't selected any more.
    func keepSelectionValid() {
        guard !selection.isEmpty else { return }
        selection.formIntersection(visibleItems.map(\.id))
    }

    /// What a menu on a card acts on: the whole selection when the card is part of it.
    func targets(of id: UUID) -> Set<UUID> {
        selection.contains(id) ? selection : [id]
    }

    // MARK: - Keyboard

    enum Direction {
        case left, right, up, down
    }

    /// Moves to the card beside the last one; with Shift, adds it to the selection.
    func moveSelection(_ direction: Direction, extending: Bool) {
        let items = visibleItems
        guard let first = items.first else { return }
        guard !selection.isEmpty || showsResultList, let cursor = currentResult(in: items) else {
            return reveal(first.id)
        }
        guard let next = neighbour(of: cursor, direction, in: items) else { return }
        if extending {
            selection.formUnion([cursor, next])
            self.cursor = next
            revealed = next
        } else {
            reveal(next)
        }
    }

    /// Selects an item and scrolls to it.
    func reveal(_ id: UUID) {
        select(id)
        revealed = id
    }

    /// Scrolls to what is selected after a new order or layout, so the keys never act on a save out of sight.
    func revealSelection() {
        guard !selection.isEmpty else { return }
        if cursor.map(selection.contains) != true { cursor = visibleItems.first { selection.contains($0.id) }?.id }
        revealedNext = cursor
    }

    /// Selects the cards a box touches and what was selected before it. Saves that have gone since stay out.
    func select(boxed: Set<UUID>, keeping kept: Set<UUID>) {
        var selected = kept.union(boxed)
        if !selected.isEmpty { selected.formIntersection(visibleItems.map(\.id)) }
        if selected != selection { selection = selected }
    }

    private func neighbour(of id: UUID, _ direction: Direction, in items: [Item]) -> UUID? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        if showsList {
            let next = direction == .up ? index - 1 : direction == .down ? index + 1 : index
            return items.indices.contains(next) && next != index ? items[next].id : nil
        }
        let layout = MasonryLayout.library(width: gridWidth, cardSize: view.cardSize)
        let heights = placement(of: items, in: layout).frames.map(\.height)
        return layout.neighbour(of: index, direction, heights: heights).map { items[$0].id }
    }

    /// Where each card goes. Kept, as scrolling asks for it again.
    func placement(of items: [Item], in layout: MasonryLayout) -> MasonryLayout.Placement {
        let pictures = snapshot.pictures
        if let placed = known.placed, placed.layout == layout, placed.items == items { return placed.placement }
        let placement = layout.placement(forHeights: items.map {
            CardSizing.height(of: CardContent(item: $0, aspectRatio: pictures[$0.id]?.aspectRatio), width: layout.columnWidth)
        })
        known.placed = (layout, items, placement)
        return placement
    }
}

extension MasonryLayout {
    /// The columns in the list of tags, which the card size slider leaves alone.
    static func tags(width: CGFloat) -> MasonryLayout { library(width: width, cardSize: LibraryMetrics.defaultCardSize) }

    /// The library grid's columns for a given width.
    static func library(width: CGFloat, cardSize: CGFloat) -> MasonryLayout {
        MasonryLayout(availableWidth: width, minColumnWidth: cardSize, spacing: LibraryMetrics.gridSpacing)
    }

    /// The card next to card `index`: above or below in its column, or the one most level
    /// with it in the column beside it.
    func neighbour(of index: Int, _ direction: LibraryModel.Direction, heights: [CGFloat]) -> Int? {
        let columns = columns(forHeights: heights)
        guard let column = columns.firstIndex(where: { $0.contains(index) }), let row = columns[column].firstIndex(of: index) else { return nil }
        switch direction {
        case .up: return row > 0 ? columns[column][row - 1] : nil
        case .down: return row + 1 < columns[column].count ? columns[column][row + 1] : nil
        case .left, .right:
            let beside = column + (direction == .left ? -1 : 1)
            guard columns.indices.contains(beside) else { return nil }
            let middle = middles(of: columns[column], heights: heights)[row]
            let others = middles(of: columns[beside], heights: heights)
            return others.indices.min { abs(others[$0] - middle) < abs(others[$1] - middle) }.map { columns[beside][$0] }
        }
    }

    private func middles(of column: [Int], heights: [CGFloat]) -> [CGFloat] {
        var top: CGFloat = 0
        return column.map { index in
            defer { top += heights[index] + spacing }
            return top + heights[index] / 2
        }
    }
}

/// Takes the keyboard away from whichever text field has it, so keys go to the grid.
@MainActor func endTextEditing() {
    NSApp.keyWindow?.makeFirstResponder(nil)
}
