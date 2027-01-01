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

    /// The Space suggested for an unsorted item, if it still exists.
    func suggestedSpace(for id: UUID) -> Space? {
        suggestions[id].flatMap { suggestion in spaces.first { $0.id == suggestion.space } }
    }

    /// Works out the suggestions again, after the library or the switch in Settings has changed. The ones
    /// before stay until the new ones are in, so sorting with the keys never waits. Asked for while it is
    /// at work, it goes over them once more, however often that was.
    func updateSuggestions() async {
        needsSuggestions = true
        guard !isSuggesting else { return }
        isSuggesting = true
        defer { isSuggesting = false }
        while needsSuggestions {
            needsSuggestions = false
            let isOn = defaults?.isOnByDefault(SpaceSuggestions.settingKey) ?? true
            if !isOn {
                suggestedFrom = nil
                suggestions = [:]
            } else if let found = await Self.suggestions(among: items, in: spaces, index: index, after: suggestedFrom) {
                suggestedFrom = found.source
                suggestions = found.suggestions
            }
            sortNewSaves()
        }
    }

    /// Away from the main thread. `nil` when nothing they come from has changed since `last`.
    nonisolated private static func suggestions(
        among items: [Item], in spaces: [Space], index: LibraryIndex?, after last: SpaceSuggestions.Source?
    ) async -> (source: SpaceSuggestions.Source, suggestions: [UUID: SpaceSuggestion])? {
        // Before reading them: a change that lands in between is seen as one next time.
        let source = SpaceSuggestions.Source(items: items, spaces: spaces, embeddings: index?.revision())
        if let last, last.isSame(as: source) { return nil }
        guard !spaces.isEmpty, items.contains(where: \.isUnsorted) else { return (source, [:]) }
        return (source, SpaceSuggestions.find(among: items, in: spaces, embeddings: (try? index?.embeddings()) ?? SaveEmbeddings()))
    }

    /// Files the new saves AI is sure about, when that is turned on.
    private func sortNewSaves() {
        guard let start = defaults.flatMap(AutomaticSorting.start) else { return }
        // Not what the user is looking at: they are about to decide themselves.
        let busy = selection.union([openItemID, inspectedID].compactMap { $0 })
        var found: [UUID: Space] = [:]
        for item in items where item.isUnsorted && item.createdAt >= start && !busy.contains(item.id) {
            guard let suggestion = suggestions[item.id], suggestion.confidence >= AutomaticSorting.threshold else { continue }
            found[item.id] = suggestedSpace(for: item.id)
        }
        guard let first = found.values.first else { return }
        let ids = Set(found.keys)
        edit(ids) { [found] in
            // On disk it may have been sorted meanwhile.
            guard $0.isUnsorted, let space = found[$0.id] else { return }
            $0.spaceIDs = [space.id]
            $0.inInbox = false
            $0.ai.sortedInto = space.id
        }
        if found.values.allSatisfy({ $0.id == first.id }) {
            cardNotes.show(isIn: true, space: first.name, on: ids)
        } else {
            cardNotes.show(String(localized: "Sorted by AI"), icon: .sparklesLine, on: ids)
        }
    }

    /// Files one save in its suggested Space, from a click. Others stay selected.
    func acceptSuggestion(for id: UUID) {
        if openItem?.id == id, section == .inbox {
            sortOpenItem(id, .accept)
        } else if selection == [id], section == .inbox {
            sort([id], .accept)
        } else if let space = suggestedSpace(for: id) {
            add([id], toSpace: space.id)
        }
    }

    func sort(_ ids: Set<UUID>, _ action: SortAction) {
        guard !ids.isEmpty else { return }
        let next = itemAfter(ids)
        switch action {
        case .accept:
            // One edit for each Space, as a suggestion belongs to its item.
            let bySpace = Dictionary(grouping: ids) { suggestedSpace(for: $0)?.id }
            for case (let space?, let items) in bySpace { add(Set(items), toSpace: space) }
            // Those with no suggestion shake, and stay selected for another key.
            if let left = bySpace[nil] { return cardNotes.refuse(on: Set(left)) }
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
