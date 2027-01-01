import Foundation
import os
import UniformTypeIdentifiers

/// Reads the words in saved pictures, so search can find them. They go in the save's `ai.ocrText`,
/// which is empty when it was read and has none.
enum TextBackfill {
    /// "Text in screenshots" in Settings.
    static let settingKey = "ReadTextInPictures"

    typealias Reader = @Sendable (URL) throws -> String

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Text")

    @MainActor
    static func make(
        store: LibraryStore, defaults: UserDefaults = .standard, read: @escaping Reader = { try TextRecognizer.recentText(inImageAt: $0) }
    ) -> LibraryBackfill<String> {
        LibraryBackfill(.init(
            name: "text", settingKeys: [settingKey],
            isNeeded: { $0.ai.ocrText == nil && isRead($0) },
            make: { item, _ in await text(of: item, in: store, read: read) },
            save: { text, id in try store.edit(itemID: id) { if $0.ai.ocrText == nil { $0.ai.ocrText = text } } }
        ), defaults: defaults)
    }

    /// Saves that are pictures. A link's picture is only the page's cover, and says what its title does.
    static func isRead(_ item: Item) -> Bool {
        guard [.image, .screenshot, .gif, .post].contains(item.type) else { return false }
        return ([item.originalFilename].compactMap { $0 } + (item.extraFilenames ?? [])).contains(where: isPicture)
    }

    static func isPicture(_ filename: String) -> Bool {
        UTType(filenameExtension: (filename as NSString).pathExtension)?.conforms(to: .image) == true
    }

    /// The words in all of a save's pictures, or `nil` when one can't be read.
    static func text(
        of item: Item, in store: LibraryStore, read: @escaping Reader = { try TextRecognizer.recentText(inImageAt: $0) }
    ) async -> String? {
        let pictures = store.fileURLs(for: item).filter { isPicture($0.lastPathComponent) }
        do {
            return try await VisionWork.run {
                try pictures.map { url in try autoreleasepool { try read(url) } }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            }
        } catch {
            logger.error("Could not read the text in \(item.id): \(error)")
            return nil
        }
    }
}
