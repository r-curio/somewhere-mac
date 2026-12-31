import Foundation
import NaturalLanguage

/// Asks a provider's models for answers in a fixed shape.
struct AIClient: Sendable {
    struct Model: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
    }

    let provider: AIProvider
    var key: String?
    var session = AIClient.defaultSession

    /// Keeps nothing on disk. A model on this Mac may have to be loaded first, which takes a while.
    static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 120
        return URLSession(configuration: configuration)
    }()

    /// The models that can write, by name. Asking for them also checks the key.
    func models() async throws -> [Model] {
        // Apple's comes with the Mac.
        if provider == .apple { return [] }
        var query: [URLQueryItem] = []
        switch provider {
        case .openRouter:
            // Anyone may read its list, so the key is checked on its own.
            _ = try await data(for: request("key"))
            query = [URLQueryItem(name: "supported_parameters", value: "structured_outputs")]
        case .anthropic: query = [URLQueryItem(name: "limit", value: "1000")]
        case .apple, .gemini, .mistral, .ollama, .openAI: break
        }
        let list: ModelList
        do {
            list = try decode(try await data(for: request("models", query: query)))
        } catch AIFailure.unusableModel {
            // Nothing but the key can be wrong with this request. Gemini answers a bad one like this. Where there
            // is no key, something else is answering.
            throw provider.needsKey ? AIFailure.badKey : .unreachable
        }
        // Those Ollama runs on its own servers would break the promise that nothing leaves this Mac.
        let usable = list.data.filter { $0.canWrite && !(provider == .ollama && $0.id.hasSuffix("cloud")) }
        return Set(usable.map { Model(id: $0.id, name: $0.display_name ?? $0.id.replacing("models/", with: "")) })
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The others don't say, and most read any.
    func reads(_ language: NLLanguage) -> Bool { provider != .apple || OnDeviceAI.reads(language) }

    /// `schema` is the JSON schema of `Answer`.
    func answer<Answer: Decodable>(_ text: String, instructions: String, schema: [String: Any], model: String) async throws -> Answer {
        if provider == .apple { return try await decoded(OnDeviceAI.answer(text, instructions: instructions, schema: schema)) }
        var request = try request(provider == .anthropic ? "messages" : "chat/completions")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body(text, instructions: instructions, schema: schema, model: model))
        return try await decoded(words(in: data(for: request)))
    }

    private func decoded<Answer: Decodable>(_ words: String) throws -> Answer {
        // Cut short, or a model that doesn't keep to the shape. Asking again gives the same.
        guard let answer = try? JSONDecoder().decode(Answer.self, from: Data(words.utf8)) else { throw AIFailure.refused }
        return answer
    }

    private func body(_ text: String, instructions: String, schema: [String: Any], model: String) -> [String: Any] {
        let user = ["role": "user", "content": text]
        if provider == .anthropic {
            return [
                // Room for a model that thinks first.
                "model": model, "max_tokens": 8_000, "system": instructions, "messages": [user],
                "output_config": ["format": ["type": "json_schema", "schema": schema]],
            ]
        }
        var body: [String: Any] = [
            "model": model, "messages": [["role": "system", "content": instructions], user],
            "response_format": ["type": "json_schema", "json_schema": ["name": "answer", "strict": true, "schema": schema]],
        ]
        // Without this it may pass the request to a host that ignores the shape.
        if provider == .openRouter { body["provider"] = ["require_parameters": true] }
        return body
    }

    private func request(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard var url = provider.baseURL?.appending(path: path) else { throw AIFailure.unreachable }
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        if provider == .anthropic {
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        } else if let key {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func data(for request: URLRequest) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            try Task.checkCancellation()
            throw AIFailure.unreachable
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return data
        case 401, 403: throw AIFailure.badKey
        case 402, 429: throw AIFailure.limit
        case 400..<500: throw AIFailure.unusableModel
        default: throw AIFailure.unreachable
        }
    }

    /// What the model wrote.
    private func words(in data: Data) throws -> String {
        let words: String?
        if provider == .anthropic {
            let message: Message = try decode(data)
            words = message.stop_reason == "refusal" ? nil : message.content.last { $0.type == "text" }?.text
        } else {
            let completion: Completion = try decode(data)
            words = completion.choices.first?.message.content
        }
        guard let words, !words.isEmpty else { throw AIFailure.refused }
        return words
    }

    /// Something else is answering at this address.
    private func decode<Value: Decodable>(_ data: Data) throws -> Value {
        do { return try JSONDecoder().decode(Value.self, from: data) } catch { throw AIFailure.unreachable }
    }

    private struct ModelList: Decodable {
        struct Entry: Decodable {
            let id: String
            let display_name: String?

            /// The lists also have models for sound, pictures and search, and nothing that says so but the name.
            var canWrite: Bool {
                !["embed", "tts", "audio", "realtime", "image", "transcribe", "moderation", "whisper", "dall-e", "sora", "veo", "ocr"]
                    .contains(where: id.lowercased().contains)
            }
        }
        let data: [Entry]
    }

    private struct Message: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        let content: [Block]
        let stop_reason: String?
    }

    private struct Completion: Decodable {
        struct Choice: Decodable { let message: Message }
        /// `content` is missing when the model refuses.
        struct Message: Decodable { let content: String? }
        let choices: [Choice]
    }
}
