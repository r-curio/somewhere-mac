import AppKit
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

/// Drives the real panel, with a library of its own.
@MainActor
@Suite(.serialized)
struct CapturePanelTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let capture: CapturePanel
    private let safari = FrontmostApp(name: "Safari", bundleID: "com.apple.Safari")

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        capture = CapturePanel(target: DropImporter.Target(destination: .inbox, store: store))
    }

    private func open(source: FrontmostApp? = nil) throws -> (CaptureDraft, NSTextView) {
        capture.open(CaptureDraft(source: source))
        let draft = try #require(capture.draft)
        return (draft, try #require(capture.panel?.firstResponder as? NSTextView))
    }

    private func savedItems(count: Int = 1) async throws -> [Item] {
        for _ in 0..<100 {
            let items = (try? store.allItems()) ?? []
            if items.count >= count { return items }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try store.allItems()
    }

    private func pasteboard(_ fill: (NSPasteboard) throws -> Void) rethrows -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        try fill(pasteboard)
        return pasteboard
    }

    // MARK: - Typing

    @Test func opensReadyToTypeOverOtherApps() throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        let panel = try #require(capture.panel)
        #expect(panel.isVisible)
        #expect(panel.canBecomeKey)
        #expect(panel.level == .floating)
        #expect(panel.hasShadow)
        #expect(panel.styleMask.contains(.nonactivatingPanel), "the app underneath stays in front")
        #expect(panel.frame.width == SomewhereSpacing.s9 * 7)
        #expect(textView.isEditable)
        #expect(!draft.canSave)
    }

    @Test func returnSavesTheWordsAsANote() async throws {
        let (draft, textView) = try open(source: safari)
        textView.insertText("Ink before paper", replacementRange: textView.selectedRange())
        #expect(draft.text == "Ink before paper")
        textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))

        #expect(capture.panel == nil, "it closes at once")
        let item = try #require(try await savedItems().first)
        #expect(item.type == .note)
        #expect(item.text == "Ink before paper")
        #expect(item.inInbox)
        #expect(item.source == ItemSource(appName: "Safari", bundleID: "com.apple.Safari"))
    }

    @Test func optionReturnStartsANewLine() throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        textView.insertText("One", replacementRange: textView.selectedRange())
        textView.doCommand(by: #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)))
        textView.insertText("Two", replacementRange: textView.selectedRange())
        #expect(capture.panel != nil)
        #expect(draft.text == "One\nTwo")
    }

    @Test func escapeClosesWithoutSaving() async throws {
        let (_, textView) = try open()
        textView.insertText("Never mind", replacementRange: textView.selectedRange())
        textView.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        #expect(capture.panel == nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect((try? store.allItems())?.isEmpty != false)
    }

    @Test func nothingIsSavedWhileItIsEmpty() throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        textView.insertText("  \n ", replacementRange: textView.selectedRange())
        textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(!draft.canSave)
        #expect(capture.panel != nil)
    }

    @Test(arguments: [("https://example.com/brush", ItemType.link), ("#a4502b", .colour)])
    func anAddressOrAColourIsSavedAsOne(text: String, type: ItemType) async throws {
        let (_, textView) = try open()
        textView.insertText(text, replacementRange: textView.selectedRange())
        textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(try await savedItems().map(\.type) == [type])
    }

    /// The last syllable in Korean, or a phrase in Japanese, is marked until the input method is done with it.
    @Test func wordsStillBeingComposedAreKept() async throws {
        let (draft, textView) = try open()
        textView.insertText("안", replacementRange: textView.selectedRange())
        textView.setMarkedText("녕", selectedRange: NSRange(location: 1, length: 0), replacementRange: textView.selectedRange())
        #expect(textView.hasMarkedText())
        #expect(draft.text == "안녕")
        capture.save()
        #expect(try await savedItems().first?.text == "안녕")
    }

    @Test func theSourceCanBeTakenOff() async throws {
        let (draft, textView) = try open(source: safari)
        draft.removeSource()
        textView.insertText("Mine", replacementRange: textView.selectedRange())
        capture.save()
        #expect(try await savedItems().first?.source == ItemSource())
    }

    @Test func aLongNoteGrowsThePanelDownwardsThenScrolls() async throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        let panel = try #require(capture.panel)
        let start = panel.frame
        textView.insertText(Array(repeating: "Line", count: 8).joined(separator: "\n"), replacementRange: textView.selectedRange())
        try await Task.sleep(for: .milliseconds(100))
        #expect(panel.frame.height > start.height)
        #expect(abs(panel.frame.maxY - start.maxY) < 1, "the first line stays where it was")
        textView.insertText(String(repeating: "\nLine", count: 80), replacementRange: textView.selectedRange())
        #expect(draft.editorHeight == CaptureMetrics.maxEditorHeight)
    }

    // MARK: - Paste and drop

    @Test func pastedWordsAndAddressesGoInTheField() throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        textView.insertText("See", replacementRange: textView.selectedRange())
        #expect(capture.take(pasteboard { $0.setString(" this ", forType: .string) }, isDrop: false))
        #expect(capture.take(pasteboard {
            $0.declareTypes([.URL, .string], owner: nil)
            $0.setString("https://example.com/", forType: .URL)
            $0.setString("https://example.com/", forType: .string)
        }, isDrop: false))
        #expect(draft.text == "See this https://example.com/")
        #expect(capture.panel != nil)
    }

    @Test func aPastedPictureIsSavedWithTheWordsTypedFirst() async throws {
        let file = folder.url.appending(path: "poster.png")
        try Fixtures.writeImage(width: 40, height: 20, to: file)
        let data = try Data(contentsOf: file)
        let (_, textView) = try open(source: safari)
        textView.insertText("For the cover", replacementRange: textView.selectedRange())
        #expect(capture.take(pasteboard { $0.setData(data, forType: .png) }, isDrop: false))

        #expect(capture.panel == nil)
        let item = try #require(try await savedItems().first)
        #expect(item.type == .image)
        #expect(item.note == "For the cover")
        #expect(item.inInbox)
    }

    @Test func droppedFilesAreSavedAtOnce() async throws {
        let picture = folder.url.appending(path: "poster.png"), words = folder.url.appending(path: "idea.txt")
        try Fixtures.writeImage(width: 40, height: 20, to: picture)
        try "A quiet library".write(to: words, atomically: true, encoding: .utf8)
        let (_, textView) = try open()
        textView.insertText("Both", replacementRange: textView.selectedRange())
        #expect(capture.take(pasteboard { $0.writeObjects([picture as NSURL, words as NSURL]) }, isDrop: true))

        let items = try await savedItems(count: 2)
        #expect(items.first { $0.type == .image }?.note == "Both")
        #expect(items.first { $0.type == .note }?.text == "Both\n\nA quiet library")
    }

    @Test func aDroppedLinkKeepsItsTitle() async throws {
        _ = try open()
        #expect(capture.take(pasteboard {
            $0.declareTypes([.URL, .init("public.url-name"), .string], owner: nil)
            $0.setString("https://example.com/brush", forType: .URL)
            $0.setString("Brushes", forType: .init("public.url-name"))
            $0.setString("https://example.com/brush", forType: .string)
        }, isDrop: true))
        let item = try #require(try await savedItems().first)
        #expect(item.type == .link)
        #expect(item.title == "Brushes")
    }

    @Test func droppedWordsGoInTheField() throws {
        let (draft, _) = try open()
        defer { capture.close() }
        #expect(capture.take(pasteboard { $0.setString("Dragged", forType: .string) }, isDrop: true))
        #expect(draft.text == "Dragged")
    }

    @Test func wordsComeBackWhenTheyCouldNotBeKept() async throws {
        let file = folder.url.appending(path: "song.mp3")
        try Data([1, 2, 3]).write(to: file)
        let (_, textView) = try open()
        textView.insertText("Do not lose me", replacementRange: textView.selectedRange())
        #expect(capture.take(pasteboard { $0.writeObjects([file as NSURL]) }, isDrop: true))
        #expect(capture.panel == nil)
        for _ in 0..<100 where capture.panel == nil { try await Task.sleep(for: .milliseconds(50)) }
        defer { capture.close() }
        #expect(capture.draft?.text == "Do not lose me")
        #expect((capture.panel?.firstResponder as? NSTextView)?.string == "Do not lose me")
    }

    /// The first save can fail long after, when a file it waited for never came.
    @Test func wordsWaitForTheNoteBeingWritten() async throws {
        let file = folder.url.appending(path: "song.mp3")
        try Data([1, 2, 3]).write(to: file)
        let (_, first) = try open()
        first.insertText("First", replacementRange: first.selectedRange())
        #expect(capture.take(pasteboard { $0.writeObjects([file as NSURL]) }, isDrop: true))
        let (draft, second) = try open()
        defer { capture.close() }
        second.insertText("Second", replacementRange: second.selectedRange())
        try await Task.sleep(for: .milliseconds(500))
        #expect(capture.draft === draft, "the note being written stays")

        second.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(capture.draft?.text == "First")
        #expect(try await savedItems().map(\.text) == ["Second"])
    }

    @Test func aPasteComesFromTheAppOnTheChipUnlessAnotherSaysSo() async throws {
        let file = folder.url.appending(path: "poster.png")
        try Fixtures.writeImage(width: 40, height: 20, to: file)
        let data = try Data(contentsOf: file)

        _ = try open(source: safari)
        #expect(capture.take(pasteboard { $0.setData(data, forType: .png) }, isDrop: false))
        #expect(try await savedItems().first?.source.bundleID == "com.apple.Safari")

        // Opened over Somewhere, so with no chip to take off.
        _ = try open()
        let declared = pasteboard {
            $0.setData(data, forType: .png)
            $0.setString("com.apple.Preview", forType: .init("org.nspasteboard.source"))
        }
        #expect(capture.take(declared, isDrop: false))
        #expect(try await savedItems(count: 2).contains { $0.source.bundleID == "com.apple.Preview" })

        let (draft, _) = try open(source: safari)
        draft.removeSource()
        #expect(capture.take(declared, isDrop: false))
        #expect(try await savedItems(count: 3).filter { $0.source.bundleID == nil }.count == 1)
    }

    @Test func aPastedLineBreakGoesInTheField() throws {
        let (draft, textView) = try open()
        defer { capture.close() }
        textView.insertText("One", replacementRange: textView.selectedRange())
        #expect(capture.take(pasteboard { $0.setString("\n", forType: .string) }, isDrop: false))
        #expect(draft.text == "One\n")
        #expect(capture.panel != nil)
    }

    @Test func anEmptyPasteboardIsRefused() throws {
        _ = try open()
        defer { capture.close() }
        #expect(!capture.take(pasteboard { _ in }, isDrop: false))
        #expect(capture.panel != nil)
    }
}

struct CaptureWordsTests {
    private let picture = DroppedImage(data: Data([1]), type: .png)

    /// Cells copied in a spreadsheet come with a picture of themselves.
    @Test func wordsWinOverAPictureOfThem() {
        #expect(PasteboardContents(image: picture, text: "Q1\tQ2").words(isDrop: false) == "Q1\tQ2")
    }

    @Test func aPictureCopiedWithItsAddressIsAPicture() {
        let contents = PasteboardContents(image: picture, webURL: URL(string: "https://example.com/a.png"), text: "https://example.com/a.png")
        #expect(contents.words(isDrop: false) == nil)
        #expect(contents.words(isDrop: true) == nil)
    }

    @Test func filesAreNeverWords() {
        let contents = PasteboardContents(files: [DroppedFile(url: URL(filePath: "/tmp/a.png"))], text: "a.png")
        #expect(contents.words(isDrop: false) == nil)
    }
}
