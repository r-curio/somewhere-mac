import SwiftUI

/// The right-click menu on a card, or on the picture in the info sheet.
struct ItemMenu: ViewModifier {
    let model: LibraryModel
    let item: Item
    /// Where what was done is said: on what was right-clicked, as a save can be on screen twice.
    let notes: CardNotes

    @State private var chooser: Chooser?
    /// Not observed, so moving over a card doesn't redraw it.
    @State private var pointer = Pointer()

    private final class Pointer { var place: CGPoint? }

    private struct Chooser: Identifiable {
        let id = UUID()
        let kind: OrganiseChooser.Kind
        let ids: Set<UUID>
        let place: CGPoint?

        /// Where the card was clicked, as a tall one's edges can be out of view.
        var anchor: PopoverAttachmentAnchor {
            .rect(place.map { .rect(CGRect(origin: $0, size: CGSize(width: 1, height: 1))) } ?? .bounds)
        }
    }

    func body(content: Content) -> some View {
        content
            .onContinuousHover { if case .active(let place) = $0 { pointer.place = place } }
            .contextMenu {
                let ids = model.targets(of: item.id)
                if ids.count == 1 { Button("Open") { model.open(item.id) } }
                if item.isTrashed {
                    Button(ids.count == 1 ? "Put back" : "Put \(ids.count) back") { model.putBack(ids) }
                } else {
                    let areFavorites = model.areFavorites(ids)
                    Button(areFavorites ? "Remove from Favorites" : "Add to Favorites") {
                        model.toggleFavorites(ids)
                        notes.show(
                            areFavorites ? String(localized: "Removed from Favorites") : String(localized: "Added to Favorites"),
                            icon: areFavorites ? .starLine : .starFill, on: ids
                        )
                    }
                    Button("Spaces") { chooser = Chooser(kind: .spaces, ids: ids, place: pointer.place) }
                    if model.areSortedByAI(ids) {
                        Button("Put back in Unsorted") {
                            model.putBackInUnsorted(ids)
                            notes.show(String(localized: "Put back in Unsorted"), icon: .inboxLine, on: ids)
                        }
                    }
                    Button("Tags") { chooser = Chooser(kind: .tags, ids: ids, place: pointer.place) }
                }
                if ids.count == 1 {
                    ItemFileActions(model: model, item: item) { notes.show(SomewhereCopyButton.done, on: [item.id]) }
                } else if item.isTrashed {
                    Button("Delete \(ids.count)") { model.confirmDelete(ids) }
                } else {
                    Button("Move \(ids.count) to Trash") { model.confirmTrash(ids) }
                }
            }
            .popover(item: $chooser, attachmentAnchor: chooser?.anchor ?? .rect(.bounds), arrowEdge: .bottom) { shown in
                OrganiseChooser(model: model, kind: shown.kind, ids: shown.ids, sorts: true) { chooser = nil }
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
            ItemCopies(model: model, item: item, original: original, copied: copied)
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

/// The saved file, and for a picture the words in it.
struct ItemCopies: View {
    let model: LibraryModel
    let item: Item
    let original: URL
    let copied: () -> Void

    var body: some View {
        Button(item.type == .link || TextBackfill.isPicture(original.lastPathComponent) ? "Copy picture" : "Copy") {
            if ItemPasteboard.copyFile(at: original) { copied() }
        }
        if TextBackfill.isRead(item) {
            Button("Copy text", action: copyText).disabled(!item.mayHaveWordsInPicture)
        }
    }

    /// A picture whose words haven't been read yet is read first.
    private func copyText() {
        if let words = item.words {
            if ItemPasteboard.copy(words) { copied() }
        } else if let store = model.store {
            Task {
                guard let words = await TextBackfill.text(of: item, in: store) else { return ItemPasteboard.couldNotCopy() }
                if words.isEmpty {
                    CapturePanels.showMessage(String(localized: "No text in this picture"))
                } else if ItemPasteboard.copy(words) {
                    copied()
                }
            }
        }
    }
}

extension Item {
    /// Its own words, or else the ones read in its picture.
    var words: String? { [text, ai.ocrText].compactMap(\.self).first { !$0.isEmpty } }

    /// A picture with words to copy, or one that hasn't been read yet.
    var mayHaveWordsInPicture: Bool { TextBackfill.isRead(self) && (words != nil || ai.ocrText == nil) }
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

    static func couldNotCopy() { CapturePanels.showMessage(String(localized: "Couldn’t copy that")) }

    private static func report(_ worked: Bool) -> Bool {
        if !worked { couldNotCopy() }
        return worked
    }
}
