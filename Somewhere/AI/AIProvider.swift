import Foundation

/// Where the user's own AI runs: a service they have a key for, or Ollama on this Mac.
enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case anthropic, gemini, mistral, ollama, openAI, openRouter

    var id: Self { self }

    var name: String {
        switch self {
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        case .mistral: "Mistral"
        case .ollama: "Ollama"
        case .openAI: "OpenAI"
        case .openRouter: "OpenRouter"
        }
    }

    var isOnThisMac: Bool { self == .ollama }
    var needsKey: Bool { !isOnThisMac }

    /// All but Anthropic answer to OpenAI's requests below this address.
    var baseURL: URL {
        switch self {
        case .anthropic: URL(string: "https://api.anthropic.com/v1/")!
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/")!
        case .mistral: URL(string: "https://api.mistral.ai/v1/")!
        case .ollama: URL(string: "http://127.0.0.1:11434/v1/")!
        case .openAI: URL(string: "https://api.openai.com/v1/")!
        case .openRouter: URL(string: "https://openrouter.ai/api/v1/")!
        }
    }
}

enum AIFailure: Error, Equatable {
    case badKey
    /// Out of credit, or asked too often.
    case limit
    /// The model is gone, or can't answer in the shape asked for.
    case unusableModel
    case unreachable
    /// It is locked, or the user said no.
    case keychain
    /// It won't answer this one save, however often it is asked.
    case refused
}
