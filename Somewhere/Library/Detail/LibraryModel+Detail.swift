import SwiftUI

/// Opening one item over the grid and moving between its neighbours.
extension LibraryModel {
    /// The open item, or `nil` when none is open or it has since been removed.
    var openItem: Item? {
        openItemID.flatMap { id in snapshot.items.first { $0.id == id } ?? snapshot.trashed.first { $0.id == id } }
    }

    /// Opens an item from what the grid shows now. The order is remembered, so sorting or
    /// retagging the open item doesn't change what comes next. `place` is where in the window it was clicked.
    func open(_ id: UUID, from place: UnitPoint = .center) {
        openedFrom = place
        openOrder = visibleItems.map(\.id)
        openItemID = id
    }

    func closeItem() {
        openItemID = nil
        openOrder = []
    }

    func showItem(offset: Int) {
        guard let id = neighbour(offset: offset) else { return }
        // It didn't come out of the card that was clicked, so it doesn't go back there.
        openedFrom = .center
        openItemID = id
    }

    /// The nearest item in that direction that is still in the library, or in the Trash when that is what's open.
    func neighbour(offset: Int) -> UUID? {
        guard let openItemID, let index = openOrder.firstIndex(of: openItemID) else { return nil }
        let existing = Set((section == .trash ? snapshot.trashed : snapshot.items).map(\.id))
        let candidates = offset > 0 ? Array(openOrder[(index + 1)...]) : openOrder[..<index].reversed()
        return candidates.first(where: existing.contains)
    }

    /// Sorts the open Inbox item and opens the next one.
    func sortOpenItem(_ id: UUID, _ action: SortAction) {
        if action == .accept, suggestedSpace(for: id) == nil { return cardNotes.refuse(on: [id]) }
        let next = neighbour(offset: 1) ?? neighbour(offset: -1)
        sort([id], action)
        if let next { openItemID = next } else { closeItem() }
    }

    // MARK: - Trash

    /// Asks once before moving items to the Trash.
    func confirmTrash(_ ids: Set<UUID>) {
        if !ids.isEmpty { pendingTrash = ids }
    }

    func trash(_ ids: Set<UUID>) {
        leaveDetail(of: ids)
        let now = Date.now.wholeSeconds
        perform { snapshot in
            let trashed = snapshot.items.filter { ids.contains($0.id) }.map { item in
                var item = item
                item.deletedAt = now
                item.modifiedAt = now
                return item
            }
            snapshot.items.removeAll { ids.contains($0.id) }
            snapshot.trashed = (snapshot.trashed + trashed).sorted(by: Item.lastDeletedFirst)
        } write: { store in
            try Self.forEach(ids) { try store.trash(itemID: $0, now: now) }
        }
    }

    /// Back where they were: the same Spaces and tags, and unsorted if they still were.
    func putBack(_ ids: Set<UUID>) {
        leaveDetail(of: ids)
        let now = Date.now.wholeSeconds
        perform { snapshot in
            let restored = snapshot.trashed.filter { ids.contains($0.id) }.map { item in
                var item = item
                item.deletedAt = nil
                item.modifiedAt = now
                return item
            }
            snapshot.trashed.removeAll { ids.contains($0.id) }
            snapshot.items = (snapshot.items + restored).sorted(by: Item.newestFirst)
        } write: { store in
            try Self.forEach(ids) { try store.putBack(itemID: $0, now: now) }
        }
    }

    /// Asks before deleting items in the Trash for good.
    func confirmDelete(_ ids: Set<UUID>) {
        if !ids.isEmpty { pendingDelete = ids }
    }

    /// Only what is in the Trash now: something deleted while the question is open stays.
    func confirmEmptyTrash() {
        confirmDelete(Set(snapshot.trashed.map(\.id)))
    }

    func deleteForGood(_ ids: Set<UUID>) {
        leaveDetail(of: ids)
        perform { snapshot in
            snapshot.trashed.removeAll { ids.contains($0.id) }
        } write: { store in
            try Self.forEach(ids) { try store.deleteForGood(itemID: $0) }
        }
    }

    /// Stays in the detail view while there's something else to look at.
    private func leaveDetail(of ids: Set<UUID>) {
        guard let openItemID, ids.contains(openItemID) else { return }
        if let next = neighbour(offset: 1) ?? neighbour(offset: -1) { self.openItemID = next } else { closeItem() }
    }
}
