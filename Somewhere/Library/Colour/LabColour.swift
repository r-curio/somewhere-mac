import Foundation

/// A colour in OKLab, where equal steps look about equally different.
///
/// OKLab rather than CIEDE2000: its distance is a plain straight line, so colours can be
/// averaged and clustered in the same space they are compared in, and its blues don't
/// drift towards purple. CIEDE2000 is only a formula between two colours, and is slower.
///
/// All three values are pulled in towards black by Ottosson's "toe" curve. Plain OKLab spreads
/// the darkest shades out, so near-blacks that look alike would count as different colours.
struct LabColour: Equatable, Sendable {
    /// 0 is black, 1 is white.
    var lightness: Double
    /// Green to red.
    var a: Double
    /// Blue to yellow.
    var b: Double

    /// From sRGB, each channel 0 to 1.
    init(red: Double, green: Double, blue: Double) {
        let r = Self.linear(red), g = Self.linear(green), b = Self.linear(blue)
        let long = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let medium = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let short = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let plain = 0.2104542553 * long + 0.7936177850 * medium - 0.0040720468 * short
        self.lightness = Self.toe(plain)
        let squeeze = plain > 0 ? lightness / plain : 0
        self.a = squeeze * (1.9779984951 * long - 2.4285922050 * medium + 0.4505937099 * short)
        self.b = squeeze * (0.0259040371 * long + 0.7827717662 * medium - 0.8086757660 * short)
    }

    init(lightness: Double, a: Double, b: Double) {
        self.lightness = lightness
        self.a = a
        self.b = b
    }

    /// `nil` when `hex` isn't a hex colour.
    init?(hex: String) {
        guard let hex = HexColour.parse(hex), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    /// `#RRGGBB` in sRGB.
    var hex: String {
        let plain = Self.withoutToe(lightness)
        let squeeze = lightness > 0 ? lightness / plain : 1
        let a = a / squeeze, b = b / squeeze
        let long = pow(plain + 0.3963377774 * a + 0.2158037573 * b, 3)
        let medium = pow(plain - 0.1055613458 * a - 0.0638541728 * b, 3)
        let short = pow(plain - 0.0894841775 * a - 1.2914855480 * b, 3)
        let channels = [
            4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short,
            -1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short,
            -0.0041960863 * long - 0.7034186147 * medium + 1.7076147010 * short,
        ]
        return "#" + channels.map { channel in
            String(format: "%02X", Int((Self.encoded(min(max(channel, 0), 1)) * 255).rounded()))
        }.joined()
    }

    /// Colourfulness: 0 for greys, about 0.3 for the strongest colours.
    var chroma: Double { (a * a + b * b).squareRoot() }

    /// How different two colours look. Black to white is 1; below about 0.03 they pass for the same shade.
    ///
    /// Hue and colourfulness count double. Plain OKLab distance overrates lightness, which would
    /// put a mid grey as close to orange as a yellow is.
    func distance(to other: LabColour) -> Double {
        squaredDistance(to: other).squareRoot()
    }

    func squaredDistance(to other: LabColour) -> Double {
        let dl = lightness - other.lightness
        let da = 2 * (a - other.a)
        let db = 2 * (b - other.b)
        return dl * dl + da * da + db * db
    }

    private static let toeK1 = 0.206
    private static let toeK2 = 0.03
    private static let toeK3 = (1 + toeK1) / (1 + toeK2)

    private static func toe(_ lightness: Double) -> Double {
        let x = toeK3 * lightness - toeK1
        return 0.5 * (x + (x * x + 4 * toeK2 * toeK3 * lightness).squareRoot())
    }

    private static func withoutToe(_ lightness: Double) -> Double {
        (lightness * lightness + toeK1 * lightness) / (toeK3 * (lightness + toeK2))
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func encoded(_ value: Double) -> Double {
        value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
}
