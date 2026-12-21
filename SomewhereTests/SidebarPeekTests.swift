import CoreGraphics
import Testing
@testable import Somewhere

@MainActor
struct SidebarPeekTests {
    let icon = CGPoint(x: 36, y: 118), grid = CGPoint(x: 600, y: 300), windowButton = CGPoint(x: 36, y: 36)

    private func makePeek(rest: Duration = .milliseconds(10), grace: Duration = .milliseconds(10)) -> SidebarPeek {
        let peek = SidebarPeek(rest: rest, grace: grace)
        peek.frame = CGRect(x: 0, y: 0, width: 72, height: 700)
        return peek
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(80)) }

    @Test func opensOnceThePointerHasRestedAndClosesOnceItHasGone() async throws {
        let peek = makePeek()
        peek.move(to: icon)
        #expect(!peek.isOpen)
        try await waitUntil { peek.isOpen }
        peek.leave()
        #expect(peek.isOpen)
        try await waitUntil { !peek.isOpen }
    }

    @Test func passingOverDoesNothing() async throws {
        let peek = makePeek(rest: .milliseconds(50))
        peek.move(to: icon)
        peek.leave()
        try await settle()
        #expect(!peek.isOpen)
    }

    /// On the way to an icon further down, which would move if the sidebar opened.
    @Test func travellingDownTheStripDoesNothingUntilThePointerSettles() async throws {
        let peek = makePeek(rest: .milliseconds(200))
        for step in 0..<20 {
            peek.move(to: CGPoint(x: 36, y: 118 + CGFloat(step) * 20))
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!peek.isOpen)
        // A small tremble is still resting.
        peek.move(to: CGPoint(x: 38, y: 500))
        try await waitUntil { peek.isOpen }
    }

    @Test func comingBackInTimeKeepsItOpen() async throws {
        let peek = makePeek(grace: .milliseconds(50))
        peek.open()
        peek.move(to: icon)
        peek.leave()
        peek.move(to: icon)
        try await settle()
        #expect(peek.isOpen)
    }

    @Test func clickingAnIconKeepsItFolded() async throws {
        let peek = makePeek(rest: .milliseconds(30))
        peek.move(to: icon)
        peek.clicked()
        peek.move(to: icon)
        try await settle()
        #expect(!peek.isOpen)
        // Until the pointer comes back.
        peek.leave()
        peek.move(to: icon)
        try await waitUntil { peek.isOpen }
    }

    @Test func theWindowButtonsDontOpenIt() async throws {
        let peek = makePeek()
        peek.move(to: windowButton)
        try await settle()
        #expect(!peek.isOpen)
    }

    @Test func staysWhileANameIsTyped() async throws {
        let peek = makePeek()
        peek.open()
        peek.isBusy = true
        peek.move(to: icon)
        peek.leave()
        try await settle()
        #expect(peek.isOpen)
        peek.isBusy = false
        try await waitUntil { !peek.isOpen }
    }

    @Test func staysBehindItsRightClickMenu() async throws {
        let peek = makePeek()
        peek.move(to: icon)
        try await waitUntil { peek.isOpen }
        peek.menuOpened()
        peek.leave()
        try await settle()
        #expect(peek.isOpen)
        peek.menuClosed(pointer: icon)
        try await settle()
        #expect(peek.isOpen)
        peek.menuOpened()
        peek.menuClosed(pointer: grid)
        try await waitUntil { !peek.isOpen }
    }

    @Test func aMenuInTheStripKeepsItFolded() async throws {
        let peek = makePeek(rest: .milliseconds(30))
        peek.move(to: icon)
        peek.menuOpened()
        try await settle()
        #expect(!peek.isOpen)
        peek.menuClosed(pointer: icon)
        peek.move(to: icon)
        try await settle()
        #expect(!peek.isOpen)
    }

    @Test func opensForASaveBeingDragged() async throws {
        let peek = makePeek()
        peek.drag(to: grid)
        try await settle()
        #expect(!peek.isOpen)
        peek.drag(to: icon)
        try await waitUntil { peek.isOpen }
        peek.drag(to: nil)
        try await waitUntil { !peek.isOpen }
    }

    @Test func aPeekLeavesTheSheetWhereItIs() {
        let peek = SidebarFold(openness: 1, docked: 0)
        #expect(peek.width == LibraryMetrics.sidebarWidth && peek.dockedWidth == LibraryMetrics.foldedSidebarWidth)
        #expect(peek.names == 1 && peek.sheetActions == 1)
        #expect(SidebarFold.open.covered == 0 && SidebarFold.folded.covered == 0)
        #expect(peek.covered == LibraryMetrics.sidebarWidth - LibraryMetrics.foldedSidebarWidth)
    }

    @Test func theStripIsAsWideAsTheWindowButtons() {
        #expect(SidebarFold.open.width == LibraryMetrics.sidebarWidth && SidebarFold.open.rowCut == 0)
        #expect(SidebarFold.open.names == 1 && SidebarFold.open.divider == 0 && SidebarFold.open.sheetActions == 0)
        #expect(SidebarFold.folded.names == 0 && SidebarFold.folded.divider == 1 && SidebarFold.folded.sheetActions == 1)
        // The icon is in the middle of the strip, and so are the window buttons.
        let middle = LibraryMetrics.sheetInset + LibraryMetrics.foldedSidebarWidth / 2
        let icon = LibraryMetrics.sheetInset + SidebarFold.folded.rowInset + SomewhereRowSpacing.leading
            + SidebarFold.folded.iconShift + SomewhereIconSize.regular / 2
        #expect(icon == middle)
        #expect(SidebarFold.folded.windowButtonsLeading + LibraryMetrics.windowButtonStep + 6 == middle)
    }
}
