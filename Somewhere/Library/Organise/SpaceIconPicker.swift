import SwiftUI

/// Picks a Space's icon and colour. Both show in the sidebar at once, so there is nothing to confirm.
struct SpaceIconPicker: View {
    let space: Space
    let chooseIcon: (SpaceIcon) -> Void
    /// Choosing the colour it already has takes it off.
    let chooseColour: (SpaceColour?) -> Void

    @State private var search = ""
    @State private var hovered: SomewhereIconName?

    var body: some View {
        let icons = SpaceIcon.matching(search)
        VStack(spacing: SomewhereSpacing.s3) {
            SomewhereSearchField(String(localized: "Search icons"), text: $search)
                .onSubmit { if !search.isEmpty, let first = icons.first { chooseIcon(first) } }
            HStack(spacing: .zero) {
                ForEach(SpaceColour.allCases, id: \.self) { colour in
                    if colour != SpaceColour.allCases.first { Spacer(minLength: .zero) }
                    colourButton(colour)
                }
            }
            .padding(.horizontal, SomewhereSpacing.s1)
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(LibraryMetrics.iconCell), spacing: .zero), count: LibraryMetrics.iconColumns),
                alignment: .leading, spacing: .zero
            ) {
                ForEach(icons) { iconButton($0) }
            }
            // Keeps its size while searching, so the picker doesn't jump about.
            .frame(height: LibraryMetrics.iconCell * CGFloat(LibraryMetrics.iconRows), alignment: .top)
            .overlay {
                if icons.isEmpty {
                    Text("No icons found").somewhereText(.sm).foregroundStyle(SomewhereColor.textMuted)
                }
            }
        }
        .frame(width: LibraryMetrics.iconPickerWidth)
        .padding(SomewhereSpacing.s3)
        .background(SomewhereColor.bg)
        // The popover's frame and arrow follow the window, which is dark in most themes.
        .preferredColorScheme(.light)
    }

    private func colourButton(_ colour: SpaceColour) -> some View {
        let isChosen = space.shownColour == colour
        return Button { chooseColour(isChosen ? nil : colour) } label: {
            Circle().fill(SomewhereTheme.daylight.space(colour).color)
                .frame(width: SomewhereIconSize.regular, height: SomewhereIconSize.regular)
                .frame(width: SomewhereControlSize.small.height, height: SomewhereControlSize.small.height)
                .overlay { if isChosen { Circle().stroke(SomewhereColor.brand, lineWidth: SomewhereStroke.ring).transition(.somewhereGrow()) } }
                .contentShape(Circle())
        }
        .buttonStyle(.somewhereIconPress)
        .accessibilityLabel(colour.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(colour.name)
    }

    private func iconButton(_ choice: SpaceIcon) -> some View {
        let isChosen = space.shownIcon == choice.icon
        let isHovered = hovered == choice.icon
        return Button { chooseIcon(choice) } label: {
            SomewhereIcon(choice.icon == SpaceIcon.standard ? .folderLine : choice.icon)
                .foregroundStyle(isChosen ? space.shownColour.map { SomewhereTheme.pastel($0).color } ?? SomewhereColor.onDark : SomewhereColor.textMuted)
                .frame(width: LibraryMetrics.iconCell, height: LibraryMetrics.iconCell)
                .background {
                    if isChosen {
                        RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.brand)
                            .transition(.somewhereGrow())
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.surface)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.somewhereIconPress)
        .onHover { hovered = $0 ? choice.icon : hovered == choice.icon ? nil : hovered }
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(choice.name)
    }
}
