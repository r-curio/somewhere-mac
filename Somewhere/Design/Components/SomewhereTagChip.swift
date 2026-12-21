import SwiftUI

/// A tag value: `surface` fill, the tag name, and a remove cross when it can be removed.
struct SomewhereTagChip: View {
    let name: String
    var size: SomewhereControlSize = .small
    var onRemove: (() -> Void)?

    init(_ name: String, size: SomewhereControlSize = .small, onRemove: (() -> Void)? = nil) {
        self.name = name
        self.size = size
        self.onRemove = onRemove
    }

    var body: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            Text(name)
                .somewhereText(size.textStyle)
                .foregroundStyle(SomewhereColor.text)
                .lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(name)")
            }
        }
        .padding(.leading, size.horizontalPadding)
        // The cross sits closer to the edge than the text, as in the Paper file.
        .padding(.trailing, onRemove == nil ? size.horizontalPadding : size.horizontalPadding - SomewhereSpacing.s1)
        .frame(height: size.height)
        .background(
            RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.surface)
        )
    }
}
