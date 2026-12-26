import CoreServices
import Foundation
import Testing
@testable import Somewhere

struct LibraryChangeTests {
    private let id = UUID().uuidString
    private let none = FSEventStreamEventFlags(0)
    private let removed = FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved)

    @Test func sidecarsAndThumbnailsAreRelevant() {
        #expect(LibraryChange.isRelevant(path: "/L/Items/\(id)/item.json", flags: none))
        #expect(LibraryChange.isRelevant(path: "/L/Items/\(id)/thumbnail.jpg", flags: none))
    }

    @Test func originalsAndTemporaryFilesAreNot() {
        // The sidecar is written last, so the original alone means the save isn't finished.
        #expect(!LibraryChange.isRelevant(path: "/L/Items/\(id)/original.png", flags: none))
        #expect(!LibraryChange.isRelevant(path: "/L/Items/\(id)/.dat.nosync1234", flags: none))
        #expect(!LibraryChange.isRelevant(path: "/L/.DS_Store", flags: none))
        #expect(!LibraryChange.isRelevant(path: "/L/Items/not-an-id/item.json", flags: none))
    }

    @Test func aNewEmptyItemFolderIsNotRelevantButARemovedOneIs() {
        #expect(!LibraryChange.isRelevant(path: "/L/Items/\(id)", flags: none))
        #expect(LibraryChange.isRelevant(path: "/L/Items/\(id)", flags: removed))
    }

    @Test func spaceFilesAreRelevant() {
        #expect(LibraryChange.isRelevant(path: "/L/Spaces/\(id).json", flags: none))
        #expect(!LibraryChange.isRelevant(path: "/L/Spaces/notes.txt", flags: none))
        #expect(LibraryChange.isRelevant(path: "/L/Spaces", flags: none))
    }

    @Test func lostEventsAlwaysMeanReload() {
        let flags = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs)
        #expect(LibraryChange.isRelevant(path: "/L/anything", flags: flags))
    }
}

/// Counts calls from another thread.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.lock(); value += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return value }
}

/// Waits until `condition` holds, checking every few milliseconds, up to `timeout`.
private func waitUntil(
    timeout: Duration = .seconds(10),
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

final class LibraryWatcherTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test func createsTheLibraryFolderWhenItIsMissing() throws {
        let watcher = LibraryWatcher(rootURL: store.rootURL) {}
        try watcher.start()
        defer { watcher.stop() }
        #expect(FileManager.default.fileExists(atPath: store.rootURL.path))
    }

    @Test func reportsANewItem() async throws {
        let changes = Counter()
        let watcher = LibraryWatcher(rootURL: store.rootURL, latency: 0.05) { changes.increment() }
        try watcher.start()
        defer { watcher.stop() }

        try await store.create(Item(type: .note, text: "Hello"))
        #expect(await waitUntil { changes.count > 0 })
    }

    @Test func reportsADeletedItemAndANewSpace() async throws {
        let item = try await store.create(Item(type: .note, text: "Hello"))
        let changes = Counter()
        let watcher = LibraryWatcher(rootURL: store.rootURL, latency: 0.05) { changes.increment() }
        try watcher.start()
        defer { watcher.stop() }

        try FileManager.default.removeItem(at: store.folderURL(for: item.id))
        #expect(await waitUntil { changes.count > 0 })

        let before = changes.count
        try store.createSpace(named: "Ideas")
        #expect(await waitUntil { changes.count > before })
    }

    @Test func stopsReportingWhenStopped() async throws {
        let changes = Counter()
        let watcher = LibraryWatcher(rootURL: store.rootURL, latency: 0.05) { changes.increment() }
        try watcher.start()
        watcher.stop()

        try await store.create(Item(type: .note, text: "Hello"))
        try await Task.sleep(for: .milliseconds(500))
        #expect(changes.count == 0)
    }
}

@MainActor
final class LibraryModelTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test func showsWhatIsOnDisk() async throws {
        let space = try store.createSpace(named: "Ideas")
        try await store.create(Item(type: .note, text: "In the Inbox"))
        try await store.create(Item(type: .quote, text: "Sorted", spaceIDs: [space.id], inInbox: false))

        let model = LibraryModel(store: store)
        #expect(!model.hasLoaded)
        await model.reload()

        #expect(model.hasLoaded)
        #expect(model.items.count == 2)
        #expect(model.inboxCount == 1)
        #expect(model.items(in: .inbox).map(\.text) == ["In the Inbox"])
        #expect(model.items(in: .space(space.id)).map(\.text) == ["Sorted"])
        #expect(model.title(for: .space(space.id)) == "Ideas")
    }

    @Test func measuresPicturesForTheLayout() async throws {
        let image = folder.url.appending(path: "wide.png")
        try Fixtures.writeImage(width: 200, height: 100, to: image)
        let item = try await store.create(Item(type: .screenshot), original: image)

        let model = LibraryModel(store: store)
        await model.reload()

        let picture = try #require(model.picture(for: item))
        #expect(picture.url == store.thumbnailURL(for: item.id))
        #expect(abs(picture.aspectRatio - 2) < 0.01)
    }

    @Test func aWatchedLibraryShowsNewItemsWithoutBeingAsked() async throws {
        let model = LibraryModel(store: store)
        await model.reload()
        #expect(model.items.isEmpty)

        let watcher = LibraryWatcher(rootURL: store.rootURL, latency: 0.05) { [weak model] in
            Task { @MainActor in await model?.reload() }
        }
        try watcher.start()
        defer { watcher.stop() }

        // Another part of Somewhere (screen capture, say) saves through its own store.
        let other = LibraryStore(rootURL: store.rootURL)
        let image = folder.url.appending(path: "shot.png")
        try Fixtures.writeImage(width: 120, height: 80, to: image)
        let saved = try await other.create(Item(type: .screenshot), original: image)

        #expect(await waitUntil { model.items(in: .inbox).contains { $0.id == saved.id } })
        #expect(model.picture(for: saved) != nil)
    }

    @Test func reloadsAskedForDuringALoadAreFoldedIntoOne() async throws {
        let calls = Counter()
        let gate = AsyncGate()
        let model = LibraryModel { _, _ in
            calls.increment()
            await gate.wait()
            return .empty
        }

        let first = Task { await model.reload() }
        #expect(await waitUntil { calls.count == 1 })
        // Five more requests while the first read is still running.
        for _ in 0..<5 { await model.reload() }
        await gate.open()
        await first.value

        // One read for the first request, and one more for all five that came during it.
        #expect(calls.count == 2)
        #expect(model.loadCount == 2)
    }

    @Test func anUnreadableLibraryDoesNotLookEmpty() async {
        struct Unreadable: Error {}
        let model = LibraryModel { _, _ in throw Unreadable() }
        await model.reload()
        #expect(!model.hasLoaded)
    }

    @Test func aDeletedSpaceFallsBackToAll() async throws {
        let space = try store.createSpace(named: "Ideas")
        let model = LibraryModel(store: store)
        await model.reload()
        model.section = .space(space.id)

        try store.delete(spaceID: space.id)
        await model.reload()
        #expect(model.section == .all)
    }

    @Test func readsALargeLibrary() async throws {
        try LibraryFixtures.generate(count: 1_000, in: store)
        let model = LibraryModel(store: store)
        await model.reload()

        #expect(model.items.count == 1_000)
        #expect(model.spaces.count == 8)
        let pictureItems = model.items.filter { $0.type.isVisual }
        #expect(pictureItems.allSatisfy { model.picture(for: $0) != nil })
        for type in ItemType.allCases {
            #expect(model.items.contains { $0.type == type })
        }
    }
}

/// Holds callers until it is opened.
private actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}
