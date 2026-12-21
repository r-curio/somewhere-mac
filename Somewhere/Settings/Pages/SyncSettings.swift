import AppKit
import SwiftUI

// Sync itself is #5. Until then nothing here may look as if saves leave this Mac.

extension Setting {
    static let syncWithICloud = Setting(
        id: "syncWithICloud", page: .sync, title: String(localized: "Sync with iCloud Drive"),
        summary: String(localized: "Keep the same library on all your Macs"), isAvailable: false
    )
    static let syncStatus = Setting(
        id: "syncStatus", page: .sync, title: String(localized: "Status"),
        summary: String(localized: "See whether everything is synced"), isAvailable: false
    )
    static let syncFrequency = Setting(
        id: "syncFrequency", page: .sync, title: String(localized: "How often to sync"),
        summary: String(localized: "iCloud chooses the best time"), isAvailable: false
    )
    static let conflictingEdits = Setting(
        id: "conflictingEdits", page: .sync, title: String(localized: "Conflicting edits"),
        summary: String(localized: "Which edit to keep when two clash"), isAvailable: false
    )
    static let phoneApp = Setting(
        id: "phoneApp", page: .sync, title: String(localized: "iPhone app"),
        summary: String(localized: "Save things from your phone"), isAvailable: false
    )
    static let libraryLocation = Setting(
        id: "libraryLocation", page: .sync, title: String(localized: "Library location"),
        summary: String(localized: "On this Mac"), keywords: String(localized: "files folder Finder")
    )
    static let exportLibrary = Setting(
        id: "exportLibrary", page: .sync, title: String(localized: "Export library"),
        summary: String(localized: "Save a copy of everything as files"), keywords: String(localized: "backup"), isAvailable: false
    )

    static let sync = [syncWithICloud, syncStatus, syncFrequency, conflictingEdits, phoneApp, libraryLocation, exportLibrary]
}

struct SyncSettings: View {
    @State private var couldNotShow = false

    var body: some View {
        Group {
            SettingsSection(String(localized: "iCloud")) {
                SettingRow(.syncWithICloud) { SomewhereSwitch(Setting.syncWithICloud.title, isOn: .constant(false)) }
                SettingRow(.syncStatus) { SettingNote(String(localized: "Coming later")) }
                SettingRow(.syncFrequency) { SomewhereMenuValue(String(localized: "Automatic")) }
                SettingRow(.conflictingEdits) { SomewhereMenuValue(String(localized: "Newest")) }
                SettingRow(.phoneApp) { SettingNote(String(localized: "Coming later")) }
            }
            SettingsSection(String(localized: "Library")) {
                SettingRow(.libraryLocation) {
                    Button("Show in Finder") { couldNotShow = !LibraryFolder.show() }.buttonStyle(.somewhere())
                }
                SettingRow(.exportLibrary) { Button("Export") {}.buttonStyle(.somewhere()) }
            }
            SettingsSection(String(localized: "What will sync")) { SyncTable() }
        }
        .alert("Couldn’t open the library folder", isPresented: $couldNotShow) {}
    }
}

enum LibraryFolder {
    /// Opens the library in use in Finder. False if it couldn't, as when the folder has been moved.
    static func show(
        at root: URL? = try? LibraryStore.currentRootURL(),
        open: (URL) -> Bool = { NSWorkspace.shared.open($0) }
    ) -> Bool {
        guard let root else { return false }
        return open(root)
    }
}

/// Something Somewhere keeps, and whether it is in the library folder, the only thing that will sync.
/// docs/library-format.md says what the folder holds.
enum SyncedData: CaseIterable {
    case library, searchIndex, settings, collapsedSpaces

    var title: String {
        switch self {
        case .library: String(localized: "Saves, Spaces and tags")
        case .searchIndex: String(localized: "Search index")
        case .settings: String(localized: "Settings and shortcuts")
        case .collapsedSpaces: String(localized: "Collapsed Spaces")
        }
    }

    var willSync: Bool { self == .library }
}

private struct SyncTable: View {
    var body: some View {
        // Narrower columns in a small window, to leave room for the names.
        ViewThatFits(in: .horizontal) {
            rows(columnWidth: SomewhereSpacing.s9 * 2)
            rows(columnWidth: SomewhereSpacing.s9)
        }
    }

    private func rows(columnWidth: CGFloat) -> some View {
        VStack(spacing: .zero) {
            row(columnWidth: columnWidth) {
                Color.clear.frame(height: .zero)
            } thisMac: {
                heading(String(localized: "This Mac"))
            } otherDevices: {
                heading(String(localized: "Your other devices"))
            }
            .accessibilityHidden(true)
            ForEach(SyncedData.allCases, id: \.self) { data in
                row(columnWidth: columnWidth) {
                    Text(data.title)
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.text)
                } thisMac: {
                    SyncTick()
                } otherDevices: {
                    if data.willSync { SyncTick() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    data.willSync ? "\(data.title), on this Mac, will sync to your other devices later" : "\(data.title), stays on this Mac"
                )
                .accessibilityAddTraits(.isStaticText)
            }
        }
    }

    private func row(
        columnWidth: CGFloat, @ViewBuilder name: () -> some View,
        @ViewBuilder thisMac: () -> some View, @ViewBuilder otherDevices: () -> some View
    ) -> some View {
        HStack(spacing: .zero) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            thisMac().frame(width: columnWidth)
            // In a stack, or an empty cell takes no room and the tick before it moves over.
            ZStack { otherDevices() }
                .frame(width: columnWidth)
                .opacity(SomewhereOpacity.unavailable)
        }
        .padding(.vertical, SomewhereSpacing.s1)
        .padding(.horizontal, SettingsMetrics.rowPadding)
        .frame(minHeight: SomewhereSpacing.s6 + SomewhereSpacing.s3)
        .settingsRowDivider()
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .somewhereText(.key)
            .foregroundStyle(SomewhereColor.textMuted)
            .multilineTextAlignment(.center)
    }
}

private struct SyncTick: View {
    var body: some View {
        SomewhereIcon(.checkLine, size: SomewhereIconSize.nested)
            .foregroundStyle(SomewhereColor.brand)
    }
}
