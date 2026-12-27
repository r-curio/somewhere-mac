import SwiftUI

/// An icon at an icon token size. It takes the colour of the text around it.
struct SomewhereIcon: View {
    let name: SomewhereIconName
    var size: CGFloat = SomewhereIconSize.regular

    init(_ name: SomewhereIconName, size: CGFloat = SomewhereIconSize.regular) {
        self.name = name
        self.size = size
    }

    var body: some View {
        name.image
            .resizable()
            .frame(width: size, height: size)
    }
}

/// An icon that becomes another one where it is, such as a star filling or a tick after copying.
struct SomewhereSwappingIcon: View {
    let name: SomewhereIconName
    var size: CGFloat = SomewhereIconSize.regular

    init(_ name: SomewhereIconName, size: CGFloat = SomewhereIconSize.regular) {
        self.name = name
        self.size = size
    }

    var body: some View {
        ZStack {
            SomewhereIcon(name, size: size)
                .id(name)
                .transition(.somewhereSwap)
        }
    }
}
