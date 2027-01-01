import Foundation
import Testing
@testable import Somewhere

/// Links dropped on or pasted into Somewhere, and what is read from their pages.
@Suite(.serialized)
struct LinkReaderTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let address = URL(string: "https://example.com/posts/1")!

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test func readsWhatAPageSaysAboutItself() {
        let page = PageDetails(html: """
            <!doctype html><html><head><title>Site | A &amp; B</title>
            <!-- <meta property="og:title" content="Old"> -->
            <script>var x = '<meta property="og:title" content="Not this">'</script>
            <meta content='Brushes &#8211; “a > b”' property=og:title>
            <meta property="og:image" content="/lead.jpg?a=1&amp;b=2"><meta property="og:image" content="/second.jpg">
            <link rel="shortcut icon" href="/small.ico"><link rel="apple-touch-icon" sizes="180x180" href="//cdn.example.com/big.png">
            </head>
            """, at: address)
        #expect(page.title == "Brushes – “a > b”")
        #expect(page.image?.absoluteString == "https://example.com/lead.jpg?a=1&b=2")
        #expect(page.icons.map(\.absoluteString) == ["https://cdn.example.com/big.png", "https://example.com/small.ico", "https://example.com/favicon.ico"])
    }

    @Test func fallsBackToThePagesOwnTitle() {
        let page = PageDetails(html: "<TITLE lang=en>\n Just   a page </TITLE><meta property='og:image' content='data:image/png;base64,AA'>", at: address)
        #expect(page.title == "Just a page")
        #expect(page.image == nil)
        #expect(PageDetails(html: "", at: address).title == "")
        #expect(PageDetails.decoded("&#x41;&bogus;&#0;&#1114112;") == "A&bogus;\0&#1114112;")
    }

    private func reader(pages: [String: (String, Data)]) -> LinkReader {
        FakeWeb.pages = pages
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeWeb.self]
        return LinkReader(configuration: configuration)
    }

    private func fill(_ item: Item, pages: [String: (String, Data)]) async throws {
        try await reader(pages: pages).fill(item, in: store)
    }

    @Test func readsAPagesWordsWithoutWhatIsAroundThem() async throws {
        let long = "Knead the <em>dough</em> until it feels\n smooth &amp; leave it somewhere warm"
        let html = """
            <title>Bread</title><meta name="description" content="How to bake it">
            <p>A line in the menu that is long enough to be a paragraph</p>
            <main><p>Share</p><p class="a">\(long)</p><!-- <p>\(long) once more</p> --><script>"<p>\(long) in code</p>"</script></main>
            """
        #expect(try await reader(pages: ["/posts/1": ("text/html", Data(html.utf8))]).words(at: address) == """
            Bread
            How to bake it
            Knead the dough until it feels smooth & leave it somewhere warm
            """)
        #expect(PageText.lines(in: "<div><p>\(long)</p></div>").count == 1, "A page that doesn't say which part is its text")
        #expect(PageText.lines(in: "<P>Two cups of flour<br>One lemon, and three eggs<p>\(long)<h2>Next</h2>") == [
            "Two cups of flour One lemon, and three eggs", "Knead the dough until it feels smooth & leave it somewhere warm",
        ], "Without closing tags")
    }

    @Test func readsTextThatIsNotInParagraphs() {
        let one = "Good design is simple. You hear this from math to painting.", two = "Good design is timeless, and it solves the right problem."
        #expect(PageText.lines(in: "<table><tr><td><font size=2>\(one)<br /><br />\(two)</font></table>") == [one, two], "An old page")
        #expect(PageText.lines(in: "<DIV data-a='1 > 2'><span>\(one)</span></DIV><div>\(two)</div>") == [one, two])
        let menu = "<nav><div>\(one)</div><nav></nav></nav><footer>\(one)</footer><button>\(one)</button><SCRIPT>if (a<b) '\(one)'</SCRIPT>"
        #expect(PageText.lines(in: menu + "<section>\(two)</section>") == [two])
        #expect(PageText.lines(in: "<nav><div>\(one)</div>") == [one], "Never closed")
        #expect(PageText.lines(in: "<div>\(two) \(two) \(two) \(two)</div><article>\(one)</article>").count == 2, "A card at the side")
        #expect(PageText.lines(in: "<p>Where 3 < 4 and a quote=\"that never ends is still text").count == 1)
        for broken in ["", "<", "</", "<!--", "<a href=\"", "<script>", "&"] { #expect(PageText.lines(in: broken).isEmpty) }
    }

    /// A page that is gone will not come back, but a busy one may.
    @Test func aPageThatIsGoneHasNoWords() async throws {
        #expect(try await reader(pages: [:]).words(at: address).isEmpty)
        #expect(try await reader(pages: ["/posts/1": ("image/png", try picture())]).words(at: address).isEmpty)
        #expect(try await reader(pages: [:]).words(at: URL(string: "http://example.com/")!).isEmpty)
        await #expect(throws: URLError(.badServerResponse)) { try await reader(pages: [:]).words(at: URL(string: "https://example.com/busy")!) }
    }

    private func picture() throws -> Data {
        let url = folder.url.appending(path: "lead.png")
        try Fixtures.writeImage(width: 60, height: 30, to: url)
        return try Data(contentsOf: url)
    }

    @Test func aSavedLinkGetsItsTitleAndPicture() async throws {
        let link = try await store.create(Item(type: .link, tags: ["kept"], source: ItemSource(url: address)))
        try await fill(link, pages: [
            "/posts/1": ("text/html; charset=iso-8859-1", Data("<title>Caf\u{e9}</title><meta property='og:image' content='/lead'>".unicodeScalars.map { UInt8($0.value) })),
            "/lead": ("application/octet-stream", try picture()),
        ])
        let item = try store.item(id: link.id)
        #expect(item.title == "Café")
        #expect(item.tags == ["kept"])
        #expect(item.originalFilename == "original.png")
        #expect(!item.palette.isEmpty)
        #expect(store.cardPicture(for: item)?.aspectRatio == 2)
    }

    @Test func aPageWithNoPictureGetsItsIcon() async throws {
        let link = try await store.create(Item(type: .link, title: "My title", source: ItemSource(url: address)))
        try await fill(link, pages: [
            "/posts/1": ("text/html", Data("<title>Other</title><meta property='og:image' content='/gone.png'>".utf8)),
            "/favicon.ico": ("image/x-icon", try picture()),
        ])
        let item = try store.item(id: link.id)
        #expect(item.title == "My title")
        #expect(item.originalFilename == nil)
        #expect(FileManager.default.fileExists(atPath: store.iconURL(for: item.id).path))
    }

    @Test func aMissingPageLeavesTheLinkAsItWas() async throws {
        let link = try await store.create(Item(type: .link, source: ItemSource(url: address)))
        await #expect(throws: (any Error).self) { try await fill(link, pages: [:]) }
        #expect(try store.item(id: link.id) == link)
    }
}

/// Answers for `example.com` without using the network.
private final class FakeWeb: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var pages: [String: (type: String, data: Data)] = [:]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let page = Self.pages[url.path]
        let response = HTTPURLResponse(url: url, statusCode: url.path == "/busy" ? 503 : page == nil ? 404 : 200, httpVersion: nil, headerFields: ["Content-Type": page?.type ?? "text/plain"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if let page { client?.urlProtocol(self, didLoad: page.data) }
        client?.urlProtocolDidFinishLoading(self)
    }
}
