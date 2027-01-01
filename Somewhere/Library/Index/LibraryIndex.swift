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
    /// Kept apart, and `nil` when that file can't be opened. Everything else works without.
    private let looks: SavedLooks?
    /// The same, for what the search model has read.
    private let readings: SavedReadings?
    /// What every item is about, as last read. A search by meaning goes over them for every key typed.
    private let meanings = OSAllocatedUnfairLock<(revision: Int64, all: [UUID: Embedding])?>(initialState: nil)
    /// One sync at a time in this process. SQLite's write lock does the same between processes.
    private let syncLock = NSLock()

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "LibraryIndex")

    /// Opens the index, starting an empty one if it is missing, damaged or from another version
    /// of Somewhere. Call `sync()` to fill it.
    init(store: LibraryStore, databaseURL: URL) throws {
        self.store = store
        self.databaseURL = databaseURL
        let looks = Self.opened { try SavedLooks(besideIndexAt: databaseURL) }
        let readings = Self.opened { try SavedReadings(besideIndexAt: databaseURL) }
        self.looks = looks
        self.readings = readings
        let contents = Self.contents(rescuingInto: looks, readings)
        current = OSAllocatedUnfairLock(initialState: try IndexDatabase.open(at: databaseURL, as: contents))
    }

    private static func opened<Saved>(_ open: () throws -> Saved) -> Saved? {
        do {
            return try open()
        } catch {
            logger.error("Could not open \(Saved.self): \(error)")
            return nil
        }
    }

    private static func contents(rescuingInto looks: SavedLooks?, _ readings: SavedReadings?) -> IndexDatabase.Contents {
        var contents = IndexDatabase.search
        contents.rescue = {
            try looks?.adopt(from: $0)
            try readings?.adopt(from: $0)
        }
        return contents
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
        let ranked = try read(allMeanings)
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
        guard let parts = try readings?.allParts() else { return ([], []) }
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
        guard let known = try readings?.all() else { return ([], 0) }
        return try read { db in
            let pictures = ItemType.allCases.filter { LookBackfill.isPicture(Item(type: $0)) && $0 != .post }.map { "'\($0.rawValue)'" }.joined(separator: ", ")
            let rows = try Row.fetchCursor(db, sql: """
                SELECT id, modified || ':' || size || ' ' || ifnull(page, ''), createdAt,
                    type IN (\(pictures)) OR type = '\(ItemType.post.rawValue)' AND original IS NOT NULL
                FROM item ORDER BY trashed, createdAt DESC
                """)
            var saves: [UnreadSave] = [], total = 0
            while let row = try rows.next() {
                total += 1
                guard let id = UUID(uuidString: row[0]) else { continue }
                let source: String = row[1], reading = known[id]
                let needsWords = reading?.source != source, needsPicture = row[3] && reading?.hasPicture != true
                guard needsWords || needsPicture else { continue }
                saves.append(UnreadSave(
                    id: id, createdAt: Date(timeIntervalSince1970: row[2]), words: needsWords ? source : nil, needsPicture: needsPicture
                ))
            }
            return (saves, total)
        }
    }

    /// The words the model last read of a save.
    func wordsStamp(of id: UUID) throws -> String? { try readings?.wordsStamp(of: id) }

    /// `parts` is `nil` when the words are the same as before.
    func keepWords(_ parts: [Embedding]?, stamp: String, source: String, of id: UUID) throws {
        try readings?.keepWords(parts, stamp: stamp, source: source, of: id)
    }

    func keepPicture(_ picture: Embedding, of id: UUID) throws { try readings?.keepPicture(picture, of: id) }

    // MARK: - Embeddings from macOS

    /// What every item is about and how its picture looks.
    func embeddings() throws -> SaveEmbeddings {
        SaveEmbeddings(subjects: try read(allMeanings), looks: try looks?.all() ?? [:])
    }

    /// The same numbers mean `embeddings()` would give the same again.
    struct Revision: Equatable, Sendable {
        var meanings: Int64?
        var looks: Int64?
    }

    func revision() -> Revision {
        Revision(meanings: try? read(Self.meaningRevision), looks: try? looks?.revision())
    }

    private static func meaningRevision(in db: Database) throws -> Int64? {
        try Int64.fetchOne(db, sql: "SELECT number FROM meaningRevision")
    }

    /// From memory, unless this or another process has changed them since.
    private func allMeanings(in db: Database) throws -> [UUID: Embedding] {
        let revision = try Self.meaningRevision(in: db)
        if let known = meanings.withLock({ $0 }), known.revision == revision { return known.all }
        let all = try Embedding.fetchAll(db, sql: "SELECT item.id, meaning.embedding FROM meaning JOIN item ON item.rowid = meaning.item")
        if let revision { meanings.withLock { $0 = (revision, all) } }
        return all
    }

    /// The items whose picture has been looked at.
    func idsWithLook() throws -> Set<UUID> { try looks?.ids() ?? [] }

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
        try looks?.set(look, of: id)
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
        let opened = try IndexDatabase.open(at: databaseURL, as: Self.contents(rescuingInto: looks, readings), replacing: old)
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
        let folders = try pool.write { db in
            var meaningsChanged = false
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
                // Most edits, such as a star, leave what it is about as it was.
                if try change.existing?.isAbout(read.meaning, in: db) != true { meaningsChanged = true }
                try IndexedItem.save(
                    read.item, sidecar: change.stamp, picture: read.picture, meaning: read.meaning, page: read.page,
                    replacing: change.existing?.rowID, in: db
                )
                indexed += 1
            }
            // What is left has no readable sidecar any more.
            for item in known.values {
                try item.delete(db)
                meaningsChanged = true
                removed += 1
            }
            if meaningsChanged { try db.execute(sql: "UPDATE meaningRevision SET number = number + 1") }
            return folders
        }
        // With no folder at all the library is more likely out of reach than empty, and looking again takes long.
        if removed > 0, !folders.isEmpty {
            do {
                try looks?.keep(only: Set(folders))
                try readings?.keep(only: Set(folders))
            } catch {
                Self.logger.error("Could not forget the saves that are gone: \(error)")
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

/// A save the search model has yet to read.
struct UnreadSave: Hashable, Sendable {
    let id: UUID
    let createdAt: Date
    /// The files its words are in, when they are to be read.
    var words: String?
    var needsPicture: Bool
}
