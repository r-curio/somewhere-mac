import SwiftUI

/// The window buttons' strip, the places in the library, the Spaces, and Settings at the foot.
/// Folded, it is a strip of the same icons, which opens while the pointer stays on it.
struct LibrarySidebar: View {
    let model: LibraryModel
    let dropState: LibraryDropState
    let editing: SpaceEditing
    let isDocked: Bool
    let setDocked: (Bool) -> Void
    let show: () -> Void
    let rename: (Space) -> Void

    @HotReload() private var hotReload
    @Environment(\.sidebarFold) private var fold

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            SomewhereButtonGroup(isOnWindow: true) {
                // In the same order as FoldedSidebarActions, so they don't swap as the sidebar folds.
                SomewhereGroupButton(
                    isDocked ? String(localized: "Hide sidebar") : String(localized: "Keep sidebar open"), icon: .sidebarLeftLine
                ) { setDocked(!isDocked) }
                NewCaptureButton()
            }
            .fixedSize()
            .opacity(fold.names)
            .disabled(fold.names == 0)
            .accessibilityHidden(fold.isFolded)
            .frame(minWidth: .zero, maxWidth: .infinity, alignment: .trailing)
            .frame(height: LibraryMetrics.titleBarHeight)
            .padding(.top, LibraryMetrics.titleBarInset)
            ScrollView {
                VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
                    LibrarySidebarRow(
                        model: model, section: .inbox, icon: .hauntedUnsorted,
                        emphasizesCount: model.inboxCount > 0, dropState: dropState, takesDrops: true
                    )
                    LibrarySidebarRow(model: model, section: .all, icon: .hauntedAllSaves, dropState: dropState)
                    LibrarySidebarRow(model: model, section: .favorites, icon: .hauntedFavorites, dropState: dropState)
                    LibrarySidebarRow(model: model, section: .tags, icon: .hauntedTags, dropState: dropState)
                    LibrarySidebarRow(model: model, section: .trash, icon: .hauntedTrash, dropState: dropState)
                        .contextMenu {
                            Button("Empty Trash") { model.confirmEmptyTrash() }.disabled(model.trashed.isEmpty)
                        }
                    Text("Spaces")
                        .modifier(SpacesHeading())
                    SpaceList(model: model, dropState: dropState, editing: editing, show: show, rename: rename)
                }
                .padding(.horizontal, fold.rowInset)
                .padding(.top, SomewhereSpacing.s3 + LibraryMetrics.rowGap)
                .padding(.bottom, SomewhereSpacing.s3)
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { dropState.rowsViewport = $0 }
            Button { AppActions.shared.perform(.openSettings) } label: {
                SomewhereSidebarRow(title: String(localized: "Settings"), leading: .icon(.hauntedSettings))
            }
            .buttonStyle(.somewherePress)
            .padding(.horizontal, fold.rowInset)
        }
    }
}

/// What the sidebar's buttons become while it is folded: a group at the start of the toolbar.
struct FoldedSidebarActions: View {
    let show: () -> Void

    var body: some View {
        SomewhereButtonGroup {
            SomewhereGroupButton(String(localized: "Show sidebar"), icon: .sidebarLeftLine, action: show)
            NewCaptureButton()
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
    @HotReload() private var hotReload
    @Environment(\.sidebarFold) private var fold
    @Environment(\.somewhereTheme) private var theme

    func body(content: Content) -> some View {
        content
            .somewhereText(.xs.weight(.medium))
            .foregroundStyle(theme.onWindowMuted.color)
            .fixedSize()
            .frame(height: SomewhereSpacing.s4)
            .padding(.horizontal, SomewhereSpacing.s3)
            .opacity(fold.names)
            .frame(minWidth: .zero, maxWidth: .infinity, alignment: .leading)
            // A short line does the same job in the strip.
            .overlay {
                theme.onWindowMuted.color
                    .frame(width: LibraryMetrics.foldedDividerWidth, height: SomewhereStroke.hairline)
                    .opacity(fold.divider * SomewhereOpacity.muted)
            }
            .padding(.top, SomewhereSpacing.s4 + SomewhereSpacing.s1)
            .padding(.bottom, SomewhereSpacing.s1 + LibraryMetrics.rowGap)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct LibrarySidebarRow: View {
    let model: LibraryModel
    let section: LibrarySection
    let icon: SomewhereIconName
    var emphasizesCount = false
    var isDropTarget = false
    var keyHint: String?
    let dropState: LibraryDropState
    var takesDrops = false
    var iconColour: Color?
    var isNested = false
    var isExpanded: Bool?
    /// The open Space is inside this one and has no row of its own.
    var holdsOpenSpace = false

    @HotReload() private var hotReload

    /// An open tag is still in Tags.
    private var isSelected: Bool {
        if case .tag = model.section { return section == .tags }
        return model.section == section || holdsOpenSpace
    }

    var body: some View {
        let count = model.count(for: section)
        Button {
            dropState.peek.clicked()
            model.choose(section)
        } label: {
            SomewhereSidebarRow(
                title: model.title(for: section),
                leading: .icon(icon),
                iconColour: iconColour,
                count: count > 0 && keyHint == nil ? count : nil,
                emphasizesCount: emphasizesCount,
                isSelected: isSelected,
                isDropTarget: isDropTarget || dropState.targetedRow == section,
                isNested: isNested,
                isExpanded: isExpanded,
                keyHint: keyHint
            )
        }
        .buttonStyle(.somewherePress)
        .accessibilityValue(keyHint == nil || count == 0 ? "" : count.formatted())
        // Reported so a drop on the row lands in this place.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            if takesDrops { dropState.rowFrames[section] = $0 }
        }
        .onDisappear { dropState.rowFrames[section] = nil }
    }
}

// MARK: - Spaces

/// The Spaces, each with the ones inside it, then "New Space". Drag a row to reorder it or put it
/// inside another; right-click for the same from a menu.
private struct SpaceList: View {
    let model: LibraryModel
    let dropState: LibraryDropState
    @Bindable var editing: SpaceEditing
    let show: () -> Void
    let rename: (Space) -> Void

    private struct Drag: Equatable {
        var space: UUID
        /// Puts the row just below the pointer, clear of the name or the line it points at.
        var offset: CGFloat
        /// Where the rows and the top of the list were when the drag began.
        var rows: [SpaceDrag.Row]
        var top: CGFloat
        var target: SpaceDrag.Target?
    }

    private struct Arrangement: Equatable {
        /// Each Space and the one it is in.
        let rows: [[UUID?]]
        let collapsed: Set<UUID>
        let isCreating: Bool
        let isDragging: Bool
    }

    @HotReload() private var hotReload
    @Environment(\.sidebarFold) private var fold
    @Environment(\.somewhereTheme) private var theme
    @State private var drag: Drag?
    /// Goes back to false even when macOS calls the drag off, which `onEnded` doesn't hear about.
    @GestureState private var isDragging = false
    /// The top of the list in the window, to place the line that shows where a drag would land.
    @State private var top: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
            ForEach(SpaceTree.children(of: nil, in: model.spaces)) { space in
                let inside = SpaceTree.children(of: space.id, in: model.spaces)
                let isExpanded = !model.collapsedSpaces.contains(space.id)
                // Together, so nothing is left of the Spaces inside once the sidebar is folded.
                VStack(alignment: .leading, spacing: .zero) {
                    row(space, isExpanded: inside.isEmpty ? nil : isExpanded)
                    if !inside.isEmpty, isExpanded, !fold.isFolded {
                        FoldedHeight(openness: fold.openness) { nested(inside) }
                            .transition(.somewhereRise(from: .top))
                            // Only while folding: a row dragged out of here has to stay in sight.
                            .clipShape(Rectangle().inset(by: fold.isOpen ? -LibraryMetrics.sidebarWidth * 100 : 0))
                            .opacity(fold.names)
                            // They go along with the Space they are in.
                            .opacity(drag?.space == space.id ? SomewhereOpacity.muted : SomewhereOpacity.full)
                            .zIndex(inside.contains { $0.id == drag?.space } ? 1 : 0)
                    }
                }
                .zIndex(drag.map { drag in drag.space == space.id || inside.contains { $0.id == drag.space } } == true ? 1 : 0)
                .transition(.somewhereRise(from: .leading))
            }
            if editing.isCreating {
                SpaceNameField(name: "") { name in
                    if let name { model.createSpace(named: name) }
                    editing.isCreating = false
                }
            } else {
                Button {
                    // There is no room for a name in the strip.
                    show()
                    editing.isCreating = true
                } label: {
                    SomewhereSidebarRow(title: String(localized: "New Space"), leading: .icon(.addLine), isQuiet: true)
                }
                .buttonStyle(.somewherePress)
            }
        }
        // Rows open, close up and trade places. One being dragged follows the pointer as it is.
        .animatesLayout(with: Arrangement(
            rows: model.spaces.map { [$0.id, $0.parentID] }, collapsed: model.collapsedSpaces, isCreating: editing.isCreating, isDragging: drag != nil
        ))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
        .background(alignment: .topLeading) { landingLine }
        .onChange(of: isDragging) {
            editing.isReordering = isDragging
            if !isDragging { drag = nil }
        }
        .alert(
            Text("Delete “\(editing.deleting?.name ?? "")”?"),
            isPresented: Binding { editing.deleting != nil } set: { if !$0 { editing.deleting = nil } },
            presenting: editing.deleting
        ) { space in
            Button("Delete Space", role: .destructive) { model.deleteSpace(space.id) }
            Button("Cancel", role: .cancel) {}
        } message: { space in
            SpaceTree.children(of: space.id, in: model.spaces).isEmpty
                ? Text("Everything in it stays in All saves")
                : Text("The Spaces inside it are deleted too, and everything in them stays in All saves")
        }
    }

    private func nested(_ inside: [Space]) -> some View {
        VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
            ForEach(inside) { row($0) }
        }
        .padding(.leading, SomewhereRowSpacing.nestedIndent)
        .overlay(alignment: .leading) {
            theme.line.color.frame(width: SomewhereStroke.hairline).padding(.leading, SomewhereRowSpacing.nestedLine)
        }
        .padding(.top, LibraryMetrics.rowGap)
        .padding(.bottom, SomewhereSpacing.s1)
    }

    @ViewBuilder private var landingLine: some View {
        if case .line(let y, let isNested) = drag?.target?.mark {
            Capsule().fill(theme.onWindow.color)
                .frame(height: SomewhereStroke.ring)
                .padding(.leading, isNested ? SomewhereRowSpacing.nestedIndent : .zero)
                .offset(y: y - (drag?.top ?? top))
                .animatesLayout(.somewhereQuick, with: y)
                .allowsHitTesting(false)
                .transition(.opacity.animation(.somewhereQuick))
        }
    }

    @ViewBuilder private func row(_ space: Space, isExpanded: Bool? = nil) -> some View {
        if editing.renaming == space.id {
            SpaceNameField(name: space.name, icon: space.shownIcon, iconColour: colour(of: space), isNested: space.parentID != nil) { name in
                if let name { model.renameSpace(space.id, to: name) }
                editing.renaming = nil
            }
        } else {
            placeRow(space, isExpanded: isExpanded)
        }
    }

    private func colour(of space: Space) -> Color? { space.shownColour.map { theme.space($0).color } }

    private func placeRow(_ space: Space, isExpanded: Bool?) -> some View {
        let isDragged = drag?.space == space.id
        let inside = SpaceTree.children(of: space.id, in: model.spaces)
        return LibrarySidebarRow(
            model: model, section: .space(space.id), icon: space.shownIcon,
            isDropTarget: isDragged || drag?.target?.mark == .inside(space.id),
            keyHint: model.listedSpaces.firstIndex { $0.id == space.id }.flatMap(model.sortingKey), dropState: dropState, takesDrops: true,
            iconColour: colour(of: space), isNested: space.parentID != nil, isExpanded: isExpanded,
            holdsOpenSpace: fold.openness < 0.5 && inside.contains { model.section == .space($0.id) }
        )
        .overlayPreferenceValue(SomewhereSidebarRowParts.self) { parts in
            GeometryReader { proxy in
                // Folded, the icon is the whole row and opens the Space.
                if fold.isOpen, let icon = parts[.icon] {
                    part(String(localized: "Choose icon"), of: space, over: proxy[icon]) { editing.pickingIcon = space.id }
                }
                if fold.isOpen, let chevron = parts[.chevron], let isExpanded {
                    part(isExpanded ? String(localized: "Collapse") : String(localized: "Expand"), of: space, over: proxy[chevron]) {
                        model.setCollapsed(space.id, isExpanded)
                    }
                }
            }
        }
        .popover(isPresented: Binding { editing.pickingIcon == space.id } set: { if !$0 { editing.pickingIcon = nil } }, arrowEdge: .trailing) {
            SpaceIconPicker(space: space) { model.setIcon($0, ofSpace: space.id) } chooseColour: { model.setColour($0, ofSpace: space.id) }
        }
        .contextMenu { SpaceMenu(model: model, space: space, editing: editing) { rename(space) } }
        // The strip only opens under a pointer, so VoiceOver gets the Spaces inside as actions.
        .accessibilityActions {
            if fold.isFolded {
                ForEach(inside) { child in Button(child.name) { model.choose(.space(child.id)) } }
            }
        }
        // Solid while it is dragged, so the rows it passes don't show through.
        .background {
            if isDragged { RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(theme.window.color) }
        }
        .padding(.leading, isDragged && space.parentID == nil && !fold.isFolded ? SomewhereRowSpacing.nestedIndent : .zero)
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
            .pointingHand()
            .offset(x: frame.minX, y: frame.minY)
            .accessibilityLabel(Text("\(label), \(space.name)"))
            .help(label)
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
    @HotReload() private var hotReload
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
