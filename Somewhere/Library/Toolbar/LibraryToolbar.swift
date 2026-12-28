import SwiftUI

/// The bar across the top of the sheet, and the filters that are on below it.
struct LibraryToolbar: View {
    @Bindable var model: LibraryModel
    /// Where the toolbar may start when something else takes its left end, such as the window
    /// buttons while the sidebar is hidden. Less than the usual padding changes nothing.
    var leadingInset: CGFloat = 0

    /// Search has been opened where there is only room for its icon.
    @State private var isSearching = false
    @State private var showsFilters = true
    var body: some View {
        let leading = max(leadingInset, LibraryMetrics.contentPadding)
        // Read here: inside the geometry reader it can be out of date after a resize.
        let opensSearch = isSearching || model.query.hasText
        VStack(alignment: .leading, spacing: .zero) {
            GeometryReader { proxy in
                bar(ToolbarFit(width: proxy.size.width - leading + LibraryMetrics.contentPadding), opensSearch: opensSearch)
                    .padding(.leading, leading)
                    .padding(.trailing, LibraryMetrics.contentPadding)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(height: LibraryMetrics.toolbarHeight)
            if showsFilters && !model.hasNoCards {
                FilterBar(model: model)
                    .padding(.horizontal, LibraryMetrics.contentPadding - 7)
                    .padding(.bottom, 9)
            }
            if model.query.hasFilters {
                HStack(alignment: .top, spacing: SomewhereSpacing.s3) {
                    ActiveFilters(model: model).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Clear all") { model.query.clearFilters() }
                        .buttonStyle(.plain).foregroundStyle(LibraryAccent.ink).font(.system(size: 12, weight: .medium))
                        .frame(height: SomewhereControlSize.small.height).fixedSize()
                }
                    .padding(.horizontal, LibraryMetrics.contentPadding)
                    .padding(.bottom, 14)
                    .transition(.somewhereRise(from: .top))
            }
        }
        .padding(.bottom, 1)
        .overlay(alignment: .bottom) { LibraryAccent.line.frame(height: 1) }
        .onChange(of: model.searchFocusRequests) { isSearching = true }
    }

    private func bar(_ fit: ToolbarFit, opensSearch: Bool) -> some View {
        let showsField = fit.searchWidth != nil || opensSearch
        let active = showsFilters || model.query.hasFilters
        return HStack(spacing: 0) {
            if fit.searchWidth != nil || !showsField {
                title
                if !fit.isCompact {
                    FoundCount(model: model)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: 7))
                        .padding(.leading, 10)
                }
                Spacer(minLength: 10)
            }
            if showsField {
                SearchField(model: model, isSearching: $isSearching, compact: fit.isCompact)
                    .frame(width: fit.searchWidth)
            } else {
                Button { isSearching = true } label: {
                    SomewhereIcon(.search2Line, size: 18).frame(width: 34, height: 34)
                }.buttonStyle(.plain).accessibilityLabel("Search")
            }
            Button { showsFilters.toggle() } label: {
                HStack(spacing: 6) {
                    SomewhereIcon(.filter2Line, size: 17)
                    if !fit.isCompact { Text("Filters").font(.system(size: 13, weight: .medium)) }
                    if model.query.hasFilters {
                        Text(model.query.picks.count, format: .number)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white).padding(.horizontal, 5).frame(height: 18)
                            .background(LibraryAccent.accent, in: RoundedRectangle(cornerRadius: 5))
                    }
                }
                .padding(.horizontal, fit.isCompact ? 8 : 11).frame(height: 34)
                .foregroundStyle(active ? LibraryAccent.ink : SomewhereColor.textMuted)
                .background(active ? LibraryAccent.wash : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Filters").accessibilityLabel("Filters")
            .accessibilityAddTraits(showsFilters ? .isSelected : [])
            .disabled(model.hasNoCards)
            .padding(.leading, 12)
            orderMenu.disabled(model.isRanked || model.hasNoCards).padding(.leading, 4)
        }
    }

    private var title: some View {
        let name = model.title(for: model.section)
        return Text(name)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(SomewhereColor.brand)
            .lineLimit(1)
            .minimumScaleFactor(LibraryMetrics.titleScale)
            .truncationMode(.tail)
            .help(name)
            .accessibilityAddTraits(.isHeader)
            .fadesIn(with: name)
    }

    private var orderMenu: some View {
        Menu {
            Picker("Sort", selection: $model.view.order) {
                ForEach(LibraryViewOptions.Order.allCases, id: \.self) { Text($0.name) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            SomewhereIcon(.sortDescendingLine, size: 18).frame(width: 34, height: 34)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel("Sort")
        .help("Sort")
    }
}

/// Compact toolbars drop the labels before collapsing search to its icon.
struct ToolbarFit: Equatable {
    let isCompact: Bool
    let searchWidth: CGFloat?

    init(width: CGFloat) {
        isCompact = width < 600
        searchWidth = width < 410 ? nil : isCompact ? 148 : min(310, max(185, (width * 0.25).rounded()))
    }
}
