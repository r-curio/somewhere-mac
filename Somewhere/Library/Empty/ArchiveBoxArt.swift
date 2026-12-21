import AppKit
import CoreText

/// Draws the archive box and the things in it. A port of `design/empty-states/fall.js`, with the
/// same geometry, so a change to the artwork there can be carried over line by line.
struct ArchiveBoxArt {
    /// The part of the drawing the design shows, in the artwork's own points.
    static let frame = CGRect(x: -150.4, y: -257.3, width: 343, height: 447)

    /// A point in the box: x and y along its floor, z up.
    typealias Point = SIMD3<Double>

    private static let cosine = cos(Double.pi / 6)
    static func onScreen(_ p: Point) -> CGPoint {
        CGPoint(x: (p.x - p.y) * cosine, y: (p.x + p.y) / 2 - p.z)
    }

    /// The artwork's colours, from the board "Library, empty". They belong to the picture, not the interface.
    enum Ink {
        static let line = SomewherePalette.brand.nsColor.cgColor
        static let fine = colour(0x8C9BB0), hair = colour(0xBCC6D2), white = colour(0xFFFFFF)
        static let tone1 = colour(0xFAFBFC), tone2 = colour(0xF3F5F8), tone3 = colour(0xE8ECF1), tone4 = colour(0xDCE2E9)
        static let red = colour(0xD8402A), lightRed = colour(0xE4644F), darkRed = colour(0xB8321F)

        private static func colour(_ rgb: UInt32) -> CGColor { NSColor(rgb: rgb).cgColor }
    }

    let context: CGContext
    /// Keeps lines readable when the box is drawn small.
    var lineScale: CGFloat = 1

    // MARK: - The box

    private static let size = (x: 196.0, y: 148.0, z: 60.0, wall: 4.5)
    private static let floorCentre = onScreen([size.x / 2, size.y / 2, 0])
    /// Where the quote hangs, half out of the box.
    private static let quoteSpot = onScreen([80, 54, 84])
    private static let lid = Tray(x: -10.5, y: -10.5, z: -3, X: size.x + 10.5, Y: size.y + 10.5, Z: 20, wall: size.wall)
    private static let box = Tray(x: 0, y: 0, z: 0, X: size.x, Y: size.y, Z: size.z, wall: size.wall)

    /// Draws everything. `pose` says where each thing is, or `nil` while it is still out of sight.
    func draw(pose: (Item) -> SheetPose?) {
        drawBack(of: Self.lid, floor: Ink.tone3)
        drawBack(of: Self.box, floor: Ink.tone1)
        var above: [(Item, SheetPose)] = []
        for item in Item.all {
            guard let pose = pose(item) else { continue }
            // Prints in the air pass in front of the box, the rest sit behind its front walls.
            if item.floats, !pose.isInside { above.append((item, pose)) } else { draw(item, at: pose) }
        }
        drawFront(of: Self.box, notch: 21)
        drawLabel()
        drawFront(of: Self.lid, notch: nil)
        for (item, pose) in above { draw(item, at: pose) }
    }

    /// A tray's two opposite corners and how thick its walls are.
    private struct Tray {
        let x, y, z, X, Y, Z, wall: Double
    }

    private func drawBack(of tray: Tray, floor: CGColor) {
        let (x, y, z, X, Y, Z, t) = (tray.x, tray.y, tray.z, tray.X, tray.Y, tray.Z, tray.wall)
        shape([[x + t, y + t, z], [x + t, Y - t, z], [x + t, Y - t, Z], [x + t, y + t, Z]], fill: Ink.tone3)
        shape([[x + t, y + t, z], [X - t, y + t, z], [X - t, y + t, Z], [x + t, y + t, Z]], fill: Ink.tone2)
        shape([[x + t, y + t, z], [X - t, y + t, z], [X - t, Y - t, z], [x + t, Y - t, z]], fill: floor)
        shape([[x, Y, Z], [x, y, Z], [X, y, Z], [X - t, y + t, Z], [x + t, y + t, Z], [x + t, Y - t, Z]], fill: Ink.white)
    }

    private func drawFront(of tray: Tray, notch: Double?) {
        let (x, y, z, X, Y, Z, t) = (tray.x, tray.y, tray.z, tray.X, tray.Y, tray.Z, tray.wall)
        shape([[x, Y, z], [X, Y, z], [X, Y, Z], [x, Y, Z]], fill: Ink.tone1)
        guard let notch else {
            shape([[X, y, z], [X, Y, z], [X, Y, Z], [X, y, Z]], fill: Ink.tone3)
            shape([[X, y, Z], [X, Y, Z], [x, Y, Z], [x + t, Y - t, Z], [X - t, Y - t, Z], [X - t, y + t, Z]], fill: Ink.white)
            return
        }
        // The thumb notch in the front wall.
        let a = (y + Y) / 2 - notch, b = (y + Y) / 2 + notch, depth = 13.0, r = 6.0
        let turn = (0..<7).map { Double($0) * .pi / 12 }
        var arc: [(Double, Double)] = [(a, Z)]
        arc += turn.map { (a + r - r * cos($0), Z - depth + r - r * sin($0)) }
        arc += turn.map { (b - r + r * sin($0), Z - depth + r - r * cos($0)) }
        arc.append((b, Z))
        let front = arc.map { Point(X, $0.0, $0.1) }
        shape(front + arc.reversed().map { Point(X - t, $0.0, $0.1) }, fill: Ink.tone2)
        shape([[X, y, z], [X, Y, z], [X, Y, Z]] + front.reversed() + [[X, y, Z]], fill: Ink.tone3)
        shape([[X, b, Z], [X, Y, Z], [x, Y, Z], [x + t, Y - t, Z], [X - t, Y - t, Z], [X - t, b, Z]], fill: Ink.white)
        shape([[X, y, Z], [X, a, Z], [X - t, a, Z], [X - t, y + t, Z]], fill: Ink.white)
    }

    private func drawLabel() {
        let (X, Y, Z) = (Self.size.x, Self.size.y, Self.size.z)
        shape([[5, Y, Z - 5], [X - 5, Y, Z - 5]], stroke: Ink.hair, width: 0.8, closed: false)
        func onLabel(_ p: CGPoint) -> Point { [X / 2 - 48 + p.x, Y, Z - 15 - p.y] }
        shape(Self.roundedRect(0, 0, 96, 22, radius: 3).map(onLabel), fill: Ink.white)
        shape(Self.roundedRect(10, 3.5, 86, 18.5, radius: 1).map(onLabel), fill: Ink.white, width: 0.8)
        for u in [5.0, 91] {
            let screw = (0..<16).map { i -> Point in
                let angle = Double(i) / 8 * .pi
                return onLabel(CGPoint(x: u + 1.7 * cos(angle), y: 11 + 1.7 * sin(angle)))
            }
            shape(screw, fill: Ink.tone4, width: 0.8)
        }
        let bounds = Letterforms.wordmarkBounds
        let scale = min(68 / bounds.width, 10 / bounds.height)
        fill(Letterforms.wordmark.map { contour in
            contour.map { point in
                Self.onScreen(onLabel(CGPoint(x: 48 + (point.x - bounds.midX) * scale, y: 11 + (point.y - bounds.midY) * scale)))
            }
        }, with: Ink.line)
    }

    // MARK: - The things

    /// One thing that falls into the box.
    enum Content {
        case paper, swatch, quote, chair, wisp
    }

    private func draw(_ item: Item, at pose: SheetPose) {
        let sheet = Sheet(pose: pose, width: item.width, height: item.height)
        switch item.content {
        case .paper:
            drawPaper(sheet, radius: 0.8)
        case .swatch:
            draw(Self.swatchEdge, on: sheet, fill: Ink.tone3, stroke: Ink.line, width: 0.7)
            for i in 0..<6 {
                let x = 8 + Double(i) * 11.4
                draw([CGPoint(x: x, y: 2.1), CGPoint(x: x + 4.6, y: 2.1), CGPoint(x: x + 4.6, y: 59.9), CGPoint(x: x, y: 59.9)], on: sheet, fill: Ink.line)
                draw([CGPoint(x: x + 7.6, y: 2.1), CGPoint(x: x + 7.6, y: 59.9)], on: sheet, stroke: Ink.fine, width: 0.7, closed: false)
            }
        case .quote:
            drawPaper(sheet)
            draw(Letterforms.less, on: sheet, x: 14, y: 33, size: 19, colour: Ink.line)
            draw(Letterforms.better, on: sheet, x: 14, y: 54, size: 19, colour: Ink.line)
            draw(Letterforms.rams, on: sheet, x: 14.5, y: 71, size: 7.5, colour: Ink.fine)
        case .chair:
            drawPaper(sheet)
            draw([CGPoint(x: 7, y: 7), CGPoint(x: 91, y: 7), CGPoint(x: 91, y: 98), CGPoint(x: 7, y: 98)], on: sheet, fill: Ink.tone3)
            draw([CGPoint(x: 7, y: 69), CGPoint(x: 91, y: 69), CGPoint(x: 91, y: 98), CGPoint(x: 7, y: 98)], on: sheet, fill: Ink.tone4)
            drawChair(on: sheet, x: 47, y: 71, scale: 0.68)
        case .wisp:
            drawPaper(sheet)
            drawWisp(on: sheet)
        }
    }

    /// A small print of Wisp. Like the chair, each colour follows the curl of the sheet.
    private func drawWisp(on sheet: Sheet) {
        func printShape(_ points: [SIMD2<Double>], _ colour: CGColor) {
            draw(points.map { CGPoint(x: 11 + $0.x * 0.55, y: 23 + $0.y * 0.55) }, on: sheet, fill: colour)
        }

        printShape([[89, 10], [113, 14], [107, 48], [99, 38], [83, 48]], Ink.red)
        printShape([
            [7, 90], [13, 86], [18, 79], [21, 71], [23, 61], [25, 52], [29, 43], [34, 36],
            [42, 30], [50, 26], [58, 25], [66, 26], [73, 29], [79, 33], [84, 39], [86, 45],
            [91, 41], [95, 41], [97, 43], [97, 46], [98, 49], [96, 52], [93, 54], [91, 59],
            [92, 71], [91, 82], [88, 95], [84, 101], [80, 105], [75, 107], [70, 106],
            [64, 102], [61, 101], [57, 103], [51, 107], [46, 108], [40, 106], [35, 101],
            [32, 99], [27, 99], [20, 101], [14, 100], [9, 96], [6, 93],
        ], Ink.line)
        // Leave a crescent of paper around each pupil so Wisp looks up at the bookmark.
        printShape([
            [61, 40], [56, 39], [52, 41], [49, 46], [49, 52], [51, 58], [56, 60], [61, 59],
            [64, 55], [65, 49], [63, 43], [62, 48], [59, 49], [56, 47], [56, 43], [58, 41],
        ], Ink.white)
        printShape([
            [76, 35], [71, 35], [67, 39], [67, 45], [70, 50], [74, 52], [78, 51], [81, 47],
            [81, 43], [78, 38], [78, 42], [75, 43], [72, 40], [73, 36],
        ], Ink.white)
    }

    private static let swatchEdge: [CGPoint] = {
        let w = 78.0, h = 62.0, z = 1.5
        var edge: [CGPoint] = []
        for i in 0..<26 { edge += [CGPoint(x: Double(i) * w / 26, y: 0), CGPoint(x: (Double(i) + 0.5) * w / 26, y: z)] }
        for i in 0..<20 { edge += [CGPoint(x: w, y: Double(i) * h / 20), CGPoint(x: w - z, y: (Double(i) + 0.5) * h / 20)] }
        for i in 0..<26 { edge += [CGPoint(x: w - Double(i) * w / 26, y: h), CGPoint(x: w - (Double(i) + 0.5) * w / 26, y: h - z)] }
        for i in 0..<20 { edge += [CGPoint(x: 0, y: h - Double(i) * h / 20), CGPoint(x: z, y: h - (Double(i) + 0.5) * h / 20)] }
        return edge
    }()

    private func drawChair(on sheet: Sheet, x: Double, y: Double, scale k: Double) {
        let d = 37.0
        func face(_ points: [Point], _ colour: CGColor) {
            draw(points.map { CGPoint(x: x + k * (($0.x - $0.y) * 0.866), y: y + k * (($0.x + $0.y) * 0.42 - $0.z)) }, on: sheet, fill: colour)
        }
        face([[-1, 0, 2.6], [38, 0, 2.6], [38, d, 2.6], [-1, d, 2.6]], Ink.lightRed)
        face([[38, 0, 0], [38, 0, 2.6], [38, d, 2.6], [38, d, 0]], Ink.red)
        face([[40, 0, 41.4], [5.2, 0, 2.6], [5.2, d, 2.6], [40, d, 41.4]], Ink.darkRed)
        face([[-2.2, 0, 74], [2.6, 0, 43], [2.6, d, 43], [-2.2, d, 74]], Ink.red)
        face([[-5, 0, 74], [-2.2, 0, 74], [-2.2, d, 74], [-5, d, 74]], Ink.lightRed)
        face([[2.6, 0, 43], [40, 0, 43], [40, d, 43], [2.6, d, 43]], Ink.lightRed)
        face([[40, 0, 41.4], [40, 0, 43], [40, d, 43], [40, d, 41.4]], Ink.red)
        face([
            [-5, d, 74], [-2.2, d, 74], [2.6, d, 43], [40, d, 43], [40, d, 41.4], [5.2, d, 2.6],
            [38, d, 2.6], [38, d, 0], [-1, d, 0], [-1, d, 2], [33.5, d, 40.4], [-0.4, d, 40.4],
        ], Ink.darkRed)
    }

    // MARK: - Drawing on a sheet

    /// Draws points given on the flat sheet.
    private func draw(
        _ points: [CGPoint], on sheet: Sheet, fill: CGColor? = nil, stroke: CGColor? = nil, width: CGFloat = 1, closed: Bool = true
    ) {
        outline(bend(points, on: sheet, closed: closed), fill: fill, stroke: stroke, width: width, closed: closed)
    }

    /// Where the lines between points on the flat sheet run once the paper curls.
    private func bend(_ points: [CGPoint], on sheet: Sheet, closed: Bool) -> [CGPoint] {
        let corners = closed ? points + points.prefix(1) : points
        var bent: [CGPoint] = []
        for (a, b) in zip(corners, corners.dropFirst()) {
            let steps = max(1, Int(hypot(b.x - a.x, b.y - a.y) / 6))
            for j in 0..<steps {
                let t = Double(j) / Double(steps)
                bent.append(Self.onScreen(sheet.at(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)))
            }
        }
        if !closed, let last = corners.last { bent.append(Self.onScreen(sheet.at(last.x, last.y))) }
        return bent
    }

    private func draw(_ letters: [[CGPoint]], on sheet: Sheet, x: Double, y: Double, size: Double, colour: CGColor) {
        let k = size / Letterforms.size
        fill(letters.map { $0.map { Self.onScreen(sheet.at(x + $0.x * k, y + $0.y * k)) } }, with: colour)
    }

    /// The sheet itself, shaded along its curl.
    private func drawPaper(_ sheet: Sheet, radius: Double = 1.5) {
        let corners = Self.roundedRect(0, 0, sheet.width, sheet.height, radius: radius, steps: 3)
        let edge = bend(corners, on: sheet, closed: true)
        let shading = sheet.shading()
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shading.colours as CFArray, locations: shading.stops) {
            context.saveGState()
            context.addLines(between: edge)
            context.clip()
            context.drawLinearGradient(gradient, start: shading.start, end: shading.end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
        }
        outline(edge, fill: nil, stroke: Ink.line, width: 1, closed: true)
    }

    // MARK: - Paths

    private func shape(_ points: [Point], fill: CGColor? = nil, stroke: CGColor? = Ink.line, width: CGFloat = 1, closed: Bool = true) {
        outline(points.map(Self.onScreen), fill: fill, stroke: stroke, width: width, closed: closed)
    }

    private func outline(_ points: [CGPoint], fill: CGColor?, stroke: CGColor?, width: CGFloat, closed: Bool) {
        let path = CGMutablePath()
        path.addLines(between: points)
        if closed { path.closeSubpath() }
        if let fill {
            context.setFillColor(fill)
            context.addPath(path)
            context.fillPath()
        }
        if let stroke {
            context.setStrokeColor(stroke)
            context.setLineWidth(width * lineScale)
            context.setLineJoin(.round)
            context.setLineCap(.round)
            context.addPath(path)
            context.strokePath()
        }
    }

    private func fill(_ contours: [[CGPoint]], with colour: CGColor) {
        for contour in contours {
            context.addLines(between: contour)
            context.closePath()
        }
        context.setFillColor(colour)
        context.fillPath()
    }

    private static func roundedRect(_ u: Double, _ v: Double, _ U: Double, _ V: Double, radius r: Double, steps: Int = 6) -> [CGPoint] {
        [(U - r, v + r, -90.0), (U - r, V - r, 0), (u + r, V - r, 90), (u + r, v + r, 180)].flatMap { x, y, start in
            (0...steps).map { i in
                let angle = (start + 90 * Double(i) / Double(steps)) * .pi / 180
                return CGPoint(x: x + r * cos(angle), y: y + r * sin(angle))
            }
        }
    }
}

// MARK: - Things and where they lie

/// Where a sheet is on screen, how it is turned, and how it curls. Angles are in degrees.
struct SheetPose: Equatable {
    var x: Double
    var y: Double
    var yaw = 0.0, tilt = 0.0, roll = 0.0
    /// The direction the paper curls across, and its angle at either end.
    var curlDirection = 0.0, curlStart = 0.0, curlEnd = 0.0
    var isInside = false

    /// Lying flat at a point in the box.
    static func flat(_ x: Double, _ y: Double, _ z: Double, yaw: Double, curlDirection: Double) -> SheetPose {
        let p = ArchiveBoxArt.onScreen([x, y, z])
        return SheetPose(x: p.x, y: p.y, yaw: yaw, curlDirection: curlDirection)
    }
}

extension ArchiveBoxArt {
    struct Item: Identifiable {
        /// How it falls: when it starts, for how long, how far, and how it swings on the way.
        struct Fall {
            let start, duration, drop, sway, turns, lean: Double
            let curl: (Double, Double)
        }
        /// How it comes out of the box under the pointer, for the three prints that do.
        struct Lift {
            let home: SheetPose
            /// The wait before it goes up, and before it goes down.
            let upDelay, downDelay: Double
            /// How far it floats once out, and where in the swing it starts.
            let float, phase: Double
        }

        let id: Int
        let content: Content
        let width, height: Double
        /// Where it ends up, as on the board.
        let rest: SheetPose
        let fall: Fall
        var lift: Lift?
        /// Rests in the air, not in the box.
        var floats = false

        static let all: [Item] = [
            Item(id: 0, content: .paper, width: 164, height: 118, rest: .flat(98, 75, 12, yaw: -1, curlDirection: -30),
                 fall: Fall(start: 0.2, duration: 1.05, drop: 480, sway: 16, turns: 0.7, lean: 8, curl: (24, -24))),
            Item(id: 1, content: .paper, width: 150, height: 112, rest: .flat(104, 74, 18, yaw: 4, curlDirection: 35),
                 fall: Fall(start: 0.29, duration: 1.35, drop: 480, sway: -24, turns: 1.05, lean: 13, curl: (-20, 26))),
            Item(id: 2, content: .paper, width: 152, height: 104, rest: .flat(98, 78, 24, yaw: -4, curlDirection: 70),
                 fall: Fall(start: 0.58, duration: 1.1, drop: 480, sway: -12, turns: 0.8, lean: -10, curl: (28, -14))),
            Item(id: 3, content: .paper, width: 128, height: 98, rest: .flat(108, 80, 29, yaw: 2.5, curlDirection: -55),
                 fall: Fall(start: 0.7, duration: 1.3, drop: 480, sway: 22, turns: 1.2, lean: 11, curl: (-26, 20))),
            Item(id: 4, content: .swatch, width: 78, height: 62, rest: .flat(124, 92, 30, yaw: -9, curlDirection: 25),
                 fall: Fall(start: 0.95, duration: 1.2, drop: 470, sway: 20, turns: 1, lean: 14, curl: (-26, 26))),
            Item(id: 5, content: .quote, width: 126, height: 84,
                 rest: SheetPose(x: quoteSpot.x, y: quoteSpot.y, yaw: -5, tilt: 15, roll: -10, curlDirection: 24, curlStart: -27, curlEnd: 21),
                 fall: Fall(start: 1.3, duration: 1.6, drop: 400, sway: -34, turns: 1.1, lean: 15, curl: (14, -12)),
                 lift: Lift(home: .flat(94, 73, 33, yaw: 1.5, curlDirection: 24), upDelay: 0.11, downDelay: 0, float: 3, phase: 0)),
            Item(id: 6, content: .chair, width: 98, height: 120,
                 rest: SheetPose(x: floorCentre.x + 92, y: floorCentre.y - 206, yaw: -30, tilt: 27, roll: 15, curlDirection: 62, curlStart: -34, curlEnd: 24),
                 fall: Fall(start: 1.6, duration: 1.8, drop: 390, sway: 38, turns: 1.2, lean: 15, curl: (16, -16)),
                 lift: Lift(home: .flat(139, 74, 36, yaw: -2, curlDirection: 62), upDelay: 0.055, downDelay: 0.05, float: 4, phase: 0.33),
                 floats: true),
            Item(id: 7, content: .wisp, width: 88, height: 112,
                 rest: SheetPose(x: floorCentre.x - 62, y: floorCentre.y - 276, yaw: -57, tilt: 33, roll: -16, curlDirection: 118, curlStart: 32, curlEnd: -34),
                 fall: Fall(start: 1.9, duration: 2, drop: 350, sway: -40, turns: 1.2, lean: 16, curl: (-16, 16)),
                 lift: Lift(home: .flat(52, 75, 39, yaw: 2.5, curlDirection: 118), upDelay: 0, downDelay: 0.1, float: 4.5, phase: 0.66),
                 floats: true),
        ]
    }
}

// MARK: - Paper

/// Paper curled like a cylinder across one direction.
private struct Sheet {
    typealias Point = ArchiveBoxArt.Point

    let width, height: Double
    private let centre: Point
    private let turns: [(cos: Double, sin: Double)]
    private let across: (x: Double, y: Double)
    private let reach: Double
    private var profile: [(along: Double, up: Double)] = [(0, 0)]
    private var angles: [Double] = []

    private static let steps = 80

    init(pose: SheetPose, width: Double, height: Double) {
        self.width = width
        self.height = height
        // Any point on the line of sight will do, so a fixed height keeps the sums simple.
        let z = 200.0
        let d = pose.x / cos(.pi / 6), e = 2 * (pose.y + z)
        centre = [(e + d) / 2, (e - d) / 2, z]
        turns = [pose.yaw, pose.tilt, pose.roll].map { (cos($0 * .pi / 180), sin($0 * .pi / 180)) }
        across = (cos(pose.curlDirection * .pi / 180), sin(pose.curlDirection * .pi / 180))
        reach = (abs(width * across.x) + abs(height * across.y)) / 2

        let step = 2 * reach / Double(Self.steps)
        for i in 0..<Self.steps {
            let angle = (pose.curlStart + (pose.curlEnd - pose.curlStart) * (Double(i) + 0.5) / Double(Self.steps)) * .pi / 180
            angles.append(angle)
            let last = profile[i]
            profile.append((last.along + cos(angle) * step, last.up + sin(angle) * step))
        }
        let middle = profile[Self.steps / 2]
        profile = profile.map { ($0.along - middle.along, $0.up - middle.up) }
    }

    private func turn(_ p: Point) -> Point {
        var (x, y, z) = (p.x, p.y, p.z)
        let (yaw, tilt, roll) = (turns[0], turns[1], turns[2])
        (x, z) = (x * roll.cos + z * roll.sin, -x * roll.sin + z * roll.cos)
        (y, z) = (y * tilt.cos + z * tilt.sin, -y * tilt.sin + z * tilt.cos)
        return [x * yaw.cos - y * yaw.sin, x * yaw.sin + y * yaw.cos, z]
    }

    /// Where a point on the flat sheet ends up.
    func at(_ u: Double, _ v: Double) -> Point {
        let u = u - width / 2, v = v - height / 2
        let (c, k) = across
        let p = u * c + v * k, q = -u * k + v * c
        let place = min(1, max(0, (p + reach) / (2 * reach))) * Double(Self.steps)
        let j = min(Int(place), Self.steps - 1), t = place - Double(j)
        let a = profile[j].along + (profile[j + 1].along - profile[j].along) * t
        let n = profile[j].up + (profile[j + 1].up - profile[j].up) * t
        return centre + turn([a * c - q * k, a * k + q * c, n])
    }

    func shading() -> (start: CGPoint, end: CGPoint, stops: [CGFloat], colours: [CGColor]) {
        let (c, k) = across
        let d = ArchiveBoxArt.onScreen(turn([-k, c, 0]))
        let length = max(hypot(d.x, d.y), .ulpOfOne)
        let normal = (x: -d.y / length, y: d.x / length)
        func middle(_ s: Double) -> CGPoint {
            ArchiveBoxArt.onScreen(at(width / 2 + c * reach * s, height / 2 + k * reach * s))
        }
        let start = middle(-1), end = middle(1)
        var span = (end.x - start.x) * normal.x + (end.y - start.y) * normal.y
        if span == 0 { span = 1 }
        func light(_ angle: Double) -> Double {
            let p = turn([-sin(angle) * c, -sin(angle) * k, cos(angle)])
            return min(1, max(0, (p.x * -0.15 + p.y * 0.3 + p.z * 0.94 - 0.45) / 0.5))
        }
        func tone(_ t: Double) -> CGColor {
            CGColor(srgbRed: (0xE1 + (255 - 0xE1) * t) / 255, green: (0xE7 + (255 - 0xE7) * t) / 255, blue: (0xEE + (255 - 0xEE) * t) / 255, alpha: 1)
        }
        var stops: [CGFloat] = [], colours: [CGColor] = [], last = 0.0
        for i in 0...8 {
            let p = middle(Double(i) / 4 - 1)
            last = max(last, min(1, max(0, ((p.x - start.x) * normal.x + (p.y - start.y) * normal.y) / span)))
            stops.append(last)
            colours.append(tone(light(angles[min(i * Self.steps / 8, Self.steps - 1)])))
        }
        return (start, CGPoint(x: start.x + normal.x * span, y: start.y + normal.y * span), stops, colours)
    }
}

// MARK: - Letters

/// The words in the picture as outlines, so they can bend with the paper. Set in the display font.
private enum Letterforms {
    static let size = 100.0

    static let wordmark = outlines(of: "Somewhere")
    static let wordmarkBounds = bounds(of: wordmark)
    static let less = outlines(of: "Less, but")
    static let better = outlines(of: "better")
    static let rams = outlines(of: "Dieter Rams")

    static func bounds(of contours: [[CGPoint]]) -> CGRect {
        let points = contours.joined()
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return .zero }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func outlines(of text: String) -> [[CGPoint]] {
        let font = SomewhereFonts.nsDisplay(size: size)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        var contours: [[CGPoint]] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), origins = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &origins)
            let runFont = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as? NSFont ?? font
            for (glyph, origin) in zip(glyphs, origins) {
                guard let path = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue }
                contours += flattened(path).map { $0.map { CGPoint(x: $0.x + origin.x, y: -$0.y) } }
            }
        }
        return contours
    }

    private static func flattened(_ path: CGPath) -> [[CGPoint]] {
        var contours: [[CGPoint]] = [], current: [CGPoint] = []
        path.applyWithBlock { element in
            let p = element.pointee.points
            let a = current.last ?? .zero
            switch element.pointee.type {
            case .moveToPoint:
                if !current.isEmpty { contours.append(current) }
                current = [p[0]]
            case .addLineToPoint:
                current.append(p[0])
            case .addQuadCurveToPoint:
                for k in 1...5 {
                    let t = Double(k) / 5, s = 1 - t
                    let (b0, b1, b2) = (s * s, 2 * s * t, t * t)
                    current.append(CGPoint(x: b0 * a.x + b1 * p[0].x + b2 * p[1].x, y: b0 * a.y + b1 * p[0].y + b2 * p[1].y))
                }
            case .addCurveToPoint:
                for k in 1...6 {
                    let t = Double(k) / 6, s = 1 - t
                    let (b0, b1, b2, b3) = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
                    current.append(CGPoint(
                        x: b0 * a.x + b1 * p[0].x + b2 * p[1].x + b3 * p[2].x,
                        y: b0 * a.y + b1 * p[0].y + b2 * p[1].y + b3 * p[2].y
                    ))
                }
            case .closeSubpath:
                contours.append(current)
                current = []
            @unknown default:
                break
            }
        }
        return contours
    }
}
