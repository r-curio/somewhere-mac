import SwiftUI

/// The Info tab: the save and its colours, its title and note, then its Spaces and tags. What can be done
/// with it floats at the bottom. Everything else known about it is in the detail view.
struct InspectorInfo: View {
    let model: LibraryModel
    let item: Item

    @State private var copied = Confirmation()

    var body: some View {
        ScrollView {
            VStack(spacing: SomewhereSpacing.s5) {
                VStack(spacing: LibraryMetrics.inspectorSectionSpacing) {
                    preview
                    if !item.palette.isEmpty { palette }
                }
                VStack(alignment: .leading, spacing: LibraryMetrics.inspectorSectionSpacing) {
                    if item.isTrashed { whatItWas } else { editable }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A tag or Space added or taken away makes the rest move over.
            .animatesLayout(with: item.sorting)
            .padding(.horizontal, SomewhereSpacing.s5)
            .padding(.top, SomewhereSpacing.s3)
            // The last of it scrolls clear of the buttons.
            .padding(.bottom, SomewhereFloatingSize.inset + SomewhereFloatingSize.side + SomewhereSpacing.s5)
        }
        .scrollIndicators(.never)
        .overlay(alignment: .bottom) { buttons }
    }

    // MARK: - The save

    private var preview: some View {
        let picture = model.picture(for: item)
        let width = CardSizing.inspectorPreviewWidth(of: CardContent(item: item, aspectRatio: picture?.aspectRatio))
        return ItemCard(item: item, picture: picture, icon: model.icon(for: item), width: width)
            .contentShape(cardShape)
            .onTapGesture(count: 2) { model.open(item.id) }
            .modifier(ItemMenu(model: model, item: item))
            .help("Double-click to see it larger")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.open(item.id) }
    }

    /// Each colour finds everything else that has it.
    private var palette: some View {
        FlowLayout(spacing: SomewhereSpacing.s2) {
            ForEach(item.palette, id: \.self) { hex in
                PaletteSwatch(model: model, hex: hex, isInTrash: item.isTrashed)
            }
        }
    }

    // MARK: - What can be changed

    @ViewBuilder private var editable: some View {
        EditableText(text: item.title, prompt: "Title", style: .itemTitle) { title in
            model.edit([item.id]) { $0.title = title }
        }
        // A note is already nothing but the user's own words, so it has no second one.
        if item.type != .note {
            EditableText(text: item.note ?? "", prompt: "Add a note", style: .sm, isBoxed: true) { note in
                model.edit([item.id]) { $0.note = note.isEmpty ? nil : note }
            }
        }
        InspectorSection(title: "Space") {
            Menu {
                SpaceChoices(model: model, ids: [item.id])
            } label: {
                InspectorAddIcon()
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.somewhereIconPress)
            .fixedSize()
            .disabled(model.spaces.isEmpty)
            .accessibilityLabel("Spaces")
            .help("Spaces")
        } content: {
            let spaces = model.spaces(of: item)
            if !spaces.isEmpty {
                FlowLayout(spacing: SomewhereChipSize.spacing) {
                    ForEach(spaces) { space in
                        SomewhereTagChip(space.name, mark: .folder) { model.remove([item.id], fromSpace: space.id) }
                            .transition(.somewhereGrow())
                    }
                }
            }
        }
        TagEditor(
            tags: item.tags,
            allTags: model.tagCounts.map(\.name),
            add: { model.addTag($0, to: [item.id]) },
            remove: { model.removeTag($0, from: [item.id]) },
            isSection: true
        )
    }

    /// In the Trash it can be read but not changed.
    @ViewBuilder private var whatItWas: some View {
        if !item.title.isEmpty {
            Text(item.title)
                .somewhereText(.itemTitle)
                .foregroundStyle(SomewhereColor.text)
                .textSelection(.enabled)
        }
        if let note = item.note, !note.isEmpty {
            Text(note)
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .noteBox()
        }
        let spaces = model.spaces(of: item)
        if !spaces.isEmpty {
            InspectorSection(title: "Space") {} content: {
                FlowLayout(spacing: SomewhereChipSize.spacing) { ForEach(spaces) { SomewhereTagChip($0.name, mark: .folder) } }
            }
        }
        if !item.tags.isEmpty {
            InspectorSection(title: "Tags") {} content: {
                FlowLayout(spacing: SomewhereChipSize.spacing) { ForEach(item.tags, id: \.self) { SomewhereTagChip($0) } }
            }
        }
    }

    // MARK: - Buttons

    private var buttons: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            if let copy = ItemCopy(item, original: model.store?.originalURL(for: item)) {
                SomewhereFloatingButton(
                    String(localized: "Copy"), icon: copied.isShown ? .checkLine : .copy2Line,
                    done: copied.isShown ? SomewhereCopyButton.done : nil
                ) {
                    if copy.perform() { copied.show(saying: SomewhereCopyButton.done) }
                }
            }
            if let page = ItemDetailText.page(item) {
                SomewhereFloatingButton(String(localized: "Open page"), icon: .externalLinkLine, help: ItemDetailText.address(page)) {
                    NSWorkspace.shared.open(page)
                }
            }
            Spacer()
            if item.isTrashed {
                SomewhereFloatingButton(String(localized: "Put back"), icon: .back2Line) { model.putBack([item.id]) }
                SomewhereFloatingButton(String(localized: "Delete"), icon: .delete2Line) { model.confirmDelete([item.id]) }
            } else {
                SomewhereFloatingButton(
                    item.isFavorite ? String(localized: "Remove from Favorites") : String(localized: "Add to Favorites"),
                    icon: item.isFavorite ? .starFill : .starLine
                ) { model.toggleFavorites([item.id]) }
                SomewhereFloatingButton(String(localized: "Move to Trash"), icon: .delete2Line) { model.confirmTrash([item.id]) }
            }
        }
        .padding(.horizontal, SomewhereFloatingSize.inset)
        .padding(.bottom, SomewhereFloatingSize.inset)
        .padding(.top, SomewhereSpacing.s5)
        .background {
            // What scrolls behind fades out rather than running into the buttons.
            LinearGradient(colors: [SomewhereColor.bg.opacity(0), SomewhereColor.bg], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
    }
}

/// A heading with what adds to it at the end, a hairline, then what is in it.
struct InspectorSection<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s3) {
            HStack(spacing: SomewhereSpacing.s2) {
                Text(title)
                    .somewhereText(SomewhereTextStyle.sm.weight(.medium))
                    .foregroundStyle(SomewhereColor.textMuted)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            .frame(height: SomewhereSpacing.s6)
            .overlay(alignment: .bottom) { SomewhereColor.border.frame(height: SomewhereStroke.hairline) }
            content
        }
    }
}

/// The plus at the end of a section's heading.
struct InspectorAddIcon: View {
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        SomewhereIcon(.addLine, size: SomewhereIconSize.nested)
            .foregroundStyle(isEnabled ? SomewhereColor.brand : SomewhereColor.iconOff)
            // Room to click, with the icon itself still on the edge.
            .frame(width: SomewhereSpacing.s6, height: SomewhereSpacing.s6, alignment: .trailing)
            .contentShape(Rectangle())
    }
}

extension Item {
    /// The Spaces and tags it is in. When they change, whatever stands around their chips moves over.
    var sorting: [String] { spaceIDs.map(\.uuidString) + tags }
}
