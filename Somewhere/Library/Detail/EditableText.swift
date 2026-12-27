import SwiftUI

/// The title or note, edited in place. Saved on Return or when the field loses focus.
struct EditableText: View {
    let saved: String
    let prompt: LocalizedStringKey
    let style: SomewhereTextStyle
    /// In a grey box, where a click anywhere starts typing.
    let isBoxed: Bool
    let save: (String) -> Void

    @State private var text: String
    /// The words the field started from. Only a difference from this is an edit.
    @State private var original: String
    @FocusState private var isFocused: Bool

    init(text: String, prompt: LocalizedStringKey, style: SomewhereTextStyle, isBoxed: Bool = false, save: @escaping (String) -> Void) {
        saved = text
        self.prompt = prompt
        self.style = style
        self.isBoxed = isBoxed
        self.save = save
        _text = State(initialValue: text)
        _original = State(initialValue: text)
    }

    var body: some View {
        if isBoxed {
            field
                .frame(maxWidth: .infinity, minHeight: LibraryMetrics.inspectorNoteHeight - SomewhereSpacing.s3 * 2, alignment: .topLeading)
                .noteBox()
                .onTapGesture { isFocused = true }
        } else {
            field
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

extension View {
    /// The grey box a note sits in.
    func noteBox() -> some View {
        padding(SomewhereSpacing.s3)
            .background(cardShape.fill(SomewhereColor.surface))
            .contentShape(cardShape)
    }
}
