import SwiftUI

/// The right-click menu on a card.
struct ItemMenu: ViewModifier {
    let model: LibraryModel
    let item: Item

    func body(content: Content) -> some View {
        content
            .contextMenu {
                let ids = model.targets(of: item.id)
                if ids.count == 1 { Button("Open") { model.open(item.id) } }
                if item.isTrashed {
                    Button(ids.count == 1 ? "Put back" : "Put \(ids.count) back") { model.putBack(ids) }
                } else {
                    Button(model.areFavorites(ids) ? "Remove from Favorites" : "Add to Favorites") { model.toggleFavorites(ids) }
                    Menu("Spaces") { SpaceChoices(model: model, ids: ids) }
                }
                if ids.count == 1 {
                    ItemFileActions(model: model, item: item)
                } else if item.isTrashed {
                    Button("Delete \(ids.count)…") { model.confirmDelete(ids) }
                } else {
                    Button("Move \(ids.count) to Trash…") { model.confirmTrash(ids) }
                }
            }
    }
}

/// A tick beside each Space all the items are in. Choosing one adds or removes them.
struct SpaceChoices: View {
    let model: LibraryModel
    let ids: Set<UUID>

    var body: some View {
        let items = model.items.filter { ids.contains($0.id) }
        ForEach(model.spaces) { space in
            Toggle(space.name, isOn: Binding {
                items.allSatisfy { $0.spaceIDs.contains(space.id) }
            } set: { isMember in
                if isMember { model.moveSelected(ids, toSpace: space.id) } else { model.remove(ids, fromSpace: space.id) }
            })
        }
    }
}

/// What can be done with the item's files.
struct ItemFileActions: View {
    let model: LibraryModel
    let item: Item

    var body: some View {
        if item.type == .link, let url = item.source.url {
            Button("Copy link") { ItemPasteboard.copy(url.absoluteString) }
        }
        if let original = model.store?.originalURL(for: item) {
            Button(item.type == .link ? "Copy picture" : "Copy") { ItemPasteboard.copyFile(at: original) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([original]) }
        }
        Divider()
        if item.isTrashed {
            Button("Delete…") { model.confirmDelete([item.id]) }
        } else {
            Button("Move to Trash…") { model.confirmTrash([item.id]) }
        }
    }
}

enum ItemPasteboard {
    @MainActor static func copyFile(at url: URL) {
        // The file for Finder and chat apps, the picture for editors that paste pixels.
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        if let image = NSImage(contentsOf: url), let data = image.tiffRepresentation {
            item.setData(data, forType: .tiff)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([item])
    }

    @MainActor static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
