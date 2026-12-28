import SwiftUI

/// The Info tab: the save and its colours, its title and note, then its Spaces and tags. What can be done
/// with it floats at the bottom. Everything else known about it is in the detail view.
struct InspectorInfo: View {
    let model: LibraryModel
    let item: Item
    let width: CGFloat
    let panelHeight: CGFloat

    @State private var addingLink = false
    @State private var link = ""
    @State private var copied = Confirmation()

    /// The view stays from one save to the next, as making its fields, buttons and scroll view again takes
    /// long enough to see. What belongs to one save has its id or starts again when the save changes.
    var body: some View {
        ScrollViewReader { scroll in
            content.onChange(of: item.id) {
                scroll.scrollTo(Self.top, anchor: .top)
                // Again a turn later: a save with less to show is only laid out by then, and would stop short.
                DispatchQueue.main.async { scroll.scrollTo(Self.top, anchor: .top) }
                addingLink = false
                link = ""
                if copied.isShown { withoutAnimation { copied = Confirmation() } }
            }
        }
    }

    private static let top = "top of the inspector"

    private var content: some View {
        LibraryScrollView {
            VStack(alignment: .leading, spacing: LibraryMetrics.inspectorSectionSpacing) {
                if item.isTrashed || (item.type != .note && item.type != .quote) {
                    VStack(alignment: .leading, spacing: 13) {
                        // Its picture would stay until the next one is read.
                        preview.id(item.id).transition(.identity)
                        if !item.palette.isEmpty { palette }
                    }
                }
                if item.isTrashed { whatItWas } else { editable }
            }
            .frame(width: width, alignment: .leading)
            // Another save is there at once.
            .transaction(value: item.id) { $0.animation = nil }
            // A tag or Space added or taken away makes the rest move over.
            .animatesLayout(with: item.sorting)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .id(Self.top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
    }

    // MARK: - The save

    private var preview: some View {
        let picture = model.picture(for: item)
        return Group {
            if let picture {
                let height = CardSizing.inspectorPreviewHeight(aspectRatio: picture.aspectRatio, width: width, panelHeight: panelHeight)
                CardImage(url: picture.url, placeholder: SomewhereColor.surface, width: width, contentMode: .fit)
                    .frame(width: width, height: height)
                    .clipShape(cardShape)
            } else {
                ItemCard(item: item, picture: nil, icon: model.icon(for: item), width: width)
            }
        }
        .contentShape(cardShape)
        .onTapGesture(count: 2) { model.open(item.id) }
        .modifier(ItemMenu(model: model, item: item))
        .help("Double-click to see it larger")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.open(item.id) }
    }

    /// Each colour finds everything else that has it.
    private var palette: some View {
        FlowLayout(spacing: 7) {
            // By place, so the next save's colours reuse these swatches.
            ForEach(Array(item.palette.enumerated()), id: \.offset) { _, hex in
                PaletteSwatch(model: model, hex: hex, isInTrash: item.isTrashed, circular: true)
            }
        }
    }

    // MARK: - What can be changed

    @ViewBuilder private var editable: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditableText(text: item.title, prompt: "Title", style: SomewhereTextStyle(size: 20, leading: 27, tracking: SomewhereTracking.snug, weight: .semibold), owner: item.id) { title in
                model.edit([item.id]) { $0.title = title }
            }
            if let page = ItemDetailText.page(item) {
                Link(destination: page) {
                    HStack(spacing: 5) {
                        SomewhereIcon(.linkLine, size: 15)
                        Text(item.source.site ?? page.absoluteString).lineLimit(1).somewhereText(.key)
                    }.foregroundStyle(SomewhereColor.textMuted).frame(height: 23)
                }.help(page.absoluteString)
            }
        }
        InspectorSection(title: "Spaces") {
            SpaceAssignment(model: model, item: item).id(item.id).transition(.identity)
        }
        TagEditor(
            tags: item.tags,
            allTags: model.tagCounts.map(\.name),
            add: { model.addTag($0, to: [item.id]) },
            remove: { model.removeTag($0, from: [item.id]) },
            isSection: true,
            owner: item.id
        )
        if item.type == .note || item.type == .quote {
            InspectorSection(title: "Text") {
                EditableText(text: item.text ?? "", prompt: "Add text", style: .key, isBoxed: true, owner: item.id) { text in
                    model.edit([item.id]) { $0.text = text }
                }
            }
        }
        if item.type != .note && (item.type != .quote || item.note?.isEmpty == false) {
            InspectorSection(title: "Notes") {
                EditableText(text: item.note ?? "", prompt: "Add a note", style: .key, isBoxed: true, owner: item.id) { note in
                    model.edit([item.id]) { $0.note = note.isEmpty ? nil : note }
                }
            }
        }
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
            InspectorSection(title: "Space") {
                FlowLayout(spacing: SomewhereChipSize.spacing) { ForEach(spaces) { SomewhereTagChip($0.name, mark: .space($0)) } }
            }
        }
        if !item.tags.isEmpty {
            InspectorSection(title: "Tags") {
                FlowLayout(spacing: SomewhereChipSize.spacing) { ForEach(item.tags, id: \.self) { SomewhereTagChip($0) } }
            }
        }
    }

    // MARK: - Buttons

    private var validLink: URL? {
        guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host()?.isEmpty == false else { return nil }
        return url
    }

    private func saveLink() {
        guard let url = validLink else { return }
        addingLink = false
        model.edit([item.id]) { $0.source.url = url }
    }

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
            } else if !item.isTrashed && item.source.url == nil {
                SomewhereFloatingButton(String(localized: "Add source link"), icon: .linkLine) {
                    addingLink = true
                }
                .popover(isPresented: $addingLink) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Source link").fontWeight(.medium)
                        SomewhereTextField("https://", text: $link).onSubmit(saveLink)
                        Button("Save link", action: saveLink).disabled(validLink == nil)
                    }.frame(width: 242).padding().background(SomewhereColor.bg)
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
                // The star only bounces when it is pressed, not on the way to a save that has one.
                .id(item.id)
                .transition(.identity)
                SomewhereFloatingButton(String(localized: "Move to Trash"), icon: .delete2Line) { model.confirmTrash([item.id]) }
            }
        }
        .padding(.horizontal, 7)
        .padding(.bottom, 8)
        .padding(.top, 15)
        .background(SomewhereColor.bg)
    }
}

struct InspectorSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .frame(height: 19)
                .foregroundStyle(SomewhereColor.text)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

extension Item {
    /// The Spaces and tags it is in. When they change, whatever stands around their chips moves over.
    var sorting: [String] { spaceIDs.map(\.uuidString) + tags }
}

/// Keep the chooser open while assigning a save to several spaces.
struct SpaceAssignment: View {
    let model: LibraryModel
    let item: Item
    @State private var open = false
    @State private var search = ""

    var body: some View {
        let assigned = model.spaces(of: item)
        Button {
            search = ""
            open = true
        } label: {
            HStack(spacing: 7) {
                SomewhereIcon(assigned.first?.libraryIcon ?? .folderLine, size: 17)
                    .foregroundStyle(assigned.first?.libraryTint ?? LibraryAccent.ink)
                Text(assigned.first?.name ?? String(localized: "Add to Space")).lineLimit(1)
                if assigned.count > 1 { Text("+\(assigned.count - 1)").font(.caption) }
                Spacer(minLength: 4)
                SomewhereIcon(.downLine, size: 16)
            }
            .font(.system(size: 13, weight: .medium)).foregroundStyle(SomewhereColor.text)
            .padding(.horizontal, 10).frame(height: 35)
            .background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Assign spaces")
        .popover(isPresented: $open, arrowEdge: .bottom) { choices }
    }

    private var choices: some View {
        let name = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = model.spaces.filter { name.isEmpty || $0.name.localizedStandardContains(name) }
        let existing = rows.first { Tags.matches($0.name, name) }
        return VStack(spacing: 6) {
            SomewhereSearchField(String(localized: "Find or create a space"), text: $search)
                .onSubmit {
                    if let existing { toggle(existing) }
                    else if !name.isEmpty { create(name) }
                }
            if !name.isEmpty && existing == nil {
                FilterRow(name: String(localized: "Create “\(name)”"), icon: .addLine, selected: false, disclosure: false) { create(name) }
            }
            if !rows.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { space in
                            FilterRow(name: space.name, icon: space.libraryIcon, tint: space.libraryTint,
                                      selected: item.spaceIDs.contains(space.id), disclosure: false) { toggle(space) }
                                .padding(.leading, space.parentID == nil ? 0 : 12)
                        }
                    }
                }.frame(height: min(238, CGFloat(rows.count) * 34))
            }
            Button("Done") { open = false }.buttonStyle(.plain).foregroundStyle(LibraryAccent.ink).padding(6)
        }
        .frame(width: 244).padding(10).background(SomewhereColor.bg).preferredColorScheme(.light)
    }

    private func create(_ name: String) {
        model.createSpace(named: name, adding: [item.id])
        search = ""
    }

    private func toggle(_ space: Space) {
        if item.spaceIDs.contains(space.id) { model.remove([item.id], fromSpace: space.id) }
        else { model.add([item.id], toSpace: space.id) }
    }
}
