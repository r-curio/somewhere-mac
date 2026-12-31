import Foundation

/// Vision holds its thread for as long as it takes, so it gets one of its own.
enum VisionWork {
    private static let queue = DispatchQueue(label: "com.rcurio.Nen.Vision", qos: .utility)

    static func run<Result: Sendable>(_ work: @escaping @Sendable () throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: .init { try autoreleasepool(invoking: work) }) }
        }
    }
}
