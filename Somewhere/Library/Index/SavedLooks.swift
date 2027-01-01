import Foundation
import GRDB

/// How each picture looks, by its save's id. In a file of its own: looking at a whole library takes minutes, and
/// neither an edit to a save nor a new version of the index changes its picture.
final class SavedLooks: Sendable {
    private let database: SideDatabase

    private static let contents = IndexDatabase.Contents(version: 1_000 + PictureLook.revision) { db in
        try db.execute(sql: """
            CREATE TABLE look (id TEXT PRIMARY KEY, embedding BLOB NOT NULL);
            -- Goes up with every change, as `meaningRevision` does in the index.
            CREATE TABLE revision (number INTEGER NOT NULL);
            INSERT INTO revision VALUES (abs(random() / 2));
            """)
    }

    init(besideIndexAt databaseURL: URL) throws {
        database = try SideDatabase(at: SideDatabase.url("looks", besideIndexAt: databaseURL), as: Self.contents)
    }

    func revision() throws -> Int64? {
        try database.read { try Int64.fetchOne($0, sql: "SELECT number FROM revision") }
    }

    func all() throws -> [UUID: Embedding] {
        try database.read { try Embedding.fetchAll($0, sql: "SELECT id, embedding FROM look") }
    }

    func ids() throws -> Set<UUID> {
        try database.read { try Set(String.fetchCursor($0, sql: "SELECT id FROM look").compactMap(UUID.init(uuidString:))) }
    }

    func set(_ look: Embedding, of id: UUID) throws {
        try database.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO look (id, embedding) VALUES (?, ?)", arguments: [id.uuidString, look.data])
            try Self.changed(db)
        }
    }

    /// Forgets the pictures of saves that are gone for good.
    func keep(only ids: Set<UUID>) throws {
        let gone = try self.ids().subtracting(ids)
        guard !gone.isEmpty else { return }
        try database.write { db in
            for id in gone { try db.execute(sql: "DELETE FROM look WHERE id = ?", arguments: [id.uuidString]) }
            try Self.changed(db)
        }
    }

    /// Takes over the looks from an index made before they had a file of their own. Those here already stay.
    func adopt(from index: DatabasePool) throws {
        let found = try index.read { db in
            try db.tableExists("look") ? Row.fetchAll(db, sql: "SELECT id, embedding FROM look") : []
        }
        guard !found.isEmpty else { return }
        try database.write { db in
            for row in found {
                try db.execute(sql: "INSERT OR IGNORE INTO look (id, embedding) VALUES (?, ?)", arguments: [row[0] as String, row[1] as Data])
            }
            try Self.changed(db)
        }
    }

    private static func changed(_ db: Database) throws {
        try db.execute(sql: "UPDATE revision SET number = number + 1")
    }
}

extension Embedding {
    /// `sql` gives an id and an embedding in each row.
    static func fetchAll(_ db: Database, sql: String) throws -> [UUID: Embedding] {
        var found: [UUID: Embedding] = [:]
        let rows = try Row.fetchCursor(db, sql: sql)
        while let row = try rows.next() {
            if let id = UUID(uuidString: row[0]) { found[id] = Embedding(data: row[1]) }
        }
        return found
    }
}
