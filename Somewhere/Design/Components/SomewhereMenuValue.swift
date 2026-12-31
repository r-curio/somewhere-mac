import SwiftUI

/// The chosen value of a menu, with an arrow: the label to give a `Menu`.
struct SomewhereMenuValue: View {
    let value: String

    init(_ value: String) {
        self.value = value
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        HStack(spacing: SomewhereSpacing.s2) {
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
