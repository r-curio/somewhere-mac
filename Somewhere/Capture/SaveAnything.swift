import AppKit

/// One shortcut for everything: it saves the selected text, or else the page in the browser, or else
/// opens the capture panel.
@MainActor
final class SaveAnything {
    static let shared = SaveAnything()

    private var isLooking = false

    static func register() {
        AppActions.shared.setHandler(for: .saveAnything) { shared.save() }
    }

    enum Step: Equatable {
        case saveQuote(String)
        case savePage
        case openPanel
        /// Text may be selected in a browser, and saving the page would look as if it had been kept.
        case sayQuoteFailed
    }

    /// Text comes first: selecting some says more than having a page open does.
    static func step(selection: Selection, isBrowser: Bool) -> Step {
        switch selection {
        case .text(let text):
            let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Clicking the address bar selects the address, which means the page.
            if words.isEmpty || isBrowser && isAddress(words) { break }
            return .saveQuote(text)
        case .unreadable where isBrowser: return .sayQuoteFailed
        case .nothing, .unreadable: break
        }
        return isBrowser ? .savePage : .openPanel
    }

    /// Browsers often leave out the https://.
    private static func isAddress(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace) else { return false }
        if PasteboardImport.webAddress(in: text) != nil { return true }
        let range = NSRange(text.startIndex..., in: text)
        let link = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue).firstMatch(in: text, range: range)
        return link?.range == range && link?.url.flatMap(PasteboardImport.webAddress) != nil
    }

    func save() {
        // Pressed again while an app is slow to say what is selected.
        guard !isLooking else { return }
        // Read before anything appears, so it is the app the user was looking at.
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              CapturePanel.shared.panel?.isKeyWindow != true else {
            CapturePanel.shared.show()
            return
        }
        // Asked once. Without the permission everything but selected text can still be saved.
        if AccessibilityPermission.nextStep() == .askSystem {
            AccessibilityPermission.request()
            return
        }
        isLooking = true
        Task {
            defer { isLooking = false }
            let selection = AccessibilityPermission.nextStep() == .capture ? await SelectionReader.quick.selection(in: app) : .nothing
            switch Self.step(selection: selection, isBrowser: BrowserTabReader.isSupported(bundleID: app.bundleIdentifier)) {
            case .saveQuote(let text): await QuoteCapture.shared.save(text, from: app)
            case .savePage: PageCapture.shared.savePage(in: app) { [self] in openPanel(over: app) }
            case .openPanel: openPanel(over: app)
            case .sayQuoteFailed: SaveNotifier.shared.post(QuoteSaveResult.failed.note)
            }
        }
    }

    /// Not over another app, where the user may be typing by now.
    private func openPanel(over app: NSRunningApplication) {
        guard NSWorkspace.shared.frontmostApplication == app else { return }
        CapturePanel.shared.show()
    }
}
