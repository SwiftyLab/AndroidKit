import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextFormattingAndFindTests {
        private func controls(in view: UIView) -> [UIControl] {
            view.subviews.flatMap { child -> [UIControl] in
                if let control = child as? UIControl { return [control] }
                return controls(in: child)
            }
        }

        private func tap(_ title: String, in view: UIView) throws {
            let buttons = controls(in: view).compactMap { $0 as? UIButton }
            let button = try #require(buttons.first { $0.accessibilityLabel == title || $0.currentTitle == title })
            #expect(button.isEnabled)
            button.sendActions(for: .touchUpInside)
        }

        @Test func formattingPaletteAppliesChangesToTheActiveRange() throws {
            useTestFonts()
            let text = UITextView(frame: CGRect(x: 0, y: 0, width: 340, height: 300))
            text.allowsEditingTextAttributes = true
            text.text = "Station\nPlatform"
            text.selectedRange = NSRange(location: 0, length: 7)
            let defaults = UITextFormattingViewController.Configuration()
            let configuration = UITextFormattingViewController.Configuration(groups: defaults.groups + [
                .group([.component(.formattingStyles, .regular)]),
                .group([.component(.lineHeight, .regular)])
            ])
            configuration.formattingStyles = [.init(styleKey: "heading", title: "Heading",
                                                   attributes: [.font: UIFont.systemFont(ofSize: 21)])]
            let panel = UITextFormattingViewController(configuration: configuration)
            panel._textView = text
            panel.view.frame = CGRect(x: 0, y: 0, width: 480, height: 800)
            panel.view.layoutIfNeeded()
            func press(_ title: String) throws { try tap(title, in: panel.view) }
            try press("heading")
            #expect(panel._currentDescriptor.formattingStyleKey == "heading")
            #expect(text.attributedText.attribute(_TextFormatting.styleKey, at: 9, effectiveRange: nil) == nil)
            try press("Larger")
            #expect(panel._currentDescriptor.fonts.first?.pointSize == 22)
            try press("Smaller")
            #expect(panel._currentDescriptor.fonts.first?.pointSize == 21)
            for title in ["Bold", "Italic", "Underline", "Strikethrough", "Red"] { try press(title) }
            let emphasis = panel._currentDescriptor
            #expect(emphasis.underlinePresent && emphasis.strikethroughPresent)
            #expect(emphasis.textColors.contains { _TextFormatting.sameColor($0, .systemRed) })
            let highlight = try #require(controls(in: panel.view).first {
                $0.accessibilityLabel?.hasSuffix(" Highlight") == true && $0.accessibilityLabel != "No Highlight"
            })
            highlight.sendActions(for: .touchUpInside)
            #expect(!panel._currentDescriptor.highlights.isEmpty)
            try press("No Highlight")
            #expect(panel._currentDescriptor.highlights.isEmpty)
            let alignment = try #require(controls(in: panel.view).compactMap { $0 as? UISegmentedControl }.first)
            alignment.selectedSegmentIndex = 1
            alignment.sendActions(for: .valueChanged)
            #expect(panel._currentDescriptor.textAlignments.contains(.center))
            try press("Increase Indentation")
            try press("Decrease Indentation")
            try press("Increase Line Height")
            let enlarged = try #require(panel._currentDescriptor.lineHeight)
            try press("Decrease Line Height")
            #expect((panel._currentDescriptor.lineHeight ?? enlarged) < enlarged)
            try press("Numbered List")
            #expect(text.text.hasPrefix("1. "))
            #expect(text.text.hasSuffix("Platform"))
            try press("Close")
        }

        @Test func formatPickerRelaysCommitOnlyTheFinalColorAndKeepTheFontSize() throws {
            useTestFonts()
            let text = UITextView()
            text.allowsEditingTextAttributes = true
            text.attributedText = NSAttributedString(string: "Note", attributes: [.font: UIFont.systemFont(ofSize: 20)])
            text.selectedRange = NSRange(location: 0, length: 4)
            let panel = UITextFormattingViewController()
            panel._textView = text
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.rootViewController = panel
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            let animations = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(false)
            defer { UIView.setAnimationsEnabled(animations) }
            try tap("More Colors", in: panel.view)
            panel._transitionCoordinator?.completeTransition(true)
            let colors = try #require(panel.presentedViewController as? UIColorPickerViewController)
            colors.delegate?.colorPickerViewController(colors, didSelect: .orange, continuously: true)
            #expect(!panel._currentDescriptor.textColors.contains(.orange))
            colors.delegate?.colorPickerViewController(colors, didSelect: .purple, continuously: false)
            #expect(panel._currentDescriptor.textColors.contains(.purple))
            colors.dismiss(animated: false)
            try tap("Font", in: panel.view)
            panel._transitionCoordinator?.completeTransition(true)
            let picker = try #require(panel.presentedViewController as? UIFontPickerViewController)
            picker.selectedFontDescriptor = UIFont.systemFont(ofSize: 32).fontDescriptor
            picker.delegate?.fontPickerViewControllerDidPickFont(picker)
            panel._transitionCoordinator?.completeTransition(true)
            #expect(panel._currentDescriptor.fonts.first?.pointSize == 20)
            #expect(panel.presentedViewController == nil)
            try tap("Font", in: panel.view)
            panel._transitionCoordinator?.completeTransition(true)
            let cancelled = try #require(panel.presentedViewController as? UIFontPickerViewController)
            cancelled.delegate?.fontPickerViewControllerDidCancel(cancelled)
            panel._transitionCoordinator?.completeTransition(true)
            #expect(panel.presentedViewController == nil)
        }

        @Test func navigatorButtonsSearchWithOptionsAndReplaceOnlyMatches() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.isHidden = false
            let text = UITextView(frame: window.bounds)
            window.addSubview(text)
            text.text = "bus Bus busy bus"
            text.isFindInteractionEnabled = true
            let find = try #require(text.findInteraction)
            defer { find.dismissFindNavigator(); window.isHidden = true }
            find.presentFindNavigator(showingReplace: true)
            let bar = try #require(window.subviews.compactMap { $0 as? _FindNavigator }.first)
            let session = try #require(find.activeFindSession)
            bar.searchField.text = "bus"
            bar.searchField.sendActions(for: .editingChanged)
            #expect(session.resultCount == 4)
            let menu = find.optionsMenu()
            let caseOption = try #require(menu.children.first as? UIAction)
            caseOption._perform(sender: bar)
            #expect(session.resultCount == 3)
            let methods = try #require(menu.children.last as? UIMenu)
            let wholeWord = try #require(methods.children.last as? UIAction)
            wholeWord._perform(sender: bar)
            #expect(session.resultCount == 2)
            let first = session.highlightedResultIndex
            try tap("Next", in: bar)
            #expect(session.highlightedResultIndex != first)
            try tap("Previous", in: bar)
            #expect(session.highlightedResultIndex == first)
            #expect(!bar.textFieldShouldReturn(bar.searchField))
            bar.replaceField.text = "tram"
            bar.replaceField.sendActions(for: .editingChanged)
            try tap("Replace", in: bar)
            #expect(session.resultCount == 1)
            try tap("All", in: bar)
            #expect(text.text == "tram Bus busy tram")
            #expect(session.resultCount == 0)
            NotificationCenter.default.post(name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
            try tap("Done", in: bar)
            #expect(find.activeFindSession == nil && !find.isFindNavigatorVisible)
        }
    }
}
