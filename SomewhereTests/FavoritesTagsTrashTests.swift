import AppKit
import Foundation
import Testing
@testable import Somewhere

@MainActor
struct FavoritesTagsTrashTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func note(
        _ text: String, tags: [String] = [], spaces: [UUID] = [], inInbox: Bool = false, isFavorite: Bool = false
    ) async throws -> Item {
        try await store.create(Item(
            type: .note, text: text, tags: tags, spaceIDs: spaces, inInbox: inInbox, isFavorite: isFavorite,
            source: ItemSource(appName: "App \(text)", url: URL(string: "https://\(text.lowercased()).example.com"))
        ))
    }

    private func loaded(index: LibraryIndex? = nil) async -> LibraryModel {
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        return model
    }

    /// The edits so far are on disk and the library has been read again.
    private func settle(_ model: LibraryModel) async {
        await model.finishEdits()
        await model.reload()
    }

    private func makeIndex() throws -> LibraryIndex {
        try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "Index/test.sqlite"))
    }

    // MARK: - Older and newer libraries

    /// An `item.json` as Somewhere wrote it before Favorites and the Trash.
    private func writeVersion1() throws -> (id: UUID, data: Data) {
        let id = UUID()
        let data = Data("""
            {
              "ai" : { "imageLabels" : ["poster"], "ocrText" : "SUMMER SALE" },
              "createdAt" : "2025-12-06T05:46:40Z",
              "id" : "\(id.uuidString)",
              "inInbox" : true,
              "modifiedAt" : "2025-12-06T05:46:40Z",
              "palette" : ["#F2A03D"],
              "schemaVersion" : 1,
              "source" : { "appName" : "Safari" },
              "spaceIDs" : [],
              "tags" : ["poster"],
              "title" : "Old poster",
              "type" : "image"
            }
            """.utf8)
        try FileManager.default.createDirectory(at: store.folderURL(for: id), withIntermediateDirectories: true)
        try data.write(to: store.sidecarURL(for: id))
        return (id, data)
    }

    @Test func version1OpensAndIsNotRewritten() async throws {
        let (id, data) = try writeVersion1()
        let index = try makeIndex()
        let model = await loaded(index: index)

        let item = try #require(model.items.first)
        #expect(item.title == "Old poster")
        #expect(item.tags == ["poster"])
        #expect(item.inInbox && !item.isFavorite && item.deletedAt == nil)
        #expect(try index.search("summer") == [id])
        #expect(try Data(contentsOf: store.sidecarURL(for: id)) == data)
    }

    @Test func version1KeepsEverythingWhenItIsFirstEdited() async throws {
        let (id, _) = try writeVersion1()
        let before = try store.item(id: id)
        let model = await loaded()
        model.toggleFavorites([id])
        await settle(model)

        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store.sidecarURL(for: id))) as? [String: Any])
        #expect(json["schemaVersion"] as? Int == 3)
        #expect(json["isFavorite"] as? Bool == true)
        #expect(json["deletedAt"] == nil)
        var after = try store.item(id: id)
        after.isFavorite = false
        after.modifiedAt = before.modifiedAt
        #expect(after == before)
    }

    @Test func aNewerVersionIsRefusedAndLeftAlone() throws {
        let (id, data) = try writeVersion1()
        let newer = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 4").utf8)
        try newer.write(to: store.sidecarURL(for: id))

        let refused = LibraryError.newerSchemaVersion(found: 4, supported: 3)
        #expect(throws: refused) { try store.item(id: id) }
        #expect(throws: refused) { try store.trash(itemID: id) }
        #expect(throws: refused) { try store.deleteForGood(itemID: id) }
        #expect(try Data(contentsOf: store.sidecarURL(for: id)) == newer)
    }

    // MARK: - Favorites

    @Test func aMixedSelectionIsAdded() async throws {
        let one = try await note("One", isFavorite: true)
        let two = try await note("Two")
        let model = await loaded()
        model.toggleFavorites([one.id, two.id])
        #expect(model.favoriteCount == 2)
        await settle(model)
        #expect(Set(model.items(in: .favorites).map(\.id)) == [one.id, two.id])

        model.toggleFavorites([one.id, two.id])
        await settle(model)
        #expect(model.favoriteCount == 0)
        #expect(try store.allItems().allSatisfy { !$0.isFavorite })
    }

    @Test func fMarksTheSelectionAndTheOpenSave() async throws {
        let item = try await note("One")
        let model = await loaded()
        model.section = .all
        #expect(!model.handle(.character("f"), modifiers: []))
        model.select(item.id)
        #expect(model.handle(.character("f"), modifiers: []))
        #expect(model.favoriteCount == 1)
        model.open(item.id)
        #expect(model.handle(.character("f"), modifiers: []))
        #expect(model.favoriteCount == 0)
        await settle(model)
    }

    // MARK: - Tags

    @Test func anOpenTagFallsBackToTheList() async throws {
        let item = try await note("One", tags: ["poster"])
        let model = await loaded()
        model.section = .tag("poster")
        model.trash([item.id])
        #expect(model.section == .tags)
        #expect(model.tagCounts.isEmpty)
        await settle(model)
    }

    @Test func theKeyboardOpensATag() async throws {
        _ = try await note("One", tags: ["poster", "serif"])
        _ = try await note("Two", tags: ["poster"])
        let model = await loaded()
        model.section = .tags
        model.gridWidth = 1_000
        #expect(!model.handle(.enter, modifiers: []))
        #expect(model.handle(.down, modifiers: []))
        #expect(model.highlightedTag == "poster")
        #expect(model.handle(.right, modifiers: []))
        #expect(model.highlightedTag == "serif")
        #expect(model.handle(.enter, modifiers: []))
        #expect(model.section == .tag("serif"))
        #expect(model.visibleItems.map(\.text) == ["One"])
    }

    @Test func searchingFromTagsLooksEverywhereAndGoesBack() async throws {
        _ = try await note("One", tags: ["poster"])
        let model = await loaded()
        model.section = .tags
        model.query.type = .note
        #expect(model.section == .all)
        #expect(model.visibleItems.count == 1)
        model.clearSearch()
        #expect(model.section == .tags)
    }

    @Test func openingTagsEndsASearch() async throws {
        let item = try await note("One", tags: ["poster"])
        _ = try await note("Two", tags: ["serif"])
        let model = await loaded()
        model.query.type = .note
        #expect(model.section == .all)
        model.section = .tags
        #expect(model.section == .tags && !model.query.isActive)

        // The same when the last save with the open tag goes.
        model.section = .tag("poster")
        model.query.type = .note
        model.trash([item.id])
        #expect(model.section == .tags && !model.query.isActive)
        await settle(model)
    }

    // MARK: - Trash

    @Test func trashedSavesAreHiddenEverywhereElse() async throws {
        let space = try store.createSpace(named: "Ideas")
        let gone = try await note("Gone", tags: ["secret"], spaces: [space.id], inInbox: true, isFavorite: true)
        let kept = try await note("Kept", tags: ["open"])
        let index = try makeIndex()
        let model = await loaded(index: index)
        model.trash([gone.id])

        // Once as it is shown at first, and once as it is read back.
        for _ in 0..<2 {
            #expect(model.items.map(\.id) == [kept.id])
            #expect(model.trashed.map(\.id) == [gone.id])
            #expect(model.items(in: .trash).map(\.id) == [gone.id])
            for section in [LibrarySection.inbox, .favorites, .space(space.id), .tag("secret")] {
                #expect(model.items(in: section).isEmpty)
            }
            #expect(model.inboxCount == 0)
            #expect(model.favoriteCount == 0)
            #expect(model.spaceCounts.isEmpty)
            #expect(model.tagCounts.map(\.name) == ["open"])
            #expect(model.usedApps == ["App Kept"])
            #expect(model.usedSites == ["kept.example.com"])
            await settle(model)
        }
        #expect(try store.allItems().map(\.id) == [kept.id])
        #expect(try store.items(inSpace: space.id).isEmpty)
        #expect(try index.search("gone").isEmpty)
        #expect(try index.search("gone", inTrash: true) == [gone.id])
        #expect(try index.search("kept", inTrash: true).isEmpty)
    }

    @Test func trashedSavesAreHiddenFromMCP() async throws {
        let gone = try await note("Gone", tags: ["secret"])
        let kept = try await note("Kept")
        let reader = LibraryReader(rootURL: store.rootURL, databaseURL: folder.url.appending(path: "Index/mcp.sqlite"))
        // Read once before, so what the reader remembers has to be brought up to date.
        #expect(try reader.items().count == 2)
        try store.trash(itemID: gone.id)
        #expect(try reader.items().map(\.id) == [kept.id])

        let tools = MCPTools(library: reader)
        for arguments: [String: JSONValue] in [[:], ["query": "gone"], ["tag": "secret"]] {
            let answer = try tools.call("find", arguments: arguments)
            #expect(!String(describing: answer).contains(gone.id.uuidString))
        }
        let read = try tools.call("read", arguments: ["ids": .strings([gone.id.uuidString])])
        #expect(String(describing: read).contains("notFound"))
        #expect(!String(describing: read).contains("secret"))
    }

    @Test func puttingBackRestoresEverything() async throws {
        let space = try store.createSpace(named: "Ideas")
        let image = folder.url.appending(path: "wide.png")
        try Fixtures.writeImage(width: 200, height: 100, to: image)
        let item = try await store.create(
            Item(type: .image, title: "Poster", tags: ["poster"], spaceIDs: [space.id], inInbox: true, isFavorite: true), original: image
        )
        let original = try Data(contentsOf: #require(store.originalURL(for: item)))
        let model = await loaded()

        model.trash([item.id])
        await settle(model)
        #expect(model.picture(for: item) != nil)
        #expect(try store.item(id: item.id).deletedAt != nil)

        model.putBack([item.id])
        #expect(model.inboxCount == 1)
        await settle(model)
        var restored = try store.item(id: item.id)
        restored.modifiedAt = item.modifiedAt
        #expect(restored == item)
        #expect(model.trashed.isEmpty)
        #expect(try Data(contentsOf: #require(store.originalURL(for: restored))) == original)
    }

    @Test func theLastDeletedComesFirst() async throws {
        let first = try await note("First")
        let second = try await note("Second")
        try store.trash(itemID: second.id, now: Date(timeIntervalSince1970: 1_765_000_000))
        try store.trash(itemID: first.id, now: Date(timeIntervalSince1970: 1_765_000_100))
        // Deleting it again keeps its place.
        try store.trash(itemID: second.id, now: Date(timeIntervalSince1970: 1_765_000_200))
        #expect(try store.readItems().trashed.map(\.id) == [first.id, second.id])
    }

    /// Edits made one right after another, without waiting for the disk.
    @Test func overlappingEditsAllLand() async throws {
        let item = try await note("One", inInbox: true)
        let model = await loaded()
        model.addTag("poster", to: [item.id])
        model.trash([item.id])
        // As when a title field closes after its save was deleted.
        model.edit([item.id]) { $0.title = "Typed last" }
        model.putBack([item.id])
        model.toggleFavorites([item.id])
        model.trash([item.id])
        model.putBack([item.id])
        await settle(model)

        let saved = try store.item(id: item.id)
        #expect(saved.tags == ["poster"])
        #expect(saved.title == "Typed last")
        #expect(saved.isFavorite && saved.inInbox && !saved.isTrashed)
        #expect(model.items == [saved])
    }

    /// Background jobs and the window writing the same file at the same moment.
    @Test func editsAtTheSameTimeAllLand() async throws {
        let item = try await note("One")
        await withThrowingTaskGroup(of: Void.self) { group in
            for number in 0..<40 {
                group.addTask { [store] in
                    try store.edit(itemID: item.id) { $0.tags.append("\(number)") }
                    try number.isMultiple(of: 2) ? store.trash(itemID: item.id) : store.putBack(itemID: item.id)
                }
            }
        }
        #expect(try Set(store.item(id: item.id).tags).count == 40)
    }

    /// Another Mac, or a background job, writes the same file while the window shows an older copy.
    @Test func changesOnDiskMeanwhileAreKept() async throws {
        let item = try await note("One")
        let model = await loaded()
        try store.edit(itemID: item.id) { $0.title = "From elsewhere" }
        model.trash([item.id])
        await settle(model)
        #expect(try store.item(id: item.id).title == "From elsewhere")

        try store.edit(itemID: item.id) { $0.tags = ["elsewhere"] }
        model.putBack([item.id])
        await settle(model)
        #expect(model.items.first?.title == "From elsewhere")
        #expect(model.items.first?.tags == ["elsewhere"])
    }

    @Test func aSavePutBackElsewhereIsNotDeleted() async throws {
        let item = try await note("One")
        try store.trash(itemID: item.id)
        let model = await loaded()
        try store.putBack(itemID: item.id)

        model.deleteForGood([item.id])
        await settle(model)
        #expect(model.items.map(\.id) == [item.id])
        #expect(try store.deleteForGood(itemID: item.id) == nil)
        #expect(FileManager.default.fileExists(atPath: store.sidecarURL(for: item.id).path))
    }

    @Test func deletingForGoodMovesTheFolderToTheMacOSTrash() async throws {
        let item = try await note("One")
        try store.trash(itemID: item.id)
        let moved = try #require(try store.deleteForGood(itemID: item.id))
        defer { try? FileManager.default.removeItem(at: moved) }
        #expect(!FileManager.default.fileExists(atPath: store.folderURL(for: item.id).path))
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: "item.json").path))

        // Put back from the macOS Trash, it is in Somewhere's Trash again.
        try FileManager.default.copyItem(at: moved, to: store.folderURL(for: item.id))
        #expect(try store.readItems().trashed.map(\.id) == [item.id])
        // Already gone is nothing to complain about.
        #expect(try store.deleteForGood(itemID: UUID()) == nil)
    }

    @Test func deletingForGoodAsksFirst() async throws {
        let one = try await note("One")
        let two = try await note("Two")
        try store.trash(itemID: one.id)
        let model = await loaded()
        model.section = .trash
        model.select(one.id)
        #expect(model.handle(.delete, modifiers: []))
        #expect(model.pendingDelete == [one.id])
        #expect(model.pendingTrash.isEmpty)
        #expect(model.trashed.count == 1)

        // What is deleted while the question is open isn't part of the answer.
        model.confirmEmptyTrash()
        model.trash([two.id])
        #expect(model.pendingDelete == [one.id])
        // Nothing to sort or mark in the Trash.
        #expect(!model.handle(.character("f"), modifiers: []))
        #expect(!model.handle(.character("k"), modifiers: []))
        await settle(model)
    }

    @Test func theDetailViewMovesThroughTheTrash() async throws {
        let one = try await note("One")
        let two = try await note("Two")
        try store.trash(itemID: one.id, now: Date(timeIntervalSince1970: 1_765_000_100))
        try store.trash(itemID: two.id, now: Date(timeIntervalSince1970: 1_765_000_000))
        let model = await loaded()
        model.section = .trash
        model.open(one.id)
        #expect(model.neighbour(offset: 1) == two.id)
        #expect(model.handle(.delete, modifiers: .command))
        #expect(model.pendingDelete == [one.id])
        model.putBack([one.id])
        #expect(model.openItemID == two.id)
        #expect(model.neighbour(offset: -1) == nil)
        model.putBack([two.id])
        #expect(model.openItem == nil)
        await settle(model)
    }

    @Test func theTrashIsSearchedOnItsOwn() async throws {
        let gone = try await note("Blue door")
        let kept = try await note("Blue chair")
        try store.trash(itemID: gone.id)
        let model = await loaded(index: try makeIndex())
        model.section = .trash
        model.query.text = "blue"
        await model.textSearch?.value
        #expect(model.section == .trash)
        #expect(model.visibleItems.map(\.id) == [gone.id])
        model.section = .all
        await model.textSearch?.value
        #expect(model.visibleItems.map(\.id) == [kept.id])
    }

    @Test func filtersOfferWhatIsInTheOpenPlace() async throws {
        let gone = try await note("Gone", tags: ["secret"])
        _ = try await note("Kept", tags: ["open"])
        try store.trash(itemID: gone.id)
        let model = await loaded()
        model.section = .all
        #expect(model.usedTags == ["open"])
        #expect(model.usedApps == ["App Kept"])
        model.section = .trash
        #expect(model.usedTags == ["secret"])
        #expect(model.usedApps == ["App Gone"])
        #expect(model.usedSites == ["gone.example.com"])
        model.query.tag = "secret"
        #expect(model.visibleItems.map(\.id) == [gone.id])
        // Nothing outside the Trash has the tag, so the filter goes.
        model.section = .all
        #expect(model.query.tag == nil)
    }
}
