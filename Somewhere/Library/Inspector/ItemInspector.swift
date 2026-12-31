import SwiftUI

/// Beside the grid while one save is selected: what is known about it, or the saves like it.
/// The grid stays in view, so the rest of the place is never out of sight.
struct ItemInspector: View {
    let model: LibraryModel
    let item: Item
    let width: CGFloat
    @State private var panelHeight: CGFloat = 840
    @AppStorage(SimilarSaves.settingKey) private var hasSimilar = true

    private var tab: InspectorTab { hasSimilar ? model.inspectorTab : .info }

    var body: some View {
        VStack(spacing: .zero) {
            header
            Group {
                switch tab {
                case .info:
                    InspectorInfo(model: model, item: item, width: width - 41, panelHeight: panelHeight)
                case .similar:
                    // New save, new view: nothing scrolled carries over.
                    SimilarSavesView(model: model, item: item, contentWidth: width - 41)
                        .id(item.id)
                        .transition(.identity)
                }
            }
            .transition(.identity)
            .fadesIn(with: Shown(item: item.id, tab: tab))
        }
        .padding(.leading, 1)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
        .background(SomewhereColor.bg)
        .overlay(alignment: .leading) { LibraryAccent.line.frame(width: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    private struct Shown: Equatable {
        let item: UUID
        let tab: InspectorTab
    }

    private var header: some View {
        HStack(spacing: SomewhereSpacing.s1) {
            InspectorTabs(selection: Binding { tab } set: { model.inspectorTab = $0 }, hasSimilar: hasSimilar)
            Spacer(minLength: SomewhereSpacing.s2)
            SomewhereIconButton(String(localized: "Close"), icon: .closeLine, isOutlined: false) { model.closeInspector() }
        }
        .padding(.leading, 16)
        .padding(.trailing, SomewhereSpacing.s3)
        .frame(height: panelHeight <= 710 ? 56 : 69)
    }
}

/// Info and Similar. The one showing is darker and heavier.
private struct InspectorTabs: View {
    @Binding var selection: InspectorTab
    let hasSimilar: Bool

    var body: some View {
        HStack(spacing: LibraryMetrics.inspectorTabGap) {
            tab("Info", .info)
            if hasSimilar { tab("Similar", .similar) }
        }
        .frame(maxHeight: .infinity)
    }

    private func tab(_ title: LocalizedStringKey, _ tab: InspectorTab) -> some View {
        let isOn = selection == tab
        return Button { selection = tab } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn ? LibraryAccent.ink : SomewhereColor.textMuted)
                .padding(.horizontal, 13).frame(height: 32)
                .background(isOn ? LibraryAccent.wash : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.somewherePress)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// The saves like the inspected one, in two columns, with chips to show only some kinds.
private struct SimilarSavesView: View {
    let model: LibraryModel
    let item: Item
    let contentWidth: CGFloat
    /// `nil` until they have been looked up.
    @State private var similar: [Item]?

    var body: some View {
        LibraryScrollView {
            if let similar { saves(similar) }
        }
        .task(id: model.revision) {
            let found = await model.similar(to: item)
            if !Task.isCancelled { similar = found }
        }
    }

    private func saves(_ similar: [Item]) -> some View {
        let kinds = similar.map(model.similarKind)
        let shown = zip(similar, kinds).filter { model.similarKinds.contains($0.1) }.map(\.0)
        return VStack(spacing: SomewhereSpacing.s4) {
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
                SimilarColumns(model: model, items: shown, contentWidth: contentWidth)
            }
        }
        .animatesLayout(with: model.similarKinds)
        .padding(.horizontal, 20)
        .padding(.top, SomewhereSpacing.s3)
        .padding(.bottom, SomewhereSpacing.s5)
    }
}

/// A kind of save to show or not. Several can be on at once.
private struct SimilarKindChip: View {
    let kind: SimilarKind
    let count: Int
    let isOn: Bool
    let toggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: SomewhereSpacing.s1 + 1) {
                Text(kind.title)
                    .somewhereText(SomewhereTextStyle.key.weight(.medium))
                    .foregroundStyle(isOn ? SomewhereColor.onDark : SomewhereColor.text)
                Text(count, format: .number)
                    .somewhereText(.xs)
                    .foregroundStyle(isOn ? SomewhereColor.onDark.opacity(SomewhereOpacity.muted) : SomewhereColor.textMuted)
            }
            .padding(.horizontal, SomewhereSpacing.s3)
            .frame(height: SomewhereControlSize.small.height)
            .background(Capsule().fill(isOn ? SomewhereColor.brand : isHovered ? SomewhereColor.surface : .clear))
            .contentShape(Capsule())
            .animation(.somewhereQuick, value: isOn)
        }
        .buttonStyle(.somewherePress)
        .answersPointer(isHovered: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityLabel(Text("\(kind.title), \(count)"))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// Two columns of cards, each card going under the shorter one.
private struct SimilarColumns: View {
    let model: LibraryModel
    let items: [Item]
    let contentWidth: CGFloat

    var body: some View {
        let spacing = LibraryMetrics.gridSpacing
        let width = (contentWidth - spacing) / 2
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
                            .transition(.somewhereGrow())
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
