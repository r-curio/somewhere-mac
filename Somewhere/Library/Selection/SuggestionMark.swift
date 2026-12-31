import SwiftUI

/// The Space suggested for a save in Unsorted, on its card while that is selected or under the pointer.
struct SuggestionMark: ViewModifier {
    let model: LibraryModel
    let id: UUID

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let space = model.section == .inbox ? model.suggestedSpace(for: id) : nil
        let isSelected = model.selection.contains(id)
        content
            // Words start on the left, and the last line seldom reaches this corner.
            .overlay(alignment: .bottomTrailing) {
                if let space, isSelected || isHovered {
                    SuggestionButton(model: model, id: id, space: space, hasKey: isSelected)
                        .padding(SomewhereSpacing.s3)
                        // As quick as the ring, which comes and goes with it.
                        .transition(.opacity.animation(.somewherePress))
                }
            }
            // Around the button too, or it would go as the pointer reached it.
            .onHover { isHovered = $0 }
            // A covered card may never hear that the pointer left.
            .onChange(of: isEnabled) { _, enabled in if !enabled { isHovered = false } }
            .accessibilityActions {
                if let space { Button("Add to \(space.name)") { model.acceptSuggestion(for: id) } }
            }
    }
}

/// Files a save in the Space suggested for it.
struct SuggestionButton: View {
    let model: LibraryModel
    let id: UUID
    let space: Space
    /// Whether pressing A would do the same now.
    let hasKey: Bool

    var body: some View {
        Button { model.acceptSuggestion(for: id) } label: {
            SomewhereTagChip(space.name, mark: .space(space), keyHint: hasKey ? "A" : nil)
        }
        .buttonStyle(.somewherePress)
        .accessibilityLabel("Add to \(space.name)")
    }
}
