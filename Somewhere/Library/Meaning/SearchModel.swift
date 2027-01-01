import Foundation
import Metal
import MLX
import MLXLMCommon
import MLXVLM
import os

/// Turns what is typed, words that are saved and pictures into numbers that are close when they mean the same.
protocol MeaningModel: Sendable {
    /// Of something typed in the search field.
    func meaning(ofSearch text: String) async throws -> Embedding
    /// Of each part of one save's words. `title` may be empty.
    func meanings(ofWords parts: [String], title: String) async throws -> [Embedding]
    func meaning(ofPictureAt url: URL) async throws -> Embedding
}

/// The model inside the app: EmbeddingGemma 2, which reads words in over a hundred languages and pictures alike. It
/// runs on this Mac's graphics chip and sends nothing away. Made by scripts/get-search-model.
///
/// On 338 real saves and 144 rough descriptions of them, the right one was among the first ten 138 times. With the
/// word embedding in macOS it was 87 times.
actor SearchModel: MeaningModel {
    /// Raise it when the model or what it is given changes, as its numbers can't be compared with older ones.
    static let revision = 1

    /// `nil` on Intel Macs and in builds without the model, which search with `WordMeaning`.
    static let shared: SearchModel? = {
        #if arch(arm64)
        let folder = Bundle.main.url(forResource: "SearchModel", withExtension: nil)
        guard let folder, MTLCreateSystemDefaultDevice()?.supportsFamily(.apple7) == true else { return nil }
        return SearchModel(folder: folder)
        #else
        return nil
        #endif
    }()

    /// The first numbers say most. All 768 found no more of the saves that were looked for, and take three times the room.
    private static let size = 256
    /// It takes a few hundred MB while loaded, and about a second to load again.
    private static let idleTime: Duration = .seconds(120)
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "SearchModel")

    private let folder: URL
    private var loading: Task<EmbeddingGemma2Embedding, any Error>?
    private var unloading: Task<Void, Never>?
    private var lastSearch: ContinuousClock.Instant?

    init(folder: URL) {
        self.folder = folder
    }

    func meaning(ofSearch text: String) async throws -> Embedding {
        lastSearch = .now
        return try await embed([EmbeddingInput(text: text)], for: .searchQuery)[0]
    }

    func meanings(ofWords parts: [String], title: String) async throws -> [Embedding] {
        var found: [Embedding] = []
        // A few at a time, so a search never waits for a whole book.
        for start in stride(from: 0, to: parts.count, by: 4) {
            try await giveWay()
            let inputs = parts[start..<min(start + 4, parts.count)].map { EmbeddingInput(text: $0, title: title) }
            found += try await embed(inputs, for: .document)
        }
        return found
    }

    func meaning(ofPictureAt url: URL) async throws -> Embedding {
        try await giveWay()
        return try await embed([EmbeddingInput([.image(.url(url))])], for: .none)[0]
    }

    /// Work on the library waits while someone is typing a search.
    private func giveWay() async throws {
        while let lastSearch, lastSearch.duration(to: .now) < .seconds(1) { try await Task.sleep(for: .milliseconds(250)) }
    }

    private func embed(_ inputs: sending [EmbeddingInput], for task: EmbeddingTask) async throws -> [Embedding] {
        unloading?.cancel()
        defer { unloadLater() }
        let model = try await loaded()
        try Task.checkCancellation()
        return try await model.embed(inputs, task: task, dimensions: Self.size).map {
            guard let embedding = Embedding($0) else { throw CocoaError(.featureUnsupported) }
            return embedding
        }
    }

    private func loaded() async throws -> EmbeddingGemma2Embedding {
        if let loading { return try await loading.value }
        let folder = folder
        let loading = Task {
            let start = ContinuousClock.now
            // What it has finished with is given back to the Mac, rather than kept for next time.
            Memory.cacheLimit = 64 * 1024 * 1024
            let model = try await EmbeddingGemma2Embedding(modelDirectory: folder, tokenizerLoader: WordsLoader(), loadAudio: false)
            Self.logger.info("Loaded the search model in \(start.duration(to: .now), privacy: .public)")
            return model
        }
        self.loading = loading
        do {
            return try await loading.value
        } catch {
            Self.logger.error("Could not load the search model: \(error)")
            self.loading = nil
            throw error
        }
    }

    private func unloadLater() {
        unloading?.cancel()
        unloading = Task {
            guard (try? await Task.sleep(for: Self.idleTime)) != nil else { return }
            loading = nil
            Memory.clearCache()
        }
    }

    private struct WordsLoader: TokenizerLoader {
        func load(from directory: URL) async throws -> any Tokenizer {
            try SearchModelWords(contentsOf: directory.appending(path: "words.bin", directoryHint: .notDirectory))
        }
    }
}
