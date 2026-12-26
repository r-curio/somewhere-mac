import Foundation
import os

/// The items a store has read, so reading the library again only opens the sidecars that changed.
/// One is used only while its sidecar has the same stamp, whoever wrote it.
final class ItemCache: Sendable {
    struct Entry: Sendable {
        var stamp: FileStamp
        var item: Item
    }

    private let entries = OSAllocatedUnfairLock(initialState: [UUID: Entry]())

    var current: [UUID: Entry] { entries.withLock { $0 } }

    /// Takes the place of everything before, so items that have gone don't stay in memory.
    func replace(with entries: [UUID: Entry]) {
        self.entries.withLock { $0 = entries }
    }
}
