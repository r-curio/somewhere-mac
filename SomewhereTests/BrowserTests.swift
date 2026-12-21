import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

/// Saves from the Chrome extension, and what they needed from the library: SVG pictures and notes.
struct BrowserTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let chrome = FrontmostApp(name: "Google Chrome", bundleID: "com.google.Chrome")

    private static let svg = Data(##"<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"><rect width="40" height="20" fill="#D8402A"/></svg>"##.utf8)

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func picture(_ type: UTType = .png, width: Int = 60) throws -> Data {
        let url = folder.url.appending(path: "picture-\(UUID().uuidString)")
        try Fixtures.writeImage(width: width, height: 30, type: type, to: url)
        return try Data(contentsOf: url)
    }

    /// Sends a file in small pieces, as the extension does, and returns the answer.
    private func save(
        _ data: Data, title: String = "Brush study", page: String = "https://example.com/brush", in session: BrowserSession
    ) async -> [String: JSONValue] {
        #expect(await session.reply(to: ["type": "save", "kind": "file", "title": .string(title), "pageURL": .string(page)]) == nil)
        return await finish([("original", data)], in: session)
    }

    private func finish(_ files: [(role: String, data: Data)] = [], in session: BrowserSession) async -> [String: JSONValue] {
        for (role, data) in files {
            #expect(await session.reply(to: ["type": "file", "role": .string(role)]) == nil)
            await send(data, to: session)
        }
        return await session.reply(to: ["type": "end"])?.object ?? [:]
    }

    private func send(_ data: Data, to session: BrowserSession) async {
        for start in stride(from: 0, to: data.count, by: 99) {
            let piece = data[start..<min(start + 99, data.count)]
            #expect(await session.reply(to: ["type": "data", "base64": .string(piece.base64EncodedString())]) == nil)
        }
    }

    private func session(maxByteCount: Int64 = 100_000_000) -> BrowserSession {
        BrowserSession(store: store, browser: chrome, maxByteCount: maxByteCount)
    }

    // MARK: - Saving

    @Test func anImageIsSavedWholeToTheInbox() async throws {
        let data = try picture()
        let reply = await save(data, title: "  Brush\n study ", in: session())
        #expect(reply["type"] == "saved")
        #expect(reply["title"] == "Brush study")
        #expect(reply["thumbnail"]?.string?.hasPrefix("data:image/jpeg;base64,") == true)

        let item = try #require(try store.allItems().first)
        #expect(reply["id"]?.string == item.id.uuidString)
        #expect(item.type == .image)
        #expect(item.inInbox)
        #expect(item.source == ItemSource(appName: "Google Chrome", bundleID: "com.google.Chrome", url: URL(string: "https://example.com/brush")))
        #expect(item.originalFilename == "original.png")
        #expect(try Data(contentsOf: #require(store.originalURL(for: item))) == data)
    }

    @Test(arguments: [
        (UTType.jpeg, "jpeg", ItemType.image), (.gif, "gif", .gif), (.tiff, "tiff", .image), (.bmp, "bmp", .image), (.heic, "heic", .image),
    ])
    func typesComeFromTheContents(type: UTType, fileExtension: String, itemType: ItemType) async throws {
        #expect(await save(try picture(type), in: session())["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.type == itemType)
        #expect(item.originalFilename == "original.\(fileExtension)")
    }

    @Test func anSVGIsSavedWithAPicture() async throws {
        #expect(await save(Self.svg, in: session())["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.originalFilename == "original.svg")
        // Nearly the red it was drawn in: the palette is read from a JPEG.
        let colour = try #require(item.palette.first.flatMap { Int($0.dropFirst(), radix: 16) })
        #expect(abs((colour >> 16) - 0xD8) < 6 && abs((colour >> 8 & 0xFF) - 0x40) < 6 && abs((colour & 0xFF) - 0x2A) < 6)
        let size = try #require(Fixtures.pixelSize(of: store.thumbnailURL(for: item.id)))
        #expect(size == (800, 400))
    }

    @Test(arguments: ["1e20", "1e400", "0", "-5", "nan"])
    func anSVGOfAnImpossibleSizeIsStillSaved(size: String) async throws {
        let drawing = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(size)\" height=\"\(size)\"><rect width=\"9\" height=\"9\"/></svg>".utf8)
        #expect(await save(drawing, in: session())["type"] == "saved")
        let item = try #require(try store.allItems().first)
        _ = SVGImage.pixelSize(of: try #require(store.originalURL(for: item)))
    }

    @Test(arguments: [
        "<!DOCTYPE html><html><body><svg></svg></body></html>", "<!-- a page --><html><svg></svg></html>",
        "<template><svg viewBox=\"0 0 1 1\"></svg></template>", "just words", "",
        "<!-- a --><html><!-- b --><svg ></svg></html>", "<?xml version=\"1.0\"?><html><?x ?><svg >", "<svgs>",
        String(repeating: "<!-- a -->", count: 400) + "<html>",
    ])
    func anythingElseIsRefused(contents: String) async throws {
        let reply = await save(Data(contents.utf8), in: session())
        #expect(reply == ["type": "failed", "reason": "unsupported"])
        #expect(try store.allItems().isEmpty)
    }

    @Test func aFileOverTheLimitIsRefused() async throws {
        let reply = await save(try picture(), in: session(maxByteCount: 50))
        #expect(reply == ["type": "failed", "reason": "tooLarge"])
        #expect(try store.allItems().isEmpty)
    }

    @Test func onlyWebPagesAreKeptAsTheSource() async throws {
        _ = await save(try picture(), page: "file:///Users/someone/secret.html", in: session())
        #expect(try store.allItems().first?.source.url == nil)
    }

    @Test func savingTheSameFileAgainFindsTheFirst() async throws {
        let data = try picture()
        let first = await save(data, in: session())
        let again = await save(data, title: "Another page", in: session())
        #expect(again["type"] == "duplicate")
        #expect(again["id"] == first["id"])
        #expect(again["title"] == "Brush study")
        #expect(await save(try picture(width: 61), in: session())["type"] == "saved")
        #expect(try store.allItems().count == 2)
    }

    @Test func aFileInTheTrashIsSavedAfresh() async throws {
        let data = try picture()
        _ = await save(data, in: session())
        try store.trash(itemID: #require(try store.allItems().first).id)
        #expect(await save(data, in: session())["type"] == "saved")
    }

    @Test func nonsenseGetsAnAnswer() async {
        for message: JSONValue in ["hello", [:], ["type": "delete"], ["type": "end"], ["type": "note", "id": "x", "text": "y"]] {
            #expect(await session().reply(to: message) == ["type": "failed", "reason": "invalid"])
        }
    }

    @Test func anSVGIsKnownByItsOutermostElement() throws {
        let file = folder.url.appending(path: "drawing.xml")
        let drawing = "\u{FEFF}<?xml version=\"1.0\"?>\n<!-- <html> -->\n<!DOCTYPE\n svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"svg11.dtd\" [<!ENTITY ns \"a[0] b\">\n] >\n<svg width=\"4\" height=\"4\"/>"
        try Data(drawing.utf8).write(to: file)
        let contents = PasteboardReader.prepared(PasteboardContents(files: [DroppedFile(url: file)]))
        let plan = PasteboardImport.plan(for: contents, destination: .inbox, sourceApp: nil, ownBundleID: nil)
        // Named for what it is, or it couldn't be drawn.
        #expect(plan.candidates.first?.original == .file(file, fileExtension: "svg"))

        let packed = folder.url.appending(path: "logo.svgz")
        try Data([0x1F, 0x8B, 8, 0]).write(to: packed)
        let refused = PasteboardReader.prepared(PasteboardContents(files: [DroppedFile(url: packed)]))
        #expect(PasteboardImport.plan(for: refused, destination: .inbox, sourceApp: nil, ownBundleID: nil).refusals == [.unsupported(name: "logo.svgz")])
    }

    // MARK: - Videos and PDFs

    @Test func aYouTubeDownloadKeepsTheWholeMP4AlongsideTheBookmark() async throws {
        let fixture = folder.url.appending(path: "fixture.mp4")
        try await Fixtures.writeMovie(fileType: .mp4, to: fixture)
        let downloader = folder.url.appending(path: "yt-dlp")
        let script = #"""
        #!/bin/sh
        for url do :; done
        test "$url" = "https://www.youtube.com/watch?v=BaW_jenozKc" || exit 1
        /bin/cp "${0%/*}/fixture.mp4" video.mp4 || exit 1
        /usr/bin/printf '"A YouTube clip"\n' > title.json
        """#
        try Data(script.utf8).write(to: downloader)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: downloader.path)
        for tool in ["ffmpeg", "deno"] {
            try FileManager.default.createSymbolicLink(
                at: folder.url.appending(path: tool), withDestinationURL: URL(fileURLWithPath: "/usr/bin/true")
            )
        }
        let session = BrowserSession(store: store, browser: chrome, youtube: YouTubeDownload(binDirectories: [folder.url.path]))
        let page = "https://youtu.be/BaW_jenozKc?list=ignored"
        _ = await session.reply(to: ["type": "save", "kind": "link", "pageURL": .string(page), "title": "Bookmark"])
        #expect(await finish(in: session)["type"] == "saved")

        let reply = await session.reply(to: ["type": "youtube", "pageURL": .string(page)])?.object
        #expect(reply?["type"] == "saved")
        #expect(reply?["thumbnail"]?.string?.hasPrefix("data:image/jpeg;base64,") == true)
        let items = try store.allItems()
        #expect(items.count == 2)
        let video = try #require(items.first { $0.type == .video })
        #expect(video.inInbox)
        #expect(video.title == "A YouTube clip")
        #expect(video.source.url?.absoluteString == "https://www.youtube.com/watch?v=BaW_jenozKc")
        #expect(video.originalFilename == "original.mp4")
        let original = try #require(store.originalURL(for: video))
        #expect(try Data(contentsOf: original) == Data(contentsOf: fixture))

        let duplicate = await session.reply(to: ["type": "youtube", "pageURL": "https://www.youtube.com/shorts/BaW_jenozKc"])?.object
        #expect(duplicate?["type"] == "duplicate")
        #expect(duplicate?["id"] == reply?["id"])
    }

    @Test func aYouTubeDownloadRejectsOtherHostsAndReportsMissingTools() async throws {
        let session = BrowserSession(store: store, browser: chrome, youtube: YouTubeDownload(binDirectories: []))
        let invalid = await session.reply(to: ["type": "youtube", "pageURL": "https://youtube.com.example/watch?v=BaW_jenozKc"])
        #expect(invalid == ["type": "failed", "reason": "invalid"])
        let missing = await session.reply(to: ["type": "youtube", "pageURL": "https://www.youtube.com/watch?v=BaW_jenozKc"])
        #expect(missing == ["type": "failed", "reason": "youtubeSetup"])
        #expect(try store.allItems().isEmpty)
    }

    @Test func videosHaveNoLimit() async throws {
        let file = folder.url.appending(path: "clip.mov")
        try await Fixtures.writeMovie(to: file)
        let session = session(maxByteCount: 500)
        #expect(await save(try Data(contentsOf: file), in: session)["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.type == .video)
        #expect(item.originalFilename == "original.mov")
        #expect(FileManager.default.fileExists(atPath: store.thumbnailURL(for: item.id).path))
        _ = await session.reply(to: ["type": "save", "kind": "file"])
        _ = await session.reply(to: ["type": "file", "role": "original"])
        #expect(await session.reply(to: ["type": "data", "base64": "AAAA", "ack": true]) == ["type": "more"])
        await session.close()
    }

    /// macOS can't read WebM, so its picture comes from the page.
    @Test func aWebMKeepsThePagesPicture() async throws {
        let data = Data([0x1A, 0x45, 0xDF, 0xA3, 0x01]) + Data("....webm....".utf8) + Data(repeating: 1, count: 300)
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "file", "title": "Loop"])
        #expect(await finish([("cover", try picture()), ("original", data)], in: session)["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.type == .video)
        #expect(item.originalFilename == "original.webm")
        #expect(FileManager.default.fileExists(atPath: store.thumbnailURL(for: item.id).path))
    }

    @Test func aPDFIsSavedWholeWithItsFirstPage() async throws {
        let file = folder.url.appending(path: "report.pdf")
        try Fixtures.writePDF(pages: 3, to: file)
        let data = try Data(contentsOf: file)
        #expect(await save(data, title: "Report", in: session())["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.type == .pdf)
        #expect(item.originalFilename == "original.pdf")
        #expect(try Data(contentsOf: #require(store.originalURL(for: item))) == data)
        #expect(try #require(Fixtures.pixelSize(of: store.thumbnailURL(for: item.id))) == (400, 800))
        #expect(PDFCover.pixelSize(of: file) == PixelSize(width: 200, height: 400))
    }

    // MARK: - Links and quotes

    @Test func aLinkKeepsItsPicture() async throws {
        let session = session()
        let link: JSONValue = ["type": "save", "kind": "link", "title": "Brushes", "pageURL": "https://example.com/brush#top"]
        _ = await session.reply(to: link)
        let reply = await finish([("original", try picture(.jpeg)), ("icon", try picture())], in: session)
        #expect(reply["type"] == "saved")
        #expect(reply["thumbnail"] != nil)
        let item = try #require(try store.allItems().first)
        #expect(item.type == .link)
        #expect(item.title == "Brushes")
        #expect(item.originalFilename == "original.jpeg")
        #expect(!item.palette.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.iconURL(for: item.id).path))

        _ = await session.reply(to: ["type": "save", "kind": "link", "pageURL": "https://example.com/brush"])
        #expect(await finish(in: session)["type"] == "duplicate")
        _ = await session.reply(to: ["type": "save", "kind": "link", "pageURL": "https://example.com/brush#/other"])
        #expect(await finish(in: session)["type"] == "saved")
    }

    @Test func aPictureSavedOnItsOwnIsNotTheLinksPicture() async throws {
        let session = session()
        let data = try picture(.jpeg)
        _ = await session.reply(to: ["type": "save", "kind": "link", "title": "Brushes", "pageURL": "https://example.com/brush"])
        #expect(await finish([("original", data)], in: session)["type"] == "saved")
        #expect(await save(data, in: session)["type"] == "saved")
        #expect(try store.allItems().map(\.type).sorted { $0.rawValue < $1.rawValue } == [.image, .link])
    }

    @Test func aLinkKeepsWhatItsPageSaysItIs() async throws {
        let session = session()
        // First saved from a link to it, with nothing known.
        _ = await session.reply(to: ["type": "save", "kind": "link", "pageURL": "https://example.com/soup"])
        #expect(await finish(in: session)["type"] == "saved")
        _ = await session.reply(to: [
            "type": "save", "kind": "link", "title": "Soup", "pageURL": "https://example.com/soup",
            "structuredData": [#"{"@type":"Recipe","totalTime":"PT30M","recipeYield":2}"#],
            "meta": ["og:type": "article"],
        ])
        #expect(await finish(in: session)["type"] == "duplicate")
        let item = try #require(try store.allItems().first)
        #expect(item.details?.kind == .recipe)
        #expect(item.details?.summary == [String(localized: "30 min"), String(localized: "Serves 2")])
    }

    @Test func aLinkWithNoPictureShowsTheSitesIcon() async throws {
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "link", "title": "Brushes", "pageURL": "https://example.com/"])
        #expect(await finish([("original", Data("<html>".utf8)), ("icon", try picture())], in: session)["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.originalFilename == nil)
        let snapshot = try LibrarySnapshot.load(from: store)
        #expect(snapshot.pictures[item.id] == nil)
        #expect(snapshot.icons[item.id] == store.iconURL(for: item.id))
    }

    @Test func onlyWebAddressesBecomeLinks() async throws {
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "link", "pageURL": "javascript:alert(1)"])
        #expect(await finish(in: session) == ["type": "failed", "reason": "invalid"])
    }

    @Test func aQuoteLinksBackToItsPlace() async throws {
        let session = session()
        let page = "https://example.com/essay#:~:text=Constraints,gift"
        let quote: JSONValue = ["type": "save", "kind": "quote", "title": "On limits", "text": " Constraints are a gift\n", "pageURL": .string(page)]
        _ = await session.reply(to: quote)
        let reply = await finish(in: session)
        #expect(reply["type"] == "saved")
        #expect(reply["title"] == "Constraints are a gift")
        let item = try #require(try store.allItems().first)
        #expect(item.text == "Constraints are a gift")
        #expect(item.title == "On limits")
        #expect(item.source.url?.absoluteString == page)
        #expect(ItemDetailText.address(try #require(item.source.url)) == "example.com/essay")
        _ = await session.reply(to: quote)
        #expect(await finish(in: session)["type"] == "duplicate")
        // The same words from another page.
        _ = await session.reply(to: ["type": "save", "kind": "quote", "text": "Constraints are a gift", "pageURL": "https://example.org/talk"])
        #expect(await finish(in: session)["type"] == "saved")
        #expect(ItemDetailText.pageNumber(try #require(URL(string: "https://example.com/a.pdf#page=4&zoom=2"))) == 4)
    }

    @Test func aColourIsSavedAsASwatch() async throws {
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "colour", "title": "Brushes", "text": "#a4502b", "pageURL": "https://example.com/brush"])
        let reply = await finish(in: session)
        #expect(reply["type"] == "saved")
        #expect(reply["colour"] == "#A4502B")
        #expect(reply["title"] == "#A4502B")
        let item = try #require(try store.allItems().first)
        #expect(item.type == .colour)
        #expect(item.palette == ["#A4502B"])
        #expect(item.source.url?.absoluteString == "https://example.com/brush")
        _ = await session.reply(to: ["type": "save", "kind": "colour", "text": "#A4502B"])
        #expect(await finish(in: session)["type"] == "duplicate")
        _ = await session.reply(to: ["type": "save", "kind": "colour", "text": "red"])
        #expect(await finish(in: session) == ["type": "failed", "reason": "invalid"])
    }

    @Test func aScreenshotIsSavedAsOne() async throws {
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "file", "screenshot": true, "title": "Brushes", "pageURL": "https://example.com/brush"])
        #expect(await finish([("original", try picture())], in: session)["type"] == "saved")
        let item = try #require(try store.allItems().first)
        #expect(item.type == .screenshot)
        #expect(item.source.url?.absoluteString == "https://example.com/brush")
    }

    @Test func aPostKeepsAllItsPhotos() async throws {
        let session = session()
        let page = "https://bsky.app/profile/jane.bsky.social/post/3abc"
        _ = await session.reply(to: [
            "type": "save", "kind": "post", "title": "Jane", "text": "Three studies in ochre", "pageURL": .string(page),
            "post": ["site": "Bluesky", "handle": "@jane.bsky.social", "postedAt": "2026-12-01T09:30:00.000Z"],
        ])
        let photos = try [picture(.jpeg, width: 40), picture(width: 50), picture(width: 60)]
        let reply = await finish([("original", photos[0]), ("extra", photos[1]), ("extra", Data("<html>".utf8)), ("extra", photos[2])], in: session)
        #expect(reply["type"] == "saved")
        #expect(reply["thumbnail"] != nil)
        let item = try #require(try store.allItems().first)
        #expect(item.type == .post)
        #expect(item.title == "Jane")
        #expect(item.text == "Three studies in ochre")
        #expect(item.post == PostDetails(site: "Bluesky", handle: "@jane.bsky.social", postedAt: try Date("2026-12-01T09:30:00Z", strategy: .iso8601)))
        // What isn't a picture is left out.
        #expect(item.originalFilename == "original.jpeg")
        #expect(item.extraFilenames == ["extra-1.png", "extra-2.png"])
        #expect(try store.fileURLs(for: item).map { try Data(contentsOf: $0) } == photos)
        #expect(CardContent(item: item, aspectRatio: 1) == .post(text: "Three studies in ochre", author: "Jane", site: "Bluesky", aspectRatio: 1, photos: 3))

        _ = await session.reply(to: ["type": "save", "kind": "post", "text": "x", "pageURL": .string(page + "#reply"), "post": ["site": "Bluesky"]])
        #expect(await finish(in: session)["type"] == "duplicate")
    }

    @Test func onlyPostsHaveExtraFiles() async throws {
        let session = session()
        _ = await session.reply(to: ["type": "save", "kind": "file", "pageURL": "https://example.com"])
        #expect(await session.reply(to: ["type": "file", "role": "extra"]) == ["type": "failed", "reason": "invalid"])
        // A post needs words or a picture.
        _ = await session.reply(to: ["type": "save", "kind": "post", "pageURL": "https://example.com/p", "post": ["site": "X"]])
        #expect(await finish(in: session) == ["type": "failed", "reason": "invalid"])
    }

    // MARK: - Tags and note

    /// The browser saves from its own process, which the app's own lock can't see.
    @Test func anEditWaitsForAnotherProcess() async throws {
        let item = try await store.create(Item(type: .note, text: "Words"))
        // Another opening of the folder is locked out just as another process would be.
        let folder = open(store.rootURL.path, O_RDONLY)
        #expect(flock(folder, LOCK_EX) == 0)
        let store = store
        let edit = Task.detached { try store.edit(itemID: item.id) { $0.tags = ["late"] } }
        try await Task.sleep(for: .milliseconds(200))
        #expect(try store.item(id: item.id).tags.isEmpty)
        close(folder)
        #expect(try await edit.value.tags == ["late"])
    }

    @Test func tagsAndANoteCanBeAdded() async throws {
        try await store.create(Item(type: .note, text: "Older", tags: ["Lettering"]))
        let session = session()
        let id = try #require(await save(try picture(), in: session)["id"])
        #expect(await session.reply(to: ["type": "tags"]) == ["type": "tags", "tags": ["Lettering"]])
        // The library's own spelling is used.
        #expect(await session.reply(to: ["type": "addTag", "id": id, "tag": "#lettering"]) == ["type": "edited", "tags": ["Lettering"]])
        #expect(await session.reply(to: ["type": "addTag", "id": id, "tag": "poster"]) == ["type": "edited", "tags": ["Lettering", "poster"]])
        #expect(await session.reply(to: ["type": "removeTag", "id": id, "tag": "Lettering"]) == ["type": "edited", "tags": ["poster"]])
        _ = await session.reply(to: ["type": "note", "id": id, "text": " Try this weight \n"])

        let item = try store.item(id: #require(id.string.flatMap(UUID.init(uuidString:))))
        #expect(item.tags == ["poster"])
        #expect(item.note == "Try this weight")
        #expect(item.inInbox)
        #expect(await session.reply(to: ["type": "note", "id": id, "text": "Late", "deadline": 1000]) == ["type": "failed", "reason": "library"])
        #expect(try store.item(id: item.id).note == "Try this weight")
        // Changed in the app since, so a late try from the card leaves it alone.
        #expect(await session.reply(to: ["type": "note", "id": id, "text": "Old", "known": [""]]) == ["type": "failed", "reason": "changed"])
        #expect(await session.reply(to: ["type": "note", "id": id, "text": "Newer", "known": ["", "Try this weight"]])?.object?["type"] == "edited")
        _ = await session.reply(to: ["type": "note", "id": id, "text": ""])
        #expect(try store.item(id: item.id).note == nil)
    }

    @Test func notesAreFoundBySearch() async throws {
        let item = try await store.create(Item(type: .image, title: "Poster", note: "for the Kyoto cover"))
        let index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        try index.sync()
        #expect(try index.search("kyoto") == [item.id])
    }

    // MARK: - Connection

    @Test func messagesKeepTheirLengthInFront() throws {
        let pipe = Pipe()
        try BrowserHost.write(["type": "tags", "tags": ["é"]], to: pipe.fileHandleForWriting)
        try pipe.fileHandleForWriting.close()
        let data = try #require(BrowserHost.readMessage(from: pipe.fileHandleForReading))
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == ["type": "tags", "tags": ["é"]])
        #expect(BrowserHost.readMessage(from: pipe.fileHandleForReading) == nil)
    }

    @Test func chromeIsToldWhereSomewhereIs() throws {
        let chromeFolder = folder.url.appending(path: "Chrome", directoryHint: .isDirectory)
        let file = chromeFolder.appending(path: "NativeMessagingHosts/com.rcurio.nen.json")
        let program = URL(filePath: "/Applications/Somewhere.app/Contents/MacOS/Somewhere")
        // Nothing is made for a Mac without Chrome.
        BrowserConnection.register(program: program, chromeFolder: chromeFolder)
        #expect(!FileManager.default.fileExists(atPath: chromeFolder.path))

        try FileManager.default.createDirectory(at: chromeFolder, withIntermediateDirectories: true)
        BrowserConnection.register(program: URL(filePath: "/private/var/folders/x/AppTranslocation/y/Somewhere"), chromeFolder: chromeFolder)
        #expect(!FileManager.default.fileExists(atPath: file.path))

        BrowserConnection.register(program: program, chromeFolder: chromeFolder)
        let manifest = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: file)).object
        #expect(manifest?["path"]?.string == program.path)
        #expect(manifest?["description"]?.string == "Saves to Somewhere")
        #expect(manifest?["allowed_origins"] == .strings(["chrome-extension://\(BrowserConnection.extensionID)/"]))
    }

    @Test func onlyChromeStartsTheHost() {
        #expect(BrowserConnection.isLaunch(["Somewhere", BrowserConnection.origin]))
        #expect(!BrowserConnection.isLaunch(["Somewhere"]))
        #expect(!BrowserConnection.isLaunch(["Somewhere", "mcp"]))
        #expect(BrowserHost.run(arguments: ["Somewhere", "chrome-extension://someoneelse/"]) == 1)
    }
}
