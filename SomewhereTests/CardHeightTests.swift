import AppKit
import SwiftUI
import Testing
@testable import Somewhere

/// The grid places cards by a height worked out ahead, so it has to be the one they are drawn at.
@MainActor
struct CardHeightTests {
    private static let texts = [
        "Constraints are a gift.",
        "Good software is opinionated. It makes the common thing easy and the rare thing possible.",
        "Empty Inbox should feel like a clean desk. One line, no illustration.",
        "Users rarely read onboarding. They skim for the one button that gets them back to work, then leave.",
        "First line\n\nThird line, after an empty one\nand a fourth",
        "https://example.com/a/very/long/address/without/any/spaces/that/has/to/break/somewhere?in=the&middle=of",
        "念は、今の心と書く。思いを留めておく場所。",
        "“Attention is the rarest and purest form of generosity.”\n— Simone Weil",
        "\"Make the common thing easy and the rare thing possible,\" she wrote, \"and then stop.\"",
        "「念は、今の心と書く。」",
        String(repeating: "A long note goes on and on. ", count: 200),
    ]

    @Test(arguments: [ItemType.note, .quote, .link])
    func matchesTheDrawnCard(type: ItemType) {
        for text in Self.texts {
            for width in stride(from: CGFloat(120), through: 380, by: 13.7) {
                let item = Item(type: type, title: type == .link ? text : "", text: text, source: ItemSource(url: URL(string: "https://example.com")))
                let drawn = NSHostingView(rootView: ItemCard(item: item, picture: nil, width: width)).fittingSize.height
                let expected = CardSizing.height(of: CardContent(item: item, aspectRatio: nil), width: width)
                #expect(abs(drawn - expected) <= 0.5, "\(type) at \(width): drawn \(drawn), expected \(expected) \(text.prefix(20))")
            }
        }
    }
}
