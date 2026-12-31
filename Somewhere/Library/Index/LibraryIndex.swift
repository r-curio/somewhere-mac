import CryptoKit
import Foundation
import GRDB
import os

/// Full-text search, search by meaning and picture sizes for a library, kept in SQLite outside the library folder.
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

    /// Those of `ids` about the same thing as `text`, closest first, whether or not they have its words.
    func searchByMeaning(_ text: String, among ids: Set<UUID>) throws -> [UUID] {
        guard let meaning = WordMeaning.of(text) else { return [] }
        let ranked = try read { try Self.meanings(in: $0) }
            .mapValues(meaning.closeness)
            .filter { $0.value >= Self.sameSubject && ids.contains($0.key) }
            .sorted { ($1.value, $0.key.uuidString) < ($0.value, $1.key.uuidString) }
        // In a large library many are a little related, so what is well behind the best is left out.
        return ranked.prefix(Self.meaningLimit).prefix { $0.value >= ranked[0].value - 0.2 }.map(\.key)
    }

    /// Below this, a few words and a save only seem related by chance.
    private static let sameSubject = 0.25
    private static let meaningLimit = 60

    /// What every item is about and how its picture looks.
    func embeddings() throws -> SaveEmbeddings {
        try read { db in
            SaveEmbeddings(subjects: try Self.meanings(in: db), looks: try Self.embeddings(in: db, sql: "SELECT id, embedding FROM look"))
        }
    }

    private static func meanings(in db: Database) throws -> [UUID: Embedding] {
        try embeddings(in: db, sql: "SELECT item.id, meaning.embedding FROM meaning JOIN item ON item.rowid = meaning.item")
    }

    /// `sql` gives an id and an embedding in each row.
    private static func embeddings(in db: Database, sql: String) throws -> [UUID: Embedding] {
        var found: [UUID: Embedding] = [:]
        let rows = try Row.fetchCursor(db, sql: sql)
        while let row = try rows.next() {
            if let id = UUID(uuidString: row[0]) { found[id] = Embedding(data: row[1]) }
        }
        return found
    }

    /// The items whose picture has been looked at.
    func idsWithLook() throws -> Set<UUID> {
        try read { db in try Set(String.fetchCursor(db, sql: "SELECT id FROM look").compactMap(UUID.init(uuidString:))) }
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

    /// Keeps how an item's picture looks. Not part of `sync()`, as looking at a whole library takes minutes.
    func setLook(_ look: Embedding, of id: UUID) throws {
        try database.pool.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO look (id, embedding) VALUES (?, ?)", arguments: [id.uuidString, look.data])
        }
    }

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
            let folders = try store.subfolderIDs(of: store.itemsURL)
            for id in folders {
                // Taken before reading: a save that lands in between is seen as a change next time.
                guard let stamp = FileStamp(of: store.sidecarURL(for: id)) else { continue }
                let existing = known[id]
                if var existing, existing.sidecar == stamp, existing.hasMeaning || !WordMeaning.isAvailable {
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
            let read = changed.concurrentMap { change -> (item: Item, picture: IndexedPicture, meaning: Embedding?)? in
                // Left out of the index like it is left out of the grid, and tried again next time.
                guard let item = try? store.item(id: change.id) else { return nil }
                var picture = change.existing?.picture ?? IndexedPicture()
                picture.describe(item)
                if picture.needsMeasuring(in: store) {
                    picture.measure(in: store)
                }
                return (item, picture, WordMeaning.of(item.subject))
            }
            for (change, read) in zip(changed, read) {
                guard let read else { continue }
                known[change.id] = nil
                try IndexedItem.save(
                    read.item, sidecar: change.stamp, picture: read.picture, meaning: read.meaning, replacing: change.existing?.rowID, in: db
                )
                indexed += 1
            }
            // What is left has no readable sidecar any more.
            for item in known.values {
                try item.delete(db)
                removed += 1
            }
            for id in Set(known.keys).subtracting(folders) {
                try db.execute(sql: "DELETE FROM look WHERE id = ?", arguments: [id.uuidString])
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
