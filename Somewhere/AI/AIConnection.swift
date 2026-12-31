import Foundation
import Observation

/// The AI that writes: which one it is, whether it works, and the way to ask it. Apple's on this Mac where there is
/// one, until the user chooses another or none in Settings. Nothing is sent anywhere before that.
@MainActor
@Observable
final class AIConnection {
    static let shared = AIConnection(appleStatus: { OnDeviceAI.status })

    private enum Keys {
        static let provider = "AIProvider", model = "AIModel", start = "AISince"
    }

    private(set) var provider: AIProvider?
    /// Set once it has answered. Apple's comes with the Mac, so there it is set while that is ready.
    var model: String? { provider == .apple ? (appleStatus() == .ready ? AIProvider.apple.rawValue : nil) : chosenModel }
    private var chosenModel: String?
    private(set) var models: [AIClient.Model] = []
    private(set) var hasKey = false
    private(set) var isChecking = false
    /// Why it doesn't work now. Gone when it answers again.
    var problem: AIFailure? {
        guard provider == .apple else { return failure }
        return switch appleStatus() {
        case .turnedOff: .turnedOff
        case .gettingReady: .gettingReady
        case .unsupported: .unusableModel
        case .ready: failure
        }
    }
    private var failure: AIFailure?
    /// How often a key or model was turned down here in Settings.
    private(set) var refusals = 0

    @ObservationIgnored private var key: String? { didSet { hasKey = key != nil } }
    @ObservationIgnored private var check: Task<Void, Never>?
    /// A key being read. Whoever else needs it waits for the same one, so the Keychain asks the user once.
    @ObservationIgnored private var keyRead: (provider: AIProvider, task: Task<String?, any Error>)?
    @ObservationIgnored private var pausedUntil = Date.distantPast
    private let defaults: UserDefaults
    private let keys: AIKeys
    private let session: URLSession
    private let appleStatus: @MainActor () -> OnDeviceAI.Status

    /// Long enough to not keep asking a service that is down or out of credit.
    private static let pause: TimeInterval = 5 * 60

    init(
        defaults: UserDefaults = .standard, keys: AIKeys = AIKeys(), session: URLSession = AIClient.defaultSession,
        appleStatus: @escaping @MainActor () -> OnDeviceAI.Status = { .unsupported }
    ) {
        self.defaults = defaults
        self.keys = keys
        self.session = session
        self.appleStatus = appleStatus
        chosenModel = defaults.string(forKey: Keys.model)
        if let chosen = defaults.string(forKey: Keys.provider) {
            // Empty when none was chosen. Settings can come from a Mac that has Apple's to one that doesn't.
            provider = chosen == AIProvider.apple.rawValue && appleStatus() == .unsupported ? nil : AIProvider(rawValue: chosen)
        } else if appleStatus() != .unsupported {
            choose(.apple)
        }
    }

    /// Only what is saved from here on is sent, so connecting never sends a whole library.
    var start: Date { Date(timeIntervalSinceReferenceDate: defaults.double(forKey: Keys.start)) }

    var canAsk: Bool { model != nil && pausedUntil <= .now }

    // MARK: In Settings

    /// Looks again whether it works, unless something is being tried already.
    func refresh() {
        if !isChecking { load() }
    }

    func choose(_ provider: AIProvider?) {
        guard provider != self.provider else { return }
        self.provider = provider
        defaults.set(provider?.rawValue ?? "", forKey: Keys.provider)
        if provider == .apple { startNow() }
        key = nil
        forgetModel()
        load()
    }

    /// Kept only once it works.
    func submit(key text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let provider, !text.isEmpty else { return }
        run { [self] in
            let found = try await AIClient(provider: provider, key: text, session: session).models()
            try await inKeychain { try $0.set(text, for: provider) }
            models = found
            key = text
        }
    }

    func removeKey() {
        guard let provider else { return }
        run { [self] in
            try await inKeychain { try $0.set(nil, for: provider) }
            key = nil
            forgetModel()
        }
    }

    /// Tries it first, as a list doesn't say what its models can do.
    func choose(model id: String) {
        guard id != model else { return }
        run { [self] in
            _ = try await TitlesAndTags.write(.sample, with: client(), model: id)
            try Task.checkCancellation()
            if model == nil { startNow() }
            chosenModel = id
            defaults.set(id, forKey: Keys.model)
        }
    }

    // MARK: Asking

    /// What to ask a client, with the name of the model.
    typealias Question<Answer> = @Sendable (AIClient, String) async throws -> Answer

    func ask<Answer: Sendable>(_ question: Question<Answer>) async throws -> Answer {
        guard let provider, let model else { throw AIFailure.unusableModel }
        do {
            try await readKey()
            let answer = try await Self.ask(question, of: client(), model: model)
            if provider == self.provider {
                failure = nil
                pausedUntil = .distantPast
            }
            return answer
        } catch let error as AIFailure where error != .refused {
            // It may be another one by now.
            if provider == self.provider, model == self.model {
                failure = error
                // The Keychain asks the user, which is not something to repeat.
                pausedUntil = error == .keychain ? .distantFuture : .now + Self.pause
            }
            throw error
        }
    }

    /// Tells a service that is down from a save it won't take: that one it turns down again right after
    /// answering something harmless.
    private static func ask<Answer: Sendable>(_ question: Question<Answer>, of client: AIClient, model: String) async throws -> Answer {
        do {
            return try await question(client, model)
        } catch let failure as AIFailure where failure != .refused && failure != .limit {
            _ = try await TitlesAndTags.write(.sample, with: client, model: model)
            do { return try await question(client, model) } catch is AIFailure { throw AIFailure.refused }
        }
    }

    // MARK: -

    private func client() throws -> AIClient {
        guard let provider else { throw CancellationError() }
        return AIClient(provider: provider, key: key, session: session)
    }

    /// Finds the models of the provider in use, which also shows whether it still works.
    private func load() {
        run { [self] in
            try await readKey()
            let found = try await client().models()
            try Task.checkCancellation()
            models = found
        }
    }

    /// The Keychain is only opened when the key is needed, as it may ask the user first.
    private func readKey() async throws {
        guard let provider, provider.needsKey, key == nil else { return }
        if keyRead?.provider != provider {
            keyRead = (provider, Task {
                defer { if keyRead?.provider == provider { keyRead = nil } }
                return try await inKeychain { try $0.key(for: provider) }
            })
        }
        let found = try await keyRead?.task.value
        try Task.checkCancellation()
        guard provider == self.provider else { throw CancellationError() }
        key = found
        // Without one there is nothing to ask yet, which is only a problem once a model is chosen.
        if found == nil { if model == nil { throw CancellationError() } else { throw AIFailure.badKey } }
    }

    /// Off the main thread, as it waits for the user's answer.
    private func inKeychain<Value: Sendable>(_ work: @escaping @Sendable (AIKeys) throws -> Value) async throws -> Value {
        let keys = keys
        let value = try await Task.detached { try work(keys) }.value
        try Task.checkCancellation()
        return value
    }

    private func startNow() {
        // Saves have dates in whole seconds.
        defaults.set(Date.now.timeIntervalSinceReferenceDate.rounded(.down), forKey: Keys.start)
    }

    private func forgetModel() {
        chosenModel = nil
        models = []
        defaults.removeObject(forKey: Keys.model)
    }

    /// One check at a time: a newer one takes the place of the one before.
    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        check?.cancel()
        failure = nil
        pausedUntil = .distantPast
        isChecking = true
        check = Task {
            do {
                try await work()
            } catch let error as AIFailure where !Task.isCancelled {
                failure = error
                refusals += 1
            } catch {}
            if !Task.isCancelled { isChecking = false }
        }
    }

    /// For tests.
    func finishChecking() async { await check?.value }
}
