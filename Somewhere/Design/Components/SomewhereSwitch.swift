import SwiftUI

/// A switch on the sheet, filled with the theme's colour while it is on.
struct SomewhereSwitch: View {
    let label: String
    @Binding var isOn: Bool

    init(_ label: String, isOn: Binding<Bool>) {
        self.label = label
        _isOn = isOn
    }

    @Environment(\.somewhereTheme) private var theme

    var body: some View {
        Button { isOn.toggle() } label: {
            Circle()
                .fill(SomewhereColor.onDark)
                .frame(width: SomewhereSwitchSize.knob, height: SomewhereSwitchSize.knob)
                .padding(SomewhereSpacing.s1 / 2)
                .frame(width: SomewhereSwitchSize.track.width, height: SomewhereSwitchSize.track.height, alignment: isOn ? .trailing : .leading)
                .animatesLayout(.somewhereQuick, with: isOn)
                .background(Capsule().fill(isOn ? theme.fill.color : SomewhereColor.borderStrong).animation(.somewhereQuick, value: isOn))
                .contentShape(Capsule())
        }
        .buttonStyle(SwitchButtonStyle())
        // Read out as the switch it looks like, with its state.
        .accessibilityRepresentation { Toggle(label, isOn: $isOn).toggleStyle(.switch).labelsHidden().accessibilityLabel(label) }
    }
}

/// Plain buttons fade when they are off. Whatever holds the switch does that already.
private struct SwitchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
