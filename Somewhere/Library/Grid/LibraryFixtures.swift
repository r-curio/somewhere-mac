#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Fills a library with made-up items of every type, for trying and testing large grids.
/// Debug builds only.
enum LibraryFixtures {
    enum FixtureError: Error {
        case couldNotWriteImage
    }

    private static let colours: [UInt32] = [
        0x1F2023, 0xA4502C, 0xE5E7E1, 0x8E8576, 0x2B3142, 0xC7B79A, 0x5F6B5E, 0xE8DFD0, 0x3B3A36, 0xD9D5CE,
    ]
    private static let shapes: [(Int, Int)] = [(4, 3), (3, 4), (1, 1), (16, 9), (9, 16), (2, 3), (3, 2)]
    private static let tags = [
        "typography", "poster", "colour", "grid", "onboarding", "empty state", "layout", "serif", "motion",
    ]
    private static let words = [
        "Constraints are a gift.",
        "Good software is opinionated. It makes the common thing easy and the rare thing possible.",
        "An empty Unsorted should feel like a clean desk. One line, no illustration.",
        "Try a weekly digest of saves that couldn't be placed",
        "Users rarely read onboarding. They skim for the one button that gets them back to work, then leave.",
    ]

    /// Writes `count` items, a few Spaces, and small solid thumbnails for the picture items.
    /// Sidecars are written directly, with fixed dates, so this stays fast for thousands of items.
    static func generate(count: Int, in store: LibraryStore) throws {
        let spaces = try ["UI inspo", "Quotes", "Ideas", "Reading"].map { try store.createSpace(named: $0) }
        try dress(spaces, in: store)
        let start = Date(timeIntervalSince1970: 1_765_000_000)

        for index in 0..<count {
            let type = ItemType.allCases[index % ItemType.allCases.count]
            let colour = colours[index % colours.count]
            var item = Item(
                type: type,
                title: "Fixture \(index + 1)",
                tags: index % 2 == 0 ? Array(Set([tags[index / 2 % tags.count], tags[index / 6 % tags.count]])).sorted() : [],
                spaceIDs: index % 3 == 0 ? [spaces[index % spaces.count].id] : [],
                inInbox: index % 4 == 0,
                isFavorite: index % 9 == 1,
                palette: [String(format: "#%06X", colour)],
                createdAt: start.addingTimeInterval(TimeInterval(index * 60))
            )
            switch type {
            case .quote, .note:
                item.text = words[index % words.count]
            case .link:
                item.title = words[index % words.count]
                item.source.url = URL(string: "https://example.com/\(index)")
            default:
                break
            }
            try store.writeFixture(item)
            if type.isVisual || (type == .link && index % 2 == 0) {
                let shape = shapes[index % shapes.count]
                try writeJPEG(width: shape.0 * 16, height: shape.1 * 16, colour: colour, to: store.thumbnailURL(for: item.id))
            }
        }
    }

    /// Icons and colours for the Spaces, and some Spaces inside them.
    private static func dress(_ spaces: [Space], in store: LibraryStore) throws {
        let looks: [(String, SpaceColour)] = [("palette-fill", .orange), ("quote-left-fill", .purple), ("bulb-fill", .green), ("book-6-fill", .blue)]
        for (space, look) in zip(spaces, looks) {
            try store.editSpace(space.id) { ($0.icon, $0.colour) = (look.0, look.1.rawValue) }
        }
        let inside: [(String, Int, String)] = [
            ("Typography", 0, "font-size-fill"), ("Empty states", 0, "empty-box-fill"), ("Somewhere", 2, "sparkles-2-fill"), ("Side projects", 2, "hammer-fill"),
        ]
        for (name, parent, icon) in inside {
            let space = try store.createSpace(named: name)
            try store.moveSpace(id: space.id, into: spaces[parent].id, to: .max)
            try store.editSpace(space.id) { ($0.icon, $0.colour) = (icon, looks[parent].1.rawValue) }
        }
    }

    private static func writeJPEG(width: Int, height: Int, colour: UInt32, to url: URL) throws {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw FixtureError.couldNotWriteImage }
        context.setFillColor(
            red: CGFloat((colour >> 16) & 0xFF) / 255, green: CGFloat((colour >> 8) & 0xFF) / 255,
            blue: CGFloat(colour & 0xFF) / 255, alpha: 1
        )
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard
            let image = context.makeImage(),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw FixtureError.couldNotWriteImage }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.couldNotWriteImage }
    }
}

extension LibraryStore {
    /// Writes a sidecar for a fixture item without copying an original.
    fileprivate func writeFixture(_ item: Item) throws {
        try FileManager.default.createDirectory(at: folderURL(for: item.id), withIntermediateDirectories: true)
        let data = try Self.encoder.encode(ItemSidecar(schemaVersion: itemMigrator.currentVersion, value: item))
        try data.write(to: sidecarURL(for: item.id), options: .atomic)
    }
}
#endif
