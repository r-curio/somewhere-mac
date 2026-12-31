import Foundation

/// Sorting items into Spaces and tagging them. Each change shows at once and is then saved.
extension LibraryModel {
    /// Changes items in the window and on disk. `change` runs twice, on the copy being shown
    /// and on what is on disk at the time of writing, so it should say what to change
    /// ("add this tag") and not what the result should be.
    func edit(_ ids: Set<UUID>, _ change: @escaping @Sendable (inout Item) -> Void) {
        // What is in the Trash counts too: a title field can close just after its item went there.
        let ids = ids.intersection((snapshot.items + snapshot.trashed).map(\.id))
        guard !ids.isEmpty else { return }
        perform { snapshot in
            for index in snapshot.items.indices where ids.contains(snapshot.items[index].id) {
                change(&snapshot.items[index])
            }
            for index in snapshot.trashed.indices where ids.contains(snapshot.trashed[index].id) {
                change(&snapshot.trashed[index])
            }
        } write: { store in
            try Self.forEach(ids) { try store.edit(itemID: $0, change) }
        }
    }

    /// Tries every item before reporting the first failure, so one unreadable or
    /// just-deleted item doesn't stop the rest of a selection.
    nonisolated static func forEach(_ ids: Set<UUID>, _ body: (UUID) throws -> Void) throws {
        var failure: (any Error)?
        for id in ids {
            do { try body(id) } catch { failure = failure ?? error }
        }
        if let failure { throw failure }
    }

    // MARK: - Favorites

    func areFavorites(_ ids: Set<UUID>) -> Bool {
        snapshot.items.allSatisfy { !ids.contains($0.id) || $0.isFavorite }
    }

    /// Adds them all, unless every one is a favorite already.
    func toggleFavorites(_ ids: Set<UUID>) {
        let isFavorite = !areFavorites(ids)
        edit(ids) { $0.isFavorite = isFavorite }
    }

    // MARK: - Tags

    var tagCounts: [Tags.Count] {
        // Read even when the answer is known, so views notice when the items change.
        let items = snapshot.items
        if let counts = known.tagCounts { return counts }
        let counts = Tags.counts(in: items)
        known.tagCounts = counts
        return counts
    }

    /// Adds a tag, reusing the library's spelling when the tag already exists.
    func addTag(_ text: String, to ids: Set<UUID>) {
        guard let typed = Tags.normalised(text) else { return }
        let tag = tagCounts.first { Tags.matches($0.name, typed) }?.name ?? typed
        edit(ids) { $0.tags = Tags.adding(tag, to: $0.tags) }
    }

    func removeTag(_ tag: String, from ids: Set<UUID>) {
        edit(ids) { $0.tags = Tags.removing(tag, from: $0.tags) }
    }

    // MARK: - Spaces

    /// The item's Spaces that still exist, in sidebar order.
    func spaces(of item: Item) -> [Space] {
        spaces.filter { item.spaceIDs.contains($0.id) }
    }

    /// Puts items in a Space as well as any they're already in. That sorts them, so they leave the Inbox.
    func add(_ ids: Set<UUID>, toSpace space: UUID) {
        edit(ids) {
            if !$0.spaceIDs.contains(space) { $0.spaceIDs.append(space) }
            // Put back where AI once had it, it is the user's own choice.
            if $0.ai.sortedInto == space { $0.ai.sortedInto = nil }
            $0.inInbox = false
        }
    }

    /// From the menus. In the Inbox this sorts the items, so the next one is selected.
    func moveSelected(_ ids: Set<UUID>, toSpace space: UUID) {
        if section == .inbox, openItem == nil { sort(ids, .space(space)) } else { add(ids, toSpace: space) }
    }

    func remove(_ ids: Set<UUID>, fromSpace space: UUID) {
        edit(ids) { $0.leave(space) }
    }

    func areSortedByAI(_ ids: Set<UUID>) -> Bool {
        snapshot.items.allSatisfy { !ids.contains($0.id) || $0.isSortedByAI }
    }

    /// Undoes what AI filed by itself, in whichever Spaces that was.
    func putBackInUnsorted(_ ids: Set<UUID>) {
        edit(ids) { if let space = $0.ai.sortedInto { $0.leave(space) } }
    }

    /// Makes a Space at the end of the list, with `ids` in it.
    func createSpace(named text: String, adding ids: Set<UUID> = []) {
        guard let name = Self.spaceName(text) else { return }
        perform { _ in } write: { store in
            let space = try store.createSpace(named: name)
            try Self.forEach(ids) { id in
                try store.edit(itemID: id) {
                    $0.spaceIDs.append(space.id)
                    $0.inInbox = false
                }
            }
        }
    }

    func renameSpace(_ id: UUID, to text: String) {
        guard let name = Self.spaceName(text), spaces.first(where: { $0.id == id })?.name != name else { return }
        perform { snapshot in
            if let index = snapshot.spaces.firstIndex(where: { $0.id == id }) { snapshot.spaces[index].name = name }
        } write: { store in
            try store.editSpace(id) { $0.name = name }
        }
    }

    /// Moves a Space to `index` among those inside `parent`, or at the top level.
    func moveSpace(_ id: UUID, into parent: UUID?, at index: Int) {
        guard SpaceTree.moving(id, into: parent, at: index, in: spaces) != spaces else { return }
        if let parent { setCollapsed(parent, false) }
        perform { snapshot in
            snapshot.spaces = SpaceTree.moving(id, into: parent, at: index, in: snapshot.spaces)
        } write: { store in
            try store.moveSpace(id: id, into: parent, to: index)
        }
    }

    /// `nil` for the folder it starts with.
    func setIcon(_ icon: SpaceIcon?, ofSpace id: UUID) {
        changeLook(of: id) { $0.icon = icon?.icon == SpaceIcon.standard ? nil : icon?.savedName }
    }

    func setColour(_ colour: SpaceColour?, ofSpace id: UUID) {
        changeLook(of: id) { $0.colour = colour?.rawValue }
    }

    private func changeLook(of id: UUID, _ change: @escaping @Sendable (inout Space) -> Void) {
        perform { snapshot in
            if let index = snapshot.spaces.firstIndex(where: { $0.id == id }) { change(&snapshot.spaces[index]) }
        } write: { store in
            try store.editSpace(id, change)
        }
    }

    /// Removes the Space and the ones inside it. Their items stay in the library.
    func deleteSpace(_ id: UUID) {
        perform { $0.spaces = SpaceTree.removing(id, from: $0.spaces) } write: { try $0.delete(spaceID: id) }
    }

    // MARK: - The sidebar

    /// Opens a place chosen by hand, which is where clearing the search should stay.
    func choose(_ section: LibrarySection) {
        endTextEditing()
        self.section = section
        sectionBeforeSearch = nil
        // Chosen by name while its parent is collapsed, it still needs a row.
        if case .space(let id) = section, let parent = spaces.first(where: { $0.id == id })?.parentID { setCollapsed(parent, false) }
    }

    /// The number beside a place. None for the Trash.
    func count(for section: LibrarySection) -> Int {
        switch section {
        case .inbox: inboxCount
        case .all: items.count
        case .favorites: favoriteCount
        case .tags: tagCounts.count
        case .space(let id): spaceCounts[id] ?? 0
        case .trash, .tag: 0
        }
    }

    // MARK: - Collapsing

    /// The Spaces with a row in the sidebar: all but those inside a collapsed one.
    var listedSpaces: [Space] {
        spaces.filter { space in space.parentID.map { !collapsedSpaces.contains($0) } ?? true }
    }

    func setCollapsed(_ id: UUID, _ isCollapsed: Bool) {
        if isCollapsed { collapsedSpaces.insert(id) } else { collapsedSpaces.remove(id) }
        // The open Space would lose its row, so its parent opens instead.
        if isCollapsed, let hidden = spaces.first(where: { section == .space($0.id) }), hidden.parentID == id { section = .space(id) }
    }

    private static func spaceName(_ text: String) -> String? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
}
