import AppKit

extension LibraryModel {
    /// Acts on a key pressed in the library window. Returns false to let the key go on to macOS.
    func handle(_ key: LibraryKey, modifiers: NSEvent.ModifierFlags) -> Bool {
        let modifiers = modifiers.intersection([.command, .shift])
        if settings.isOpen { return settings.handle(key, modifiers: modifiers) }
        // Its buttons have the keys they need.
        if welcome.isOpen { return false }
        if key == .character("f"), modifiers == .command {
            focusSearch()
            return true
        }
        if openItem != nil { return handleInDetail(key, modifiers: modifiers) }
        if modifiers == .command, key == .character("[") || key == .character("]") {
            if key == .character("[") { goBack() } else { goForward() }
            return true
        }
        if section == .tags { return handleInTags(key, modifiers: modifiers) }
        switch key {
        case .character("a") where modifiers == .command: selectAll()
        // The plus shares a key with the equals sign.
        case .character("="), .character("+"): if modifiers.contains(.command) { resizeCards(.bigger) } else { return false }
        case .character("-") where modifiers == .command: resizeCards(.smaller)
        case .escape where !selection.isEmpty || inspectedID != nil: clearSelection()
        case .escape where query.isActive: clearSearch()
        case .left where modifiers != .command: moveSelection(.left, extending: modifiers == .shift)
        case .right where modifiers != .command: moveSelection(.right, extending: modifiers == .shift)
        case .up where modifiers != .command: moveSelection(.up, extending: modifiers == .shift)
        case .down where modifiers != .command: moveSelection(.down, extending: modifiers == .shift)
        case .enter, .space:
            guard let id = itemToOpen else { return false }
            open(id)
        case .delete where !selection.isEmpty: deleteSelection()
        case .character("f") where modifiers.isEmpty && !selection.isEmpty && section != .trash: toggleFavorites(selection)
        default:
            guard section == .inbox, modifiers.isEmpty, let action = SortAction(key, spaces: listedSpaces) else { return false }
            // With nothing selected yet, the first key only shows where sorting starts.
            if selection.isEmpty { visibleItems.first.map { reveal($0.id) } } else { sort(selection, action) }
        }
        return true
    }

    /// What Return and Space open: the save selected on its own, the one in the inspector, or the result the keyboard is on.
    private var itemToOpen: UUID? {
        if selection.count == 1 { return selection.first }
        guard selection.isEmpty else { return nil }
        if let inspectedID { return inspectedID }
        return showsResultList ? currentResult(in: visibleItems) : nil
    }

    /// One item in the Inbox goes straight to the Trash, like the other sorting keys. Anything else asks first.
    func deleteSelection() {
        if section == .trash {
            confirmDelete(selection)
        } else if section == .inbox, selection.count == 1 {
            sort(selection, .trash)
        } else {
            confirmTrash(selection)
        }
    }

    private func handleInDetail(_ key: LibraryKey, modifiers: NSEvent.ModifierFlags) -> Bool {
        if let item = openItem, item.isUnsorted, section == .inbox, modifiers.isEmpty, let action = SortAction(key, spaces: listedSpaces) {
            sortOpenItem(item.id, action)
            return true
        }
        switch key {
        case .left, .up: showItem(offset: -1)
        case .right, .down: showItem(offset: 1)
        case .escape: closeItem()
        case .delete where modifiers == .command:
            if let item = openItem { item.isTrashed ? confirmDelete([item.id]) : confirmTrash([item.id]) }
        case .character("f") where modifiers.isEmpty:
            if let item = openItem, !item.isTrashed { toggleFavorites([item.id]) }
        default: return false
        }
        return true
    }

    /// The arrow keys move between the tags, and Return opens one.
    private func handleInTags(_ key: LibraryKey, modifiers: NSEvent.ModifierFlags) -> Bool {
        let tags = tagCounts.map(\.name)
        guard modifiers.isEmpty, !tags.isEmpty else { return false }
        let current = highlightedTag.flatMap(tags.firstIndex)
        let step: Int
        switch key {
        case .left: step = -1
        case .right: step = 1
        case .up: step = -MasonryLayout.tags(width: gridWidth).columnCount
        case .down: step = MasonryLayout.tags(width: gridWidth).columnCount
        case .enter, .space:
            guard let current else { return false }
            section = .tag(tags[current])
            return true
        case .escape where current != nil:
            highlightedTag = nil
            return true
        default: return false
        }
        guard let current else {
            highlightedTag = tags[0]
            return true
        }
        if tags.indices.contains(current + step) { highlightedTag = tags[current + step] }
        return true
    }
}
