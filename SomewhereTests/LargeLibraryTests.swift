import Foundation
import os
import Testing
@testable import Somewhere

/// What keeps a library of thousands of saves quick. They check what is read rather than how long it
/// takes, which differs from one Mac to the next.
@MainActor
final class LargeLibraryTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test func concurrentMapKeepsTheOrder() {
        for count in [0, 1, 64, 65, 1_000] {
            let numbers = Array(0..<count)
            #expect(numbers.concurrentMap { $0 * 2 } == numbers.map { $0 * 2 })
        }
    }

    /// The files are locked after the first read, so opening one again would lose its save.
    @Test func readingAgainOpensOnlyWhatChanged() async throws {
        try LibraryFixtures.generate(count: 100, in: store)
        let before = try store.readItems().kept
        for item in before { chmod(store.sidecarURL(for: item.id).path, 0) }

        let new = try await store.create(Item(type: .note, text: "New"))
        let after = try store.readItems()
        #expect(after.unreadable.isEmpty)
        #expect(Set(after.kept.map(\.id)) == Set(before.map(\.id)).union([new.id]))
        // A store that hasn't read them can't, which shows the lock works.
        #expect(try LibraryStore(rootURL: store.rootURL).readItems().unreadable.count == 100)
    }

    @Test func changesMadeElsewhereAreSeen() async throws {
        let edited = try await store.create(Item(type: .note, text: "Edited"))
        let deleted = try await store.create(Item(type: .note, text: "Deleted"))
        let damaged = try await store.create(Item(type: .note, text: "Damaged"))
        #expect(try store.readItems().kept.count == 3)

        // As Chrome does, from a process of its own.
        let other = LibraryStore(rootURL: store.rootURL)
        try other.edit(itemID: edited.id) { $0.title = "One" }
        #expect(try store.readItems().kept.first { $0.id == edited.id }?.title == "One")
        // Within the same second and of the same size.
        try other.edit(itemID: edited.id) { $0.title = "Two" }
        try FileManager.default.removeItem(at: store.folderURL(for: deleted.id))
        try Data("no".utf8).write(to: store.sidecarURL(for: damaged.id))
        let read = try store.readItems()
        #expect(read.kept.map(\.title) == ["Two"])
        #expect(read.unreadable.map(\.url) == [store.sidecarURL(for: damaged.id)])
    }

    @Test func savesAreShownBeforeTheIndexIsReady() async throws {
        let picture = folder.url.appending(path: "wide.png")
        try Fixtures.writeImage(width: 200, height: 100, to: picture)
        let item = try await store.create(Item(type: .image, title: "Poster"), original: picture)
        let index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        let firsts = OSAllocatedUnfairLock(initialState: [Bool]())
        let model = LibraryModel(store: store, index: index) { [store] known, isFirst in
            firsts.withLock { $0.append(isFirst) }
            return try LibrarySnapshot.load(from: store, known: known, index: isFirst ? nil : index)
        }
        // Typed while the index is still empty.
        model.query.text = "poster"
        await model.reload()
        #expect(firsts.withLock { $0 } == [true, false])
        #expect(model.snapshot.pixelSizes[item.id] == PixelSize(width: 200, height: 100))
        await model.textSearch?.value
        #expect(model.textMatches == [item.id])

        await model.reload()
        #expect(firsts.withLock { $0 } == [true, false, false])
    }
}
