// Dumps flattened glyph outlines of Zen Old Mincho as JSON. Run: swift letterforms.swift > letterforms.json
import CoreText
import Foundation
let url = URL(fileURLWithPath: "../../Somewhere/Resources/Fonts/ZenOldMincho-Regular.ttf") as CFURL
let desc = (CTFontManagerCreateFontDescriptorsFromURL(url) as! [CTFontDescriptor])[0]
let font = CTFontCreateWithFontDescriptor(desc, 100, nil)
var out: [String: Any] = [:]
for text in ["念", "Less, but", "better", "Dieter Rams", "Somewhere", "Save your first thing"] {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font]))
    var contours: [[[Double]]] = []
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        for i in 0..<CTRunGetGlyphCount(run) {
            var g = CGGlyph(), p = CGPoint()
            CTRunGetGlyphs(run, CFRange(location: i, length: 1), &g)
            CTRunGetPositions(run, CFRange(location: i, length: 1), &p)
            let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            FileHandle.standardError.write("\(text) \(CTFontCopyPostScriptName(f)) \(g)\n".data(using: .utf8)!)
            guard let path = CTFontCreatePathForGlyph(f, g, nil) else { continue }
            var c: [[Double]] = [], last = CGPoint.zero
            func add(_ q: CGPoint) { c.append([((q.x + p.x) * 10).rounded() / 10, (-(q.y) * 10).rounded() / 10]); last = q }
            path.applyWithBlock { e in
                let q = e.pointee.points
                switch e.pointee.type {
                case .moveToPoint: if !c.isEmpty { contours.append(c) }; c = []; add(q[0])
                case .addLineToPoint: add(q[0])
                case .addQuadCurveToPoint:
                    let a = last; for k in 1...5 { let t = Double(k) / 5, s = 1 - t
                        add(CGPoint(x: s*s*a.x + 2*s*t*q[0].x + t*t*q[1].x, y: s*s*a.y + 2*s*t*q[0].y + t*t*q[1].y)) }
                case .addCurveToPoint:
                    let a = last; for k in 1...6 { let t = Double(k) / 6, s = 1 - t
                        add(CGPoint(x: s*s*s*a.x + 3*s*s*t*q[0].x + 3*s*t*t*q[1].x + t*t*t*q[2].x, y: s*s*s*a.y + 3*s*s*t*q[0].y + 3*s*t*t*q[1].y + t*t*t*q[2].y)) }
                case .closeSubpath: contours.append(c); c = []
                @unknown default: break
                }
            }
        }
    }
    out[text] = contours
}
print(String(data: try! JSONSerialization.data(withJSONObject: out), encoding: .utf8)!)
