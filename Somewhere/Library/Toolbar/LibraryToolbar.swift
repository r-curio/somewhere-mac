import SwiftUI

/// The bar across the top of the sheet, and the filters that are on below it.
struct LibraryToolbar: View {
    @Bindable var model: LibraryModel
    /// Where the toolbar may start when something else takes its left end, such as the window
    /// buttons while the sidebar is hidden. Less than the usual padding changes nothing.
    var leadingInset: CGFloat = 0

    /// Search has been opened where there is only room for its icon.
    @State private var isSearching = false
    /// There is only room for the search icon, which can't show the number found.
    @State private var foldsSearch = false

    var body: some View {
        let leading = max(leadingInset, LibraryMetrics.contentPadding)
        // Read here: inside the geometry reader it can be out of date after a resize.
        let opensSearch = isSearching || model.query.hasText
        VStack(alignment: .leading, spacing: .zero) {
            GeometryReader { proxy in
                bar(ToolbarFit(width: proxy.size.width - leading - LibraryMetrics.contentPadding), opensSearch: opensSearch)
                    .padding(.leading, leading)
                    .padding(.trailing, LibraryMetrics.contentPadding)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .onGeometryChange(for: Bool.self) { proxy in
                ToolbarFit(width: proxy.size.width - leading - LibraryMetrics.contentPadding).searchWidth == nil
            } action: { foldsSearch = $0 }
            .frame(height: LibraryMetrics.toolbarHeight)
            if LibraryQuery.Filter.allCases.contains(where: model.query.has) {
                HStack(alignment: .top, spacing: SomewhereSpacing.s3) {
                    ActiveFilters(model: model).frame(maxWidth: .infinity, alignment: .leading)
                    if foldsSearch, !opensSearch { FoundCount(model: model).frame(height: SomewhereControlSize.small.height) }
                }
                    .padding(.horizontal, LibraryMetrics.contentPadding)
                    .padding(.bottom, SomewhereSpacing.s3)
            }
        }
        .overlay(alignment: .bottom) { SomewhereColor.ring.frame(height: SomewhereStroke.hairline) }
        .onChange(of: model.searchFocusRequests) { isSearching = true }
    }

    private func bar(_ fit: ToolbarFit, opensSearch: Bool) -> some View {
        let showsField = fit.searchWidth != nil || opensSearch
        return HStack(spacing: LibraryMetrics.toolbarGap) {
            SomewhereButtonGroup {
                SomewhereGroupButton(String(localized: "Back"), icon: .leftLine) {
                    endTextEditing()
                    model.goBack()
                }
                    .disabled(!model.canGoBack)
                SomewhereGroupButton(String(localized: "Forward"), icon: .rightLine) {
                    endTextEditing()
                    model.goForward()
                }
                    .disabled(!model.history.canGoForward)
            }
            // Where there is no room for both, the search field stands in for the title.
            if fit.searchWidth != nil || !showsField { title }
            if fit.showsSlider { slider }
            SomewhereButtonGroup {
                FilterMenu(model: model)
                orderMenu.disabled(model.isRanked)
                layoutMenu
            }
            .disabled(model.hasNoCards)
            if showsField {
                SearchField(model: model, isSearching: $isSearching)
                    .frame(maxWidth: fit.searchWidth ?? .infinity)
            } else {
                SomewhereButtonGroup {
                    SomewhereGroupButton(String(localized: "Search"), icon: .search2Line) { isSearching = true }
                }
            }
        }
    }

    private var title: some View {
        let name = model.title(for: model.section)
        return Text(name)
            .somewhereText(.title)
            .foregroundStyle(SomewhereColor.brand)
            .lineLimit(1)
            .minimumScaleFactor(LibraryMetrics.titleScale)
            .truncationMode(.tail)
            .padding(.leading, SomewhereSpacing.s1)
            // Optical: Mincho sits low beside the icons.
            .padding(.bottom, SomewhereSpacing.s1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(name)
            .accessibilityAddTraits(.isHeader)
    }

    private var slider: some View {
        let size = Binding { model.view.sliderValue } set: { model.setCardSize(LibraryViewOptions.cardSize(at: $0)) }
        return SomewhereSlider(label: String(localized: "Card size"), value: size) { isDragging in
            if isDragging { model.holdPlace() } else { model.releasePlace() }
        }
        .padding(.trailing, SomewhereSpacing.s2)
        .disabled(model.hasNoCards || model.showsList)
    }

    private var orderMenu: some View {
        ToolbarMenu(label: String(localized: "Sort"), icon: .sortDescendingLine) {
            Picker("Sort", selection: $model.view.order) {
                ForEach(LibraryViewOptions.Order.allCases, id: \.self) { Text($0.name) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    private var layoutMenu: some View {
        ToolbarMenu(label: String(localized: "Layout"), icon: model.view.layout.symbol) {
            Picker("Layout", selection: $model.view.layout) {
                ForEach(LibraryViewOptions.Layout.allCases, id: \.self) { Text($0.name) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Bigger cards") { model.resizeCards(.bigger) }
                .keyboardShortcut("+")
                .disabled(model.showsList || model.cardSize(.bigger) == nil)
            Button("Smaller cards") { model.resizeCards(.smaller) }
                .keyboardShortcut("-")
                .disabled(model.showsList || model.cardSize(.smaller) == nil)
        }
    }
}

/// A toolbar button that opens a menu.
struct ToolbarMenu<Content: View>: View {
    let label: String
    let icon: SomewhereIconName
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) { SomewhereIcon(icon) }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(SomewhereGroupButtonStyle())
            .fixedSize()
            .accessibilityLabel(label)
            .help(label)
    }
}

/// What the toolbar has room for. Search narrows first, then the slider moves into the layout
/// menu, then search folds into its icon.
struct ToolbarFit: Equatable {
    let showsSlider: Bool
    /// `nil` when only the icon fits.
    let searchWidth: CGFloat?

    init(width: CGFloat) {
        let gap = LibraryMetrics.toolbarGap
        let withoutSlider = width - Self.groupWidth(2) - Self.groupWidth(3) - LibraryMetrics.minTitleWidth - gap * 3
        let withSlider = withoutSlider - SomewhereSliderSize.width - SomewhereSpacing.s2 - gap
        showsSlider = withSlider >= LibraryMetrics.minSearchWidth
        let room = showsSlider ? withSlider : withoutSlider
        searchWidth = room >= LibraryMetrics.minSearchWidth ? min(room, LibraryMetrics.searchWidth) : nil
    }
    private static func groupWidth(_ buttons: CGFloat) -> CGFloat {
        SomewhereGroupSize.onSheet.width * buttons + LibraryMetrics.rowGap * (buttons + 1)
    }
}
