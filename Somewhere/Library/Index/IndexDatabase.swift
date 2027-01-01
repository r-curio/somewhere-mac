import Foundation
import GRDB
import os
import SQLite3

/// An open SQLite file that can be made again from the library: the one behind `LibraryIndex`, and those beside it.
struct IndexDatabase: Sendable {
    /// What a file holds.
    struct Contents: Sendable {
        var version: Int
        /// How long to wait for another process that is writing.
        var patience: TimeInterval = 10
        /// Whether to look the whole file over for damage each time it is opened.
        var isChecked = true
        var create: @Sendable (Database) throws -> Void
        /// Given a whole file from another version before it is thrown away, to keep what is slow to make.
        var rescue: @Sendable (DatabasePool) throws -> Void = { _ in }
    }

    /// Bump the first number whenever the tables, or what is put in them, change. Older files are
    /// thrown away and rebuilt, so there are no migrations.
    static let schemaVersion = 7 * 1_000 + WordMeaning.revision

    static let search = Contents(version: schemaVersion, create: createSchema)

    let pool: DatabasePool
    private let url: URL
    private let fileID: FileID?

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "LibraryIndex")

    /// Opens the file at `url`, replacing it with an empty index when it can't be used.
    /// Pass a `broken` one to replace that file, unless another process already has.
    static func open(at url: URL, as contents: Contents = search, replacing broken: IndexDatabase? = nil) throws -> IndexDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Two processes starting together must not delete the file the other has just made.
        return try withFileLock(at: url.appendingPathExtension("lock")) {
            if broken?.isStillInPlace != true, FileManager.default.fileExists(atPath: url.path) {
                do {
                    let pool = try makePool(at: url, patience: contents.patience)
                    if try !contents.isChecked || isWhole(pool) {
                        if try version(of: pool) == contents.version {
                            return IndexDatabase(pool: pool, url: url, fileID: FileID(of: url))
                        }
                        do { try contents.rescue(pool) } catch { logger.error("Could not keep anything of the old file: \(error)") }
                    }
                    logger.notice("\(url.lastPathComponent, privacy: .public) is damaged or from another version, starting again")
                } catch let error as DatabaseError where isUnusable(error) {
                    logger.notice("The index can't be opened, starting again: \(error)")
                }
            }
            for suffix in ["", "-wal", "-shm"] {
                let path = url.path + suffix
                if FileManager.default.fileExists(atPath: path) {
                    try FileManager.default.removeItem(atPath: path)
                }
            }
            let pool = try makePool(at: url, patience: contents.patience)
            try pool.write { db in
                try contents.create(db)
                try db.execute(sql: "PRAGMA user_version = \(contents.version)")
            }
            return IndexDatabase(pool: pool, url: url, fileID: FileID(of: url))
        }
    }

    /// False once the file has been deleted or replaced, when `pool` still points at the old one.
    var isStillInPlace: Bool { fileID != nil && fileID == FileID(of: url) }

    /// Errors that mean the file itself is bad or gone, as opposed to busy or a full disk.
    static func isUnusable(_ error: DatabaseError) -> Bool {
        [.SQLITE_CORRUPT, .SQLITE_NOTADB, .SQLITE_IOERR, .SQLITE_CANTOPEN].contains(error.resultCode)
    }

    private static func makePool(at url: URL, patience: TimeInterval) throws -> DatabasePool {
        var configuration = Configuration()
        // Long enough to wait out another process building the index of a large library.
        configuration.busyMode = .timeout(patience)
        configuration.prepareDatabase { db in
            // Without this, closing a deleted index would also delete, by name, the log of the
            // one that has taken its place.
            var keepLog: CInt = 1
            sqlite3_file_control(db.sqliteConnection, nil, SQLITE_FCNTL_PERSIST_WAL, &keepLog)
        }
        // A pool uses write-ahead logging, so searches carry on while either process writes.
        return try DatabasePool(path: url.path, configuration: configuration)
    }

    private static func version(of pool: DatabasePool) throws -> Int? {
        try pool.read { try Int.fetchOne($0, sql: "PRAGMA user_version") }
    }

    private static func isWhole(_ pool: DatabasePool) throws -> Bool {
        try pool.read { try String.fetchOne($0, sql: "PRAGMA quick_check(1)") == "ok" }
    }

    @Sendable private static func createSchema(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE item (
                rowid INTEGER PRIMARY KEY,
                id TEXT NOT NULL UNIQUE,
                modified INTEGER NOT NULL,
                size INTEGER NOT NULL,
                createdAt REAL NOT NULL,
                trashed INTEGER NOT NULL,
                type TEXT NOT NULL,
                original TEXT,
                width INTEGER,
                height INTEGER,
                pictureStamp TEXT,
                -- The file with its page's words, when it has one.
                page TEXT
            );
            -- What each item is about. Empty when that can't be told from its words.
            CREATE TABLE meaning (item INTEGER PRIMARY KEY, embedding BLOB NOT NULL);
            -- Goes up with every change to `meaning`. Starts anywhere, so a file made again never seems the same.
            CREATE TABLE meaningRevision (number INTEGER NOT NULL);
            INSERT INTO meaningRevision VALUES (abs(random() / 2));
            CREATE VIRTUAL TABLE itemText USING fts5(
                title, tags, text, source, ocr, labels, page,
                tokenize = 'unicode61 remove_diacritics 2'
            );
            """)
    }

    private static func withFileLock<T>(at url: URL, _ body: () throws -> T) throws -> T {
        let file = Darwin.open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        // Closing the file also releases the lock.
        defer { close(file) }
        while flock(file, LOCK_EX) != 0 {
            guard errno == EINTR else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        return try body()
    }
}

/// Tells a file apart from another one later put at the same path.
private struct FileID: Equatable {
    var device: dev_t
    var inode: ino_t

    init?(of url: URL) {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
    }
}
