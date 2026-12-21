import CoreGraphics

/// Places cards into equal-width columns, each card going to the column that is
/// currently shortest (the leftmost one on a tie), so the columns end at similar heights.
///
/// The grid asks it where every card goes, then builds only the ones near the window.
struct MasonryLayout: Equatable, Sendable {
    let columnCount: Int
    let columnWidth: CGFloat
    let spacing: CGFloat

    /// Fits as many columns of at least `minColumnWidth` as `availableWidth` allows, and at least one.
    init(availableWidth: CGFloat, minColumnWidth: CGFloat, spacing: CGFloat) {
        let width = max(0, availableWidth)
        let count = max(1, Int(((width + spacing) / (minColumnWidth + spacing)).rounded(.down)))
        self.columnCount = count
        self.spacing = spacing
        self.columnWidth = max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
    }

    /// The indices of the cards in each column, in order from top to bottom.
    /// `heights[i]` is card `i`'s height at `columnWidth`.
    func columns(forHeights heights: [CGFloat]) -> [[Int]] {
        var columns = Array(repeating: [Int](), count: columnCount)
        var bottoms = Array(repeating: CGFloat.zero, count: columnCount)
        for (index, height) in heights.enumerated() {
            var shortest = 0
            for column in 1..<columnCount where bottoms[column] < bottoms[shortest] {
                shortest = column
            }
            columns[shortest].append(index)
            bottoms[shortest] += (columns[shortest].count > 1 ? spacing : 0) + max(0, height)
        }
        return columns
    }

    /// Where every card goes, and how tall the grid is.
    func placement(forHeights heights: [CGFloat]) -> Placement {
        var frames = Array(repeating: CGRect.zero, count: heights.count)
        var tallest: CGFloat = 0
        for (column, cards) in columns(forHeights: heights).enumerated() {
            var top: CGFloat = 0
            for index in cards {
                let height = max(0, heights[index])
                frames[index] = CGRect(x: CGFloat(column) * (columnWidth + spacing), y: top, width: columnWidth, height: height)
                top += height + spacing
            }
            tallest = max(tallest, top - spacing)
        }
        return Placement(frames: frames, height: max(0, tallest))
    }

    struct Placement: Equatable, Sendable {
        var frames: [CGRect]
        var height: CGFloat
    }

    /// The height of each column for `columns(forHeights:)`, cards and gaps included.
    func columnHeights(forHeights heights: [CGFloat]) -> [CGFloat] {
        columns(forHeights: heights).map { column in
            column.reduce(0) { $0 + max(0, heights[$1]) } + spacing * CGFloat(max(0, column.count - 1))
        }
    }
}
