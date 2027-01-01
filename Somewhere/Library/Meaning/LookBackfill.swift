import Foundation
import os

/// Looks at saved pictures, so that search finds them by what they show and Similar by how they look.
/// What they show goes in the save's `ai.imageLabels`, and how they look in the index.
enum LookBackfill {
    typealias Looker = @Sendable (URL) throws -> PictureLook

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Look")

    @MainActor
    static func make(
        store: LibraryStore, index: LibraryIndex, defaults: UserDefaults = .standard,
        look: @escaping Looker = { try PictureLook.of(imageAt: $0) }, didSave: @escaping @MainActor () -> Void = {}
    ) async -> LibraryBackfill<PictureLook> {
        let seen = await Task.detached { (try? index.idsWithLook()) ?? [] }.value
        return LibraryBackfill(.init(
            name: "look", settingKeys: [WordMeaning.settingKey, SimilarSaves.settingKey, SpaceSuggestions.settingKey],
            isNeeded: { isPicture($0) && !seen.contains($0.id) },
            make: { item, _ in await self.look(at: item, in: store, look: look) },
            save: { look, id in
                try store.edit(itemID: id) { if $0.ai.imageLabels.isEmpty { $0.ai.imageLabels = look.labels } }
                // Last, because it is what says the picture is done.
                try index.setLook(look.embedding, of: id)
            },
            didSave: didSave
        ), defaults: defaults)
    }

    /// Not a link, whose picture is only its page's cover, nor a PDF, as most pages of text look alike.
    static func isPicture(_ item: Item) -> Bool {
        (item.type.isVisual || item.type == .post) && item.type != .pdf
    }

    private static func look(at item: Item, in store: LibraryStore, look: @escaping Looker) async -> PictureLook? {
        guard let picture = store.cardPicture(for: item) else { return nil }
        do {
            return try await VisionWork.run { try look(picture.url) }
        } catch {
            logger.error("Could not look at the picture of \(item.id): \(error)")
            return nil
        }
    }
}
