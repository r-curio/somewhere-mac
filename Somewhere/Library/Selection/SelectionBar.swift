import SwiftUI

/// What can be done with several selected items. A single one has the info sheet, its menu and the keys.
struct SelectionBar: View {
    let model: LibraryModel

    /// What the bar says. It stays as it was while the bar fades out, when nothing is selected any more.
    @State private var shown: Shown
    @State private var panel: Panel?

    private struct Shown {
        let ids: Set<UUID>
        let isInTrash: Bool

        @MainActor init(_ model: LibraryModel) {
            ids = model.selection
            isInTrash = model.section == .trash
        }
    }

    private enum Panel {
        case tags, newSpace
    }

    init(model: LibraryModel) {
        self.model = model
        _shown = State(initialValue: Shown(model))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // As large as the grid whatever is open, or a panel would drop onto the bar before it leaves.
            Color.clear.allowsHitTesting(false).accessibilityHidden(true)
            // Above the bar rather than in a popover, which hands the keyboard to the search field as it opens.
            switch panel {
            case .tags: SelectionTags(model: model).transition(.somewhereRise(from: .bottom))
            case .newSpace: SelectionNewSpace(model: model) { panel = nil }.transition(.somewhereRise(from: .bottom))
            case nil: EmptyView()
            }
            GrowingBar(actions: actions) {
                Text("\(shown.ids.count) selected")
                    .somewhereText(SomewhereTextStyle.sm.weight(.medium))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(shown.ids.count)))
                    .animatesLayout(.somewhereQuick, with: shown.ids.count)
                    .foregroundStyle(SomewhereColor.text)
            }
        }
        .onChange(of: model.selection) { _, selection in
            panel = nil
            if selection.count > 1 { shown = Shown(model) }
        }
    }

    // MARK: - Actions

    /// Each acts on what is selected at that moment, so a click while the bar leaves does nothing.
    private var actions: [BarAction] {
        let clear = BarAction(String(localized: "Clear"), hint: String(localized: "Clear selection"), icon: .closeLine, isQuiet: true) { _ in
            model.clearSelection()
        }
        if shown.isInTrash {
            return [
                BarAction(String(localized: "Put back"), icon: .back2Line) { _ in model.putBack(model.selection) },
                BarAction(String(localized: "Delete"), icon: .delete2Line) { _ in model.deleteSelection() },
                clear,
            ]
        }
        let areFavorites = model.areFavorites(shown.ids)
        return [
            BarAction(String(localized: "Space"), hint: String(localized: "Add to a Space"), icon: .folderLine, perform: chooseSpace),
            BarAction(String(localized: "Tag"), icon: .hashtagLine) { _ in panel = panel == .tags ? nil : .tags },
            BarAction(
                String(localized: "Favorite"),
                hint: areFavorites ? String(localized: "Remove from Favorites") : String(localized: "Add to Favorites"),
                icon: areFavorites ? .starFill : .starLine
            ) { _ in model.toggleFavorites(model.selection) },
            BarAction(String(localized: "Trash"), hint: String(localized: "Move to Trash"), icon: .delete2Line) { _ in model.deleteSelection() },
            clear,
        ]
    }

    private func chooseSpace(from anchor: NSView?) {
        guard panel != .newSpace else { return panel = nil }
        // With no Spaces to choose from, straight to making the first.
        guard !model.spaces.isEmpty, let anchor else { return panel = .newSpace }
        panel = nil
        let menu = SelectionSpaceMenu.make(for: model.selection, in: model) { panel = .newSpace }
        // Above the bar, which sits at the bottom of the window. Waits until the menu has closed.
        let gap = SelectionBarMetrics.padding + SomewhereSpacing.s2
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.maxY + gap + menu.size.height), in: anchor)
    }
}

/// The Spaces the selected items can go in, with a new one first.
@MainActor
enum SelectionSpaceMenu {
    static func make(for ids: Set<UUID>, in model: LibraryModel, newSpace: @escaping @MainActor @Sendable () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(String(localized: "New Space"), handler: newSpace))
        guard !model.spaces.isEmpty else { return menu }
        menu.addItem(.separator())
        let items = model.items.filter { ids.contains($0.id) }
        for space in model.spaces {
            let members = items.count { $0.spaceIDs.contains(space.id) }
            let hasAll = members == items.count
            let choice = ActionMenuItem(space.name) {
                if hasAll { model.remove(ids, fromSpace: space.id) } else { model.moveSelected(ids, toSpace: space.id) }
                model.cardNotes.show(isIn: !hasAll, space: space.name, on: ids)
            }
            choice.state = hasAll ? .on : members > 0 ? .mixed : .off
            choice.indentationLevel = space.parentID == nil ? 0 : 1
            menu.addItem(choice)
        }
        return menu
    }
}

// MARK: - Panels

/// Every tag on the selected items. Adding or removing one does it to them all.
private struct SelectionTags: View {
    let model: LibraryModel

    var body: some View {
        let ids = model.selection
        TagEditor(
            tags: Tags.counts(in: model.items.filter { ids.contains($0.id) }).map(\.name),
            allTags: model.tagCounts.map(\.name),
            add: { model.addTag($0, to: ids) },
            remove: { model.removeTag($0, from: ids) },
            startsFocused: true
        )
        .frame(width: LibraryMetrics.tagPanelWidth, alignment: .leading)
        .modifier(SelectionPanel())
    }
}

/// Names a new Space, which gets the selected items. Return makes it and Escape drops it.
private struct SelectionNewSpace: View {
    let model: LibraryModel
    let close: () -> Void

    @State private var name = ""
    @FocusState private var isFocused: Bool

    private var isBlank: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            TextField(text: $name, prompt: Text("Space name").foregroundStyle(SomewhereColor.textMuted)) { Text("Space name") }
                .textFieldStyle(.plain)
                .focused($isFocused)
                .somewhereFieldChrome(size: .regular, isFocused: isFocused)
                .onSubmit(create)
                .onExitCommand(perform: close)
            Button("Create", action: create)
                .buttonStyle(SomewhereButtonStyle(prominence: .primary))
                .disabled(isBlank)
        }
        .frame(width: SelectionBarMetrics.newSpaceWidth)
        .modifier(SelectionPanel())
        .onAppear {
            // A turn later, when the field is in the window.
            DispatchQueue.main.async { isFocused = true }
        }
    }

    private func create() {
        guard !isBlank else { return }
        let ids = model.selection
        model.createSpace(named: name, adding: ids)
        model.cardNotes.show(isIn: true, space: name.trimmingCharacters(in: .whitespacesAndNewlines), on: ids)
        close()
    }
}

/// White, and just above the bar.
private struct SelectionPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(SomewhereSpacing.s3)
            .background(SomewhereColor.bg)
            // The suggested tags are there at once, and wait for the panel to have grown.
            .clipShape(cardShape)
            .overlay(cardShape.strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline))
            .padding(.bottom, SelectionBarMetrics.height + SomewhereSpacing.s2)
    }
}
