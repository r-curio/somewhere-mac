import Foundation

/// Reads the hex codes people paste into colour search.
enum HexColour {
    /// Turns `#F2A03D`, `f2a03d` or `#fa3`, with any whitespace around it, into `#RRGGBB`.
    /// `nil` when the text isn't a hex colour.
    static func parse(_ text: String) -> String? {
        var digits = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
        if digits.hasPrefix("#") { digits.removeFirst() }
        // Checked as ASCII because `isHexDigit` also accepts full-width digits.
        guard digits.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }) else { return nil }
        switch digits.utf8.count {
        case 3: return "#" + digits.map { "\($0)\($0)" }.joined()
        case 6: return "#" + digits
        default: return nil
        }
    }
}
