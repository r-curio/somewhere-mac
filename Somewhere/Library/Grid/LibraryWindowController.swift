import AppKit
import os
import SwiftUI

/// Opens the library window for "Open library" and "Settings", and keeps
/// the grid current by watching the library folder while the window is open.
@MainActor
final class LibraryWindowController: NSObject, NSWindowDelegate {
    static let shared = LibraryWindowController()

    private var window: NSWindow?
    private var model: LibraryModel?
    private var watcher: LibraryWatcher?
    private var background: [any BackgroundWork] = []
    private var keys: LibraryKeyMonitor?
    private var buttons: WindowButtonPlacement?
    /// Kept here too, as the library can ask for it before the buttons are placed.
    private var buttonsLeading = LibraryMetrics.windowButtonsLeading { didSet { buttons?.leading = buttonsLeading } }
    /// The window being built. Opening it again meanwhile waits for this instead of building a second one.
    private var opening: Task<Void, Error>?
    private let rootURL: () async throws -> URL
    private let askAboutFailure: @MainActor () -> LibraryOpenFailure.Answer

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Library")

    /// Tests pass their own folder and answers.
    init(
        rootURL: @escaping () async throws -> URL = { try await LibraryWindowController.libraryRootURL() },
        askAboutFailure: @escaping @MainActor () -> LibraryOpenFailure.Answer = LibraryOpenFailure.ask
    ) {
        self.rootURL = rootURL
        self.askAboutFailure = askAboutFailure
    }

    /// Hooks the window up to `AppAction.openLibrary`. Called once when the app launches.
    static func registerHandler() {
        AppActions.shared.setHandler(for: .openLibrary) {
            Task { await shared.show() }
        }
        AppActions.shared.setHandler(for: .openSettings) {
            Task { await shared.show(settings: true) }
        }
        #if DEBUG
        // `-SomewhereOpenLibraryAtLaunch YES` opens the window straight away, for trying the grid.
        if UserDefaults.standard.bool(forKey: "SomewhereOpenLibraryAtLaunch") {
            Task { await shared.show() }
        }
        #endif
    }

    /// Shows the library, or the Settings page over it.
    func show(settings: Bool = false) async {
        if window == nil {
            let opening = self.opening ?? Task { try await makeWindowOrAsk() }
            self.opening = opening
            defer { self.opening = nil }
            do {
                try await opening.value
            } catch {
                // Already logged, and the user has been told.
                return
            }
        }
        if settings {
            // Keeps a name or title that is being typed.
            window?.makeFirstResponder(nil)
            // Popovers are windows of their own, and would stay in front of Settings.
            window?.childWindows?.filter { !$0.isSheet }.forEach { $0.close() }
            model?.settings.open()
        } else {
            model?.settings.close()
        }
        // The menu bar icon and global shortcuts open the library while another app is in front.
        NSApp.activate()
        let wasVisible = window?.isVisible ?? false
        window?.makeKeyAndOrderFront(nil)
        // AppKit gives a new window's keyboard to its first text field. The grid gets it
        // instead, so the arrow keys work at once and the search field stays at rest.
        if !wasVisible { window?.makeFirstResponder(nil) }
    }

    /// Builds the window. If that fails it says so, and tries again for as long as the user asks.
    private func makeWindowOrAsk() async throws {
        while true {
            do {
                return try await makeWindow()
            } catch {
                Self.logger.error("Could not open the library: \(error)")
                switch askAboutFailure() {
                case .tryAgain: continue
                case .showInFinder: LibraryFolder.showNearest(to: try? LibraryStore.currentRootURL())
                case .cancel: break
                }
                throw error
            }
        }
    }

    private func makeWindow() async throws {
        let store = LibraryStore.keepingItems(at: try await rootURL())
        let index = await Self.makeIndex(for: store)
        let meaning = SearchModel.shared
        let model = LibraryModel(store: store, index: index, meaning: meaning, defaults: .standard)
        model.section = .all
        model.history = PlaceHistory(startingAt: .all)
        var background: [any BackgroundWork] = [
            PaletteBackfill(store: store), TextBackfill.make(store: store), TitlesAndTags.make(store: store), Summaries.make(store: store),
            PageBackfill.make(store: store),
        ]
        if let index { background.append(await LookBackfill.make(store: store, index: index, didSave: { [weak model] in model?.indexChanged() })) }
        if let index, let meaning { background.append(SaveReading(store: store, index: index, model: meaning, didRead: { [weak model] in model?.searchChanged() })) }
        let watcher = LibraryWatcher(rootURL: store.rootURL) { [weak self, weak model] in
            Task { @MainActor in
                guard let model else { return }
                await model.reload()
                self?.background.forEach { $0.update(with: model.items) }
            }
        }
        try watcher.start()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1300, height: 840),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Somewhere")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        // The library is the main window, so it can take the whole screen.
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.minSize = NSSize(width: LibraryMetrics.sidebarWidth + SomewhereContainer.sm, height: SomewhereContainer.sm)
        window.contentView = LibraryDropView(model: model, store: store, dropState: LibraryDropState()) { [weak self] in
            self?.buttonsLeading = $0
        }
        window.setFrameAutosaveName("NenLibrary")
        if !window.setFrameUsingName("NenLibrary") {
            window.center()
        }
        window.delegate = self

        self.window = window
        self.model = model
        Self.dress(window, in: .daylight)
        buttons = WindowButtonPlacement(window: window, leading: buttonsLeading)
        self.watcher = watcher
        self.background = background
        keys = LibraryKeyMonitor(window: window) { [weak model] in model?.handle($0, modifiers: $1) ?? false }
        await model.reload()
        background.forEach { $0.update(with: model.items) }
    }

    /// Colours a window for a theme. Its appearance follows, so macOS draws its buttons, menus
    /// and alerts for a dark or light window.
    static func dress(_ window: NSWindow, in theme: SomewhereTheme) {
        window.backgroundColor = theme.window.nsColor
        window.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
    }

    /// Saves what is being typed. Returns the work left to wait for, or `nil` with no window open.
    func finishEditing() -> Task<Void, Never>? {
        guard let window, let model else { return nil }
        window.makeFirstResponder(nil)
        return Task {
            // Gives the field a turn to notice it has lost the keyboard and hand over its text.
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(50))
            await model.finishEdits()
        }
    }

    func windowWillStartLiveResize(_ notification: Notification) {
        model?.beginWindowResize()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        model?.endWindowResize()
    }

    func windowWillClose(_ notification: Notification) {
        model?.settings.close()
        // Nothing to keep current while the window is closed; the next open reads afresh.
        watcher?.stop()
        watcher = nil
        background.forEach { $0.stop() }
        background = []
        buttons = nil
        keys?.stop()
        keys = nil
        model = nil
        window = nil
    }

    /// Search is worth losing over a broken index; the library itself is not.
    private static func makeIndex(for store: LibraryStore) async -> LibraryIndex? {
        do {
            return try await Task.detached(priority: .userInitiated) {
                try LibraryIndex(store: store, databaseURL: LibraryIndex.defaultDatabaseURL(for: store.rootURL))
            }.value
        } catch {
            logger.error("Could not open the search index: \(error)")
            return nil
        }
    }

    /// The library folder, filled with made-up items first when a debug build asks for them.
    private static func libraryRootURL() async throws -> URL {
        let root = try LibraryStore.currentRootURL()
        #if DEBUG
        if let count = LibraryStore.fixtureCount() {
            // The marker is written last, so a run that was cut short is generated again. Nothing is
            // cleared first: something may have been saved here before the window opened.
            let finished = root.appending(path: ".fixtures-complete", directoryHint: .notDirectory)
            if !FileManager.default.fileExists(atPath: finished.path) {
                try await Task.detached {
                    try LibraryFixtures.generate(count: count, in: LibraryStore(rootURL: root))
                    try Data().write(to: finished)
                }.value
            }
        }
        #endif
        return root
    }
}
