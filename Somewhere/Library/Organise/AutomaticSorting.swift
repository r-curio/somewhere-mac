import Foundation

/// Files new saves that a Space is suggested for with hardly any doubt. The rest stay in Unsorted with
/// their suggestion. Off until it is turned on, and then only for what is saved from that moment on.
enum AutomaticSorting {
    /// "Sort automatically" in Settings: when the saves that are still new to it start, in seconds, or 0
    /// while it is off. One number, so there is never a switch that is on without a start.
    static let settingKey = "SortsSavesSince"

    /// How sure it has to be, on the scale of `SpaceSuggestions.threshold`. On a real library it filed a
    /// third of the tagged saves, all where they belonged, and one in nine of the same saves without tags,
    /// 97 in 100 of those where they belonged. With the right Space missing, it still filed 9 in 100.
    static let threshold = 0.7

    /// A picture that still can't be read by then is judged without it.
    private static let longestWait: TimeInterval = 24 * 60 * 60

    static func start(in defaults: UserDefaults) -> Date? {
        let seconds = defaults.double(forKey: settingKey)
        return seconds > 0 ? Date(timeIntervalSinceReferenceDate: seconds) : nil
    }

    /// Whether all that can be known about a new save is known. Each is judged once, so not before its
    /// picture has been looked at and read.
    static func isReady(_ item: Item, hasLook: Bool, readsText: Bool, now: Date = .now) -> Bool {
        let waitsForLook = !hasLook && LookBackfill.isPicture(item)
        let waitsForText = readsText && item.ai.ocrText == nil && TextBackfill.isRead(item)
        return !waitsForLook && !waitsForText || now.timeIntervalSince(item.createdAt) > longestWait
    }
}

extension Item {
    /// AI filed it, and the user has left it at that. Not once they put it in another Space as well.
    var isSortedByAI: Bool { ai.sortedInto.map { spaceIDs == [$0] } ?? false }

    /// Out of a Space. Where only AI had filed it, that undoes the filing, so it goes back to Unsorted.
    mutating func leave(_ space: UUID) {
        if isSortedByAI, spaceIDs == [space] { inInbox = true }
        spaceIDs.removeAll { $0 == space }
    }
}
