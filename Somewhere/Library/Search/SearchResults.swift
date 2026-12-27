import SwiftUI

/// Saves in a list: the results for typed words, each with the part that matched, or a whole place.
struct SearchResults: View {
    let model: LibraryModel
    let items: [Item]

    var body: some View {
        let words = SearchMatch.words(in: model.query.text)
        let current = model.currentResult(in: items)
        LazyVStack(spacing: SomewhereSpacing.s1) {
            ForEach(items) { item in
                // Until something is selected, the row Return would open is marked.
                let isCurrent = model.selection.isEmpty ? model.showsResultList && item.id == current : model.selection.contains(item.id)
                ResultRow(model: model, item: item, words: words, isCurrent: isCurrent)
                    .modifier(ItemClicks(model: model, id: item.id))
                    .modifier(ItemMenu(model: model, item: item))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { model.open(item.id) }
                    .transition(.somewhereGrow())
            }
        }
        // Saves leaving the place. Results for other words are another list.
        .animatesLayout(with: items.map(\.id))
        .frame(maxWidth: SomewhereContainer.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Nothing found. The way out is the same one Escape takes.
struct NoResults: View {
    let model: LibraryModel

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s5) {
            Text(model.query.hasText ? "Nothing matches “\(model.query.text.trimmingCharacters(in: .whitespaces))”" : "Nothing matches")
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.brand)
            Button { model.clearSearch() } label: {
                HStack(spacing: SomewhereSpacing.s3) {
                    Text("Clear search")
                    Text("esc")
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.textMuted)
                }
            }
            .buttonStyle(.somewhere())
        }
        .padding(LibraryMetrics.contentPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ResultRow: View {
    let model: LibraryModel
    let item: Item
    let words: [String]
    let isCurrent: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: SomewhereSpacing.s5) {
            ResultThumbnail(item: item, picture: model.picture(for: item))
            VStack(alignment: .leading, spacing: SomewhereSpacing.s1) {
                Text(marked(title, style: .base))
                    .somewhereText(SomewhereTextStyle.base.weight(.medium))
                    .foregroundStyle(SomewhereColor.text)
                if let place = SearchMatch.place(for: words, in: item, title: title) { detail(place) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(whereItIs)
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.textMuted)
                .lineLimit(1)
                .frame(width: LibraryMetrics.resultPlaceWidth, alignment: .leading)
        }
        .padding(SomewhereSpacing.s3)
        .background(cardShape.fill(isCurrent || isHovered ? SomewhereColor.surface : .clear).animation(.somewherePress, value: isCurrent || isHovered))
        .contentShape(cardShape)
        .modifier(CardNoteMark(note: model.cardNotes.note(on: item.id)))
        .onHover { isHovered = $0 }
    }

    @ViewBuilder private func detail(_ place: SearchMatch.Place) -> some View {
        switch place {
        case .words(let text):
            Text(marked(text))
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.textMuted)
        case .address(let text):
            HStack(spacing: SomewhereSpacing.s2) {
                SomewhereIcon(.linkLine)
                Text(marked(text)).somewhereText(.sm)
            }
            .foregroundStyle(SomewhereColor.textMuted)
        case .tag(let text):
            HStack(spacing: SomewhereSpacing.s1) {
                Text(verbatim: "#")
                Text(marked(text))
            }
            .somewhereText(.sm)
            .foregroundStyle(SomewhereColor.textMuted)
        }
    }

    private var title: String { item.displayTitle }

    private var whereItIs: String {
        item.isUnsorted ? String(localized: "Unsorted") : model.spaces(of: item).first?.name ?? ""
    }

    private func marked(_ text: String, style: SomewhereTextStyle = .sm) -> AttributedString {
        var result = AttributedString(text)
        for range in SearchMatch.ranges(of: words, in: text) {
            guard let range = Range(range, in: result) else { continue }
            result[range].font = style.weight(.semibold).font
            result[range].foregroundColor = SomewhereColor.text
            result[range].underlineStyle = .single
        }
        return result
    }
}

private struct ResultThumbnail: View {
    let item: Item
    let picture: CardPicture?

    var body: some View {
        let size = LibraryMetrics.resultThumbnail
        Group {
            if item.type == .colour {
                Rectangle()
                    .fill(Color(hexString: item.text) ?? SomewhereColor.surface)
                    .overlay(PictureEdge())
            } else if let picture {
                CardImage(url: picture.url, placeholder: Color(hexString: item.palette.first) ?? SomewhereColor.surface, width: size.width)
                    .overlay(PictureEdge())
            } else {
                Text(item.text ?? item.title)
                    .somewhereText(.xs)
                    .foregroundStyle(SomewhereColor.text)
                    .padding(SomewhereSpacing.s3)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .background(item.type == .quote ? SomewhereColor.bg : SomewhereColor.surface)
                    .overlay(cardShape.strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline))
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(cardShape)
        .accessibilityHidden(true)
    }
}

extension Item {
    /// Quotes and notes usually have no title, so their words stand in for it.
    var displayTitle: String {
        // A quote's title is the page it came from, which says less than its own words.
        if type == .quote, let text, !text.isEmpty { return SearchMatch.singleLine(text) }
        if !title.isEmpty { return title }
        if let text, !text.isEmpty { return SearchMatch.singleLine(text) }
        return source.url.map(ItemDetailText.address) ?? type.name
    }
}
