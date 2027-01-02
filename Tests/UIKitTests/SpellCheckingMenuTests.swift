import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SpellCheckingMenuTests {
        private final class Checker: TextServicesService, @unchecked Sendable {
            private let lock = NSLock()
            private var attempts = 0
            var requests: Int { lock.withLock { attempts } }
            var spellCheckerLanguages: [String] { ["en-US"] }
            func inputLanguages() -> [String] { ["en-US"] }
            func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]? {
                let current = lock.withLock {
                    attempts += 1
                    return attempts
                }
                guard current > 1 else { return nil }
                return words.map { SpellCheckResult(isMisspelled: $0 == "tiket", suggestions: ["ticket"]) }
            }
        }

        @Test func unavailableSuggestionsPreserveTheOriginalMenuForAnUnderlinedWord() throws {
            useTestFonts()
            let original = TextServices.override
            let cache = _SpellChecking.cache
            let limits = _SpellChecking.cachedWithLimit
            _SpellChecking.cache = [:]
            _SpellChecking.cachedWithLimit = [:]
            TextServices.override = HeadlessTextServices(dictionary: ["one", "ticket"])
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 460))
            let text = UITextView(frame: window.bounds)
            window.addSubview(text)
            window.isHidden = false
            defer {
                _ = text.resignFirstResponder()
                window.isHidden = true
                TextServices.override = original
                _SpellChecking.cache = cache
                _SpellChecking.cachedWithLimit = limits
            }
            text.spellCheckingType = .yes
            text.text = "one tiket"
            try #require(text.becomeFirstResponder())
            text.selectedRange = NSRange(location: 0, length: 0)
            _TextSpelling.checkNow(text._editor)
            try #require(_TextSpelling.misspelledRanges(text._editor) == [NSRange(location: 4, length: 5)])
            text.selectedRange = NSRange(location: 6, length: 0)
            let unavailable = Checker()
            TextServices.override = unavailable
            let originalMenu = UIMenu(children: [UIAction(title: "Copy") { _ in }])
            let menu = _TextSpelling.menu(adding: originalMenu, editor: text._editor)
            #expect(unavailable.requests == 1)
            #expect(menu === originalMenu)
            #expect(text.text == "one tiket")
        }

        @Test func retryingAnUnavailableCheckerDrawsOnlyTheMisspellingAndApplyingTheSuggestionClearsIt() async throws {
            useTestFonts()
            let original = TextServices.override
            let cache = _SpellChecking.cache
            let delay = _TextSpelling.delay
            let service = Checker()
            _SpellChecking.cache = [:]
            _TextSpelling.delay = 0
            TextServices.override = service
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 460))
            window.isHidden = false
            let text = UITextView(frame: window.bounds)
            window.addSubview(text)
            defer {
                _ = text.resignFirstResponder()
                window.isHidden = true
                TextServices.override = original
                _TextSpelling.delay = delay
                _SpellChecking.cache = cache
            }
            text.spellCheckingType = .yes
            text.text = "one tiket please"
            window.layoutIfNeeded()
            try #require(text.becomeFirstResponder())
            text.selectedRange = NSRange(location: 0, length: 0)
            _TextSpelling.editorDidUpdate(text._editor)
            // The service retries on its own. Poll the resulting decoration with a bounded wait.
            for _ in 0..<250 {
                if !_TextSpelling.misspelledRanges(text._editor).isEmpty { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(service.requests >= 2)
            #expect(_TextSpelling.misspelledRanges(text._editor) == [NSRange(location: 4, length: 5)])
            let canvas = try #require(text._editor.caretView.superview)
            let underline = try #require(canvas.subviews.compactMap { $0 as? _SpellingUnderlineView }.first)
            let image = UIGraphicsImageRenderer(size: underline.bounds.size).image { _ in
                underline.draw(underline.bounds)
            }
            #expect(image.size.width > 0 && !underline.isUserInteractionEnabled)
            text.selectedRange = NSRange(location: 6, length: 0)
            let menu = _TextSpelling.menu(adding: UIMenu(children: []), editor: text._editor)
            let suggestion = try #require((menu.children.first as? UIMenu)?.children.first as? UIAction)
            #expect(suggestion.title == "ticket")
            suggestion._handler(suggestion)
            #expect(text.text == "one ticket please")
            _TextSpelling.checkNow(text._editor)
            #expect(_TextSpelling.misspelledRanges(text._editor).isEmpty)
        }
    }
}
