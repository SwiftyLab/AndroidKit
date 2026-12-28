import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct ImportedTextFrameworkEdgeTests {
    @Test func utf16ItemProviderTextRetainsMarkdownLinksWithDelimitedTargetsAndTitles() throws {
        let markup = "[**Café**](<local://catalog/tray> \"Details\"   )"
        let bytes = try #require(markup.data(using: .utf16))
        let value = try NSString.object(withItemProviderData: bytes, typeIdentifier: "public.plain-text")
        #expect(value as String == markup)
        let styled = try AttributedString(markdown: value as String)
        #expect(String(styled.characters) == "Café")
        #expect(styled.inlinePresentationIntent == .stronglyEmphasized)
        #expect(styled.link?.absoluteString == "local://catalog/tray")
        let custom = try AttributedString(markdown: "<reader+v2.1-demo:chapter>")
        #expect(custom.link?.scheme == "reader+v2.1-demo")
        #expect(String(custom.characters) == "reader+v2.1-demo:chapter")
    }

    @Test func unfinishedMarkdownDelimitersDoNotSwallowTheTextAfterThem() throws {
        let inputs = [
            "\u{60}\u{60}open", "[one](<catalog", "[two](item \"open", "[three](<part\nmore)",
            "word_with_underscores", "2 * 3", "<reader!:chapter>",
        ]
        for input in inputs {
            let result = try AttributedString(markdown: input, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            #expect(String(result.characters) == input)
            #expect(result.link == nil && result.inlinePresentationIntent == nil)
        }
    }

    @Test func initialsAndShortNamesIgnoreEmptyComponentsAndRetainFamilyOnlyContacts() {
        var person = PersonNameComponents()
        person.nickname = " "
        person.familyName = " North "
        #expect(person.formatted(.name(style: .short)) == "North")
        person.familyName = nil
        #expect(person.formatted(.name(style: .short)).isEmpty)
        person.middleName = "桜"
        #expect(person.formatted(.name(style: .abbreviated)).isEmpty)
        person.givenName = " River "
        #expect(person.formatted(.name(style: .short)) == "River")
        person.middleName = nil
        person.nickname = " Brook "
        #expect(person.formatted(.name(style: .short)) == "Brook")
    }

    @Test func incompleteLocalizationEntriesPreserveTextAroundMissingForms() throws {
        typealias Plurals = _LocalizedPlurals
        let malformed: [[String: Any]] = [
            ["NSStringVariableWidthRuleType": [String: Any]()],
            ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType"],
        ]
        for value in malformed {
            let entry: [String: Any] = ["NSStringLocalizedFormatKey": "before%#@item@after", "item": value]
            let expanded = Plurals.expand(.init(entry: entry, language: "en")) { _ in Plurals.operands(3) }
            #expect(expanded == "beforeafter")
        }
        let precise = try #require(Plurals.operands("1.1234567890123456789123"))
        #expect(precise.i == 1 && precise.v == 22)
        #expect(precise.f == 0 && precise.t == 0)
        let rounded = try #require(Plurals.operands("1.000"))
        #expect(rounded.v == 3 && rounded.f == 0 && rounded.t == 0)
    }

    @Test func emptyUndoHistoryRemainsEmptyUntilARegisteredActionIsClosed() {
        let manager = UndoManager()
        #expect(!manager.undoActionIsDiscardable && !manager.redoActionIsDiscardable)
        #expect(manager.undoActionName.isEmpty && manager.redoActionName.isEmpty)
        manager.beginUndoGrouping()
        manager.setActionName("Edit")
        #expect(manager.undoActionName == "Edit")
        manager.endUndoGrouping()
        #expect(!manager.canUndo && !manager.canRedo)
        #expect(manager.undoActionName.isEmpty)
    }

    @Test func overflowingIntegerLiteralUsesTheSameValueAsScientificNotation() {
        let row: [String: Any] = ["quantity": 1e20]
        #expect(NSPredicate(format: "quantity == 100000000000000000000").evaluate(with: row))
        #expect(NSPredicate(format: "quantity == 1e20").evaluate(with: row))
        #expect(NSPredicate(format: "quantity < 100000000000000000000").evaluate(with: ["quantity": 42]))
    }

    @Test func incompletePredicateCollectionsRetainNullResults() {
        let row: [String: Any] = ["price": 0, "quantity": 42, "name": "paper"]
        #expect(NSPredicate(format: "price == 0xFFFFFFFFFFFFFFFFFFFFFF").evaluate(with: row))
        #expect(NSPredicate(format: "name IN {missing, 'paper'}").evaluate(with: row))
        #expect(!NSPredicate(format: "quantity IN {missing, 1, 2}").evaluate(with: row))
    }
}
