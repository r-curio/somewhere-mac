import Foundation
import GRDB
import os

/// What the search model has read of each save, by its id. In a file of its own, as `SavedLooks` is: reading a whole
/// library takes minutes, and a new version of the index changes none of it.
final class SavedReadings: Sendable {
    private let database: SideDatabase
    /// Read once and kept until one changes, as every search goes through all of them.
    private let parts = OSAllocatedUnfairLock<(value: SavedParts?, change: Int)>(initialState: (nil, 0))

    /// Another model means other numbers, so a new revision starts the file again.
    private static let contents = IndexDatabase.Contents(version: 1_000 + SearchModel.revision) { db in
        try db.execute(sql: """
            CREATE TABLE reading (
                id TEXT PRIMARY KEY,
                -- The files its words came from, and the words themselves.
                source TEXT,
                stamp TEXT,
                picture INTEGER NOT NULL DEFAULT 0
            );
            -- What each part of a save's words, and its picture, mean to the model. The picture is part -1.
            CREATE TABLE part (id TEXT, number INTEGER, embedding BLOB NOT NULL, PRIMARY KEY (id, number)) WITHOUT ROWID;
            """)
    }

    init(besideIndexAt databaseURL: URL) throws {
        database = try SideDatabase(at: SideDatabase.url("readings", besideIndexAt: databaseURL), as: Self.contents)
    }

    struct Reading: Sendable {
        var source: String?
        var hasPicture: Bool
    }

    func all() throws -> [UUID: Reading] {
        try database.read { db in
            var found: [UUID: Reading] = [:]
            let rows = try Row.fetchCursor(db, sql: "SELECT id, source, picture FROM reading")
            while let row = try rows.next() {
                if let id = UUID(uuidString: row[0]) { found[id] = Reading(source: row[1], hasPicture: row[2]) }
            }
            return found
        }
    }

    /// The words the model last read of a save.
    func wordsStamp(of id: UUID) throws -> String? {
        try database.read { try String.fetchOne($0, sql: "SELECT stamp FROM reading WHERE id = ?", arguments: [id.uuidString]) }
    }

    /// `parts` is `nil` when the words are the same as before.
    func keepWords(_ parts: [Embedding]?, stamp: String, source: String, of id: UUID) throws {
        try database.write { db in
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
        try database.write { db in
            try db.execute(sql: """
                INSERT INTO reading (id, picture) VALUES (?, 1) ON CONFLICT (id) DO UPDATE SET picture = 1
                """, arguments: [id.uuidString])
            try db.execute(sql: "INSERT OR REPLACE INTO part (id, number, embedding) VALUES (?, -1, ?)", arguments: [id.uuidString, picture.data])
        }
        forgetParts()
    }

    /// Forgets saves that are gone for good.
    func keep(only ids: Set<UUID>) throws {
        let gone = try Set(all().keys).subtracting(ids)
        guard !gone.isEmpty else { return }
        try database.write { db in
            for id in gone {
                try db.execute(sql: "DELETE FROM reading WHERE id = ?", arguments: [id.uuidString])
                try db.execute(sql: "DELETE FROM part WHERE id = ?", arguments: [id.uuidString])
            }
        }
        forgetParts()
    }

    /// Takes over what the same model read from an index made before this had a file of its own. What is here already stays.
    func adopt(from index: DatabasePool) throws {
        let found: (readings: [Row], parts: [Row])? = try index.read { db in
            // Those indexes had the model's revision in the last two digits of their version's thousands.
            let version = try Int.fetchOne(db, sql: "PRAGMA user_version") ?? 0
            guard version / 1_000 % 100 == SearchModel.revision, try db.tableExists("reading"), try db.tableExists("part") else { return nil }
            return (
                try Row.fetchAll(db, sql: "SELECT id, source, stamp, picture FROM reading"),
                try Row.fetchAll(db, sql: "SELECT id, number, embedding FROM part")
            )
        }
        guard let found else { return }
        try database.write { db in
            let known = try Set(String.fetchCursor(db, sql: "SELECT id FROM reading"))
            for row in found.readings where !known.contains(row[0]) {
                try db.execute(sql: "INSERT INTO reading (id, source, stamp, picture) VALUES (?, ?, ?, ?)", arguments: StatementArguments(row.databaseValues))
            }
            for row in found.parts where !known.contains(row[0]) {
                try db.execute(sql: "INSERT INTO part (id, number, embedding) VALUES (?, ?, ?)", arguments: StatementArguments(row.databaseValues))
            }
        }
        forgetParts()
    }

    private func forgetParts() {
        parts.withLock { $0 = (nil, $0.change + 1) }
    }

    func allParts() throws -> SavedParts {
        let (known, change) = parts.withLock { $0 }
        if let known { return known }
        let found = try database.read { db in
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
}
