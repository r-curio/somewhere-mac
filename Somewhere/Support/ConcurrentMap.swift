import Foundation
import os

extension Array where Element: Sendable {
    /// `map` on every core, in the same order. For work that takes long enough per element to be worth
    /// it, such as reading a file. Blocks until it is done, so never call it on the main thread.
    func concurrentMap<Result: Sendable>(_ transform: @Sendable (Element) -> Result) -> [Result] {
        let size = 64
        guard count > size else { return map(transform) }
        let total = count
        let parts = OSAllocatedUnfairLock(initialState: [[Result]](repeating: [], count: (total + size - 1) / size))
        DispatchQueue.concurrentPerform(iterations: (total + size - 1) / size) { part in
            autoreleasepool {
                let start = part * size
                let done: [Result] = self[start..<Swift.min(start + size, total)].map(transform)
                parts.withLock { $0[part] = done }
            }
        }
        return parts.withLock { $0 }.flatMap { $0 }
    }
}
