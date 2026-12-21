#if DEBUG
import AppKit
import SwiftUI

/// Every base control in both sizes, for checking the design system by eye.
/// Debug builds only. Open it with `DesignGalleryWindow.show()` or the previews below.
struct DesignGallery: View {
    @State private var name = ""
    @State private var query = ""
    @State private var tags = ["pricing", "typography", "onboarding"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SomewhereSpacing.s7) {
                VStack(alignment: .leading, spacing: .zero) {
                    Text("Somewhere")
                        .somewhereText(.display)
                        .foregroundStyle(SomewhereColor.text)
                    Text("Calm by default")
                        .somewhereText(.display)
                        .foregroundStyle(SomewhereColor.textSubtle)
                }

                swatches

                ForEach(SomewhereControlSize.allCases, id: \.self) { size in
                    controls(size: size)
                }
            }
            .padding(SomewhereSpacing.s7)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(SomewhereColor.bg)
    }

    private var swatches: some View {
        HStack(spacing: SomewhereSpacing.s3) {
            ForEach(SomewherePalette.all, id: \.name) { token in
                RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)
                    .fill(token.color)
                    .overlay(
                        RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)
                            .strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline)
                    )
                    .frame(width: SomewhereSpacing.s7, height: SomewhereSpacing.s7)
                    .help(token.name)
            }
        }
    }

    private func controls(size: SomewhereControlSize) -> some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s5) {
            Text(size == .regular ? "Regular" : "Small")
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.text)

            HStack(spacing: SomewhereSpacing.s2) {
                Button("Open page") {}
                    .buttonStyle(.somewhere(.primary, size: size))
                Button("Undo") {}
                    .buttonStyle(.somewhere(size: size))
                Button {} label: { Label("Copy text", icon: .copy2Line) }
                    .buttonStyle(.somewhere(size: size))
                Button("Move") {}
                    .buttonStyle(.somewhere(size: size))
                    .disabled(true)
                SomewhereIconButton("More", icon: .more1Line, size: size) {}
                SomewhereIconButton("Close", icon: .closeLine, size: size) {}
            }

            HStack(spacing: SomewhereSpacing.s3) {
                SomewhereSearchField("Search your library", text: $query, size: size)
                SomewhereTextField("Space name", text: $name, size: size)
            }
            .frame(maxWidth: SomewhereContainer.md)

            HStack(spacing: SomewhereSpacing.s2) {
                ForEach(tags, id: \.self) { tag in
                    SomewhereTagChip(tag, size: size) { tags.removeAll { $0 == tag } }
                }
                SomewhereTagChip("side-project", size: size)
            }

            HStack(spacing: SomewhereSpacing.s4) {
                ForEach(SomewhereTheme.allCases, id: \.self) { theme in
                    VStack(alignment: .leading, spacing: SomewhereSpacing.s1 / 2) {
                        SomewhereButtonGroup(isOnWindow: true) {
                            SomewhereGroupButton("New", icon: .addLine) {}
                            SomewhereGroupButton("Hide sidebar", icon: .sidebarLeftLine) {}
                        }
                        .padding(.bottom, SomewhereSpacing.s2)
                        SomewhereSidebarRow(title: "Unsorted", leading: .icon(.hauntedUnsorted), count: 12, showsUnsortedMark: true, size: size)
                        SomewhereSidebarRow(title: "All saves", leading: .icon(.hauntedAllSaves), count: 248, isSelected: true, size: size)
                        SomewhereSidebarRow(title: "Moodboard", leading: .icon(.hauntedFolder), count: 48, size: size)
                        SomewhereSidebarRow(title: "New Space", leading: .icon(.addLine), size: size, isQuiet: true)
                        Button(theme.name) { ThemeStore.shared.theme = theme }
                            .buttonStyle(.somewhere(.primary, size: size))
                            .padding(SomewhereSpacing.s2)
                            .background(RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous).fill(SomewhereColor.sheet))
                    }
                    .padding(SomewhereSpacing.s2)
                    .background(RoundedRectangle(cornerRadius: SomewhereRadius.lg, style: .continuous).fill(theme.window.color))
                    .environment(\.somewhereTheme, theme)
                }
            }
        }
    }
}

/// A debug window that shows the gallery.
@MainActor
enum DesignGalleryWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: CGSize(width: SomewhereContainer.lg, height: SomewhereContainer.md)),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Design gallery"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: DesignGallery())
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

#Preview {
    DesignGallery()
        .frame(width: SomewhereContainer.lg, height: SomewhereContainer.md)
}
#endif
