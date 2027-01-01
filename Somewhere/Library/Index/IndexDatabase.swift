import Foundation
import GRDB
import os
import SQLite3

/// The open SQLite file behind `LibraryIndex`.
struct IndexDatabase: Sendable {
    /// Bump the first number whenever the tables, or what is put in them, change. Older files are
    /// thrown away and rebuilt, so there are no migrations.
    static let schemaVersion = (6 * 100 + SearchModel.revision) * 1_000 + WordMeaning.revision

    let pool: DatabasePool
    private let url: URL
    private let fileID: FileID?

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "LibraryIndex")

    /// Opens the file at `url`, replacing it with an empty index when it can't be used.
    /// Pass a `broken` one to replace that file, unless another process already has.
    static func open(at url: URL, replacing broken: IndexDatabase? = nil) throws -> IndexDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Two processes starting together must not delete the file the other has just made.
        return try withFileLock(at: url.appendingPathExtension("lock")) {
            if broken?.isStillInPlace != true, FileManager.default.fileExists(atPath: url.path) {
                do {
                    let pool = try makePool(at: url)
                    if try isUsable(pool) {
                        return IndexDatabase(pool: pool, url: url, fileID: FileID(of: url))
                    }
                    logger.notice("The index is damaged or from another version, starting again")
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
            let pool = try makePool(at: url)
            try pool.write(createSchema)
            return IndexDatabase(pool: pool, url: url, fileID: FileID(of: url))
        }
    }

    /// False once the file has been deleted or replaced, when `pool` still points at the old one.
    var isStillInPlace: Bool { fileID != nil && fileID == FileID(of: url) }

    /// Errors that mean the file itself is bad or gone, as opposed to busy or a full disk.
    static func isUnusable(_ error: DatabaseError) -> Bool {
        [.SQLITE_CORRUPT, .SQLITE_NOTADB, .SQLITE_IOERR, .SQLITE_CANTOPEN].contains(error.resultCode)
    }

    private static func makePool(at url: URL) throws -> DatabasePool {
        var configuration = Configuration()
        // Long enough to wait out another process building the index of a large library.
        configuration.busyMode = .timeout(10)
        configuration.prepareDatabase { db in
            // Without this, closing a deleted index would also delete, by name, the log of the
            // one that has taken its place.
            var keepLog: CInt = 1
            sqlite3_file_control(db.sqliteConnection, nil, SQLITE_FCNTL_PERSIST_WAL, &keepLog)
        }
        // A pool uses write-ahead logging, so searches carry on while either process writes.
        return try DatabasePool(path: url.path, configuration: configuration)
    }

    private static func isUsable(_ pool: DatabasePool) throws -> Bool {
        try pool.read { db in
            guard try Int.fetchOne(db, sql: "PRAGMA user_version") == schemaVersion else { return false }
            return try String.fetchOne(db, sql: "PRAGMA quick_check(1)") == "ok"
        }
    }

    private static func createSchema(_ db: Database) throws {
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
            -- How each picture looks. By id, as looking is slow and a picture outlives edits to its item.
            CREATE TABLE look (id TEXT PRIMARY KEY, embedding BLOB NOT NULL);
            -- What the search model has read of each save. By id, as reading is slow and most edits change no words.
            CREATE TABLE reading (
                id TEXT PRIMARY KEY,
                -- The files its words came from, and the words themselves.
                source TEXT,
                stamp TEXT,
                picture INTEGER NOT NULL DEFAULT 0
            );
            -- What each part of a save's words, and its picture, mean to that model. The picture is part -1.
            CREATE TABLE part (id TEXT, number INTEGER, embedding BLOB NOT NULL, PRIMARY KEY (id, number)) WITHOUT ROWID;
            CREATE VIRTUAL TABLE itemText USING fts5(
                title, tags, text, source, ocr, labels, page,
                tokenize = 'unicode61 remove_diacritics 2'
            );
            PRAGMA user_version = \(schemaVersion);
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
