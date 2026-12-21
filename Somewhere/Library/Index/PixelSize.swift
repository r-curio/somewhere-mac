import AVFoundation
import Foundation
import os

/// A picture's size in pixels, the way it is displayed.
struct PixelSize: Codable, Hashable, Sendable {
    var width: Int
    var height: Int
}

/// The picture side of an index row. Originals never change, so one that has been measured is
/// never opened again. Until then (it may still be syncing) the thumbnail stands in.
struct IndexedPicture {
    var itemID: UUID?
    var type: ItemType?
    var originalFilename: String?
    var size: PixelSize?
    /// `measured` once the size came from the original, otherwise the files that were there
    /// when it was last tried, so it is only tried again when one of them arrives or changes.
    var stamp: String?

    private static let measured = "measured"

    mutating func describe(_ item: Item) {
        if itemID != nil, type != item.type || originalFilename != item.originalFilename {
            size = nil
            stamp = nil
        }
        itemID = item.id
        type = item.type
        originalFilename = item.originalFilename
    }

    func needsMeasuring(in store: LibraryStore) -> Bool {
        guard type?.isVisual == true, stamp != Self.measured else { return false }
        return stamp != filesStamp(in: store)
    }

    mutating func measure(in store: LibraryStore) {
        guard let itemID else { return }
        // Taken before measuring, so a file that arrives meanwhile is noticed next time.
        let files = filesStamp(in: store)
        if let original = originalURL(in: store), let size = Self.size(of: original, isVideo: type == .video) {
            self.size = size
            stamp = Self.measured
        } else {
            size = ImageMetrics.pixelSize(of: store.thumbnailURL(for: itemID))
            stamp = files
        }
    }

    private func originalURL(in store: LibraryStore) -> URL? {
        guard let itemID, let originalFilename else { return nil }
        return store.folderURL(for: itemID).appending(path: originalFilename, directoryHint: .notDirectory)
    }

    private func filesStamp(in store: LibraryStore) -> String? {
        guard let itemID else { return nil }
        return [originalURL(in: store), store.thumbnailURL(for: itemID)]
            .map { url in url.flatMap(FileStamp.init(of:)).map { "\($0.modified):\($0.size)" } ?? "-" }
            .joined(separator: " ")
    }

    private static func size(of original: URL, isVideo: Bool) -> PixelSize? {
        guard FileManager.default.fileExists(atPath: original.path) else { return nil }
        return isVideo ? videoSize(of: original) : ImageMetrics.pixelSize(of: original)
    }

    /// AVFoundation only answers asynchronously, and a sync is one blocking transaction, so this
    /// waits. It gives up on a file that takes too long rather than hold up the library.
    private static func videoSize(of url: URL) -> PixelSize? {
        let result = OSAllocatedUnfairLock<PixelSize?>(initialState: nil)
        let done = DispatchSemaphore(value: 0)
        let task = Task.detached(priority: .userInitiated) {
            defer { done.signal() }
            guard
                let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
                let (natural, transform) = try? await track.load(.naturalSize, .preferredTransform)
            else { return }
            // Phones store portrait video sideways with a quarter turn.
            let shown = CGRect(origin: .zero, size: natural).applying(transform)
            guard shown.width >= 1, shown.height >= 1 else { return }
            result.withLock {
                $0 = PixelSize(width: Int(shown.width.rounded()), height: Int(shown.height.rounded()))
            }
        }
        if done.wait(timeout: .now() + 5) == .timedOut { task.cancel() }
        return result.withLock { $0 }
    }
}
