import Foundation

/// A value as it is written to disk: its own fields plus a top-level `schemaVersion`.
///
/// The JSON is flat, `{"schemaVersion": 1, "id": "...", "title": "...", ...}`, so a
/// sidecar reads like the item itself.
struct Sidecar<Value: Codable & Sendable>: Codable, Sendable {
    var schemaVersion: Int
    var value: Value

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
    }

    init(schemaVersion: Int, value: Value) {
        self.schemaVersion = schemaVersion
        self.value = value
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        value = try Value(from: decoder)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try value.encode(to: encoder)
    }
}

/// The sidecar at `Items/<id>/item.json`.
typealias ItemSidecar = Sidecar<Item>
/// The file at `Spaces/<id>.json`.
typealias SpaceSidecar = Sidecar<Space>

/// Upgrades sidecar JSON written by an older version of Somewhere, one version at a time.
///
/// To change the schema: bump `currentVersion` and add a step keyed by the old
/// version that rewrites the JSON into the new shape. Steps work on the raw JSON
/// object, so they never depend on how the Swift types used to look.
struct SchemaMigrator: Sendable {
    typealias Step = @Sendable (inout [String: Any]) throws -> Void

    let currentVersion: Int
    /// `steps[n]` turns version `n` JSON into version `n + 1` JSON.
    let steps: [Int: Step]

    init(currentVersion: Int, steps: [Int: Step] = [:]) {
        self.currentVersion = currentVersion
        self.steps = steps
    }

    /// Version 2 added `isFavorite` and the optional `deletedAt`. Version 3 added the optional `note`,
    /// and version 4 the optional `summary`. An older Somewhere would drop them when rewriting the file.
    static let items = SchemaMigrator(currentVersion: 4, steps: [1: { $0["isFavorite"] = false }, 2: { _ in }, 3: { _ in }])
    /// Version 2 added `position`, and version 3 added `parentID`, `icon` and `colour`. All are
    /// optional, so older files need no rewriting.
    static let spaces = SchemaMigrator(currentVersion: 3, steps: [1: { _ in }, 2: { _ in }])

    /// Returns JSON at `currentVersion`. Throws for files from a newer Somewhere, so
    /// an older copy of the app never rewrites data it does not understand.
    func migrate(_ data: Data) throws -> Data {
        guard var json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LibraryError.malformedSidecar
        }
        guard let version = json["schemaVersion"] as? Int else {
            throw LibraryError.missingSchemaVersion
        }
        if version > currentVersion {
            throw LibraryError.newerSchemaVersion(found: version, supported: currentVersion)
        }
        if version == currentVersion {
            return data
        }
        for from in version..<currentVersion {
            guard let step = steps[from] else {
                throw LibraryError.missingMigration(from: from)
            }
            try step(&json)
        }
        json["schemaVersion"] = currentVersion
        return try JSONSerialization.data(withJSONObject: json)
    }
}

enum LibraryError: Error, Equatable {
    case itemNotFound(UUID)
    case itemAlreadyExists(UUID)
    case spaceNotFound(UUID)
    case malformedSidecar
    case missingSchemaVersion
    case newerSchemaVersion(found: Int, supported: Int)
    case missingMigration(from: Int)
    /// The id inside a sidecar doesn't match the file or folder it is stored under.
    case idMismatch(folder: UUID, sidecar: UUID)
}
