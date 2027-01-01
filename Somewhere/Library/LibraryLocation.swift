import Foundation

extension LibraryStore {
    /// The library in use. Everything that reads or saves asks here, so a debug library can never
    /// be shown while saves go to the real one.
    ///
    /// Debug builds can point it elsewhere with `-SomewhereLibraryPath <folder>`, or use a throwaway
    /// library of made-up items with `-SomewhereFixtureItems <count>`. A count of 0 starts empty.
    static func currentRootURL(defaults: UserDefaults = .standard) throws -> URL {
        #if DEBUG
        if let path = debugPath(defaults) {
            return URL(filePath: path, directoryHint: .isDirectory)
        }
        if let count = fixtureCount(defaults: defaults) {
            return FileManager.default.temporaryDirectory
                .appending(path: "SomewhereFixtures-\(count)", directoryHint: .isDirectory)
        }
        #endif
        return try defaultRootURL()
    }

    /// The library in use, with its sidecars also kept beside the search index.
    static func current() throws -> LibraryStore { keepingItems(at: try currentRootURL()) }

    static func keepingItems(at rootURL: URL, databaseURL: URL? = nil) -> LibraryStore {
        let index = try? databaseURL ?? LibraryIndex.defaultDatabaseURL(for: rootURL)
        return LibraryStore(rootURL: rootURL, savedItemsURL: index.map { SideDatabase.url("items", besideIndexAt: $0) })
    }

    static func isShowingDefault(defaults: UserDefaults = .standard) -> Bool {
        (try? currentRootURL(defaults: defaults) == defaultRootURL()) == true
    }

    #if DEBUG
    // Keep older test launches isolated from the real library after the rename.
    private static func debugPath(_ defaults: UserDefaults) -> String? {
        defaults.string(forKey: "SomewhereLibraryPath") ?? defaults.string(forKey: "NenLibraryPath")
    }

    /// How many made-up items to show, or `nil` when not using any.
    static func fixtureCount(defaults: UserDefaults = .standard) -> Int? {
        guard debugPath(defaults) == nil else { return nil }
        for key in ["SomewhereFixtureItems", "NenFixtureItems"] where defaults.object(forKey: key) != nil {
            return max(0, defaults.integer(forKey: key))
        }
        return nil
    }
    #endif
}
