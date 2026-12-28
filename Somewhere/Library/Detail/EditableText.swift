import SwiftUI

/// The title or note, edited in place. Saved on Return or when the field loses focus.
struct EditableText: View {
    let saved: String
    let prompt: LocalizedStringKey
    let style: SomewhereTextStyle
    /// In a grey box, where a click anywhere starts typing.
    let isBoxed: Bool
    /// What the words belong to, for a field that stays while what it shows changes. Words not yet
    /// saved then go to the one they were typed for, and the field starts again with the next.
    let owner: UUID?
    let save: (String) -> Void

    @State private var text: String
    /// The words the field started from. Only a difference from this is an edit.
    @State private var original: String
    /// Saves to the owner the words were typed for. `save` is already the next one's when the owner changes.
    @State private var saveToOwner: (String) -> Void
    /// The words were just kept. Shown, since nothing else says that leaving the field saves them.
    @State private var kept = Confirmation()
    @FocusState private var isFocused: Bool

    init(
        text: String, prompt: LocalizedStringKey, style: SomewhereTextStyle, isBoxed: Bool = false, owner: UUID? = nil,
        save: @escaping (String) -> Void
    ) {
        saved = text
        self.prompt = prompt
        self.style = style
        self.isBoxed = isBoxed
        self.owner = owner
        self.save = save
        _text = State(initialValue: text)
        _original = State(initialValue: text)
        _saveToOwner = State(initialValue: save)
    }

    var body: some View {
        Group {
            if isBoxed {
                field
                    .frame(maxWidth: .infinity, minHeight: LibraryMetrics.inspectorNoteHeight - SomewhereSpacing.s3 * 2, alignment: .topLeading)
                    .noteBox()
                    .onTapGesture { isFocused = true }
            } else {
                field
            }
        }
        // In the margin, so it never covers a word.
        .overlay(alignment: .topTrailing) {
            if kept.isShown {
                SomewhereIcon(.checkLine, size: SomewhereIconSize.small)
                    .foregroundStyle(SomewhereColor.brand)
                    .frame(height: isBoxed ? SomewhereSpacing.s5 : style.leading)
                    .offset(x: SomewhereIconSize.small + SomewhereSpacing.s1)
                    .accessibilityHidden(true)
                    .transition(.somewhereSwap)
            }
        }
    }

    private var field: some View {
        TextField(text: $text, prompt: Text(prompt).foregroundStyle(style.size == SomewhereTextSize.title ? SomewhereColor.textSubtle : SomewhereColor.textMuted), axis: .vertical) { Text(prompt) }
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
            .onChange(of: Source(owner: owner, saved: saved)) { old, new in
                if old.owner != new.owner {
                    startAgain()
                } else if text == original {
                    // Changed elsewhere, such as on another Mac. Words being typed are left alone.
                    text = saved
                    original = saved
                }
            }
            // Closing the view or moving on doesn't always take focus away first.
            .onDisappear { commit() }
    }

    private struct Source: Equatable {
        let owner: UUID?
        let saved: String
    }

    private func commit() {
        let edited = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard edited != original else { return }
        original = edited
        text = edited
        saveToOwner(edited)
        kept.show(saying: String(localized: "Saved"))
    }

    /// Saves what was typed for the last owner, then shows the next one's words.
    private func startAgain() {
        commit()
        saveToOwner = save
        text = saved
        original = saved
        // The tick was about the words that have gone.
        if kept.isShown { withoutAnimation { kept = Confirmation() } }
        isFocused = false
    }
}

extension View {
    /// The grey box a note sits in.
    func noteBox() -> some View {
        padding(SomewhereSpacing.s3)
            .background(cardShape.fill(SomewhereColor.surface))
            .contentShape(cardShape)
    }
}
