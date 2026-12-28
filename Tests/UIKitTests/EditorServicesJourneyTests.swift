import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct EditorServicesJourneyTests {
        private typealias Panel = UITextFormattingViewController
        private final class Selection: NSObject, UITextFormattingCoordinatorDelegate, UITextFormattingViewController.Delegate {
            var attributes: [NSAttributedString.Key: Any] = [:]
            func updateTextAttributes(conversionHandler: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
                attributes = conversionHandler(attributes)
            }
            func textFormattingViewController(_ panel: Panel, didChangeValue change: Panel.ChangeValue) {}
        }

        @Test func restoringFormattingControlsAndApplyingASelectedFontPreservesTheSize() throws {
            useTestFonts()
            let defaults = Panel.Component()
            let component = try #require(Panel.Component(coder: NSCoder()))
            let group = try #require(Panel.ComponentGroup(coder: NSCoder()))
            #expect(component.componentKey == defaults.componentKey && component.preferredSize == .automatic)
            #expect(group.components.isEmpty && Panel.ComponentGroup().components.isEmpty)
            let config = try #require(Panel.Configuration(coder: NSCoder()))
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17), .underlineStyle: 1]
            let selection = Selection()
            selection.attributes = attributes
            let descriptor = Panel.FormattingDescriptor(attributes: attributes)
            let nsStyle = Panel.FormattingStyle(styleKey: "body", title: "Body", attributes: attributes)
            let style = Panel.FormattingStyle(styleKey: "body", title: "Body", attributes: nsStyle.attributes)
            let converted = Panel.FormattingDescriptor(attributes: style.attributes)
            #expect(descriptor.underlinePresent && converted.fonts.first?.pointSize == 17)
            config.formattingStyles = [style]
            let restored = try #require(Panel(coder: NSCoder()))
            let panel = Panel(configuration: config)
            #expect(restored.configuration.groups.count == config.groups.count)
            panel.delegate = selection
            panel.formattingDescriptor = converted
            panel.loadViewIfNeeded()
            panel.view.frame = CGRect(x: 0, y: 0, width: 360, height: 520)
            panel.viewWillAppear(false)
            panel.viewDidLayoutSubviews()
            #expect(panel.view.subviews.contains { $0.frame.width > 0 })
            let picker = UIFontPickerViewController()
            #expect(selection.textFormattingViewController(panel, shouldPresentColorPicker: UIColorPickerViewController()))
            #expect(selection.textFormattingViewController(panel, shouldPresentFontPicker: picker))
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let coordinators = [UITextFormattingCoordinator(), UITextFormattingCoordinator(windowScene: scene),
                                UITextFormattingCoordinator(for: scene)]
            picker.selectedFontDescriptor = UIFont.boldSystemFont(ofSize: 24).fontDescriptor
            for coordinator in coordinators {
                coordinator.delegate = selection
                coordinator.setSelectedAttributes(attributes, isMultiple: false)
                coordinator.fontPickerViewControllerDidPickFont(picker)
                #expect((selection.attributes[.font] as? UIFont)?.pointSize == 17)
                #expect(selection.attributes[.underlineStyle] as? Int == 1)
                coordinator.fontPickerViewControllerDidCancel(picker)
            }
            selection.textFormattingDidFinish(panel)
            let window = UIWindow(frame: panel.view.bounds)
            UITextFormattingCoordinator.toggleFontPanel(window)
            if UITextFormattingCoordinator.isFontPanelVisible { UITextFormattingCoordinator.toggleFontPanel(window) }
            #expect(!UITextFormattingCoordinator.isFontPanelVisible)
        }

        @Test func replacingOneMatchUpdatesTheSessionAndSharedResultCopies() throws {
            useTestFonts()
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 140))
            editor.text = "west east west"
            editor.selectedRange = NSRange(location: 0, length: 0)
            let session = UITextSearchingFindSession(searchableObject: editor)
            session.performSearch(query: "west", options: nil)
            #expect(session.resultCount == 2 && session.supportsReplacement)
            session.performSingleReplacement(query: "west", replacementString: "north", options: nil)
            #expect(session.resultCount == 1 && editor.text.contains("north"))
            let results = UITextSearchAggregator<Int>(_TextSearchResults())
            let copy = results
            let whole = try #require(editor.textRange(from: editor.beginningOfDocument, to: editor.endOfDocument))
            results.foundRange(whole, searchString: editor.text, document: 1)
            results.foundRange(whole, searchString: editor.text, document: 2)
            #expect(copy.allFoundRanges.count == 2)
            copy.invalidateFoundRange(whole, document: 1)
            #expect(results.allFoundRanges.count == 1 && results.allFoundRanges.first === whole)
            results.invalidate()
            #expect(copy.allFoundRanges.isEmpty)
            session.invalidateFoundResults()
            #expect(session.resultCount == 0)
        }

        @Test func detachedFindInteractionDoesNotModifyDocuments() {
            let interaction = UIFindInteraction()
            interaction.searchText = "route"
            interaction.replacementText = "trip"
            interaction.findPrevious()
            #expect(interaction.searchText == "route" && interaction.replacementText == "trip")
            #expect(interaction.delegate == nil && interaction.activeFindSession == nil)
            let session = UIFindSession()
            session.performSearch(query: "route", options: nil)
            session.highlightNextResult(in: .backward)
            #expect(session.resultCount == 0 && session.highlightedResultIndex == NSNotFound)
            #expect(!session.supportsReplacement && !session.allowsReplacementForCurrentlyHighlightedResult)
            session.performSingleReplacement(query: "route", replacementString: "trip", options: nil)
            session.replaceAll(searchQuery: "route", replacementString: "trip", options: nil)
            session.invalidateFoundResults()
            #expect(session.resultCount == 0)
        }

        @Test func keyboardLanguageAliasesAndInputSuggestionsPreserveTheirOriginalText() throws {
            let mode = try #require(UITextInputMode(coder: NSCoder()))
            #expect(Set([mode, UITextInputMode()]).count == 1)
            let rules = try #require(UITextInputPasswordRules(coder: NSCoder()))
            #expect(rules.passwordRulesDescriptor.isEmpty)
            let phrase = UIDictationPhrase(text: "Station", alternativeInterpretations: ["Stations"])
            let lexicon = UILexiconEntry(documentText: phrase.text, userInput: "stn")
            #expect(phrase.alternativeInterpretations == ["Stations"])
            #expect(lexicon.documentText == "Station" && lexicon.userInput == "stn")
            let reply = UISmartReplySuggestion(smartReply: lexicon.documentText)
            #expect(reply.smartReply == phrase.text)
            typealias Key = UIKeyboardHIDUsage
            #expect(Key.keyboardHangul == .keyboardKanaSwitch && Key.keyboardHanja == .keyboardAlphanumericSwitch)
            #expect(Key.keyboardKatakana == .keyboardLANG3 && Key.keyboardHiragana == .keyboardLANG4)
            #expect(Key.keyboardZenkakuHankakuKanji == .keyboardLANG5)
            let controllers = [UIReferenceLibraryViewController(coder: NSCoder()),
                               UIReferenceLibraryViewController(nibName: nil, bundle: nil)]
            for controller in controllers {
                controller.loadViewIfNeeded()
                #expect(controller.isViewLoaded && !UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: phrase.text))
            }
        }
    }
}
