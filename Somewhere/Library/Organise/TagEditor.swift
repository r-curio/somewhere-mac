import SwiftUI

/// An item's tags as removable chips, then a field that suggests tags already in the library.
/// Return adds the highlighted suggestion or the typed tag; the arrow keys move the highlight.
struct TagEditor: View {
    let tags: [String]
    /// Every tag in the library, most used first.
    let allTags: [String]
    let add: (String) -> Void
    let remove: (String) -> Void
    var startsFocused = false
    /// Under a "Tags" heading, whose plus brings up the field. Until then only the tags are shown.
    var isSection = false

    @State private var text = ""
    @State private var highlighted: Int?
    @FocusState private var isFocused: Bool

    var body: some View {
        if isSection {
            InspectorSection(title: "Tags") {
                Button { isFocused = true } label: { InspectorAddIcon() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add tag")
                    .help("Add tag")
            } content: {
                editor
            }
        } else {
            editor
        }
    }

    private var isInUse: Bool { isFocused || !text.isEmpty }

    private var editor: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s2) {
            FlowLayout(spacing: SomewhereChipSize.spacing) {
                ForEach(tags, id: \.self) { tag in
                    SomewhereTagChip(tag) { remove(tag) }
                }
                field
            }
            if isInUse, !suggestions.isEmpty {
                VStack(spacing: .zero) {
                    ForEach(Array(suggestions.enumerated()), id: \.element) { index, tag in
                        Button {
                            commit(tag)
                        } label: {
                            SomewhereSidebarRow(
                                title: tag, leading: .glyph("#"), isDropTarget: highlighted == index,
                                size: .small, isOnSheet: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var suggestions: [String] {
        Tags.suggestions(for: text, from: allTags, excluding: tags)
    }

    /// Always there rather than swapped in by a button: focus asked for while a field is being
    /// added goes to the window's first text field, which is the title.
    /// In a section it takes no room until it's in use.
    private var field: some View {
        let isTuckedAway = isSection && !isInUse
        return HStack(spacing: SomewhereSpacing.s1) {
            SomewhereIcon(.addLine, size: SomewhereIconSize.small)
                .foregroundStyle(SomewhereColor.textMuted)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
            input
        }
        .padding(.horizontal, SomewhereSpacing.s2)
        .frame(width: isTuckedAway ? 0 : nil, height: isTuckedAway ? 0 : SomewhereControlSize.small.height, alignment: .leading)
        .clipped()
        .accessibilityHidden(isTuckedAway)
    }

    private var input: some View {
        TextField(text: $text, prompt: Text("Tag").foregroundStyle(SomewhereColor.textMuted)) { Text("Tag") }
            .textFieldStyle(.plain)
            .somewhereText(.sm)
            .foregroundStyle(SomewhereColor.text)
            .focused($isFocused)
            // Only as wide as its prompt until it's used, so it sits beside the last tag.
            .frame(width: isInUse ? SomewhereSpacing.s9 * 1.5 : SomewhereSpacing.s7)
            .accessibilityLabel("Add tag")
            .onAppear {
                // A turn later, when the field is in the window.
                if startsFocused { DispatchQueue.main.async { isFocused = true } }
            }
            .onSubmit { commit(highlighted.flatMap { suggestions.indices.contains($0) ? suggestions[$0] : nil } ?? text) }
            .onChange(of: text) {
                highlighted = nil
                // A comma ends a tag, so several can be typed in one go.
                if text.contains(",") {
                    let parts = text.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
                    parts.dropLast().forEach(add)
                    text = parts.last ?? ""
                }
            }
            .onKeyPress(.downArrow) { moveHighlight(by: 1) }
            .onKeyPress(.upArrow) { moveHighlight(by: -1) }
            .onExitCommand(perform: close)
    }

    private func moveHighlight(by step: Int) -> KeyPress.Result {
        guard !suggestions.isEmpty else { return .ignored }
        let start = highlighted ?? (step > 0 ? -1 : suggestions.count)
        highlighted = min(max(start + step, 0), suggestions.count - 1)
        return .handled
    }

    private func commit(_ tag: String) {
        guard Tags.normalised(tag) != nil else { return close() }
        add(tag)
        text = ""
        highlighted = nil
        // Stays open for the next tag.
        isFocused = true
    }

    private func close() {
        isFocused = false
        text = ""
        highlighted = nil
    }
}
