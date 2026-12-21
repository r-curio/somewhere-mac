import Foundation
import Testing
@testable import Somewhere

@Suite struct LibraryIndexTests {
    private let folder: TemporaryFolder
    private let store: LibraryStore
    private var databaseURL: URL { folder.url.appending(path: "Index/test.sqlite") }

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    @Test(arguments: [
        "\"", "\"\"", "*", "-", "AND", "a AND", "NOT NEAR(", "title:", "^a", "{a b}: c", "a\0b", "🌅", "a 🌅", "'; DROP",
        "\u{301}", "a\"\u{301}", "a* \"b", "()", "\\", "e\u{301}",
    ])
    func anyInputIsAValidSearch(_ text: String) throws {
        _ = try LibraryIndex(store: store, databaseURL: databaseURL).search(text)
    }

    @Test func wordsAreQuotedAndOnlyTheLastIsAPrefix() {
        #expect(SearchQuery.match(for: " warm  grad ") == "\"warm\" \"grad\"*")
        #expect(SearchQuery.match(for: "say \"hi\" &") == "\"say\" \"\"\"hi\"\"\"*")
        #expect(SearchQuery.match(for: "") == nil)
        #expect(SearchQuery.match(for: "… \"\" - 🌅") == nil)
    }

    @Test func followsEditsRepairsAndDeletions() async throws {
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        let item = try await store.create(Item(type: .note, title: "Café sign"))
        try index.sync()
        #expect(try index.search("CAFE si") == [item.id])

        // Probably within the same second, which is as fine as the sidecar's own dates go.
        try store.edit(itemID: item.id) { $0.title = "Cold sign" }
        try index.sync()
        #expect(try index.search("cafe").isEmpty)
        #expect(try index.search("cold") == [item.id])

        let good = try Data(contentsOf: store.sidecarURL(for: item.id))
        try Data("{".utf8).write(to: store.sidecarURL(for: item.id))
        try index.sync()
        #expect(try index.search("cold").isEmpty)
        try good.write(to: store.sidecarURL(for: item.id))
        try index.sync()
        #expect(try index.search("cold") == [item.id])

        try FileManager.default.removeItem(at: store.folderURL(for: item.id))
        try index.sync()
        #expect(try index.search("cold").isEmpty)
    }

    @Test func aDamagedIndexIsRebuilt() async throws {
        let item = try await store.create(Item(type: .note, title: "Kept"))
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(repeating: 7, count: 9_000).write(to: databaseURL)
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        try index.sync()
        #expect(try index.search("kept") == [item.id])

        // Deleted under a running app.
        try FileManager.default.removeItem(at: databaseURL)
        try index.sync()
        #expect(try index.search("kept") == [item.id])
    }
}
