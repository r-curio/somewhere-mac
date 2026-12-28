import SwiftUI

/// Marks a card as selected: an indigo ring, and a check once there is more than one.
struct SelectionMarks: ViewModifier {
    let isSelected: Bool
    let showsCheck: Bool
    /// On words the check sits over the corner, so it doesn't hide the first one.
    let isOnText: Bool

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .onHover { isHovered = $0 }
            .overlay {
                if isSelected || isHovered {
                    // Just outside the card, so a hairline of white keeps it off dark pictures.
                    RoundedRectangle(cornerRadius: SomewhereRadius.md + SomewhereSpacing.s1, style: .continuous)
                        .strokeBorder(isSelected ? LibraryAccent.accent : SomewhereColor.textMuted, lineWidth: isSelected ? 2 : 1)
                        .padding(isSelected ? -4 : -3)
                        .allowsHitTesting(false)
                        // Quick, as the arrow keys move it from card to card.
                        .transition(.opacity.animation(.somewherePress))
                }
            }
            .overlay(alignment: .topLeading) {
                if isSelected, showsCheck {
                    SomewhereIcon(.checkLine, size: SomewhereIconSize.small)
                        .foregroundStyle(SomewhereColor.onDark)
                        .frame(width: SomewhereSpacing.s5, height: SomewhereSpacing.s5)
                        .background(Circle().fill(LibraryAccent.accent))
                        .background(Circle().fill(SomewhereColor.bg).padding(-SomewhereStroke.ring))
                        .padding(isOnText ? -SomewhereSpacing.s2 : SomewhereSpacing.s3)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.somewhereSwap)
                }
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
