import Foundation

/// The two views of the inspector beside the grid.
enum InspectorTab: Hashable, Sendable {
    case info, similar
}

/// The inspector beside the grid: what is known about one save, and the saves like it.
extension LibraryModel {
    /// The save in the inspector, or `nil` when it is closed or the save has since been deleted.
    var inspectedItem: Item? {
        inspectedID.flatMap { id in snapshot.items.first { $0.id == id } ?? snapshot.trashed.first { $0.id == id } }
    }

    /// Shows a save in the inspector. One in the grid is selected there too; one that isn't is
    /// shown on its own, with nothing selected.
    func inspect(_ id: UUID) {
        if visibleItems.contains(where: { $0.id == id }) {
            reveal(id)
        } else {
            selection = []
            cursor = nil
            inspectedID = id
        }
    }

    func closeInspector() {
        clearSelection()
    }

    /// The saves most like `item`. Worked out away from the main thread, as it reads about every save.
    func similar(to item: Item) async -> [Item] {
        let items = snapshot.items, index = index
        return await Task.detached(priority: .userInitiated) {
            SimilarSaves.rank(item, among: items, likeness: (try? index?.embeddings())?.likeness(to: item.id) ?? [:])
        }.value
    }

    func similarKind(of item: Item) -> SimilarKind {
        SimilarKind(item, hasPicture: snapshot.pictures[item.id] != nil)
    }

    /// Turns one kind of save on or off in the similar saves.
    func toggleSimilarKind(_ kind: SimilarKind) {
        similarKinds.formSymmetricDifference([kind])
    }
}
