import Foundation
import Testing
@testable import Somewhere

struct OnDeviceAITests {
    private func capability(major: Int, appleSilicon: Bool) -> OnDeviceAI {
        OnDeviceAI(
            osVersion: OperatingSystemVersion(majorVersion: major, minorVersion: 0, patchVersion: 0),
            isAppleSilicon: appleSilicon
        )
    }

    @Test(arguments: [14, 15])
    func unsupportedBeforeMacOS26(major: Int) {
        #expect(!capability(major: major, appleSilicon: true).isSupported)
    }

    @Test(arguments: [26, 27])
    func supportedOnMacOS26AndLaterWithAppleSilicon(major: Int) {
        #expect(capability(major: major, appleSilicon: true).isSupported)
    }

    @Test func unsupportedOnIntel() {
        #expect(!capability(major: 26, appleSilicon: false).isSupported)
    }

    @Test func currentMacReportsItsOSVersion() {
        let current = OnDeviceAI.current
        #expect(current.osVersion.majorVersion == ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    }
}
