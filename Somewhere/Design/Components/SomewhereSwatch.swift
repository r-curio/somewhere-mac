import SwiftUI

/// A small square of a saved or chosen colour. The hairline keeps white visible on white.
struct SomewhereSwatch: View {
    let colour: Color
    var size: CGFloat = SomewhereIconSize.regular

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(SomewhereRadius.sm, size / 4), style: .continuous)
        shape
            .fill(colour)
            .overlay(shape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline).blendMode(.multiply))
            .frame(width: size, height: size)
    }
}
