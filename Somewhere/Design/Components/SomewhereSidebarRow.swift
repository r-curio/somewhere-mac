import SwiftUI

/// A row in the library sidebar: a fixed icon slot, the title, and an optional count. It sits on
/// the window and takes its colours from the theme, unless `isOnSheet`.
/// The vermilion bookmark appears only when the row holds unsorted items (Unsorted).
struct SomewhereSidebarRow: View {
    enum Leading: Sendable, Equatable {
        /// An icon, drawn in the same colour as the title.
        case icon(SomewhereIconName)
        /// A short glyph such as "#" for tags, drawn muted.
        case glyph(String)
        case none
    }

    let title: String
    var leading: Leading = .none
    /// A Space's own colour. Otherwise icons take the theme's.
    var iconColour: Color?
    var count: Int?
    var showsUnsortedMark = false
    var isSelected = false
    /// Something is being dragged over the row and will be saved into it when dropped.
    var isDropTarget = false
    var size: SomewhereControlSize = .regular
    /// A Space inside another: shorter, with a smaller icon.
    var isNested = false
    /// After the title of a Space that holds others: whether they are showing.
    var isExpanded: Bool?
    /// In a list on the sheet, such as tag suggestions, rather than in the sidebar.
    var isOnSheet = false
    /// An action rather than a place ("New Space"), so it stays in the background.
    var isQuiet = false
    /// The single key that does the same as clicking or dropping here, while it applies.
    var keyHint: String?

    @Environment(\.somewhereTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        HStack(spacing: isNested ? SomewhereRowSpacing.nestedGap : SomewhereRowSpacing.gap) {
            leadingView
                .frame(width: iconSize, height: iconSize)
                .anchorPreference(key: SomewhereSidebarRowParts.self, value: .bounds) { [.icon: $0] }
            HStack(spacing: SomewhereSpacing.s1 + SomewhereStroke.ring) {
                Text(title)
                    .somewhereText(textStyle)
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                if let isExpanded {
                    SomewhereIcon(isExpanded ? .downLine : .rightLine, size: SomewhereIconSize.small)
                        .foregroundStyle(muted)
                        .anchorPreference(key: SomewhereSidebarRowParts.self, value: .bounds) { [.chevron: $0] }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsUnsortedMark || count != nil {
                HStack(spacing: SomewhereSpacing.s2) {
                    if showsUnsortedMark {
                        BookmarkMark()
                            .fill((isHighlighted || isHovered ? theme.unsortedOnWash : theme.unsorted).color)
                            .frame(width: SomewhereIconSize.bookmark.width, height: SomewhereIconSize.bookmark.height)
                            .accessibilityHidden(true)
                    }
                    if let count {
                        Text(count, format: .number)
                            .somewhereText(textStyle)
                            .monospacedDigit()
                            .foregroundStyle(showsUnsortedMark ? primary : muted)
                    }
                }
                .fixedSize()
            }
            if let keyHint {
                Text(keyHint)
                    .somewhereText(.key)
                    .monospacedDigit()
                    .foregroundStyle(primary)
                    .modifier(KeyCap())
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, SomewhereRowSpacing.leading)
        .padding(.trailing, SomewhereRowSpacing.trailing)
        .frame(height: height)
        .background(shape.fill(background))
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var height: CGFloat { isNested ? SomewhereControlSize.small.height : size.height }
    private var iconSize: CGFloat { isNested ? SomewhereIconSize.nested : size.iconSize }
    private var titleColor: Color { isQuiet ? muted : primary }
    private var primary: Color { isOnSheet ? SomewhereColor.text : theme.onWindow.color }
    /// Muted text is too faint on the highlight in Denim and Aizome, so there it is full strength.
    private var muted: Color { isOnSheet ? SomewhereColor.textMuted : (isHighlighted ? theme.onWindow : theme.onWindowMuted).color }
    private var isHighlighted: Bool { isSelected || isDropTarget }

    private var textStyle: SomewhereTextStyle {
        size.textStyle.weight(isSelected ? .medium : .regular)
    }

    private var background: Color {
        if isOnSheet { return isHighlighted || isHovered ? SomewhereColor.surface : .clear }
        if isHighlighted { return theme.selected.color }
        return isHovered ? theme.wash.color : .clear
    }

    @ViewBuilder private var leadingView: some View {
        switch leading {
        case .icon(let name):
            SomewhereIcon(name, size: iconSize)
                .foregroundStyle(iconColour ?? (isQuiet ? muted : isOnSheet ? SomewhereColor.brand : theme.onWindowIcon.color))
        case .glyph(let glyph):
            Text(glyph)
                .somewhereText(size.textStyle)
                .foregroundStyle(muted)
        case .none:
            Color.clear
        }
    }
}

/// Where a row drew the parts that do something of their own, so buttons can sit over them.
struct SomewhereSidebarRowParts: PreferenceKey {
    enum Part: Hashable, Sendable { case icon, chevron }

    static let defaultValue: [Part: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Part: Anchor<CGRect>], nextValue: () -> [Part: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Wisp's bookmark, small enough to sit beside a count. Drawn on a 10 by 15 grid.
private struct BookmarkMark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 1.2, y: 0))
            path.addLine(to: CGPoint(x: 8.8, y: 0))
            path.addQuadCurve(to: CGPoint(x: 10, y: 1.2), control: CGPoint(x: 10, y: 0))
            path.addLine(to: CGPoint(x: 10, y: 14.4))
            path.addQuadCurve(to: CGPoint(x: 9.5, y: 14.6), control: CGPoint(x: 10, y: 15))
            path.addLine(to: CGPoint(x: 5, y: 10.8))
            path.addLine(to: CGPoint(x: 0.5, y: 14.6))
            path.addQuadCurve(to: CGPoint(x: 0, y: 14.4), control: CGPoint(x: 0, y: 15))
            path.addLine(to: CGPoint(x: 0, y: 1.2))
            path.addQuadCurve(to: CGPoint(x: 1.2, y: 0), control: CGPoint(x: 0, y: 0))
            path.closeSubpath()
        }
        .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 10, y: rect.height / 15))
    }
}

/// Frames a single key, so "2" on a Space reads as a key to press and not as a count.
private struct KeyCap: ViewModifier {
    @Environment(\.somewhereTheme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(width: SomewhereIconSize.regular, height: SomewhereIconSize.regular)
            .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(theme.group.color))
    }
}
