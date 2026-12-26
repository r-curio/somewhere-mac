import SwiftUI

/// The keys of a shortcut, one cap each.
struct SomewhereKeyCaps: View {
    enum Size: Sendable {
        case regular
        /// For a shortcut to try, under a big title.
        case large

        var side: CGFloat { self == .large ? SomewhereKeyCapSize.large : SomewhereKeyCapSize.side }
        var textStyle: SomewhereTextStyle { self == .large ? .lg : .sm }
    }

    let keys: [String]
    var size = Size.regular

    var body: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .somewhereText(size.textStyle)
                    .foregroundStyle(SomewhereColor.brand)
                    // Wider for keys with a name, such as Space.
                    .padding(.horizontal, key.count > 1 ? SomewhereSpacing.s2 : .zero)
                    .frame(minWidth: size.side, minHeight: size.side)
                    .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.surface))
            }
        }
        .fixedSize()
    }
}
