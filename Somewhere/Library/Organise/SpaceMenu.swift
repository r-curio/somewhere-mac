import Observation
import SwiftUI

/// What is being done to a Space in the sidebar.
@MainActor
@Observable
final class SpaceEditing {
    var isCreating = false
    var renaming: UUID?
    var deleting: Space?
    var pickingIcon: UUID?
    var isReordering = false

    var isBusy: Bool { isCreating || renaming != nil || deleting != nil || pickingIcon != nil || isReordering }
}

/// A Space's right-click menu. Does the same as dragging and clicking the icon, for the keyboard
/// and VoiceOver.
struct SpaceMenu: View {
    let model: LibraryModel
    let space: Space
    let editing: SpaceEditing
    let rename: () -> Void

    var body: some View {
        let siblings = SpaceTree.children(of: space.parentID, in: model.spaces).map(\.id)
        let index = siblings.firstIndex(of: space.id) ?? 0
        Button("Rename", action: rename)
        Button("Choose Icon and Color…") { editing.pickingIcon = space.id }
        Divider()
        Button("Move Up") { model.moveSpace(space.id, into: space.parentID, at: index - 1) }.disabled(index == 0)
        Button("Move Down") { model.moveSpace(space.id, into: space.parentID, at: index + 1) }.disabled(index == siblings.count - 1)
        let parents = SpaceTree.children(of: nil, in: model.spaces)
            .filter { $0.id != space.parentID && SpaceTree.canMove(space.id, into: $0.id, in: model.spaces) }
        if !parents.isEmpty {
            Menu("Move Into") {
                ForEach(parents) { parent in
                    Button(parent.name) { model.moveSpace(space.id, into: parent.id, at: .max) }
                }
            }
        }
        if let parent = model.spaces.first(where: { $0.id == space.parentID }) {
            Button("Move Out of “\(parent.name)”") {
                let top = SpaceTree.children(of: nil, in: model.spaces).firstIndex { $0.id == parent.id } ?? 0
                model.moveSpace(space.id, into: nil, at: top + 1)
            }
        }
        Divider()
        Button("Delete") { editing.deleting = space }
    }
}
