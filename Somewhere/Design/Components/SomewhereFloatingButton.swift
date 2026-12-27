import SwiftUI

/// A round white button that floats over the content of a sheet, with a soft shadow in place of a bar.
struct SomewhereFloatingButton: View {
    let label: String
    let icon: SomewhereIconName
    /// Shown on hover instead of the label, such as the address a link goes to.
    var help: String?
    /// What it has just done, such as "Copied", in a small label above it.
    var done: String?
    let action: () -> Void

    @State private var isHovered = false

    init(_ label: String, icon: SomewhereIconName, help: String? = nil, done: String? = nil, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.help = help
        self.done = done
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SomewhereSwappingIcon(icon)
                .foregroundStyle(SomewhereColor.brand)
                .frame(width: SomewhereFloatingSize.side, height: SomewhereFloatingSize.side)
                .background {
                    Circle()
                        .fill(isHovered ? SomewhereColor.surface : SomewhereColor.bg)
                        .shadow(color: SomewhereColor.floatingShadow, radius: SomewhereFloatingSize.shadowRadius / 2, y: SomewhereFloatingSize.shadowOffset)
                }
                .overlay(Circle().strokeBorder(SomewhereColor.ring, lineWidth: SomewhereStroke.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.somewhereIconPress)
        .answersPointer(isHovered: isHovered)
        .overlay(alignment: .top) {
            if let done {
                Text(done)
                    .somewhereText(SomewhereTextStyle.key.weight(.medium))
                    .foregroundStyle(SomewhereColor.onDark)
                    .padding(.horizontal, SomewhereSpacing.s2)
                    .frame(height: SomewhereSpacing.s5)
                    .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.brand))
                    .fixedSize()
                    .allowsHitTesting(false)
                    // The button's own label stays, and VoiceOver has been told.
                    .accessibilityHidden(true)
                    .transition(.somewhereGrow(from: .bottom))
                    // An offset, since a transition drops an alignment guide set inside it.
                    .offset(y: -(SomewhereSpacing.s5 + SomewhereSpacing.s2))
            }
        }
        .onHover { isHovered = $0 }
        .accessibilityLabel(label)
        .help(help ?? label)
    }
}
