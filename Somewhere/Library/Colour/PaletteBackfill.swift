import Foundation
import os
import UniformTypeIdentifiers

/// Gives palettes to items that have a picture but no palette yet: ones saved before palettes
/// existed, synced from elsewhere, or whose picture arrived after they were saved.
///
/// Runs while the library window is open, one picture at a time at utility priority. Background
/// priority is too low: on a busy Mac it can wait half a minute for its turn.
@MainActor
final class PaletteBackfill {
    private let store: LibraryStore
    private var task: Task<Void, Never>?
    /// The newest items without a palette, until the worker picks them up.
    private var waiting: [Item]?
    private var progress = Progress()
    private var isStopped = false

    /// Each sidecar written makes the window read the whole library again, so finished palettes are
    /// held and written together this often. Thousands of items then cost a handful of reloads.
    nonisolated private static let writeInterval = Duration.seconds(10)
    nonisolated private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Palettes")

    private struct Progress: Sendable {
        /// Items given a palette. A list read just before it was written can still show them without one.
        var done: Set<UUID> = []
        /// Pictures that gave no palette. Each is tried once.
        var failed: Set<Picture> = []
    }

    /// A picture file as it was when it was tried. If the file changes, as when a half-synced
    /// one finishes arriving, it counts as a new picture and is tried again.
    private struct Picture: Hashable, Sendable {
        var url: URL
        var modified: Date
    }

    init(store: LibraryStore) {
        self.store = store
    }

    /// Call with the library's items whenever they have been read again.
    func update(with items: [Item]) {
        guard !isStopped else { return }
        waiting = items.filter(\.palette.isEmpty)
        guard task == nil else { return }
        task = Task(priority: .utility) {
            while !Task.isCancelled, let items = waiting {
                waiting = nil
                progress = await Self.fill(items, in: store, after: progress)
            }
            task = nil
        }
    }

    func stop() {
        isStopped = true
        task?.cancel()
    }

    /// Not on the main actor. Returns `progress` brought up to date.
    nonisolated private static func fill(_ items: [Item], in store: LibraryStore, after progress: Progress) async -> Progress {
        var progress = progress
        var finished: [UUID: [String]] = [:]
        var lastWrite = ContinuousClock.now
        for item in items where !progress.done.contains(item.id) {
            if Task.isCancelled { break }
            for picture in pictures(of: item, in: store) where !progress.failed.contains(picture) {
                let palette = autoreleasepool { PaletteExtractor.palette(fromImageAt: picture.url) }
                if !palette.isEmpty {
                    finished[item.id] = palette
                    progress.done.insert(item.id)
                    break
                }
                progress.failed.insert(picture)
                logger.error("No palette from \(picture.url.lastPathComponent) of \(item.id)")
            }
            if lastWrite.duration(to: .now) >= writeInterval {
                write(finished, to: store)
                finished = [:]
                lastWrite = .now
            }
            await Task.yield()
        }
        // Also when cancelled: the work is done, and writing it is quick.
        write(finished, to: store)
        return progress
    }

    /// The thumbnail, then the original if it is an image. Only files that are there.
    nonisolated private static func pictures(of item: Item, in store: LibraryStore) -> [Picture] {
        var urls = [store.thumbnailURL(for: item.id)]
        if let original = store.originalURL(for: item),
           UTType(filenameExtension: original.pathExtension)?.conforms(to: .image) == true {
            urls.append(original)
        }
        return urls.compactMap { url in
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
            return (attributes?[.modificationDate] as? Date).map { Picture(url: url, modified: $0) }
        }
    }

    nonisolated private static func write(_ palettes: [UUID: [String]], to store: LibraryStore) {
        guard !palettes.isEmpty else { return }
        for (id, palette) in palettes {
            do {
                try store.edit(itemID: id) { item in
                    if item.palette.isEmpty { item.palette = palette }
                }
            } catch {
                logger.error("Could not save the palette of \(id): \(error)")
            }
        }
        logger.info("Added palettes to \(palettes.count) items")
    }
}
