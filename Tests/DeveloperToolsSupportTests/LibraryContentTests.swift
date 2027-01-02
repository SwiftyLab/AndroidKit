// Library items are plain values: a provider gives back the items it lists, in order.
import Foundation
import Testing
@testable import DeveloperToolsSupport

private struct Badge {}
private struct Glow {}

private struct BadgeLibrary: LibraryContentProvider {
    @LibraryContentBuilder var views: [LibraryItem] {
        LibraryItem(Badge(), title: "Badge", category: .control)
        [LibraryItem(Badge(), visible: false, title: "Hidden badge"), LibraryItem(Glow(), category: .effect)]
    }

    func modifiers(base: Badge) -> [LibraryItem] {
        LibraryItem(Glow(), title: "Glow", category: .effect, matchingSignature: "glow")
    }
}

private struct EmptyLibrary: LibraryContentProvider {}

@Suite struct LibraryContentTests {
    @Test func providerListsItsItemsInOrder() {
        let views = BadgeLibrary().views
        #expect(views.map(\._title) == ["Badge", "Hidden badge", nil])
        #expect(views.map(\._visible) == [true, false, true])
        #expect(views.map(\._category._name) == ["control", "other", "effect"])
        #expect(views[0]._snippetType == Badge.self)
        #expect(views[2]._snippetType == Glow.self)
    }

    @Test func modifiersTakeTheirBase() {
        let modifiers = BadgeLibrary().modifiers(base: Badge())
        #expect(modifiers.count == 1)
        #expect(modifiers[0]._matchingSignature == "glow")
    }

    @Test func listsAreEmptyByDefault() {
        #expect(EmptyLibrary().views.isEmpty)
        #expect(EmptyLibrary().modifiers(base: 0).isEmpty)
    }

    @Test func snippetsAreNeverRun() {
        var ran = false
        func make() -> Badge {
            ran = true
            return Badge()
        }
        _ = LibraryItem(make())
        #expect(!ran)
    }

    @Test func resourcesCompareByNameAndBundle() {
        let a = ColorResource(name: "Accent", bundle: .main)
        #expect(a == ColorResource(name: "Accent", bundle: .main))
        #expect(a != ColorResource(name: "Other", bundle: .main))
        #expect(a.hashValue == ColorResource(name: "Accent", bundle: .main).hashValue)
        #expect(Set([ImageResource(name: "Logo", bundle: .main), ImageResource(name: "Logo", bundle: .main)]).count == 1)
        let _: PreviewArguments<Int>.Type = PreviewArguments<Int>.self
    }
}
