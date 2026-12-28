import SwiftUI

/// Every tag with how many saves have it, most used first, in the grid's own columns.
struct TagList: View {
    let model: LibraryModel

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - LibraryMetrics.contentPadding * 2
            let layout = MasonryLayout.tags(width: width)
            ScrollViewReader { scroll in
                LibraryScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: layout.spacing), count: layout.columnCount),
                        spacing: LibraryMetrics.rowGap
                    ) {
                        ForEach(model.tagCounts, id: \.name) { tag in
                            Button {
                                endTextEditing()
                                model.section = .tag(tag.name)
                            } label: {
                                SomewhereSidebarRow(
                                    title: tag.name, leading: .icon(.hashtagLine), count: tag.count,
                                    isDropTarget: model.highlightedTag == tag.name, isOnSheet: true
                                )
                            }
                            .buttonStyle(.somewherePress)
                            .transition(.somewhereGrow())
                            .accessibilityAddTraits(model.highlightedTag == tag.name ? .isSelected : [])
                        }
                    }
                    .animatesLayout(with: model.tagCounts.map(\.name))
                    .padding(LibraryMetrics.contentPadding)
                }
                .onChange(of: model.highlightedTag) {
                    if let tag = model.highlightedTag { scroll.scrollTo(tag) }
                }
            }
            .onChange(of: width, initial: true) { model.gridWidth = width }
        }
    }
}
