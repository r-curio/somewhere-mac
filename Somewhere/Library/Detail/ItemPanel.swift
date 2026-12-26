import SwiftUI

/// What is known about the open item, and what can be changed about it.
struct ItemPanel: View {
    let model: LibraryModel
    let item: Item
    /// In the inspector beside the grid, which has its own buttons above and shows the save at the top.
    /// Its page is opened from the link alone.
    var isInspector = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: isInspector ? SomewhereSpacing.s5 : SomewhereSpacing.s6) {
                if isInspector { preview } else { controls }
                if item.isTrashed {
                    if !item.title.isEmpty {
                        Text(item.title)
                            .somewhereText(.title)
                            .foregroundStyle(SomewhereColor.text)
                            .textSelection(.enabled)
                    }
                    trashActions
                } else {
                    EditableText(text: item.title, prompt: "Title", style: .title) { title in model.edit([item.id]) { $0.title = title } }
                    if (page != nil && !isInspector) || copyableText != nil { actions }
                }
                VStack(alignment: .leading, spacing: SomewhereSpacing.s3) {
                    if item.isTrashed {
                        whereItWas
                    } else {
                        PanelRow(icon: .folderLine) { spacePicker }
                        PanelRow(icon: .hashtagLine) {
                            TagEditor(
                                tags: item.tags,
                                allTags: model.tagCounts.map(\.name),
                                add: { model.addTag($0, to: [item.id]) },
                                remove: { model.removeTag($0, from: [item.id]) }
                            )
                        }
                    }
                    note
                    if let page {
                        PanelRow(icon: .world2Line) {
                            Button { NSWorkspace.shared.open(page) } label: {
                                Text(ItemDetailText.address(page))
                                    .somewhereText(.sm)
                                    .underline(color: SomewhereColor.borderStrong)
                                    .foregroundStyle(SomewhereColor.text)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(height: SomewhereControlSize.small.height)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(page.absoluteString)
                        }
                    }
                    if let details = item.details, !details.summary.isEmpty {
                        PanelRow(icon: details.kind.symbol) {
                            HStack(spacing: SomewhereSpacing.s2) {
                                ForEach(Array(details.summary.enumerated()), id: \.offset) { index, part in
                                    Text(part)
                                        .somewhereText(index == 0 ? SomewhereTextStyle.sm.weight(.medium) : .sm)
                                        .foregroundStyle(index == 0 ? SomewhereColor.text : SomewhereColor.textMuted)
                                }
                            }
                            .frame(minHeight: SomewhereControlSize.small.height)
                        }
                    }
                    if let pageNumber {
                        PanelRow(icon: .pdfLine) {
                            Text("Page \(pageNumber)")
                                .somewhereText(.sm)
                                .foregroundStyle(SomewhereColor.text)
                                .frame(minHeight: SomewhereControlSize.small.height)
                        }
                    }
                    PanelRow(icon: .timeLine) {
                        Text(ItemDetailText.saved(item))
                            .somewhereText(.sm)
                            .foregroundStyle(SomewhereColor.textMuted)
                            .frame(minHeight: SomewhereControlSize.small.height)
                    }
                    if !item.palette.isEmpty {
                        PanelRow(icon: .palette2Line) { palette }
                    }
                    if let recognised {
                        PanelRow(icon: .scanLine) {
                            Text(recognised)
                                .somewhereText(.sm)
                                .foregroundStyle(SomewhereColor.text)
                                .textSelection(.enabled)
                                .padding(.vertical, SomewhereSpacing.s1)
                        }
                    }
                }
            }
            .padding(isInspector ? SomewhereSpacing.s5 : SomewhereSpacing.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }

    /// The save as its card, as wide as the panel. A very tall one is cut to a size that leaves room for the rest.
    private var preview: some View {
        let width = LibraryMetrics.inspectorWidth - SomewhereSpacing.s5 * 2
        return ItemCard(item: item, picture: model.picture(for: item), icon: model.icon(for: item), width: width)
            .frame(width: width)
            .frame(maxHeight: LibraryMetrics.inspectorPreviewHeight)
            .clipShape(cardShape)
            .contentShape(cardShape)
            .onTapGesture(count: 2) { model.open(item.id) }
            .help("Double-click to see it larger")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.open(item.id) }
    }

    /// The user's own words. A note item is already nothing but that, so it has no second one.
    @ViewBuilder private var note: some View {
        if item.isTrashed {
            if let note = item.note {
                PanelRow(icon: .documentLine) {
                    Text(note)
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.text)
                        .textSelection(.enabled)
                        .padding(.vertical, SomewhereSpacing.s1)
                }
            }
        } else if item.type != .note {
            PanelRow(icon: .documentLine) {
                EditableText(text: item.note ?? "", prompt: "Note", style: .sm) { note in
                    model.edit([item.id]) { $0.note = note.isEmpty ? nil : note }
                }
                .padding(.vertical, SomewhereSpacing.s1)
            }
        }
    }

    /// Each colour finds everything else that has it.
    private var palette: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            ForEach(item.palette, id: \.self) { hex in
                let swatch = SomewhereSwatch(colour: Color(hexString: hex) ?? SomewhereColor.surface, size: SomewhereSpacing.s5)
                // Searching for a colour leaves the Trash, so there it is only shown.
                if item.isTrashed {
                    swatch
                        .accessibilityElement()
                        .accessibilityLabel(hex)
                        .help(hex)
                } else {
                    Button { model.searchColour(hex) } label: { swatch }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Find \(hex)")
                        .help(hex)
                }
            }
        }
        .frame(height: SomewhereControlSize.small.height)
    }

    /// The Spaces and tags it goes back to.
    @ViewBuilder private var whereItWas: some View {
        let names = model.spaces(of: item).map(\.name)
        if !names.isEmpty {
            PanelRow(icon: .folderLine) {
                Text(names.formatted(.list(type: .and, width: .narrow)))
                    .somewhereText(.sm)
                    .foregroundStyle(SomewhereColor.text)
                    .frame(minHeight: SomewhereControlSize.small.height)
            }
        }
        if !item.tags.isEmpty {
            PanelRow(icon: .hashtagLine) {
                FlowLayout { ForEach(item.tags, id: \.self) { SomewhereTagChip($0) } }
            }
        }
    }

    private var trashActions: some View {
        FlowLayout(spacing: SomewhereSpacing.s2) {
            Button { model.putBack([item.id]) } label: { Label("Put back", icon: .back2Line) }
                .buttonStyle(.somewhere(.primary))
            Button("Delete") { model.confirmDelete([item.id]) }
                .buttonStyle(.somewhere())
        }
    }

    private var controls: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            Spacer()
            if !item.isTrashed {
                SomewhereIconButton(
                    item.isFavorite ? String(localized: "Remove from Favorites") : String(localized: "Add to Favorites"),
                    icon: item.isFavorite ? .starFill : .starLine
                ) { model.toggleFavorites([item.id]) }
            }
            Menu {
                ItemFileActions(model: model, item: item)
            } label: {
                SomewhereIcon(.more1Line)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(SomewhereIconButtonStyle())
            .fixedSize()
            .accessibilityLabel("More")
            SomewhereIconButton(String(localized: "Close"), icon: .closeLine) { model.closeItem() }
        }
    }

    private var pageNumber: Int? {
        item.type == .quote ? item.source.url.flatMap(ItemDetailText.pageNumber) : nil
    }

    private var actions: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            if let page, !isInspector {
                Button { NSWorkspace.shared.open(page) } label: {
                    Text("Open page")
                }
                .buttonStyle(.somewhere(.primary))
            }
            if let copyableText {
                Button { ItemPasteboard.copy(copyableText) } label: {
                    Label("Copy text", icon: .copy2Line)
                }
                .buttonStyle(.somewhere())
            }
        }
    }

    private var spacePicker: some View {
        Menu {
            SpaceChoices(model: model, ids: [item.id])
        } label: {
            HStack(spacing: SomewhereSpacing.s2) {
                let names = model.spaces(of: item).map(\.name)
                Text(names.isEmpty ? String(localized: "Add to Space") : names.formatted(.list(type: .and, width: .narrow)))
                SomewhereIcon(.downLine, size: SomewhereIconSize.small).accessibilityHidden(true)
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.somewhere(size: .small))
        .fixedSize(horizontal: model.spaces(of: item).count < 3, vertical: true)
        .disabled(model.spaces.isEmpty)
        .accessibilityLabel("Spaces")
    }

    /// Only web pages are opened: the address comes from whatever was saved.
    private var page: URL? {
        item.source.url.flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
    }

    private var recognised: String? {
        item.ai.ocrText.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var copyableText: String? {
        item.text.flatMap { $0.isEmpty ? nil : $0 } ?? recognised
    }
}

/// An icon in a fixed lane, then the value.
private struct PanelRow<Content: View>: View {
    let icon: SomewhereIconName
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: SomewhereSpacing.s3) {
            SomewhereIcon(icon)
                .foregroundStyle(SomewhereColor.textMuted)
                .frame(height: SomewhereControlSize.small.height)
                .accessibilityHidden(true)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The title or note, edited in place. Saved on Return or when the field loses focus.
private struct EditableText: View {
    let saved: String
    let prompt: LocalizedStringKey
    let style: SomewhereTextStyle
    let save: (String) -> Void

    @State private var text: String
    /// The words the field started from. Only a difference from this is an edit.
    @State private var original: String
    @FocusState private var isFocused: Bool

    init(text: String, prompt: LocalizedStringKey, style: SomewhereTextStyle, save: @escaping (String) -> Void) {
        saved = text
        self.prompt = prompt
        self.style = style
        self.save = save
        _text = State(initialValue: text)
        _original = State(initialValue: text)
    }

    var body: some View {
        TextField(text: $text, prompt: Text(prompt).foregroundStyle(style == .title ? SomewhereColor.textSubtle : SomewhereColor.textMuted), axis: .vertical) { Text(prompt) }
            .textFieldStyle(.plain)
            .somewhereText(style)
            .foregroundStyle(SomewhereColor.text)
            .focused($isFocused)
            .onSubmit { isFocused = false }
            .onExitCommand {
                text = saved
                original = saved
                isFocused = false
            }
            .onChange(of: isFocused) { if !isFocused { commit() } }
            // Changed elsewhere, such as on another Mac. Words being typed are left alone.
            .onChange(of: saved) {
                guard text == original else { return }
                text = saved
                original = saved
            }
            // Closing the view or moving on doesn't always take focus away first.
            .onDisappear(perform: commit)
    }

    private func commit() {
        let edited = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard edited != original else { return }
        original = edited
        text = edited
        save(edited)
    }
}

enum ItemDetailText {
    /// The address without the parts everyone skips: "fieldnotes.app/pricing".
    static func address(_ url: URL) -> String {
        // Which words to jump to, for the browser's eyes only.
        let parts = url.absoluteString.components(separatedBy: ":~:")
        let address = parts[0].hasSuffix("#") ? String(parts[0].dropLast()) : parts[0]
        var text = address.removingPercentEncoding ?? address
        for prefix in ["https://", "http://", "www."] where text.lowercased().hasPrefix(prefix) {
            text.removeFirst(prefix.count)
        }
        return text.hasSuffix("/") ? String(text.dropLast()) : text
    }

    /// The page in a PDF's address, as in "report.pdf#page=4".
    static func pageNumber(_ url: URL) -> Int? {
        url.fragment?.split(separator: "&").first { $0.hasPrefix("page=") }.flatMap { Int($0.dropFirst(5)) }
    }

    static func saved(_ item: Item) -> String {
        let isThisYear = Calendar.current.isDate(item.createdAt, equalTo: .now, toGranularity: .year)
        let day = item.createdAt.formatted(isThisYear ? .dateTime.month().day() : .dateTime.month().day().year())
        let time = item.createdAt.formatted(date: .omitted, time: .shortened)
        if let app = item.source.appName {
            return String(localized: "Saved from \(app) on \(day) at \(time)")
        }
        return String(localized: "Saved on \(day) at \(time)")
    }
}
