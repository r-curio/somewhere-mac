import SwiftUI

/// What AI says a save is about, or the way to ask for it. Not there at all for a save that needs none, or while
/// there is no AI to ask.
struct SummarySection: View {
    let model: LibraryModel
    let item: Item

    private let connection = AIConnection.shared
    @AppStorage(Summaries.settingKey) private var isOn = true

    var body: some View {
        if let summary = item.summary, !summary.isEmpty {
            InspectorSection(title: "Summary") {
                EditableText(text: summary, prompt: "Summary", style: .key, owner: item.id) { summary in
                    model.edit([item.id]) { $0.summary = summary }
                }
            }
        } else if isOn, connection.model != nil, let store = model.store, Summaries.canHave(item) {
            InspectorSection(title: "Summary") {
                // Another save's button isn't busy.
                WriteSummaryButton(model: model, item: item, store: store).id(item.id).transition(.identity)
            }
        }
    }
}

private struct WriteSummaryButton: View {
    let model: LibraryModel
    let item: Item
    let store: LibraryStore

    @State private var isWriting = false
    /// How often it couldn't be done.
    @State private var refusals = 0

    var body: some View {
        Button(action: write) {
            SomewhereSwappingLabel(
                title: String(localized: "Write summary"), icon: .sparklesLine, other: String(localized: "Writing"), otherIcon: .sparklesLine,
                showsOther: isWriting
            )
        }
        .buttonStyle(.somewhere(size: .small))
        .shakes(with: refusals)
    }

    private func write() {
        guard !isWriting else { return }
        isWriting = true
        Task {
            let summary = (try? await Summaries.write(for: item, in: store, connection: .shared)) ?? ""
            isWriting = false
            guard !summary.isEmpty else { return refusals += 1 }
            // One may have been written meanwhile.
            model.edit([item.id]) { if ($0.summary ?? "").isEmpty { $0.summary = summary } }
        }
    }
}
