import SwiftUI

/// A filter that is on. Clicking it takes it off.
struct SomewhereFilterChip<Icon: View>: View {
    let name: String
    let remove: () -> Void
    let icon: Icon

    init(_ name: String, remove: @escaping () -> Void, @ViewBuilder icon: () -> Icon) {
        self.name = name
        self.remove = remove
        self.icon = icon()
    }

    @State private var isHovered = false

    var body: some View {
        let size = SomewhereControlSize.small
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        Button(action: remove) {
            HStack(spacing: SomewhereSpacing.s1 + SomewhereStroke.hairline) {
                icon
                Text(name)
                    .somewhereText(.xs.weight(.semibold))
                    .lineLimit(1)
                SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                    .foregroundStyle(isHovered ? SomewhereColor.text : LibraryAccent.ink)
            }
            .foregroundStyle(LibraryAccent.ink)
            .padding(.horizontal, SomewhereSpacing.s2)
            .frame(maxWidth: SomewhereSpacing.s9 * 2.5)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: size.height)
            .background(shape.fill(LibraryAccent.wash))
            .contentShape(shape)
        }
        .buttonStyle(.somewherePress)
        .answersPointer(isHovered: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Remove \(name)")
        .help("Remove")
    }
}
