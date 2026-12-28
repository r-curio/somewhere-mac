import SwiftUI

// Every animation in the app. Feedback is quick and stays where the pointer is, things leave faster than
// they arrive, and what moves settles without bouncing. With Reduce Motion things fade instead of moving,
// so what happened still shows. `SomewhereMotion` has the times.

extension Animation {
    /// Fills and outlines under the pointer.
    static let somewherePress = Animation.easeOut(duration: SomewhereMotion.press)
    /// One thing giving way to another in the same spot.
    static let somewhereQuick = Animation.easeOut(duration: SomewhereMotion.quick)
    static let somewhereArrive = Animation.easeOut(duration: SomewhereMotion.arrive)
    static let somewhereLeave = Animation.easeIn(duration: SomewhereMotion.leave)
    /// Things making room for each other. A spring, so a change halfway carries on from where things are.
    static let somewhereMove = Animation.smooth(duration: SomewhereMotion.move)
    /// The small bounce of something being done: a star filling, a tick.
    static let somewhereDone = Animation.bouncy(duration: SomewhereMotion.move)
}

// MARK: - Coming and going

/// Fades while growing from almost its own size, or sliding in from a short way off.
private struct Arrival: Transition {
    var scale = SomewhereMotion.arrivalScale
    var anchor = UnitPoint.center
    var offset = CGSize.zero

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(Appearance(isHere: phase.isIdentity, scale: scale, anchor: anchor, offset: offset))
    }
}

/// An icon or a word giving way to another. The blur hides that there are two for a moment.
private struct Swap: Transition {
    var scale: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .blur(radius: phase.isIdentity ? 0 : SomewhereMotion.swapBlur)
            .modifier(Appearance(isHere: phase.isIdentity, scale: scale))
    }
}

/// How something looks before it has arrived and once it has left. With Reduce Motion it only fades.
private struct Appearance: ViewModifier {
    let isHere: Bool
    var scale: CGFloat = 1
    var anchor = UnitPoint.center
    var offset = CGSize.zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isPlain = isHere || reduceMotion
        content
            .scaleEffect(isPlain ? 1 : scale, anchor: anchor)
            .offset(isPlain ? .zero : offset)
            .opacity(isHere ? 1 : 0)
    }
}

@MainActor
extension AnyTransition {
    /// These carry their own times, so they play whatever made the change.
    private static func timed(_ transition: some Transition, arriving: Animation = .somewhereArrive) -> AnyTransition {
        .asymmetric(
            insertion: AnyTransition(transition).animation(arriving),
            removal: AnyTransition(transition).animation(.somewhereLeave)
        )
    }

    /// Something laid over the window or the grid. One made of several layers, such as a sheet on its own
    /// background, goes in a `compositingGroup` first, or each layer shows the ones behind it halfway.
    static var somewhereFade: AnyTransition { timed(.opacity) }

    /// A card, a chip or a row joining the others, or a sheet opening from `anchor`.
    static func somewhereGrow(from anchor: UnitPoint = .center) -> AnyTransition { timed(Arrival(anchor: anchor)) }

    /// A bar or a panel coming a short way from the edge it belongs to.
    static func somewhereRise(from edge: Edge) -> AnyTransition {
        let distance = SomewhereSpacing.s4
        let offset = switch edge {
        case .top: CGSize(width: 0, height: -distance)
        case .bottom: CGSize(width: 0, height: distance)
        case .leading: CGSize(width: -distance, height: 0)
        case .trailing: CGSize(width: distance, height: 0)
        }
        return timed(Arrival(scale: 1, offset: offset))
    }

    /// One icon becoming another where it is.
    static var somewhereSwap: AnyTransition { timed(Swap(scale: SomewhereMotion.swapScale), arriving: .somewhereDone) }
}

// MARK: - Moving

private struct LayoutAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation?
    let value: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Fades the view in again each time `value` changes, for when all of it has been replaced. The old one is
/// gone at once, so nothing is ever drawn twice or has to be waited for.
private struct FadesIn<Value: Equatable & Sendable>: ViewModifier {
    let value: Value

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: SomewhereOpacity.full, trigger: value) { view, opacity in
            view.opacity(opacity)
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(.zero)
                LinearKeyframe(SomewhereOpacity.full, duration: SomewhereMotion.fade, timingCurve: .easeOut)
            }
        }
        // Inside something that is moving, such as the sheet as a filter row comes in, it would be skipped.
        .transaction(value: value) { $0.animation = nil }
    }
}

extension View {
    /// Moves everything in the view to its new place when `value` changes. With Reduce Motion it is there at once.
    func animatesLayout(_ animation: Animation? = .somewhereMove, with value: some Equatable) -> some View {
        modifier(LayoutAnimation(animation: animation, value: value))
    }

    /// In a stack, since a modifier on one of several views, or on one with a new id, starts over with each
    /// of them and would never see `value` change.
    func fadesIn(with value: some Equatable & Sendable) -> some View { ZStack { self }.modifier(FadesIn(value: value)) }

    /// Shakes its head each time `count` goes up: what was just asked for couldn't be done.
    func shakes(with count: Int) -> some View { modifier(Shake(count: count)) }
}

/// For what belonged to something no longer shown: it is gone at once, whatever its own transition.
@MainActor func withoutAnimation(_ change: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
}

private struct Shake: ViewModifier {
    let count: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isStill = reduceMotion
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: count) { view, offset in
            view.offset(x: isStill ? .zero : offset)
        } keyframes: { _ in
            KeyframeTrack {
                for offset in SomewhereMotion.shake {
                    CubicKeyframe(offset, duration: SomewhereMotion.shakeStep)
                }
            }
        }
    }
}

// MARK: - Answering the pointer

/// What every button does under the pointer: its fill fades in, and it gives a little when it is pressed.
private struct PointerAnswer: ViewModifier {
    let isPressed: Bool
    let isHovered: Bool
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .animation(.somewherePress, value: isPressed)
            .animation(.somewherePress, value: isHovered)
            .animation(.somewherePress, value: isEnabled)
    }
}

extension View {
    func answersPointer(isPressed: Bool = false, isHovered: Bool = false, scale: CGFloat = SomewhereMotion.pressedScale) -> some View {
        modifier(PointerAnswer(isPressed: isPressed, isHovered: isHovered, scale: scale))
    }
}

/// For something drawn by its own label, such as a tag or a round button: it only gives and dims when pressed.
struct SomewherePressStyle: ButtonStyle {
    var scale = SomewhereMotion.pressedScale

    func makeBody(configuration: Configuration) -> some View {
        SomewherePressBody(configuration: configuration, scale: scale)
    }
}

private struct SomewherePressBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .opacity(isEnabled && !configuration.isPressed ? SomewhereOpacity.full : SomewhereOpacity.muted)
            .answersPointer(isPressed: configuration.isPressed, scale: scale)
    }
}

extension ButtonStyle where Self == SomewherePressStyle {
    static var somewherePress: SomewherePressStyle { SomewherePressStyle() }
    /// For a button that is a single icon.
    static var somewhereIconPress: SomewherePressStyle { SomewherePressStyle(scale: SomewhereMotion.pressedIconScale) }
}
