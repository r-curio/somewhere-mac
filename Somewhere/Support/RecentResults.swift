import Foundation
import os

/// What was last found in a few files, so that two kinds of background work on a new save don't both look at
/// its picture. A file that has changed since is looked at again, and one that failed is tried again.
final class RecentResults<Value: Sendable>: Sendable {
    private struct Key: Equatable {
        let path: String
        let stamp: FileStamp
    }

    private let limit: Int
    private let found = OSAllocatedUnfairLock(initialState: [(key: Key, value: Value)]())

    init(limit: Int = 32) { self.limit = limit }

    func value(for url: URL, make: (URL) throws -> Value) rethrows -> Value {
        guard let stamp = FileStamp(of: url) else { return try make(url) }
        let key = Key(path: url.path, stamp: stamp)
        if let known = found.withLock({ $0.first { $0.key == key }?.value }) { return known }
        let value = try make(url)
        found.withLock { $0 = [(key, value)] + $0.prefix(limit - 1) }
        return value
    }
}
