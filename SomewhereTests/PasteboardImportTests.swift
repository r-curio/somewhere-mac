import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

struct PasteboardImportTests {
    let safari = FrontmostApp(name: "Safari", bundleID: "com.apple.Safari")
    let finder = FrontmostApp(name: "Finder", bundleID: "com.apple.finder")
    let now = Date(timeIntervalSince1970: 1_765_000_000)

    private func plan(
        _ contents: PasteboardContents,
        to destination: ImportDestination = .inbox,
        from app: FrontmostApp? = nil
    ) -> ImportPlan {
        PasteboardImport.plan(for: contents, destination: destination, sourceApp: app, ownBundleID: "com.rcurio.Nen", now: now)
    }

    private func file(_ name: String, bytes: Int64 = 1_000, promised: Bool = false) -> DroppedFile {
        DroppedFile(url: URL(filePath: "/tmp/\(name)"), byteCount: bytes, isPromised: promised)
    }

    // MARK: - Files

    @Test(arguments: [
        ("photo.jpg", ItemType.image),
        ("drawing.PNG", .image),
        ("poster.heic", .image),
        ("logo.svg", .image),
        ("loop.gif", .gif),
        ("clip.mov", .video),
        ("clip.mp4", .video),
        ("Report.pdf", .pdf),
    ])
    func filesBecomeItemsOfTheirType(name: String, type: ItemType) throws {
        let result = plan(PasteboardContents(files: [file(name)]), from: finder)
        #expect(result.refusals.isEmpty)
        let candidate = try #require(result.candidates.first)
        #expect(candidate.item.type == type)
        #expect(candidate.original == .file(URL(filePath: "/tmp/\(name)"), fileExtension: (name as NSString).pathExtension))
        #expect(candidate.item.inInbox)
        #expect(candidate.item.spaceIDs.isEmpty)
        #expect(candidate.item.source == ItemSource(appName: "Finder", bundleID: "com.apple.finder"))
        #expect(candidate.item.createdAt == now)
    }

    @Test(arguments: [("#a4502b", "#A4502B"), (" #A52\n", "#AA5522"), ("facade", nil), ("#12345", nil), ("#a4502b is nice", nil)])
    func hexCodesBecomeSwatches(text: String, hex: String?) throws {
        #expect(PasteboardImport.hexColour(text) == hex)
        let result = plan(PasteboardContents(text: text))
        let item = try #require(result.candidates.first).item
        #expect(item.type == (hex == nil ? .note : .colour))
        if let hex { #expect(item.text == hex && item.palette == [hex]) }
    }

    @Test func pdfsAreTitledByTheirFileName() throws {
        let result = plan(PasteboardContents(files: [file("Annual Report.pdf")]))
        #expect(try #require(result.candidates.first).item.title == "Annual Report")
    }

    @Test func plainTextFilesBecomeNotes() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "idea.txt")
        try "  Warm colours for the spring launch\n".write(to: url, atomically: true, encoding: .utf8)

        let result = plan(PasteboardContents(files: [DroppedFile(url: url, byteCount: 40)]))
        let candidate = try #require(result.candidates.first)
        #expect(candidate.item.type == .note)
        #expect(candidate.item.text == "Warm colours for the spring launch")
        #expect(candidate.original == nil)
    }

    @Test func severalFilesBecomeSeveralItems() {
        let result = plan(PasteboardContents(files: [file("a.png"), file("b.gif"), file("c.mov")]))
        #expect(result.candidates.map(\.item.type) == [.image, .gif, .video])
        #expect(Set(result.candidates.map(\.item.id)).count == 3)
    }

    @Test func filesFromFinderHaveNoSourceURL() throws {
        let contents = PasteboardContents(files: [file("photo.jpg")], webURL: URL(string: "https://example.com/photo.jpg"))
        let candidate = try #require(plan(contents).candidates.first)
        #expect(candidate.item.source.url == nil)
    }

    @Test func fileTypeComesFromItsContentTypeWhenGiven() throws {
        // A browser promise written with no extension, typed from its contents.
        let promised = DroppedFile(url: URL(filePath: "/tmp/download"), byteCount: 10, contentType: .png, isPromised: true)
        let source = URL(string: "https://example.com/image?id=4")!
        let candidate = try #require(plan(PasteboardContents(files: [promised], webURL: source)).candidates.first)
        #expect(candidate.item.type == .image)
        #expect(candidate.item.source.url == source)
        #expect(candidate.original == .file(URL(filePath: "/tmp/download"), fileExtension: "png"))
    }

    @Test func unknownContentTypeIsRefused() {
        let data = DroppedFile(url: URL(filePath: "/tmp/blob"), byteCount: 10, contentType: .data)
        #expect(plan(PasteboardContents(files: [data])).refusals == [.unsupported(name: "blob")])
    }

    // MARK: - Browsers

    @Test func browserDraggedPictureKeepsItsSourceURL() throws {
        // Safari and Chrome promise the picture's file and put its address alongside.
        let source = URL(string: "https://example.com/images/poster.jpg")!
        let contents = PasteboardContents(files: [file("poster.jpg", promised: true)], webURL: source, text: source.absoluteString)
        let candidate = try #require(plan(contents, from: safari).candidates.first)
        #expect(candidate.item.type == .image)
        #expect(candidate.item.source == ItemSource(appName: "Safari", bundleID: "com.apple.Safari", url: source))
    }

    @Test func copiedPictureKeepsItsSourceURL() throws {
        let source = URL(string: "https://example.com/loop.gif")!
        let contents = PasteboardContents(image: DroppedImage(data: Data([1, 2, 3]), type: .gif), webURL: source)
        let candidate = try #require(plan(contents, from: safari).candidates.first)
        #expect(candidate.item.type == .gif)
        #expect(candidate.item.source.url == source)
        #expect(candidate.original == .data(Data([1, 2, 3]), fileExtension: "gif"))
    }

    @Test func copiedPictureWithoutAddressHasNoSourceURL() throws {
        let contents = PasteboardContents(image: DroppedImage(data: Data([1]), type: .png))
        let candidate = try #require(plan(contents).candidates.first)
        #expect(candidate.item.type == .image)
        #expect(candidate.item.source.url == nil)
        #expect(candidate.original == .data(Data([1]), fileExtension: "png"))
    }

    // MARK: - Links and text

    @Test func linkBecomesALinkItemWithItsTitle() throws {
        let url = URL(string: "https://example.com/article")!
        let contents = PasteboardContents(webURL: url, webURLTitle: " A calm article ", text: url.absoluteString)
        let candidate = try #require(plan(contents, from: safari).candidates.first)
        #expect(candidate.item.type == .link)
        #expect(candidate.item.title == "A calm article")
        #expect(candidate.item.source.url == url)
        #expect(candidate.original == nil)
    }

    @Test func pastedAddressBecomesALink() throws {
        let candidate = try #require(plan(PasteboardContents(text: " https://example.com/a?b=c \n")).candidates.first)
        #expect(candidate.item.type == .link)
        #expect(candidate.item.source.url == URL(string: "https://example.com/a?b=c"))
    }

    @Test func textBecomesANote() throws {
        let candidate = try #require(plan(PasteboardContents(text: "Look at https://example.com later\n")).candidates.first)
        #expect(candidate.item.type == .note)
        #expect(candidate.item.text == "Look at https://example.com later")
        #expect(candidate.item.source.url == nil)
    }

    @Test func nonWebAddressesAreNotLinks() throws {
        let contents = PasteboardContents(webURL: URL(string: "mailto:someone@example.com"), text: "mailto:someone@example.com")
        let candidate = try #require(plan(contents).candidates.first)
        #expect(candidate.item.type == .note)
    }

    // MARK: - Destination and source app

    @Test func dropOnASpaceSavesStraightIntoIt() throws {
        let space = UUID()
        let candidate = try #require(plan(PasteboardContents(files: [file("photo.jpg")]), to: .space(space)).candidates.first)
        #expect(candidate.item.spaceIDs == [space])
        #expect(!candidate.item.inInbox)
    }

    @Test func somewhereIsNeverTheSourceApp() throws {
        let somewhere = FrontmostApp(name: "Somewhere", bundleID: "com.rcurio.Nen")
        let candidate = try #require(plan(PasteboardContents(text: "A note"), from: somewhere).candidates.first)
        #expect(candidate.item.source == ItemSource())
    }

    // MARK: - Refusals

    @Test(arguments: ["Notes.pages", "Archive.zip", "Folder", "song.mp3"])
    func unsupportedFilesAreRefused(name: String) {
        let result = plan(PasteboardContents(files: [file(name)]))
        #expect(result.candidates.isEmpty)
        #expect(result.refusals == [.unsupported(name: name)])
        #expect(ImportFeedback(plan: result) == .message("Somewhere can’t save “\(name)”"))
    }

    @Test func filesOverTheCapAreRefused() {
        let result = plan(PasteboardContents(files: [file("long.gif", bytes: 100_000_001)]))
        #expect(result.candidates.isEmpty)
        #expect(result.refusals == [.tooLarge(name: "long.gif")])
        #expect(ImportFeedback(plan: result) == .message("“long.gif” is over 100 MB"))
    }

    @Test func filesAtTheCapAreSaved() {
        let result = plan(PasteboardContents(files: [file("short.gif", bytes: 100_000_000)]))
        #expect(result.candidates.count == 1)
        #expect(ImportFeedback(plan: result) == .saved)
    }

    @Test func videosHaveNoCap() {
        let result = plan(PasteboardContents(files: [file("long.mov", bytes: 5_000_000_000)]))
        #expect(result.candidates.map(\.item.type) == [.video])
        #expect(ImportFeedback(plan: result) == .saved)
    }

    @Test func supportedFilesAreSavedAlongsideRefusedOnes() {
        let result = plan(PasteboardContents(files: [file("a.png"), file("b.mp3"), file("c.zip")]))
        #expect(result.candidates.map(\.item.type) == [.image])
        #expect(result.refusals.count == 2)
        #expect(ImportFeedback(plan: result) == .message("Saved 1, couldn’t save 2 files"))
    }

    @Test func savingSomeAndRefusingOneNamesIt() {
        let result = plan(PasteboardContents(files: [file("a.png"), file("b.gif"), file("Archive.zip")]))
        #expect(ImportFeedback(plan: result) == .message("Saved 2, couldn’t save “Archive.zip”"))
    }

    @Test func refusingEveryFileSaysSo() {
        let result = plan(PasteboardContents(files: [file("a.mp3"), file("b.zip")]))
        #expect(ImportFeedback(plan: result) == .message("Somewhere can’t save these files"))
    }

    @Test func emptyOrBlankContentsAreRefused() {
        #expect(plan(PasteboardContents()).refusals == [.nothingToSave])
        #expect(plan(PasteboardContents(text: "  \n ")).refusals == [.nothingToSave])
        #expect(ImportFeedback(plan: plan(PasteboardContents())) == .message("Somewhere can’t save this"))
    }

    @Test func oversizedCopiedPictureIsRefused() {
        let big = DroppedImage(data: Data(count: 100_000_001), type: .png)
        let result = plan(PasteboardContents(image: big))
        #expect(result.refusals == [.tooLarge(name: nil)])
        #expect(ImportFeedback(plan: result) == .message("This picture is over 100 MB"))
    }
}
