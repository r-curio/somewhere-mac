import AppKit
import Observation

/// Where you are in Settings: whether it is open, the page, the pages before and after it, and
/// the search. The library underneath keeps its own place.
@MainActor
@Observable
final class SettingsNavigation {
    private(set) var isOpen = false
    /// The pages visited since Settings opened, and the one shown.
    private var visited = [SettingsPage.general]
    private var position = 0

    var query = "" { didSet { if query != oldValue { highlighted = results.first?.id } } }
    /// The result Return opens.
    private(set) var highlighted: Setting.ID?
    /// The setting a result was opened for, until its page has scrolled to it.
    var revealed: Setting.ID?
    /// Goes up each time the search field should take the keyboard.
    private(set) var searchFocusRequests = 0

    /// Keys for a control on the page that has the keyboard. Returns false to let them go on.
    @ObservationIgnored var pageKeys: ((LibraryKey) -> Bool)?

    @ObservationIgnored let recorder = ShortcutRecorder()

    var page: SettingsPage { visited[position] }
    var isSearching: Bool { !query.allSatisfy(\.isWhitespace) }
    var results: [Setting] { Setting.matching(query) }
    var canGoForward: Bool { !isSearching && position < visited.count - 1 }

    /// Opens on General. Does nothing while it is already open, so ⌘, never loses your page.
    func open() {
        guard !isOpen else { return }
        visited = [.general]
        position = 0
        query = ""
        revealed = nil
        isOpen = true
    }

    /// Back to the library.
    func close() {
        guard isOpen else { return }
        leavePage()
        isOpen = false
    }

    func show(_ page: SettingsPage) {
        leavePage()
        guard page != self.page else { return }
        visited = visited[...position] + [page]
        position += 1
    }

    /// Opens a search result on its page.
    func show(_ setting: Setting) {
        show(setting.page)
        revealed = setting.id
    }

    /// The page before, or the library from the first one. Leaves a search first.
    func goBack() {
        if isSearching {
            query = ""
        } else if position > 0 {
            leavePage()
            position -= 1
        } else {
            close()
        }
    }

    func goForward() {
        guard canGoForward else { return }
        leavePage()
        position += 1
    }

    func moveHighlight(by offset: Int) {
        let ids = results.map(\.id)
        guard !ids.isEmpty else { return }
        let current = highlighted.flatMap(ids.firstIndex) ?? 0
        highlighted = ids[min(max(current + offset, 0), ids.count - 1)]
    }

    func openHighlighted() {
        guard let setting = results.first(where: { $0.id == highlighted }) else { return }
        show(setting)
    }

    /// Acts on a key pressed in the window while nothing is being typed. Returns false to let
    /// the key go on to macOS.
    func handle(_ key: LibraryKey, modifiers: NSEvent.ModifierFlags) -> Bool {
        // The recorder takes every key, Esc included.
        guard !recorder.isRecording else { return false }
        switch key {
        case .character("f") where modifiers == .command: searchFocusRequests += 1
        case .escape where isSearching: query = ""
        case .escape: close()
        default: return modifiers.isDisjoint(with: [.command, .shift]) && pageKeys?(key) == true
        }
        return true
    }

    private func leavePage() {
        recorder.stop()
        query = ""
        revealed = nil
    }
}
