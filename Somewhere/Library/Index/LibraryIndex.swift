import CryptoKit
import Foundation
import GRDB
import os

/// Full-text search and picture sizes for a library, kept in SQLite outside the library folder.
///
/// The item folders are the only source of truth. The index can be deleted at any time
/// and is rebuilt from them, so it is never synced or backed up. Several processes may
/// use the same index at once. See `docs/library-format.md`.
final class LibraryIndex: Sendable {
    private let store: LibraryStore
    private let databaseURL: URL

    private let current: OSAllocatedUnfairLock<IndexDatabase>
    /// One sync at a time in this process. SQLite's write lock does the same between processes.
    private let syncLock = NSLock()

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "LibraryIndex")

    /// Opens the index, starting an empty one if it is missing, damaged or from another version
    /// of Somewhere. Call `sync()` to fill it.
    init(store: LibraryStore, databaseURL: URL) throws {
        self.store = store
        self.databaseURL = databaseURL
        current = OSAllocatedUnfairLock(initialState: try IndexDatabase.open(at: databaseURL))
    }

    /// `~/Library/Application Support/Nen/Index/<hash of the library's path>.sqlite`, so each
    /// library has its own index and every process finds the same one.
    static func defaultDatabaseURL(for rootURL: URL) throws -> URL {
        let path = rootURL.standardizedFileURL.resolvingSymlinksInPath().path
        let hash = SHA256.hash(data: Data(path.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Nen/Index/\(hash).sqlite", directoryHint: .notDirectory)
    }

    // MARK: - Reading

    /// The items matching every word of `text`, best first. The last word may be unfinished.
    /// Finds either what is in the Trash or what isn't, never both.
    func search(_ text: String, inTrash: Bool = false) throws -> [UUID] {
        guard let query = SearchQuery.match(for: text) else { return [] }
        return try read { db in
            // Weights follow the column order: title, tags, text, source, ocr, labels.
            try String.fetchAll(db, sql: """
                SELECT item.id FROM itemText JOIN item ON item.rowid = itemText.rowid
                WHERE itemText MATCH ? AND item.trashed = ?
                ORDER BY bm25(itemText, 10, 8, 4, 3, 1, 1), item.createdAt DESC, item.id
                """, arguments: [query, inTrash])
                .compactMap(UUID.init(uuidString:))
        }
    }

    /// The size of each picture item's original, as it is displayed.
    func pixelSizes() throws -> [UUID: PixelSize] {
        try read { db in
            var sizes: [UUID: PixelSize] = [:]
            let rows = try Row.fetchCursor(db, sql: "SELECT id, width, height FROM item WHERE width IS NOT NULL")
            while let row = try rows.next() {
                guard let id = UUID(uuidString: row[0]) else { continue }
                sizes[id] = PixelSize(width: row[1], height: row[2])
            }
            return sizes
        }
    }

    /// Reads, repairing the index first if it turns out to be damaged or was deleted.
    private func read<T>(_ value: (Database) throws -> T) throws -> T {
        let database = database
        do {
            return try database.pool.read(value)
        } catch let error as DatabaseError where IndexDatabase.isUnusable(error) {
            Self.logger.error("Rebuilding the index after a failed read: \(error)")
            try syncLock.withLock {
                try replace(database)
                try update()
            }
            return try self.database.pool.read(value)
        }
    }

    private var database: IndexDatabase { current.withLock { $0 } }

    // MARK: - Following the library

    /// Brings the index up to date with the item folders, reading only sidecars that are new
    /// or changed. Blocks while another process is syncing the same index.
    func sync() throws {
        try syncLock.withLock {
            // Deleted or rebuilt by someone else since it was opened: follow the new file.
            if !database.isStillInPlace {
                try replace(database)
            }
            try update()
        }
    }

    /// For the grid, which has to keep working when the index doesn't.
    func syncedPixelSizes() -> [UUID: PixelSize] {
        do {
            try sync()
        } catch {
            Self.logger.error("Could not update the index: \(error)")
        }
        return (try? pixelSizes()) ?? [:]
    }

    /// Swaps in a working file for `old`: the one another process has put in its place, or a new one.
    private func replace(_ old: IndexDatabase) throws {
        let opened = try IndexDatabase.open(at: databaseURL, replacing: old)
        current.withLock { $0 = opened }
    }

    /// The file can be deleted or rebuilt again while this is at work, so it gets a few tries.
    private func update(triesLeft: Int = 2) throws {
        let database = database
        do {
            try update(database.pool)
        } catch let error as DatabaseError where triesLeft > 0 && IndexDatabase.isUnusable(error) {
            Self.logger.error("Rebuilding a damaged index: \(error)")
            try replace(database)
            try update(triesLeft: triesLeft - 1)
        }
    }

    private func update(_ pool: DatabasePool) throws {
        let start = ContinuousClock.now
        var indexed = 0
        var removed = 0

        // The folder is read while holding SQLite's write lock, so when two processes sync at
        // once the second one waits, then finds the work done. An older read never lands last.
        try pool.write { db in
            var known = try IndexedItem.fetchAllByID(db)
            var changed: [(id: UUID, stamp: FileStamp, existing: IndexedItem?)] = []
            for id in try store.subfolderIDs(of: store.itemsURL) {
                // Taken before reading: a save that lands in between is seen as a change next time.
                guard let stamp = FileStamp(of: store.sidecarURL(for: id)) else { continue }
                let existing = known[id]
                if var existing, existing.sidecar == stamp {
                    known[id] = nil
                    if existing.picture.needsMeasuring(in: store) {
                        existing.picture.measure(in: store)
                        try existing.updatePicture(db)
                    }
                    continue
                }
                changed.append((id, stamp, existing))
            }
            // The slow part of a first sync: opening every sidecar and picture.
            let read = changed.concurrentMap { change -> (item: Item, picture: IndexedPicture)? in
                // Left out of the index like it is left out of the grid, and tried again next time.
                guard let item = try? store.item(id: change.id) else { return nil }
                var picture = change.existing?.picture ?? IndexedPicture()
                picture.describe(item)
                if picture.needsMeasuring(in: store) {
                    picture.measure(in: store)
                }
                return (item, picture)
            }
            for (change, read) in zip(changed, read) {
                guard let read else { continue }
                known[change.id] = nil
                try IndexedItem.save(read.item, sidecar: change.stamp, picture: read.picture, replacing: change.existing?.rowID, in: db)
                indexed += 1
            }
            // What is left has no readable sidecar any more.
            for item in known.values {
                try item.delete(db)
                removed += 1
            }
        }

        let elapsed = ContinuousClock.now - start
        if indexed + removed > 0 {
            Self.logger.notice("Indexed \(indexed) and removed \(removed) items in \(elapsed, privacy: .public)")
        } else {
            Self.logger.debug("Nothing to index, checked in \(elapsed, privacy: .public)")
        }
    }
}
