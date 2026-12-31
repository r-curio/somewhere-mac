import Foundation

/// Where the AI that writes runs: Apple's model or Ollama on this Mac, or a service the user has a key for.
enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case apple, anthropic, gemini, mistral, ollama, openAI, openRouter

    var id: Self { self }

    var name: String {
        switch self {
        case .apple: "Apple Intelligence"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        case .mistral: "Mistral"
        case .ollama: "Ollama"
        case .openAI: "OpenAI"
        case .openRouter: "OpenRouter"
        }
    }

    /// Those asked over the network, which includes Ollama.
    static let services = allCases.filter { $0 != .apple }

    var isOnThisMac: Bool { self == .apple || self == .ollama }
    var needsKey: Bool { !isOnThisMac }

    /// All but Anthropic answer to OpenAI's requests below this address. Apple's model has none.
    var baseURL: URL? {
        switch self {
        case .apple: nil
        case .anthropic: URL(string: "https://api.anthropic.com/v1/")
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/")
        case .mistral: URL(string: "https://api.mistral.ai/v1/")
        case .ollama: URL(string: "http://127.0.0.1:11434/v1/")
        case .openAI: URL(string: "https://api.openai.com/v1/")
        case .openRouter: URL(string: "https://openrouter.ai/api/v1/")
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
    /// Apple Intelligence is off in System Settings.
    case turnedOff
    /// Apple's model is still on its way.
    case gettingReady
    /// It is locked, or the user said no.
    case keychain
    /// It won't answer this one save, however often it is asked.
    case refused
}
