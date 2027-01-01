import CoreText
import Foundation
import Testing
@testable import Somewhere

/// Everything Somewhere ships that others made has to show its licence.
@MainActor
struct CreditsTests {
    private let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// What Xcode really resolved, so a package that another package brings along counts too.
    @Test func everyPackageIsCredited() throws {
        struct Resolved: Decodable {
            struct Pin: Decodable { let identity: String }
            let pins: [Pin]
        }
        let file = root.appending(path: "Somewhere.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
        let packages = try JSONDecoder().decode(Resolved.self, from: Data(contentsOf: file)).pins.map(\.identity)
        #expect(!packages.isEmpty)
        #expect(Set(packages) == Set(Credit.all.compactMap(\.package)))
    }

    /// Against the copy Xcode downloaded, beside the built app. Years are left out, since a new
    /// release may only change those.
    @Test(arguments: Credit.all.filter { $0.package != nil }) func packageLicencesAreTheirOwn(_ credit: Credit) throws {
        let derivedData = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "../../..").standardizedFileURL
        let checkouts = try FileManager.default.contentsOfDirectory(
            at: derivedData.appending(path: "SourcePackages/checkouts"), includingPropertiesForKeys: nil
        )
        let package = try #require(checkouts.first { $0.lastPathComponent.lowercased() == credit.package })
        let original = try #require(FileManager.default.contentsOfDirectory(at: package, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.lowercased().hasPrefix("licen") })
        func words(_ text: String) -> String { text.filter { !$0.isNumber }.trimmingCharacters(in: .newlines) }
        #expect(try words(String(contentsOf: original, encoding: .utf8)) == words(try #require(credit.text)))
    }

    @Test func everyFontIsCredited() throws {
        let folder = try #require(Bundle.main.url(forResource: "Fonts", withExtension: nil))
        let fonts = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension != "txt" }
        #expect(fonts.count == SomewhereFonts.files.count)
        for file in fonts {
            let descriptors = try #require(CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])
            let font = try #require(descriptors.first)
            let family = try #require(CTFontDescriptorCopyAttribute(font, kCTFontFamilyNameAttribute) as? String)
            let credit = try #require(Credit.all.first { $0.name == family }, "\(file.lastPathComponent)")
            #expect(credit.text?.contains("The \(family) Project Authors") == true)
        }
    }

    @Test(arguments: Credit.all) func showsTheWholeLicence(_ credit: Credit) throws {
        let text = try #require(credit.text)
        let (start, end) = switch credit.licence {
        case "MIT": ("Permission is hereby granted, free of charge", "DEALINGS IN THE SOFTWARE.")
        case "BSD": ("Redistribution and use in source and binary forms", "POSSIBILITY OF SUCH DAMAGE.")
        case "Apache 2.0": ("Apache License", "limitations under the License.")
        default: ("SIL OPEN FONT LICENSE Version 1.1", "OTHER DEALINGS IN THE FONT SOFTWARE.")
        }
        // Some licences break their lines in the middle of these.
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(words.contains(start) && words.contains(end))
        if credit.licence != "Apache 2.0" { #expect(text.contains("Copyright")) }
    }

    /// A licence added to the app without an entry would never be seen.
    @Test func everyLicenceFileIsUsed() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Somewhere/Resources/Licences").path())
            + FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Somewhere/Resources/Fonts").path())
        #expect(Set(files.filter { $0.hasSuffix(".txt") }) == Set(Credit.all.map { $0.file + ".txt" }))
    }

    @Test func namesAreUnique() {
        #expect(Set(Credit.all.map(\.id)).count == Credit.all.count)
    }
}

@MainActor
struct AboutSettingsTests {
    @Test func versionComesFromTheBundle() throws {
        let app = AppVersion()
        let info = try #require(NSDictionary(contentsOf: Bundle.main.bundleURL.appending(path: "Contents/Info.plist")))
        #expect(app.version == info["CFBundleShortVersionString"] as? String && !app.version.isEmpty)
        #expect(app.build == info["CFBundleVersion"] as? String && !app.build.isEmpty)
    }

    /// Until #30 and #31 are in, nothing about licences or updates works or claims to.
    @Test func onlyVersionAndCreditsWork() {
        #expect(Setting.about.filter(\.isAvailable) == [.version, .credits])
        #expect(Setting.about.map(\.summary).joined().rangeOfCharacter(from: .decimalDigits) == nil)
    }

    @Test func creditsOpensFromAboutAndGoesBack() {
        let settings = SettingsNavigation()
        settings.open()
        settings.show(.about)
        settings.show(SettingsPage.credits)
        #expect(settings.page == .credits && settings.page.sidebarPage == .about)
        #expect(!SettingsPage.allCases.contains(.credits))
        settings.goBack()
        #expect(settings.page == .about && settings.canGoForward)
    }
}
