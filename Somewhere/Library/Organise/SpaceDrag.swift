import CoreGraphics
import Foundation

/// Works out where a Space dragged in the sidebar would land.
enum SpaceDrag {
    struct Row: Equatable {
        let id: UUID
        let parent: UUID?
        let frame: CGRect
    }

    struct Target: Equatable {
        enum Mark: Equatable {
            /// Goes inside this Space, whose row lights up.
            case inside(UUID)
            /// Goes between two rows, shown by a line at this height.
            case line(y: CGFloat, isNested: Bool)
        }

        let parent: UUID?
        /// Among the Spaces inside `parent`, counted without the dragged one.
        let index: Int
        let mark: Mark
    }

    /// `rows` are the ones on screen, top to bottom. The middle of a row means inside it, and its
    /// edges mean beside it. A Space that holds others can only go beside top-level ones.
    static func target(for id: UUID, at y: CGFloat, rows: [Row], spaces: [Space]) -> Target? {
        // Over its own place it stays where it is, so a drag can be called off.
        if let own = rows.first(where: { $0.id == id })?.frame, (own.minY..<own.maxY).contains(y) { return nil }
        let rows = rows.filter { $0.id != id && $0.parent != id }
        guard let first = rows.first, let last = rows.last else { return nil }
        let canNest = !spaces.contains { $0.parentID == id }
        func siblings(_ parent: UUID?) -> [UUID] {
            SpaceTree.children(of: parent, in: spaces).map(\.id).filter { $0 != id }
        }
        func place(_ neighbour: Row, after: Bool) -> Target? {
            guard let index = siblings(neighbour.parent).firstIndex(of: neighbour.id) else { return nil }
            var y = after ? neighbour.frame.maxY : neighbour.frame.minY
            // After a Space means after everything inside it.
            if after, neighbour.parent == nil, let end = rows.last(where: { $0.parent == neighbour.id }) { y = end.frame.maxY }
            return Target(parent: neighbour.parent, index: after ? index + 1 : index, mark: .line(y: y, isNested: neighbour.parent != nil))
        }
        func top(of row: Row) -> Row { row.parent.flatMap { parent in rows.first { $0.id == parent } } ?? row }

        if y < first.frame.minY { return place(first, after: false) }
        if y > last.frame.maxY { return place(top(of: last), after: true) }
        guard let row = rows.last(where: { $0.frame.minY <= y }) else { return nil }
        let part = (y - row.frame.minY) / max(row.frame.height, 1)

        if row.parent != nil {
            return canNest ? place(row, after: part > 0.5) : place(top(of: row), after: true)
        }
        guard canNest else { return place(row, after: part > 0.5) }
        if part < 0.25 { return place(row, after: false) }
        if part <= 0.75 { return Target(parent: row.id, index: siblings(row.id).count, mark: .inside(row.id)) }
        // Under an open Space comes the first one inside it.
        if let inside = rows.first(where: { $0.parent == row.id }) { return place(inside, after: false) }
        return place(row, after: true)
    }
}
