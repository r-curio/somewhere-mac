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
        let found = try searchWords(text, inTrash: inTrash)
        return found.saves + found.pages
    }

    /// The same, with those that need the words of their page for it apart from the others.
    func searchWords(_ text: String, inTrash: Bool = false) throws -> (saves: [UUID], pages: [UUID]) {
        guard let query = SearchQuery.match(for: text) else { return ([], []) }
        func find(_ query: String, in db: Database) throws -> [UUID] {
            // Weights follow the column order: title, tags, text, source, ocr, labels, page.
            try String.fetchAll(db, sql: """
                SELECT item.id FROM itemText JOIN item ON item.rowid = itemText.rowid
                WHERE itemText MATCH ? AND item.trashed = ?
                ORDER BY bm25(itemText, 10, 8, 4, 3, 1, 1, 1), item.createdAt DESC, item.id
                """, arguments: [query, inTrash])
                .compactMap(UUID.init(uuidString:))
        }
        return try read { db in
            let saves = try find("- {page} : (\(query))", in: db), known = Set(saves)
            return (saves, try find(query, in: db).filter { !known.contains($0) })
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

    // MARK: - The search model

    /// Those of `ids` closest to `meaning`, closest first, and which of `ids` the model has read. Each save counts for
    /// the part of it, or the picture, that is closest: an article is found for one paragraph.
    func search(for meaning: Embedding, among ids: Set<UUID>) throws -> (found: [UUID], read: Set<UUID>) {
        let parts = try savedParts()
        let ranked = parts.closeness(to: meaning).filter { ids.contains($0.key) }
            .sorted { ($1.value, $0.key.uuidString) < ($0.value, $1.key.uuidString) }
        let best = ranked.first?.value ?? 0
        let found = ranked.prefix(Self.meaningLimit).prefix { $0.value >= max(Self.closeEnough, best - Self.farthestBehind) }
        return (found.map(\.key), Set(ranked.map(\.key)))
    }

    /// The model finds everything a little alike, 0.57 on average. Of 144 searches for something that was saved, 141
    /// kept it with these two, among 4 results in most. Something that was never saved still finds its nearest few.
    static let closeEnough = 0.62
    /// What is further behind the best is left out.
    static let farthestBehind = 0.08

    /// Saves the model has yet to read, or read again, newest first and those in the Trash last. And how many there are in all.
    func unreadSaves() throws -> (saves: [UnreadSave], total: Int) {
        try read { db in
            let source = "item.modified || ':' || item.size || ' ' || ifnull(item.page, '')"
            let pictures = ItemType.allCases.filter { LookBackfill.isPicture(Item(type: $0)) && $0 != .post }.map { "'\($0.rawValue)'" }.joined(separator: ", ")
            let rows = try Row.fetchAll(db, sql: """
                SELECT id, source, needsWords, needsPicture FROM (
                    SELECT item.id, \(source) AS source, item.trashed, item.createdAt,
                        reading.source IS NOT \(source) AS needsWords,
                        ifnull(reading.picture, 0) = 0 AND (item.type IN (\(pictures)) OR item.type = '\(ItemType.post.rawValue)' AND item.original IS NOT NULL) AS needsPicture
                    FROM item LEFT JOIN reading ON reading.id = item.id
                ) WHERE needsWords OR needsPicture ORDER BY trashed, createdAt DESC
                """)
            let saves = rows.compactMap { row in
                UUID(uuidString: row[0]).map { UnreadSave(id: $0, words: row[2] ? row[1] : nil, needsPicture: row[3]) }
            }
            return (saves, try Int.fetchOne(db, sql: "SELECT count(*) FROM item") ?? 0)
        }
    }

    /// The words the model last read of a save.
    func wordsStamp(of id: UUID) throws -> String? {
        try read { try String.fetchOne($0, sql: "SELECT stamp FROM reading WHERE id = ?", arguments: [id.uuidString]) }
    }

    /// `parts` is `nil` when the words are the same as before.
    func keepWords(_ parts: [Embedding]?, stamp: String, source: String, of id: UUID) throws {
        try database.pool.write { db in
            try db.execute(sql: """
                INSERT INTO reading (id, source, stamp) VALUES (?, ?, ?)
                ON CONFLICT (id) DO UPDATE SET source = excluded.source, stamp = excluded.stamp
                """, arguments: [id.uuidString, source, stamp])
            guard let parts else { return }
            try db.execute(sql: "DELETE FROM part WHERE id = ? AND number >= 0", arguments: [id.uuidString])
            for (number, part) in parts.enumerated() {
                try db.execute(sql: "INSERT INTO part (id, number, embedding) VALUES (?, ?, ?)", arguments: [id.uuidString, number, part.data])
            }
        }
        if parts != nil { forgetParts() }
    }

    func keepPicture(_ picture: Embedding, of id: UUID) throws {
        try database.pool.write { db in
            try db.execute(sql: """
                INSERT INTO reading (id, picture) VALUES (?, 1) ON CONFLICT (id) DO UPDATE SET picture = 1
                """, arguments: [id.uuidString])
            try db.execute(sql: "INSERT OR REPLACE INTO part (id, number, embedding) VALUES (?, -1, ?)", arguments: [id.uuidString, picture.data])
        }
        forgetParts()
    }

    /// Read once and kept until one changes, as every search goes through all of them.
    private let parts = OSAllocatedUnfairLock<(value: SavedParts?, change: Int)>(initialState: (nil, 0))

    private func forgetParts() {
        parts.withLock { $0 = (nil, $0.change + 1) }
    }

    private func savedParts() throws -> SavedParts {
        let (known, change) = parts.withLock { $0 }
        if let known { return known }
        let found = try read { db in
            var found = SavedParts()
            let rows = try Row.fetchCursor(db, sql: "SELECT id, embedding FROM part ORDER BY id")
            while let row = try rows.next() {
                if let id = UUID(uuidString: row[0]), let embedding = Embedding(data: row[1]) { found.append(embedding, of: id) }
            }
            return found
        }
        // One may have changed while these were being read.
        parts.withLock { if $0.change == change { $0.value = found } }
        return found
    }

    // MARK: - Embeddings from macOS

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
        forgetParts()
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
                // Also for other types, as that is cheaper than reading the sidecar to know.
                let page = FileStamp(of: store.pageWordsURL(for: id))?.text
                if var existing, existing.sidecar == stamp, existing.page == page, existing.hasMeaning || !WordMeaning.isAvailable {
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
            let read = changed.concurrentMap { change -> (item: Item, picture: IndexedPicture, meaning: Embedding?, page: (stamp: String, words: String)?)? in
                // Left out of the index like it is left out of the grid, and tried again next time.
                guard let item = try? store.item(id: change.id) else { return nil }
                var picture = change.existing?.picture ?? IndexedPicture()
                picture.describe(item)
                if picture.needsMeasuring(in: store) {
                    picture.measure(in: store)
                }
                // Taken before reading, like the sidecar's.
                let page = FileStamp(of: store.pageWordsURL(for: change.id)).flatMap { stamp in store.pageWords(of: change.id).map { (stamp.text, $0) } }
                return (item, picture, WordMeaning.of(item.subject), page)
            }
            for (change, read) in zip(changed, read) {
                guard let read else { continue }
                known[change.id] = nil
                try IndexedItem.save(
                    read.item, sidecar: change.stamp, picture: read.picture, meaning: read.meaning, page: read.page,
                    replacing: change.existing?.rowID, in: db
                )
                indexed += 1
            }
            // What is left has no readable sidecar any more.
            for item in known.values {
                try item.delete(db)
                removed += 1
            }
            for id in Set(known.keys).subtracting(folders) {
                for table in ["look", "reading", "part"] {
                    try db.execute(sql: "DELETE FROM \(table) WHERE id = ?", arguments: [id.uuidString])
                }
            }
        }

        if removed > 0 { forgetParts() }
        let elapsed = ContinuousClock.now - start
        if indexed + removed > 0 {
            Self.logger.notice("Indexed \(indexed) and removed \(removed) items in \(elapsed, privacy: .public)")
        } else {
            Self.logger.debug("Nothing to index, checked in \(elapsed, privacy: .public)")
        }
    }
}

/// A save the search model has yet to read.
struct UnreadSave: Hashable, Sendable {
    let id: UUID
    /// The files its words are in, when they are to be read.
    var words: String?
    var needsPicture: Bool
}
