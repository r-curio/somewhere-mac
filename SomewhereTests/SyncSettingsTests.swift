import Foundation
import Testing
@testable import Somewhere

struct SyncSettingsTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "SomewhereTests-\(UUID().uuidString)/Library", directoryHint: .isDirectory)

    @Test func showInFinderOpensTheLibraryInUse() throws {
        var opened: [URL] = []
        #expect(LibraryFolder.show { opened.append($0); return true })
        #expect(opened == [try LibraryStore.currentRootURL()])
    }

    @Test func saysWhenItCouldNotOpen() {
        #expect(!LibraryFolder.show(at: root) { _ in false })
        #expect(!LibraryFolder.show(at: nil) { _ in true })
    }

    /// What the table says about saves, Spaces, tags, the index and collapsed Spaces rests on this.
    /// If it fails, the table needs another look.
    @MainActor
    @Test func savesAndSpacesAreInTheFolderAndTheRestIsNot() async throws {
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let name = "SomewhereTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        let store = LibraryStore(rootURL: root)
        let space = try store.createSpace(named: "Posters")
        let item = try await store.create(Item(type: .note, text: "Words", tags: ["print"], spaceIDs: [space.id]))
        LibraryModel(store: store, defaults: defaults).setCollapsed(space.id, true)

        let paths = try #require(FileManager.default.subpaths(atPath: root.path))
        #expect(Set(paths) == [
            "Items", "Items/\(item.id)", "Items/\(item.id)/item.json", "Spaces", "Spaces/\(space.id).json",
        ])
        #expect(defaults.stringArray(forKey: LibraryModel.collapsedKey) == [space.id.uuidString])
        #expect(try !LibraryIndex.defaultDatabaseURL(for: root).path.hasPrefix(root.path))
        #expect(SyncedData.allCases.filter(\.willSync) == [.library])
    }
}
