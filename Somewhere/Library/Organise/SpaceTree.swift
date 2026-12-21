import Foundation

/// Spaces hold other Spaces one level deep. Each Space's file names the one it is in, so two Macs
/// can disagree for a while: the Space it names may be gone, or may itself have been put inside
/// another. These rules decide what is shown, and never leave a Space out.
enum SpaceTree {
    /// The Spaces in sidebar order, each followed by the ones inside it. `parentID` is cleared
    /// on those that can't be nested: one inside itself, inside a Space that is gone, or inside
    /// one that is nested too. Two Spaces inside each other both come out at the top level.
    static func arranged(_ spaces: [Space]) -> [Space] {
        let named = Dictionary(spaces.map { ($0.id, $0.parentID) }, uniquingKeysWith: { first, _ in first })
        let settled = spaces.map { space -> Space in
            guard let parent = space.parentID else { return space }
            var space = space
            let grandparent = named[parent] ?? nil
            let isNested = parent != space.id && named.keys.contains(parent) && (grandparent.map { !named.keys.contains($0) } ?? true)
            if !isNested { space.parentID = nil }
            return space
        }
        return flattened(settled.sorted(by: Space.sidebarOrder))
    }

    /// The Spaces directly inside `parent`, or at the top level.
    static func children(of parent: UUID?, in spaces: [Space]) -> [Space] {
        spaces.filter { $0.parentID == parent }
    }

    /// These Spaces and the ones inside them. A Space shows the saves of all of them.
    static func including(_ ids: Set<UUID>, in spaces: [Space]) -> Set<UUID> {
        ids.union(spaces.filter { $0.parentID.map(ids.contains) ?? false }.map(\.id))
    }

    /// Whether a Space can go inside `parent`. Not if it holds others, as that would be two levels.
    static func canMove(_ id: UUID, into parent: UUID?, in spaces: [Space]) -> Bool {
        guard let parent else { return true }
        return parent != id
            && spaces.contains { $0.id == parent && $0.parentID == nil }
            && !spaces.contains { $0.parentID == id }
    }

    /// Puts a Space at `index` among those inside `parent`, counted without the moved one.
    static func moving(_ id: UUID, into parent: UUID?, at index: Int, in spaces: [Space]) -> [Space] {
        guard canMove(id, into: parent, in: spaces), var moved = spaces.first(where: { $0.id == id }) else { return spaces }
        moved.parentID = parent
        let others = spaces.filter { $0.id != id }
        var siblings = children(of: parent, in: others)
        siblings.insert(moved, at: min(max(index, 0), siblings.count))
        return flattened(siblings + others.filter { $0.parentID != parent })
    }

    /// Takes a Space away, with the ones inside it.
    static func removing(_ id: UUID, from spaces: [Space]) -> [Space] {
        spaces.filter { $0.id != id && $0.parentID != id }
    }

    /// Keeps the order within each level and puts every Space right after the one it is in.
    private static func flattened(_ spaces: [Space]) -> [Space] {
        children(of: nil, in: spaces).flatMap { [$0] + children(of: $0.id, in: spaces) }
    }
}
