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
    /// What the picture's menu did, said on the picture and not on its card in the grid.
    @State private var notes = CardNotes()
    /// Not observed, so moving over the picture doesn't redraw it.
    @State private var pointer = Pointer()

    private final class Pointer { var place: CGPoint? }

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
            // A tag, Space or summary added or taken away makes the rest move over.
            .animatesLayout(with: item.sorting)
            .animatesLayout(with: item.summary)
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
        .modifier(CardNoteMark(note: notes.note(on: item.id)))
        .onContinuousHover { if case .active(let place) = $0 { pointer.place = place } }
        .modifier(ItemMenu(model: model, item: item, notes: notes) { pointer.place })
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
        SummarySection(model: model, item: item)
        InspectorSection(title: "Spaces") {
            chips(.spaces)
        }
        InspectorSection(title: "Tags") {
            chips(.tags)
        }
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

    /// Another save's are there at once, and a list left open closes with its save.
    private func chips(_ kind: OrganiseChooser.Kind) -> some View {
        OrganiseChips(model: model, item: item, kind: kind).id(item.id).transition(.identity)
    }

    /// In the Trash it can be read but not changed.
    @ViewBuilder private var whatItWas: some View {
        if !item.title.isEmpty {
            Text(item.title)
                .somewhereText(.itemTitle)
                .foregroundStyle(SomewhereColor.text)
                .textSelection(.enabled)
        }
        if let summary = item.summary, !summary.isEmpty {
            Text(summary)
                .somewhereText(.sm)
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

    /// Asks which when a picture has words in it too.
    @ViewBuilder private var copyButton: some View {
        let original = model.store?.originalURL(for: item)
        let icon: SomewhereIconName = copied.isShown ? .checkLine : .copy2Line
        let done = copied.isShown ? SomewhereCopyButton.done : nil
        if let original, item.mayHaveWordsInPicture {
            SomewhereFloatingButton(String(localized: "Copy"), icon: icon, done: done, doneAlignment: .topLeading) {
                ItemCopies(model: model, item: item, original: original) {
                    // Reading a picture's words takes a moment, and another save may be shown by then.
                    if model.inspectedID == item.id { copied.show(saying: SomewhereCopyButton.done) }
                }
            }
        } else if let copy = ItemCopy(item, original: original) {
            SomewhereFloatingButton(String(localized: "Copy"), icon: icon, done: done, doneAlignment: .topLeading) {
                if copy.perform() { copied.show(saying: SomewhereCopyButton.done) }
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            copyButton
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

/// The Spaces or tags a save is in, each with a cross to take it out, then a plus to find or create more.
private struct OrganiseChips: View {
    let model: LibraryModel
    let item: Item
    let kind: OrganiseChooser.Kind

    @State private var isChoosing = false
    @State private var plus = CGRect.zero
    /// Where the plus was when it was clicked. Each choice moves the plus along, and the chooser must stay
    /// put for the next one.
    @State private var anchor = CGRect.zero

    private var isEmpty: Bool {
        switch kind {
        case .spaces: model.spaces(of: item).isEmpty
        case .tags: item.tags.isEmpty
        }
    }

    var body: some View {
        FlowLayout(spacing: SomewhereChipSize.spacing) {
            switch kind {
            case .spaces:
                ForEach(model.spaces(of: item)) { space in
                    SomewhereTagChip(space.name, mark: .space(space, byAI: item.isSortedByAI), alwaysShowsRemove: true) {
                        model.remove([item.id], fromSpace: space.id)
                    }
                    .transition(.somewhereGrow())
                }
            case .tags:
                ForEach(item.tags, id: \.self) { tag in
                    SomewhereTagChip(tag, alwaysShowsRemove: true) { model.removeTag(tag, from: [item.id]) }
                        .transition(.somewhereGrow())
                }
            }
            SomewhereIconButton(
                kind == .spaces ? String(localized: "Add to Space") : String(localized: "Add tag"),
                // On its own it is outlined like a chip, so it lines up with the title above.
                icon: .addLine, size: .small, isOutlined: isEmpty
            ) {
                anchor = plus
                isChoosing = true
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(kind)) } action: { plus = $0 }
        }
        .coordinateSpace(.named(kind))
        .popover(isPresented: $isChoosing, attachmentAnchor: .rect(.rect(anchor)), arrowEdge: .bottom) {
            OrganiseChooser(model: model, kind: kind, ids: [item.id]) { isChoosing = false }
        }
    }
}
