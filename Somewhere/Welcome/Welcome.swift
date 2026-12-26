import Foundation
import Observation

/// The first steps in a new library, over its window. Each shows one thing to try, and trying it
/// goes on to the next.
@MainActor
@Observable
final class Welcome {
    enum Step: String, CaseIterable {
        case save, screenshot, examples
    }

    /// The step reached, or `finished`. The first isn't kept, so closing the window there is no promise
    /// to come back. The second is: macOS reopens Somewhere when Screen Recording is turned on.
    static let key = "WelcomeStep"
    static let finished = "finished"

    /// `nil` when there is nothing to show.
    private(set) var step: Step?
    /// While the examples are being saved.
    private(set) var isAddingExamples = false

    @ObservationIgnored private let defaults: UserDefaults?
    /// How many saves there were at the last read. `nil` before the first.
    @ObservationIgnored private var saves: Int?

    /// Without `defaults` it never opens, as in tests.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    var isOpen: Bool { step != nil }

    /// Called after each read of the library. The first decides whether to open, and a new save after
    /// that means the step worked.
    func libraryRead(_ snapshot: LibrarySnapshot) {
        let before = saves
        saves = snapshot.items.count
        if let before {
            if snapshot.items.count > before, step == .save || step == .screenshot { next() }
            return
        }
        guard let defaults else { return }
        if let kept = defaults.string(forKey: Self.key) {
            step = Step(rawValue: kept)
        } else if snapshot.isUnused {
            step = .save
        } else {
            // Someone who has used Somewhere before, and may empty the library one day.
            finish()
        }
    }

    func next() {
        guard let step else { return }
        switch step {
        case .save: go(to: .screenshot)
        case .screenshot: go(to: .examples)
        case .examples: finish()
        }
    }

    func finish() {
        step = nil
        defaults?.set(Self.finished, forKey: Self.key)
    }

    private func go(to step: Step) {
        self.step = step
        defaults?.set(step.rawValue, forKey: Self.key)
    }

    /// Runs `add` with the buttons off, then closes whether or not it worked.
    func addExamples(_ add: () async -> Void) async {
        guard step == .examples, !isAddingExamples else { return }
        isAddingExamples = true
        await add()
        isAddingExamples = false
        finish()
    }
}

private extension LibrarySnapshot {
    /// Nothing has ever been kept here. A file that can't be read is something.
    var isUnused: Bool { items.isEmpty && trashed.isEmpty && spaces.isEmpty && unreadable.isEmpty }
}

extension LibraryModel {
    /// Saves the examples and opens their Space.
    func addExamples() async {
        guard let store else { return }
        await welcome.addExamples {
            do {
                let space = try await ExampleSpace.add(to: store)
                await reload()
                section = .space(space.id)
            } catch {
                CapturePanels.showMessage(String(localized: "Couldn’t add the examples"))
            }
        }
    }
}
