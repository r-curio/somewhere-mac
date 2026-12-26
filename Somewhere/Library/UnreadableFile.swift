import Foundation

/// A save or Space left out of the library because its file can't be read. The file is only
/// reported, never changed or removed.
struct UnreadableFile: Hashable, Sendable {
    enum Kind: Sendable { case save, space }

    let kind: Kind
    let url: URL
    /// Written by a newer Somewhere, so nothing is wrong with it.
    let isFromNewerVersion: Bool

    init(kind: Kind, url: URL, isFromNewerVersion: Bool = false) {
        self.kind = kind
        self.url = url
        self.isFromNewerVersion = isFromNewerVersion
    }

    /// `nil` when the file has gone since the folder was listed, as nothing is wrong then.
    init?(_ kind: Kind, at url: URL, after error: any Error) {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let isNewer = if case LibraryError.newerSchemaVersion = error { true } else { false }
        self.init(kind: kind, url: url, isFromNewerVersion: isNewer)
    }

    /// What to tell the user, one line for damaged files and one for newer ones.
    static func messages(for files: [UnreadableFile]) -> [String] {
        let damaged = files.filter { !$0.isFromNewerVersion }
        let newer = files.filter(\.isFromNewerVersion)
        return [
            damaged.isEmpty ? nil : String(localized: "Couldn’t read \(count(damaged))"),
            newer.isEmpty ? nil : String(localized: "Update Somewhere to see \(count(newer))"),
        ].compactMap { $0 }
    }

    private static func count(_ files: [UnreadableFile]) -> String {
        let saves = files.count { $0.kind == .save }
        let spaces = files.count - saves
        let savesText = saves == 1 ? String(localized: "1 save") : String(localized: "\(saves) saves")
        let spacesText = spaces == 1 ? String(localized: "1 Space") : String(localized: "\(spaces) Spaces")
        if saves == 0 { return spacesText }
        if spaces == 0 { return savesText }
        return String(localized: "\(savesText) and \(spacesText)")
    }
}
