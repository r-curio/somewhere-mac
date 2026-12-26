import AppKit
import OSLog

/// Saves the page in the browser in front (#9), when its shortcut is pressed.
@MainActor
final class PageCapture {
    static let shared = PageCapture()

    private var isSaving = false

    static func register() {
        AppActions.shared.setHandler(for: .savePage) {
            shared.savePage(in: NSWorkspace.shared.frontmostApplication)
        }
    }

    /// `ifNoPage` runs instead of telling the user, when there is nothing on the web in front.
    func savePage(in app: NSRunningApplication?, ifNoPage: (@MainActor () -> Void)? = nil) {
        // Pressed again while macOS asks for permission, or while a browser is slow to answer.
        guard !isSaving else { return }
        guard let app else {
            Self.show(.noPage, in: nil)
            return
        }
        let source = FrontmostApp(name: app.localizedName, bundleID: app.bundleIdentifier)
        let processID = app.processIdentifier
        isSaving = true
        Task {
            defer { isSaving = false }
            let store = try? LibraryStore(rootURL: LibraryStore.currentRootURL())
            guard let store else {
                Self.show(.failed, in: nil)
                return
            }
            let result = await PageSaver().save(from: source, processID: processID, in: store)
            if case .saved(let item) = result { LinkReader.fill(item, in: store) }
            if let ifNoPage, result == .noPage || result == .notWebPage {
                ifNoPage()
            } else {
                Self.show(result, in: store)
            }
        }
    }

    private static func show(_ result: PageSaveResult, in store: LibraryStore?) {
        switch result {
        case .saved:
            CapturePanels.showSaved(thumbnail: nil)
        case .alreadySaved(let item):
            // Wisp keeps still, since nothing new was saved.
            SaveNotifier.shared.post(result.note, thumbnail: store.flatMap { DropImporter.thumbnailImage(for: item, in: $0) })
        default:
            SaveNotifier.shared.post(result.note)
        }
    }
}

enum PageSaveResult: Equatable, Sendable {
    case saved(Item)
    case alreadySaved(Item)
    /// The browser has no page open, or Somewhere itself is in front.
    case noPage
    /// A page only the browser can open, such as its settings, or a file on this Mac.
    case notWebPage
    case unsupportedApp(String?)
    case notAllowed(browser: String?)
    case failed

    /// What the user is told.
    var note: SaveNote {
        switch self {
        case .saved: .saved(.inbox)
        case .alreadySaved: .alreadySaved
        case .noPage: .problem(String(localized: "No page to save"))
        case .unsupportedApp(let name?): .problem(String(localized: "Somewhere can’t save pages from \(name)"))
        case .notWebPage, .unsupportedApp(nil): .problem(String(localized: "Somewhere can’t save this page"))
        case .notAllowed(let browser): .automationOff(browser: browser ?? String(localized: "your browser"))
        case .failed: .problem(String(localized: "Couldn’t save this page"))
        }
    }
}

/// Turns a browser's front tab into a link in Unsorted, by the same rules as one that is dropped or pasted.
struct PageSaver: Sendable {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "PageCapture")

    var reader = BrowserTabReader()

    func save(
        from app: FrontmostApp, processID: pid_t, in store: LibraryStore, ownBundleID: String? = Bundle.main.bundleIdentifier
    ) async -> PageSaveResult {
        if let bundleID = app.bundleID, bundleID == ownBundleID { return .noPage }
        let tab: BrowserTab
        switch await reader.frontTab(bundleID: app.bundleID, processID: processID) {
        case .tab(let found): tab = found
        case .noTab: return .noPage
        case .unsupportedApp: return .unsupportedApp(app.name)
        case .notAllowed: return .notAllowed(browser: app.name)
        case .failed: return .failed
        }

        guard let url = PasteboardImport.webAddress(tab.url) else { return .notWebPage }
        let plan = PasteboardImport.plan(
            for: PasteboardContents(webURL: url, webURLTitle: tab.title),
            destination: .inbox, sourceApp: app, ownBundleID: ownBundleID
        )
        guard let item = plan.candidates.first?.item else { return .notWebPage }
        do {
            let kept = try await store.create(item, matchingExisting: { $0.isLink(to: url) })
            return kept.id == item.id ? .saved(kept) : .alreadySaved(kept)
        } catch {
            Self.logger.error("Could not save a page: \(error)")
            return .failed
        }
    }
}
