import Foundation
import Observation

/// The user's own AI: which one it is, whether it works, and the way to ask it. Nothing is chosen until
/// the user does so in Settings, and until then nothing is sent anywhere.
@MainActor
@Observable
final class AIConnection {
    static let shared = AIConnection()

    private enum Keys {
        static let provider = "AIProvider", model = "AIModel", start = "AISince"
    }

    private(set) var provider: AIProvider?
    /// Set once it has answered.
    private(set) var model: String?
    private(set) var models: [AIClient.Model] = []
    private(set) var hasKey = false
    private(set) var isChecking = false
    /// Why it doesn't work now. Gone when it answers again.
    private(set) var problem: AIFailure?
    /// How often a key or model was turned down here in Settings.
    private(set) var refusals = 0

    @ObservationIgnored private var key: String? { didSet { hasKey = key != nil } }
    @ObservationIgnored private var check: Task<Void, Never>?
    @ObservationIgnored private var pausedUntil = Date.distantPast
    private let defaults: UserDefaults
    private let keys: AIKeys
    private let session: URLSession

    /// Long enough to not keep asking a service that is down or out of credit.
    private static let pause: TimeInterval = 5 * 60

    init(defaults: UserDefaults = .standard, keys: AIKeys = AIKeys(), session: URLSession = AIClient.defaultSession) {
        self.defaults = defaults
        self.keys = keys
        self.session = session
        provider = defaults.string(forKey: Keys.provider).flatMap(AIProvider.init)
        model = defaults.string(forKey: Keys.model)
    }

    /// Only what is saved from here on is sent, so connecting never sends a whole library.
    var start: Date { Date(timeIntervalSinceReferenceDate: defaults.double(forKey: Keys.start)) }

    var canAsk: Bool { model != nil && pausedUntil <= .now }

    // MARK: In Settings

    /// Finds the models of the provider in use, which also shows whether it still works.
    func load() {
        run { [self] in
            try await readKey()
            models = try await client().models()
        }
    }

    func choose(_ provider: AIProvider?) {
        guard provider != self.provider else { return }
        self.provider = provider
        defaults.set(provider?.rawValue, forKey: Keys.provider)
        key = nil
        forgetModel()
        load()
    }

    /// Kept only once it works.
    func submit(key text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let provider, !text.isEmpty else { return }
        run { [self] in
            models = try await AIClient(provider: provider, key: text, session: session).models()
            let keys = keys
            guard await Self.offMain({ keys.set(text, for: provider) }) else { throw AIFailure.notKept }
            key = text
        }
    }

    func removeKey() {
        guard let provider else { return }
        key = nil
        forgetModel()
        let keys = keys
        run { _ = await Self.offMain { keys.set(nil, for: provider) } }
    }

    /// Tries it first, as a list doesn't say what its models can do.
    func choose(model id: String) {
        guard id != model else { return }
        run { [self] in
            _ = try await TitlesAndTags.write(.sample, with: client(), model: id)
            if model == nil {
                // Saves have dates in whole seconds.
                defaults.set(Date.now.timeIntervalSinceReferenceDate.rounded(.down), forKey: Keys.start)
            }
            model = id
            defaults.set(id, forKey: Keys.model)
        }
    }

    // MARK: Asking

    func titleAndTags(for save: ItemDescription) async throws -> TitlesAndTags.Draft {
        guard let provider, let model else { throw AIFailure.unusableModel }
        do {
            try await readKey()
            let draft = try await TitlesAndTags.write(save, with: client(), model: model)
            if provider == self.provider { problem = nil }
            return draft
        } catch let failure as AIFailure where failure != .refused {
            if provider == self.provider {
                problem = failure
                pausedUntil = .now + Self.pause
            }
            throw failure
        }
    }

    // MARK: -

    private func client() throws -> AIClient {
        guard let provider else { throw CancellationError() }
        return AIClient(provider: provider, key: key, session: session)
    }

    /// The Keychain is only opened when the key is needed, and may ask the user first.
    private func readKey() async throws {
        guard let provider, provider.needsKey, key == nil else { return }
        let keys = keys
        let found = await Self.offMain { keys.key(for: provider) }
        guard provider == self.provider else { throw CancellationError() }
        key = found
        // Without one there is nothing to ask yet, which is only a problem once a model is chosen.
        if found == nil { if model == nil { throw CancellationError() } else { throw AIFailure.badKey } }
    }

    private func forgetModel() {
        model = nil
        models = []
        defaults.removeObject(forKey: Keys.model)
    }

    /// One check at a time: a newer one takes the place of the one before.
    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        check?.cancel()
        problem = nil
        pausedUntil = .distantPast
        isChecking = true
        check = Task {
            do {
                try await work()
            } catch let failure as AIFailure where !Task.isCancelled {
                problem = failure
                refusals += 1
            } catch {}
            if !Task.isCancelled { isChecking = false }
        }
    }

    /// For tests.
    func finishChecking() async { await check?.value }

    nonisolated private static func offMain<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await Task.detached(operation: work).value
    }
}
