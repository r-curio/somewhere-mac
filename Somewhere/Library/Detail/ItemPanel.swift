import SwiftUI

/// Beside the open item: everything known about it, and what can be changed about it.
struct ItemPanel: View {
    let model: LibraryModel
    let item: Item

    /// Something was copied from the More menu, which has closed by then.
    @State private var copied = Confirmation()
    @State private var choosesSpaces = false

    var body: some View {
        LibraryScrollView {
            VStack(alignment: .leading, spacing: SomewhereSpacing.s6) {
                controls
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
                    if page != nil || item.words != nil { actions }
                }
                VStack(alignment: .leading, spacing: SomewhereSpacing.s3) {
                    if item.isTrashed {
                        whereItWas
                    } else {
                        let isByAI = item.isSortedByAI && !model.spaces(of: item).isEmpty
                        PanelRow(icon: isByAI ? .sparklesLine : .folderLine, meaning: isByAI ? "Sorted by AI" : nil) {
                            FlowLayout(spacing: SomewhereChipSize.spacing) {
                                spacePicker
                                if item.isUnsorted, let space = model.suggestedSpace(for: item.id) {
                                    SuggestionButton(model: model, id: item.id, space: space, hasKey: model.section == .inbox)
                                }
                            }
                            .shakes(with: model.cardNotes.refusals[item.id] ?? 0)
                        }
                        PanelRow(icon: .hashtagLine) {
                            TagEditor(
                                tags: item.tags,
                                allTags: model.tagCounts.map(\.name),
                                add: { model.addTag($0, to: [item.id]) },
                                remove: { model.removeTag($0, from: [item.id]) }
                            )
                        }
                    }
                    summary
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
                            .buttonStyle(.somewherePress)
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
            .animatesLayout(with: item.sorting)
            .animatesLayout(with: item.summary)
            .padding(SomewhereSpacing.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// What AI says it is about. One is asked for in the inspector.
    @ViewBuilder private var summary: some View {
        if let summary = item.summary, !summary.isEmpty {
            PanelRow(icon: .sparklesLine, meaning: "Summary") {
                Group {
                    if item.isTrashed {
                        Text(summary)
                            .somewhereText(.sm)
                            .foregroundStyle(SomewhereColor.text)
                            .textSelection(.enabled)
                    } else {
                        EditableText(text: summary, prompt: "Summary", style: .sm) { summary in
                            model.edit([item.id]) { $0.summary = summary }
                        }
                    }
                }
                .padding(.vertical, SomewhereSpacing.s1)
            }
        }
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
                PaletteSwatch(model: model, hex: hex, isInTrash: item.isTrashed)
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
                FlowLayout(spacing: SomewhereChipSize.spacing) { ForEach(item.tags, id: \.self) { SomewhereTagChip($0) } }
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
                ItemFileActions(model: model, item: item) { copied.show(saying: SomewhereCopyButton.done) }
            } label: {
                SomewhereSwappingIcon(copied.isShown ? .checkLine : .more1Line)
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
            if let page {
                Button { NSWorkspace.shared.open(page) } label: {
                    Text("Open page")
                }
                .buttonStyle(.somewhere(.primary))
            }
            if let words = item.words {
                SomewhereCopyButton(title: String(localized: "Copy text"), icon: .copy2Line) { ItemPasteboard.copy(words) }
            }
        }
    }

    private var spacePicker: some View {
        Button { choosesSpaces = true } label: {
            HStack(spacing: SomewhereSpacing.s2) {
                let names = model.spaces(of: item).map(\.name)
                Text(names.isEmpty ? String(localized: "Add to Space") : names.formatted(.list(type: .and, width: .narrow)))
                SomewhereIcon(.downLine, size: SomewhereIconSize.small).accessibilityHidden(true)
            }
        }
        .buttonStyle(.somewhere(size: .small))
        .fixedSize(horizontal: model.spaces(of: item).count < 3, vertical: true)
        .accessibilityLabel("Spaces")
        .popover(isPresented: $choosesSpaces, arrowEdge: .bottom) {
            OrganiseChooser(model: model, kind: .spaces, ids: [item.id]) { choosesSpaces = false }
        }
    }

    private var page: URL? { ItemDetailText.page(item) }

    private var recognised: String? {
        item.ai.ocrText.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// An icon in a fixed lane, then the value.
private struct PanelRow<Content: View>: View {
    let icon: SomewhereIconName
    /// For an icon that says more than what kind of row it is.
    var meaning: LocalizedStringKey?
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: SomewhereSpacing.s3) {
            SomewhereIcon(icon)
                .foregroundStyle(SomewhereColor.textMuted)
                .frame(height: SomewhereControlSize.small.height)
                .help(meaning ?? "")
                .accessibilityLabel(meaning ?? "")
                .accessibilityHidden(meaning == nil)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One of a save's colours. Clicking it finds everything else that has it.
struct PaletteSwatch: View {
    let model: LibraryModel
    let hex: String
    let isInTrash: Bool
    var circular = false

    @ViewBuilder private var swatch: some View {
        let colour = Color(hexString: hex) ?? SomewhereColor.surface
        if circular {
            Circle().fill(colour).frame(width: 26, height: 26)
                .overlay(Circle().strokeBorder(SomewhereColor.ring, lineWidth: 0.5))
        } else {
            SomewhereSwatch(colour: colour, size: SomewhereSpacing.s5)
        }
    }

    var body: some View {
        // Searching for a colour leaves the Trash, so there it is only shown.
        if isInTrash {
            swatch
                .accessibilityElement()
                .accessibilityLabel(hex)
                .help(hex)
        } else {
            Button { model.searchColour(hex) } label: { swatch }
                .buttonStyle(.somewhereIconPress)
                .accessibilityLabel("Find \(hex)")
                .help(hex)
        }
    }
}

enum ItemDetailText {
    /// Only web pages are opened: the address comes from whatever was saved.
    static func page(_ item: Item) -> URL? {
        item.source.url.flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
    }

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
