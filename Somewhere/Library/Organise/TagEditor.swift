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
    /// Always show the search and creation field in the inspector.
    var isSection = false
    /// What the tags belong to, for an editor that stays while what it shows changes. It starts
    /// again with the next one: a half-typed tag isn't carried over.
    var owner: UUID?

    @State private var text = ""
    @State private var highlighted: Int?
    @State private var showsSuggestions = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if isSection {
            InspectorSection(title: "Tags") { editor }
        } else {
            editor
        }
    }

    private var isInUse: Bool { isFocused || !text.isEmpty }

    private var editor: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s2) {
            if !tags.isEmpty || !isSection {
                FlowLayout(spacing: isSection ? 5 : SomewhereChipSize.spacing) {
                    ForEach(tags, id: \.self) { tag in
                        if isSection {
                            HStack(spacing: 4) {
                                Text(tag).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Button { remove(tag) } label: {
                                    SomewhereIcon(.closeLine, size: 13)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(tag)")
                            }
                            .foregroundStyle(LibraryAccent.ink)
                            .padding(.leading, 9).padding(.trailing, 7).frame(height: 26)
                            .background(LibraryAccent.wash, in: RoundedRectangle(cornerRadius: 7))
                            .transition(.somewhereGrow())
                        } else {
                            SomewhereTagChip(tag) { remove(tag) }
                                .transition(.somewhereGrow())
                        }
                    }
                    if !isSection { field }
                }
                .animatesLayout(with: tags)
                // Another save's tags are there at once. Only a tag added or taken away moves.
                .id(owner)
                .transition(.identity)
            }
            if isSection {
                HStack(spacing: 7) {
                    SomewhereIcon(.hashtagLine, size: 16).foregroundStyle(SomewhereColor.textMuted)
                    input
                    Button { commit(text) } label: { SomewhereIcon(.addLine, size: 17) }
                        .buttonStyle(.plain).foregroundStyle(LibraryAccent.ink)
                        .disabled(Tags.normalised(text) == nil).accessibilityLabel("Create tag")
                }
                .padding(.horizontal, 10).frame(height: 35)
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isFocused ? LibraryAccent.ink : SomewhereColor.ring))
            }
            if showsSuggestions {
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
                        .buttonStyle(.somewherePress)
                    }
                }
                .transition(.somewhereRise(from: .top))
            }
        }
        .onChange(of: owner) {
            withoutAnimation { showsSuggestions = false }
            close()
        }
        // From here rather than with the values, so what is below the editor moves too.
        .onChange(of: isInUse && !suggestions.isEmpty, initial: true) { _, shows in
            guard shows != showsSuggestions else { return }
            withAnimation(reduceMotion ? nil : .somewhereMove) { showsSuggestions = shows }
        }
    }

    private var suggestions: [String] {
        Tags.suggestions(for: text, from: allTags, excluding: tags)
    }

    /// Always there rather than swapped in by a button: focus asked for while a field is being
    /// added goes to the window's first text field, which is the title.
    private var field: some View {
        return HStack(spacing: SomewhereSpacing.s1) {
            SomewhereIcon(.addLine, size: SomewhereIconSize.small)
                .foregroundStyle(SomewhereColor.textMuted)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
            input
        }
        .padding(.horizontal, SomewhereSpacing.s2)
        .frame(height: SomewhereControlSize.small.height, alignment: .leading)
        .clipped()
    }

    private var input: some View {
        TextField(text: $text, prompt: Text(isSection ? "Find or create a tag" : "Tag").foregroundStyle(SomewhereColor.textMuted)) { Text("Tag") }
            .textFieldStyle(.plain)
            .somewhereText(isSection ? .key : .sm)
            .foregroundStyle(SomewhereColor.text)
            .focused($isFocused)
            // Only as wide as its prompt until it's used, so it sits beside the last tag.
            .frame(width: isSection ? nil : isInUse ? SomewhereSpacing.s9 * 1.5 : SomewhereSpacing.s7)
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
