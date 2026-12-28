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
                    let areFavorites = model.areFavorites(ids)
                    Button(areFavorites ? "Remove from Favorites" : "Add to Favorites") {
                        model.toggleFavorites(ids)
                        model.cardNotes.show(
                            areFavorites ? String(localized: "Removed from Favorites") : String(localized: "Added to Favorites"),
                            icon: areFavorites ? .starLine : .starFill, on: ids
                        )
                    }
                    Menu("Spaces") { SpaceChoices(model: model, ids: ids, saysSoOnCards: true) }
                }
                if ids.count == 1 {
                    ItemFileActions(model: model, item: item) { model.cardNotes.show(SomewhereCopyButton.done, on: [item.id]) }
                } else if item.isTrashed {
                    Button("Delete \(ids.count)") { model.confirmDelete(ids) }
                } else {
                    Button("Move \(ids.count) to Trash") { model.confirmTrash(ids) }
                }
            }
    }
}

/// A tick beside each Space all the items are in. Choosing one adds or removes them.
struct SpaceChoices: View {
    let model: LibraryModel
    let ids: Set<UUID>
    /// Where nothing else shows which Spaces they are in.
    var saysSoOnCards = false

    var body: some View {
        let items = model.items.filter { ids.contains($0.id) }
        ForEach(model.spaces) { space in
            Toggle(isOn: Binding {
                items.allSatisfy { $0.spaceIDs.contains(space.id) }
            } set: { isMember in
                if isMember { model.moveSelected(ids, toSpace: space.id) } else { model.remove(ids, fromSpace: space.id) }
                if saysSoOnCards { model.cardNotes.show(isIn: isMember, space: space.name, on: ids) }
            }) {
                Label(space.name, icon: space.libraryIcon)
            }
        }
    }
}

/// What can be done with the item's files.
struct ItemFileActions: View {
    let model: LibraryModel
    let item: Item
    /// Something was copied. The menu closes on the way, so whatever opened it says so.
    let copied: () -> Void

    var body: some View {
        if item.type == .link, let url = item.source.url {
            Button("Copy link") { if ItemPasteboard.copy(url.absoluteString) { copied() } }
        }
        if let original = model.store?.originalURL(for: item) {
            Button(item.type == .link ? "Copy picture" : "Copy") { if ItemPasteboard.copyFile(at: original) { copied() } }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([original]) }
        }
        Divider()
        if item.isTrashed {
            Button("Delete") { model.confirmDelete([item.id]) }
        } else {
            Button("Move to Trash") { model.confirmTrash([item.id]) }
        }
    }
}

/// What the Copy button takes: a link's address, the saved file, or the saved words.
enum ItemCopy: Equatable {
    case file(URL)
    case text(String)

    init?(_ item: Item, original: URL?) {
        if item.type == .link, let url = item.source.url {
            self = .text(url.absoluteString)
        } else if let original {
            self = .file(original)
        } else if let text = [item.text, item.title, item.source.url?.absoluteString].compactMap(\.self).first(where: { !$0.isEmpty }) {
            self = .text(text)
        } else {
            return nil
        }
    }

    /// Whether it worked.
    @MainActor func perform() -> Bool {
        switch self {
        case .file(let url): ItemPasteboard.copyFile(at: url)
        case .text(let text): ItemPasteboard.copy(text)
        }
    }
}

/// Each says whether it worked, so a button can say so too. If not, macOS tells the user.
@MainActor
enum ItemPasteboard {
    static func copyFile(at url: URL, to pasteboard: NSPasteboard = .general) -> Bool {
        guard FileManager.default.isReadableFile(atPath: url.path) else { return report(false) }
        // The file for Finder and chat apps, the picture for editors that paste pixels.
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        if let image = NSImage(contentsOf: url), let data = image.tiffRepresentation {
            item.setData(data, forType: .tiff)
        }
        pasteboard.clearContents()
        return report(pasteboard.writeObjects([item]))
    }

    static func copy(_ text: String, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return report(pasteboard.setString(text, forType: .string))
    }

    private static func report(_ worked: Bool) -> Bool {
        if !worked { CapturePanels.showMessage(String(localized: "Couldn’t copy that")) }
        return worked
    }
}
