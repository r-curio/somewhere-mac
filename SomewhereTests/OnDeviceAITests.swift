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
}
