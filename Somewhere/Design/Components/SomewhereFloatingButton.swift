import SwiftUI

/// A round white button that floats over the content of a sheet, with a soft shadow in place of a bar.
struct SomewhereFloatingButton: View {
    let label: String
    let icon: SomewhereIconName
    /// Shown on hover instead of the label, such as the address a link goes to.
    var help: String?
    let action: () -> Void

    @State private var isHovered = false

    init(_ label: String, icon: SomewhereIconName, help: String? = nil, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.help = help
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SomewhereIcon(icon)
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
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(label)
        .help(help ?? label)
    }
}
