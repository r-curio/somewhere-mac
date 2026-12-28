import SwiftUI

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
