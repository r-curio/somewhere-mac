import Foundation
import Testing
@testable import Somewhere

/// Saved words in quotation marks are quotes; anything else is a highlight.
struct SavedWordsTests {
    @Test(arguments: [
        "The best tools disappear into the work.",
        "He called it \"the quiet part\" and moved on.",
        "Don't stop",
        "“Unfinished",
        "- milk\n- eggs\n- bread",
        "",
    ])
    func plainWordsAreHighlights(text: String) {
        #expect(SavedWords(text) == .highlight(text))
    }

    @Test(arguments: [
        ("“Attention is the rarest form of generosity.”", "Attention is the rarest form of generosity."),
        ("\"Less, but better.\"", "Less, but better."),
        ("«Rien ne se perd.»", "Rien ne se perd."),
        ("「念は今の心」", "念は今の心"),
        ("„Weniger, aber besser“", "Weniger, aber besser"),
        ("  “Spaces around”\n", "Spaces around"),
        ("“Done”.", "Done."),
    ])
    func wordsInQuotationMarksAreQuotes(text: String, words: String) {
        #expect(SavedWords(text) == .quote(words, speaker: nil))
    }

    @Test func aDashedLastLineSaysWhoSaidIt() {
        #expect(SavedWords("“Attention is generosity.”\n— Simone Weil") == .quote("Attention is generosity.", speaker: "Simone Weil"))
        #expect(SavedWords("“Attention is generosity.” — Simone Weil") == .quote("Attention is generosity.", speaker: "Simone Weil"))
        #expect(SavedWords("\"Stay curious\" -Ada") == .quote("Stay curious", speaker: "Ada"))
    }

    @Test func aSignatureMakesAQuoteWithoutQuotationMarks() {
        #expect(SavedWords("Stay curious\n— Ada Lovelace") == .quote("Stay curious", speaker: "Ada Lovelace"))
    }

    @Test func aDashInsideASentenceIsNoSignature() {
        let text = "Ship it — then fix it"
        #expect(SavedWords(text) == .highlight(text))
    }

    @Test func quoteCardsKeepTheSpeakerAndHighlightsThePage() {
        let quote = Item(type: .quote, title: "Letters", text: "“Attention is generosity.”\n— Simone Weil")
        #expect(CardContent(item: quote, aspectRatio: nil) == .quote("Attention is generosity.", speaker: "Simone Weil"))
        let highlight = Item(type: .quote, title: "On tools", text: "The best tools disappear.")
        #expect(CardContent(item: highlight, aspectRatio: nil) == .highlight("The best tools disappear.", source: "On tools"))
        let untitled = Item(type: .quote, text: "The best tools disappear.", source: ItemSource(url: URL(string: "https://www.craft.blog/a")))
        #expect(CardContent(item: untitled, aspectRatio: nil) == .highlight("The best tools disappear.", source: "craft.blog"))
    }
}
