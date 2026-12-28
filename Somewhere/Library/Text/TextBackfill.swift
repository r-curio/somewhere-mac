import Foundation
import os
import UniformTypeIdentifiers

/// Reads the words in saved pictures, new ones and any saved before, so search can find them.
///
/// Runs while the library window is open, one save at a time and newest first. The words go in the
/// save's `ai.ocrText`, which is empty when it was read and has none, so nothing is read twice.
@MainActor
final class TextBackfill {
    /// "Text in screenshots" in Settings. On until it is turned off. Words already read are kept.
    nonisolated static let settingKey = "ReadTextInPictures"

    typealias Reader = @Sendable (URL) throws -> String

    private let store: LibraryStore
    private let defaults: UserDefaults
    private let read: Reader
    private var items: [Item] = []
    /// Saves dealt with since the window opened. One whose picture can't be read is tried again next time,
    /// and a list read just before the words were written can still show them missing.
    private var done: Set<UUID> = []
    private(set) var task: Task<Void, Never>?
    private var isStopped = false
    private var wasOn: Bool
    private var observer: (any NSObjectProtocol)?

    /// Every write makes the window read the library again, so words are held and written together this often.
    nonisolated private static let writeInterval = Duration.seconds(10)
    nonisolated private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Text")
    /// Vision holds its thread for as long as it takes, so it gets one of its own.
    nonisolated private static let queue = DispatchQueue(label: "com.rcurio.Nen.TextBackfill", qos: .utility)

    init(store: LibraryStore, defaults: UserDefaults = .standard, read: @escaping Reader = { try TextRecognizer.text(inImageAt: $0) }) {
        self.store = store
        self.defaults = defaults
        self.read = read
        wasOn = Self.isOn(defaults)
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingMayHaveChanged() }
        }
    }

    nonisolated static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: settingKey) as? Bool ?? true
    }

    /// Call with the library's items whenever they have been read again.
    func update(with items: [Item]) {
        self.items = items
        start()
    }

    func stop() {
        isStopped = true
        task?.cancel()
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
    }

    private func settingMayHaveChanged() {
        let isOn = Self.isOn(defaults)
        guard isOn != wasOn else { return }
        wasOn = isOn
        // Turning it off is noticed between two saves.
        if isOn { start() }
    }

    private func start() {
        guard !isStopped, task == nil else { return }
        task = Task(priority: .utility) {
            var finished: [UUID: String] = [:]
            var lastWrite = ContinuousClock.now
            // Looked up afresh each time, so something just saved goes before a long line of older ones.
            while !Task.isCancelled, Self.isOn(defaults), let item = next() {
                done.insert(item.id)
                if let text = await Self.text(of: item, in: store, read: read) { finished[item.id] = text }
                if lastWrite.duration(to: .now) >= Self.writeInterval {
                    await Self.write(finished, to: store)
                    finished = [:]
                    lastWrite = .now
                }
            }
            // Also when stopped: the work is done, and writing it is quick.
            await Self.write(finished, to: store)
            task = nil
            // The list or the setting may have changed during that last write.
            if !isStopped, Self.isOn(defaults), next() != nil { start() }
        }
    }

    private func next() -> Item? {
        items.first { $0.ai.ocrText == nil && Self.isRead($0) && !done.contains($0.id) }
    }

    /// Saves that are pictures. A link's picture is only the page's cover, and says what its title does.
    nonisolated static func isRead(_ item: Item) -> Bool {
        guard [.image, .screenshot, .gif, .post].contains(item.type) else { return false }
        return ([item.originalFilename].compactMap { $0 } + (item.extraFilenames ?? [])).contains(where: isPicture)
    }

    nonisolated static func isPicture(_ filename: String) -> Bool {
        UTType(filenameExtension: (filename as NSString).pathExtension)?.conforms(to: .image) == true
    }

    /// The words in all of a save's pictures, or `nil` when one can't be read.
    nonisolated static func text(
        of item: Item, in store: LibraryStore, read: @escaping Reader = { try TextRecognizer.text(inImageAt: $0) }
    ) async -> String? {
        let pictures = store.fileURLs(for: item).filter { isPicture($0.lastPathComponent) }
        return await withCheckedContinuation { continuation in
            queue.async {
                do {
                    let texts = try pictures.map { url in try autoreleasepool { try read(url) } }
                    continuation.resume(returning: texts.filter { !$0.isEmpty }.joined(separator: "\n\n"))
                } catch {
                    logger.error("Could not read the text in \(item.id): \(error)")
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    nonisolated private static func write(_ texts: [UUID: String], to store: LibraryStore) async {
        guard !texts.isEmpty else { return }
        for (id, text) in texts {
            do {
                try store.edit(itemID: id) { item in
                    if item.ai.ocrText == nil { item.ai.ocrText = text }
                }
            } catch {
                logger.error("Could not save the text of \(id): \(error)")
            }
        }
        logger.info("Read the text in \(texts.count) saves")
    }
}
