import SwiftUI

/// A square button holding one icon. Its accessibility label is required, because the
/// icon carries no visible text.
struct SomewhereIconButton: View {
    let icon: SomewhereIconName
    let label: String
    var size: SomewhereControlSize = .regular
    let action: () -> Void

    init(_ label: String, icon: SomewhereIconName, size: SomewhereControlSize = .regular, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SomewhereIcon(icon, size: size.iconSize)
        }
        .buttonStyle(SomewhereIconButtonStyle(size: size))
        .accessibilityLabel(label)
        .help(label)
    }
}

struct SomewhereIconButtonStyle: ButtonStyle {
    var size: SomewhereControlSize = .regular

    func makeBody(configuration: Configuration) -> some View {
        SomewhereIconButtonBody(configuration: configuration, size: size)
    }
}

private struct SomewhereIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: SomewhereControlSize

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        configuration.label
            .foregroundStyle(SomewhereColor.text)
            .frame(width: size.height, height: size.height)
            .background(shape.fill(isHovered && isEnabled ? SomewhereColor.surface : .clear))
            .overlay(shape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline))
            .contentShape(shape)
            .opacity(isEnabled && !configuration.isPressed ? 1 : SomewhereOpacity.muted)
            .onHover { isHovered = $0 }
    }
}
