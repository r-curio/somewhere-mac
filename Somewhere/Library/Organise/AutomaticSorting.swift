import Foundation

/// Files new saves that a Space is suggested for with hardly any doubt. The rest stay in Unsorted with
/// their suggestion. Off until it is turned on, and then only for what is saved from that moment on.
/// A save it isn't sure of yet may still follow, once more is filed or its picture has been read.
enum AutomaticSorting {
    /// "Sort automatically" in Settings: when it was turned on, in seconds, or 0 while it is off. One
    /// number, so there is never a switch that is on without a start.
    static let settingKey = "SortsSavesSince"

    /// How sure it has to be, on the scale of `SpaceSuggestions.threshold`. On a real library it filed a
    /// third of the tagged saves, all where they belonged, and one in nine of the same saves without tags,
    /// 97 in 100 of those where they belonged. With the right Space missing, it still filed 9 in 100.
    /// Before a picture has been read it files fewer, and those are as often right, so nothing has to wait.
    static let threshold = 0.7

    static func start(in defaults: UserDefaults) -> Date? {
        let seconds = defaults.double(forKey: settingKey)
        return seconds > 0 ? Date(timeIntervalSinceReferenceDate: seconds) : nil
    }
}

extension Item {
    /// AI filed it, and the user has left it at that.
    var isSortedByAI: Bool { ai.sortedInto.map { spaceIDs == [$0] } ?? false }

    /// Into a Space by hand, as well as any it is already in. That sorts it, and makes it the user's own even
    /// where AI had filed it.
    mutating func file(in space: UUID) {
        if !spaceIDs.contains(space) { spaceIDs.append(space) }
        inInbox = false
        ai.sortedInto = nil
    }

    /// Out of a Space. Where only AI had filed it, that undoes the filing, so it goes back to Unsorted.
    mutating func leave(_ space: UUID) {
        if isSortedByAI, ai.sortedInto == space { inInbox = true }
        spaceIDs.removeAll { $0 == space }
    }
}
