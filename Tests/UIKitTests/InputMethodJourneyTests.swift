import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct InputMethodJourneyTests {
        private final class ReadOnlySearch: NSObject, UITextSearching {
            typealias DocumentIdentifier = String
            var selectedTextRange: UITextRange?
            func clearAllDecoratedFoundText() { selectedTextRange = nil }
            func compare(_ foundRange: UITextRange, toRange: UITextRange, document: String?) -> ComparisonResult { .orderedSame }
            func decorate(foundTextRange: UITextRange, document: String?, usingStyle: UITextSearchFoundTextStyle) {
                selectedTextRange = foundTextRange
            }
            func performTextSearch(queryString: String, options: UITextSearchOptions, resultAggregator: UITextSearchAggregator<String>) {
                if let selectedTextRange {
                    resultAggregator.foundRange(selectedTextRange, searchString: queryString, document: "leg")
                }
                resultAggregator.finishedSearching()
            }
        }

        @Test func textDocumentProxyEditsAndRestoresAPassengerMessage() throws {
            let old = Platforms.current
            Platforms.current = HeadlessPlatform()
            _ = UIResponder._firstResponder?.resignFirstResponder()
            let saved = UIPasteboard.general.items
            defer {
                UIPasteboard.general.items = saved
                Platforms.current = old
            }
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 140))
            editor.register(.onScrollingOutOfViewport, forTextAttachmentViewProviderType: NSTextAttachmentViewProvider.self)
            #expect(editor.subclassForWritingToolsCoordinator == UIWritingToolsCoordinator.self)
            editor.text = "Gate "
            #expect(editor.becomeFirstResponder())
            defer { _ = editor.resignFirstResponder() }
            editor.selectedRange = NSRange(location: 5, length: 0)
            let controller = UIInputViewController()
            let keyboard = try #require(UIInputView(coder: NSCoder()))
            #expect(keyboard.inputViewStyle == .default && !controller.needsInputModeSwitchKey)
            controller.advanceToNextInputMode()
            controller.handleInputModeList(from: keyboard, with: UIEvent())
            let proxy = controller.textDocumentProxy
            controller.selectionWillChange(editor)
            controller.selectionDidChange(editor)
            controller.textWillChange(editor)
            proxy.insertText("four")
            controller.textDidChange(editor)
            #expect(proxy.documentContextBeforeInput == "Gate four")
            let context = UIConversationContext()
            let message = UIConversationContext.Entry()
            message.text = editor.text
            context.entries = [message]
            controller.conversationContext(context, didChange: editor)
            editor.selectedRange = NSRange(location: 5, length: 4)
            editor.copy(nil)
            #expect(UIPasteboard.general.string == "four")
            editor.cut(nil)
            #expect(editor.text == "Gate ")
            editor.paste(nil)
            #expect(editor.text == context.entries.first?.text)
            let tokenizer = UITextInputStringTokenizer(textInput: editor)
            #expect(tokenizer.isPosition(editor.beginningOfDocument, withinTextUnit: .word, inDirection: .storage(.forward)))
            #expect(!UITextInputStringTokenizer().isPosition(editor.beginningOfDocument, withinTextUnit: .word, inDirection: .storage(.forward)))
            editor.drawTextHighlightBackground(for: NSTextRange(), origin: .zero)
            editor.touchesMoved([UITouch()], with: UIEvent())
            controller.dismissKeyboard()
            #expect(!editor.isFirstResponder)
        }

        @Test func readOnlySearchDecoratesResultsWithoutChangingText() throws {
            let editor = UITextView()
            editor.text = "West"
            let range = try #require(editor.textRange(from: editor.beginningOfDocument, to: editor.endOfDocument))
            let search = ReadOnlySearch()
            let options = UITextSearchOptions()
            search.willHighlight(foundTextRange: range, document: "leg")
            search.selectedTextRange = range
            let results = _TextSearchResults()
            search.performTextSearch(queryString: "West", options: options, resultAggregator: UITextSearchAggregator(results))
            #expect(results.isFinished && results.results.first?.range === range)
            search.scrollRangeToVisible(range, inDocument: "leg")
            #expect(!search.supportsTextReplacement && search.shouldReplace(foundTextRange: range, document: "leg", withText: "East"))
            search.replace(foundTextRange: range, document: "leg", withText: "East")
            search.replaceAll(queryString: "West", options: options, withText: "East")
            #expect(editor.text(in: range) == "West")
            let item = UIMenuItem()
            item.title = "Map"
            item.action = "map:"
            let menu = UIMenuController.shared
            let previous = menu.menuItems
            defer { menu.menuItems = previous }
            menu.menuItems = [item]
            menu.isMenuVisible = false
            menu.update()
            menu.hideMenu(from: editor)
            menu.hideMenu()
            #expect(!menu.isMenuVisible && menu.menuItems?.first?.title == "Map")
            let actions = UIMenu(title: "Stops", children: [])
            let configuration = UITextItem.MenuConfiguration(preview: nil, menu: actions)
            #expect(configuration.menu === actions)
        }

        @Test func indexedWordsAndSearchFilteringUseTheSameNames() throws {
            useTestFonts()
            let collation = UILocalizedIndexedCollation.current()
            collation._use(Locale(identifier: "en_US"))
            let names = collation.sortedArray(from: ["West", "North"], by: { $0 })
            #expect(names == ["North", "West"])
            let section = collation.section(for: names[0], by: { $0 })
            #expect(collation.sectionTitles[section] == "N")
            let checker = UITextChecker()
            checker.ignoredWords = names
            checker.ignoreGrammarRange(NSRange(location: 0, length: 5), inSentence: names[0])
            #expect(checker.ignoredWords == names)
            let word = "Westbrookline"
            let learned = UITextChecker.hasLearnedWord(word)
            UITextChecker.learnWord(word)
            defer { if !learned { UITextChecker.unlearnWord(word) } }
            let suggestions = checker.completions(forPartialWordRange: NSRange(location: 0, length: 4), in: "West", language: "en")
            #expect(suggestions?.contains(word) == true)
            let style = IBRuntime.paragraphStyle(alignment: .center, lineBreakMode: .byWordWrapping, lineSpacing: 3,
                                                 lineHeightMultiple: 1.2, minimumLineHeight: 12, maximumLineHeight: 34)
            let line = IBRuntime.attributedString([(names[0], [.paragraphStyle: style]), (" to " + names[1], [:])])
            #expect(line.string == "North to West" && style.lineSpacing == 3)
            let picker = try #require(UIFontPickerViewController(coder: NSCoder()))
            picker.loadViewIfNeeded()
            let table = UITableView(frame: .zero, style: .plain)
            picker.searchBar(UISearchBar(), textDidChange: "  missing-font-journey  ")
            #expect(picker.tableView(table, numberOfRowsInSection: 0) == 0)
            picker.searchBar(UISearchBar(), textDidChange: "")
            if picker.tableView(table, numberOfRowsInSection: 0) > 0 {
                picker.tableView(table, didSelectRowAt: IndexPath(row: 0, section: 0))
                #expect(picker.selectedFontDescriptor != nil)
            }
        }
    }
}
