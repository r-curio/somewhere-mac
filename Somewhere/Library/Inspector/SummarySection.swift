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
        } else if isOn, connection.model != nil, Summaries.canHave(item) {
            InspectorSection(title: "Summary") {
                // Another save's button isn't busy.
                WriteSummaryButton(model: model, item: item).id(item.id).transition(.identity)
            }
        }
    }
}

private struct WriteSummaryButton: View {
    let model: LibraryModel
    let item: Item

    /// How often it couldn't be done.
    @State private var refusals = 0

    var body: some View {
        Button(action: write) {
            SomewhereSwappingLabel(
                title: String(localized: "Write summary"), icon: .sparklesLine, other: String(localized: "Writing"), otherIcon: .sparklesLine,
                showsOther: model.summarising.contains(item.id)
            )
        }
        .buttonStyle(.somewhere(size: .small))
        .shakes(with: refusals)
    }

    private func write() {
        Task { if await !model.writeSummary(for: item) { refusals += 1 } }
    }
}
