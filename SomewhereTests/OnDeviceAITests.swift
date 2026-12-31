import Foundation
import FoundationModels
import Testing
@testable import Somewhere

struct OnDeviceAITests {
    @available(macOS 26, *)
    @Test func saysWhatToDoAboutEachReasonItIsMissing() {
        #expect(OnDeviceAI.status(for: .available) == .ready)
        #expect(OnDeviceAI.status(for: .unavailable(.appleIntelligenceNotEnabled)) == .turnedOff)
        #expect(OnDeviceAI.status(for: .unavailable(.modelNotReady)) == .gettingReady)
        #expect(OnDeviceAI.status(for: .unavailable(.deviceNotEligible)) == .unsupported)
    }

    @available(macOS 26, *)
    @Test func tellsARefusalFromSomethingThatPasses() {
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "")
        for error in [LanguageModelSession.GenerationError.guardrailViolation(context), .unsupportedLanguageOrLocale(context), .exceededContextWindowSize(context)] {
            #expect(OnDeviceAI.isRefusal(error))
        }
        for error in [LanguageModelSession.GenerationError.rateLimited(context), .assetsUnavailable(context), .concurrentRequests(context)] {
            #expect(!OnDeviceAI.isRefusal(error))
        }
        #expect(!OnDeviceAI.isRefusal(CancellationError()))
    }

    /// The same questions go to every AI, so what they ask for has to fit Apple's too.
    @available(macOS 26, *)
    @Test func takesTheShapeOfEachAnswer() throws {
        for (schema, names) in [(TitlesAndTags.schema, ["title", "tags"]), (Summaries.schema, ["summary"])] {
            let written = try JSONSerialization.jsonObject(with: JSONEncoder().encode(OnDeviceAI.generationSchema(schema))) as? [String: Any]
            let properties = try #require(written?["properties"] as? [String: [String: Any]])
            #expect(Set(properties.keys) == Set(names) && written?["required"] as? [String] == names)
            for name in names {
                #expect(properties[name]?["type"] as? String == (name == "tags" ? "array" : "string"))
                #expect((properties[name]?["description"] as? String)?.isEmpty == false)
            }
        }
    }
}
