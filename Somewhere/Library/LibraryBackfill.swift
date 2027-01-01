import Foundation
import os

/// Work done on saves in the background while the library window is open.
@MainActor
protocol BackgroundWork: AnyObject {
    /// Call with the library's items whenever they have been read again.
    func update(with items: [Item])
    func stop()
}

/// Gives saves something they lack, new ones and any saved before, such as the words in their pictures.
/// One save at a time and newest first. What it finds is kept, so nothing is done twice. In Low Power Mode, or
/// while the Mac is hot, older saves wait.
@MainActor
final class LibraryBackfill<Value: Sendable>: BackgroundWork {
    struct Work: Sendable {
        /// For the log.
        var name: String
        /// The switches in Settings that need it, each on until it is turned off. It runs while any is on.
        /// What was already found is kept.
        var settingKeys: [String]
        /// Whether this Mac can do it now. Asked before each save, and again every so often.
        var canRun: @MainActor () -> Bool = { true }
        var isNeeded: @MainActor (Item) -> Bool
        /// Given the save and the whole library. `nil` leaves the save for the next time the window opens.
        var make: @Sendable (Item, [Item]) async -> Value?
        /// The save may have changed since, so this must leave alone what the user has written.
        var save: @Sendable (Value, UUID) throws -> Void
        /// Called each time some have been saved.
        var didSave: @MainActor () -> Void = {}
    }

    private let defaults: UserDefaults
    private let work: Work
    private let isSavingPower: @MainActor () -> Bool
    private var items: [Item] = []
    /// Saves dealt with since the window opened. One that failed is tried again next time, and a list
    /// read just before a write can still show what was written as missing.
    private var done: Set<UUID> = []
    private(set) var task: Task<Void, Never>?
    private var checks: Task<Void, Never>?
    private var isStopped = false
    private var wasOn: Bool
    private var observer: (any NSObjectProtocol)?

    /// Every write makes the window read the library again, so what is found is held and written together this often.
    nonisolated private static var writeInterval: Duration { .seconds(10) }
    private let logger = Logger(subsystem: "com.rcurio.Nen", category: "Backfill")

    /// `checkInterval` is how often to look for saves that were not ready before, or a Mac that wasn't.
    init(
        _ work: Work, defaults: UserDefaults = .standard, checkInterval: Duration = .seconds(60),
        isSavingPower: @escaping @MainActor () -> Bool = { PowerSaving.isOn }
    ) {
        self.work = work
        self.isSavingPower = isSavingPower
        self.defaults = defaults
        wasOn = work.settingKeys.contains(where: defaults.isOnByDefault)
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingMayHaveChanged() }
        }
        checks = Task { [weak self] in
            while (try? await Task.sleep(for: checkInterval, tolerance: checkInterval / 4)) != nil {
                guard let self else { return }
                start()
            }
        }
    }

    func update(with items: [Item]) {
        self.items = items
        start()
    }

    func stop() {
        isStopped = true
        task?.cancel()
        checks?.cancel()
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
    }

    private var isOn: Bool { work.settingKeys.contains(where: defaults.isOnByDefault) }

    private func settingMayHaveChanged() {
        let isOn = isOn
        guard isOn != wasOn else { return }
        wasOn = isOn
        // Turning it off is noticed between two saves.
        if isOn { start() }
    }

    private func start() {
        guard !isStopped, task == nil, next() != nil else { return }
        task = Task(priority: .utility) {
            var finished: [UUID: Value] = [:]
            var lastWrite = ContinuousClock.now
            // Looked up afresh each time, so something just saved goes before a long line of older ones.
            while !Task.isCancelled, let item = next() {
                done.insert(item.id)
                if let value = await work.make(item, items) {
                    finished[item.id] = value
                } else if !isOn || !work.canRun() {
                    // It wasn't about this save, so it gets another turn.
                    done.remove(item.id)
                }
                if lastWrite.duration(to: .now) >= Self.writeInterval {
                    await write(finished)
                    finished = [:]
                    lastWrite = .now
                }
            }
            // Also when stopped: the work is done, and writing it is quick.
            await write(finished)
            task = nil
            // The list or the setting may have changed during that last write.
            start()
        }
    }

    /// `nil` too while it is turned off, or can't run.
    private func next() -> Item? {
        guard isOn, let item = items.first(where: { !done.contains($0.id) && work.isNeeded($0) }), work.canRun() else { return nil }
        // The newest comes first, so when this one can wait they all can.
        if item.createdAt < .now - PowerSaving.stillNew, isSavingPower() { return nil }
        return item
    }

    nonisolated private func write(_ values: [UUID: Value]) async {
        guard !values.isEmpty else { return }
        for (id, value) in values {
            do {
                try work.save(value, id)
            } catch {
                logger.error("Could not save the \(self.work.name, privacy: .public) of \(id): \(error)")
            }
        }
        await work.didSave()
        logger.info("Found the \(self.work.name, privacy: .public) of \(values.count) saves")
    }
}

extension UserDefaults {
    /// A switch that is on until it is turned off.
    func isOnByDefault(_ key: String) -> Bool { object(forKey: key) as? Bool ?? true }
}
