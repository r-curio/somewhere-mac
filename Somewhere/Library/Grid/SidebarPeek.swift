import CoreGraphics
import Observation

/// Opens the folded sidebar over the grid while the pointer stays on it, and folds it again once
/// the pointer has left. The grid doesn't move, as this is only a look.
@MainActor
@Observable
final class SidebarPeek {
    private(set) var isOpen = false

    /// The sidebar in the window's content, from the top left.
    @ObservationIgnored var frame = CGRect.zero
    /// A name is being typed, a Space dragged or a question asked, so the sidebar has to stay.
    @ObservationIgnored var isBusy = false {
        didSet {
            guard isBusy != oldValue else { return }
            if isBusy { cancelOpening() } else if !isInside { closeSoon() }
        }
    }

    @ObservationIgnored private var isInside = false
    @ObservationIgnored private var isMenuOpen = false
    /// Something was clicked before it opened. It was found, so there is nothing to look for.
    @ObservationIgnored private var waitsForReturn = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// Where the pointer settled. Moving on from there starts the wait again.
    @ObservationIgnored private var restingPoint = CGPoint.zero

    /// How long the pointer rests on the icons first, so going past them or on to one of them does
    /// nothing, and how long it may be away, so slipping off the edge doesn't either. Kept short,
    /// as an open sidebar covers the cards.
    private let rest: Duration
    private let grace: Duration

    init(rest: Duration = .milliseconds(300), grace: Duration = .milliseconds(300)) {
        self.rest = rest
        self.grace = grace
    }

    func move(to point: CGPoint) {
        guard !isMenuOpen else { return }
        // The strip's top holds the window buttons, which should stay put under the pointer.
        let isOnTitleBar = point.y < LibraryMetrics.sheetInset + LibraryMetrics.titleBarInset + LibraryMetrics.titleBarHeight
        if isOnTitleBar, !isOpen { leave() } else { enter(at: point) }
    }

    func leave() {
        guard isInside || waitsForReturn else { return }
        isInside = false
        waitsForReturn = false
        if isOpen { closeSoon() } else { cancelOpening() }
    }

    /// A save being dragged, which sends no pointer movement of its own.
    func drag(to point: CGPoint?) {
        if let point, frame.contains(point) { move(to: point) } else { leave() }
    }

    func clicked() {
        guard !isOpen else { return }
        waitsForReturn = true
        cancelOpening()
    }

    /// At once, for typing a name.
    func open() {
        cancelOpening()
        if !isOpen { isOpen = true }
    }

    func close() {
        cancelOpening()
        isInside = false
        if isOpen { isOpen = false }
    }

    func menuOpened() {
        clicked()
        pending?.cancel()
        isMenuOpen = true
    }

    /// The pointer may have gone anywhere while the menu was open.
    func menuClosed(pointer: CGPoint?) {
        guard isMenuOpen else { return }
        isMenuOpen = false
        if let pointer, frame.contains(pointer) {
            isInside = true
        } else {
            isInside = false
            waitsForReturn = false
            closeSoon()
        }
    }

    private func enter(at point: CGPoint) {
        let hasSettled = hypot(point.x - restingPoint.x, point.y - restingPoint.y) <= SomewhereSpacing.s2
        // Once it is open, moving about in it changes nothing.
        guard !isInside || (!isOpen && !hasSettled) else { return }
        isInside = true
        restingPoint = point
        cancelOpening()
        guard !isOpen, !waitsForReturn, !isBusy else { return }
        after(rest) { $0.isOpen = true }
    }

    private func closeSoon() {
        guard isOpen, !isBusy, !isMenuOpen else { return }
        after(grace) { $0.close() }
    }

    private func cancelOpening() {
        pending?.cancel()
        pending = nil
    }

    private func after(_ delay: Duration, _ action: @escaping @MainActor (SidebarPeek) -> Void) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }
}
