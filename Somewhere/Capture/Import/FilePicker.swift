import AppKit
import ImageIO
import UniformTypeIdentifiers

/// "Add files": lets the user choose files and saves them the way a drop would.
@MainActor
enum FilePicker {
    /// The kinds of file Somewhere can save.
    static let contentTypes = (CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])
        .compactMap(UTType.init).filter { $0.conforms(to: .image) } + [.svg, .pdf, .movie, .plainText]

    static func addFiles(to model: LibraryModel) {
        guard let store = model.store else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = contentTypes
        panel.prompt = String(localized: "Add")
        let save: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK else { return }
            DropImporter.importFiles(panel.urls, to: model.importTarget(store: store))
        }
        if let window = NSApp.windows.first(where: { $0.contentView is LibraryDropView }) {
            panel.beginSheetModal(for: window, completionHandler: save)
        } else {
            panel.begin(completionHandler: save)
        }
    }
}

extension LibraryModel {
    /// A row takes what is dropped on it. Anything else goes into the Space being shown, so it
    /// appears where you are, else to Unsorted.
    func importTarget(row: LibrarySection? = nil, store: LibraryStore) -> DropImporter.Target {
        guard case .space(let id) = row ?? section else {
            return DropImporter.Target(destination: .inbox, store: store)
        }
        let name = spaces.first { $0.id == id }?.name
        return DropImporter.Target(destination: .space(id), spaceName: name, store: store)
    }
}
