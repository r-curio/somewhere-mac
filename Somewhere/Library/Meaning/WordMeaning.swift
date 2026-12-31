import Accelerate
import Foundation
import NaturalLanguage
import os

/// What a piece of writing is about, from the word embedding built into macOS. English only: words
/// it doesn't know are left out, and the search for exact words still finds those.
///
/// A save is the average of its words. Apple's sentence and contextual embeddings were tried on the
/// same saves and searches, and had the right save among the first three about half and a third as often.
enum WordMeaning {
    /// "Search by meaning" in Settings.
    static let settingKey = "SearchByMeaning"

    /// Changes when macOS brings other numbers for the same words, which can't be compared with the old ones.
    static let revision = NLEmbedding.currentRevision(for: .english)
    static var isAvailable: Bool { model.withLock { $0 != nil } }

    /// `nil` when it has no words the embedding knows.
    static func of(_ text: String) -> Embedding? {
        var counts: [String: Int] = [:]
        for word in text.split(whereSeparator: { !$0.isLetter }) where word.count > 1 { counts[word.lowercased(), default: 0] += 1 }
        let words = counts.filter { !fillers.contains($0.key) }.sorted { $0.key < $1.key }
        return model.withLock { model in
            guard model != nil else { return nil }
            var sum = [Float](repeating: 0, count: model!.centre.count)
            for (word, count) in words {
                guard let numbers = model!.numbers(for: word) else { continue }
                // A long text keeps coming back to its subject. Were each word to count once, the everyday
                // ones around it would outnumber those, and all long texts would seem alike. Said twice, as
                // in "step by step", means nothing yet.
                let weight = Float(max(count - 1, 1))
                vDSP.add(multiplication: (numbers, weight * weight), sum, result: &sum)
            }
            return Embedding(sum)
        }
    }

    /// Words that say nothing about the subject.
    private static let fillers: Set<String> = [
        "about", "after", "all", "also", "an", "and", "any", "are", "as", "at", "be", "been", "but", "by", "can", "could", "do",
        "first", "for", "from", "had", "has", "have", "he", "her", "here", "him", "his", "how", "if", "in", "into", "is", "it",
        "its", "many", "may", "more", "most", "much", "my", "new", "no", "not", "of", "on", "one", "only", "or", "other", "our",
        "out", "over", "same", "she", "should", "so", "some", "such", "than", "that", "the", "their", "them", "then", "there",
        "these", "they", "this", "those", "to", "two", "up", "use", "used", "very", "was", "we", "were", "what", "when", "which",
        "who", "will", "with", "would", "you", "your",
    ]

    private struct Model {
        let embedding: NLEmbedding
        /// The average word. Every word leans the same way a little, which would make any two saves
        /// look alike, so it is taken off each.
        private(set) var centre: [Float]
        /// Asking macOS for a word is slow, and saves share most of theirs.
        private var known: [String: [Float]?] = [:]

        init?() {
            guard let embedding = NLEmbedding.wordEmbedding(for: .english) else { return nil }
            self.embedding = embedding
            // There is no list of its words, so the average is that of the words around some everyday ones.
            let words = ["thing", "city", "blue", "company", "food", "theory", "walk", "music"]
                .flatMap { embedding.neighbors(for: $0, maximumCount: 50).map(\.0) }
                .compactMap { Self.direction(of: $0, in: embedding) }
            let sum = words.reduce([Float](repeating: 0, count: embedding.dimension)) { vDSP.add($0, $1) }
            centre = vDSP.divide(sum, Float(max(words.count, 1)))
        }

        mutating func numbers(for word: String) -> [Float]? {
            if let known = known[word] { return known }
            let numbers = Self.direction(of: word, in: embedding).flatMap { Embedding(vDSP.subtract($0, centre)) }?.values
            if known.count >= 10_000 { known = [:] }
            known[word] = .some(numbers)
            return numbers
        }

        private static func direction(of word: String, in embedding: NLEmbedding) -> [Float]? {
            let found = embedding.vector(for: word) ?? embedding.vector(for: word.folding(options: .diacriticInsensitive, locale: nil))
            return found.flatMap { Embedding(vDSP.doubleToFloat($0)) }?.values
        }
    }

    /// One at a time, as nothing says `NLEmbedding` can be shared.
    private static let model = OSAllocatedUnfairLock(uncheckedState: Model())
}
