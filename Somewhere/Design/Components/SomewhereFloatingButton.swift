import SwiftUI

/// A round white button that floats over the content of a sheet, with a soft shadow in place of a bar.
/// Give it views instead of an action and it opens them as a menu.
struct SomewhereFloatingButton<Choices: View>: View {
    let label: String
    let icon: SomewhereIconName
    /// Shown on hover instead of the label, such as the address a link goes to.
    let help: String?
    /// What it has just done, such as "Copied", in a small label above it.
    let done: String?
    /// `.topLeading` for a button at the left edge of its sheet, which would cut a centred label off.
    let doneAlignment: Alignment
    private let action: (() -> Void)?
    private let choices: Choices

    @State private var isHovered = false

    init(
        _ label: String, icon: SomewhereIconName, help: String? = nil, done: String? = nil, doneAlignment: Alignment = .top,
        @ViewBuilder choices: () -> Choices
    ) {
        self.init(label, icon: icon, help: help, done: done, doneAlignment: doneAlignment, action: nil, choices: choices())
    }

    private init(
        _ label: String, icon: SomewhereIconName, help: String?, done: String?, doneAlignment: Alignment,
        action: (() -> Void)?, choices: Choices
    ) {
        self.label = label
        self.icon = icon
        self.help = help
        self.done = done
        self.doneAlignment = doneAlignment
        self.action = action
        self.choices = choices
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) { circle }
            } else {
                Menu { choices } label: { circle }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .fixedSize()
            }
        }
        .buttonStyle(.somewhereIconPress)
        .answersPointer(isHovered: isHovered)
        .overlay(alignment: doneAlignment) {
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
                    .transition(.somewhereGrow(from: doneAlignment == .topLeading ? .bottomLeading : .bottom))
                    // An offset, since a transition drops an alignment guide set inside it.
                    .offset(y: -(SomewhereSpacing.s5 + SomewhereSpacing.s2))
            }
        }
        .onHover { isHovered = $0 }
        .accessibilityLabel(label)
        .help(help ?? label)
    }

    private var circle: some View {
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
}

extension SomewhereFloatingButton where Choices == EmptyView {
    init(
        _ label: String, icon: SomewhereIconName, help: String? = nil, done: String? = nil, doneAlignment: Alignment = .top,
        action: @escaping () -> Void
    ) {
        self.init(label, icon: icon, help: help, done: done, doneAlignment: doneAlignment, action: action, choices: EmptyView())
    }
}
