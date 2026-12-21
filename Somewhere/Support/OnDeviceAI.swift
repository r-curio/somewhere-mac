import Foundation

/// Whether this Mac can run Somewhere's on-device AI.
///
/// Apple Foundation Models need macOS 26 or later on Apple Silicon. Somewhere itself
/// runs on macOS 14, so every AI feature checks this at runtime and hides when
/// it is unsupported (unless the user adds their own provider key).
struct OnDeviceAI: Sendable {
    static let minimumMajorOSVersion = 26

    var osVersion: OperatingSystemVersion
    var isAppleSilicon: Bool

    var isSupported: Bool {
        isAppleSilicon && osVersion.majorVersion >= Self.minimumMajorOSVersion
    }

    static var current: OnDeviceAI {
        OnDeviceAI(
            osVersion: ProcessInfo.processInfo.operatingSystemVersion,
            isAppleSilicon: hardwareIsAppleSilicon()
        )
    }

    /// True on Apple Silicon hardware, including when running under Rosetta.
    private static func hardwareIsAppleSilicon() -> Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 else {
            return false
        }
        return value == 1
    }
}
