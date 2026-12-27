import SwiftUI

/// Beside the grid while one save is selected: what is known about it, or the saves like it.
/// The grid stays in view, so the rest of the place is never out of sight.
struct ItemInspector: View {
    let model: LibraryModel
    let item: Item

    var body: some View {
        VStack(spacing: .zero) {
            header
            SomewhereColor.border.frame(height: SomewhereStroke.hairline)
            switch model.inspectorTab {
            case .info:
                ItemPanel(model: model, item: item, isInspector: true)
            case .similar:
                SimilarSavesView(model: model, item: item)
            }
        }
        // New save, new view: nothing half-typed or scrolled carries over.
        .id(item.id)
        .frame(width: LibraryMetrics.inspectorWidth)
        .frame(maxHeight: .infinity)
        .background(SomewhereColor.bg)
        .clipShape(RoundedRectangle(cornerRadius: SomewhereRadius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    private var header: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            InspectorTabs(selection: Binding { model.inspectorTab } set: { model.inspectorTab = $0 })
            Spacer(minLength: SomewhereSpacing.s2)
            if !item.isTrashed {
                SomewhereIconButton(
                    item.isFavorite ? String(localized: "Remove from Favorites") : String(localized: "Add to Favorites"),
                    icon: item.isFavorite ? .starFill : .starLine
                ) { model.toggleFavorites([item.id]) }
            }
            Menu {
                ItemFileActions(model: model, item: item)
            } label: {
                SomewhereIcon(.more1Line)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(SomewhereIconButtonStyle())
            .fixedSize()
            .accessibilityLabel("More")
            SomewhereIconButton(String(localized: "Close"), icon: .closeLine) { model.closeInspector() }
        }
        .padding(.leading, SomewhereSpacing.s5)
        .padding(.trailing, SomewhereSpacing.s3)
        .frame(height: LibraryMetrics.toolbarHeight)
    }
}

/// Info and Similar: serif words, with a line under the one showing that sits on the edge below.
private struct InspectorTabs: View {
    @Binding var selection: InspectorTab

    var body: some View {
        HStack(spacing: LibraryMetrics.inspectorTabGap) {
            tab("Info", .info)
            tab("Similar", .similar)
        }
        .frame(maxHeight: .infinity)
    }

    private func tab(_ title: LocalizedStringKey, _ tab: InspectorTab) -> some View {
        let isOn = selection == tab
        return Button { selection = tab } label: {
            Text(title)
                .font(SomewhereFonts.font(size: LibraryMetrics.inspectorTabSize, weight: .medium))
                .foregroundStyle(isOn ? SomewhereColor.brand : SomewhereColor.textMuted)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(isOn ? SomewhereColor.brand : .clear)
                        .frame(height: LibraryMetrics.inspectorUnderline)
                        // Onto the hairline under the header.
                        .offset(y: SomewhereStroke.hairline)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// The saves like the inspected one, in two columns, with chips to show only some kinds.
private struct SimilarSavesView: View {
    let model: LibraryModel
    let item: Item

    var body: some View {
        let similar = model.similar(to: item)
        let kinds = similar.map(model.similarKind)
        let shown = zip(similar, kinds).filter { model.similarKinds.contains($0.1) }.map(\.0)
        ScrollView {
            VStack(spacing: SomewhereSpacing.s4) {
                if !similar.isEmpty {
                    HStack(spacing: LibraryMetrics.similarChipGap) {
                        ForEach(SimilarKind.allCases, id: \.self) { kind in
                            SimilarKindChip(
                                kind: kind,
                                count: kinds.filter { $0 == kind }.count,
                                isOn: model.similarKinds.contains(kind)
                            ) { model.toggleSimilarKind(kind) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                if shown.isEmpty {
                    Text(similar.isEmpty ? "Nothing like this yet" : "None of these kinds")
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, SomewhereSpacing.s6)
                } else {
                    SimilarColumns(model: model, items: shown)
                }
            }
            .padding(SomewhereSpacing.s5)
        }
        .scrollIndicators(.never)
    }
}

/// A kind of save to show or not. Several can be on at once.
private struct SimilarKindChip: View {
    let kind: SimilarKind
    let count: Int
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: SomewhereSpacing.s1 + 1) {
                Text(kind.title)
                    .somewhereText(SomewhereTextStyle.key.weight(.medium))
                    .foregroundStyle(isOn ? SomewhereColor.surface : SomewhereColor.text)
                Text(count, format: .number)
                    .somewhereText(.xs)
                    .foregroundStyle(isOn ? SomewhereColor.surface.opacity(SomewhereOpacity.muted) : SomewhereColor.textMuted)
            }
            .padding(.horizontal, SomewhereSpacing.s3)
            .frame(height: SomewhereControlSize.small.height)
            .background(Capsule().fill(isOn ? SomewhereColor.brand : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(kind.title), \(count)"))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// Two columns of cards, each card going under the shorter one.
private struct SimilarColumns: View {
    let model: LibraryModel
    let items: [Item]

    var body: some View {
        let spacing = LibraryMetrics.gridSpacing
        let width = (LibraryMetrics.inspectorWidth - SomewhereSpacing.s5 * 2 - spacing) / 2
        let columns = columns(width: width)
        HStack(alignment: .top, spacing: spacing) {
            ForEach(columns.indices, id: \.self) { column in
                LazyVStack(spacing: spacing) {
                    ForEach(columns[column]) { item in
                        ItemCard(item: item, picture: model.picture(for: item), icon: model.icon(for: item), width: width)
                            .contentShape(cardShape)
                            .onTapGesture { model.inspect(item.id) }
                            .help(item.title)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { model.inspect(item.id) }
                    }
                }
                .frame(width: width)
            }
        }
    }

    private func columns(width: CGFloat) -> [[Item]] {
        var columns: [[Item]] = [[], []]
        var heights: [CGFloat] = [0, 0]
        for item in items {
            let content = CardContent(item: item, aspectRatio: model.picture(for: item)?.aspectRatio)
            let shorter = heights[0] <= heights[1] ? 0 : 1
            columns[shorter].append(item)
            heights[shorter] += CardSizing.height(of: content, width: width) + LibraryMetrics.gridSpacing
        }
        return columns
    }
}
