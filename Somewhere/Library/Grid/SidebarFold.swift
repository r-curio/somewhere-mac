import SwiftUI

/// How far open the sidebar is, and what follows from it: 1 shows names, 0 is a strip of icons.
/// Opened only for a look, it lies over the sheet, which keeps its place beside the strip.
struct SidebarFold: Equatable {
    var openness: CGFloat
    /// How far the sheet has made room for it.
    var docked: CGFloat

    static let open = SidebarFold(openness: 1, docked: 1)
    static let folded = SidebarFold(openness: 0, docked: 0)

    var isFolded: Bool { openness == 0 }
    var isOpen: Bool { openness == 1 }
    var dockedWidth: CGFloat { SidebarFold(openness: docked, docked: docked).width }
    /// How much of the sheet's left side is behind it.
    var covered: CGFloat { max(width - dockedWidth, 0) }
    var width: CGFloat { between(LibraryMetrics.foldedSidebarWidth, LibraryMetrics.sidebarWidth) }
    var rowInset: CGFloat { between(LibraryMetrics.foldedRowInset, 0) }
    var iconShift: CGFloat { between(LibraryMetrics.foldedIconShift, 0) }
    var windowButtonsLeading: CGFloat { between(LibraryMetrics.foldedWindowButtonsLeading, LibraryMetrics.windowButtonsLeading) }
    /// How much of a row's right end is cut off. Rows keep their full layout, so names fade where
    /// they are and are never squeezed.
    var rowCut: CGFloat { LibraryMetrics.sidebarWidth - (width - rowInset * 2) }

    /// Names are gone before the strip is too narrow for them. What replaces them comes in after.
    var names: Double { max((openness - 0.4) / 0.6, 0) }
    var divider: Double { max((0.4 - openness) / 0.4, 0) }
    var sheetActions: Double { max((0.6 - docked) / 0.6, 0) }

    private func between(_ folded: CGFloat, _ open: CGFloat) -> CGFloat { folded + (open - folded) * openness }
}

extension EnvironmentValues {
    @Entry var sidebarFold = SidebarFold.open
}

/// Draws its content again for every step of the fold, so everything in it moves together.
struct SidebarFolding<Content: View>: View, Animatable {
    var fold: SidebarFold
    @ViewBuilder let content: (SidebarFold) -> Content

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(fold.openness, fold.docked) }
        set { fold = SidebarFold(openness: newValue.first, docked: newValue.second) }
    }

    var body: some View { content(fold) }
}

/// The sheet's outline, without what is behind the sidebar.
struct SheetShape: Shape {
    let covered: CGFloat

    func path(in rect: CGRect) -> Path {
        let shown = CGRect(x: rect.minX + covered, y: rect.minY, width: max(rect.width - covered, 0), height: rect.height)
        return RoundedRectangle(cornerRadius: SomewhereRadius.lg, style: .continuous).path(in: shown)
    }
}

/// Takes up only part of its content's height, from the top.
struct FoldedHeight: Layout {
    var openness: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: size.width, height: size.height * openness)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
