import SwiftUI

/// A single-line text field. Hairline `borderStrong` outline at rest, `text` outline
/// while focused. The placeholder is the only hint; there is no helper text.
struct SomewhereTextField: View {
    let placeholder: String
    @Binding var text: String
    var size: SomewhereControlSize = .regular
    /// Shows dots for what is typed.
    var isSecret = false

    init(_ placeholder: String, text: Binding<String>, size: SomewhereControlSize = .regular, isSecret: Bool = false) {
        self.placeholder = placeholder
        self._text = text
        self.size = size
        self.isSecret = isSecret
    }

    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecret {
                SecureField(text: $text, prompt: prompt) { Text(placeholder) }
            } else {
                TextField(text: $text, prompt: prompt) { Text(placeholder) }
            }
        }
        .textFieldStyle(.plain)
        .focused($isFocused)
        .somewhereFieldChrome(size: size, isFocused: isFocused)
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(SomewhereColor.textMuted)
    }
}

/// A search field: a magnifying glass, then the query. Escape clears it.
struct SomewhereSearchField: View {
    let placeholder: String
    @Binding var text: String
    var size: SomewhereControlSize = .regular

    init(_ placeholder: String, text: Binding<String>, size: SomewhereControlSize = .regular) {
        self.placeholder = placeholder
        self._text = text
        self.size = size
    }

    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: SomewhereSpacing.s3) {
            SomewhereIcon(.search2Line, size: size.iconSize)
                .foregroundStyle(SomewhereColor.text)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(placeholder).foregroundStyle(SomewhereColor.textMuted)) {
                Text(placeholder)
            }
            .textFieldStyle(.plain)
            .focused($isFocused)
            // Once it is empty, Escape is for what the field is in.
            .onExitCommand { if text.isEmpty { dismiss() } else { text = "" } }
        }
        .somewhereFieldChrome(size: size, isFocused: isFocused)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}

private struct SomewhereFieldChrome: ViewModifier {
    let size: SomewhereControlSize
    let isFocused: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        content
            .somewhereText(size.textStyle)
            .foregroundStyle(SomewhereColor.text)
            .lineLimit(1)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(shape.fill(SomewhereColor.bg))
            .overlay(
                shape.strokeBorder(isFocused ? SomewhereColor.brand : SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline)
                    .animation(.somewhereQuick, value: isFocused)
            )
    }
}

extension View {
    /// The outline, padding and height every field shares.
    func somewhereFieldChrome(size: SomewhereControlSize, isFocused: Bool) -> some View {
        modifier(SomewhereFieldChrome(size: size, isFocused: isFocused))
    }
}
