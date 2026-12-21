import CoreServices
import Foundation
import os

/// Watches the library folder with FSEvents and calls `onChange` when something the
/// grid shows may have changed: a sidecar, a thumbnail, an item folder going away, or a
/// Space file. Events arriving within `latency` of each other are delivered as one call.
///
/// The watcher knows nothing about who wrote the files, so items saved by capture,
/// by another window or by iCloud Drive all show up the same way.
final class LibraryWatcher: @unchecked Sendable {
    let rootURL: URL
    private let latency: TimeInterval
    private let onChange: @Sendable () -> Void
    private let queue = DispatchQueue(label: "com.rcurio.Nen.LibraryWatcher")
    private let lock = NSLock()
    private var stream: FSEventStreamRef?

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "LibraryWatcher")

    init(rootURL: URL, latency: TimeInterval = 0.25, onChange: @escaping @Sendable () -> Void) {
        self.rootURL = rootURL
        self.latency = latency
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    /// Starts watching, creating the library folder first if it doesn't exist yet.
    func start() throws {
        lock.lock()
        defer { lock.unlock() }
        guard stream == nil else { return }

        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        // FSEvents reports real paths, so watch the resolved one (the temporary folder is behind a symlink).
        let path = rootURL.resolvingSymlinksInPath().path

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot
        )
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            Self.callback,
            &context,
            [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            flags
        ) else {
            throw LibraryWatcherError.couldNotStart
        }
        FSEventStreamSetDispatchQueue(stream, queue)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            throw LibraryWatcherError.couldNotStart
        }
        self.stream = stream
    }

    /// Stops watching. Once this returns, `onChange` won't be called again.
    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard let stream else { return }
        // Callbacks run on `queue`, so stopping there means none is halfway through
        // when the stream (and possibly the watcher) goes away.
        queue.sync {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        self.stream = nil
    }

    private func handle(paths: [String], flags: [FSEventStreamEventFlags]) {
        let relevant = zip(paths, flags).contains { LibraryChange.isRelevant(path: $0, flags: $1) }
        if relevant {
            onChange()
        }
    }

    private static let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
        guard let info else { return }
        let watcher = Unmanaged<LibraryWatcher>.fromOpaque(info).takeUnretainedValue()
        let pathList = (unsafeBitCast(paths, to: NSArray.self) as? [String]) ?? []
        let flagList = Array(UnsafeBufferPointer(start: flags, count: count))
        watcher.handle(paths: pathList, flags: flagList)
    }
}

enum LibraryWatcherError: Error {
    case couldNotStart
}

/// Decides which file events mean the grid should reload. See `docs/library-format.md`.
enum LibraryChange {
    /// Events that mean FSEvents lost track and everything should be read again.
    private static let rescanFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagMustScanSubDirs
            | kFSEventStreamEventFlagUserDropped
            | kFSEventStreamEventFlagKernelDropped
            | kFSEventStreamEventFlagRootChanged
    )
    private static let goneFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagItemRemoved | kFSEventStreamEventFlagItemRenamed
    )

    static func isRelevant(path: String, flags: FSEventStreamEventFlags) -> Bool {
        if flags & rescanFlags != 0 { return true }

        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard let name = parts.last else { return false }
        let parent = parts.count >= 2 ? parts[parts.count - 2] : nil
        let grandparent = parts.count >= 3 ? parts[parts.count - 3] : nil

        // The Items or Spaces folder itself was made, removed or replaced.
        if name == "Items" || name == "Spaces" { return true }

        // An item's sidecar or thumbnail. The sidecar is written last, so it marks a finished save.
        if grandparent == "Items", let parent, UUID(uuidString: parent) != nil {
            return name == LibraryStore.sidecarFilename || name == LibraryStore.thumbnailFilename
        }

        // A whole item folder removed or moved away. A new, empty folder isn't an item yet.
        if parent == "Items", UUID(uuidString: name) != nil {
            return flags & goneFlags != 0
        }

        // A Space file.
        if parent == "Spaces", name.hasSuffix(".json") {
            return UUID(uuidString: String(name.dropLast(".json".count))) != nil
        }

        return false
    }
}
