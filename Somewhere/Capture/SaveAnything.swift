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
    }

    /// Text comes first: selecting some says more than having a page open does.
    static func step(selection: Selection, isBrowser: Bool) -> Step {
        if case .text(let text) = selection, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .saveQuote(text) }
        return isBrowser ? .savePage : .openPanel
    }

    func save() {
        // Pressed again while an app is slow to say what is selected.
        guard !isLooking else { return }
        // Read before anything appears, so it is the app the user was looking at.
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              CapturePanel.shared.panel?.isKeyWindow != true else {
            openPanel()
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
            case .savePage: PageCapture.shared.savePage(in: app) { [self] in openPanel() }
            case .openPanel: openPanel()
            }
        }
    }

    private func openPanel() {
        AppActions.shared.perform(.showCapturePanel)
    }
}
