import SwiftUI

/// Redraws a view when `scripts/hot-reload` puts new code into the running app. Add
/// `@HotReload() private var hotReload` to any view that should show edits as they are saved.
/// It does nothing outside debug builds.
#if DEBUG
@MainActor @propertyWrapper struct HotReload: DynamicProperty {
    @ObservedObject private var reloads = Reloads.shared

    var wrappedValue: Self { self }

    /// Connects to InjectionNext, only when started by `scripts/hot-reload`.
    static func start() {
        guard let path = ProcessInfo.processInfo.environment["SOMEWHERE_HOT_RELOAD_BUNDLE"] else { return }
        if Bundle(path: path)?.load() != true { print("Hot reload could not load \(path)") }
    }

    @MainActor private final class Reloads: ObservableObject {
        static let shared = Reloads()
        @Published private var count = 0

        private init() {
            // Posted on the main thread once the new code is in place.
            NotificationCenter.default.addObserver(
                forName: Notification.Name("INJECTION_BUNDLE_NOTIFICATION"), object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated { Reloads.shared.count += 1 }
            }
        }
    }
}
#else
@MainActor @propertyWrapper struct HotReload: DynamicProperty {
    var wrappedValue: Self { self }
}
#endif
