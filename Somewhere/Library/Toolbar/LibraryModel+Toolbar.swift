import Foundation

/// Stepping through places and keeping the inspected card in view.
extension LibraryModel {
    /// Filters and sort order have nothing to act on.
    var hasNoCards: Bool {
        guard hasLoaded else { return false }
        return switch section {
        case .tags: true
        case .trash: trashed.isEmpty
        case .inbox, .all, .favorites, .space, .tag: items.isEmpty
        }
    }

    // MARK: - Back and forward

    var canGoBack: Bool { placeBeforeDetour != nil || history.canGoBack }

    /// From a search that moved here, back is the place it started in.
    func goBack() { show(placeBeforeDetour ?? history.goBack()) }
    func goForward() { show(history.goForward()) }

    private var placeBeforeDetour: LibrarySection? { section == .all ? sectionBeforeSearch : nil }

    private func show(_ place: LibrarySection?) {
        guard let place else { return }
        // Inside a folded Space it would have no row in the sidebar.
        if case .space(let id) = place, let parent = spaces.first(where: { $0.id == id })?.parentID { setCollapsed(parent, false) }
        section = place
        sectionBeforeSearch = nil
    }

    func keepHistoryValid() {
        var valid = history
        valid.keep { place in
            switch place {
            case .inbox, .all, .favorites, .tags, .trash: true
            case .space(let id): spaces.contains { $0.id == id }
            case .tag(let name): tagCounts.contains { Tags.matches($0.name, name) }
            }
        }
        if valid != history { history = valid }
    }

    // MARK: - Keeping the reading position

    /// Use one anchor throughout a drag. Picking another card on each resize lets the grid drift.
    func beginWindowResize() {
        isResizingWindow = true
        holdGridPosition()
    }

    func endWindowResize() {
        isResizingWindow = false
        releaseAfterLayout()
    }

    func holdGridPosition() {
        heldCard = inspectedID.flatMap(cardFrames.hold) ?? cardFrames.cardToHold()
        releaseAfterLayout()
    }

    func inspectorChanged(from old: UUID?) {
        guard (old == nil) != (inspectedID == nil), hasRoomForInspector, section != .tags, gridWidth > 0 else { return }
        // A save just moved to the Trash closes the inspector too, and there is no card left to hold.
        if inspectedID == nil { cardFrames.keep(only: Set(visibleItems.map(\.id))) }
        // Keyboard navigation to a card outside the viewport handles its own scrolling.
        heldCard = if let inspectedID { cardFrames.hold(inspectedID) } else { old.flatMap(cardFrames.hold) ?? cardFrames.cardToHold() }
        releaseAfterLayout()
    }

    /// ScrollViewReader can resolve a target a few turns after the size changes.
    private func releaseAfterLayout() {
        lettingGo?.cancel()
        guard heldCard != nil, !isResizingWindow else { return }
        lettingGo = Task {
            try? await Task.sleep(for: .seconds(SomewhereMotion.move))
            if !Task.isCancelled { heldCard = nil }
        }
    }
}
