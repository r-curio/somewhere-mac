import SwiftUI

/// Icon buttons that belong together, side by side on one rounded ground. On the sheet the ground
/// is white with a hairline; on the window it is a light wash in the theme's colours.
struct SomewhereButtonGroup<Buttons: View>: View {
    var isOnWindow = false
    @ViewBuilder var buttons: Buttons

    @Environment(\.somewhereTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)
        HStack(spacing: SomewhereSpacing.s1 / 2) { buttons }
            .padding(SomewhereSpacing.s1 / 2)
            .background(shape.fill(isOnWindow ? theme.group.color : SomewhereColor.bg))
            .overlay {
                if !isOnWindow { shape.strokeBorder(SomewhereColor.ring, lineWidth: SomewhereStroke.hairline).padding(-SomewhereStroke.hairline) }
            }
            .environment(\.isOnWindow, isOnWindow)
            .accessibilityElement(children: .contain)
    }
}

/// One button in a `SomewhereButtonGroup`.
struct SomewhereGroupButton: View {
    let label: String
    let icon: SomewhereIconName
    let action: () -> Void

    init(_ label: String, icon: SomewhereIconName, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) { SomewhereSwappingIcon(icon) }
            .buttonStyle(SomewhereGroupButtonStyle())
            .accessibilityLabel(label)
            .help(label)
    }
}

/// The look of a button in a group, also worn by menus that open from one.
struct SomewhereGroupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SomewhereGroupButtonBody(configuration: configuration)
    }
}

private struct SomewhereGroupButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isOnWindow) private var isOnWindow
    @Environment(\.somewhereTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        let size = isOnWindow ? SomewhereGroupSize.onWindow : SomewhereGroupSize.onSheet
        configuration.label
            .foregroundStyle(isOnWindow ? theme.onWindowIcon.color : isEnabled ? SomewhereColor.brand : SomewhereColor.iconOff)
            .frame(width: size.width, height: size.height)
            .background(shape.fill(hover))
            .contentShape(shape)
            .opacity(configuration.isPressed || (isOnWindow && !isEnabled) ? SomewhereOpacity.muted : SomewhereOpacity.full)
            .answersPointer(isPressed: configuration.isPressed, isHovered: isHovered, scale: SomewhereMotion.pressedIconScale)
            .onHover { isHovered = $0 }
    }

    private var hover: Color {
        guard isHovered, isEnabled else { return .clear }
        return isOnWindow ? theme.selected.color : SomewhereColor.surface
    }
}

private extension EnvironmentValues {
    @Entry var isOnWindow = false
}
