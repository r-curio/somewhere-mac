import Foundation
import os

/// Gives saves a title and tags. Only ever fills in what is missing: a title or tags that are already
/// there stay, and a save is done once, so ones taken away don't come back.
enum TitlesAndTags {
    /// "Write titles and tags" in Settings.
    static let settingKey = "WriteTitlesAndTags"

    static let maxTags = 4
    static let maxTitleLength = 80
    /// A note shorter than this says it all already.
    static let longNote = 140
    /// How long to give a link's page to be read, which is where its title comes from.
    static let linkWait: TimeInterval = 60

    /// What a model answers.
    struct Draft: Equatable, Sendable {
        var title: String
        var tags: [String]
    }

    struct Found: Equatable, Sendable {
        var draft: Draft
        /// What the picture shows, for search and similar saves.
        var labels: [String]
        /// The words in the picture, if they had to be read first.
        var words: String?
    }

    typealias Writer = @Sendable (ItemDescription) async throws -> Draft
    typealias Labeler = @Sendable (URL) throws -> [String]

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "AI")

    @MainActor
    static func make(
        store: LibraryStore, defaults: UserDefaults = .standard,
        canRun: @escaping @Sendable () -> Bool = { OnDeviceAI.status == .ready },
        write: @escaping Writer = { try await OnDeviceAI.titleAndTags(for: $0) },
        label: @escaping Labeler = { try ImageLabeler.labels(inImageAt: $0) }
    ) -> LibraryBackfill<Found> {
        // It can be read from any thread, but isn't marked as such.
        nonisolated(unsafe) let settings = defaults
        return LibraryBackfill(.init(
            name: "title and tags", settingKey: settingKey, canRun: canRun,
            isNeeded: { isNeeded($0) },
            make: { item, library in
                var item = item
                var found = Found(draft: Draft(title: "", tags: []), labels: await labels(of: item, in: store, label: label))
                if item.ai.ocrText == nil, TextBackfill.isRead(item), settings.isOnByDefault(TextBackfill.settingKey) {
                    found.words = await TextBackfill.text(of: item, in: store)
                    item.ai.ocrText = found.words
                }
                let document = item.type == .pdf ? store.originalURL(for: item).flatMap(ItemDescription.words) : nil
                let description = ItemDescription(item, labels: found.labels, document: document)
                guard description.text != nil, takesTitle(item) || item.tags.isEmpty else { return found }
                do {
                    found.draft = tidied(try await write(description), spelledAs: library)
                } catch AIFailure.refused {
                    // Asking again won't help. What the picture shows is better than nothing.
                    found.draft = tidied(Draft(title: "", tags: found.labels), spelledAs: library)
                } catch {
                    logger.error("Could not write a title and tags for \(item.id): \(error)")
                    return nil
                }
                return found
            },
            fill: { fill(&$1, with: $0) }
        ), store: store, defaults: defaults)
    }

    /// A colour needs neither, and a link waits for its page to be read.
    static func isNeeded(_ item: Item, now: Date = .now) -> Bool {
        guard item.ai.processedAt == nil, item.type != .colour else { return false }
        return item.type != .link || !item.title.isEmpty || now.timeIntervalSince(item.createdAt) > linkWait
    }

    /// A link's title comes from its page and a post's is its author. A quote's is where it came from.
    static func takesTitle(_ item: Item) -> Bool {
        guard item.title.isEmpty else { return false }
        return switch item.type {
        case .image, .screenshot, .gif, .video, .pdf: true
        case .note: (item.text ?? "").count >= longNote
        case .link, .post, .quote, .colour: false
        }
    }

    static func fill(_ item: inout Item, with found: Found, now: Date = .now) {
        guard item.ai.processedAt == nil else { return }
        item.ai.processedAt = now
        if item.ai.imageLabels.isEmpty { item.ai.imageLabels = found.labels }
        if item.ai.ocrText == nil { item.ai.ocrText = found.words }
        if takesTitle(item) { item.title = found.draft.title }
        if item.tags.isEmpty { item.tags = found.draft.tags }
    }

    /// The answer as a title and tags should look, with the library's own spelling of tags it already has.
    static func tidied(_ draft: Draft, spelledAs library: [Item]) -> Draft {
        let title = withoutFullStop(unquoted(withoutFullStop(SearchMatch.singleLine(draft.title))))
        let known = Tags.counts(in: library).map(\.name)
        let tags = draft.tags.compactMap(Tags.normalised).reduce(into: [String]()) { tags, tag in
            tags = Tags.adding(known.first { Tags.matches($0, tag) } ?? tag.lowercased(), to: tags)
        }
        return Draft(title: String(title.prefix(maxTitleLength)), tags: Array(tags.prefix(maxTags)))
    }

    /// One full stop is the model ending a sentence. More are the title's own, as in "Dr. No.".
    private static func withoutFullStop(_ title: String) -> String {
        title.hasSuffix(".") && !title.dropLast().contains(".") ? String(title.dropLast()) : title
    }

    /// Without the quotation marks around the whole of it. Others belong to it, as in "'90s poster".
    private static func unquoted(_ title: String) -> String {
        let isQuoted = ["\"\"", "“”", "''", "‘’"].contains { title.count > 2 && title.first == $0.first && title.last == $0.last }
        return isQuoted ? String(title.dropFirst().dropLast()) : title
    }

    /// What the save's picture shows. None for a link, whose picture is only its page's cover.
    private static func labels(of item: Item, in store: LibraryStore, label: @escaping Labeler) async -> [String] {
        let picture = store.thumbnailURL(for: item.id)
        guard item.type.isVisual || item.type == .post, item.type != .pdf,
              FileManager.default.fileExists(atPath: picture.path) else { return [] }
        do {
            return try await VisionWork.run { try label(picture) }
        } catch {
            logger.error("Could not see what \(item.id) shows: \(error)")
            return []
        }
    }
}
