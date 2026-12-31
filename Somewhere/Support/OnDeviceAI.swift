import AppKit
import FoundationModels
import NaturalLanguage

/// Apple's language model, which runs on this Mac and sends nothing away.
///
/// It needs macOS 26 or later on Apple Silicon, with Apple Intelligence turned on. Somewhere itself runs on
/// macOS 14, so this is checked at runtime.
enum OnDeviceAI {
    enum Status: Sendable {
        /// This Mac can never run it.
        case unsupported
        /// Apple Intelligence is off in System Settings.
        case turnedOff
        /// The model is still on its way, or Siri isn't set to the Mac's language.
        case gettingReady
        case ready
    }

    static func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!)
    }

    /// A view that reads this is drawn again when it changes.
    static var status: Status {
        guard #available(macOS 26, *) else { return .unsupported }
        return status(for: SystemLanguageModel.default.availability)
    }

    @available(macOS 26, *)
    static func status(for availability: SystemLanguageModel.Availability) -> Status {
        switch availability {
        case .available: .ready
        case .unavailable(.appleIntelligenceNotEnabled): .turnedOff
        case .unavailable(.modelNotReady): .gettingReady
        case .unavailable: .unsupported
        }
    }

    static func reads(_ language: NLLanguage) -> Bool {
        guard #available(macOS 26, *) else { return false }
        return SystemLanguageModel.default.supportsLocale(Locale(identifier: language.rawValue))
    }

    /// `schema` is the JSON schema of the answer, which comes back as JSON.
    static func answer(_ text: String, instructions: String, schema: [String: Any]) async throws -> String {
        guard #available(macOS 26, *) else { throw AIFailure.unusableModel }
        // A session each, so one save says nothing about the next.
        let session = LanguageModelSession(instructions: instructions)
        do {
            return try await session.respond(to: text, schema: generationSchema(schema)).content.jsonString
        } catch {
            try Task.checkCancellation()
            throw isRefusal(error) ? AIFailure.refused : .unreachable
        }
    }

    /// Without an end to a list a small model can go on until it runs out of room.
    private static let maxListed = 10

    /// The same shape in Apple's terms: an object of texts and lists of texts.
    @available(macOS 26, *)
    static func generationSchema(_ schema: [String: Any]) throws -> GenerationSchema {
        let properties = schema["properties"] as? [String: [String: Any]] ?? [:]
        let text = DynamicGenerationSchema(type: String.self)
        // It writes them in this order, and a dictionary has none.
        let names = schema["required"] as? [String] ?? []
        return try GenerationSchema(root: DynamicGenerationSchema(name: "answer", properties: names.map { name in
            let property = properties[name] ?? [:]
            return .init(
                name: name, description: property["description"] as? String,
                schema: property["type"] as? String == "array" ? DynamicGenerationSchema(arrayOf: text, maximumElements: maxListed) : text
            )
        }), dependencies: [])
    }

    /// Asking again gives the same, as with a language it can't read. Anything else, such as a model that is busy
    /// or being replaced, passes.
    @available(macOS 26, *)
    static func isRefusal(_ error: any Error) -> Bool {
        #if compiler(>=6.4)
        // What an app built with the macOS 27 SDK gets on macOS 27.
        if #available(macOS 27, *), let error = error as? LanguageModelError {
            return switch error {
            case .guardrailViolation, .refusal, .unsupportedLanguageOrLocale, .contextSizeExceeded: true
            default: false
            }
        }
        #endif
        return switch error as? LanguageModelSession.GenerationError {
        case .guardrailViolation, .refusal, .unsupportedLanguageOrLocale, .exceededContextWindowSize: true
        default: false
        }
    }
}
