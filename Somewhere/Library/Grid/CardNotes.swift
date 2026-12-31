import SwiftUI

/// What a card says for a moment after something was done to it from a menu, such as "Copied". The menu
/// is gone by then, so the card is the nearest place to say it.
@MainActor
@Observable
final class CardNotes {
    struct Note: Equatable {
        var icon: SomewhereIconName
        var text: String
    }

    private(set) var note: Note?
    private(set) var ids: Set<UUID> = []
    /// How often each was asked for something that can't be done.
    private(set) var refusals: [UUID: Int] = [:]
    @ObservationIgnored private var ending: Task<Void, Never>?

    /// The next note takes the place of the one before, wherever that was.
    func show(_ text: String, icon: SomewhereIconName = .checkLine, on ids: Set<UUID>, for seconds: TimeInterval = SomewhereMotion.confirmation) {
        note = Note(icon: icon, text: text)
        self.ids = ids
        AccessibilityNotification.Announcement(text).post()
        ending?.cancel()
        ending = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self.ids = [] }
        }
    }

    /// They were put in a Space, or taken out of it.
    func show(isIn: Bool, space name: String, on ids: Set<UUID>) {
        show(isIn ? String(localized: "Added to \(name)") : String(localized: "Removed from \(name)"), icon: .folderLine, on: ids)
    }

    func note(on id: UUID) -> Note? { ids.contains(id) ? note : nil }

    /// What was asked of them can't be done, so they shake.
    func refuse(on ids: Set<UUID>) {
        for id in ids { refusals[id, default: 0] += 1 }
    }
}

/// The note in the middle of its card, clear of the marks in the corners. On a card too narrow for the
/// words, the icon says it alone.
struct CardNoteMark: ViewModifier {
    let note: CardNotes.Note?

    func body(content: Content) -> some View {
        content.overlay {
            if let note {
                ViewThatFits(in: .horizontal) {
                    label(note, showsText: true)
                    label(note, showsText: false)
                }
                .padding(SomewhereSpacing.s2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .id(note.text)
                .transition(.somewhereGrow())
            }
        }
    }

    private func label(_ note: CardNotes.Note, showsText: Bool) -> some View {
        HStack(spacing: SomewhereSpacing.s1) {
            SomewhereIcon(note.icon, size: SomewhereIconSize.small)
            if showsText { Text(note.text).somewhereText(SomewhereTextStyle.key.weight(.medium)).lineLimit(1).fixedSize() }
        }
        .foregroundStyle(SomewhereColor.onDark)
        .padding(.horizontal, showsText ? SomewhereSpacing.s3 : (SomewhereControlSize.small.height - SomewhereIconSize.small) / 2)
        .frame(height: SomewhereControlSize.small.height)
        .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.brand))
    }
}
