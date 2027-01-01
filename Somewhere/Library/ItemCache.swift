import Foundation
import GRDB
import os

/// The items a store has read, so reading the library again only opens the sidecars that changed.
/// One is used only while its sidecar has the same stamp, whoever wrote it.
///
/// Opening thousands of small files takes about a second, and every save from the browser starts a new process.
/// So the sidecars are also kept together in one file outside the library, for the first read of each process.
final class ItemCache: Sendable {
    struct Entry: Sendable {
        var stamp: FileStamp
        var item: Item
    }

    /// A sidecar as it is on disk, whatever its version.
    struct Sidecar: Sendable {
        var stamp: FileStamp
        var data: Data
    }

    private struct State {
        var entries: [UUID: Entry] = [:]
        var hasRead = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let savedURL: URL?
    private let saved = OSAllocatedUnfairLock<SideDatabase?>(initialState: nil)

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Library")
    private static let contents = IndexDatabase.Contents(
        // Each is checked against its file, so waiting long for it or looking it over isn't worth the time.
        version: 1, patience: 1, isChecked: false
    ) { db in
        try db.execute(sql: "CREATE TABLE sidecar (id TEXT PRIMARY KEY, modified INTEGER NOT NULL, size INTEGER NOT NULL, data BLOB NOT NULL)")
    }

    init(savedAt url: URL? = nil) { savedURL = url }

    var current: [UUID: Entry] { state.withLock { $0.entries } }

    /// The sidecars kept by this or another process. Empty once this one has read the library itself.
    func savedSidecars() -> [UUID: Sidecar] {
        guard let savedURL, !state.withLock({ $0.hasRead }) else { return [:] }
        do {
            let database = try saved.withLock { database in
                let opened = try database ?? SideDatabase(at: savedURL, as: Self.contents)
                database = opened
                return opened
            }
            return try database.read { db in
                var found: [UUID: Sidecar] = [:]
                let rows = try Row.fetchCursor(db, sql: "SELECT id, modified, size, data FROM sidecar")
                while let row = try rows.next() {
                    guard let id = UUID(uuidString: row[0]) else { continue }
                    found[id] = Sidecar(stamp: FileStamp(modified: row[1], size: row[2]), data: row[3])
                }
                return found
            }
        } catch {
            Self.logger.error("Could not read the saved items: \(error)")
            return [:]
        }
    }

    /// Takes the place of everything before, so items that have gone don't stay in memory. `opened` are the sidecars
    /// that had to be read from the library, and `gone` those that are no longer in it.
    func replace(with entries: [UUID: Entry], opened: [UUID: Sidecar] = [:], gone: some Collection<UUID> = []) {
        state.withLock { $0 = State(entries: entries, hasRead: true) }
        guard let database = saved.withLock({ $0 }), !opened.isEmpty || !gone.isEmpty else { return }
        do {
            try database.write { db in
                for (id, sidecar) in opened {
                    try db.cachedStatement(sql: "INSERT OR REPLACE INTO sidecar (id, modified, size, data) VALUES (?, ?, ?, ?)")
                        .execute(arguments: [id.uuidString, sidecar.stamp.modified, sidecar.stamp.size, sidecar.data])
                }
                for id in gone { try db.execute(sql: "DELETE FROM sidecar WHERE id = ?", arguments: [id.uuidString]) }
            }
        } catch {
            // The next process opens those files itself.
            Self.logger.error("Could not keep the items that were read: \(error)")
        }
    }
}
