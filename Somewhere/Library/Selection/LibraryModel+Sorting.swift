import Foundation

/// Sorting the Inbox with one key each. After every one, the next item is selected.
extension LibraryModel {
    enum SortAction: Equatable {
        /// Into the Space suggested for each item.
        case accept
        case space(UUID)
        /// Out of the Inbox, into no Space.
        case keep
        case trash

        /// The numbers follow the Spaces in the sidebar.
        @MainActor init?(_ key: LibraryKey, spaces: [Space]) {
            switch key {
            case .character("a"): self = .accept
            case .character("k"): self = .keep
            case .delete: self = .trash
            case .character(let character):
                guard let number = character.wholeNumberValue, number > 0, spaces.indices.contains(number - 1) else { return nil }
                self = .space(spaces[number - 1].id)
            default: return nil
            }
        }
    }

    /// The number key for a Space, shown beside it while there is something to sort.
    func sortingKey(at index: Int) -> String? {
        section == .inbox && !selection.isEmpty && index < 9 ? String(index + 1) : nil
    }

    /// The Space suggested for an item, if it still exists.
    func suggestedSpace(for id: UUID) -> Space? {
        let suggestion = snapshot.items.first { $0.id == id }?.ai.suggestedSpaceID
        return suggestion.flatMap { id in spaces.first { $0.id == id } }
    }

    func sort(_ ids: Set<UUID>, _ action: SortAction) {
        var ids = ids
        if action == .accept { ids = ids.filter { suggestedSpace(for: $0) != nil } }
        guard !ids.isEmpty else { return }
        let next = itemAfter(ids)
        switch action {
        case .accept:
            // One edit for each Space, as a suggestion belongs to its item.
            for (space, items) in Dictionary(grouping: ids, by: { suggestedSpace(for: $0)?.id }) {
                if let space { add(Set(items), toSpace: space) }
            }
        case .space(let space): add(ids, toSpace: space)
        case .keep: edit(ids) { $0.inInbox = false }
        case .trash: trash(ids)
        }
        if let next { reveal(next) } else { clearSelection() }
    }

    /// The first item after the last of `ids`, or the one before them at the end of the list.
    private func itemAfter(_ ids: Set<UUID>) -> UUID? {
        let order = visibleItems.map(\.id)
        guard let last = order.lastIndex(where: ids.contains) else { return nil }
        return order[(last + 1)...].first ?? order[..<last].last { !ids.contains($0) }
    }
}
