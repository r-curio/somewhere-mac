import CoreGraphics
import Foundation
import ImageIO

/// Finds a picture's main colours. Nothing is random, so the same picture always gives the same palette.
enum PaletteExtractor {
    /// Longest side the picture is shrunk to first. Plenty for colour, and it smooths out grain.
    private static let sampleSize = 160
    /// Groups found before similar ones are merged. More than a palette holds, so a small accent
    /// gets a group of its own instead of tinting a bigger one.
    private static let groupCount = 24
    /// Groups closer than this are shades of one colour.
    private static let mergeDistance = 0.125
    /// Anything covering less of the picture than this is noise, or the blur along an edge.
    private static let minimumShare = 0.01

    /// Up to `maxColours` colours as `#RRGGBB`, the one covering the most area first.
    static func palette(from image: CGImage, maxColours: Int = 6) -> [String] {
        guard maxColours > 0, let shades = shades(in: image) else { return [] }
        let groups = merged(clustered(shades))
        return chosen(from: groups, count: maxColours).map(\.mainColour.hex)
    }

    /// The palette of an image file. Empty when it can't be read as an image.
    static func palette(fromImageAt url: URL) -> [String] {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: sampleSize * 2,
        ]
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            return []
        }
        return palette(from: image)
    }

    // MARK: - Reading pixels

    /// Pixels of nearly the same colour, averaged.
    private struct Shade {
        var colour: LabColour
        /// How much of the picture it covers, 0 to 1.
        var share: Double
    }

    /// Draws the picture small, in sRGB and onto white. That one step takes care of wide-gamut,
    /// CMYK, greyscale and transparent pictures, and matches how thumbnails are flattened.
    private static func shades(in image: CGImage) -> [Shade]? {
        let scale = min(1, Double(sampleSize) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(rect)
        context.interpolationQuality = .medium
        context.draw(image, in: rect)
        guard let data = context.data else { return nil }
        let pixels = data.assumingMemoryBound(to: UInt8.self)

        // One bin per 5-bit colour, in a plain array: a dictionary's order changes from run to run.
        var bins = [(count: Int, red: Int, green: Int, blue: Int)](repeating: (0, 0, 0, 0), count: 1 << 15)
        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            let red = Int(pixels[offset]), green = Int(pixels[offset + 1]), blue = Int(pixels[offset + 2])
            let bin = (red >> 3) << 10 | (green >> 3) << 5 | blue >> 3
            bins[bin].count += 1
            bins[bin].red += red
            bins[bin].green += green
            bins[bin].blue += blue
        }
        let total = Double(width * height)
        return bins.filter { $0.count > 0 }.map { bin in
            let scale = 1 / (Double(bin.count) * 255)
            return Shade(
                colour: LabColour(
                    red: Double(bin.red) * scale, green: Double(bin.green) * scale, blue: Double(bin.blue) * scale
                ),
                share: Double(bin.count) / total
            )
        }
    }

    // MARK: - Grouping

    private struct Group {
        var shades: [Shade]
        var share: Double
        var centre: LabColour

        init(_ shades: [Shade]) {
            self.shades = shades
            self.share = shades.reduce(0) { $0 + $1.share }
            self.centre = PaletteExtractor.average(shades)
        }

        /// The colour the eye picks out: the group's commonest shade and its close neighbours.
        /// The average of the whole group is muddier than anything in the picture.
        var mainColour: LabColour {
            let peak = shades.max { $0.share < $1.share }!.colour
            return PaletteExtractor.average(shades.filter { $0.colour.distance(to: peak) < 0.05 })
        }
    }

    private static func average(_ shades: [Shade]) -> LabColour {
        var total = 0.0, lightness = 0.0, a = 0.0, b = 0.0
        for shade in shades {
            total += shade.share
            lightness += shade.colour.lightness * shade.share
            a += shade.colour.a * shade.share
            b += shade.colour.b * shade.share
        }
        return LabColour(lightness: lightness / total, a: a / total, b: b / total)
    }

    /// K-means, started from the commonest shade and then whichever is big and far from those already picked.
    private static func clustered(_ shades: [Shade]) -> [Group] {
        guard let first = shades.max(by: { $0.share < $1.share }) else { return [] }
        var centres = [first.colour]
        var nearest = shades.map { $0.colour.squaredDistance(to: first.colour) }
        while centres.count < min(groupCount, shades.count) {
            let next = shades.indices.max { nearest[$0] * shades[$0].share < nearest[$1] * shades[$1].share }!
            guard nearest[next] > 0 else { break }
            centres.append(shades[next].colour)
            for index in shades.indices {
                nearest[index] = min(nearest[index], shades[index].colour.squaredDistance(to: shades[next].colour))
            }
        }

        var groups: [Group] = []
        for _ in 0..<10 {
            var members = [[Shade]](repeating: [], count: centres.count)
            for shade in shades {
                var best = 0
                var bestDistance = Double.infinity
                for (index, centre) in centres.enumerated() {
                    let distance = shade.colour.squaredDistance(to: centre)
                    if distance < bestDistance { (best, bestDistance) = (index, distance) }
                }
                members[best].append(shade)
            }
            groups = members.filter { !$0.isEmpty }.map(Group.init)
            let moved = groups.map(\.centre)
            if moved == centres { break }
            centres = moved
        }
        return groups
    }

    /// Joins the two closest groups until every pair left is clearly different.
    private static func merged(_ groups: [Group]) -> [Group] {
        var groups = groups
        while true {
            var closest: (first: Int, second: Int, distance: Double)?
            for first in groups.indices {
                for second in groups.indices where second > first {
                    let distance = groups[first].centre.distance(to: groups[second].centre)
                    if distance < closest?.distance ?? mergeDistance { closest = (first, second, distance) }
                }
            }
            guard let closest else { return groups }
            groups[closest.first] = Group(groups[closest.first].shades + groups[closest.second].shades)
            groups.remove(at: closest.second)
        }
    }

    /// Picks the biggest group, then whichever adds most: large, or unlike what is already there.
    /// That is how a small orange mark on a grey page gets in ahead of a fourth grey.
    private static func chosen(from groups: [Group], count: Int) -> [Group] {
        var left = groups.filter { $0.share >= minimumShare }
        // A picture of nothing but specks still has a main colour.
        if left.isEmpty { left = groups }
        var picked: [Group] = []
        while picked.count < count, !left.isEmpty {
            let scores = left.map { group in
                let difference = picked.map { $0.centre.distance(to: group.centre) }.min() ?? 1
                return cbrt(group.share) * (picked.isEmpty ? 1 : difference)
            }
            let best = scores.indices.max { scores[$0] < scores[$1] }!
            picked.append(left.remove(at: best))
        }
        return picked.sorted { $0.share > $1.share }
    }
}
