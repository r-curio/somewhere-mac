import AppKit
import Testing
@testable import Somewhere

/// A browser that exists only in the test, with one page open.
private struct OnePageBrowser: AppleEventSending {
    var permission = noErr
    var address = "https://example.com/brush"

    func permission(toAutomate processID: pid_t) -> OSStatus { permission }

    func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        let reply = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEAnswer), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        let wanted = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue
        let answer = wanted == OSType(pName) ? "Brushes" : address
        reply.setParam(NSAppleEventDescriptor(string: answer), forKeyword: AEKeyword(keyDirectObject))
        return reply
    }
}

struct QuoteSaverTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let notes = FrontmostApp(name: "Notes", bundleID: "com.apple.Notes")
    private let safari = FrontmostApp(name: "Safari", bundleID: "com.apple.Safari")

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func save(_ text: String, from app: FrontmostApp?, browser: OnePageBrowser = OnePageBrowser()) async -> QuoteSaveResult {
        await QuoteSaver(reader: BrowserTabReader(events: browser))
            .save(text, from: app, processID: 1, in: store, ownBundleID: "com.rcurio.Nen")
    }

    @Test func wordsBecomeAQuoteWithTheirApp() async throws {
        let result = await save("  “Less, but better.”\n", from: notes)
        let item = try #require(try store.allItems().first)
        #expect(result == .saved(item))
        #expect(result.note == .saved(.inbox))
        #expect(item.type == .quote)
        #expect(item.text == "“Less, but better.”", "its own punctuation stays")
        #expect(item.inInbox)
        #expect(item.source == ItemSource(appName: "Notes", bundleID: "com.apple.Notes"))
    }

    @Test func linesInsideTheQuoteStay() async throws {
        _ = await save("Old pond—\n\nfrog leaps in;\u{FFFC}\nwater’s sound.", from: notes)
        #expect(try store.allItems().first?.text == "Old pond—\n\nfrog leaps in;\nwater’s sound.")
    }

    @Test func aBrowserGivesThePageToo() async throws {
        _ = await save("Ink", from: safari)
        let item = try #require(try store.allItems().first)
        #expect(item.title == "Brushes")
        #expect(item.source == ItemSource(appName: "Safari", bundleID: "com.apple.Safari", url: URL(string: "https://example.com/brush")))
    }

    @Test func aQuoteIsSavedEvenWithoutItsPage() async throws {
        _ = await save("Ink", from: safari, browser: OnePageBrowser(permission: OSStatus(errAEEventNotPermitted)))
        _ = await save("Paper", from: safari, browser: OnePageBrowser(address: "file:///Users/someone/book.pdf"))
        let items = try store.allItems()
        #expect(items.count == 2)
        #expect(items.allSatisfy { $0.source.url == nil && $0.source.bundleID == "com.apple.Safari" })
    }

    @Test func theSameWordsAreSavedOncePerPage() async throws {
        guard case .saved(let first) = await save("Ink", from: safari) else {
            Issue.record("Not saved")
            return
        }
        #expect(await save("Ink", from: safari, browser: OnePageBrowser(address: "https://example.com/brush#top")) == .alreadySaved(first))
        guard case .saved = await save("Ink", from: safari, browser: OnePageBrowser(address: "https://example.com/pen")) else {
            Issue.record("The same words on another page are another quote")
            return
        }
        guard case .saved = await save("Ink", from: notes) else {
            Issue.record("A quote without a page is not the one from a page")
            return
        }
        #expect(try store.allItems().count == 3)
    }

    @Test func bookAppsAddACitationThatIsNotTheQuote() {
        let books = "“Ink is patient.”\n\nExcerpt From\nOn Ink\nA. Writer\nThis material may be protected by copyright."
        let kindle = "Ink is patient.\n\nWriter, A.. On Ink (p. 12). Press. Kindle Edition. "
        #expect(QuoteSaver.withoutCitation(books, bundleID: "com.apple.iBooksX") == "Ink is patient.")
        #expect(QuoteSaver.withoutCitation(kindle, bundleID: "com.amazon.Lassen").trimmingCharacters(in: .newlines) == "Ink is patient.")
        #expect(QuoteSaver.withoutCitation(kindle, bundleID: "com.apple.Notes") == kindle, "other apps are left alone")
        #expect(QuoteSaver.withoutCitation("“Ink”", bundleID: "com.apple.iBooksX") == "“Ink”")
    }

    @Test(arguments: ["", " \n\t ", "\u{FFFC}"])
    func nothingSelectedSavesNothing(text: String) async throws {
        let result = await save(text, from: notes)
        #expect(result.note == .problem("No selected text to save"))
        #expect(try store.allItems().isEmpty)
    }
}

@MainActor
struct ClipboardCopyTests {
    private func pasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        return pasteboard
    }

    @Test func everythingComesBack() throws {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        let first = NSPasteboardItem(), second = NSPasteboardItem()
        first.setString("Words", forType: .string)
        first.setData(Data([1, 2, 3]), forType: .init("com.example.private"))
        second.setString("https://example.com", forType: .URL)
        board.writeObjects([first, second])

        let kept = try #require(ClipboardCopy(of: board))
        board.clearContents()
        board.setString("The quote", forType: .string)
        kept.restore(to: board)

        #expect(board.pasteboardItems?.count == 2)
        #expect(board.pasteboardItems?.first?.string(forType: .string) == "Words")
        #expect(board.pasteboardItems?.first?.data(forType: .init("com.example.private")) == Data([1, 2, 3]))
        #expect(board.pasteboardItems?.last?.string(forType: .URL) == "https://example.com")
    }

    @Test func anEmptyClipboardStaysEmpty() throws {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        let kept = try #require(ClipboardCopy(of: board))
        board.setString("The quote", forType: .string)
        kept.restore(to: board)
        #expect(board.string(forType: .string) == nil)
    }

    /// It couldn't be put back, so nothing may be copied over it.
    @Test func aClipboardThatCannotBeReadIsNotTouched() {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        let provider = SilentProvider()
        let item = NSPasteboardItem()
        item.setDataProvider(provider, forTypes: [.tiff])
        board.writeObjects([item])
        #expect(ClipboardCopy(of: board) == nil)
    }

    @Test func copiedWordsAreTheSelection() {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        board.setString("Ink", forType: .string)
        #expect(SelectionReader.selectedText(copiedTo: board) == "Ink")
    }

    @Test func aFileInFinderIsNotSelectedText() {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("file:///tmp/Report.pdf", forType: .fileURL)
        item.setString("Report.pdf", forType: .string)
        board.writeObjects([item])
        #expect(SelectionReader.selectedText(copiedTo: board) == nil)
    }

    @Test(arguments: [true, false])
    func theLineACodeEditorCopiesByItselfIsNotSelected(isFromEmptySelection: Bool) throws {
        let board = pasteboard()
        defer { board.releaseGlobally() }
        let details = "vscode-editor-data{\"version\":1,\"isFromEmptySelection\":\(isFromEmptySelection)}"
        let item = NSPasteboardItem()
        item.setString("let ink = 1\n", forType: .string)
        item.setData(try #require(details.data(using: .utf16LittleEndian)), forType: .init("org.chromium.web-custom-data"))
        board.writeObjects([item])
        #expect(SelectionReader.selectedText(copiedTo: board) == (isFromEmptySelection ? nil : "let ink = 1\n"))
    }
}

/// An app that promised to put something on the clipboard and never does.
private final class SilentProvider: NSObject, NSPasteboardItemDataProvider {
    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {}
}

@MainActor
struct QuoteServiceTests {
    /// What Info.plist promises macOS has to exist here, or the menu item does nothing.
    @Test func theMenuItemHasSomethingToCall() throws {
        let services = try #require(Bundle.main.object(forInfoDictionaryKey: "NSServices") as? [[String: Any]])
        let service = try #require(services.first)
        #expect((service["NSMenuItem"] as? [String: String])?["default"] == "Save Quote to Somewhere")
        #expect(service["NSPortName"] as? String == "Somewhere")
        #expect(service["NSRequiredContext"] as? [String: Any] != nil)
        let message = try #require(service["NSMessage"] as? String)
        #expect(QuoteCapture.shared.responds(to: Selector("\(message):userData:error:")))
    }

    @Test func aKeyIsFoundForCopying() throws {
        let code = try #require(KeyboardLayout.keyCode(for: "c"))
        #expect(KeyboardLayout.keyCode(for: "v") != code)
        #expect(KeyboardLayout.keyCode(for: "字") == nil)
    }
}
