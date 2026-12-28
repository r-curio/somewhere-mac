import SwiftUI

/// The main library window, in the theme's colour: the sidebar on the left, and the grid of the
/// chosen place on a light sheet set into the window.
struct LibraryView: View {
    @HotReload() private var hotReload
    @Bindable var model: LibraryModel
    var dropState = LibraryDropState()
    var themes = ThemeStore.shared
    /// Told where the first window button goes, at every step of the sidebar folding.
    var moveWindowButtons: (CGFloat) -> Void = { _ in }
    /// Folded to a strip of icons.
    @AppStorage("SidebarHidden") private var isSidebarHidden = false
    @State private var editing = SpaceEditing()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCovered = model.openItem != nil || model.settings.isOpen || model.welcome.isOpen
        let peek = dropState.peek
        let target = SidebarFold(openness: isSidebarHidden && !peek.isOpen ? 0 : 1, docked: isSidebarHidden ? 0 : 1)
        SidebarFolding(fold: target) { fold in
            library(fold)
                // The fold is the only thing moving here. Anything else would lag behind it.
                .transaction(value: target) { $0.animation = nil }
                .onChange(of: model.settings.isOpen || model.welcome.isOpen ? LibraryMetrics.windowButtonsLeading : fold.windowButtonsLeading, initial: true) {
                    moveWindowButtons($1)
                }
        }
        // The first wins where both change: a sidebar kept open moves with the cards.
        .animation(reduceMotion ? nil : .easeInOut(duration: SomewhereMotion.fold), value: isSidebarHidden)
        .animation(reduceMotion ? nil : .easeOut(duration: SomewhereMotion.peek), value: peek.isOpen)
        .onChange(of: isCovered) { peek.close() }
        .onChange(of: editing.isBusy) { peek.isBusy = editing.isBusy }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in peek.menuOpened() }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            peek.menuClosed(pointer: Self.pointer)
        }
    }

    private func library(_ fold: SidebarFold) -> some View {
        HStack(spacing: LibraryMetrics.sheetInset) {
            LibrarySidebar(
                model: model, dropState: dropState, editing: editing,
                isDocked: !isSidebarHidden, setDocked: { setSidebarHidden(!$0) }, show: showSidebar, rename: rename
            )
            .frame(width: fold.width)
            .environment(\.sidebarFold, fold)
            // Out to the window's edges, and over the sheet where it covers it.
            .background(themes.theme.window.color.padding(-LibraryMetrics.sheetInset))
            .contentShape(Rectangle().inset(by: -LibraryMetrics.sheetInset))
            .onContinuousHover(coordinateSpace: .global) { phase in
                // An open save or Settings lies over it, and a sidebar that is open already has nothing to show.
                let canPeek = isSidebarHidden && model.openItem == nil && !model.settings.isOpen && !model.welcome.isOpen
                if canPeek, case .active(let point) = phase { dropState.peek.move(to: point) } else { dropState.peek.leave() }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                dropState.peek.frame = $0.insetBy(dx: -LibraryMetrics.sheetInset, dy: -LibraryMetrics.sheetInset)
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
                LibraryContent(model: model, isSidebarFolded: isSidebarHidden, isInspecting: isInspecting)
                    // As wide as it will be when the fold ends, so the cards find their places once.
                    .padding(.trailing, (isSidebarHidden ? SidebarFold.folded : .open).width - fold.dockedWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            if let item = model.inspectedItem, model.section != .tags {
                ItemInspector(model: model, item: item)
                    .environment(\.colorScheme, .light)
                    .transition(reduceMotion ? .somewhereFade : .move(edge: .trailing))
            }
        }
        // The sheet makes room for the inspector while it comes in.
        .animatesLayout(with: isInspecting)
        .padding(LibraryMetrics.sheetInset)
        // Into the title bar, level with the window buttons.
        .ignoresSafeArea(edges: .top)
        .background(themes.theme.window.color.ignoresSafeArea())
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
        .environment(\.somewhereTheme, themes.theme)
        // A new theme washes over the window.
        .animation(.easeInOut(duration: SomewhereMotion.fold), value: themes.theme)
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
    let isSidebarFolded: Bool
    let isInspecting: Bool

    var body: some View {
        // One is gone as soon as the next is there, so only ever one grid says where its cards are.
        content.transition(.identity)
            .fadesIn(with: Shown(model))
    }

    @ViewBuilder private var content: some View {
        let items = model.visibleItems
        if !model.hasLoaded, model.couldNotLoad {
            LibraryUnreadableView(model: model)
        } else if !model.hasLoaded {
            Color.clear
        } else if items.isEmpty, model.query.isActive {
            NoResults(model: model)
        } else if model.section == .tags, !model.tagCounts.isEmpty {
            TagList(model: model)
        } else if items.isEmpty {
            EmptyLibraryView(model: model)
        } else {
            GeometryReader { proxy in
                let width = proxy.size.width - LibraryMetrics.contentPadding * 2
                let layout = MasonryLayout.library(width: width, cardSize: model.view.cardSize)
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .trailing, spacing: LibraryMetrics.gridSpacing) {
                            if showsEmptyTrash {
                                Button("Empty Trash") { model.confirmEmptyTrash() }
                                    .buttonStyle(.somewhere(size: .small))
                            }
                            if model.showsList {
                                SearchResults(model: model, items: items)
                            } else {
                                MasonryGrid(model: model, items: items, layout: layout, isSidebarFolded: isSidebarFolded, isInspecting: isInspecting, windowHeight: proxy.size.height, top: gridTop)
                            }
                        }
                        .padding(LibraryMetrics.contentPadding)
                        .frame(minHeight: proxy.size.height, alignment: .top)
                        .modifier(BoxSelection(model: model, frames: model.cardFrames))
                    }
                    .onChange(of: model.revealed) {
                        guard let id = model.revealed else { return }
                        go(to: id, in: scroll)
                        model.revealed = nil
                    }
                    .onAppear {
                        guard let id = model.revealedNext else { return }
                        model.revealedNext = nil
                        // A turn later, when the new order or layout has been laid out.
                        DispatchQueue.main.async { go(to: id, in: scroll, anchor: .center) }
                    }
                    .onChange(of: layout) {
                        if let held = model.heldCard { scroll.scrollTo(MasonryGrid.heldTarget, anchor: held.anchor) }
                    }
                }
                .onChange(of: width, initial: true) { model.gridWidth = width }
                // A fresh scroll position for each place in the sidebar and each search.
                .id(ScrollPlace(model))
                .transition(.identity)
            }
        }
    }

    private func go(to id: UUID, in scroll: ScrollViewProxy, anchor: UnitPoint? = nil) {
        if model.showsList { scroll.scrollTo(id, anchor: anchor) } else { scroll.scrollTo(MasonryGrid.target, anchor: anchor) }
    }

    private var showsEmptyTrash: Bool { model.section == .trash && !model.query.isActive }

    private var gridTop: CGFloat {
        LibraryMetrics.contentPadding + (showsEmptyTrash ? SomewhereControlSize.small.height + LibraryMetrics.gridSpacing : 0)
    }

    private struct ScrollPlace: Hashable {
        let section: LibrarySection
        var query: LibraryQuery
        let order: LibraryViewOptions.Order
        let layout: LibraryViewOptions.Layout

        @MainActor init(_ model: LibraryModel) {
            section = model.section
            query = model.query
            order = model.view.order
            layout = model.view.layout
        }
    }

    /// What fades in as one when it changes. Not for each letter typed in search, which would make it flicker,
    /// and only once there are results to show.
    private struct Shown: Equatable {
        var place: ScrollPlace
        let hasResults: Bool
        let isEmpty: Bool
        let hasLoaded: Bool

        @MainActor init(_ model: LibraryModel) {
            place = ScrollPlace(model)
            place.query.text = ""
            hasResults = model.showsResultList
            isEmpty = model.visibleItems.isEmpty
            hasLoaded = model.hasLoaded
        }
    }
}

/// Columns of cards. Every card's place is worked out up front, so the grid can go straight to
/// any of them, and only the ones near the visible area are built, however large the library is.
private struct MasonryGrid: View {
    /// What to scroll to: empty views behind the card the keyboard is on and the held one, which may not be built.
    static let target = "card to scroll to"
    static let heldTarget = "card to keep in place"

    let model: LibraryModel
    let items: [Item]
    let layout: MasonryLayout
    let isSidebarFolded: Bool
    let isInspecting: Bool
    let windowHeight: CGFloat
    let top: CGFloat

    /// The part of the grid with its cards built. `nil` until the grid is in the window.
    @State private var built: CGRect?

    var body: some View {
        let placement = model.placement(of: items, in: layout)
        // Scrolling happens a moment after it is asked for, so this stays on the card.
        let targets = [model.cursor, model.heldCard?.id].map { card in
            card.flatMap { id in items.firstIndex { $0.id == id } }.map { placement.frames[$0] }
        }
        let near = nearby(targets: targets.compactMap { $0 })
        let shown = items.indices.filter { index in near.contains { $0.intersects(placement.frames[index]) } }
        Placed(frames: shown.map { placement.frames[$0] }, height: placement.height) {
            // Keyed by item, so a new save only adds its own card.
            ForEach(shown.map { items[$0] }) { item in
                GridCard(model: model, item: item, width: layout.columnWidth)
                    // A card takes its new size at once and then moves as one piece.
                    .transaction { $0.animation = nil }
                    .geometryGroup()
                    .transition(.somewhereGrow())
            }
        }
        .modifier(ScrollCushion(scrolled: model.heldScroll))
        .animatesLayout(.easeOut(duration: LibraryMetrics.resizeDuration), with: model.view.cardSize)
        .animatesLayout(.easeInOut(duration: SomewhereMotion.fold), with: isSidebarFolded)
        .animatesLayout(with: isInspecting)
        // A save arriving, leaving or moving up: the others make room for it or close up.
        .animatesLayout(with: items.map(\.id))
        // Outside the animation, so it is at once where the card will end up.
        .background {
            Placed(frames: targets.map { $0 ?? .zero }, height: placement.height) {
                Color.clear.accessibilityHidden(true).id(Self.target)
                Color.clear.accessibilityHidden(true).id(Self.heldTarget)
            }
        }
        .onChange(of: placement, initial: true) {
            model.cardFrames.top = top
            model.cardFrames.place(items, placement)
        }
        .onChange(of: items) { model.cardFrames.place(items, placement) }
        .onDisappear { if model.showsList { model.cardFrames.frames = [:] } }
        // The height too: a taller window shows more without scrolling.
        .onGeometryChange(for: CGRect.self) { [windowHeight] proxy in
            CGRect(x: 0, y: -proxy.frame(in: .scrollView).minY, width: .greatestFiniteMagnitude, height: windowHeight)
        } action: { visible in
            model.cardFrames.visible = visible.offsetBy(dx: 0, dy: top)
            built = CardFrames.built(around: visible)
        }
    }

    /// What is in view and around it, and the same for the cards that may be scrolled to.
    private func nearby(targets: [CGRect]) -> [CGRect] {
        let width = CGFloat.greatestFiniteMagnitude
        return [built ?? CardFrames.built(around: CGRect(x: 0, y: 0, width: width, height: windowHeight))]
            + targets.map { CGRect(x: 0, y: $0.midY - windowHeight, width: width, height: windowHeight * 2) }
    }
}

/// The grid scrolls at once to keep a card in place, while the cards take a moment to move.
/// This gives the scrolling back at first and lets go of it at the same pace.
private struct ScrollCushion: GeometryEffect {
    private let target: CGFloat
    var animatableData: CGFloat

    init(scrolled: CGFloat) {
        target = scrolled
        animatableData = scrolled
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: target - animatableData))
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

/// A card that can be selected and opened. Its own view, so a click redraws the cards on
/// screen and not the whole grid, which would measure every item again.
private struct GridCard: View {
    let model: LibraryModel
    let item: Item
    let width: CGFloat

    var body: some View {
        ItemCard(item: item, picture: model.picture(for: item), icon: model.icon(for: item), motion: motion, width: width)
            .modifier(SelectionMarks(
                isSelected: model.selection.contains(item.id),
                showsCheck: model.selection.count > 1,
                isOnText: model.picture(for: item) == nil
            ))
            .modifier(CardNoteMark(note: model.cardNotes.note(on: item.id)))
            .modifier(ItemClicks(model: model, id: item.id))
            .modifier(ItemMenu(model: model, item: item))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.open(item.id) }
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
