import SwiftUI

/// A row in the library sidebar: a fixed icon slot, the title, and an optional count. It sits on
/// the window and takes its colours from the theme, unless `isOnSheet`.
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
    /// Draws the count at full strength, for items still to be filed (Unsorted).
    var emphasizesCount = false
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


    @HotReload() private var hotReload
    @Environment(\.sidebarFold) private var fold
    @Environment(\.somewhereTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isOnSheet ? SomewhereRadius.sm : SomewhereRowSpacing.libraryRadius, style: .continuous)
        HStack(spacing: isNested ? SomewhereRowSpacing.nestedGap : isOnSheet ? SomewhereRowSpacing.gap : SomewhereRowSpacing.libraryGap) {
            leadingView
                .frame(width: iconSize, height: iconSize)
                .anchorPreference(key: SomewhereSidebarRowParts.self, value: .bounds) { [.icon: $0] }
            HStack(spacing: SomewhereSpacing.s1 + SomewhereStroke.ring) {
                Text(title)
                    .somewhereText(textStyle)
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                if let isExpanded {
                    SomewhereIcon(.rightLine, size: SomewhereIconSize.small)
                        .rotationEffect(isExpanded ? .degrees(SomewhereMotion.chevronTurn) : .zero)
                        .animatesLayout(.somewhereQuick, with: isExpanded)
                        .foregroundStyle(muted)
                        .anchorPreference(key: SomewhereSidebarRowParts.self, value: .bounds) { [.chevron: $0] }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(fold.names)
            if let count {
                Text(count, format: .number)
                    .somewhereText(SomewhereRowSpacing.count)
                    .monospacedDigit()
                    .foregroundStyle(emphasizesCount ? primary : muted)
                    .fixedSize()
                    .contentTransition(.numericText(value: Double(count)))
                    .animatesLayout(with: count)
                    .opacity(fold.names)
            }
            if let keyHint {
                Text(keyHint)
                    .somewhereText(.key)
                    .monospacedDigit()
                    .foregroundStyle(primary)
                    .modifier(KeyCap())
                    .opacity(fold.names)
                    .accessibilityHidden(true)
                    .transition(.somewhereFade)
            }
        }
        .padding(.leading, (isOnSheet ? SomewhereRowSpacing.leading : SomewhereRowSpacing.libraryInset) + fold.iconShift)
        .padding(.trailing, SomewhereRowSpacing.trailing - fold.rowCut)
        .frame(height: height)
        .background(shape.fill(background).animation(.somewherePress, value: background))
        .clipShape(shape)
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .pointingHand(!isOnSheet)
        .accessibilityElement(children: .combine)
        // Said in full, because the folded sidebar shows only the icon.
        .accessibilityLabel(count.map { "\(title), \($0.formatted())" } ?? title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var height: CGFloat {
        if isNested { return SomewhereControlSize.small.height }
        return isOnSheet || size == .small ? size.height : SomewhereRowSpacing.libraryHeight
    }
    private var iconSize: CGFloat { isNested ? SomewhereIconSize.nested : isOnSheet ? size.iconSize : SomewhereRowSpacing.libraryIcon }
    private var titleColor: Color { isQuiet ? muted : primary }
    private var primary: Color { isOnSheet ? SomewhereColor.text : isHighlighted && theme == .daylight ? LibraryAccent.ink : theme.onWindow.color }
    /// Muted text is too faint on the highlight in Denim and Lagoon, so there it is full strength.
    private var muted: Color { isOnSheet ? SomewhereColor.textMuted : (isHighlighted ? theme.onWindow : theme.onWindowMuted).color }
    private var isHighlighted: Bool { isSelected || isDropTarget }

    private var textStyle: SomewhereTextStyle {
        isOnSheet ? size.textStyle.weight(isSelected ? .medium : .regular) : .key.weight(isSelected ? .semibold : .medium)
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
                .foregroundStyle(iconColour ?? (isQuiet ? muted : isOnSheet ? SomewhereColor.brand : isHighlighted && theme == .daylight ? primary : theme.onWindowIcon.color))
        case .glyph(let glyph):
            Text(glyph)
                .somewhereText(size.textStyle)
                .foregroundStyle(muted)
        case .none:
            Color.clear
        }
    }
}

extension View {
    /// Shows the pointing hand while the pointer is over the view.
    @ViewBuilder func pointingHand(_ isOn: Bool = true) -> some View {
        if #available(macOS 15, *) {
            pointerStyle(isOn ? .link : nil)
        } else {
            onContinuousHover { phase in
                guard isOn else { return }
                switch phase {
                case .active: NSCursor.pointingHand.set()
                case .ended: NSCursor.arrow.set()
                }
            }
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

/// Frames a single key, so "2" on a Space reads as a key to press and not as a count.
struct KeyCap: ViewModifier {
    @HotReload() private var hotReload
    /// The theme's own for the sidebar when `nil`.
    var fill: Color?
    @Environment(\.somewhereTheme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(width: SomewhereIconSize.regular, height: SomewhereIconSize.regular)
            .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(fill ?? theme.group.color))
    }
}
