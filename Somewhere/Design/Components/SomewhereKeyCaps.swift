import SwiftUI

/// The keys of a shortcut, one cap each.
struct SomewhereKeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .somewhereText(.sm)
                    .foregroundStyle(SomewhereColor.brand)
                    // Wider for keys with a name, such as Space.
                    .padding(.horizontal, key.count > 1 ? SomewhereSpacing.s2 : .zero)
                    .frame(minWidth: SomewhereKeyCapSize.side, minHeight: SomewhereKeyCapSize.side)
                    .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.surface))
            }
        }
        .fixedSize()
    }
}
