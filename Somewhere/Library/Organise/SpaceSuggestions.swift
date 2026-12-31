import Foundation

/// Where a save could go.
struct SpaceSuggestion: Equatable, Sendable {
    let space: UUID
    /// From 0 to 1.
    let confidence: Double
}

/// Suggests a Space for each unsorted save: the one that the filed saves most like it are in, or whose
/// name says what it is about. Filing by hand is what it learns from, so there is nothing to set up. What
/// AI filed by itself doesn't count, or it would learn from its own mistakes.
enum SpaceSuggestions {
    /// "Suggest a Space" in Settings.
    static let settingKey = "SuggestSpaces"

    /// How sure it has to be, from 0 to 1. On a real library this suggested a Space for two in three saves, and
    /// the right one nearly nine times in ten. For saves with no tags yet it was under half, and eight times in ten.
    static let threshold = 0.45

    /// Only the filed saves most like it have a say, or a large Space would win by its size.
    private static let neighbours = 6
    /// Below this, two saves only share something weak.
    private static let weakest = 1.0
    /// Counts against every Space, so that being a little like one or two saves isn't enough.
    private static let doubt = 8.0
    /// A name is a word or two, so one close to a save says more than another save as close.
    private static let nameWorth = 3.0

    /// The Space suggested for each of `items` that is unsorted. Compares each of them with every filed
    /// save, so not for the main thread.
    static func find(among items: [Item], in spaces: [Space], embeddings: SaveEmbeddings) -> [UUID: SpaceSuggestion] {
        let known = Set(spaces.map(\.id))
        let saves = items.map { Save($0, spaces: known, embeddings: embeddings) }
        let filed = saves.filter { !$0.spaces.isEmpty && !$0.isSortedByAI }
        let names = spaces.compactMap { space in WordMeaning.of(space.name).map { (space: space.id, meaning: $0) } }
        guard !filed.isEmpty || !names.isEmpty else { return [:] }
        let found = saves.filter { $0.isUnsorted && $0.spaces.isEmpty }.concurrentMap { save in
            best(for: save, among: filed, names: names).map { (save.id, $0) }
        }
        return Dictionary(uniqueKeysWithValues: found.compactMap { $0 })
    }

    private static func best(for save: Save, among filed: [Save], names: [(space: UUID, meaning: Embedding)]) -> SpaceSuggestion? {
        let alike = filed.map { (spaces: $0.spaces, worth: save.worth(of: $0)) }
            .filter { $0.worth >= weakest }
            .sorted { $0.worth > $1.worth }
            .prefix(neighbours)
        var votes: [UUID: Double] = [:]
        // Each counts once here however many Spaces it is in, so those don't take from each other.
        var all = doubt + alike.reduce(0) { $0 + $1.worth }
        for (spaces, worth) in alike {
            for space in spaces { votes[space, default: 0] += worth }
        }
        if let subject = save.subject {
            for name in names {
                let worth = SimilarSaves.worth(ofSubject: subject.closeness(to: name.meaning)) * nameWorth
                votes[name.space, default: 0] += worth
                all += worth
            }
        }
        guard let best = votes.max(by: { ($0.value, $1.key.uuidString) < ($1.value, $0.key.uuidString) }) else { return nil }
        let confidence = best.value / all
        // One the user took it out of isn't suggested again.
        return confidence >= threshold && best.key != save.refused ? SpaceSuggestion(space: best.key, confidence: confidence) : nil
    }

    /// One save, read once into what is compared.
    private struct Save: Sendable {
        let id: UUID
        let isUnsorted: Bool
        let isSortedByAI: Bool
        /// Where AI filed it before, when it is back in Unsorted.
        let refused: UUID?
        let spaces: Set<UUID>
        let tagsAndSite: TagsAndSite
        let subject: Embedding?
        let look: Embedding?

        init(_ item: Item, spaces known: Set<UUID>, embeddings: SaveEmbeddings) {
            id = item.id
            isUnsorted = item.isUnsorted
            isSortedByAI = item.isSortedByAI
            refused = item.ai.sortedInto
            spaces = known.intersection(item.spaceIDs)
            tagsAndSite = TagsAndSite(item)
            subject = embeddings.subjects[item.id]
            look = embeddings.looks[item.id]
        }

        /// What being like `other` is worth. Unlike in Similar, what two pictures are about counts as well
        /// as how they look: a Space is more often about something than all of one look.
        func worth(of other: Save) -> Double {
            var worth = tagsAndSite.worth(of: other.tagsAndSite)
            if let subject, let theirs = other.subject { worth += SimilarSaves.worth(ofSubject: subject.closeness(to: theirs)) }
            if let look, let theirs = other.look { worth += SimilarSaves.worth(ofLook: look.closeness(to: theirs)) }
            return worth
        }
    }
}
