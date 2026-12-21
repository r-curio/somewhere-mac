import CoreGraphics
import Foundation
import Testing
@testable import Somewhere

struct SpaceTreeTests {
    private func space(_ name: String, _ position: Double, in parent: Space? = nil) -> Space {
        Space(name: name, position: position, parentID: parent?.id)
    }

    private func names(_ spaces: [Space]) -> [String] { spaces.map { $0.parentID == nil ? $0.name : "- \($0.name)" } }

    // MARK: - What is shown

    @Test func spacesComeRightAfterTheOneTheyAreIn() {
        let a = space("A", 0), b = space("B", 1)
        let spaces = [space("B2", 1, in: b), space("A1", 0, in: a), b, space("B1", 0, in: b), a]
        #expect(names(SpaceTree.arranged(spaces)) == ["A", "- A1", "B", "- B1", "- B2"])
    }

    /// Two Macs can each put a Space inside the other before they sync.
    @Test func spacesInsideEachOtherBothShow() {
        var a = space("A", 0), b = space("B", 1)
        a.parentID = b.id
        b.parentID = a.id
        #expect(names(SpaceTree.arranged([a, b])) == ["A", "B"])
    }

    @Test func noSpaceIsEverLeftOut() {
        var own = space("Itself", 0)
        own.parentID = own.id
        let lost = Space(name: "Lost", position: 1, parentID: UUID())
        let top = space("Top", 2)
        let middle = space("Middle", 3, in: top)
        let deep = space("Deep", 4, in: middle)
        let inLost = space("In lost", 0, in: lost)
        let shown = SpaceTree.arranged([deep, middle, top, lost, own, inLost])
        #expect(names(shown) == ["Itself", "Lost", "- In lost", "Top", "- Middle", "Deep"])
    }

    @Test func aRingOfThreeAllShow() {
        var a = space("A", 0), b = space("B", 1), c = space("C", 2)
        a.parentID = b.id
        b.parentID = c.id
        c.parentID = a.id
        #expect(names(SpaceTree.arranged([a, b, c])) == ["A", "B", "C"])
    }

    // MARK: - Moving

    @Test func nestingStopsAtOneLevel() {
        let a = space("A", 0), a1 = space("A1", 0, in: a), b = space("B", 1), c = space("C", 2)
        let spaces = [a, a1, b, c]
        #expect(SpaceTree.canMove(b.id, into: a.id, in: spaces))
        #expect(SpaceTree.canMove(a1.id, into: b.id, in: spaces))
        #expect(!SpaceTree.canMove(a.id, into: b.id, in: spaces), "A holds another Space")
        #expect(!SpaceTree.canMove(b.id, into: a1.id, in: spaces), "A1 is nested")
        #expect(!SpaceTree.canMove(b.id, into: b.id, in: spaces))
        #expect(!SpaceTree.canMove(b.id, into: UUID(), in: spaces))
        #expect(SpaceTree.moving(a.id, into: b.id, at: 0, in: spaces) == spaces)
    }

    @Test func movesInOutAndAlong() {
        let a = space("A", 0), a1 = space("A1", 0, in: a), a2 = space("A2", 1, in: a), b = space("B", 1), c = space("C", 2)
        let spaces = [a, a1, a2, b, c]
        #expect(names(SpaceTree.moving(b.id, into: a.id, at: 1, in: spaces)) == ["A", "- A1", "- B", "- A2", "C"])
        #expect(names(SpaceTree.moving(a1.id, into: nil, at: 1, in: spaces)) == ["A", "- A2", "A1", "B", "C"])
        #expect(names(SpaceTree.moving(a.id, into: nil, at: 9, in: spaces)) == ["B", "C", "A", "- A1", "- A2"])
        #expect(names(SpaceTree.moving(a2.id, into: a.id, at: 0, in: spaces)) == ["A", "- A2", "- A1", "B", "C"])
    }

    @Test func removingASpaceLeavesTheOnesInsideInItsPlace() {
        let a = space("A", 0), b = space("B", 1), b1 = space("B1", 0, in: b), b2 = space("B2", 1, in: b), c = space("C", 2)
        #expect(names(SpaceTree.removing(b.id, from: [a, b, b1, b2, c])) == ["A", "B1", "B2", "C"])
        #expect(names(SpaceTree.removing(b1.id, from: [a, b, b1, b2, c])) == ["A", "B", "- B2", "C"])
    }

    // MARK: - Dragging

    /// A (0–40) holding A1 (40–80) and A2 (80–120), then B (120–160) and C (160–200).
    private struct Sidebar {
        let a = Space(name: "A"), b = Space(name: "B"), c = Space(name: "C")
        let a1: Space, a2: Space
        var spaces: [Space] { [a, a1, a2, b, c] }
        var rows: [SpaceDrag.Row] {
            spaces.enumerated().map { index, space in
                SpaceDrag.Row(id: space.id, parent: space.parentID, frame: CGRect(x: 0, y: index * 40, width: 200, height: 40))
            }
        }

        init() {
            a1 = Space(name: "A1", parentID: a.id)
            a2 = Space(name: "A2", parentID: a.id)
        }

        func target(_ space: Space, _ y: CGFloat) -> SpaceDrag.Target? {
            SpaceDrag.target(for: space.id, at: y, rows: rows, spaces: spaces)
        }
    }

    @Test func theMiddleOfARowIsInsideAndItsEdgesAreBeside() {
        let s = Sidebar()
        #expect(s.target(s.c, 140) == .init(parent: s.b.id, index: 0, mark: .inside(s.b.id)))
        #expect(s.target(s.c, 122) == .init(parent: nil, index: 1, mark: .line(y: 120, isNested: false)))
        #expect(s.target(s.c, 158) == .init(parent: nil, index: 2, mark: .line(y: 160, isNested: false)))
        #expect(s.target(s.c, 20) == .init(parent: s.a.id, index: 2, mark: .inside(s.a.id)))
    }

    @Test func nestedRowsTakeASpaceBesideThem() {
        let s = Sidebar()
        #expect(s.target(s.c, 45) == .init(parent: s.a.id, index: 0, mark: .line(y: 40, isNested: true)))
        #expect(s.target(s.c, 75) == .init(parent: s.a.id, index: 1, mark: .line(y: 80, isNested: true)))
        #expect(s.target(s.c, 38) == .init(parent: s.a.id, index: 0, mark: .line(y: 40, isNested: true)))
    }

    @Test func aSpaceThatHoldsOthersStaysAtTheTop() {
        let s = Sidebar()
        #expect(s.target(s.a, 139) == .init(parent: nil, index: 0, mark: .line(y: 120, isNested: false)))
        #expect(s.target(s.a, 141) == .init(parent: nil, index: 1, mark: .line(y: 160, isNested: false)))
    }

    @Test func pastTheEndsMeansTheTopLevel() {
        let s = Sidebar()
        #expect(s.target(s.a2, -30) == .init(parent: nil, index: 0, mark: .line(y: 0, isNested: false)))
        #expect(s.target(s.a2, 500) == .init(parent: nil, index: 3, mark: .line(y: 200, isNested: false)))
        let rows = Array(s.rows.prefix(3))
        let out = SpaceDrag.target(for: s.a2.id, at: 200, rows: rows, spaces: [s.a, s.a1, s.a2])
        #expect(out == .init(parent: nil, index: 1, mark: .line(y: 80, isNested: false)))
    }

    /// Dragging a little and letting go changes nothing, wherever the row is.
    @Test func backWhereItStartedMeansNowhere() {
        let s = Sidebar()
        for (index, space) in s.spaces.enumerated() {
            for y in [1, 20, 39] { #expect(s.target(space, CGFloat(index * 40 + y)) == nil, "\(space.name) at \(y)") }
        }
        // An only child, and the last child of the last Space.
        let parent = Space(name: "Parent"), child = Space(name: "Child", parentID: parent.id)
        let rows = [parent, child].enumerated().map { index, space in
            SpaceDrag.Row(id: space.id, parent: space.parentID, frame: CGRect(x: 0, y: index * 40, width: 200, height: 40))
        }
        #expect(SpaceDrag.target(for: child.id, at: 60, rows: rows, spaces: [parent, child]) == nil)
    }

    @Test func aLoneSpaceHasNowhereToGo() {
        let only = Space(name: "Only")
        #expect(SpaceDrag.target(for: only.id, at: 10, rows: [.init(id: only.id, parent: nil, frame: .zero)], spaces: [only]) == nil)
    }

    // MARK: - Icons

    @Test func iconsAreFoundByNameOrMeaning() {
        #expect(SpaceIcon.matching("").count == SpaceIcon.all.count)
        #expect(SpaceIcon.matching("pal").map(\.icon) == [.hauntedPalette])
        #expect(SpaceIcon.matching("  RECIPE ").map(\.icon) == [.hauntedKitchen])
        #expect(SpaceIcon.matching("travel trip").map(\.icon) == [.hauntedTravel])
        #expect(SpaceIcon.matching("zzz").isEmpty)
        #expect(Set(SpaceIcon.all.map(\.icon)).count == SpaceIcon.all.count)
        #expect(Set(SpaceIcon.all.map(\.name)).count == SpaceIcon.all.count)
        // The names icons had before they were redrawn.
        for old in ["calligraphy", "fork and knife", "shopping cart", "airplane"] {
            #expect(SpaceIcon.matching(old).count == 1, "\(old)")
        }
        #expect(SpaceIcon.matching("ink").map(\.icon) == [.hauntedCalligraphy])
        #expect(SpaceIcon.matching("hello").map(\.icon) == [.hauntedWave])
    }

    /// Spaces keep these names in their files, so a name that goes missing turns its Spaces into folders.
    @Test func savedNamesNeverChange() {
        #expect(SpaceIcon.all.map(\.savedName) == [
            "folder-fill", "star-fill", "heart-fill", "bookmark-fill", "tag-fill", "sparkles-2-fill",
            "lightning-fill", "palette-fill", "brush-2-fill", "calligraphy", "pencil-fill", "font-size-fill",
            "empty-box-fill", "pic-fill", "camera-2-fill", "quote-left-fill", "book-6-fill", "news-fill",
            "bulb-fill", "mortarboard-fill", "briefcase-fill", "hammer-fill", "home-3-fill", "fork-knife-fill",
            "teacup-fill", "leaf-fill", "paw-fill", "shopping-cart-1-fill", "gift-fill", "airplane-fill",
            "map-fill", "car-fill", "film-fill", "music-2-fill", "game-2-fill", "group-fill",
            "wave",
        ])
        for choice in SpaceIcon.all {
            #expect(Space(name: "Saved", icon: choice.savedName).shownIcon == choice.icon)
            #expect(choice.icon.isHaunted)
        }
    }

    @Test func unknownLooksFallBack() {
        let plain = Space(name: "Plain")
        #expect(plain.shownIcon == .hauntedFolder)
        #expect(plain.shownColour == nil)
        let newer = Space(name: "Newer", icon: "from-the-future", colour: "ultraviolet")
        #expect(newer.shownIcon == .hauntedFolder)
        #expect(newer.shownColour == nil)
        #expect(Space(name: "Known", icon: "palette-fill", colour: "teal").shownIcon == .hauntedPalette)
    }
}
