import CoreText
import SwiftUI

/// Words with a highlighter band behind each line, as they were marked on the page.
/// Lines are broken here, the same way `CardSizing` counts them, so the card is exactly as tall as worked out.
struct MarkedText: View {
    let text: String
    let style: SomewhereTextStyle
    let width: CGFloat
    var lineLimit = Int.max

    var body: some View {
        let (lines, isCut) = Self.lines(of: text, font: style.nsFont, width: width, limit: lineLimit)
        VStack(alignment: .leading, spacing: style.lineSpacing) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line.isEmpty ? " " : line)
                    .font(style.font)
                    .tracking(style.trackingPoints)
                    .foregroundStyle(SomewhereColor.text)
                    .lineLimit(1)
                    // Every line but a cut last one is known to fit, so SwiftUI mustn't cut it over a rounding.
                    .fixedSize(horizontal: !(isCut && index == lines.count - 1), vertical: false)
                    .frame(height: style.nsFont.somewhereLineHeight)
                    .background {
                        if !line.isEmpty {
                            RoundedRectangle(cornerRadius: SomewhereStroke.hairline * 2)
                                .fill(SomewhereColor.marker)
                                .padding(.horizontal, -LibraryMetrics.markerOverhang)
                        }
                    }
            }
        }
        .frame(width: width, alignment: .leading)
    }

    /// The text as it wraps at `width`. Past `limit` lines the text `isCut`: the last line holds the rest,
    /// to be cut short with an ellipsis.
    static func lines(of text: String, font: NSFont, width: CGFloat, limit: Int) -> (lines: [String], isCut: Bool) {
        // A long highlight isn't typeset past what the lines can hold, as in `CardSizing`.
        let shown = limit == .max ? text : String(text.prefix(limit * CardSizing.maxLineLength))
        let string = NSAttributedString(string: shown, attributes: [.font: font])
        let typesetter = CTTypesetterCreateWithAttributedString(string)
        let characters = string.string as NSString
        var lines: [String] = []
        var start = 0
        var isCut = false
        while start < characters.length, lines.count < limit {
            let count = max(CTTypesetterSuggestLineBreak(typesetter, start, width), 1)
            let isLast = lines.count == limit - 1 && start + count < characters.length
            let range = isLast ? NSRange(location: start, length: characters.length - start) : NSRange(location: start, length: count)
            var line = characters.substring(with: range)
            if isLast {
                line = line.replacingOccurrences(of: "\n", with: " ")
                isCut = true
            }
            lines.append(line.trimmingCharacters(in: .whitespacesAndNewlines))
            start += count
        }
        return (lines.isEmpty ? [""] : lines, isCut)
    }
}
