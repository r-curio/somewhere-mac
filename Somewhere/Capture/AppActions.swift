import KeyboardShortcuts
import OSLog

/// Everything the menu bar menu and the global shortcuts can ask Somewhere to do.
enum AppAction: String, CaseIterable, Sendable {
    case openLibrary
    case saveAnything
    case showCapturePanel
    case takeScreenshot
    case savePage
    case saveQuote
    case openSettings
}

/// Routes menu items and global shortcuts to the features that handle them.
///
/// The features themselves arrive in later issues, which plug in with
/// `setHandler(for:_:)` when the app launches:
///
/// - `openLibrary`: the library window (#14)
/// - `saveAnything`: the selected text, the page in the browser, or the capture panel
/// - `showCapturePanel`: the capture panel (#7)
/// - `takeScreenshot`: screen-region capture (#8)
/// - `savePage`: the page in the browser in front (#9)
/// - `saveQuote`: selected-text capture (#10)
/// - `openSettings`: the Settings page in the library window (#29)
///
/// Until an action has a handler, performing it only logs that it isn't built yet.
@MainActor
final class AppActions {
    static let shared = AppActions()

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "AppActions")

    private var handlers: [AppAction: @MainActor () -> Void] = [:]
    private var registeredShortcuts = false

    func setHandler(for action: AppAction, _ handler: @escaping @MainActor () -> Void) {
        handlers[action] = handler
    }

    func hasHandler(for action: AppAction) -> Bool {
        handlers[action] != nil
    }

    func perform(_ action: AppAction) {
        guard let handler = handlers[action] else {
            Self.logger.notice("\(action.rawValue, privacy: .public) has no handler yet")
            return
        }
        handler()
    }

    /// Starts listening for Somewhere's global shortcuts. Safe to call more than once.
    func registerGlobalShortcuts() {
        guard !registeredShortcuts else { return }
        registeredShortcuts = true

        for shortcut in SomewhereShortcut.allCases {
            let action = shortcut.action
            KeyboardShortcuts.onKeyUp(for: shortcut.name) { [weak self] in
                self?.perform(action)
            }
        }
    }
}
