import Foundation
import os
import Testing
@testable import Somewhere

/// Stands in for the services. Each session has its own answers, so tests can run side by side.
final class FakeAI: URLProtocol, @unchecked Sendable {
    typealias Answer = @Sendable (_ request: URLRequest, _ body: [String: Any]) -> (status: Int, body: String)?

    private static let answers = OSAllocatedUnfairLock(initialState: [String: Answer]())
    private static let header = "X-Test"

    static func session(_ answer: @escaping Answer) -> URLSession {
        let id = UUID().uuidString
        answers.withLock { $0[id] = answer }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeAI.self]
        configuration.httpAdditionalHeaders = [header: id]
        return URLSession(configuration: configuration)
    }

    /// What the service says when it answers with `words`.
    static func reply(_ words: String, from provider: AIProvider) -> String {
        let text = String(decoding: try! JSONEncoder().encode(words), as: UTF8.self)
        return provider == .anthropic
            ? #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":\#(text)}],"stop_reason":"end_turn"}"#
            : #"{"choices":[{"message":{"role":"assistant","content":\#(text)}}]}"#
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let answer = Self.answers.withLock { $0[request.value(forHTTPHeaderField: Self.header) ?? ""] }
        guard let url = request.url, let (status, text) = answer?(request, body()) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func body() -> [String: Any] {
        guard let stream = request.httpBodyStream else { return [:] }
        stream.open()
        defer { stream.close() }
        return (try? JSONSerialization.jsonObject(with: stream)) as? [String: Any] ?? [:]
    }
}

struct AIClientTests {
    private let list = #"{"data":[{"id":"models/writer-2"},{"id":"text-embed-1"},{"id":"Writer-10","display_name":"Writer-10"}]}"#

    @Test(arguments: AIProvider.services)
    func listsModelsThatWrite(provider: AIProvider) async throws {
        let asked = OSAllocatedUnfairLock(initialState: [String]())
        let session = FakeAI.session { [list] request, _ in
            asked.withLock { $0.append(request.url!.absoluteString) }
            let key = provider == .anthropic ? request.value(forHTTPHeaderField: "x-api-key") : request.value(forHTTPHeaderField: "Authorization")
            #expect(key == (provider == .anthropic ? "secret" : provider.needsKey ? "Bearer secret" : nil))
            return (200, list)
        }
        let models = try await AIClient(provider: provider, key: provider.needsKey ? "secret" : nil, session: session).models()
        #expect(models.map(\.name) == ["writer-2", "Writer-10"] && models.map(\.id) == ["models/writer-2", "Writer-10"])
        let urls = asked.withLock { $0 }
        #expect(urls.allSatisfy { $0.hasPrefix(provider.baseURL!.absoluteString) && !$0.contains("secret") })
        // Its list is open to anyone, so it says nothing about the key.
        #expect(urls.contains { $0.hasSuffix("/key") } == (provider == .openRouter))
    }

    /// Ollama lists the models it runs on its own servers too, but promises here that nothing leaves the Mac.
    @Test func ollamaOffersOnlyWhatRunsOnThisMac() async throws {
        let session = FakeAI.session { _, _ in (200, #"{"data":[{"id":"big:120b-cloud"},{"id":"new:cloud"},{"id":"small:4b"}]}"#) }
        #expect(try await AIClient(provider: .ollama, session: session).models().map(\.id) == ["small:4b"])
    }

    @Test(arguments: AIProvider.services)
    func asksInTheShapeEachProviderTakes(provider: AIProvider) async throws {
        let session = FakeAI.session { request, body in
            let isAnthropic = provider == .anthropic
            #expect(request.url?.lastPathComponent == (isAnthropic ? "messages" : "completions") && body["model"] as? String == "m")
            let format = (isAnthropic ? (body["output_config"] as? [String: Any])?["format"] : body["response_format"]) as? [String: Any]
            #expect(format?["type"] as? String == "json_schema")
            let messages = body["messages"] as? [[String: String]]
            #expect(messages?.last?["content"]?.contains("Lemon cake") == true && messages?.count == (isAnthropic ? 1 : 2))
            #expect((body["provider"] != nil) == (provider == .openRouter))
            return (200, FakeAI.reply(#"{"title":"Lemon cake","tags":["baking"]}"#, from: provider))
        }
        let draft = try await TitlesAndTags.write(.sample, with: AIClient(provider: provider, key: "secret", session: session), model: "m")
        #expect(draft == .init(title: "Lemon cake", tags: ["baking"]))
    }

    @Test(arguments: [
        (401, AIFailure.badKey), (403, .badKey), (402, .limit), (429, .limit), (404, .unusableModel), (400, .unusableModel), (500, .unreachable), (529, .unreachable),
    ])
    func saysWhatWentWrong(status: Int, failure: AIFailure) async {
        let client = AIClient(provider: .openAI, key: "secret", session: FakeAI.session { _, _ in (status, "{}") })
        await #expect(throws: failure) { try await TitlesAndTags.write(.sample, with: client, model: "m") }
    }

    /// Gemini answers a bad key with 400, and that can't be the model's fault when only its list was asked for.
    @Test func aListThatIsTurnedDownMeansABadKey() async {
        await #expect(throws: AIFailure.badKey) { try await AIClient(provider: .gemini, key: "x", session: FakeAI.session { _, _ in (400, "{}") }).models() }
        await #expect(throws: AIFailure.unreachable) { try await AIClient(provider: .ollama, session: FakeAI.session { _, _ in nil }).models() }
        await #expect(throws: AIFailure.unreachable) { try await AIClient(provider: .ollama, session: FakeAI.session { _, _ in (200, "<html>") }).models() }
        await #expect(throws: AIFailure.unreachable) { try await AIClient(provider: .ollama, session: FakeAI.session { _, _ in (404, "") }).models() }
    }

    @Test(arguments: [
        (AIProvider.anthropic, #"{"content":[],"stop_reason":"refusal"}"#), (.openAI, #"{"choices":[{"message":{"content":null,"refusal":"No"}}]}"#),
        (.openAI, #"{"choices":[]}"#), (.ollama, FakeAI.reply(#"{"title":"Cut sh"#, from: .ollama)), (.ollama, FakeAI.reply("Sure! Here you go", from: .ollama)),
    ])
    func anAnswerThatIsNoUseIsARefusal(provider: AIProvider, reply: String) async {
        let client = AIClient(provider: provider, session: FakeAI.session { _, _ in (200, reply) })
        await #expect(throws: AIFailure.refused) { try await TitlesAndTags.write(.sample, with: client, model: "m") }
    }
}

/// Uses the real Keychain, under a name of its own.
@MainActor
final class AIConnectionTests {
    let suite = "SomewhereTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let keys: AIKeys
    /// The keys that work.
    let good = OSAllocatedUnfairLock(initialState: ["good"])
    let isDown = OSAllocatedUnfairLock(initialState: false)
    let session: URLSession

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        keys = AIKeys(service: suite)
        session = FakeAI.session { [good, isDown] request, body in
            guard !isDown.withLock({ $0 }) else { return nil }
            let words = (body["messages"] as? [[String: String]])?.last?["content"] ?? ""
            if words.contains("Forbidden") { return (403, "{}") }
            let key = request.value(forHTTPHeaderField: "Authorization")?.replacing("Bearer ", with: "")
            guard request.url?.host() == "127.0.0.1" || good.withLock({ $0.contains(key ?? "") }) else { return (401, "{}") }
            if request.httpMethod == "GET" { return (200, #"{"data":[{"id":"small"},{"id":"broken"}]}"#) }
            return body["model"] as? String == "small" ? (200, FakeAI.reply(#"{"title":"T","tags":["t"]}"#, from: .openAI)) : (404, "{}")
        }
    }

    deinit {
        for provider in AIProvider.services { try? keys.set(nil, for: provider) }
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func connection() -> AIConnection { AIConnection(defaults: defaults, keys: keys, session: session) }

    private func connected(to provider: AIProvider = .openAI) async -> AIConnection {
        let connection = connection()
        connection.choose(provider)
        if provider.needsKey {
            connection.submit(key: "good")
            await connection.finishChecking()
        }
        await connection.finishChecking()
        connection.choose(model: "small")
        await connection.finishChecking()
        return connection
    }

    @Test func nothingIsChosenAtFirst() async {
        let connection = connection()
        connection.refresh()
        await connection.finishChecking()
        #expect(connection.provider == nil && !connection.canAsk && connection.problem == nil && !connection.isChecking)
        await #expect(throws: (any Error).self) { try await connection.titleAndTags(for: .sample) }
    }

    /// On a Mac that has it, Apple's writes without anything being set up, and only for what is saved from then on.
    @Test func applesIsUsedUntilAnotherIsChosen() async {
        var status = OnDeviceAI.Status.gettingReady
        func open() -> AIConnection { AIConnection(defaults: defaults, keys: keys, session: session, appleStatus: { status }) }
        let connection = open()
        #expect(connection.provider == .apple && !connection.canAsk && connection.problem == .gettingReady)
        #expect(abs(connection.start.timeIntervalSinceNow) < 5)
        status = .turnedOff
        #expect(connection.problem == .turnedOff)
        status = .ready
        connection.refresh()
        await connection.finishChecking()
        #expect(connection.canAsk && connection.problem == nil && connection.models.isEmpty)

        let start = connection.start
        #expect(open().canAsk && open().start == start)
        connection.choose(nil)
        await connection.finishChecking()
        #expect(!connection.canAsk && open().provider == nil, "None stays none")
        connection.choose(.apple)
        status = .unsupported
        #expect(open().provider == nil, "Settings from another Mac")
        defaults.removePersistentDomain(forName: suite)
        #expect(open().provider == nil && open().problem == nil)
    }

    @Test func aKeyIsKeptOnceItWorks() async throws {
        let connection = connection()
        connection.choose(.openAI)
        await connection.finishChecking()
        #expect(connection.problem == nil && !connection.hasKey, "No key yet isn't a problem")

        connection.submit(key: "bad")
        await connection.finishChecking()
        #expect(connection.problem == .badKey && !connection.hasKey && connection.refusals == 1)
        #expect(try keys.key(for: .openAI) == nil)

        connection.submit(key: "  good\n")
        await connection.finishChecking()
        #expect(connection.problem == nil && connection.hasKey && connection.models.map(\.id) == ["broken", "small"])
        #expect(try keys.key(for: .openAI) == "good" && !connection.canAsk, "No model yet")
        #expect(!defaults.dictionaryRepresentation().values.contains { "\($0)".contains("good") })
    }

    @Test func aModelIsUsedOnceItHasAnswered() async throws {
        let connection = await connected()
        #expect(connection.canAsk && connection.model == "small" && abs(connection.start.timeIntervalSinceNow) < 5)
        let start = connection.start
        connection.choose(model: "broken")
        await connection.finishChecking()
        #expect(connection.model == "small" && connection.problem == .unusableModel && connection.canAsk, "The one before stays")

        // The next launch reads it all back.
        let next = self.connection()
        #expect(next.canAsk && next.start == start && next.model == "small")
        #expect(try await next.titleAndTags(for: .sample).title == "T")
    }

    @Test func ollamaNeedsNoKey() async {
        let connection = await connected(to: .ollama)
        #expect(connection.canAsk && !connection.hasKey)
        connection.choose(nil)
        await connection.finishChecking()
        #expect(!connection.canAsk && connection.models.isEmpty && self.connection().provider == nil)
    }

    @Test func eachProviderKeepsItsOwnKey() async throws {
        let connection = await connected()
        connection.choose(.mistral)
        await connection.finishChecking()
        #expect(!connection.hasKey && !connection.canAsk && connection.models.isEmpty)
        connection.choose(.openAI)
        await connection.finishChecking()
        #expect(connection.hasKey && !connection.models.isEmpty && connection.model == nil)
        connection.removeKey()
        await connection.finishChecking()
        #expect(!connection.hasKey && connection.models.isEmpty)
        #expect(try keys.key(for: .openAI) == nil)
    }

    /// Choosing quickly must not leave the first one's models under the second.
    @Test func theLastChoiceWins() async {
        let connection = connection()
        connection.choose(.ollama)
        connection.choose(.openAI)
        await connection.finishChecking()
        #expect(connection.provider == .openAI && connection.models.isEmpty && !connection.isChecking)
    }

    @Test func aKeyNeverGoesToAnotherProvider() async throws {
        let connection = connection()
        connection.choose(.openAI)
        connection.submit(key: "good")
        // Before the answer is in.
        connection.choose(.mistral)
        await connection.finishChecking()
        try await Task.sleep(for: .milliseconds(200))
        #expect(connection.provider == .mistral && !connection.hasKey && connection.models.isEmpty)
        #expect(try keys.key(for: .mistral) == nil)
    }

    /// Settings looks again each time it opens, which must not end what is being tried.
    @Test func lookingAgainLeavesACheckAlone() async {
        let connection = connection()
        connection.choose(.ollama)
        await connection.finishChecking()
        connection.choose(model: "small")
        connection.refresh()
        await connection.finishChecking()
        #expect(connection.model == "small")
    }

    /// Or it would hold up all the others, and be sent over and over.
    @Test func aSaveTheServiceWontTakeIsNotTheServicesFault() async {
        let connection = await connected()
        await #expect(throws: AIFailure.refused) { try await connection.titleAndTags(for: ItemDescription(Item(type: .note, text: "Forbidden"))) }
        #expect(connection.canAsk && connection.problem == nil)
    }

    @Test func closingTheWindowIsNotAProblem() async {
        let connection = await connected()
        let asking = Task { try await connection.titleAndTags(for: .sample) }
        asking.cancel()
        _ = await asking.result
        #expect(connection.canAsk && connection.problem == nil)
    }

    @Test func itPausesWhenTheServiceIsDown() async throws {
        let connection = await connected()
        isDown.withLock { $0 = true }
        await #expect(throws: AIFailure.unreachable) { try await connection.titleAndTags(for: .sample) }
        #expect(!connection.canAsk && connection.problem == .unreachable && connection.model == "small")
        isDown.withLock { $0 = false }
        // Opening Settings checks it, and it goes on.
        connection.refresh()
        await connection.finishChecking()
        #expect(connection.canAsk && connection.problem == nil)
        good.withLock { $0 = [] }
        await #expect(throws: AIFailure.badKey) { try await connection.titleAndTags(for: .sample) }
    }
}

extension AIConnection {
    fileprivate func titleAndTags(for save: ItemDescription) async throws -> TitlesAndTags.Draft {
        try await ask { try await TitlesAndTags.write(save, with: $0, model: $1) }
    }
}
