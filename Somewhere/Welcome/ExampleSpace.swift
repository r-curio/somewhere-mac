import Foundation

/// A Space with the saves of the empty library's pile in it, for trying Somewhere before saving
/// anything. They are ordinary saves, to edit or delete like any other.
enum ExampleSpace {
    /// The pictures are listed in `design/empty-states/pictures`.
    private static let museum = URL(string: "https://clevelandart.org/art/")!

    @MainActor static func add(to store: LibraryStore) async throws -> Space {
        let saves = examples
        let name = String(localized: "Examples", comment: "The Space the example saves are in")
        return try await Task.detached(priority: .userInitiated) {
            let space = try store.createSpace(named: name)
            let now = Date.now
            for (index, save) in saves.enumerated() {
                var item = save.item
                item.spaceIDs = [space.id]
                item.inInbox = false
                // A second apart, so they stay in this order.
                item.createdAt = now.addingTimeInterval(-Double(index)).wholeSeconds
                item.modifiedAt = item.createdAt
                try await store.create(item, original: save.picture)
            }
            return space
        }.value
    }

    private struct Example: Sendable {
        let item: Item
        var picture: URL?
    }

    @MainActor private static var examples: [Example] {
        let pile = SavePile.standard
        func tag(_ name: String.LocalizationValue) -> String { String(localized: name, comment: "A tag on an example save") }
        func picture(_ name: SavePile.Name, _ title: String, _ number: String, tags: [String]) -> Example {
            let source = ItemSource(url: museum.appending(path: number))
            return Example(item: Item(type: .image, title: title, tags: tags, source: source), picture: pile[name].picture?.url)
        }
        func words(_ name: SavePile.Name, tags: [String]) -> Example {
            let item = pile[name].item
            return Example(item: Item(type: item.type, title: item.title, text: item.text, tags: tags, palette: item.palette))
        }
        let poster = tag("poster"), type = tag("type"), blue = tag("blue"), print = tag("print"), motion = tag("motion")
        return [
            picture(.poster, "May Milton", "1952.10", tags: [poster, type]),
            words(.quote, tags: []),
            picture(.print, "Scolopendrium Vulgare", "1995.26", tags: [blue, print]),
            words(.colour, tags: []),
            picture(.film, "“Dread” Trotting", "1978.97", tags: [motion]),
            words(.highlight, tags: [type]),
            picture(.view, "South Wind, Clear Sky", "1930.189", tags: [blue, print]),
            words(.note, tags: []),
        ]
    }
}
