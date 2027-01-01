import Foundation
import os

/// The words of the page behind a link, or of a PDF, kept in `words.txt` beside the save. They are there for
/// search, and stay when the page is gone.
extension LibraryStore {
    /// Enough for a long article, and the start of a book.
    static let maxPageWords = 100_000

    func pageWordsURL(for itemID: UUID) -> URL {
        folderURL(for: itemID).appending(path: "words.txt", directoryHint: .notDirectory)
    }

    /// `nil` when it hasn't been read. Empty when there was nothing to read.
    func pageWords(of itemID: UUID) -> String? {
        try? String(contentsOf: pageWordsURL(for: itemID), encoding: .utf8)
    }

    /// Written once, and not for a save that is gone.
    func keepPageWords(_ words: String, of itemID: UUID) throws {
        guard FileManager.default.fileExists(atPath: sidecarURL(for: itemID).path), pageWords(of: itemID) == nil else { return }
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxPageWords)
        try Data(words.utf8).write(to: pageWordsURL(for: itemID), options: .atomic)
    }
}

/// Reads the pages of links, and PDFs, that were saved without their words.
enum PageBackfill {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Pages")

    /// A link's page is read as it is saved, so this leaves a new one alone for a while.
    private static let wait: TimeInterval = 60

    @MainActor
    static func make(
        store: LibraryStore, defaults: UserDefaults = .standard, read: @escaping Summaries.PageReader = Summaries.readPage
    ) -> LibraryBackfill<String> {
        LibraryBackfill(.init(
            name: "page", settingKeys: [WordMeaning.settingKey],
            isNeeded: { canHave($0) && !$0.isTrashed && $0.createdAt.timeIntervalSinceNow < -wait },
            make: { item, _ in
                // The list of saves doesn't say which have them.
                guard !FileManager.default.fileExists(atPath: store.pageWordsURL(for: item.id).path) else { return nil }
                do {
                    return try await words(of: item, in: store, read: read)
                } catch {
                    logger.info("Could not read the page of \(item.id): \(error)")
                    return nil
                }
            },
            save: { words, id in try store.keepPageWords(words, of: id) }
        ), defaults: defaults)
    }

    static func canHave(_ item: Item) -> Bool {
        switch item.type {
        case .link: ItemDetailText.page(item) != nil
        case .pdf: item.originalFilename != nil
        default: false
        }
    }

    private static func words(of item: Item, in store: LibraryStore, read: Summaries.PageReader) async throws -> String {
        if item.type == .link, let page = ItemDetailText.page(item) { return try await read(page) }
        // In a synced library the file can come after the rest.
        guard let file = store.originalURL(for: item), try file.checkResourceIsReachable() else { throw CocoaError(.fileReadNoSuchFile) }
        return ItemDescription.words(inPDFAt: file, length: LibraryStore.maxPageWords) ?? ""
    }
}
