import Foundation
import GRDB
import os

/// A SQLite file beside the index, for what should outlive a new version of it. Losing one costs only the time
/// to fill it again, so a file that is damaged or has gone is replaced by an empty one.
final class SideDatabase: Sendable {
    private let url: URL
    private let contents: IndexDatabase.Contents
    private let current: OSAllocatedUnfairLock<IndexDatabase>

    init(at url: URL, as contents: IndexDatabase.Contents) throws {
        self.url = url
        self.contents = contents
        current = OSAllocatedUnfairLock(initialState: try IndexDatabase.open(at: url, as: contents))
    }

    /// `<index>-<name>.sqlite`, next to the index at `databaseURL`.
    static func url(_ name: String, besideIndexAt databaseURL: URL) -> URL {
        databaseURL.deletingLastPathComponent()
            .appending(path: "\(databaseURL.deletingPathExtension().lastPathComponent)-\(name).sqlite", directoryHint: .notDirectory)
    }

    func read<T>(_ value: (Database) throws -> T) throws -> T { try use { try $0.read(value) } }

    func write<T>(_ updates: (Database) throws -> T) throws -> T { try use { try $0.write(updates) } }

    private func use<T>(_ work: (DatabasePool) throws -> T) throws -> T {
        let database = current.withLock { $0 }
        // Deleted or replaced since it was opened: follow the new file.
        guard database.isStillInPlace else { return try work(replace(database)) }
        do {
            return try work(database.pool)
        } catch let error as DatabaseError where IndexDatabase.isUnusable(error) {
            return try work(replace(database))
        }
    }

    private func replace(_ old: IndexDatabase) throws -> DatabasePool {
        let opened = try IndexDatabase.open(at: url, as: contents, replacing: old)
        current.withLock { $0 = opened }
        return opened.pool
    }
}
