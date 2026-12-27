import SwiftUI

/// A square button holding one icon. Its accessibility label is required, because the
/// icon carries no visible text.
struct SomewhereIconButton: View {
    let icon: SomewhereIconName
    let label: String
    var size: SomewhereControlSize = .regular
    var isOutlined = true
    let action: () -> Void

    init(_ label: String, icon: SomewhereIconName, size: SomewhereControlSize = .regular, isOutlined: Bool = true, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.size = size
        self.isOutlined = isOutlined
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SomewhereSwappingIcon(icon, size: size.iconSize)
        }
        .buttonStyle(SomewhereIconButtonStyle(size: size, isOutlined: isOutlined))
        .accessibilityLabel(label)
        .help(label)
    }
}

struct SomewhereIconButtonStyle: ButtonStyle {
    var size: SomewhereControlSize = .regular
    var isOutlined = true

    func makeBody(configuration: Configuration) -> some View {
        SomewhereIconButtonBody(configuration: configuration, size: size, isOutlined: isOutlined)
    }
}

private struct SomewhereIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: SomewhereControlSize
    let isOutlined: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        configuration.label
            .foregroundStyle(SomewhereColor.text)
            .frame(width: size.height, height: size.height)
            .background(shape.fill(isHovered && isEnabled ? SomewhereColor.surface : .clear))
            .overlay(shape.strokeBorder(isOutlined ? SomewhereColor.borderStrong : .clear, lineWidth: SomewhereStroke.hairline))
            .contentShape(shape)
            .opacity(isEnabled && !configuration.isPressed ? 1 : SomewhereOpacity.muted)
            .answersPointer(isPressed: configuration.isPressed, isHovered: isHovered, scale: SomewhereMotion.pressedIconScale)
            .onHover { isHovered = $0 }
    }
}
