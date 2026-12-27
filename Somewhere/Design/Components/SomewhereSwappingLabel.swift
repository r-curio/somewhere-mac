import SwiftUI

/// Words on a button that give way to others where they are, such as "Copy text" to "Copied". Both are laid
/// out from the start, so the button is as wide as the wider of them and nothing beside it moves.
struct SomewhereSwappingLabel: View {
    let title: String
    var icon: SomewhereIconName?
    let other: String
    var otherIcon: SomewhereIconName?
    let showsOther: Bool

    var body: some View {
        ZStack {
            words(title, icon).modifier(Swapped(isShown: !showsOther))
            words(other, otherIcon).modifier(Swapped(isShown: showsOther))
        }
        .accessibilityElement()
        .accessibilityLabel(showsOther ? other : title)
    }

    @ViewBuilder private func words(_ words: String, _ icon: SomewhereIconName?) -> some View {
        if let icon { Label(words, icon: icon) } else { Text(words) }
    }
}

private struct Swapped: ViewModifier {
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isShown || reduceMotion ? 1 : SomewhereMotion.arrivalScale)
            .blur(radius: isShown || reduceMotion ? .zero : SomewhereMotion.swapBlur)
            .opacity(isShown ? SomewhereOpacity.full : .zero)
            .animation(.somewhereQuick, value: isShown)
    }
}
