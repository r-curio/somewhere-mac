import Foundation
import Testing
@testable import Somewhere

@MainActor
struct OrganiseChooserTests {
    private func names(_ rows: [OrganiseChooser.Row]) -> [String] {
        rows.map { row in
            switch row {
            case .space(let space): space.name
            case .tag(let tag): "#" + tag
            case .create(let name): "+" + name
            }
        }
    }

    @Test func typingNarrowsTheListAndOffersANewOneLast() {
        let spaces = ["Packaging", "Posters & type", "Type"].map { Space(name: $0) }
        func rows(_ search: String) -> [String] {
            names(OrganiseChooser.rows(.spaces, matching: search, spaces: spaces, tags: []))
        }
        #expect(rows(" ") == ["Packaging", "Posters & type", "Type"])
        #expect(rows("pack") == ["Packaging", "+pack"], "Return takes the match, not a second Space")
        #expect(rows(" TYPE ") == ["Type", "Posters & type"], "The one typed in full comes first, and isn't made again")
        #expect(rows("Recipes") == ["+Recipes"])
        #expect(names(OrganiseChooser.rows(.tags, matching: "#caf", spaces: [], tags: ["café", "red"])) == ["#café", "+caf"])
        #expect(names(OrganiseChooser.rows(.tags, matching: "#Cafe", spaces: [], tags: ["café", "red"])) == ["#café"])
    }

    @Test func tagsOnTheSavesComeBeforeTheMostUsed() async {
        let save = Item(type: .image, tags: ["rare", "Red"])
        let others = (0..<3).map { _ in Item(type: .image, tags: ["common", "red"]) }
        let model = LibraryModel { _, _ in LibrarySnapshot(items: [save] + others, spaces: [], pictures: [:]) }
        await model.reload()
        let tags = OrganiseChooser.tags(on: [save.id], in: model)
        #expect(Set(tags.prefix(2).map(Tags.key)) == ["rare", "red"])
        #expect(tags.dropFirst(2) == ["common"])
    }

    @Test func aPicturesWordsAreItsOwnOrTheOnesReadInIt() {
        #expect(Item(type: .image).words == nil)
        #expect(Item(type: .image, ai: ItemAI(ocrText: "")).words == nil)
        #expect(Item(type: .image, ai: ItemAI(ocrText: "SALE")).words == "SALE")
        #expect(Item(type: .post, text: "A post", ai: ItemAI(ocrText: "SALE")).words == "A post")
    }

    @Test func copyAsksOnlyWhenAPictureMayHaveWords() {
        func picture(_ type: ItemType, _ file: String, words: String?) -> Item {
            var item = Item(type: type, ai: ItemAI(ocrText: words))
            item.originalFilename = file
            return item
        }
        #expect(picture(.image, "original.png", words: "SALE").mayHaveWordsInPicture)
        #expect(picture(.screenshot, "original.png", words: nil).mayHaveWordsInPicture, "It is read when asked")
        #expect(!picture(.image, "original.png", words: "").mayHaveWordsInPicture)
        #expect(!picture(.video, "original.mp4", words: nil).mayHaveWordsInPicture)
    }
}
