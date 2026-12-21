import AppKit
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

/// Reads real pasteboards set up the way browsers and Finder fill them.
@MainActor
struct PasteboardReaderTests {
    private func withPasteboard(_ body: (NSPasteboard) throws -> Void) rethrows {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        try body(pasteboard)
    }

    private func pngData() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 2), flipped: false) { rect in
            NSColor.orange.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
    }

    @Test func browserPictureCopyKeepsTheAddressAndPrefersPNG() throws {
        try withPasteboard { pasteboard in
            let png = try pngData()
            let tiff = try #require(NSImage(data: png)?.tiffRepresentation)
            pasteboard.declareTypes([.URL, .tiff, .png], owner: nil)
            pasteboard.setString("https://example.com/poster.png", forType: .URL)
            pasteboard.setData(tiff, forType: .tiff)
            pasteboard.setData(png, forType: .png)

            #expect(PasteboardReader.canRead(pasteboard))
            let contents = PasteboardReader.read(pasteboard)
            #expect(contents.webURL == URL(string: "https://example.com/poster.png"))
            #expect(contents.image == DroppedImage(data: png, type: .png))
            #expect(contents.files.isEmpty)

            let plan = PasteboardImport.plan(for: contents, destination: .inbox, sourceApp: nil, ownBundleID: nil)
            #expect(plan.candidates.first?.item.type == .image)
            #expect(plan.candidates.first?.item.source.url == URL(string: "https://example.com/poster.png"))
        }
    }

    @Test func tiffOnlyPicturesAreKeptAsPNG() throws {
        try withPasteboard { pasteboard in
            let tiff = try #require(NSImage(data: try pngData())?.tiffRepresentation)
            pasteboard.setData(tiff, forType: .tiff)
            let image = try #require(PasteboardReader.prepared(PasteboardReader.read(pasteboard)).image)
            #expect(image.type == .png)
            #expect(NSImage(data: image.data)?.size == NSSize(width: 4, height: 2))
        }
    }

    @Test func finderFilesAreReadWithTheirSize() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Somewhere-\(UUID().uuidString).png")
        let png = try pngData()
        try png.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try withPasteboard { pasteboard in
            pasteboard.writeObjects([url as NSURL])
            let contents = PasteboardReader.prepared(PasteboardReader.read(pasteboard))
            #expect(contents.files.map(\.url.standardizedFileURL) == [url.standardizedFileURL])
            #expect(contents.files.first?.byteCount == Int64(png.count))
            #expect(contents.files.first?.isPromised == false)
            #expect(contents.webURL == nil)
            #expect(contents.files.first?.contentType == .png)
        }
    }

    @Test func fileReferenceURLsAreResolvedToPaths() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Somewhere-\(UUID().uuidString).png")
        try pngData().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        // Asked for through Objective-C: bridging to Swift's URL would turn it back into a path.
        let reference = try #require(
            (url as NSURL).perform(#selector(NSURL.fileReferenceURL))?.takeUnretainedValue() as? NSURL
        )
        #expect(reference.absoluteString?.contains("/.file/id=") == true)
        try withPasteboard { pasteboard in
            pasteboard.writeObjects([reference])
            let contents = PasteboardReader.prepared(PasteboardReader.read(pasteboard))
            let file = try #require(contents.files.first)
            #expect(file.url.lastPathComponent == url.lastPathComponent)
            #expect(file.contentType == .png)

            let plan = PasteboardImport.plan(for: contents, destination: .inbox, sourceApp: nil, ownBundleID: nil)
            #expect(plan.refusals.isEmpty)
            #expect(plan.candidates.first?.item.type == .image)
            #expect(plan.candidates.first?.original == .file(file.url, fileExtension: "png"))
        }
    }

    @Test func extensionlessPromisedPicturesAreTypedFromTheirContents() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Somewhere-\(UUID().uuidString)")
        try pngData().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = PasteboardReader.inspected(DroppedFile(url: url, isPromised: true))
        #expect(file.contentType == .png)
        #expect(file.byteCount > 0)

        let contents = PasteboardContents(files: [file], webURL: URL(string: "https://example.com/image?id=4"))
        let plan = PasteboardImport.plan(for: contents, destination: .inbox, sourceApp: nil, ownBundleID: nil)
        #expect(plan.candidates.first?.item.type == .image)
        #expect(plan.candidates.first?.item.source.url == URL(string: "https://example.com/image?id=4"))
        #expect(plan.candidates.first?.original == .file(url, fileExtension: "png"))
    }

    @Test func declaredSourceAppIsUsed() {
        withPasteboard { pasteboard in
            pasteboard.declareTypes([.string, NSPasteboard.PasteboardType("org.nspasteboard.source")], owner: nil)
            pasteboard.setString("A note", forType: .string)
            pasteboard.setString("com.apple.Safari", forType: NSPasteboard.PasteboardType("org.nspasteboard.source"))
            #expect(PasteboardReader.sourceApp(of: pasteboard)?.bundleID == "com.apple.Safari")
        }
    }

    @Test func linksAndTheirTitlesAreRead() {
        withPasteboard { pasteboard in
            pasteboard.declareTypes([.URL, NSPasteboard.PasteboardType("public.url-name"), .string], owner: nil)
            pasteboard.setString("https://example.com/article", forType: .URL)
            pasteboard.setString("A calm article", forType: NSPasteboard.PasteboardType("public.url-name"))
            pasteboard.setString("https://example.com/article", forType: .string)
            let contents = PasteboardReader.read(pasteboard)
            #expect(contents.webURL == URL(string: "https://example.com/article"))
            #expect(contents.webURLTitle == "A calm article")
        }
    }

    @Test func plainTextIsRead() {
        withPasteboard { pasteboard in
            pasteboard.setString("A note to self", forType: .string)
            #expect(PasteboardReader.canRead(pasteboard))
            #expect(PasteboardReader.read(pasteboard).text == "A note to self")
        }
    }

    @Test func otherContentIsNotAccepted() {
        withPasteboard { pasteboard in
            pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("com.example.private"))
            #expect(!PasteboardReader.canRead(pasteboard))
        }
    }
}
