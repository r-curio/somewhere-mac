import SwiftUI

/// Somewhere's button. Secondary buttons have a hairline `borderStrong` outline; the theme's
/// `fill` is kept for the one primary action on screen.
struct SomewhereButtonStyle: ButtonStyle {
    enum Prominence: Sendable, CaseIterable {
        case primary, secondary
    }

    var prominence: Prominence = .secondary
    var size: SomewhereControlSize = .regular

    func makeBody(configuration: Configuration) -> some View {
        SomewhereButtonBody(configuration: configuration, prominence: prominence, size: size)
    }
}

private struct SomewhereButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominence: SomewhereButtonStyle.Prominence
    let size: SomewhereControlSize

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.somewhereTheme) private var theme
    @Environment(\.fadesWhenDisabled) private var fadesWhenDisabled
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        configuration.label
            .labelStyle(SomewhereButtonLabelStyle(iconSize: size.iconSize))
            .somewhereText(size.textStyle.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(shape.fill(fill))
            .overlay {
                if prominence == .secondary {
                    shape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline)
                }
            }
            .contentShape(shape)
            .opacity((isEnabled || !fadesWhenDisabled) && !configuration.isPressed ? SomewhereOpacity.full : SomewhereOpacity.muted)
            .answersPointer(isPressed: configuration.isPressed, isHovered: isHovered)
            .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        prominence == .primary ? SomewhereColor.onDark : SomewhereColor.text
    }

    private var fill: Color {
        switch prominence {
        case .primary: theme.fill.color.opacity(isHovered && isEnabled ? SomewhereOpacity.hovered : SomewhereOpacity.full)
        case .secondary: isHovered && isEnabled ? SomewhereColor.surface : .clear
        }
    }
}

/// Icon then title, `spacing-2` apart, with the icon at the control's icon size.
struct SomewhereButtonLabelStyle: LabelStyle {
    var iconSize: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: SomewhereSpacing.s2) {
            configuration.icon
                .font(.system(size: iconSize, weight: .regular))
                .imageScale(.medium)
                .frame(width: iconSize, height: iconSize)
            configuration.title
        }
    }
}

extension EnvironmentValues {
    /// Off inside something that is already faded as a whole, so its buttons don't fade twice.
    @Entry var fadesWhenDisabled = true
}

extension ButtonStyle where Self == SomewhereButtonStyle {
    static func somewhere(_ prominence: SomewhereButtonStyle.Prominence = .secondary, size: SomewhereControlSize = .regular) -> SomewhereButtonStyle {
        SomewhereButtonStyle(prominence: prominence, size: size)
    }
}
