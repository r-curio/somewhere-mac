import CoreGraphics
import Testing
@testable import Somewhere

struct ColourTests {
    @Test func readsHexCodesAsPeoplePasteThem() {
        for text in ["#F2A03D", "f2a03d", "  #f2A03d\n"] {
            #expect(HexColour.parse(text) == "#F2A03D")
        }
        #expect(HexColour.parse("#fa3") == "#FFAA33")
        for text in ["", "#", "#F2A0", "orange", "##F2A03D", "#F2A03D80", "F2 A03D"] {
            #expect(HexColour.parse(text) == nil, "\(text)")
        }
    }

    /// A grey page with a small orange mark: both colours, exactly, and nothing made up in between.
    @Test func findsTheMainColourAndASmallAccent() throws {
        let context = try #require(CGContext(
            data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0x8A / 255, green: 0x8A / 255, blue: 0x8A / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(red: 0xF2 / 255, green: 0xA0 / 255, blue: 0x3D / 255, alpha: 1)
        context.fill(CGRect(x: 10, y: 10, width: 20, height: 20))

        let image = try #require(context.makeImage())
        #expect(PaletteExtractor.palette(from: image) == ["#8A8A8A", "#F2A03D"])
    }

    @Test func ranksByClosenessThenProminence() {
        let items = [
            Item(type: .image, title: "amber", palette: ["#FFB833"]),
            Item(type: .image, title: "speck", palette: ["#FFFFFF", "#1E1E1E", "#2B3142", "#F2A03D"]),
            Item(type: .image, title: "brown", palette: ["#7A4A21"]),
            Item(type: .image, title: "red", palette: ["#D62828"]),
            Item(type: .image, title: "grey", palette: ["#A0A0A0"]),
            Item(type: .image, title: "poster", palette: ["#F2A03D", "#1E1E1E"]),
            Item(type: .image, title: "poster too", palette: ["#F2A03D", "#1E1E1E"]),
            Item(type: .note, title: "note"),
        ]
        #expect(ColourSearch.rank(items, by: "f2a03d").map(\.title) == ["poster", "poster too", "speck", "amber"])
        #expect(ColourSearch.rank(items, by: "orange") == [])
    }
}
