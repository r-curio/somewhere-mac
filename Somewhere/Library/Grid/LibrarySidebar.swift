import SwiftUI

/// Wisp’s silhouette pressed into the window at the foot of the sidebar. It gives way when the
/// rows above need the room.
struct SidebarStamp: View {
    @Environment(\.somewhereTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if !reduceMotion, let pose = StatusItemController.shared.savePose {
                pose.silhouette(side: LibraryMetrics.stampHeight)
                    .fill(style: FillStyle(eoFill: true))
            } else {
                Image(.menuBarIcon).resizable().scaledToFit()
            }
        }
        .foregroundStyle(theme.stamp.color)
        .frame(width: LibraryMetrics.stampHeight, height: LibraryMetrics.stampHeight)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The window buttons' strip, the places in the library, the Spaces, and Settings at the foot.
struct LibrarySidebar: View {
    @Bindable var model: LibraryModel
    let dropState: LibraryDropState
    let hide: () -> Void

    @State private var height: CGFloat = 0
    @State private var rowsHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            SomewhereButtonGroup(isOnWindow: true) {
                NewCaptureButton()
                SomewhereGroupButton(String(localized: "Hide sidebar"), icon: .sidebarLeftLine, action: hide)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: LibraryMetrics.titleBarHeight)
            .padding(.top, LibraryMetrics.titleBarInset)
            ScrollView {
                VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
                    LibrarySidebarRow(
                        model: model, section: .inbox, icon: .origamiUnsorted, count: model.inboxCount,
                        showsUnreadDot: model.inboxCount > 0, dropState: dropState
                    )
                    LibrarySidebarRow(model: model, section: .all, icon: .origamiAllSaves, count: model.items.count)
                    LibrarySidebarRow(model: model, section: .favorites, icon: .origamiFavorites, count: model.favoriteCount)
                    LibrarySidebarRow(model: model, section: .tags, icon: .origamiTags, count: model.tagCounts.count)
                    LibrarySidebarRow(model: model, section: .trash, icon: .origamiTrash)
                        .contextMenu {
                            Button("Empty Trash…") { model.confirmEmptyTrash() }.disabled(model.trashed.isEmpty)
                        }
                    Text("Spaces")
                        .modifier(SpacesHeading())
                    SpaceList(model: model, dropState: dropState)
                }
                .padding(.top, SomewhereSpacing.s3 + LibraryMetrics.rowGap)
                .padding(.bottom, SomewhereSpacing.s3)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                height = $0.height
                dropState.rowsViewport = $0
            }
            Button { AppActions.shared.perform(.openSettings) } label: {
                SomewhereSidebarRow(title: String(localized: "Settings"), leading: .icon(.origamiSettings), keyHint: "⌘,")
            }
            .buttonStyle(.plain)
        }
        .background(alignment: .bottomLeading) {
            // Settings sits on the foot of the stamp, so only the rows above need to clear it.
            if rowsHeight + LibraryMetrics.stampHeight <= height + SomewhereControlSize.regular.height { SidebarStamp() }
        }
    }
}

/// What the sidebar's buttons become while it is hidden: one group on the sheet, beside the
/// window buttons. Settings joins them, because its row has gone.
struct HiddenSidebarActions: View {
    let show: () -> Void

    var body: some View {
        SomewhereButtonGroup {
            SomewhereGroupButton(String(localized: "Show sidebar"), icon: .sidebarLeftLine, action: show)
            NewCaptureButton()
            SomewhereGroupButton(String(localized: "Settings"), icon: .settings3Line) { AppActions.shared.perform(.openSettings) }
        }
    }
}

private struct NewCaptureButton: View {
    var body: some View {
        SomewhereGroupButton(String(localized: "New"), icon: .addLine) { AppActions.shared.perform(.showCapturePanel) }
            // Off until there is a capture panel to open (#7).
            .disabled(!AppActions.shared.hasHandler(for: .showCapturePanel))
    }
}

private struct SpacesHeading: ViewModifier {
    @Environment(\.somewhereTheme) private var theme

    func body(content: Content) -> some View {
        content
            .somewhereText(.xs.weight(.medium))
            .foregroundStyle(theme.onWindowMuted.color)
            .frame(height: SomewhereSpacing.s4)
            .padding(.horizontal, SomewhereSpacing.s3)
            .padding(.top, SomewhereSpacing.s4 + SomewhereSpacing.s1)
            .padding(.bottom, SomewhereSpacing.s1 + LibraryMetrics.rowGap)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct LibrarySidebarRow: View {
    let model: LibraryModel
    let section: LibrarySection
    let icon: SomewhereIconName
    var count = 0
    var showsUnreadDot = false
    var isDropTarget = false
    var keyHint: String?
    /// Given for rows that take drops.
    var dropState: LibraryDropState?
    var iconColour: Color?
    var isNested = false
    var isExpanded: Bool?

    /// An open tag is still in Tags.
    private var isSelected: Bool {
        if case .tag = model.section { return section == .tags }
        return model.section == section
    }

    var body: some View {
        Button {
            endTextEditing()
            model.section = section
            // A place chosen by hand is where clearing the search should stay.
            model.sectionBeforeSearch = nil
        } label: {
            SomewhereSidebarRow(
                title: model.title(for: section),
                leading: .icon(icon),
                iconColour: iconColour,
                count: count > 0 && keyHint == nil ? count : nil,
                showsUnreadDot: showsUnreadDot,
                isSelected: isSelected,
                isDropTarget: isDropTarget || dropState?.targetedRow == section,
                isNested: isNested,
                isExpanded: isExpanded,
                keyHint: keyHint
            )
        }
        .buttonStyle(.plain)
        .accessibilityValue(keyHint == nil || count == 0 ? "" : count.formatted())
        // Reported so a drop on the row lands in this place.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { dropState?.rowFrames[section] = $0 }
        .onDisappear { dropState?.rowFrames[section] = nil }
    }
}

// MARK: - Spaces

/// The Spaces, each with the ones inside it, then "New Space". Drag a row to reorder it or put it
/// inside another; right-click for the same from a menu.
private struct SpaceList: View {
    let model: LibraryModel
    let dropState: LibraryDropState

    private struct Drag: Equatable {
        var space: UUID
        /// Puts the row just below the pointer, clear of the name or the line it points at.
        var offset: CGFloat
        /// Where the rows and the top of the list were when the drag began.
        var rows: [SpaceDrag.Row]
        var top: CGFloat
        var target: SpaceDrag.Target?
    }

    @Environment(\.somewhereTheme) private var theme
    @State private var isCreating = false
    @State private var renaming: UUID?
    @State private var deleting: Space?
    @State private var pickingIcon: UUID?
    @State private var drag: Drag?
    /// Goes back to false even when macOS calls the drag off, which `onEnded` doesn't hear about.
    @GestureState private var isDragging = false
    /// The top of the list in the window, to place the line that shows where a drag would land.
    @State private var top: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
            ForEach(SpaceTree.children(of: nil, in: model.spaces)) { space in
                let inside = SpaceTree.children(of: space.id, in: model.spaces)
                row(space, isExpanded: inside.isEmpty ? nil : !model.collapsedSpaces.contains(space.id))
                if !inside.isEmpty, !model.collapsedSpaces.contains(space.id) {
                    VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
                        ForEach(inside) { row($0) }
                    }
                    .padding(.leading, SomewhereRowSpacing.nestedIndent)
                    .overlay(alignment: .leading) {
                        theme.line.color.frame(width: SomewhereStroke.hairline).padding(.leading, SomewhereRowSpacing.nestedLine)
                    }
                    .padding(.bottom, SomewhereSpacing.s1)
                    // They go along with the Space they are in.
                    .opacity(drag?.space == space.id ? SomewhereOpacity.muted : SomewhereOpacity.full)
                    .zIndex(inside.contains { $0.id == drag?.space } ? 1 : 0)
                }
            }
            if isCreating {
                SpaceNameField(name: "") { name in
                    if let name { model.createSpace(named: name) }
                    isCreating = false
                }
            } else {
                Button {
                    isCreating = true
                } label: {
                    SomewhereSidebarRow(title: String(localized: "New Space"), leading: .icon(.addLine), isQuiet: true)
                }
                .buttonStyle(.plain)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
        .background(alignment: .topLeading) { landingLine }
        .onChange(of: isDragging) { if !isDragging { drag = nil } }
        .alert(
            Text("Delete “\(deleting?.name ?? "")”?"),
            isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
            presenting: deleting
        ) { space in
            Button("Delete Space", role: .destructive) { model.deleteSpace(space.id) }
            Button("Cancel", role: .cancel) {}
        } message: { space in
            SpaceTree.children(of: space.id, in: model.spaces).isEmpty
                ? Text("Everything in it stays in All saves")
                : Text("Everything in it stays in All saves, and the Spaces inside it move up a level")
        }
    }

    @ViewBuilder private var landingLine: some View {
        if case .line(let y, let isNested) = drag?.target?.mark {
            Capsule().fill(theme.onWindow.color)
                .frame(height: SomewhereStroke.ring)
                .padding(.leading, isNested ? SomewhereRowSpacing.nestedIndent : .zero)
                .offset(y: y - (drag?.top ?? top))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func row(_ space: Space, isExpanded: Bool? = nil) -> some View {
        if renaming == space.id {
            SpaceNameField(name: space.name, icon: space.shownIcon, iconColour: colour(of: space), isNested: space.parentID != nil) { name in
                if let name { model.renameSpace(space.id, to: name) }
                renaming = nil
            }
        } else {
            placeRow(space, isExpanded: isExpanded)
        }
    }

    private func colour(of space: Space) -> Color? { space.shownColour.map { theme.space($0).color } }

    private func placeRow(_ space: Space, isExpanded: Bool?) -> some View {
        let isDragged = drag?.space == space.id
        return LibrarySidebarRow(
            model: model, section: .space(space.id), icon: space.shownIcon, count: model.spaceCounts[space.id] ?? 0,
            isDropTarget: isDragged || drag?.target?.mark == .inside(space.id),
            keyHint: model.listedSpaces.firstIndex { $0.id == space.id }.flatMap(model.sortingKey), dropState: dropState,
            iconColour: colour(of: space), isNested: space.parentID != nil, isExpanded: isExpanded
        )
        .overlayPreferenceValue(SomewhereSidebarRowParts.self) { parts in
            GeometryReader { proxy in
                if let icon = parts[.icon] {
                    part(String(localized: "Choose icon"), of: space, over: proxy[icon]) { pickingIcon = space.id }
                }
                if let chevron = parts[.chevron], let isExpanded {
                    part(isExpanded ? String(localized: "Collapse") : String(localized: "Expand"), of: space, over: proxy[chevron]) {
                        model.setCollapsed(space.id, isExpanded)
                    }
                }
            }
        }
        .popover(isPresented: Binding { pickingIcon == space.id } set: { if !$0 { pickingIcon = nil } }, arrowEdge: .trailing) {
            SpaceIconPicker(space: space) { model.setIcon($0, ofSpace: space.id) } chooseColour: { model.setColour($0, ofSpace: space.id) }
        }
        .contextMenu { menu(for: space) }
        // Solid while it is dragged, so the rows it passes don't show through.
        .background {
            if isDragged { RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(theme.window.color) }
        }
        .padding(.leading, isDragged && space.parentID == nil ? SomewhereRowSpacing.nestedIndent : .zero)
        .offset(y: isDragged ? drag?.offset ?? 0 : 0)
        .zIndex(isDragged ? 1 : 0)
        // High priority, so dragging a row doesn't also press it.
        .highPriorityGesture(reorder(space))
    }

    /// A button over part of a row, a little larger than what it covers.
    private func part(_ label: String, of space: Space, over frame: CGRect, action: @escaping () -> Void) -> some View {
        let frame = frame.insetBy(dx: -SomewhereSpacing.s1, dy: -SomewhereSpacing.s1)
        return Button(action: action) { Color.clear.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .accessibilityLabel(Text("\(label), \(space.name)"))
            .help(label)
    }

    /// The same as dragging and clicking the icon, for the keyboard and VoiceOver.
    @ViewBuilder private func menu(for space: Space) -> some View {
        let siblings = SpaceTree.children(of: space.parentID, in: model.spaces).map(\.id)
        let index = siblings.firstIndex(of: space.id) ?? 0
        Button("Rename") { renaming = space.id }
        Button("Choose Icon…") { pickingIcon = space.id }
        Divider()
        Button("Move Up") { model.moveSpace(space.id, into: space.parentID, at: index - 1) }.disabled(index == 0)
        Button("Move Down") { model.moveSpace(space.id, into: space.parentID, at: index + 1) }.disabled(index == siblings.count - 1)
        let parents = SpaceTree.children(of: nil, in: model.spaces)
            .filter { $0.id != space.parentID && SpaceTree.canMove(space.id, into: $0.id, in: model.spaces) }
        if !parents.isEmpty {
            Menu("Move Into") {
                ForEach(parents) { parent in
                    Button(parent.name) { model.moveSpace(space.id, into: parent.id, at: .max) }
                }
            }
        }
        if let parent = model.spaces.first(where: { $0.id == space.parentID }) {
            Button("Move Out of “\(parent.name)”") {
                let top = SpaceTree.children(of: nil, in: model.spaces).firstIndex { $0.id == parent.id } ?? 0
                model.moveSpace(space.id, into: nil, at: top + 1)
            }
        }
        Divider()
        Button("Delete…") { deleting = space }
    }

    private func reorder(_ space: Space) -> some Gesture {
        DragGesture(minimumDistance: SomewhereSpacing.s2, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                var next = drag.flatMap { $0.space == space.id ? $0 : nil } ?? Drag(space: space.id, offset: 0, rows: rows, top: top)
                // Back to where the rows were, if the list has scrolled since.
                let y = value.location.y - (top - next.top)
                let start = next.rows.first { $0.id == space.id }?.frame.minY ?? value.startLocation.y
                next.offset = y - start + SomewhereSpacing.s2
                next.target = SpaceDrag.target(for: space.id, at: y, rows: next.rows, spaces: model.spaces)
                drag = next
            }
            .onEnded { _ in
                let target = drag?.target
                drag = nil
                if let target { model.moveSpace(space.id, into: target.parent, at: target.index) }
            }
    }

    private var rows: [SpaceDrag.Row] {
        model.listedSpaces.compactMap { space in
            dropState.rowFrames[.space(space.id)].map { SpaceDrag.Row(id: space.id, parent: space.parentID, frame: $0) }
        }
    }
}

/// Names a Space in place. Return or clicking away keeps the name; Escape drops it.
private struct SpaceNameField: View {
    /// Called once, with the name or `nil` if it was dropped.
    let finish: (String?) -> Void
    let icon: SomewhereIconName
    let iconColour: Color?
    let isNested: Bool

    @State private var name: String
    @State private var isFinished = false
    @FocusState private var isFocused: Bool
    @Environment(\.somewhereTheme) private var theme

    init(
        name: String, icon: SomewhereIconName = SpaceIcon.standard, iconColour: Color? = nil, isNested: Bool = false,
        finish: @escaping (String?) -> Void
    ) {
        self.finish = finish
        self.icon = icon
        self.iconColour = iconColour
        self.isNested = isNested
        _name = State(initialValue: name)
    }

    var body: some View {
        HStack(spacing: isNested ? SomewhereRowSpacing.nestedGap : SomewhereRowSpacing.gap) {
            SomewhereIcon(icon, size: isNested ? SomewhereIconSize.nested : SomewhereIconSize.regular)
                .foregroundStyle(iconColour ?? theme.onWindowIcon.color)
            TextField(text: $name, prompt: Text("Name").foregroundStyle(theme.onWindowMuted.color)) { Text("Space name") }
                .textFieldStyle(.plain)
                .somewhereText(.sm)
                .focused($isFocused)
                .onSubmit { end(name) }
                .onExitCommand { end(nil) }
        }
        .foregroundStyle(theme.onWindow.color)
        .padding(.leading, SomewhereRowSpacing.leading)
        .padding(.trailing, SomewhereRowSpacing.trailing)
        .frame(height: (isNested ? SomewhereControlSize.small : .regular).height)
        .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(theme.wash.color))
        .overlay {
            RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
                .strokeBorder(theme.onWindowMuted.color, lineWidth: SomewhereStroke.hairline)
        }
        .onAppear {
            // A turn later, when the field is in the window. Focus asked for before that goes to
            // the window's first text field, which is search.
            DispatchQueue.main.async { isFocused = true }
        }
        .onChange(of: isFocused) { if !isFocused { end(name) } }
        // Hiding the sidebar takes the field away before it notices it lost the keyboard.
        .onDisappear { end(name) }
    }

    private func end(_ name: String?) {
        guard !isFinished else { return }
        isFinished = true
        finish(name)
    }
}
