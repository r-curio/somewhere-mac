import SwiftUI
import Testing
@testable import Somewhere

@MainActor
struct LibraryScrollViewTests {
    @Test func libraryScrollsNativelyWithAFullSizeHitArea() throws {
        let host = NSHostingView(rootView: LibraryScrollView { Color.white.frame(height: 2400) })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()

        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        let scroll = try #require(findScrollView(in: host))
        let scroller = try #require(scroll.verticalScroller as? LibraryScroller)
        #expect(LibraryScroller.isCompatibleWithOverlayScrollers)
        for style in [NSScroller.Style.overlay, .legacy] {
            scroll.scrollerStyle = style
            scroll.layoutSubtreeIfNeeded()
            #expect(scroller.scrollerStyle == style)
            #expect(scroller.frame.width >= NSScroller.scrollerWidth(for: scroller.controlSize, scrollerStyle: style))
            let start = scroller.rect(for: .knob)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: 1000))
            scroll.reflectScrolledClipView(scroll.contentView)
            #expect(scroller.rect(for: .knob).midY > start.midY)
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    /// Filter menus: no track beside the list, also after the list has changed.
    @Test func floatingScrollbarTakesNoRoom() async throws {
        let host = NSHostingView(rootView: LibraryScrollView(floats: true) { Color.white.frame(height: 2400) })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 228, height: 306), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        for height in [2400.0, 1200, 100, 2400] {
            host.rootView = LibraryScrollView(floats: true) { Color.white.frame(height: height) }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            let scroll = try #require(findScrollView(in: host))
            #expect(scroll.verticalScroller is LibraryScroller)
            #expect(scroll.scrollerStyle == .overlay)
            #expect(scroll.contentView.frame.width == 228)
        }
    }
}
