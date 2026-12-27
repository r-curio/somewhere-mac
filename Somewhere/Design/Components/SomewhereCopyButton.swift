import SwiftUI

/// Whether a control is saying that it did what it says. It goes back by itself.
@MainActor
@Observable
final class Confirmation {
    private(set) var isShown = false
    @ObservationIgnored private var ending: Task<Void, Never>?

    /// Doing it again while it shows starts the time over. `spoken` is for VoiceOver, which can't see the change.
    func show(saying spoken: String, for seconds: TimeInterval = SomewhereMotion.confirmation) {
        isShown = true
        AccessibilityNotification.Announcement(spoken).post()
        ending?.cancel()
        ending = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { isShown = false }
        }
    }
}

/// A button that copies something and says so where it stands: "Copy text" gives way to a tick and
/// "Copied", then comes back. It keeps its width, so nothing beside it moves.
struct SomewhereCopyButton: View {
    let title: String
    var icon: SomewhereIconName?
    var prominence = SomewhereButtonStyle.Prominence.secondary
    /// Whether it worked. Nothing is said to be copied when it isn't.
    let copy: () -> Bool

    @State private var copied = Confirmation()

    var body: some View {
        Button {
            if copy() { copied.show(saying: Self.done) }
        } label: {
            SomewhereSwappingLabel(title: title, icon: icon, other: Self.done, otherIcon: .checkLine, showsOther: copied.isShown)
        }
        .buttonStyle(.somewhere(prominence))
        .accessibilityLabel(title)
    }

    static let done = String(localized: "Copied")
}
