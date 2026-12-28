import AppKit
import Testing
@testable import Somewhere

@MainActor
struct LibrarySidebarTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test func countsFollowTheLibrary() async throws {
        let quotes = try store.createSpace(named: "Quotes")
        let empty = try store.createSpace(named: "Empty")
        _ = try await store.create(Item(type: .note, text: "Waiting"))
        _ = try await store.create(Item(type: .note, text: "Sorted", spaceIDs: [quotes.id], inInbox: false))
        let model = LibraryModel(store: store)
        await model.reload()

        #expect(model.inboxCount == 1)
        #expect(model.items.count == 2)
        #expect(model.spaceCounts == [quotes.id: 1])
        #expect(model.spaceCounts[empty.id] == nil)

        _ = try await store.create(Item(type: .note, text: "Another", spaceIDs: [quotes.id], inInbox: false))
        await model.reload()
        #expect(model.spaceCounts[quotes.id] == 2)
    }

    @Test func theInboxIsCalledUnsorted() {
        let model = LibraryModel(store: store)
        #expect(model.title(for: .inbox) == "Unsorted")
        #expect(LibraryQuery.Status.unsorted.name == "Unsorted")
    }

    /// Rows scrolled out of sight keep their frames, behind the Settings row or the buttons.
    @Test func hiddenRowsTakeNoDrops() {
        let drops = LibraryDropState()
        let space = LibrarySection.space(UUID())
        drops.rowsViewport = CGRect(x: 8, y: 54, width: 232, height: 300)
        drops.rowFrames = [.inbox: CGRect(x: 8, y: 68, width: 232, height: 36), space: CGRect(x: 8, y: 360, width: 232, height: 36)]
        #expect(drops.row(at: CGPoint(x: 100, y: 80)) == .inbox)
        #expect(drops.row(at: CGPoint(x: 100, y: 370)) == nil)
    }

    /// macOS puts the window buttons back when the window changes size, so they have to follow.
    @Test func windowButtonsStayLevelWithTheToolbar() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let placement = WindowButtonPlacement(window: window)
        for size in [NSSize(width: 800, height: 600), NSSize(width: 676, height: 420), NSSize(width: 1200, height: 900)] {
            window.setFrame(NSRect(origin: .zero, size: size), display: true)
            let close = try #require(window.standardWindowButton(.closeButton))
            let frame = close.convert(close.bounds, to: nil)
            #expect(abs(size.height - frame.midY - LibraryMetrics.windowButtonsCentre) <= 1)
            #expect(abs(frame.midX - LibraryMetrics.windowButtonsLeading - 6) <= 1)
        }
        // Changing the theme lays the title bar out again too.
        for theme in [SomewhereTheme.blush, .midnight] {
            LibraryWindowController.dress(window, in: theme)
            window.layoutIfNeeded()
            let close = try #require(window.standardWindowButton(.closeButton))
            let frame = close.convert(close.bounds, to: nil)
            #expect(abs(window.frame.height - frame.midY - LibraryMetrics.windowButtonsCentre) <= 1)
        }
        withExtendedLifetime(placement) {}
    }
}
