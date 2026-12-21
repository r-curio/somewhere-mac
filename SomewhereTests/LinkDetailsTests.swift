import Foundation
import Testing
@testable import Somewhere

/// Products, books, films and recipes, from what their pages say about themselves.
struct LinkDetailsTests {
    private let address = URL(string: "https://shop.example.com/p/1")!

    private func page(_ head: String) -> PageDetails {
        PageDetails(html: "<html><head><title>Page</title>\(head)</head><body></body></html>", at: address)
    }

    @Test func aProductShowsItsPriceAndShop() throws {
        let details = try #require(page("""
            <script type="application/ld+json">{"@context":"https://schema.org","@graph":[{"@type":"WebPage"},
            {"@type":["Product"],"name":"Linen apron","brand":{"@type":"Brand","name":"Field &amp; Co"},
            "offers":[{"@type":"Offer","price":"48.00","priceCurrency":"GBP"}]}]}</script>
            """).details)
        #expect(details.kind == .product)
        #expect(details.price == LinkDetails.formatted(48, currency: "GBP"))
        #expect(details.price?.contains("48") == true)
        #expect(details.shop == "Field & Co")
        #expect(details.summary.count == 2)
    }

    @Test func aProductCanBeKnownByItsMetaTags() throws {
        let details = try #require(page("""
            <meta property="og:type" content="product"><meta property="og:site_name" content="Tiny Shop">
            <meta property="product:price:amount" content="19.5"><meta property="product:price:currency" content="EUR">
            """).details)
        #expect(details.kind == .product)
        #expect(details.price == LinkDetails.formatted(19.5, currency: "EUR"))
        #expect(details.shop == "Tiny Shop")
    }

    @Test func aBookShowsItsAuthorAndYear() throws {
        let details = try #require(page("""
            <script type='application/ld+json'>{"@type":"Book","author":[{"@type":"Person","name":"Ursula K. Le Guin"}],"datePublished":"1969-03-01"}</script>
            """).details)
        #expect(details.summary == ["Ursula K. Le Guin", "1969"])
    }

    @Test func aFilmShowsItsYearAndDirector() throws {
        let details = try #require(page("""
            <script type="application/ld+json">{"@type":"Movie","director":[{"name":"Agnès Varda"},{"name":"Someone"}],"datePublished":"1985"}</script>
            """).details)
        #expect(details.kind == .film)
        #expect(details.year == "1985")
        #expect(details.author?.hasPrefix("Agnès Varda") == true)
    }

    @Test func aRecipeShowsItsTimeAndServings() throws {
        let details = try #require(page("""
            <script type="application/ld+json">[{"@type":"Recipe","totalTime":"PT1H15M","recipeYield":["4","4 bowls"]}]</script>
            """).details)
        #expect(details.kind == .recipe)
        #expect(details.time == String(localized: "1 hr 15 min"))
        #expect(details.yield == String(localized: "Serves 4"))
        #expect(LinkDetails.duration("PT45M") == String(localized: "45 min"))
        #expect(LinkDetails.duration("PT2H") == String(localized: "2 hr"))
        #expect(LinkDetails.duration("PT0M") == nil)
    }

    @Test(arguments: [("19,99", 19.99), ("1.234,56", 1234.56), ("1,234.56", 1234.56), ("1,234", 1234), ("48", 48), ("$ 12.5", 12.5), ("12.500", 12.5), ("1.234.567", 1_234_567), ("1,234,567", 1_234_567)])
    func pricesReadWhicheverMarkIsTheDecimal(text: String, value: Double) {
        #expect(LinkDetails.number(text) == value)
    }

    @Test func pagesWrittenLooselyAreStillRead() throws {
        let details = try #require(page("""
            <script>var s = "<!--";</script>
            <!-- <script type="application/ld+json">{"@type":"Book","author":"Old"}</script> -->
            <script type="application/ld+json">{"@type":"https://schema.org/Product","description":"Two
            lines","offers":{"@type":"AggregateOffer","price":null,"lowPrice":"25","priceCurrency":"USD"}}</script>
            """).details)
        #expect(details.kind == .product)
        #expect(details.price == LinkDetails.formatted(25, currency: "USD"))
        #expect(LinkDetails.duration("PT99999999999999999999H") == nil)
    }

    @Test func anOrdinaryPageHasNone() {
        #expect(page("<meta property='og:type' content='article'>").details == nil)
        #expect(page("<script type='application/ld+json'>{not json</script>").details == nil)
        // A product with nothing to show is an ordinary link.
        #expect(page("<script type='application/ld+json'>{\"@type\":\"Product\",\"name\":\"x\"}</script>").details == nil)
    }

    @MainActor @Test func linkCardsMakeRoomForTheirDetails() {
        var item = Item(type: .link, title: "Linen apron", source: ItemSource(url: address))
        let plain = CardSizing.height(of: CardContent(item: item, aspectRatio: nil), width: 240)
        item.details = LinkDetails(kind: .product, price: "£48", shop: "Field and Co")
        let content = CardContent(item: item, aspectRatio: nil)
        #expect(content == .link(title: "Linen apron", host: "shop.example.com", details: ["£48", "Field and Co"]))
        #expect(CardSizing.height(of: content, width: 240) == plain + SomewhereSpacing.s1 + SomewhereTextStyle.sm.height(lines: 1))
        // A shop named after its site is said once.
        item.details = LinkDetails(kind: .product, price: "£48", shop: "Example")
        #expect(CardContent(item: item, aspectRatio: nil) == .link(title: "Linen apron", host: "shop.example.com", details: ["£48"]))
        item.details = LinkDetails(kind: .product, price: "£48", shop: "Shop")
        #expect(CardContent(item: item, aspectRatio: nil) == .link(title: "Linen apron", host: "shop.example.com", details: ["£48", "Shop"]))
    }
}
