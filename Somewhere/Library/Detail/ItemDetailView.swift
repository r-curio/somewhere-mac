import SwiftUI

/// One item opened over the library: the item itself on the left, what is known about it on the right.
/// Moving to another changes what is on the sheet, which stays where it is.
struct ItemDetailView: View {
    let model: LibraryModel
    let item: Item

    var body: some View {
        GeometryReader { proxy in
            let sheetWidth = proxy.size.width - LibraryMetrics.detailInset.width * 2
            ZStack {
                HStack(spacing: .zero) {
                    ItemStage(model: model, item: item)
                        .padding(SomewhereSpacing.s6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    SomewhereColor.border.frame(width: SomewhereStroke.hairline)
                    ItemPanel(model: model, item: item)
                        .frame(width: min(LibraryMetrics.detailPanelWidth, sheetWidth * LibraryMetrics.detailPanelShare))
                }
                // New item, new view: nothing half-typed or still loading carries over.
                .id(item.id)
                .transition(.identity)
                .fadesIn(with: item.id)
                .background(SomewhereColor.bg)
                .clipShape(cardShape)
                // Stops clicks on the sheet from reaching the scrim and closing it.
                .contentShape(Rectangle())
                .onTapGesture {}
                .padding(.horizontal, LibraryMetrics.detailInset.width)
                .padding(.vertical, LibraryMetrics.detailInset.height)
                HStack {
                    step("Previous", icon: .leftLine, offset: -1)
                    Spacer()
                    step("Next", icon: .rightLine, offset: 1)
                }
                .padding(.horizontal, SomewhereSpacing.s4)
            }
        }
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder private func step(_ label: LocalizedStringKey, icon: SomewhereIconName, offset: Int) -> some View {
        if model.neighbour(offset: offset) != nil {
            Button {
                model.showItem(offset: offset)
            } label: {
                SomewhereIcon(icon)
                    .foregroundStyle(SomewhereColor.text)
                    .frame(width: SomewhereSpacing.s7, height: SomewhereSpacing.s7)
                    .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.bg))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.somewhereIconPress)
            .accessibilityLabel(label)
            .transition(.somewhereFade)
        }
    }
}
