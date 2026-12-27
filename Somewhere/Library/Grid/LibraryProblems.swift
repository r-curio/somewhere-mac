import AppKit
import SwiftUI

/// In place of the grid when the library has never been read, so it isn't taken for an empty one.
struct LibraryUnreadableView: View {
    let model: LibraryModel

    var body: some View {
        VStack(spacing: SomewhereSpacing.s5) {
            Text("Couldn’t read your library")
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.brand)
                .multilineTextAlignment(.center)
            HStack(spacing: SomewhereSpacing.s2) {
                ShowLibraryButton(model: model)
                TryAgainButton(model: model).buttonStyle(.somewhere(.primary))
            }
        }
        .padding(LibraryMetrics.contentPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A bar over the grid for saves and Spaces that had to be left out, or a library that can no longer be read.
struct LibraryProblemBar: View {
    let model: LibraryModel

    var body: some View {
        let files = model.shownUnreadable
        if model.hasLoaded, model.couldNotLoad {
            bar([String(localized: "Couldn’t read your library")]) {
                ShowLibraryButton(model: model, size: .small)
                TryAgainButton(model: model).buttonStyle(.somewhere(size: .small))
            }
            .transition(.somewhereRise(from: .top))
        } else if !files.isEmpty {
            bar(UnreadableFile.messages(for: files)) {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(files.map(\.url)) }
                    .buttonStyle(.somewhere(size: .small))
                SomewhereIconButton(String(localized: "Hide"), icon: .closeLine, size: .small) { model.hideUnreadable() }
            }
            .transition(.somewhereRise(from: .top))
        }
    }

    private func bar(_ messages: [String], @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: SomewhereSpacing.s2) {
            VStack(alignment: .leading, spacing: .zero) {
                ForEach(messages, id: \.self) { Text($0).somewhereText(.sm).foregroundStyle(SomewhereColor.text) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            buttons()
        }
        .padding(.vertical, SomewhereSpacing.s2)
        .padding(.leading, SomewhereSpacing.s4)
        .padding(.trailing, SomewhereSpacing.s2)
        .background(SomewhereColor.surface, in: cardShape)
        .padding(.horizontal, LibraryMetrics.contentPadding)
        .padding(.top, SomewhereSpacing.s3)
    }
}

private struct TryAgainButton: View {
    let model: LibraryModel

    @State private var isTrying = false
    @State private var failures = 0

    var body: some View {
        Button { Task { await tryAgain() } } label: {
            SomewhereSwappingLabel(title: String(localized: "Try again"), other: String(localized: "Trying"), showsOther: isTrying)
        }
        .disabled(isTrying)
        .shakes(with: failures)
    }

    /// A read can fail too fast to see that anything was tried, so it says so for a moment.
    private func tryAgain() async {
        isTrying = true
        async let pause: Void? = try? Task.sleep(for: .seconds(SomewhereMotion.shortestWait))
        await model.reload()
        _ = await pause
        isTrying = false
        if model.couldNotLoad { failures += 1 }
    }
}

private struct ShowLibraryButton: View {
    let model: LibraryModel
    var size = SomewhereControlSize.regular

    var body: some View {
        Button("Show in Finder") { LibraryFolder.showNearest(to: model.store?.rootURL) }
            .buttonStyle(.somewhere(size: size))
    }
}

/// Asked when the library window can't be opened at all.
enum LibraryOpenFailure {
    enum Answer { case tryAgain, showInFinder, cancel }

    @MainActor
    static func ask() -> Answer {
        let alert = NSAlert()
        alert.messageText = String(localized: "Couldn’t open your library")
        alert.addButton(withTitle: String(localized: "Try again"))
        alert.addButton(withTitle: String(localized: "Show in Finder"))
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1b}"
        // Often opened from the menu bar, with another app in front.
        NSApp.activate(ignoringOtherApps: true)
        return switch alert.runModal() {
        case .alertFirstButtonReturn: .tryAgain
        case .alertSecondButtonReturn: .showInFinder
        default: .cancel
        }
    }
}
