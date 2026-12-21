import SwiftUI

/// Draws an empty place's scene with the grid's own cards. Its pieces answer the pointer and spring
/// back, each turning as it goes. The first time, they arrive one after another.
struct EmptySceneView: View {
    let scene: EmptyScene
    /// Where the pointer is, from the scene's top left at full scale. `nil` while it is away.
    let pointer: CGPoint?
    let scale: CGFloat
    /// Shows the scene at rest and nothing moves.
    let isStill: Bool
    /// Starts with every piece in place, for a scene that has been seen already.
    let hasLanded: Bool

    /// How many pieces have arrived, counted from the back.
    @State private var arrived = 0
    /// Whether pieces that wait in sight have faded in.
    @State private var isShown = false

    private static let growing = Animation.spring(response: 0.48, dampingFraction: 0.65)
    private static let arriving = Animation.easeOut(duration: 0.3)

    var body: some View {
        let poses = scene.poses(pointer: isStill ? nil : pointer)
        let giving = animation(scene.kind.giving), turning = animation(scene.kind.turning)
        let isSettled = isStill || hasLanded
        ZStack {
            ForEach(scene.pieces) { piece in
                let isIn = isSettled || piece.entry == EmptyScene.Pose() || piece.id < arrived
                let pose = isIn ? poses[piece.id] : piece.entry
                let isSeen = isSettled || (scene.kind.waitsInSight ? isShown : isIn)
                EmptyScenePiece(piece: piece, pose: pose, hasStar: scene.kind == .favorites, isStill: isStill)
                    .animation(turning) { $0.rotationEffect(.degrees(piece.tilt + pose.turn)) }
                    .animation(isStill ? nil : Self.growing) { $0.scaleEffect(pose.scale) }
                    .animation(giving) { $0.offset(pose.offset) }
                    .animation(isStill ? nil : Self.arriving) { $0.opacity(isSeen ? 1 : 0) }
                    .position(piece.centre)
                    .zIndex(pose.isForward ? 1 : 0)
            }
        }
        .frame(width: scene.size.width, height: scene.size.height)
        .scaleEffect(scale)
        .frame(width: scene.size.width * scale, height: scene.size.height * scale)
        // A picture only. Clicks and drops go to what is underneath, and the title says what there is to say.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !isSettled else {
                // Nothing is left to arrive, should Reduce Motion be turned off while this is showing.
                isShown = true
                arrived = scene.pieces.count
                return
            }
            isShown = true
            let (wait, gap) = scene.kind.arrival
            do {
                try await Task.sleep(for: wait)
                for piece in scene.pieces where piece.entry != EmptyScene.Pose() {
                    arrived = piece.id + 1
                    try await Task.sleep(for: gap)
                }
            } catch {}
        }
    }

    private func animation(_ spring: EmptyScene.Spring) -> Animation? {
        isStill ? nil : .spring(response: spring.response, dampingFraction: spring.damping)
    }
}

/// One piece of a scene, as it looks before it is moved: a save, a blank sheet, a tag or a Space's name.
private struct EmptyScenePiece: View {
    let piece: EmptyScene.Piece
    let pose: EmptyScene.Pose
    /// Saves here can wear the star.
    let hasStar: Bool
    let isStill: Bool

    private static let washing = Animation.spring(response: 0.5, dampingFraction: 1)
    private static let starring = Animation.spring(response: 0.39, dampingFraction: 0.47)
    /// The star turns this far as it lands.
    private static let starTurn: Double = -70

    var body: some View {
        switch piece.content {
        case .save(let item, let picture):
            ItemCard(item: item, picture: picture, width: piece.size.width)
                .overlay {
                    cardShape.fill(SomewhereColor.sheet)
                        .animation(isStill ? nil : Self.washing) { $0.opacity(pose.wash) }
                }
                .overlay(alignment: .topTrailing) {
                    if hasStar {
                        StarMark()
                            .animation(isStill ? nil : Self.starring) {
                                $0.scaleEffect(pose.isStarred ? 1 : 0).rotationEffect(.degrees(pose.isStarred ? 0 : Self.starTurn))
                            }
                            .padding(.top, SomewhereSpacing.s3)
                            // Beside the mark that says a video plays, not over it.
                            .padding(.trailing, item.type == .video ? SomewhereSpacing.s3 + SomewhereSpacing.s5 + SomewhereSpacing.s2 : SomewhereSpacing.s3)
                    }
                }
        case .sheet:
            cardShape.fill(SomewhereColor.bg)
                .overlay(cardShape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline))
                .frame(width: piece.size.width, height: piece.size.height)
        case .tag(let name, let count):
            TagRow(name: name, count: count, isLit: pose.isLit, isStill: isStill)
                .frame(width: piece.size.width, height: piece.size.height)
        case .space(let icon, let name, let count):
            HStack(spacing: SomewhereSpacing.s2) {
                SomewhereIcon(icon, size: SomewhereIconSize.regular)
                    .foregroundStyle(SomewhereColor.brand)
                Text(name)
                    .somewhereText(SomewhereTextStyle.base.weight(.medium))
                    .foregroundStyle(SomewhereColor.text)
                Text(count, format: .number)
                    .somewhereText(.base)
                    .foregroundStyle(SomewhereColor.textMuted)
            }
            .lineLimit(1)
            .fixedSize()
            .frame(height: piece.size.height)
        }
    }
}

/// The mark a chosen save wears in Favorites.
private struct StarMark: View {
    var body: some View {
        SomewhereIcon(.starFill, size: SomewhereIconSize.nested)
            .foregroundStyle(SomewhereColor.text)
            .frame(width: SomewhereSpacing.s6, height: SomewhereSpacing.s6)
            .background(Circle().fill(SomewhereColor.bg))
            .overlay(Circle().strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline))
    }
}

/// A tag with how many saves have it, as the Tags page lists them. Lit, it takes the brand's colour.
private struct TagRow: View {
    let name: String
    let count: Int
    let isLit: Bool
    let isStill: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        HStack(spacing: SomewhereSpacing.s2) {
            SomewhereIcon(.hashtagLine, size: SomewhereIconSize.menuArrow)
            Text(name)
                .somewhereText(SomewhereTextStyle.base.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(count, format: .number)
                .somewhereText(.base)
                .opacity(isLit ? SomewhereOpacity.muted : SomewhereOpacity.full)
                .foregroundStyle(isLit ? SomewhereColor.onDark : SomewhereColor.textMuted)
        }
        .lineLimit(1)
        .foregroundStyle(isLit ? SomewhereColor.onDark : SomewhereColor.text)
        .padding(.horizontal, SomewhereSpacing.s3)
        .frame(maxHeight: .infinity)
        .background(shape.fill(isLit ? SomewhereColor.brand : SomewhereColor.bg))
        .overlay(shape.strokeBorder(isLit ? SomewhereColor.brand : SomewhereColor.border, lineWidth: SomewhereStroke.hairline))
        .animation(isStill ? nil : .easeOut(duration: SomewhereMotion.quick), value: isLit)
    }
}
