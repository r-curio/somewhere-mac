import Accelerate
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
        let places = Dictionary(spaces.enumerated().map { ($1.id, $0) }) { first, _ in first }
        let names = spaces.indices.compactMap { place in WordMeaning.of(spaces[place].name).map { (place: place, meaning: $0) } }
        let filed = FiledSaves(items, places: places, embeddings: embeddings)
        guard filed.count > 0 || !names.isEmpty else { return [:] }

        var found: [UUID: SpaceSuggestion] = [:]
        var worths: [Float] = []
        for item in items where item.isUnsorted && !item.spaceIDs.contains(where: { places[$0] != nil }) {
            let subject = embeddings.subjects[item.id]
            filed.compare(with: item, subject: subject, look: embeddings.looks[item.id], into: &worths)
            var votes = [Double](repeating: 0, count: spaces.count)
            // Each counts once here however many Spaces it is in, so those don't take from each other.
            var all = doubt
            for (row, worth) in mostAlike(worths) {
                all += worth
                for place in filed.places[row] { votes[place] += worth }
            }
            if let subject {
                for name in names {
                    let worth = SimilarSaves.worth(ofSubject: subject.closeness(to: name.meaning)) * nameWorth
                    votes[name.place] += worth
                    all += worth
                }
            }
            guard let best = votes.indices.max(by: {
                (votes[$0], spaces[$1].id.uuidString) < (votes[$1], spaces[$0].id.uuidString)
            }) else { continue }
            let confidence = votes[best] / all
            // One the user took it out of isn't suggested again.
            if confidence >= threshold, spaces[best].id != item.ai.sortedInto {
                found[item.id] = SpaceSuggestion(space: spaces[best].id, confidence: confidence)
            }
        }
        return found
    }

    /// The few worth most, best first. Found in one go, as putting thousands in order for each save takes
    /// longer than comparing them.
    private static func mostAlike(_ worths: [Float]) -> [(row: Int, worth: Double)] {
        var best: [(row: Int, worth: Float)] = []
        for (row, worth) in worths.enumerated() where worth >= Float(weakest) {
            if best.count == neighbours, worth <= best[neighbours - 1].worth { continue }
            best.insert((row, worth), at: best.firstIndex { $0.worth < worth } ?? best.count)
            if best.count > neighbours { best.removeLast() }
        }
        return best.map { ($0.row, Double($0.worth)) }
    }

    /// What suggestions are worked out from. While it stays the same there is nothing to go over again, as
    /// after adding a star.
    struct Source: Sendable {
        let items: [Item]
        let spaces: [Space]
        /// `nil` without an index.
        let embeddings: LibraryIndex.Revision?

        func isSame(as other: Source) -> Bool {
            embeddings == other.embeddings && items.count == other.items.count
                && spaces.elementsEqual(other.spaces) { $0.id == $1.id && $0.name == $1.name }
                && zip(items, other.items).allSatisfy {
                    $0.id == $1.id && $0.inInbox == $1.inInbox && $0.spaceIDs == $1.spaceIDs && $0.tags == $1.tags
                        && $0.source.url == $1.source.url && $0.ai.sortedInto == $1.ai.sortedInto
                }
        }
    }
}

/// The saves filed by hand, a row each, laid out so one save is compared with all of them at once.
private struct FiledSaves {
    /// The Spaces each row is in, by their place in the sidebar.
    private(set) var places: [[Int]] = []
    private var subjects = Rows()
    private var looks = Rows()
    private var tags: [String: [Int]] = [:]
    private var sites: [String: [Int]] = [:]

    var count: Int { places.count }

    init(_ items: [Item], places known: [UUID: Int], embeddings: SaveEmbeddings) {
        for item in items where !item.isSortedByAI {
            let places = Set(item.spaceIDs.compactMap { known[$0] })
            guard !places.isEmpty else { continue }
            let row = self.places.count
            self.places.append(Array(places))
            subjects.add(embeddings.subjects[item.id])
            looks.add(embeddings.looks[item.id])
            let about = TagsAndSite(item)
            for tag in about.tags { tags[tag, default: []].append(row) }
            if let site = about.site { sites[site, default: []].append(row) }
        }
    }

    /// What being like `item` is worth, for each row. Unlike in Similar, what two pictures are about counts as
    /// well as how they look: a Space is more often about something than all of one look.
    func compare(with item: Item, subject: Embedding?, look: Embedding?, into worths: inout [Float]) {
        worths = [Float](repeating: 0, count: count)
        subjects.addWorth(of: subject, beyond: SimilarSaves.unrelated.subject, to: &worths)
        looks.addWorth(of: look, beyond: SimilarSaves.unrelated.look, to: &worths)
        let about = TagsAndSite(item)
        for tag in about.tags { for row in tags[tag] ?? [] { worths[row] += Float(SimilarSaves.sharedTag) } }
        if let site = about.site { for row in sites[site] ?? [] { worths[row] += Float(SimilarSaves.sameSite) } }
    }

    /// Embeddings one after another in memory. A row without one is all zeros, which is like nothing.
    private struct Rows {
        private var values: [Float] = []
        private var length = 0
        private var count = 0

        mutating func add(_ embedding: Embedding?) {
            if length == 0, let embedding {
                length = embedding.values.count
                values = [Float](repeating: 0, count: count * length)
            }
            count += 1
            if let embedding, embedding.values.count == length {
                values += embedding.values
            } else {
                values.append(contentsOf: repeatElement(0, count: length))
            }
        }

        func addWorth(of embedding: Embedding?, beyond unrelated: Double, to worths: inout [Float]) {
            guard let embedding, embedding.values.count == length, count > 0 else { return }
            var closeness = [Float](repeating: 0, count: count)
            vDSP_mmul(values, 1, embedding.values, 1, &closeness, 1, vDSP_Length(count), 1, vDSP_Length(length))
            let unrelated = Float(unrelated), likeness = Float(SimilarSaves.likeness)
            for row in 0..<count { worths[row] += max(closeness[row] - unrelated, 0) * likeness }
        }
    }
}
