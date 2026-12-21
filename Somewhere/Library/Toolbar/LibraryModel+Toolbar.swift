import Foundation

/// Stepping through places and changing the size of the cards.
extension LibraryModel {
    /// The card size, filters, order and layout have nothing to act on.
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

    // MARK: - Card size

    enum CardStep {
        case bigger, smaller
    }

    /// The size that changes the number of columns by one, or `nil` at either end.
    func cardSize(_ step: CardStep) -> CGFloat? {
        let layout = MasonryLayout.library(width: gridWidth, cardSize: view.cardSize)
        let count = layout.columnCount + (step == .bigger ? -1 : 1)
        guard count > 0 else { return nil }
        let width = (gridWidth - layout.spacing * CGFloat(count - 1)) / CGFloat(count)
        let size = LibraryViewOptions.clamped(width.rounded(.down))
        return MasonryLayout.library(width: gridWidth, cardSize: size).columnCount == layout.columnCount ? nil : size
    }

    func resizeCards(_ step: CardStep) {
        guard !showsList, !hasNoCards, let size = cardSize(step) else { return }
        holdPlace()
        setCardSize(size)
        releasePlace()
    }

    func setCardSize(_ size: CGFloat) {
        let old = MasonryLayout.library(width: gridWidth, cardSize: view.cardSize)
        view.cardSize = LibraryViewOptions.clamped(size)
        let new = MasonryLayout.library(width: gridWidth, cardSize: view.cardSize)
        let items = visibleItems
        guard new != old, let heldCard, let index = items.firstIndex(where: { $0.id == heldCard.id }) else { return }
        let placement = placement(of: items, in: new), window = cardFrames.visible
        let top = heldCard.visible(around: cardFrames.inContent(placement.frames[index]), height: window.height).minY
        heldScroll += min(max(top, 0), max(cardFrames.top + placement.height + LibraryMetrics.contentPadding - window.height, 0)) - window.minY
    }

    /// Remembers the card in the middle of the window, which stays there while the size changes.
    func holdPlace() {
        isResizing = true
        heldCard = cardFrames.cardToHold()
    }

    func releasePlace() {
        isResizing = false
        saveView()
        // After the grid has been laid out for the last change.
        DispatchQueue.main.async { self.heldCard = nil }
    }
}
