import AppKit
import Testing
@testable import Somewhere

/// A browser that exists only in the test: it answers the questions for its front tab and keeps what it was asked.
private final class FakeBrowser: AppleEventSending, @unchecked Sendable {
    enum Answer {
        case text(String)
        /// AppleScript's `missing value`.
        case missing
        /// The browser replied with an error.
        case refusal(Int)
        /// Nothing came back at all.
        case silence(Int)
    }

    private let permission: OSStatus
    private let address: Answer
    private let title: Answer
    private let lock = NSLock()
    private var asked: [NSAppleEventDescriptor] = []
    private var onMainThread = false

    init(permission: Int = 0, address: Answer = .text("https://example.com/brush"), title: Answer = .text("Brushes")) {
        self.permission = OSStatus(permission)
        self.address = address
        self.title = title
    }

    var questions: [NSAppleEventDescriptor] { lock.withLock { asked } }
    var wasAskedOnMainThread: Bool { lock.withLock { onMainThread } }

    func permission(toAutomate processID: pid_t) -> OSStatus {
        lock.withLock { onMainThread = onMainThread || Thread.isMainThread }
        return permission
    }

    func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        lock.withLock {
            asked.append(event)
            onMainThread = onMainThread || Thread.isMainThread
        }
        let reply = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEAnswer), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        switch event.wantedProperty == OSType(pName) ? title : address {
        case .text(let text):
            reply.setParam(NSAppleEventDescriptor(string: text), forKeyword: AEKeyword(keyDirectObject))
        case .missing:
            reply.setParam(NSAppleEventDescriptor(typeCode: fourCharacters("msng")), forKeyword: AEKeyword(keyDirectObject))
        case .refusal(let code):
            reply.setParam(NSAppleEventDescriptor(int32: Int32(code)), forKeyword: AEKeyword(keyErrorNumber))
        case .silence(let code):
            throw NSError(domain: NSOSStatusErrorDomain, code: code)
        }
        return reply
    }
}

private func fourCharacters(_ text: String) -> OSType {
    text.utf8.reduce(0) { $0 << 8 | OSType($1) }
}

private extension NSAppleEventDescriptor {
    var object: NSAppleEventDescriptor? { paramDescriptor(forKeyword: AEKeyword(keyDirectObject)) }
    var wantedProperty: OSType? { object?.key?.typeCodeValue }
    var key: NSAppleEventDescriptor? { forKeyword(AEKeyword(keyAEKeyData)) }
    var container: NSAppleEventDescriptor? { forKeyword(AEKeyword(keyAEContainer)) }
    var kind: OSType? { forKeyword(AEKeyword(keyAEDesiredClass))?.typeCodeValue }
    var form: OSType? { forKeyword(AEKeyword(keyAEKeyForm))?.enumCodeValue }
}

struct BrowserTabReaderTests {
    private func read(_ browser: FakeBrowser, bundleID: String? = "com.google.Chrome") async -> BrowserTabResult {
        await BrowserTabReader(events: browser).frontTab(bundleID: bundleID, processID: 1)
    }

    // MARK: - Which browser

    @Test(arguments: [
        ("com.apple.Safari", BrowserTerms.safari), ("com.apple.SafariTechnologyPreview", .safari),
        ("com.google.Chrome", .chromium), ("com.google.Chrome.beta", .chromium), ("com.google.Chrome.canary", .chromium),
        ("org.chromium.Chromium", .chromium), ("com.brave.Browser", .chromium), ("com.microsoft.edgemac", .chromium),
        ("com.vivaldi.Vivaldi", .chromium), ("company.thebrowser.Browser", .arc),
    ])
    func eachBrowserIsAskedInItsOwnTerms(bundleID: String, terms: BrowserTerms) {
        #expect(BrowserTerms(bundleID: bundleID) == terms)
        #expect(BrowserTabReader.isSupported(bundleID: bundleID))
    }

    @Test(arguments: ["com.apple.Notes", "org.mozilla.firefox", "com.google.Chrome.app.abcdef", "", nil])
    func otherAppsAreNeverAsked(bundleID: String?) async {
        let browser = FakeBrowser()
        #expect(await read(browser, bundleID: bundleID) == .unsupportedApp)
        #expect(browser.questions.isEmpty)
        #expect(!BrowserTabReader.isSupported(bundleID: bundleID))
    }

    // MARK: - The question

    @Test(arguments: [
        (BrowserTerms.safari, "cwin", "cTab", "pURL"), (.chromium, "cwin", "acTa", "URL "), (.arc, "WiND", "acTa", "URL "),
    ])
    func theQuestionPointsAtTheFrontTab(terms: BrowserTerms, window: String, tab: String, url: String) throws {
        let event = terms.question(terms.url, to: 1)
        #expect(event.eventClass == fourCharacters("core"))
        #expect(event.eventID == fourCharacters("getd"))

        let address = try #require(event.object)
        #expect(address.descriptorType == fourCharacters("obj "))
        #expect(address.kind == fourCharacters("prop"))
        #expect(address.key?.typeCodeValue == fourCharacters(url))
        let front = try #require(address.container)
        #expect(front.kind == fourCharacters("prop"))
        #expect(front.key?.typeCodeValue == fourCharacters(tab))
        let first = try #require(front.container)
        #expect(first.kind == fourCharacters(window))
        #expect(first.form == fourCharacters("indx"))
        #expect(first.key?.int32Value == 1)
        #expect(first.container?.descriptorType == fourCharacters("null"))
    }

    // MARK: - The answer

    @Test func theAddressAndTitleAreRead() async throws {
        let browser = FakeBrowser(title: .text("  Brushes\n and ink "))
        let url = try #require(URL(string: "https://example.com/brush"))
        #expect(await read(browser) == .tab(BrowserTab(url: url, title: "Brushes and ink")))
        #expect(browser.questions.map(\.wantedProperty) == [fourCharacters("URL "), fourCharacters("pnam")])
    }

    @Test @MainActor func theMainThreadNeverWaits() async {
        let browser = FakeBrowser()
        _ = await read(browser)
        #expect(!browser.wasAskedOnMainThread)
    }

    @Test func aPageWithoutATitleIsStillRead() async throws {
        let url = try #require(URL(string: "https://example.com/brush"))
        for title in [FakeBrowser.Answer.missing, .refusal(-1728), .silence(-1712)] {
            #expect(await read(FakeBrowser(title: title)) == .tab(BrowserTab(url: url, title: "")))
        }
    }

    @Test func aBrowserWithNothingOpenHasNoTab() async {
        for address in [FakeBrowser.Answer.missing, .text(""), .refusal(-1728), .refusal(-1719), .silence(-1728)] {
            #expect(await read(FakeBrowser(address: address)) == .noTab)
        }
    }

    @Test func refusedPermissionStopsBeforeAsking() async {
        for status in [-1743, -1744] {
            let browser = FakeBrowser(permission: status)
            #expect(await read(browser) == .notAllowed)
            #expect(browser.questions.isEmpty)
        }
        // Turned off between the check and the question.
        #expect(await read(FakeBrowser(address: .silence(-1743))) == .notAllowed)
    }

    @Test func aBrowserThatQuitOrIsStuckFails() async {
        #expect(await read(FakeBrowser(permission: -600)) == .failed)
        #expect(await read(FakeBrowser(address: .silence(-1712))) == .failed)
        #expect(await read(FakeBrowser(address: .refusal(-10000))) == .failed)
    }
}

struct PageSaverTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let safari = FrontmostApp(name: "Safari", bundleID: "com.apple.Safari")

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func save(_ browser: FakeBrowser = FakeBrowser(), from app: FrontmostApp? = nil) async -> PageSaveResult {
        await PageSaver(reader: BrowserTabReader(events: browser))
            .save(from: app ?? safari, processID: 1, in: store, ownBundleID: "com.rcurio.Nen")
    }

    @Test func thePageBecomesALinkInUnsorted() async throws {
        let result = await save()
        let item = try #require(try store.allItems().first)
        #expect(result == .saved(item))
        #expect(result.note == .saved(.inbox))
        #expect(item.type == .link)
        #expect(item.title == "Brushes")
        #expect(item.inInbox)
        #expect(item.source == ItemSource(appName: "Safari", bundleID: "com.apple.Safari", url: URL(string: "https://example.com/brush")))
    }

    @Test func aPageInTheLibraryIsNotSavedTwice() async throws {
        _ = await save()
        let first = try #require(try store.allItems().first)
        // Another part of the page is the same page, whichever browser it is in.
        let again = await save(
            FakeBrowser(address: .text("https://example.com/brush#ink")), from: FrontmostApp(name: "Arc", bundleID: "company.thebrowser.Browser")
        )
        #expect(again == .alreadySaved(first))
        #expect(again.note == .alreadySaved)
        #expect(try store.allItems() == [first])

        // Some sites keep their pages after the "#".
        guard case .saved = await save(FakeBrowser(address: .text("https://example.com/brush#/ink"))) else {
            Issue.record("Another page was taken for the same one")
            return
        }
        #expect(try store.allItems().count == 2)
    }

    @Test func aPageInTheTrashIsSavedAfresh() async throws {
        _ = await save()
        let first = try #require(try store.allItems().first)
        try store.trash(itemID: first.id)
        guard case .saved(let second) = await save() else {
            Issue.record("A link in the Trash counted as saved")
            return
        }
        #expect(second.id != first.id)
        #expect(try store.allItems().map(\.id) == [second.id])
        #expect(try store.readItems().trashed.map(\.id) == [first.id])
    }

    /// A picture from a page is not the page.
    @Test func onlyALinkCountsAsThePage() async throws {
        try await store.create(Item(type: .quote, text: "Ink", source: ItemSource(url: URL(string: "https://example.com/brush"))))
        guard case .saved = await save() else {
            Issue.record("A quote counted as its page")
            return
        }
    }

    @Test(arguments: ["chrome://settings/", "file:///Users/someone/page.html", "about:blank", "favorites://", "javascript:alert(1)"])
    func onlyWebPagesAreSaved(address: String) async throws {
        let result = await save(FakeBrowser(address: .text(address)))
        #expect(result == .notWebPage)
        #expect(result.note == .problem("Somewhere can’t save this page"))
        #expect(try store.allItems().isEmpty)
    }

    @Test func anAppThatIsNotABrowserIsNamed() async throws {
        let result = await save(from: FrontmostApp(name: "Notes", bundleID: "com.apple.Notes"))
        #expect(result.note == .problem("Somewhere can’t save pages from Notes"))
        #expect(try store.allItems().isEmpty)
    }

    @Test func somewhereInFrontHasNoPage() async {
        let result = await save(from: FrontmostApp(name: "Somewhere", bundleID: "com.rcurio.Nen"))
        #expect(result.note == .problem("No page to save"))
    }

    @Test func eachReasonIsSaid() async throws {
        #expect(await save(FakeBrowser(permission: -1743)).note == .automationOff(browser: "Safari"))
        #expect(await save(FakeBrowser(address: .missing)).note == .problem("No page to save"))
        #expect(await save(FakeBrowser(address: .silence(-1712))).note == .problem("Couldn’t save this page"))
        #expect(try store.allItems().isEmpty)
    }
}
