import CryptoKit
import Foundation
import Observation
import os

/// What the search model is given of one save's words.
struct SaveWords: Equatable, Sendable {
    let title: String
    /// A long text is cut into parts, each found for what it says itself. Empty for a save with no words of its own.
    let parts: [String]

    /// About as much as two or three paragraphs.
    static let partLength = 1_300
    static let maxParts = 80
    private static let maxPictureWords = 8_000

    /// `page` is what the page behind a link, or a PDF, says. What Vision saw in a picture isn't here: the model
    /// looks at the picture itself.
    init(_ item: Item, page: String? = nil) {
        title = SearchMatch.singleLine(item.title)
        let own = [item.tags.joined(separator: ", "), item.text, item.note, item.summary, item.ai.ocrText.map { String($0.prefix(Self.maxPictureWords)) }]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        var parts = Self.parts(of: own) + Self.parts(of: page ?? "")
        if parts.isEmpty, !title.isEmpty { parts = ["none"] }
        self.parts = Array(parts.prefix(Self.maxParts))
    }

    /// The same for the same words, to tell whether they have to be read again.
    var stamp: String {
        SHA256.hash(data: Data(([title] + parts).joined(separator: "\0").utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Cut between lines where it can be, else between words. Chinese and Japanese have no spaces to cut at.
    static func parts(of text: String) -> [String] {
        var parts: [String] = [], part = "", length = 0
        func finish() {
            let words = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !words.isEmpty { parts.append(words) }
            part = ""
            length = 0
        }
        for line in text.split(whereSeparator: \.isNewline) {
            var line = line, count = line.count
            if length + count > partLength, length > partLength / 2 || count <= partLength { finish() }
            while length + count > partLength {
                let end = line.index(line.startIndex, offsetBy: partLength - length)
                let cut = line[..<end].lastIndex(where: \.isWhitespace) ?? end
                part += line[..<cut]
                finish()
                line = line[cut...]
                count = line.count
                if parts.count >= maxParts { return parts }
            }
            part += line + "\n"
            length += count + 1
        }
        finish()
        return parts
    }
}

/// How far reading the library for search has come, for Settings.
@MainActor @Observable
final class ReadingProgress {
    static let shared = ReadingProgress()
    /// Saves still to read, out of all. `nil` when it is done.
    fileprivate(set) var left: (count: Int, total: Int)?
}

/// Gives every save's words and picture to the search model, newest first, and again when its words change. What
/// comes out is kept beside the index, so each is only read once. While the Mac saves power, older saves wait.
@MainActor
final class SaveReading: BackgroundWork {
    private let store: LibraryStore
    private let index: LibraryIndex
    private let model: any MeaningModel
    private let defaults: UserDefaults
    private let progress: ReadingProgress
    private let didRead: @MainActor () -> Void
    private let isSavingPower: @MainActor () -> Bool
    private(set) var task: Task<Void, Never>?
    private var isStopped = false
    /// The library changed while it was at work.
    private var needsAnotherLook = false
    private var wasOn: Bool
    private var observers: [any NSObjectProtocol] = []
    /// Pictures and words the model couldn't read. Tried again the next time the window opens.
    private var failed: Set<UnreadSave> = []

    private let logger = Logger(subsystem: "com.rcurio.Nen", category: "SearchModel")

    /// `didRead` is called every so often while it is at work, and at the end.
    init(
        store: LibraryStore, index: LibraryIndex, model: any MeaningModel, defaults: UserDefaults = .standard,
        progress: ReadingProgress = .shared, isSavingPower: @escaping @MainActor () -> Bool = { PowerSaving.isOn },
        didRead: @escaping @MainActor () -> Void = {}
    ) {
        self.store = store
        self.index = index
        self.model = model
        self.defaults = defaults
        self.progress = progress
        self.didRead = didRead
        self.isSavingPower = isSavingPower
        wasOn = defaults.isOnByDefault(WordMeaning.settingKey)
        observers = [NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingMayHaveChanged() }
        }]
        // What had to wait can go on.
        for name in PowerSaving.changes {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.start() }
            })
        }
    }

    private var isOn: Bool { defaults.isOnByDefault(WordMeaning.settingKey) }

    private func settingMayHaveChanged() {
        let isOn = isOn
        guard isOn != wasOn else { return }
        wasOn = isOn
        // Turning it off is noticed between two saves.
        if isOn { start() }
    }

    func update(with items: [Item]) { start() }

    func stop() {
        isStopped = true
        task?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        progress.left = nil
    }

    private func start() {
        guard !isStopped, isOn else { return }
        guard task == nil else {
            needsAnotherLook = true
            return
        }
        task = Task(priority: .utility) {
            repeat {
                needsAnotherLook = false
                await readAll()
            } while needsAnotherLook && !Task.isCancelled && isOn
            progress.left = nil
            task = nil
        }
    }

    private func hasToWait(_ save: UnreadSave) -> Bool {
        save.createdAt < .now - PowerSaving.stillNew && isSavingPower()
    }

    private func readAll() async {
        let index = index
        let (unread, total) = await Task.detached(priority: .utility) { (try? index.unreadSaves()) ?? ([], 0) }.value
        let saves = unread.filter { !failed.contains($0) && !hasToWait($0) }
        guard !saves.isEmpty else { return }
        var lastTold = ContinuousClock.now
        for (done, save) in saves.enumerated() {
            // Something new goes before a long line of older ones.
            guard !Task.isCancelled, isOn, !needsAnotherLook else { break }
            if hasToWait(save) { continue }
            progress.left = (saves.count - done, max(total, saves.count))
            do {
                try await Self.read(save, in: store, with: model, into: index)
            } catch is CancellationError {
                break
            } catch {
                logger.error("Could not read \(save.id) for search: \(error)")
                failed.insert(save)
            }
            if lastTold.duration(to: .now) > .seconds(10) {
                didRead()
                lastTold = .now
            }
        }
        didRead()
    }

    nonisolated private static func read(_ save: UnreadSave, in store: LibraryStore, with model: any MeaningModel, into index: LibraryIndex) async throws {
        // Gone since, or not readable now: the index leaves it out too when it catches up.
        guard let item = try? store.item(id: save.id) else { return }
        if let source = save.words {
            let words = SaveWords(item, page: store.pageWords(of: item.id))
            // Most edits, such as filing it in a Space, change none of its words.
            if try index.wordsStamp(of: item.id) == words.stamp {
                try index.keepWords(nil, stamp: words.stamp, source: source, of: item.id)
            } else {
                let found = words.parts.isEmpty ? [] : try await model.meanings(ofWords: words.parts, title: words.title)
                try index.keepWords(found, stamp: words.stamp, source: source, of: item.id)
            }
        }
        if save.needsPicture {
            guard let picture = store.cardPicture(for: item) else { throw CocoaError(.fileReadNoSuchFile) }
            try index.keepPicture(try await model.meaning(ofPictureAt: picture.url), of: item.id)
        }
    }
}
