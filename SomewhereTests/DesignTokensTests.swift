import AppKit
import Foundation
import Testing
@testable import Somewhere

struct DesignTokensTests {
    /// The palette must match the Paper file "Nen · Midnight".
    @Test(arguments: [
        (SomewherePalette.bg, 0xFFFFFF),
        (SomewherePalette.surface, 0xF5F0E6),
        (SomewherePalette.sheet, 0xFCFBF7),
        (SomewherePalette.border, 0xE6E6E6),
        (SomewherePalette.borderStrong, 0xDADADA),
        (SomewherePalette.text, 0x161616),
        (SomewherePalette.textMuted, 0x566377),
        (SomewherePalette.textSubtle, 0xA3A3A3),
        (SomewherePalette.brand, 0x12233C),
        (SomewherePalette.onDark, 0xFFFFFF),
        (SomewherePalette.accent, 0xD8402A),
    ] as [(ColorToken, UInt32)])
    func paletteMatchesPaper(token: ColorToken, hex: UInt32) {
        #expect(token.value == hex)
    }

    @Test func colorsResolveToTheirTokenValue() {
        for token in SomewherePalette.all {
            #expect(srgb(token.nsColor) == token.value, "\(token.name)")
        }
    }

    @Test func spacingScaleMatchesPaper() {
        let scale = [SomewhereSpacing.s1, SomewhereSpacing.s2, SomewhereSpacing.s3, SomewhereSpacing.s4, SomewhereSpacing.s5, SomewhereSpacing.s6, SomewhereSpacing.s7, SomewhereSpacing.s8, SomewhereSpacing.s9]
        #expect(scale == [4, 8, 12, 16, 24, 32, 48, 56, 80])
    }

    @Test func radiiMatchPaper() {
        #expect(SomewhereRadius.sm == 6)
        #expect(SomewhereRadius.md == 10)
        #expect(SomewhereRadius.lg == 12)
    }

    @Test func controlHeights() {
        #expect(SomewhereControlSize.regular.height == 36)
        #expect(SomewhereControlSize.small.height == 28)
    }

    @Test func bundledFontsRegisterAndResolve() {
        #expect(SomewhereFonts.register().isEmpty)
        for weight in SomewhereFontWeight.allCases {
            let font = NSFont(name: SomewhereFonts.postScriptName(weight: weight), size: SomewhereTextSize.sm)
            #expect(font?.familyName == SomewhereFonts.sansFamily)
        }
        let display = NSFont(name: SomewhereFonts.displayPostScriptName, size: SomewhereTextSize.display)
        #expect(display?.familyName == SomewhereFonts.displayFamily)
    }

    @Test func textStylesUseTheRightFamilies() {
        #expect(SomewhereTextStyle.display.nsFont.familyName == SomewhereFonts.displayFamily)
        #expect(SomewhereTextStyle.title.nsFont.familyName == SomewhereFonts.displayFamily)
        #expect(SomewhereTextStyle.sm.nsFont.familyName == SomewhereFonts.sansFamily)
        #expect(SomewhereTextStyle.display.trackingPoints == SomewhereTracking.tight * SomewhereTextSize.display)
    }

    private func srgb(_ color: NSColor) -> UInt32? {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        let r = UInt32((color.redComponent * 255).rounded())
        let g = UInt32((color.greenComponent * 255).rounded())
        let b = UInt32((color.blueComponent * 255).rounded())
        return (r << 16) | (g << 8) | b
    }
}

/// Views must use tokens, never raw hex codes or point sizes.
struct NoRawValuesInViewsTests {
    @Test func componentsUseOnlyTokens() throws {
        let componentsDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Somewhere/Design/Components")
        let files = try FileManager.default.contentsOfDirectory(at: componentsDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)

        // A hex literal, or a number passed to a layout or font call.
        let raw = try Regex(#"0x[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{6}|(padding|spacing|width|height|size|cornerRadius|lineWidth|opacity)\s*:?\s*\(?\s*[0-9]+(\.[0-9]+)?\b"#)
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for (number, line) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() where line.contains(raw) {
                Issue.record("Raw value in \(file.lastPathComponent):\(number + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }

    @Test func interfaceTextHasNoSeparatorCharacters() throws {
        let designDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Somewhere/Design")
        let enumerator = try #require(FileManager.default.enumerator(at: designDir, includingPropertiesForKeys: nil))
        let literal = try Regex(#""[^"]*[·•|—][^"]*""#)
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in source.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") && line.contains(literal) {
                Issue.record("Separator in \(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }
}
