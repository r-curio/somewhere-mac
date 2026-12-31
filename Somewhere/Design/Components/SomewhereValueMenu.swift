import SwiftUI

/// A menu that shows the value it sets, with an arrow.
struct SomewhereValueMenu<Value: Hashable>: View {
    struct Choice {
        let value: Value
        let name: String
    }

    /// What it sets, for VoiceOver.
    let name: String
    let choices: [Choice]
    @Binding var selection: Value
    /// What it says while none of the choices is chosen.
    let placeholder: String

    var body: some View {
        Menu {
            Picker(name, selection: $selection) {
                ForEach(choices, id: \.value) { Text($0.name).tag($0.value) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            label
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(name)
        .accessibilityValue(value)
    }

    private var value: String { choices.first { $0.value == selection }?.name ?? placeholder }

    private var label: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        return HStack(spacing: SomewhereSpacing.s2) {
            Text(value)
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.text)
            SomewhereIcon(.downLine, size: SomewhereIconSize.menuArrow)
                .foregroundStyle(SomewhereColor.textMuted)
        }
        .padding(.leading, SomewhereSpacing.s3)
        .padding(.trailing, SomewhereRowSpacing.leading)
        .frame(height: SomewhereControlSize.regular.height)
        .background(shape.fill(SomewhereColor.bg))
        .overlay { shape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline) }
        .contentShape(shape)
        .fixedSize()
    }
}
