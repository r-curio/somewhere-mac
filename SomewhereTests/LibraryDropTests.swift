import AppKit
import Testing
@testable import Somewhere

/// Drops onto the real library window content: the grid saves to the Inbox, a Space row saves into that Space.
@MainActor
struct LibraryDropTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func makeWindow(model: LibraryModel? = nil) async throws -> (NSWindow, LibraryDropView, LibraryDropState, Space) {
        let space = try store.createSpace(named: "Brand refresh")
        let model = model ?? LibraryModel(store: store)
        await model.reload()
        let dropState = LibraryDropState()
        let view = LibraryDropView(model: model, store: store, dropState: dropState)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        // Let SwiftUI lay out and report the rows.
        for _ in 0..<20 where dropState.rowFrames[.space(space.id)] == nil {
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
        return (window, view, dropState, space)
    }

    private func pictureOnPasteboard() throws -> NSPasteboard {
        let url = folder.url.appending(path: "poster.png")
        try Fixtures.writeImage(width: 40, height: 20, to: url)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        return pasteboard
    }

    private func savedItems(count: Int) async throws -> [Item] {
        for _ in 0..<100 {
            let items = (try? store.allItems()) ?? []
            if items.count >= count { return items }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try store.allItems()
    }

    /// A window point over `topLeft`, given in the content's top-left coordinates.
    private func windowPoint(_ topLeft: CGPoint, in view: NSView) -> CGPoint {
        view.convert(CGPoint(x: topLeft.x, y: view.bounds.height - topLeft.y), to: nil)
    }

    @Test func backAndForwardWorkWhileTyping() async throws {
        let model = LibraryModel(store: store)
        let (window, view, _, _) = try await makeWindow(model: model)
        defer { window.close() }
        func press(_ key: String) throws -> Bool {
            view.performKeyEquivalent(with: try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0
            )))
        }
        model.section = .all
        #expect(try press("["))
        #expect(model.section == .inbox)
        #expect(try press("]"))
        #expect(model.section == .all)
        model.settings.open()
        #expect(try !press("["))
        #expect(model.section == .all)
    }

    @Test func dropOnASpaceRowSavesIntoThatSpace() async throws {
        let (window, view, dropState, space) = try await makeWindow()
        defer { window.close() }
        let frame = try #require(dropState.rowFrames[.space(space.id)])
        let pasteboard = try pictureOnPasteboard()
        defer { pasteboard.releaseGlobally() }

        let drag = FakeDrag(pasteboard: pasteboard, location: windowPoint(CGPoint(x: frame.midX, y: frame.midY), in: view), window: window)
        #expect(view.draggingEntered(drag) == .copy)
        #expect(dropState.targetedRow == .space(space.id))
        #expect(view.performDragOperation(drag))
        #expect(dropState.targetedRow == nil)

        let item = try #require(try await savedItems(count: 1).first)
        #expect(item.type == .image)
        #expect(item.spaceIDs == [space.id])
        #expect(!item.inInbox)
        #expect(item.originalFilename == "original.png")
    }

    /// Settings covers the library, so a drop or paste would land somewhere you can't see.
    @Test func nothingIsSavedWhileSettingsIsOpen() async throws {
        let model = LibraryModel(store: store)
        let (window, view, dropState, space) = try await makeWindow(model: model)
        defer { window.close() }
        let frame = try #require(dropState.rowFrames[.space(space.id)])
        let pasteboard = try pictureOnPasteboard()
        defer { pasteboard.releaseGlobally() }
        model.settings.open()

        let drag = FakeDrag(pasteboard: pasteboard, location: windowPoint(CGPoint(x: frame.midX, y: frame.midY), in: view), window: window)
        #expect(view.draggingEntered(drag) == [])
        #expect(dropState.targetedRow == nil)
        #expect(!view.prepareForDragOperation(drag))
        view.paste(from: pasteboard)
        try await Task.sleep(for: .milliseconds(300))
        #expect((try? store.allItems())?.isEmpty ?? true)

        model.settings.close()
        #expect(view.draggingEntered(drag) == .copy)
    }

    /// Dropping on Unsorted means "sort it later", even while a Space is open.
    @Test func dropOnUnsortedStaysUnsorted() async throws {
        let model = LibraryModel(store: store)
        let (window, view, dropState, space) = try await makeWindow(model: model)
        defer { window.close() }
        model.section = .space(space.id)
        let frame = try #require(dropState.rowFrames[.inbox])
        let pasteboard = try pictureOnPasteboard()
        defer { pasteboard.releaseGlobally() }

        let drag = FakeDrag(pasteboard: pasteboard, location: windowPoint(CGPoint(x: frame.midX, y: frame.midY), in: view), window: window)
        #expect(view.draggingEntered(drag) == .copy)
        #expect(dropState.targetedRow == .inbox)
        #expect(view.performDragOperation(drag))

        let item = try #require(try await savedItems(count: 1).first)
        #expect(item.inInbox)
        #expect(item.spaceIDs.isEmpty)
    }

    @Test func dropOnTheGridSavesToTheInbox() async throws {
        let (window, view, dropState, _) = try await makeWindow()
        defer { window.close() }
        let pasteboard = try pictureOnPasteboard()
        defer { pasteboard.releaseGlobally() }

        let drag = FakeDrag(pasteboard: pasteboard, location: windowPoint(CGPoint(x: 700, y: 300), in: view), window: window)
        #expect(view.draggingEntered(drag) == .copy)
        #expect(dropState.targetedRow == nil)
        #expect(view.performDragOperation(drag))

        let item = try #require(try await savedItems(count: 1).first)
        #expect(item.spaceIDs.isEmpty)
        #expect(item.inInbox)
    }

    @Test func pasteSavesToTheInbox() async throws {
        let (window, view, _, _) = try await makeWindow()
        defer { window.close() }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("Warm colours for the spring launch", forType: .string)

        view.paste(from: pasteboard)
        let item = try #require(try await savedItems(count: 1).first)
        #expect(item.type == .note)
        #expect(item.text == "Warm colours for the spring launch")
        #expect(item.inInbox)
    }

    @Test func unreadableDragsAreNotAccepted() async throws {
        let (window, view, _, _) = try await makeWindow()
        defer { window.close() }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("com.example.private"))
        let drag = FakeDrag(pasteboard: pasteboard, location: windowPoint(CGPoint(x: 700, y: 300), in: view), window: window)
        #expect(view.draggingEntered(drag) == [])
    }
}

/// The view over the menu bar button takes drops and hands clicks to the button.
@MainActor
struct StatusItemDropTests {
    @Test func dropViewAcceptsReadableDragsAndImportsThem() throws {
        var targeted: [Bool] = []
        var imported: [NSPasteboard] = []
        var clicks = 0
        let view = StatusItemDropView(
            setTargeted: { targeted.append($0) },
            click: { clicks += 1 },
            importDrop: { imported.append($0) }
        )
        #expect(view.registeredDraggedTypes.contains(.fileURL))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 22, height: 22), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }

        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("A note", forType: .string)
        let drag = FakeDrag(pasteboard: pasteboard, location: .zero, window: window)

        #expect(view.draggingEntered(drag) == .copy)
        #expect(targeted == [true])
        #expect(view.prepareForDragOperation(drag))
        #expect(view.performDragOperation(drag))
        #expect(targeted == [true, false])
        #expect(imported.count == 1)

        let click = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        view.mouseDown(with: click)
        #expect(clicks == 1)
    }

    @Test func dropViewDeclinesOtherContentAndClearsTheHighlight() {
        var targeted: [Bool] = []
        let view = StatusItemDropView(setTargeted: { targeted.append($0) }, click: {}, importDrop: { _ in })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 22, height: 22), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SomewhereTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("com.example.private"))
        let drag = FakeDrag(pasteboard: pasteboard, location: .zero, window: window)

        #expect(view.draggingEntered(drag) == [])
        #expect(!view.prepareForDragOperation(drag))
        #expect(targeted == [false, false])
    }

    @Test func dropViewCoversTheMenuBarButton() throws {
        let controller = StatusItemController()
        controller.install()
        defer { controller.uninstall() }
        let button = try #require(controller.button)
        let dropView = try #require(button.subviews.compactMap { $0 as? StatusItemDropView }.first)
        button.layoutSubtreeIfNeeded()
        #expect(dropView.frame == button.bounds)
        #expect(!dropView.isAccessibilityElement())
    }

    /// A menu set on the item would be opened by macOS, out of sight over a full-screen app.
    @Test func theButtonOpensTheMenuItself() throws {
        let controller = StatusItemController()
        controller.install()
        defer { controller.uninstall() }
        let button = try #require(controller.button)
        #expect(button.menu == nil)
        #expect(button.target === controller)
        #expect(button.action != nil)
    }
}

/// Just enough of a drag for the drop view.
@MainActor
private final class FakeDrag: NSObject, @MainActor NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    let draggingLocation: NSPoint
    let draggingDestinationWindow: NSWindow?

    init(pasteboard: NSPasteboard, location: NSPoint, window: NSWindow) {
        draggingPasteboard = pasteboard
        draggingLocation = location
        draggingDestinationWindow = window
    }

    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions = [],
        for view: NSView?,
        classes classArray: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
