import SwiftUI

/// The Daylight library with a folding sidebar, grid and selection inspector.
struct LibraryView: View {
    @HotReload() private var hotReload
    @Bindable var model: LibraryModel
    var dropState = LibraryDropState()
    /// Told where the first window button goes, at every step of the sidebar folding.
    var moveWindowButtons: (CGFloat) -> Void = { _ in }
    /// Folded to a strip of icons.
    @State private var isSidebarHidden = false
    @State private var editing = SpaceEditing()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(WordMeaning.settingKey) private var searchesByMeaning = true
    @AppStorage(SpaceSuggestions.settingKey) private var suggestsSpaces = true

    var body: some View {
        let isCovered = model.openItem != nil || model.settings.isOpen || model.welcome.isOpen
        let peek = dropState.peek
        let target = SidebarFold(openness: isSidebarHidden && !peek.isOpen ? 0 : 1, docked: isSidebarHidden ? 0 : 1)
        GeometryReader { proxy in
            let width = LibraryMetrics.inspectorWidth(in: proxy.size.width)
            let compact = proxy.size.width < target.dockedWidth + width + 350
            SidebarFolding(fold: target) { fold in
                library(fold, inspectorWidth: width, compactInspector: compact)
                    .transaction(value: target) { $0.animation = nil }
                    .onChange(of: model.settings.isOpen || model.welcome.isOpen ? LibraryMetrics.windowButtonsLeading : fold.windowButtonsLeading, initial: true) {
                        moveWindowButtons($1)
                    }
            }
            .onChange(of: compact, initial: true) { model.hasRoomForInspector = !$1 }
            // A hover only overlays the grid. Docking changes its width immediately.
            .animation(reduceMotion ? nil : .easeOut(duration: SomewhereMotion.peek), value: peek.isOpen)
            .transaction(value: isSidebarHidden) { $0.disablesAnimations = true }
        }
        .ignoresSafeArea(edges: .top)
        .onChange(of: isCovered) { peek.close() }
        // Settings opens over the library, so a search can be waiting under it.
        .onChange(of: searchesByMeaning) { model.updateTextMatches() }
        .task(id: suggestsSpaces ? model.revision : nil, priority: .utility) { await model.updateSuggestions() }
        .onChange(of: editing.isBusy) { peek.isBusy = editing.isBusy }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in peek.menuOpened() }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            peek.menuClosed(pointer: Self.pointer)
        }
    }

    private func library(_ fold: SidebarFold, inspectorWidth: CGFloat, compactInspector: Bool) -> some View {
        HStack(spacing: 0) {
            LibrarySidebar(
                model: model, dropState: dropState, editing: editing,
                isDocked: !isSidebarHidden, setDocked: { setSidebarHidden(!$0) }, show: showSidebar, rename: rename
            )
            .frame(width: fold.width)
            .overlay(alignment: .trailing) { LibraryAccent.line.frame(width: 1) }
            .environment(\.sidebarFold, fold)
            // Out to the window's edges, and over the sheet where it covers it.
            .background(SomewhereTheme.daylight.window.color)
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .global) { phase in
                // An open save or Settings lies over it, and a sidebar that is open already has nothing to show.
                let canPeek = isSidebarHidden && model.openItem == nil && !model.settings.isOpen && !model.welcome.isOpen
                if canPeek, case .active(let point) = phase { dropState.peek.move(to: point) } else { dropState.peek.leave() }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                dropState.peek.frame = $0
            }
            .frame(width: fold.dockedWidth, alignment: .leading)
            .zIndex(1)
            VStack(spacing: .zero) {
                LibraryToolbar(
                    model: model,
                    leadingInset: LibraryMetrics.contentPadding
                        + (LibraryMetrics.sheetActionsClearance - LibraryMetrics.contentPadding) * fold.sheetActions
                )
                LibraryProblemBar(model: model)
                LibraryContent(model: model, isInspecting: isInspecting && !compactInspector)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .trailing) {
                        if compactInspector, isInspecting, let item = model.inspectedItem {
                            ItemInspector(model: model, item: item, width: inspectorWidth)
                                .transition(.identity)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        ZStack(alignment: .bottom) {
                            if model.selection.count > 1 {
                                SelectionBar(model: model)
                                    .padding(.bottom, SomewhereSpacing.s5)
                                    .transition(.selectionBar(reduceMotion: reduceMotion))
                            }
                        }
                        .animation(reduceMotion ? nil : SelectionBarMetrics.arrive, value: model.selection.count > 1)
                    }
            }
            // The bars above the grid push it down, and give the room back.
            .animatesLayout(with: [model.query.hasFilters, model.hasProblem])
            .overlay(alignment: .topLeading) {
                if fold.sheetActions > 0 {
                    FoldedSidebarActions { setSidebarHidden(false) }
                        .fixedSize()
                        // Opens into the room the toolbar has made, clear of its first button.
                        .frame(width: LibraryMetrics.sheetActionsWidth * fold.sheetActions, alignment: .leading)
                        .clipShape(Rectangle().inset(by: -SomewhereStroke.hairline))
                        .frame(height: LibraryMetrics.titleBarHeight)
                        .padding(.top, LibraryMetrics.titleBarInset)
                        .padding(.leading, LibraryMetrics.contentPadding)
                        .opacity(fold.sheetActions)
                }
            }
            .background(SomewhereColor.sheet)
            // Inside the edge, since the ring is as dark as the window around it.
            .overlay { if dropState.isOverPlace { DropRing(cornerRadius: SomewhereRadius.md).padding(SomewhereSpacing.s1) } }
            .clipShape(SheetShape(covered: fold.covered))
            // The sheet is light in every theme, whatever the window around it.
            .environment(\.colorScheme, .light)
            // One save on its own opens beside the grid, which stays in view.
            if !compactInspector, let item = model.inspectedItem, model.section != .tags {
                ItemInspector(model: model, item: item, width: inspectorWidth)
                    .environment(\.colorScheme, .light)
                    .transition(.identity)
            }
        }
        .transaction(value: isInspecting) { $0.animation = nil }
        .background(SomewhereTheme.daylight.window.color.ignoresSafeArea())
        // Keeps Tab and VoiceOver inside the open item, the first steps or Settings.
        .disabled(model.openItem != nil || model.settings.isOpen || model.welcome.isOpen)
        .accessibilityHidden(model.openItem != nil || model.settings.isOpen || model.welcome.isOpen)
        // Over the window rather than in place of the grid, so the grid keeps its scroll position.
        .overlay {
            ZStack {
                if let item = model.openItem {
                    SomewhereColor.text.opacity(LibraryMetrics.scrimOpacity)
                        .ignoresSafeArea()
                        .onTapGesture { model.closeItem() }
                        .accessibilityHidden(true)
                        .transition(.somewhereFade)
                    ItemDetailView(model: model, item: item)
                        .environment(\.colorScheme, .light)
                        .ignoresSafeArea()
                        .disabled(model.settings.isOpen)
                        .accessibilityHidden(model.settings.isOpen)
                        .compositingGroup()
                        // Out of the card that was clicked, and back into it.
                        .transition(.somewhereGrow(from: model.openedFrom))
                        // Stays in front while both leave, or the scrim greys the sheet on its way out.
                        .zIndex(1)
                }
            }
        }
        .overlay {
            if let step = model.welcome.step {
                WelcomeView(model: model, step: step)
                    .disabled(model.settings.isOpen)
                    .accessibilityHidden(model.settings.isOpen)
                    .compositingGroup()
                    .transition(.somewhereFade)
            }
        }
        // Also over it, so the library is as you left it when Settings closes.
        .overlay {
            if model.settings.isOpen { SettingsView(navigation: model.settings).compositingGroup().transition(.somewhereFade) }
        }
        .environment(\.somewhereTheme, .daylight)
        .alert(
            model.pendingTrash.count == 1
                ? Text("Move this save to the Trash?") : Text("Move \(model.pendingTrash.count) saves to the Trash?"),
            isPresented: Binding { !model.pendingTrash.isEmpty } set: { if !$0 { model.pendingTrash = [] } },
            presenting: model.pendingTrash
        ) { ids in
            Button("Move to Trash", role: .destructive) { model.trash(ids) }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            model.pendingDelete.count == 1 ? Text("Delete this save?") : Text("Delete \(model.pendingDelete.count) saves?"),
            isPresented: Binding { !model.pendingDelete.isEmpty } set: { if !$0 { model.pendingDelete = [] } },
            presenting: model.pendingDelete
        ) { ids in
            Button("Delete", role: .destructive) { model.deleteForGood(ids) }
            Button("Cancel", role: .cancel) {}
        } message: { ids in
            Text(ids.count == 1 ? "It goes to the macOS Trash" : "They go to the macOS Trash")
        }
    }
}

private extension LibraryView {
    var isInspecting: Bool { model.inspectedItem != nil && model.section != .tags }

    func setSidebarHidden(_ isHidden: Bool) {
        // Keeps a Space name that is being typed.
        guard isHidden != isSidebarHidden else { return }
        endTextEditing()
        model.holdGridPosition()
        isSidebarHidden = isHidden
        dropState.peek.close()
    }

    /// For typing a name in it. A folded one only opens for as long as that takes.
    func showSidebar() {
        if isSidebarHidden { dropState.peek.open() }
    }

    /// Names are typed in the row, so the sidebar opens for it.
    func rename(_ space: Space) {
        showSidebar()
        if let parent = space.parentID { model.setCollapsed(parent, false) }
        editing.renaming = space.id
    }

    /// Where the pointer is in the window's content, from the top left.
    static var pointer: CGPoint? {
        guard let window = NSApp.keyWindow, let height = window.contentView?.bounds.height else { return nil }
        let point = window.mouseLocationOutsideOfEventStream
        return CGPoint(x: point.x, y: height - point.y)
    }
}

extension LibraryView {
    /// The same as a share of the window, for something that opens out of what was clicked.
    static var pointerPlace: UnitPoint {
        guard let pointer, let size = NSApp.keyWindow?.contentView?.bounds.size, size.width > 0, size.height > 0 else { return .center }
        return UnitPoint(x: pointer.x / size.width, y: pointer.y / size.height)
    }
}

// MARK: - Content

private struct LibraryContent: View {
    let model: LibraryModel
    let isInspecting: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        // One is gone as soon as the next is there, so only ever one grid says where its cards are.
        content.transition(.identity)
            .fadesIn(with: Shown(model))
    }

    @ViewBuilder private var content: some View {
        let items = model.visibleItems, place = GridPlace(model)
        if !model.hasLoaded, model.couldNotLoad {
            LibraryUnreadableView(model: model)
        } else if !model.hasLoaded {
            Color.clear
        } else if items.isEmpty, model.previewColour != nil {
            Text("No matching colors").foregroundStyle(SomewhereColor.textMuted)
        } else if items.isEmpty, model.query.isActive {
            NoResults(model: model)
        } else if model.section == .tags, !model.tagCounts.isEmpty {
            TagList(model: model)
        } else if items.isEmpty {
            EmptyLibraryView(model: model)
        } else {
            GeometryReader { proxy in
                let width = proxy.size.width - LibraryMetrics.contentPadding * 2
                let layout = MasonryLayout.library(width: width, inspecting: isInspecting)
                ScrollViewReader { scroll in
                    LibraryScrollView {
                        VStack(alignment: .trailing, spacing: LibraryMetrics.gridSpacing) {
                            if showsEmptyTrash {
                                Button("Empty Trash") { model.confirmEmptyTrash() }
                                    .buttonStyle(.somewhere(size: .small))
                            }
                            MasonryGrid(
                                model: model, items: items, place: place, layout: layout, windowHeight: proxy.size.height, top: gridTop
                            )
                        }
                        .padding([.horizontal, .bottom], LibraryMetrics.contentPadding)
                        .padding(.top, LibraryMetrics.gridTop)
                        .frame(minHeight: proxy.size.height, alignment: .top)
                        .modifier(BoxSelection(model: model, frames: model.cardFrames))
                        .id(Self.top)
                    }
                    .onContinuousHover { phase in
                        if case .active(let point) = phase, isEnabled { model.gridHover.pointerMoved(to: point) } else { model.gridHover.pointerMoved(to: nil) }
                    }
                    // Covered by an open save or Settings, it may never hear that the pointer left.
                    .onChange(of: isEnabled) { if !isEnabled { model.gridHover.pointerMoved(to: nil) } }
                    .onDisappear { model.gridHover.pointerMoved(to: nil) }
                    // Each place and each search starts at the top. The grid itself stays, as making it and
                    // every card again takes long enough to see.
                    .onChange(of: place) { start(scroll) }
                    .onChange(of: model.query.text) { start(scroll) }
                    .onChange(of: model.revealed) {
                        guard model.revealed != nil else { return }
                        scroll.scrollTo(MasonryGrid.target)
                        model.revealed = nil
                    }
                    .onChange(of: layout) {
                        if let held = model.heldCard { scroll.scrollTo(MasonryGrid.heldTarget, anchor: held.anchor) }
                    }
                }
                .onChange(of: width, initial: true) { model.gridWidth = width }
                .transition(.identity)
            }
        }
    }

    private var showsEmptyTrash: Bool { model.section == .trash && !model.query.isActive }

    private var gridTop: CGFloat {
        LibraryMetrics.gridTop + (showsEmptyTrash ? SomewhereControlSize.small.height + LibraryMetrics.gridSpacing : 0)
    }

    private static let top = "top of the grid"

    /// At the top, or on the selected card after a change of order.
    private func start(_ scroll: ScrollViewProxy) {
        let showsSelected = model.revealedNext != nil
        model.revealedNext = nil
        if !showsSelected { scroll.scrollTo(Self.top, anchor: .top) }
        // A turn later, when the new cards have been laid out. Fewer of them would stop short of the top before that.
        DispatchQueue.main.async {
            if showsSelected { scroll.scrollTo(MasonryGrid.target, anchor: .center) } else { scroll.scrollTo(Self.top, anchor: .top) }
        }
    }

    /// What fades in as one when it changes. Not for each letter typed in search, which would make it flicker,
    /// and only once there are results to show.
    private struct Shown: Equatable {
        let place: GridPlace
        let hasResults: Bool
        let isEmpty: Bool
        let hasLoaded: Bool

        @MainActor init(_ model: LibraryModel) {
            place = GridPlace(model)
            hasResults = model.hasTextResults
            isEmpty = model.visibleItems.isEmpty
            hasLoaded = model.hasLoaded
        }
    }
}

/// What the grid shows, but for the words in the search field.
private struct GridPlace: Hashable {
    let section: LibrarySection
    let order: LibraryViewOptions.Order
    let picks: [LibraryQuery.Pick]

    @MainActor init(_ model: LibraryModel) {
        section = model.section
        order = model.view.order
        picks = model.query.picks
    }
}

/// Columns of cards. Every card's place is worked out up front, so the grid can go straight to
/// any of them, and only the ones near the visible area are built, however large the library is.
/// `CardBuild` decides which. The grid itself has places for more of them, and is drawn again only when those change.
private struct MasonryGrid: View {
    /// What to scroll to: empty views behind the card the keyboard is on and the held one, which may not be built.
    static let target = "card to scroll to"
    static let heldTarget = "card to keep in place"

    let model: LibraryModel
    let items: [Item]
    let place: GridPlace
    let layout: MasonryLayout
    let windowHeight: CGFloat
    let top: CGFloat

    /// The part of the grid in view, in steps, and what was shown then. `nil` until the grid is in the window.
    @State private var seen: Seen?
    /// The grid's own, so one made again after the list of tags doesn't start with every card the last one had.
    @State private var build = CardBuild()
    /// The place whose cards out of view are built too. A new place first builds only what is in view.
    @State private var settled: GridPlace?

    var body: some View {
        let placement = model.placement(of: items, in: layout)
        // Scrolling happens a moment after it is asked for, so this stays on the card.
        let searchCursor = model.hasTextResults && model.selection.isEmpty ? model.currentResult(in: items) : nil
        let targets = [model.cursor, model.heldCard?.id].map { card in
            card.flatMap { id in items.firstIndex { $0.id == id } }.map { placement.frames[$0] }
        }
        let near = nearby(targets: targets.compactMap { $0 })
        let shown = items.indices.filter { index in near.contains { $0.intersects(placement.frames[index]) } }
        let _ = build.show(
            shown.map { CardBuild.Place(id: items[$0].id, frame: placement.frames[$0]) }, visible: visible,
            held: targets[1], target: targets[0], aim: Aim(shown: shownNow, cursor: model.cursor, reveals: model.reveals),
            buildsAhead: buildsAhead
        )
        Placed(frames: shown.map { placement.frames[$0] }, height: placement.height) {
            // Keyed by item, so a new save only adds its own card.
            ForEach(shown.map { items[$0] }) { item in
                let slot = build.slot(item.id)
                CardSlot(
                    model: model, slot: slot, asked: slot.asked, item: item, width: layout.columnWidth,
                    isSearchCursor: searchCursor == item.id
                )
                    // A card takes its new size at once and then moves as one piece.
                    .transaction { $0.animation = nil }
                    .geometryGroup()
                    .transition(.somewhereGrow())
            }
        }
        // A save arriving, leaving or moving up: the others make room for it or close up.
        .animatesLayout(with: items.map(\.id))
        // Changes in available width take effect in one layout pass.
        .transaction(value: layout) {
            $0.animation = nil
            $0.disablesAnimations = true
        }
        // Another place and results are there at once. Nothing typed, or picked by dragging a colour, waits
        // for cards to move.
        .transaction(value: Found(shown: shownNow, previewColour: model.previewColour, matches: model.textMatches)) {
            $0.animation = nil
            $0.disablesAnimations = true
        }
        .background {
            Placed(frames: targets.map { $0 ?? .zero }, height: placement.height) {
                Color.clear.accessibilityHidden(true).id(Self.target)
                Color.clear.accessibilityHidden(true).id(Self.heldTarget)
            }
        }
        .onChange(of: placement, initial: true) { place(items, placement) }
        .onChange(of: items) { place(items, placement) }
        // The same cards in the same places, but lower or higher in what scrolls.
        .onChange(of: top) { place(items, placement) }
        // The height too: a taller window shows more without scrolling.
        .onGeometryChange(for: CGRect.self) { [windowHeight] proxy in
            CGRect(x: 0, y: -proxy.frame(in: .scrollView).minY, width: .greatestFiniteMagnitude, height: windowHeight)
        } action: { visible in
            model.cardFrames.visible = visible.offsetBy(dx: 0, dy: top)
            model.gridHover.scrolled()
            look(at: visible)
        }
        // Once the place has faded in, so building the rest doesn't hold that up.
        .task(id: shownNow) {
            try? await Task.sleep(for: .seconds(SomewhereMotion.fade))
            if Task.isCancelled { return }
            // It may have ended up where the last one was, when nothing above says so.
            if model.cardFrames.visible.height > 0 { look(at: model.cardFrames.visible.offsetBy(dx: 0, dy: -model.cardFrames.top)) }
            settled = place
        }
    }

    private func look(at visible: CGRect) {
        build.scrolled(to: visible)
        seen = Seen(shown: shownNow, area: CardFrames.inSteps(visible))
    }

    private func place(_ items: [Item], _ placement: MasonryLayout.Placement) {
        model.cardFrames.top = top
        model.cardFrames.place(items, placement)
        model.gridHover.update()
    }

    /// What starts at its top when it changes.
    private struct Shown: Hashable {
        let place: GridPlace
        let text: String
    }

    private var shownNow: Shown { Shown(place: place, text: model.query.text) }

    /// What may make the grid scroll to the card the keyboard is on.
    private struct Aim: Hashable {
        let shown: Shown
        let cursor: UUID?
        let reveals: Int
    }

    /// Compared, so scrolling within one step doesn't draw the grid again.
    private struct Seen: Equatable {
        let shown: Shown
        let area: CGRect
    }

    /// What decides which saves are shown, but for changes to the saves themselves, which do move the cards.
    private struct Found: Equatable {
        let shown: Shown
        let previewColour: String?
        let matches: [UUID]?
    }

    /// The part of the grid in view. Something else shown is about to start at its top, so nothing is built where
    /// the last one was.
    private var visible: CGRect {
        guard seen?.shown == shownNow else { return CGRect(x: 0, y: 0, width: .greatestFiniteMagnitude, height: windowHeight) }
        return model.cardFrames.visible.offsetBy(dx: 0, dy: -model.cardFrames.top)
    }

    /// Once the place has settled. Dragging a colour finds other saves many times a second, so that builds no more
    /// than can be seen.
    private var buildsAhead: Bool { settled == place && model.previewColour == nil }

    /// What is in view, what is around it once cards are built there, and the same for the cards that may be scrolled to.
    private func nearby(targets: [CGRect]) -> [CGRect] {
        let inView = seen.flatMap { $0.shown == shownNow ? $0.area : nil } ?? CardFrames.inSteps(visible)
        return [buildsAhead ? CardFrames.places(around: inView, windowHeight: windowHeight) : inView]
            + targets.map { CGRect(x: 0, y: $0.midY - windowHeight, width: inView.width, height: windowHeight * 2) }
    }
}

/// Puts each view in its own frame.
private struct Placed: Layout {
    let frames: [CGRect]
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// A card's place in the grid, empty until the card is built. The card lies over a view that is always there: with
/// one or the other in its place, the grid would go through all its places and lay them out for each card built.
private struct CardSlot: View {
    let model: LibraryModel
    let slot: CardBuild.Slot
    let asked: Int
    let item: Item
    let width: CGFloat
    let isSearchCursor: Bool

    var body: some View {
        Color.clear.accessibilityHidden(true).overlay(alignment: .topLeading) {
            if slot.isBuilt { GridCard(model: model, item: item, width: width, isSearchCursor: isSearchCursor) }
        }
    }
}

/// A card that can be selected and opened. Its own view, so a click redraws the cards on
/// screen and not the whole grid, which would measure every item again.
private struct GridCard: View {
    let model: LibraryModel
    let item: Item
    let width: CGFloat
    let isSearchCursor: Bool

    var body: some View {
        let isHovered = model.gridHover.card(item.id).isHovered
        ItemCard(item: item, picture: model.picture(for: item), icon: model.icon(for: item), motion: motion, isHovered: isHovered, width: width)
            .modifier(SelectionMarks(
                isSelected: model.selection.contains(item.id) || isSearchCursor,
                showsCheck: model.selection.count > 1,
                isOnText: model.picture(for: item) == nil,
                isHovered: isHovered
            ))
            .modifier(CardNoteMark(note: model.cardNotes.note(on: item.id)))
            .shakes(with: model.cardNotes.refusals[item.id] ?? 0)
            .modifier(ItemClicks(model: model, id: item.id))
            .modifier(SuggestionMark(model: model, id: item.id, isHovered: isHovered))
            .modifier(ItemMenu(model: model, item: item, notes: model.cardNotes) { model.gridHover.pointer(on: item.id) })
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.open(item.id) }
            .help(hint(isHovered: isHovered))
    }

    /// Where the words were found is only looked up for the card that is asked about, as it goes through all its text.
    private func hint(isHovered: Bool) -> String {
        guard model.hasTextResults, isHovered || NSWorkspace.shared.isVoiceOverEnabled else { return item.displayTitle }
        let words = SearchMatch.words(in: model.query.text)
        return SearchMatch.place(for: words, in: item, title: item.displayTitle)?.text ?? item.displayTitle
    }

    /// A GIF or video, or a post's, which plays muted under the pointer.
    private var motion: URL? {
        guard [.gif, .video, .post].contains(item.type), let url = model.store?.originalURL(for: item) else { return nil }
        return CardMotion.plays(url) ? url : nil
    }
}

/// Click selects one save and shows it beside the grid; Command adds or takes away one more, Shift a range.
/// Double-click opens it over the window.
struct ItemClicks: ViewModifier {
    let model: LibraryModel
    let id: UUID

    func body(content: Content) -> some View {
        content.onTapGesture {
            let event = NSApp.currentEvent
            let kind = LibraryModel.ClickKind(event?.modifierFlags ?? [])
            endTextEditing()
            // Counted here: a separate double-click gesture would hold up every single click.
            if event?.clickCount == 2, kind == .plain { model.open(id, from: LibraryView.pointerPlace) } else { model.select(id, kind) }
        }
    }
}
