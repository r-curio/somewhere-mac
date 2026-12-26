import AppKit
import KeyboardShortcuts

/// The global shortcuts Somewhere registers, with their default key combinations.
///
/// There are two to learn. Option-Command-S saves whatever makes sense where you are
/// (`SaveAnything`), and Option-Command-4 takes a screenshot, next to macOS's own Shift-Command-4.
/// macOS leaves both free, but they do hide an app's own, such as Save a Copy in Photoshop or
/// Heading 4 in Google Docs. The rest have no keys until someone who wants them adds some.
/// Users can change or clear each one in Settings.
enum SomewhereShortcut: String, CaseIterable, Sendable {
    case saveAnything
    case screenshot
    case capturePanel
    case savePage
    case saveQuote

    /// The KeyboardShortcuts name, which is also the key the user's choice is stored under.
    var name: KeyboardShortcuts.Name {
        switch self {
        case .saveAnything: .saveAnything
        case .capturePanel: .capturePanel
        case .screenshot: .screenshot
        case .savePage: .savePage
        case .saveQuote: .saveQuote
        }
    }

    /// The combination used until the user changes or clears it.
    var defaultShortcut: KeyboardShortcuts.Shortcut? {
        switch self {
        case .saveAnything: .init(.s, modifiers: [.option, .command])
        case .screenshot: .init(.four, modifiers: [.option, .command])
        case .capturePanel, .savePage, .saveQuote: nil
        }
    }

    /// What pressing the shortcut does.
    var action: AppAction {
        switch self {
        case .saveAnything: .saveAnything
        case .capturePanel: .showCapturePanel
        case .screenshot: .takeScreenshot
        case .savePage: .savePage
        case .saveQuote: .saveQuote
        }
    }
}

extension SomewhereShortcut {
    private static let clearedKey = "ClearedOldShortcutDefaults"
    private static let movedKey = "MovedScreenshotDefault"
    private static let oldScreenshotDefault = KeyboardShortcuts.Shortcut(.s, modifiers: [.control, .option, .command])

    /// Where KeyboardShortcuts keeps the choice: JSON, or `false` once cleared.
    var storageKey: String { "KeyboardShortcuts_\(rawValue)" }

    /// KeyboardShortcuts stores a default the first time Somewhere runs, so a change in the code
    /// doesn't reach a Mac that ran it before. Call before anything reads a shortcut.
    static func moveDefaults(in defaults: UserDefaults = .standard) {
        moveScreenshotDefault(in: defaults)
        clearOldDefaults(in: defaults)
    }

    /// Takes the old keys, ⌃⌥⌘ and a letter, off what `saveAnything` now does by itself. Keys the user
    /// chose stay. Runs once, so the old ones can be chosen again.
    static func clearOldDefaults(in defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: clearedKey) else { return }
        defaults.set(true, forKey: clearedKey)
        let old: [(SomewhereShortcut, KeyboardShortcuts.Key)] = [(.capturePanel, .k), (.savePage, .l), (.saveQuote, .t)]
        for (action, key) in old where action.stored(in: defaults) == .init(key, modifiers: [.control, .option, .command]) {
            defaults.set(false, forKey: action.storageKey)
        }
        // Two actions on one shortcut would both run, and the one the user chose comes first.
        let new = saveAnything.defaultShortcut
        if defaults.object(forKey: saveAnything.storageKey) == nil, allCases.contains(where: { $0.stored(in: defaults) == new }) {
            defaults.set(false, forKey: saveAnything.storageKey)
        }
    }

    /// Moves a Mac that still has the first screenshot default, ⌃⌥⌘S, to ⌥⌘4.
    /// Runs once: anyone who picks ⌃⌥⌘S after that keeps it.
    static func moveScreenshotDefault(in defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: movedKey) else { return }
        defaults.set(true, forKey: movedKey)
        guard
            let new = screenshot.defaultShortcut,
            screenshot.stored(in: defaults) == oldScreenshotDefault,
            // Two actions on one shortcut would both run.
            !allCases.contains(where: { $0.stored(in: defaults) == new }),
            let data = try? JSONEncoder().encode(new)
        else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: screenshot.storageKey)
    }

    private func stored(in defaults: UserDefaults) -> KeyboardShortcuts.Shortcut? {
        guard let json = defaults.string(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: Data(json.utf8))
    }
}

extension KeyboardShortcuts.Name {
    static let saveAnything = Self(SomewhereShortcut.saveAnything.rawValue, initial: SomewhereShortcut.saveAnything.defaultShortcut)
    static let capturePanel = Self(SomewhereShortcut.capturePanel.rawValue, initial: SomewhereShortcut.capturePanel.defaultShortcut)
    static let screenshot = Self(SomewhereShortcut.screenshot.rawValue, initial: SomewhereShortcut.screenshot.defaultShortcut)
    static let savePage = Self(SomewhereShortcut.savePage.rawValue, initial: SomewhereShortcut.savePage.defaultShortcut)
    static let saveQuote = Self(SomewhereShortcut.saveQuote.rawValue, initial: SomewhereShortcut.saveQuote.defaultShortcut)
}
