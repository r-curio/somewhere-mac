import CoreGraphics
import Foundation

/// How the things in the archive box move, from `fall.js` and `hover.js` in `design/empty-states`.
///
/// They fall in once and three prints stay floating above the box, as on the board. When the
/// pointer has been over the box and leaves, the prints settle inside. Coming back lifts them out.
/// Each print is on a spring, so it can turn round at any point.
struct ArchiveBoxMotion {
    /// When the last thing has landed, and how long one slow float takes.
    static let landed = 3.9
    private static let floatPeriod = 6.0
    /// Two floats, then rest.
    private static let rested = landed + floatPeriod * 2

    private struct Spring {
        /// 0 is in the box, 1 is out of it.
        var position = 1.0
        var speed = 0.0
    }

    private(set) var time = 0.0
    private(set) var isHovered = false
    /// Whether the prints are out of the box, or on their way out.
    private(set) var isLifted = true
    private var sinceTurn = 9.0
    private var floating = 1.0
    private var springs: [Int: Spring] = Dictionary(
        uniqueKeysWithValues: ArchiveBoxArt.Item.all.filter { $0.lift != nil }.map { ($0.id, Spring()) }
    )

    /// The finished picture from the board, for Reduce Motion.
    static let still: ArchiveBoxMotion = {
        var motion = ArchiveBoxMotion()
        motion.time = rested
        motion.floating = 0
        return motion
    }()

    /// True when the next frame would look the same, so nothing needs to run.
    var isAtRest: Bool {
        guard time >= Self.landed, !isHovered, sinceTurn > 0.3 else { return false }
        return springs.values.allSatisfy {
            abs($0.speed) < 0.005 && (isLifted ? abs(1 - $0.position) < 0.0005 && floating == 0 : $0.position < 0.0005)
        }
    }

    mutating func hover(_ isOver: Bool) {
        guard isOver != isHovered else { return }
        isHovered = isOver
        // A pointer that only passed by during the fall doesn't empty the air straight after it.
        let lifted = isOver || time < Self.landed
        guard lifted != isLifted else { return }
        isLifted = lifted
        sinceTurn = 0
    }

    mutating func advance(by seconds: Double) {
        // Small steps keep the springs steady whatever the frame rate.
        let count = max(1, Int((seconds / 0.004).rounded(.up))), h = seconds / Double(count)
        for _ in 0..<count {
            time += h
            sinceTurn += h
            let target = isHovered || time < Self.rested - 2 ? 1.0 : 0
            floating += min(max(target - floating, -h / 2), h / 2)
            for item in ArchiveBoxArt.Item.all {
                guard let lift = item.lift, var spring = springs[item.id] else { continue }
                let isReady = sinceTurn >= (isLifted ? lift.upDelay : lift.downDelay)
                let goal = isReady == isLifted ? 1.0 : 0
                // Up has a hair of overshoot. Down has none: paper cushions on air.
                let (stiffness, damping) = isLifted ? (44.0, 10.4) : (52.0, 14.6)
                spring.speed += (stiffness * (goal - spring.position) - damping * spring.speed) * h
                spring.position += spring.speed * h
                if spring.position < 0 { spring = Spring(position: 0, speed: max(0, spring.speed)) }
                springs[item.id] = spring
            }
        }
    }

    /// Where a thing is now, or `nil` before it starts to fall. With more `headroom`
    /// above the picture it falls from further up, so it always starts out of sight.
    func pose(of item: ArchiveBoxArt.Item, headroom: Double = 0) -> SheetPose? {
        let fall = item.fall
        let progress = Self.clamp((time - fall.start) / fall.duration)
        guard progress > 0 else { return nil }
        var pose = item.rest
        if let lift = item.lift, let spring = springs[item.id] {
            pose = lifted(item, lift, spring)
        }

        guard progress < 1 else { return pose }
        // However it is turned, a sheet reaches at most this far down from its middle in this projection.
        let reach = hypot(item.width, item.height) / 2 * 1.5.squareRoot() + 1
        let drop = max(fall.drop, headroom + item.rest.y - ArchiveBoxArt.frame.minY + reach)
        let left = 1 - progress, swing = pow(left, 1.25), w = 2 * .pi * fall.turns * left
        // Paper reaches a steady speed, then the air under it cushions the stop.
        pose.x += fall.sway * sin(w) * swing
        pose.y -= drop * pow(left, item.lift == nil ? 1.45 : 1.9)
        pose.roll += fall.lean * (fall.sway < 0 ? -1 : 1) * cos(w) * swing
        pose.tilt += fall.lean * 0.6 * sin(w * 0.9) * swing
        let curl = cos(w * 1.1) * pow(left, 0.9)
        pose.curlStart += fall.curl.0 * curl
        pose.curlEnd += fall.curl.1 * curl
        return pose
    }

    private func lifted(_ item: ArchiveBoxArt.Item, _ lift: ArchiveBoxArt.Item.Lift, _ spring: Spring) -> SheetPose {
        let (x, home, rest) = (spring.position, lift.home, item.rest)
        // Straight up past the rim first, then out.
        let side = Self.smooth((x - 0.12) / 0.88)
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        var pose = SheetPose(
            x: mix(home.x, rest.x, side), y: mix(home.y, rest.y, x),
            yaw: mix(home.yaw, rest.yaw, side), tilt: mix(home.tilt, rest.tilt, side), roll: mix(home.roll, rest.roll, side),
            curlDirection: rest.curlDirection,
            curlStart: mix(home.curlStart, rest.curlStart, side), curlEnd: mix(home.curlEnd, rest.curlEnd, side),
            isInside: x < 0.5
        )
        // Air bends the sheet against its motion.
        let drag = min(max(spring.speed * 5.5, -16), 16) * min(1, x * 5) * (rest.curlStart < rest.curlEnd ? -1 : 1)
        pose.curlStart += drag
        pose.curlEnd -= drag

        let arriving = Self.smooth((time - item.fall.start - item.fall.duration + 0.5) / 1.6)
        let amount = arriving * Self.smooth(floating) * pow(Self.clamp(x), 3)
        let angle = 2 * .pi * ((time - Self.landed) / Self.floatPeriod + lift.phase)
        pose.x += 1.2 * cos(angle) * amount
        pose.y += lift.float * sin(angle) * amount
        pose.roll += 1.6 * cos(angle) * amount
        pose.curlStart += 3 * sin(angle + 0.8) * amount
        pose.curlEnd -= 3 * sin(angle + 0.8) * amount
        return pose
    }

    private static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }

    private static func smooth(_ value: Double) -> Double {
        let p = clamp(value)
        return p * p * (3 - 2 * p)
    }
}
