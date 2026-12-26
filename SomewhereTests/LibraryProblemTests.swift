import Foundation
import os
import Testing
@testable import Somewhere

@MainActor
final class LibraryProblemTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private struct Unreadable: Error {}

    private func damage(_ url: URL, with text: String = "{ not JSON") throws -> Data {
        let data = Data(text.utf8)
        try data.write(to: url)
        return data
    }

    @Test func damagedAndNewerFilesAreReportedAndLeftAlone() async throws {
        let good = try await store.create(Item(type: .note, text: "Fine"))
        let bad = try await store.create(Item(type: .note, text: "Damaged"))
        let newer = try await store.create(Item(type: .note, text: "Newer"))
        let space = try store.createSpace(named: "Ideas")
        let badURL = store.sidecarURL(for: bad.id), newerURL = store.sidecarURL(for: newer.id), spaceURL = store.spaceURL(for: space.id)
        let badData = try damage(badURL)
        let newerData = try damage(newerURL, with: #"{"schemaVersion": 999}"#)
        let spaceData = try damage(spaceURL)

        let model = LibraryModel(store: store)
        await model.reload()

        #expect(model.items.map(\.id) == [good.id])
        #expect(model.hasLoaded && !model.couldNotLoad)
        let found = Set(model.shownUnreadable.map { "\($0.kind) \($0.url.lastPathComponent) \($0.isFromNewerVersion)" })
        #expect(found == ["save item.json false", "save item.json true", "space \(space.id).json false"])
        #expect(UnreadableFile.messages(for: model.shownUnreadable) == ["Couldn’t read 1 save and 1 Space", "Update Somewhere to see 1 save"])

        // An edit to something else leaves them as they were too.
        try store.edit(itemID: good.id) { $0.title = "Still fine" }
        try store.createSpace(named: "Another")
        #expect(try Data(contentsOf: badURL) == badData)
        #expect(try Data(contentsOf: newerURL) == newerData)
        #expect(try Data(contentsOf: spaceURL) == spaceData)
    }

    /// A folder without a sidecar is a save under way, and a file that has just gone was deleted.
    @Test func unfinishedAndDeletedSavesAreNotProblems() async throws {
        try FileManager.default.createDirectory(at: store.folderURL(for: UUID()), withIntermediateDirectories: true)
        #expect(try store.readItems().unreadable.isEmpty)
        #expect(UnreadableFile(.save, at: store.sidecarURL(for: UUID()), after: Unreadable()) == nil)
    }

    @Test func hidingLastsUntilAnotherFileGoesWrong() async throws {
        let first = try await store.create(Item(type: .note, text: "One"))
        let second = try await store.create(Item(type: .note, text: "Two"))
        _ = try damage(store.sidecarURL(for: first.id))
        let model = LibraryModel(store: store)
        await model.reload()
        #expect(model.shownUnreadable.count == 1)

        model.hideUnreadable()
        await model.reload()
        #expect(model.shownUnreadable.isEmpty)

        _ = try damage(store.sidecarURL(for: second.id))
        await model.reload()
        #expect(model.shownUnreadable.count == 2)
    }

    @Test func messagesCountSavesAndSpaces() {
        func files(_ saves: Int, _ spaces: Int) -> [UnreadableFile] {
            (0..<saves).map { UnreadableFile(kind: .save, url: URL(filePath: "/s\($0)")) }
                + (0..<spaces).map { UnreadableFile(kind: .space, url: URL(filePath: "/p\($0)")) }
        }
        #expect(UnreadableFile.messages(for: []) == [])
        #expect(UnreadableFile.messages(for: files(3, 0)) == ["Couldn’t read 3 saves"])
        #expect(UnreadableFile.messages(for: files(0, 2)) == ["Couldn’t read 2 Spaces"])
        #expect(UnreadableFile.messages(for: files(1, 2)) == ["Couldn’t read 1 save and 2 Spaces"])
    }

    @Test func aFailedReadIsShownUntilOneWorks() async {
        let works = Tally()
        let model = LibraryModel { _, _ in
            guard works.count == 1 else { throw Unreadable() }
            return .empty
        }
        await model.reload()
        #expect(model.couldNotLoad && !model.hasLoaded)
        works.increment()
        await model.reload()
        #expect(!model.couldNotLoad && model.hasLoaded)
        // What was read before stays on screen.
        works.increment()
        await model.reload()
        #expect(model.couldNotLoad && model.hasLoaded)
    }

    /// Items is a file here, so the folder can't be listed.
    @Test func aLibraryThatCannotBeListedIsAFailure() async throws {
        try FileManager.default.createDirectory(at: store.rootURL, withIntermediateDirectories: true)
        try Data().write(to: store.itemsURL)
        let model = LibraryModel(store: store)
        await model.reload()
        #expect(model.couldNotLoad && !model.hasLoaded)
    }

    @Test func aWindowThatCannotOpenAsksWhatToDo() async {
        let tries = Tally()
        var answers = [LibraryOpenFailure.Answer.tryAgain, .cancel]
        let controller = LibraryWindowController(
            rootURL: { tries.increment(); throw Unreadable() },
            askAboutFailure: { answers.removeFirst() }
        )
        await controller.show()
        #expect(tries.count == 2 && answers.isEmpty)
    }

    @Test func findsTheNearestFolderThatExists() throws {
        #expect(LibraryFolder.nearest(to: store.rootURL.appending(path: "Items")).path == folder.url.path)
        #expect(LibraryFolder.nearest(to: folder.url).path == folder.url.path)
    }
}

private final class Tally: Sendable {
    private let value = OSAllocatedUnfairLock(initialState: 0)
    var count: Int { value.withLock { $0 } }
    func increment() { value.withLock { $0 += 1 } }
}
