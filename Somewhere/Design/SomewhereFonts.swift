import AppKit
import CoreText
import SwiftUI

/// Somewhere's bundled fonts: Inter for interface text and Zen Old Mincho for display text.
/// Both are SIL Open Font License; the licences ship next to the files in `Fonts/`.
///
/// Fonts register themselves the first time any Somewhere font is asked for, so the app,
/// SwiftUI previews and tests all get them without a setup call.
enum SomewhereFonts {
    static let displayFamily = "Zen Old Mincho"
    static let sansFamily = "Inter"

    static let files = [
        "Inter-Regular", "Inter-Medium", "Inter-SemiBold", "ZenOldMincho-Regular",
    ]

    static func postScriptName(weight: SomewhereFontWeight) -> String {
        switch weight {
        case .regular: "Inter-Regular"
        case .medium: "Inter-Medium"
        case .semibold: "Inter-SemiBold"
        }
    }

    static let displayPostScriptName = "ZenOldMincho-Regular"

    /// Registers the bundled fonts once. Returns the names that failed to register.
    @discardableResult
    static func register() -> [String] { registration }

    private static let registration: [String] = {
        files.compactMap { name in
            guard let url = fontURL(name) else { return name }
            var error: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                return nil
            }
            // Already registered (for example by a second bundle in tests) is fine.
            let code = (error?.takeRetainedValue()).map { CFErrorGetCode($0) }
            return code == CTFontManagerError.alreadyRegistered.rawValue ? nil : name
        }
    }()

    private static func fontURL(_ name: String) -> URL? {
        let bundle = Bundle(for: BundleToken.self)
        return bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            ?? bundle.url(forResource: name, withExtension: "ttf")
    }

    private final class BundleToken {}

    static func sans(size: CGFloat, weight: SomewhereFontWeight) -> Font {
        register()
        return .custom(postScriptName(weight: weight), fixedSize: size)
    }

    static func display(size: CGFloat) -> Font {
        register()
        return .custom(displayPostScriptName, fixedSize: size)
    }

    static func nsSans(size: CGFloat, weight: SomewhereFontWeight) -> NSFont {
        register()
        return NSFont(name: postScriptName(weight: weight), size: size) ?? .systemFont(ofSize: size)
    }

    static func nsDisplay(size: CGFloat) -> NSFont {
        register()
        return NSFont(name: displayPostScriptName, size: size) ?? .systemFont(ofSize: size)
    }
}
