import Foundation
import OSLog

enum QuoteSaveResult: Equatable, Sendable {
    case saved(Item)
    case alreadySaved(Item)
    case noText
    case failed

    /// What the user is told.
    var note: SaveNote {
        switch self {
        case .saved: .saved(.inbox)
        case .alreadySaved: .alreadySaved
        case .noText: .problem(String(localized: "No selected text to save"))
        case .failed: .problem(String(localized: "Couldn’t save this quote"))
        }
    }
}

/// Turns selected words into a quote in Unsorted, with the app they came from and, in a browser, the page.
struct QuoteSaver: Sendable {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "QuoteCapture")
    /// The same as for a quote from the Chrome extension.
    static let maxTextLength = 100_000

    var reader = BrowserTabReader()

    func save(
        _ text: String, from app: FrontmostApp?, processID: pid_t?, in store: LibraryStore,
        ownBundleID: String? = Bundle.main.bundleIdentifier
    ) async -> QuoteSaveResult {
        // Its own punctuation stays. A picture among the words leaves a mark that means nothing without it.
        let words = String(
            text.replacingOccurrences(of: "\u{FFFC}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxTextLength)
        )
        guard !words.isEmpty else { return .noText }

        var item = Item(type: .quote, text: words, source: Screenshot.makeItem(source: app, ownBundleID: ownBundleID).source)
        // Without the page, as when Automation is off, the quote is still worth having.
        if let app, let processID, BrowserTabReader.isSupported(bundleID: app.bundleID),
           case .tab(let tab) = await reader.frontTab(bundleID: app.bundleID, processID: processID) {
            item.title = tab.title
            item.source.url = PasteboardImport.webAddress(tab.url)
        }
        let page = item.source.url
        do {
            let kept = try await store.create(item, matchingExisting: { $0.isQuote(words, from: page) })
            return kept.id == item.id ? .saved(kept) : .alreadySaved(kept)
        } catch {
            Self.logger.error("Could not save a quote: \(error)")
            return .failed
        }
    }
}
