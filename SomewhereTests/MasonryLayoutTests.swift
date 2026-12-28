import CoreGraphics
import Foundation
import Testing
@testable import Somewhere

@MainActor
struct MasonryLayoutTests {
    private let spacing = LibraryMetrics.gridSpacing
    private let minWidth: CGFloat = 180

    @Test func fitsAsManyColumnsAsTheWidthAllows() {
        // Five minimum-width columns and their gaps fit exactly.
        let exact = minWidth * 5 + spacing * 4
        #expect(MasonryLayout(availableWidth: exact, minColumnWidth: minWidth, spacing: spacing).columnCount == 5)
        #expect(MasonryLayout(availableWidth: exact - 1, minColumnWidth: minWidth, spacing: spacing).columnCount == 4)
    }

    @Test(arguments: [CGFloat(0), -50, 10])
    func alwaysHasAtLeastOneColumn(width: CGFloat) {
        let layout = MasonryLayout(availableWidth: width, minColumnWidth: minWidth, spacing: spacing)
        #expect(layout.columnCount == 1)
        #expect(layout.columnWidth >= 0)
    }

    @Test func columnsShareTheWidthEvenly() {
        let layout = MasonryLayout(availableWidth: 1136, minColumnWidth: minWidth, spacing: spacing)
        let used = layout.columnWidth * CGFloat(layout.columnCount) + spacing * CGFloat(layout.columnCount - 1)
        #expect(abs(used - 1136) < 0.001)
        #expect(layout.columnWidth >= minWidth)
    }

    @Test func eachCardGoesToTheShortestColumn() {
        let layout = MasonryLayout(availableWidth: minWidth * 3 + spacing * 2, minColumnWidth: minWidth, spacing: spacing)
        // 100, 50, 80 fill one column each; then 30 goes under the 50, then 40 under the 50+30.
        let columns = layout.columns(forHeights: [100, 50, 80, 30, 40])
        #expect(columns == [[0], [1, 3], [2, 4]])
    }

    @Test func tiesGoToTheLeftmostColumn() {
        let layout = MasonryLayout(availableWidth: minWidth * 3 + spacing * 2, minColumnWidth: minWidth, spacing: spacing)
        #expect(layout.columns(forHeights: [10, 10, 10, 10]) == [[0, 3], [1], [2]])
    }

    @Test func everyCardIsPlacedOnceAndInOrderWithinItsColumn() {
        let layout = MasonryLayout(availableWidth: 1136, minColumnWidth: minWidth, spacing: spacing)
        let heights = (0..<500).map { CGFloat(80 + ($0 * 37) % 300) }
        let columns = layout.columns(forHeights: heights)
        #expect(columns.flatMap { $0 }.sorted() == Array(heights.indices))
        for column in columns {
            #expect(column == column.sorted())
        }
    }

    @Test func widthChangesKeepColumnsAndKeyboardNeighboursUntilTheCountChanges() {
        let two = MasonryLayout(availableWidth: 400, columns: 2, spacing: spacing)
        let original = two.placement(forHeights: [100, 101, 90, 110])
        let wider = MasonryLayout(availableWidth: 420, columns: 2, spacing: spacing)
        let resized = wider.placement(forHeights: [105, 102, 90, 110], keeping: original)
        #expect(resized.columns == [[0, 2], [1, 3]])
        #expect(resized.neighbour(of: 0, .down) == 2)
        #expect(resized.neighbour(of: 2, .right) == 3)
        #expect(resized.frames[2].minY == 105 + spacing)
        #expect(resized.frames[2].width == wider.columnWidth)
        let three = MasonryLayout(availableWidth: 620, columns: 3, spacing: spacing)
        #expect(three.placement(forHeights: [105, 102, 90, 110], keeping: resized).columns == [[0], [1], [2, 3]])
    }

    @Test func placesEveryCardWithoutOverlaps() {
        let layout = MasonryLayout(availableWidth: 1136, minColumnWidth: minWidth, spacing: spacing)
        let heights = (0..<100).map { CGFloat(80 + ($0 * 37) % 300) }
        let placement = layout.placement(forHeights: heights)
        #expect(placement.frames.map(\.height) == heights)
        #expect(placement.height == layout.columnHeights(forHeights: heights).max())
        for (index, frame) in placement.frames.enumerated() {
            #expect(!placement.frames[(index + 1)...].contains { $0.intersects(frame) })
        }
    }

    @Test func columnsEndAtSimilarHeights() {
        let layout = MasonryLayout(availableWidth: 1136, minColumnWidth: minWidth, spacing: spacing)
        let heights = (0..<1000).map { CGFloat(80 + ($0 * 53) % 400) }
        let bottoms = layout.columnHeights(forHeights: heights)
        // Greedy placement keeps every column within one tallest card of the others.
        #expect(bottoms.max()! - bottoms.min()! <= heights.max()! + spacing)
    }

    @Test func layingOutFiveThousandItemsIsFast() {
        let items = (0..<5_000).map { index in
            Item(type: ItemType.allCases[index % ItemType.allCases.count], title: "Item \(index)", text: "Quote \(index). " + String(repeating: "Words that wrap onto more lines. ", count: index % 12))
        }
        var columns: [[Int]] = []
        func layOut(width: CGFloat) {
            let layout = MasonryLayout(availableWidth: width, minColumnWidth: minWidth, spacing: spacing)
            let heights = items.enumerated().map { index, item in
                CardSizing.height(of: CardContent(item: item, aspectRatio: CGFloat(1 + index % 3) / 2), width: layout.columnWidth)
            }
            columns = layout.columns(forHeights: heights)
        }
        // The first time sets the words up. After that a window being resized asks over and over.
        let first = ContinuousClock().measure { layOut(width: 1136) }
        let elapsed = ContinuousClock().measure {
            for step in 1...10 { layOut(width: 1136 + CGFloat(step) * 8) }
        } / 10
        print("5,000 items in \(first), then \(elapsed)")
        #expect(columns.reduce(0) { $0 + $1.count } == 5_000)
        #expect(first < .seconds(1))
        #expect(elapsed < .milliseconds(100))
    }
}

@MainActor
struct CardSizingTests {
    private let width: CGFloat = 200

    @Test func picturesKeepTheirShape() {
        #expect(CardSizing.pictureHeight(aspectRatio: 2, width: width) == 100)
        #expect(CardSizing.pictureHeight(aspectRatio: 0.5, width: width) == 400)
    }

    @Test func veryTallAndVeryWidePicturesAreCropped() {
        let tallest = CardSizing.pictureHeight(aspectRatio: LibraryMetrics.tallestAspectRatio, width: width)
        let widest = CardSizing.pictureHeight(aspectRatio: LibraryMetrics.widestAspectRatio, width: width)
        #expect(CardSizing.pictureHeight(aspectRatio: 0.05, width: width) == tallest)
        #expect(CardSizing.pictureHeight(aspectRatio: 20, width: width) == widest)
    }

    @Test func unknownPicturesUseTheFallbackShape() {
        #expect(CardSizing.pictureHeight(aspectRatio: nil, width: width)
            == CardSizing.pictureHeight(aspectRatio: LibraryMetrics.fallbackAspectRatio, width: width))
    }

    @Test func textCardsUseTheirMinimumAspectRatioAndKeepTheTitle() {
        let note = CardContent(item: Item(type: .note, title: "Launch", text: "Start here"), aspectRatio: nil)
        #expect(note == .note("Start here", title: "Launch"))
        #expect(CardSizing.height(of: note, width: 239) == 181)
        #expect(CardSizing.height(of: .quote("Short", speaker: nil), width: 239) == 208)
    }

    @Test func longerTextMakesATallerCardUpToTheLineLimit() {
        let short = CardSizing.height(of: .note("Short"), width: width)
        let long = CardSizing.height(of: .note(String(repeating: "word ", count: 40)), width: width)
        let huge = CardSizing.height(of: .note(String(repeating: "word ", count: 4_000)), width: width)
        #expect(short < long)
        #expect(huge == LibraryMetrics.cardPadding * 2 + SomewhereTextStyle.base.height(lines: LibraryMetrics.textCardLineLimit))
    }

    @Test func everyItemTypeHasACard() {
        for type in ItemType.allCases {
            let content = CardContent(item: Item(type: type, title: "Title", text: "Words"), aspectRatio: 1)
            switch (type, content) {
            case (.image, .picture), (.screenshot, .picture), (.gif, .picture), (.video, .picture), (.pdf, .picture),
                 (.link, .picture), (.quote, .highlight), (.note, .note), (.colour, .colour), (.post, .post):
                break
            default:
                Issue.record("\(type) got \(content)")
            }
        }
    }

    @Test func linkCardsShowTheSiteWithoutWWW() {
        let item = Item(type: .link, title: "Pricing", source: ItemSource(url: URL(string: "https://www.fieldnotes.app/pricing")))
        #expect(CardContent(item: item, aspectRatio: nil) == .link(title: "Pricing", host: "fieldnotes.app"))
    }

    @Test func linksWithAPictureShowOnlyThePicture() {
        let item = Item(type: .link, title: "Pricing", source: ItemSource(url: URL(string: "https://fieldnotes.app/pricing")))
        #expect(CardContent(item: item, aspectRatio: 1.5) == .picture(aspectRatio: 1.5))
    }

    @Test func untitledLinksUseTheSiteAsTheirTitleOnce() {
        let item = Item(type: .link, source: ItemSource(url: URL(string: "https://example.com/a")))
        #expect(CardContent(item: item, aspectRatio: nil) == .link(title: "example.com", host: nil))
    }
}
