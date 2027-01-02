import AppKit
import SwiftUI
import Testing
@testable import Somewhere

/// The grid and the inspector stay while what they show changes, since making them again takes long enough to
/// see. These check that they do stay, and that nothing of the last save or place is left in them.
@MainActor
@Suite(.serialized)
final class LibraryRedrawTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private let model: LibraryModel
    private let window: NSWindow

    init() async throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        for index in 0..<90 {
            var item = Item(type: .colour, title: "Save \(index)", createdAt: Date(timeIntervalSince1970: TimeInterval(1_000_000 - index)))
            item.palette = [index % 2 == 0 ? "#D13B3B" : "#447AE4"]
            item.text = item.palette[0]
            item.isFavorite = index % 3 == 0
            if index == 0 { item.tags = (0..<60).map { "a long tag \($0)" } }
            _ = try await store.create(item)
        }
        model = LibraryModel(store: store)
        await model.reload()
        model.section = .all
        window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 1240, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: LibraryView(model: model))
        host.sizingOptions = []
        window.contentView = host
        window.orderBack(nil)
    }

    isolated deinit { window.close() }

    private func views<V: NSView>(_ type: V.Type) -> [V] {
        func all(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
        return window.contentView.map(all)?.compactMap { $0 as? V } ?? []
    }

    private func field(_ text: String) -> NSTextField? { views(NSTextField.self).first { $0.isEditable && $0.stringValue == text } }

    /// Left to right: the sidebar, the grid and the inspector.
    private var panes: [NSScrollView] {
        views(NSScrollView.self).filter { $0.verticalScroller is LibraryScroller }.sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    private func wait(_ comment: Comment, _ condition: () throws -> Bool) async rethrows {
        for _ in 0..<500 where try !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(try condition(), comment)
    }

    private func type(_ text: String, in field: NSTextField) throws {
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.selectAll(nil)
        editor.insertText(text, replacementRange: editor.selectedRange())
    }

    @Test func wordsGoToTheSaveTheyWereTypedFor() async throws {
        let items = model.visibleItems
        model.select(items[1].id)
        await wait("The inspector shows the title") { field("Save 1") != nil }
        let title = try #require(field("Save 1"))
        try type("Renamed", in: title)
        try await Task.sleep(for: .milliseconds(50))

        // Without leaving the field first, as the arrow keys and a similar save do.
        model.select(items[2].id)
        await wait("The next save's title is there") { title.stringValue == "Save 2" }
        #expect(title.window === window, "The field stays, or each click makes the inspector again")
        await wait("What was typed is kept") { model.items.first { $0.id == items[1].id }?.title == "Renamed" }
        await model.finishEdits()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.items.first { $0.id == items[2].id }?.title == "Save 2", "And not given to the save after it")
        #expect(try store.item(id: items[1].id).title == "Renamed" && store.item(id: items[2].id).title == "Save 2")

        model.select(items[1].id)
        await wait("Back on the first") { title.stringValue == "Renamed" }
    }

    @Test func anOpenTagListIsNotCarriedOver() async throws {
        let items = model.visibleItems
        model.select(items[1].id)
        await wait("The inspector shows the title") { field("Save 1") != nil }
        try await Task.sleep(for: .milliseconds(400))
        func list() -> NSWindow? { window.childWindows?.first { $0.isVisible } }
        // Up from above the note until the plus under Tags is hit.
        func isNote(_ field: NSTextField) -> Bool { (field.placeholderAttributedString?.string ?? field.placeholderString) == "Add a note" }
        let note = try #require(views(NSTextField.self).first(where: isNote))
        let frame = note.convert(note.bounds, to: nil)
        var y = frame.maxY + 16
        while list() == nil, y < frame.maxY + 120 {
            func event(_ type: NSEvent.EventType) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: frame.minX, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ))
            }
            // Queued first: what takes a press can hold the main thread until it sees the button come up.
            NSApp.postEvent(try event(.leftMouseUp), atStart: false)
            window.sendEvent(try event(.leftMouseDown))
            try await Task.sleep(for: .milliseconds(60))
            y += 12
        }
        #expect(list() != nil, "The plus opens the list")
        model.select(items[2].id)
        await wait("It closes with its save") { list() == nil }
        #expect(field("Save 2") != nil)
    }

    @Test func theInspectorStartsAtItsTop() async throws {
        let items = model.visibleItems
        model.select(items[0].id)
        await wait("The inspector is open") { panes.count == 3 }
        let pane = try #require(panes.last)
        await wait("Long enough to scroll") { (pane.documentView?.frame.height ?? 0) > pane.contentSize.height + 200 }
        pane.contentView.scroll(to: NSPoint(x: 0, y: 150))
        pane.reflectScrolledClipView(pane.contentView)
        try await Task.sleep(for: .milliseconds(100))
        #expect(pane.contentView.bounds.minY > 100)
        model.select(items[1].id)
        await wait("The next save is shown from its top") { pane.contentView.bounds.minY < 1 }
        #expect(panes.last === pane)
    }

    @Test func theGridStaysAndStartsAtItsTop() async throws {
        await wait("The grid is there") { panes.count == 2 && (panes.last?.documentView?.frame.height ?? 0) > 2500 }
        let grid = try #require(panes.last)
        func scrollDown() async throws {
            grid.contentView.scroll(to: NSPoint(x: 0, y: 1200))
            grid.reflectScrolledClipView(grid.contentView)
            await wait("Scrolled down") { model.cardFrames.visible.minY > 1000 }
        }
        let changes: [(String, () -> Void)] = [
            ("a filter", { self.model.query = LibraryQuery(colour: "#D13B3B") }),
            ("no filter", { self.model.query = LibraryQuery() }),
            ("words", { self.model.query.text = "save" }),
            ("no words", { self.model.query.text = "" }),
            ("a place", { self.model.section = .favorites }),
            ("another place", { self.model.section = .all }),
            ("an order", { self.model.view.order = .oldest }),
        ]
        for (name, change) in changes {
            try await scrollDown()
            change()
            await wait("\(name) starts at the top") { grid.contentView.bounds.minY < 1 && model.cardFrames.visible.minY <= model.cardFrames.top + 1 }
            #expect(grid.window === window, "The grid stays for \(name)")
            try await Task.sleep(for: .milliseconds(450))
            #expect(grid.contentView.bounds.minY < 1, "And nothing moves it after \(name)")
        }
        model.view.order = .newest
    }

    @Test func aChangeOfOrderKeepsTheSelectedCardInView() async throws {
        await wait("The grid is there") { panes.count == 2 }
        model.select(model.visibleItems[2].id)
        let id = try #require(model.cursor)
        try await Task.sleep(for: .milliseconds(500))
        model.view.order = .oldest
        await wait("It is scrolled to, now near the end") {
            model.cardFrames.visible.minY > 1000 && model.cardFrames.frames[id].map(model.cardFrames.visible.intersects) == true
        }
        model.view.order = .newest
    }

    /// The filter matches everything in the Trash, so only the Empty Trash button above the cards changes.
    @Test func cardPlacesFollowTheEmptyTrashButton() async throws {
        model.trash(Set(model.items.prefix(12).map(\.id)))
        await model.finishEdits()
        model.section = .trash
        await wait("The Trash is shown") { model.cardFrames.frames.count == 12 }
        let id = model.visibleItems[0].id
        let below = try #require(model.cardFrames.frames[id]).minY
        model.query.type = .colour
        await wait("They move up as the button goes") { (model.cardFrames.frames[id]?.minY ?? below) < below - 20 }
        model.query.type = nil
        await wait("And back down with it") { model.cardFrames.frames[id]?.minY == below }
    }

    @Test func undoDoesNotBringBackTheLastSavesWords() async throws {
        let items = model.visibleItems
        model.select(items[1].id)
        await wait("The inspector shows the title") { field("Save 1") != nil }
        let title = try #require(field("Save 1"))
        try type("Renamed", in: title)
        try await Task.sleep(for: .milliseconds(50))
        model.select(items[2].id)
        await wait("The next save's title is there") { title.stringValue == "Save 2" }
        #expect(window.makeFirstResponder(title))
        window.undoManager?.undo()
        try await Task.sleep(for: .milliseconds(100))
        #expect(title.stringValue == "Save 2")
        window.makeFirstResponder(nil)
        await model.finishEdits()
        #expect(try store.item(id: items[2].id).title == "Save 2")
    }

    /// The open save's card is gone, so the grid stays around the next nearest one.
    @Test func trashingTheOpenSaveKeepsYourPlace() async throws {
        await wait("The grid is there") { panes.count == 2 }
        let grid = try #require(panes.last)
        try await Task.sleep(for: .milliseconds(400))
        grid.contentView.scroll(to: NSPoint(x: 0, y: 1500))
        grid.reflectScrolledClipView(grid.contentView)
        await wait("Scrolled") { model.cardFrames.visible.minY > 1300 }
        let id = try #require(model.cardFrames.cardToHold()?.id)
        model.select(id)
        try await Task.sleep(for: .milliseconds(600))
        model.trash([id])
        #expect(model.inspectedID == nil)
        let held = try #require(model.heldCard)
        #expect(held.id != id)
        try await Task.sleep(for: .milliseconds(900))
        let card = try #require(model.cardFrames.frames[held.id])
        #expect(card.intersects(model.cardFrames.visible))
        #expect(grid.contentView.bounds.minY > 500)
    }

    /// How much of the middle of the grid has cards drawn on it. They are red or blue, on white.
    private func share(of pane: NSScrollView) throws -> Double {
        let view = try #require(window.contentView), picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let area = pane.convert(pane.bounds.insetBy(dx: 40, dy: 150), to: view), scale = CGFloat(picture.pixelsWide) / view.bounds.width
        var drawn = 0, all = 0
        for x in stride(from: area.minX, to: area.maxX, by: 20) {
            for y in stride(from: area.minY, to: area.maxY, by: 20) {
                let colour = try #require(picture.colorAt(x: Int(x * scale), y: Int((view.isFlipped ? y : view.bounds.height - y) * scale)))
                all += 1
                if colour.saturationComponent > 0.4 { drawn += 1 }
            }
        }
        return Double(drawn) / Double(all)
    }

    /// A new order can put the selected save where it already was, so nothing scrolls and says what is in view.
    @Test func cardsStayWhenTheGridEndsUpWhereItWas() async throws {
        let id = model.visibleItems[60].id
        model.reveal(id)
        try await Task.sleep(for: .milliseconds(600))
        // The filter matches everything, so it changes the place shown and not where any card is.
        for type in [ItemType.colour, nil] {
            model.revealedNext = id
            model.cursor = id
            model.query.type = type
            try await Task.sleep(for: .milliseconds(1_500))
            let grid = try #require(panes.dropFirst().first)
            #expect(grid.contentView.bounds.minY > grid.bounds.height * 2)
            #expect(try share(of: grid) > 0.5, "The cards are still there")
        }
    }
}
