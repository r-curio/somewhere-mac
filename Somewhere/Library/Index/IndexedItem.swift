import Foundation
import GRDB

/// Identifies one version of a file without reading it. Nanoseconds matter: two saves
/// within a second often leave a sidecar the same size.
struct FileStamp: Hashable, Sendable {
    var modified: Int64
    var size: Int64

    init(modified: Int64, size: Int64) {
        self.modified = modified
        self.size = size
    }

    /// `nil` when there is no file at `url`.
    init?(of url: URL) {
        // `stat` rather than `FileManager`, whose dates are too coarse to hold nanoseconds.
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        modified = Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec)
        size = Int64(info.st_size)
    }

    /// As the index keeps it where it is only compared.
    var text: String { "\(modified):\(size)" }
}

/// What the index remembers about an item between syncs.
struct IndexedItem {
    var rowID: Int64
    var sidecar: FileStamp
    var picture: IndexedPicture
    /// False when it was indexed while macOS had no embedding to offer.
    var hasMeaning: Bool
    /// The file with its page's words, for a link or PDF that has one.
    var page: String?

    static func fetchAllByID(_ db: Database) throws -> [UUID: IndexedItem] {
        var items: [UUID: IndexedItem] = [:]
        let rows = try Row.fetchCursor(db, sql: """
            SELECT rowid, id, modified, size, type, original, width, height, pictureStamp,
                EXISTS (SELECT 1 FROM meaning WHERE item = item.rowid), page
            FROM item
            """)
        while let row = try rows.next() {
            guard let id = UUID(uuidString: row[1]) else { continue }
            var picture = IndexedPicture()
            picture.itemID = id
            picture.type = ItemType(rawValue: row[4])
            picture.originalFilename = row[5]
            if let width = row[6] as Int?, let height = row[7] as Int? {
                picture.size = PixelSize(width: width, height: height)
            }
            picture.stamp = row[8]
            items[id] = IndexedItem(
                rowID: row[0], sidecar: FileStamp(modified: row[2], size: row[3]), picture: picture, hasMeaning: row[9], page: row[10]
            )
        }
        return items
    }

    static func save(
        _ item: Item, sidecar: FileStamp, picture: IndexedPicture, meaning: Embedding?, page: (stamp: String, words: String)?, replacing oldRowID: Int64?, in db: Database
    ) throws {
        if let oldRowID { try delete(rowID: oldRowID, in: db) }
        // Kept prepared: a first sync saves every item in the library.
        try db.cachedStatement(sql: """
            INSERT INTO item (id, modified, size, createdAt, trashed, type, original, width, height, pictureStamp, page)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """).execute(arguments: [
                item.id.uuidString, sidecar.modified, sidecar.size, item.createdAt.timeIntervalSince1970,
                item.isTrashed, item.type.rawValue, item.originalFilename, picture.size?.width, picture.size?.height, picture.stamp,
                page?.stamp,
            ])
        let rowID = db.lastInsertedRowID
        if WordMeaning.isAvailable {
            try db.cachedStatement(sql: "INSERT INTO meaning (item, embedding) VALUES (?, ?)")
                .execute(arguments: [rowID, meaning?.data ?? Data()])
        }
        try db.cachedStatement(sql: """
            INSERT INTO itemText (rowid, title, tags, text, source, ocr, labels, page) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """).execute(arguments: [
                rowID, item.title, item.tags.joined(separator: "\n"),
                [item.text, item.note, item.summary].compactMap { $0 }.joined(separator: "\n"),
                item.source.searchText, item.ai.ocrText ?? "", item.ai.imageLabels.joined(separator: "\n"), page?.words ?? "",
            ])
    }

    /// Whether it is still about what it was when it was indexed. Compares what is kept, as an embedding read
    /// back is rounded a little differently.
    func isAbout(_ meaning: Embedding?, in db: Database) throws -> Bool {
        try Data.fetchOne(db, sql: "SELECT embedding FROM meaning WHERE item = ?", arguments: [rowID]) == meaning?.data ?? Data()
    }

    func updatePicture(_ db: Database) throws {
        try db.execute(
            sql: "UPDATE item SET width = ?, height = ?, pictureStamp = ? WHERE rowid = ?",
            arguments: [picture.size?.width, picture.size?.height, picture.stamp, rowID]
        )
    }

    func delete(_ db: Database) throws {
        try Self.delete(rowID: rowID, in: db)
    }

    private static func delete(rowID: Int64, in db: Database) throws {
        try db.execute(sql: "DELETE FROM itemText WHERE rowid = ?", arguments: [rowID])
        try db.execute(sql: "DELETE FROM meaning WHERE item = ?", arguments: [rowID])
        try db.execute(sql: "DELETE FROM item WHERE rowid = ?", arguments: [rowID])
    }
}

extension Item {
    /// What it is about: its own words and what its picture shows. Not where it came from, which
    /// says little about it.
    var subject: String {
        ([title] + tags + [text, note].compactMap { $0 } + ai.imageLabels + [ai.ocrText].compactMap { $0 }).joined(separator: "\n")
    }
}

extension ItemSource {
    /// The app, the site and the address. An escaped address is added in readable form too,
    /// so both a pasted link and the words in it are found.
    fileprivate var searchText: String {
        let address = url?.absoluteString
        let readable = address?.removingPercentEncoding
        return [appName, url?.host(percentEncoded: false), address, readable == address ? nil : readable]
            .compactMap { $0 }
            .joined(separator: "\n")
    }
}
