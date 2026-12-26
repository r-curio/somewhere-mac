import AppKit
import ApplicationServices

/// Saves the words selected in any app as a quote (#10), from its shortcut or the Services menu.
///
/// The Services menu hands the words over, so it needs no permission. The shortcut has to fetch them,
/// which macOS allows once Somewhere is turned on in Accessibility.
@MainActor
final class QuoteCapture: NSObject {
    static let shared = QuoteCapture()

    /// Whether macOS has passed on words from the Services menu since Somewhere opened.
    private(set) var hasServedRequest = false
    private var isSaving = false

    static func register() {
        AppActions.shared.setHandler(for: .saveQuote) { shared.saveSelection() }
    }

    /// Puts "Save Quote to Somewhere" to work. `NSServices` in Info.plist adds it to the menu.
    /// Call when the app finishes launching: a request can come at once.
    func installService() {
        NSApp.servicesProvider = self
        // Otherwise the item can wait for the next login to appear.
        NSUpdateDynamicServices()
    }

    // MARK: - The shortcut

    func saveSelection() {
        // Read before anything appears, so it is the app the user was looking at.
        guard !isSaving, let app = NSWorkspace.shared.frontmostApplication else { return }
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            show(.noText, in: nil)
            return
        }
        switch AccessibilityPermission.nextStep() {
        case .capture: break
        case .askSystem:
            AccessibilityPermission.request()
            return
        case .explainFix:
            CapturePanels.showAccessibilityOff()
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            guard let text = await SelectionReader().selectedText(in: app) else {
                show(.noText, in: nil)
                return
            }
            await save(text, from: app)
        }
    }

    // MARK: - The Services menu

    /// Named by `NSMessage` in Info.plist. The words are on `pasteboard`, which isn't the clipboard.
    @objc func saveQuote(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        hasServedRequest = true
        let app = NSWorkspace.shared.frontmostApplication
        guard let text = pasteboard.string(forType: .string) else {
            show(.noText, in: nil)
            return
        }
        Task { await save(text, from: app) }
    }

    // MARK: - Saving

    private func save(_ text: String, from app: NSRunningApplication?) async {
        guard let store = try? LibraryStore(rootURL: LibraryStore.currentRootURL()) else {
            show(.failed, in: nil)
            return
        }
        let source = app.map { FrontmostApp(name: $0.localizedName, bundleID: $0.bundleIdentifier) }
        show(await QuoteSaver().save(text, from: source, processID: app?.processIdentifier, in: store), in: store)
    }

    private func show(_ result: QuoteSaveResult, in store: LibraryStore?) {
        if case .saved = result {
            CapturePanels.showSaved(thumbnail: nil)
        } else {
            // Wisp keeps still, since nothing new was saved.
            SaveNotifier.shared.post(result.note)
        }
    }
}

/// The Accessibility permission, asked for the first time a quote is saved with the shortcut.
enum AccessibilityPermission {
    private static let askedKey = "accessibilityAsked"

    /// System Settings › Privacy & Security › Accessibility.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    static func nextStep(defaults: UserDefaults = .standard) -> PermissionStep {
        PermissionStep.next(hasAccess: AXIsProcessTrusted(), hasAskedBefore: defaults.bool(forKey: askedKey))
    }

    /// Shows the macOS prompt, which offers to open System Settings, and adds Somewhere to the list there.
    static func request(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: askedKey)
        // The value of `kAXTrustedCheckOptionPrompt`, a global that Swift 6 doesn't let through.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}
