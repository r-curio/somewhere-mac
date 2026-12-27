import SwiftUI

/// The themes as small windows. Click one, or move with the arrow keys and press Return or Space.
struct ThemePicker: View {
    @Binding var selection: SomewhereTheme
    let navigation: SettingsNavigation

    @FocusState private var focused: SomewhereTheme?
    /// The theme picked with the pointer, which needs no keyboard outline until a key is pressed.
    @State private var clicked: SomewhereTheme?
    @State private var columns = SomewhereTheme.allCases.count

    var body: some View {
        ThemeColumns { ForEach(SomewhereTheme.allCases, id: \.self, content: option) }
        .onGeometryChange(for: Int.self) { Self.columns(in: $0.size.width) } action: { columns = $0 }
        .onChange(of: focused) {
            if focused != clicked { clicked = nil }
            navigation.pageKeys = focused == nil ? nil : { press($0) }
            // In a small window the theme can be out of view.
            if clicked == nil { navigation.revealed = focused?.rawValue }
        }
        .onDisappear { navigation.pageKeys = nil }
        .padding(SettingsMetrics.rowPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Setting.theme.title)
    }

    private func option(_ theme: SomewhereTheme) -> some View {
        let isSelected = theme == selection
        return Button {
            clicked = theme
            focused = theme
            selection = theme
        } label: {
            VStack(spacing: SomewhereSpacing.s2 + SomewhereSpacing.s1 / 2) {
                ThemePreview(theme: theme)
                    .overlay {
                        if isSelected {
                            // Not the window's own colour, as Blush's is too pale to see on white.
                            RoundedRectangle(cornerRadius: SomewhereRadius.sm + Self.ringReach, style: .continuous)
                                .strokeBorder(theme.fill.color, lineWidth: SomewhereStroke.ring)
                                .padding(-Self.ringReach)
                                .transition(.somewhereGrow())
                        }
                    }
                Text(theme.name)
                    .somewhereText(.sm.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(SomewhereColor.text)
                    .lineLimit(1)
                    .frame(height: SomewhereLeading.sm)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.somewherePress)
        .overlay {
            if focused == theme, clicked != theme {
                RoundedRectangle(cornerRadius: SomewhereRadius.sm + SomewhereSpacing.s2, style: .continuous)
                    .strokeBorder(SomewhereColor.brand, lineWidth: SomewhereStroke.hairline)
                    .padding(-SomewhereSpacing.s2)
            }
        }
        .id(theme.rawValue)
        // Buttons only take the keyboard when macOS is set to allow it. This one always does.
        .focusable()
        .focusEffectDisabled()
        .focused($focused, equals: theme)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selection = theme }
    }

    private func press(_ key: LibraryKey) -> Bool {
        guard let theme = focused else { return false }
        clicked = nil
        switch key {
        case .enter, .space: selection = theme
        case .left, .right, .up, .down:
            guard let next = Self.theme(from: theme, toward: key, columns: columns) else {
                // Up and down go on to the page, which may need to scroll.
                return key == .left || key == .right
            }
            focused = next
        default: return false
        }
        return true
    }

    /// How far the ring around the chosen window sits outside it.
    private static let ringReach = SomewhereStroke.ring * 2

    /// All five side by side, or three to a row where the names would not fit.
    nonisolated static func columns(in width: CGFloat) -> Int {
        let count = CGFloat(SomewhereTheme.allCases.count)
        return width >= count * SomewhereSpacing.s9 + (count - 1) * SomewhereSpacing.s4 ? SomewhereTheme.allCases.count : 3
    }

    /// The theme an arrow key moves to, or `nil` at the edge.
    nonisolated static func theme(from theme: SomewhereTheme, toward key: LibraryKey, columns: Int) -> SomewhereTheme? {
        let all = SomewhereTheme.allCases
        let step = switch key {
        case .left: -1
        case .right: 1
        case .up: -columns
        case .down: columns
        default: 0
        }
        guard step != 0, let index = all.firstIndex(of: theme), all.indices.contains(index + step) else { return nil }
        return all[index + step]
    }
}

/// Equal columns, five or three. Rows in a `Grid` would be rebuilt when the number of columns
/// changes, and the focused theme would lose the keyboard.
private struct ThemeColumns: Layout {
    private let gap = SomewhereSpacing.s4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let rows = rows(of: subviews, in: width)
        return CGSize(width: width, height: rows.map(\.height).reduce(0, +) + gap * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cell = cell(in: bounds.width)
        var y = bounds.minY
        for row in rows(of: subviews, in: bounds.width) {
            for (column, view) in row.views.enumerated() {
                view.place(at: CGPoint(x: bounds.minX + (cell + gap) * CGFloat(column), y: y), proposal: ProposedViewSize(width: cell, height: row.height))
            }
            y += row.height + gap
        }
    }

    private func cell(in width: CGFloat) -> CGFloat {
        let columns = CGFloat(ThemePicker.columns(in: width))
        return max((width - gap * (columns - 1)) / columns, 0)
    }

    private func rows(of subviews: Subviews, in width: CGFloat) -> [(views: Subviews, height: CGFloat)] {
        let columns = ThemePicker.columns(in: width)
        let cell = cell(in: width)
        return stride(from: 0, to: subviews.count, by: columns).map { start in
            let views = subviews[start..<min(start + columns, subviews.count)]
            return (views, views.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0)
        }
    }
}

/// Somewhere's window in a theme, with a few saves on the sheet.
private struct ThemePreview: View {
    let theme: SomewhereTheme

    var body: some View {
        HStack(alignment: .top, spacing: SomewhereSpacing.s1) {
            column([(0xE6DFC8, 34), (0xDAE1EC, 40)])
            column([(0xA5502D, 20), (0x3C5B48, 30), (0xE6C9CF, 24)])
        }
        .padding(SomewhereSpacing.s1 * 1.5)
        // The last save runs off the bottom of the sheet, as in the real grid.
        .frame(minHeight: .zero, maxHeight: .infinity, alignment: .top)
        .background(SomewhereColor.sheet)
        .clipShape(RoundedRectangle(cornerRadius: SomewhereSpacing.s1, style: .continuous))
        .padding(.vertical, SomewhereSpacing.s1)
        .padding(.leading, SomewhereSpacing.s6)
        .padding(.trailing, SomewhereSpacing.s1)
        .frame(height: SomewhereSpacing.s9 + SomewhereSpacing.s4)
        .background(theme.window.color)
        .clipShape(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous))
    }

    /// The colours and heights of the saves drawn in Paper.
    private func column(_ saves: [(colour: UInt32, height: CGFloat)]) -> some View {
        VStack(spacing: SomewhereSpacing.s1) {
            ForEach(saves, id: \.colour) { save in
                RoundedRectangle(cornerRadius: SomewhereSpacing.s1 / 2, style: .continuous)
                    .fill(Color(nsColor: NSColor(rgb: save.colour)))
                    .frame(height: save.height)
            }
        }
    }
}
