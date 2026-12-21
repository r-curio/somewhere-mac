import Foundation
import Testing
@testable import Somewhere

final class LibraryStoreTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private var source: URL { folder.url.appending(path: "Source", directoryHint: .isDirectory) }

    private func sourceFile(_ name: String) throws -> URL {
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        return source.appending(path: name)
    }

    private func sampleItem(type: ItemType = .image) -> Item {
        Item(
            type: type,
            title: "Warm gradient poster",
            tags: ["poster", "gradient"],
            palette: ["#F2A03D", "#1E1E1E"],
            source: ItemSource(appName: "Safari", bundleID: "com.apple.Safari", url: URL(string: "https://example.com/poster")),
            createdAt: Date(timeIntervalSince1970: 1_765_000_000),
            ai: ItemAI(imageLabels: ["poster"], ocrText: "SUMMER", processedAt: Date(timeIntervalSince1970: 1_765_000_100))
        )
    }

    // MARK: - Round-trips

    @Test func itemSidecarRoundTripsThroughJSON() throws {
        var item = sampleItem()
        item.spaceIDs = [UUID(), UUID()]
        item.ai.suggestedSpaceID = UUID()
        let data = try LibraryStore.encoder.encode(ItemSidecar(schemaVersion: 1, value: item))
        let decoded = try LibraryStore.decoder.decode(ItemSidecar.self, from: data)
        #expect(decoded.schemaVersion == 1)
        #expect(decoded.value == item)
    }

    @Test func sidecarJSONIsFlatWithSchemaVersion() throws {
        let data = try LibraryStore.encoder.encode(ItemSidecar(schemaVersion: 1, value: sampleItem()))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["schemaVersion"] as? Int == 1)
        #expect(json["type"] as? String == "image")
        #expect(json["title"] as? String == "Warm gradient poster")
        #expect(json["createdAt"] as? String == "2025-12-06T05:46:40Z")
    }

    @Test(arguments: ItemType.allCases)
    func everyTypeRoundTripsThroughTheStore(type: ItemType) async throws {
        var item = sampleItem(type: type)
        item.text = type == .quote || type == .note ? "Less, but better." : nil
        let created = try await store.create(item)
        #expect(try store.item(id: item.id) == created)
        #expect(created == item)
    }

    @Test func spaceRoundTripsThroughTheStore() throws {
        let space = try store.createSpace(named: "Brand refresh")
        #expect(try store.space(id: space.id) == space)
        #expect(FileManager.default.fileExists(atPath: store.spaceURL(for: space.id).path))
    }

    // MARK: - Items CRUD

    @Test func createCopiesOriginalAndWritesSidecar() async throws {
        let png = try sourceFile("Poster.PNG")
        try Fixtures.writeImage(width: 200, height: 100, to: png)

        let item = try await store.create(sampleItem(), original: png)

        #expect(item.originalFilename == "original.png")
        let original = try #require(store.originalURL(for: item))
        #expect(try Data(contentsOf: original) == Data(contentsOf: png))
        #expect(FileManager.default.fileExists(atPath: store.sidecarURL(for: item.id).path))
        #expect(FileManager.default.fileExists(atPath: png.path), "The source file is copied, not moved")
    }

    @Test func createWithoutOriginalForTextItems() async throws {
        let note = Item(type: .note, text: "Try a serif for the headline")
        let created = try await store.create(note)
        #expect(created.originalFilename == nil)
        #expect(store.originalURL(for: created) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(for: note.id).path))
    }

    @Test func createRejectsADuplicateID() async throws {
        let item = sampleItem()
        try await store.create(item)
        await #expect(throws: LibraryError.itemAlreadyExists(item.id)) {
            try await store.create(item)
        }
    }

    @Test func updateOnlyRewritesTheSidecar() async throws {
        let png = try sourceFile("a.png")
        try Fixtures.writeImage(width: 64, height: 64, to: png)
        let created = try await store.create(sampleItem(), original: png)
        let originalURL = try #require(store.originalURL(for: created))
        let originalBefore = try Data(contentsOf: originalURL)
        let thumbnailBefore = try Data(contentsOf: store.thumbnailURL(for: created.id))

        let space = try store.createSpace(named: "Moodboard")
        var edited = created
        edited.title = "Renamed"
        edited.tags.append("orange")
        edited.spaceIDs = [space.id]
        edited.inInbox = false
        edited.originalFilename = "something-else.png"
        edited.createdAt = .distantPast
        let later = Date(timeIntervalSince1970: 1_766_000_000)
        let updated = try store.update(edited, now: later)

        #expect(updated.title == "Renamed")
        #expect(updated.modifiedAt == later)
        #expect(updated.createdAt == created.createdAt, "Creation date can't be edited")
        #expect(updated.originalFilename == "original.png", "The original can't be swapped")
        #expect(try store.item(id: created.id) == updated)
        #expect(try Data(contentsOf: originalURL) == originalBefore)
        #expect(try Data(contentsOf: store.thumbnailURL(for: created.id)) == thumbnailBefore)
        #expect(try store.items(inSpace: space.id).map(\.id) == [created.id])
        #expect(try store.space(id: space.id) == space, "Adding an item to a Space doesn't touch the Space file")
    }

    @Test func updateOfMissingItemThrows() {
        let item = sampleItem()
        #expect(throws: LibraryError.itemNotFound(item.id)) {
            try store.update(item)
        }
    }

    @Test func allItemsIsNewestFirstAndSkipsUnfinishedOrBrokenFolders() async throws {
        #expect(try store.allItems().isEmpty)

        let older = try await store.create(Item(type: .note, createdAt: Date(timeIntervalSince1970: 1_000)))
        let newer = try await store.create(Item(type: .quote, createdAt: Date(timeIntervalSince1970: 2_000)))

        // A folder still syncing, with no sidecar yet.
        try FileManager.default.createDirectory(at: store.folderURL(for: UUID()), withIntermediateDirectories: true)
        // A sidecar that isn't valid JSON.
        let broken = UUID()
        try FileManager.default.createDirectory(at: store.folderURL(for: broken), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.sidecarURL(for: broken))
        // Something that isn't an item folder at all.
        try Data().write(to: store.itemsURL.appending(path: ".DS_Store"))

        #expect(try store.allItems().map(\.id) == [newer.id, older.id])
    }

    @Test func returnedItemEqualsWhatReadsBackEvenWithFractionalDates() async throws {
        var item = sampleItem()
        item.createdAt = Date(timeIntervalSince1970: 1_765_000_000.75)
        item.ai.processedAt = Date(timeIntervalSince1970: 1_765_000_050.4)
        let created = try await store.create(item)
        #expect(try store.item(id: item.id) == created)

        var edited = created
        edited.ai.processedAt = Date(timeIntervalSince1970: 1_765_000_099.9)
        let updated = try store.update(edited, now: Date(timeIntervalSince1970: 1_766_000_000.5))
        #expect(try store.item(id: item.id) == updated)
    }

    @Test func sidecarInTheWrongFolderIsRejected() async throws {
        let item = try await store.create(sampleItem())
        let otherID = UUID()
        try FileManager.default.createDirectory(at: store.folderURL(for: otherID), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: store.sidecarURL(for: item.id), to: store.sidecarURL(for: otherID))

        #expect(throws: LibraryError.idMismatch(folder: otherID, sidecar: item.id)) {
            try store.item(id: otherID)
        }
        #expect(try store.allItems().map(\.id) == [item.id])
    }

    // MARK: - Spaces CRUD

    @Test func spacesCRUD() throws {
        let b = try store.createSpace(named: "branding")
        let a = try store.createSpace(named: "Architecture")
        #expect(try store.allSpaces().map(\.name) == ["branding", "Architecture"])
        try store.moveSpace(id: a.id, to: 0)
        #expect(try store.allSpaces().map(\.name) == ["Architecture", "branding"])

        var renamed = a
        renamed.name = "Buildings"
        let later = Date(timeIntervalSince1970: 1_766_000_000)
        let updated = try store.update(renamed, now: later)
        #expect(updated.modifiedAt == later)
        #expect(try store.space(id: a.id).name == "Buildings")

        try store.delete(spaceID: b.id)
        #expect(try store.allSpaces().map(\.id) == [a.id])
        #expect(throws: LibraryError.spaceNotFound(b.id)) { try store.space(id: b.id) }
    }

    @Test func deletingASpaceLeavesItemSidecarsAlone() async throws {
        let space = try store.createSpace(named: "Old project")
        var item = sampleItem()
        item.spaceIDs = [space.id]
        try await store.create(item)
        let sidecarBefore = try Data(contentsOf: store.sidecarURL(for: item.id))

        try store.delete(spaceID: space.id)

        #expect(try Data(contentsOf: store.sidecarURL(for: item.id)) == sidecarBefore)
    }

    // MARK: - Thumbnails

    @Test func thumbnailForALargeImageFitsTheMaximumSize() async throws {
        let png = try sourceFile("big.png")
        try Fixtures.writeImage(width: 2_000, height: 1_000, alpha: true, to: png)
        let item = try await store.create(sampleItem(), original: png)
        let size = try #require(Fixtures.pixelSize(of: store.thumbnailURL(for: item.id)))
        #expect(size.width == Thumbnailer.maxPixelSize)
        #expect(size.height == Thumbnailer.maxPixelSize / 2)
    }

    @Test func thumbnailForAGIF() async throws {
        let gif = try sourceFile("loop.gif")
        try Fixtures.writeGIF(width: 120, height: 80, to: gif)
        let item = try await store.create(sampleItem(type: .gif), original: gif)
        let size = try #require(Fixtures.pixelSize(of: store.thumbnailURL(for: item.id)))
        #expect(size.width == 120 && size.height == 80)
    }

    @Test func thumbnailForAVideo() async throws {
        let movie = try sourceFile("clip.mov")
        try await Fixtures.writeMovie(width: 320, height: 240, to: movie)
        let item = try await store.create(sampleItem(type: .video), original: movie)
        let size = try #require(Fixtures.pixelSize(of: store.thumbnailURL(for: item.id)))
        #expect(size.width == 320 && size.height == 240)
    }

    @Test func noThumbnailForFilesThatAreNotPictures() async throws {
        let text = try sourceFile("notes.txt")
        try Data("hello".utf8).write(to: text)
        let item = try await store.create(Item(type: .note), original: text)
        #expect(item.originalFilename == "original.txt")
        #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(for: item.id).path))
    }

    @Test func audioFilesAreNotThumbnailed() {
        #expect(!Thumbnailer.canMakeThumbnail(from: URL(filePath: "/tmp/song.mp3")))
        #expect(Thumbnailer.canMakeThumbnail(from: URL(filePath: "/tmp/clip.mov")))
        #expect(Thumbnailer.canMakeThumbnail(from: URL(filePath: "/tmp/clip.mp4")))
    }

    // MARK: - Schema migration

    /// A pretend version 2 that renamed `title` to `name`, to exercise the migration path.
    private static let renameTitleMigrator = SchemaMigrator(currentVersion: 2, steps: [
        1: { json in
            json["name"] = json.removeValue(forKey: "title")
        },
    ])

    private struct ItemV2: Codable, Sendable {
        var id: UUID
        var name: String
    }

    @Test func migratorUpgradesOldSidecarsStepByStep() throws {
        let v1 = try LibraryStore.encoder.encode(ItemSidecar(schemaVersion: 1, value: sampleItem()))
        let migrated = try Self.renameTitleMigrator.migrate(v1)
        let decoded = try LibraryStore.decoder.decode(Sidecar<ItemV2>.self, from: migrated)
        #expect(decoded.schemaVersion == 2)
        #expect(decoded.value.name == "Warm gradient poster")
    }

    @Test func storeReadsAnOldSidecarThroughTheMigrator() async throws {
        // Written by "Somewhere 1" whose item schema is version 1...
        let store = LibraryStore(rootURL: store.rootURL, itemMigrator: SchemaMigrator(currentVersion: 1))
        let item = try await store.create(sampleItem())
        // ...and read by a Somewhere whose schema is version 2, where tags are stored upper-case.
        let migrator = SchemaMigrator(currentVersion: 2, steps: [
            1: { json in
                let tags = json["tags"] as? [String] ?? []
                json["tags"] = tags.map { $0.uppercased() }
            },
        ])
        let newerStore = LibraryStore(rootURL: store.rootURL, itemMigrator: migrator)

        let read = try newerStore.item(id: item.id)
        #expect(read.tags == ["POSTER", "GRADIENT"])

        // Reading never writes: the file stays at version 1 until the item is next saved.
        let onDisk = try JSONSerialization.jsonObject(with: Data(contentsOf: store.sidecarURL(for: item.id))) as? [String: Any]
        #expect(onDisk?["schemaVersion"] as? Int == 1)

        try newerStore.update(read)
        let afterSave = try JSONSerialization.jsonObject(with: Data(contentsOf: store.sidecarURL(for: item.id))) as? [String: Any]
        #expect(afterSave?["schemaVersion"] as? Int == 2)
    }

    @Test func sidecarFromANewerSomewhereIsRefused() async throws {
        let item = try await store.create(sampleItem())
        let olderStore = LibraryStore(rootURL: store.rootURL, itemMigrator: SchemaMigrator(currentVersion: 0))
        #expect(throws: LibraryError.newerSchemaVersion(found: 3, supported: 0)) {
            try olderStore.item(id: item.id)
        }
    }

    @Test func missingMigrationStepIsAnError() throws {
        let v1 = try LibraryStore.encoder.encode(ItemSidecar(schemaVersion: 1, value: sampleItem()))
        #expect(throws: LibraryError.missingMigration(from: 1)) {
            try SchemaMigrator(currentVersion: 2).migrate(v1)
        }
    }

    @Test func sidecarWithoutSchemaVersionIsAnError() throws {
        let data = try LibraryStore.encoder.encode(sampleItem())
        #expect(throws: LibraryError.missingSchemaVersion) {
            try SchemaMigrator.items.migrate(data)
        }
    }

    @Test func defaultRootIsInApplicationSupport() throws {
        let url = try LibraryStore.defaultRootURL()
        #expect(url.path.hasSuffix("Application Support/Nen/Library"))
    }
}
