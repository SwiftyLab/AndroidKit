import Dispatch
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct EditingContentRecoveryTests {
        init() { useTestFonts() }

        private final class ExternalLocation: NSObject, NSTextLocation {
            func compare(_ location: any NSTextLocation) -> ComparisonResult { .orderedSame }
        }

        private final class BaselineDelegate: NSObject, NSLayoutManagerDelegate {
            var original: CGFloat?
            func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<CGRect>,
                               lineFragmentUsedRect usedRect: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                               in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
                original = baselineOffset.pointee
                baselineOffset.pointee += 3
                return true
            }
        }

        @Test func partialGlyphRangesAndInvisibleCharactersRenderWithTheDefaultFont() throws {
            let style: NSUnderlineStyle = [.single, .byWord]
            let storage = NSTextStorage(string: "Map\tRoute \nNext", attributes: [
                .underlineStyle: style.rawValue, .strikethroughStyle: style.rawValue
            ])
            let manager = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: 240, height: 70))
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: container.size, format: format)
            func draw(_ range: NSRange) throws -> [UInt8] {
                let image = renderer.image { _ in manager.drawGlyphs(forGlyphRange: range, at: .zero) }
                return try #require(image.cgImage).bitmap.pixels
            }
            let all = manager.glyphRange(for: container)
            let page = try draw(all)
            let partial = try draw(NSRange(location: 1, length: 3))
            #expect(partial.contains { $0 != 0 })
            #expect(partial != page)
            manager.showsInvisibleCharacters = true
            let marked = try draw(all)
            #expect(marked != page)
            manager.showsInvisibleCharacters = false
            #expect(try draw(all) == page)
            #expect(("Route" as NSString).size(withAttributes: nil).width > 0)
            let natural = NSParagraphStyle.defaultWritingDirection(forLanguage: nil)
            #expect(natural == NSParagraphStyle.defaultWritingDirection(forLanguage: Locale.preferredLanguages.first ?? "en"))
            #expect(NSParagraphStyle.defaultWritingDirection(forLanguage: "--") == .leftToRight)
        }

        @Test func cancellingAnActiveCompositionRemovesOnlyMarkedText() throws {
            let field = UITextField()
            field.text = "Map"
            let end = field.endOfDocument
            field.selectedTextRange = field.textRange(from: end, to: end)
            field.setMarkedText("le", selectedRange: NSRange(location: 2, length: 0))
            #expect(field.text == "Maple")
            let marked = try #require(field.markedTextRange)
            #expect(field.text(in: marked) == "le")
            field.setMarkedText(nil, selectedRange: NSRange(location: 0, length: 0))
            #expect(field.text == "Map" && field.markedTextRange == nil)
        }

        @Test func changingTheBaselineMovesEveryGlyphOnTheLine() throws {
            let storage = NSTextStorage(string: "Map", attributes: [.font: UIFont.systemFont(ofSize: 16)])
            let manager = NSLayoutManager()
            let delegate = BaselineDelegate()
            manager.delegate = delegate
            let container = NSTextContainer(size: CGSize(width: 200, height: 100))
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            manager.ensureLayout(for: container)
            let baseline = try #require(delegate.original)
            #expect(manager.numberOfGlyphs == 3)
            for index in 0..<manager.numberOfGlyphs {
                #expect(abs(manager.location(forGlyphAt: index).y - (baseline + 3)) < 0.001)
            }
        }

        @Test func clearedContentStorageAcceptsParagraphsWithoutRevivingTheDetachedStore() throws {
            let storage = NSTextContentStorage()
            storage.attributedString = NSAttributedString(string: "Prior document")
            let old = try #require(storage.textStorage)
            let manager = NSTextLayoutManager()
            manager.textContainer = NSTextContainer(size: CGSize(width: 180, height: 300))
            storage.addTextLayoutManager(manager)
            storage.textStorage = nil
            let empty = storage.documentRange
            #expect(empty.isEmpty)
            #expect(storage.textElements(for: empty).isEmpty)
            #expect(storage.location(empty.location, offsetBy: 1) == nil)
            #expect(storage.offset(from: ExternalLocation(), to: empty.location) == 0)
            #expect(storage.adjustedRange(from: empty, forEditingTextSelection: true) == empty)
            manager.replaceContents(in: empty, with: NSAttributedString(string: "First\nSecond"))
            #expect(storage.attributedString?.string == "First\nSecond")
            #expect(storage.textElements(for: storage.documentRange).count == 2)
            #expect(old.string == "Prior document")
            manager.ensureLayout(for: storage.documentRange)
            #expect(manager.usageBoundsForTextContainer.height > 0)
        }

        private final class CompletionObserver: NSObject, NSLayoutManagerDelegate {
            var events: [Bool] = []
            func layoutManager(_ layoutManager: NSLayoutManager, didCompleteLayoutFor textContainer: NSTextContainer?,
                               atEnd layoutFinishedFlag: Bool) {
                events.append(layoutFinishedFlag)
            }
        }

        @Test func emptyGlyphBuffersAndInsertionContainerAreReplacedByFirstEdit() {
            let manager = NSLayoutManager()
            #expect(manager.numberOfGlyphs == 0 && manager.firstUnlaidCharacterIndex() == 0)
            let box = NSTextContainer(size: CGSize(width: 200, height: 120))
            manager.addTextContainer(box)
            let storage = NSTextStorage(string: "")
            storage.addLayoutManager(manager)
            let observer = CompletionObserver()
            manager.delegate = observer
            manager.ensureLayout(for: box)
            var effective = NSRange(location: NSNotFound, length: 99)
            let insertion = manager.textContainer(forGlyphAt: 0, effectiveRange: &effective)
            #expect(insertion === box)
            #expect(effective == NSRange(location: 0, length: 0))
            #expect(observer.events.last == true)
            storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "North\nSouth")
            manager.ensureLayout(for: box)
            #expect(manager.numberOfGlyphs == storage.length)
            #expect(manager.glyphRange(for: box) == NSRange(location: 0, length: storage.length))
            #expect(manager.notShownAttribute(forGlyphAt: 5))
            #expect(!manager.notShownAttribute(forGlyphAt: 0))
            #expect(observer.events.count >= 2)
        }

        private final class Chapters: NSObject, UITextSearching {
            typealias DocumentIdentifier = String
            var selectedTextRange: UITextRange?
            var selectedTextSearchDocument: String? { "B" }
            var supportsTextReplacement: Bool { true }
            var pending: UITextSearchAggregator<String>?
            var highlighted: String?
            let initial: UITextRange

            init(initial: UITextRange) {
                self.initial = initial
                super.init()
            }

            func performTextSearch(queryString: String, options: UITextSearchOptions,
                                   resultAggregator: UITextSearchAggregator<String>) {
                pending = resultAggregator
                resultAggregator.foundRange(initial, searchString: queryString, document: "B")
            }

            func clearAllDecoratedFoundText() { highlighted = nil }
            func compare(document: String, toDocument: String) -> ComparisonResult { document.compare(toDocument) }
            func compare(_ foundRange: UITextRange, toRange: UITextRange, document: String?) -> ComparisonResult {
                .orderedSame
            }
            func decorate(foundTextRange: UITextRange, document: String?, usingStyle: UITextSearchFoundTextStyle) {
                if usingStyle == .highlighted { highlighted = document }
            }
        }

        @Test func lateDocumentMatchesPreserveTheActiveSelectionAndStopAfterCancellation() async throws {
            func start() -> (Chapters?, UITextSearchingFindSession) {
                let source = Chapters(initial: _TextRange(from: 2, to: 6))
                source.selectedTextRange = _TextRange(from: 0, to: 0)
                return (source, UITextSearchingFindSession(searchableObject: source))
            }
            let session: UITextSearchingFindSession
            var chapters: Chapters?
            (chapters, session) = start()
            session.performSearch(query: "gate", options: nil)
            #expect(session.highlightedResultIndex == 0 && chapters?.highlighted == "B")
            let batch = try #require(chapters?.pending)
            batch.foundRange(_TextRange(from: 5, to: 9), searchString: "gate", document: "A")
            batch.finishedSearching()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(session.resultCount == 2 && session.highlightedResultIndex == 1)
            #expect(chapters?.highlighted == "B")
            session.highlightNextResult(in: .backward)
            #expect(chapters?.highlighted == "A")
            #expect(session.supportsReplacement)
            chapters = nil
            #expect(!session.supportsReplacement)
            session.invalidateFoundResults()
            batch.foundRange(_TextRange(from: 3, to: 7), searchString: "gate", document: "C")
            #expect(session.resultCount == 0 && batch.allFoundRanges.count == 2)
        }

        @Test func findNavigatorDisablesResultControlsWhenSessionCloses() throws {
            let interaction = UIFindInteraction()
            let navigator = _FindNavigator(interaction: interaction)
            navigator.searchField.text = "gate"
            let chapters = Chapters(initial: _TextRange(from: 2, to: 6))
            let session = UITextSearchingFindSession(searchableObject: chapters)
            session.performSearch(query: "gate", options: nil)
            navigator.update(session: session)
            let count = try #require(navigator.subviews.compactMap { $0 as? UILabel }.first)
            let controls = navigator.subviews.compactMap { $0 as? UIButton }.filter {
                ["Previous", "Next", "Replace", "All"].contains($0.accessibilityLabel ?? "")
            }
            #expect(controls.count == 4 && controls.allSatisfy { $0.isEnabled })
            #expect(count.text == "1 of 1")
            navigator.update(session: nil)
            #expect(controls.allSatisfy { !$0.isEnabled })
            #expect(!UITextSearchingFindSession().supportsReplacement)
            withExtendedLifetime(chapters) {}
        }
    }
}

extension SharedStateTests.EditingContentRecoveryTests {
    private final class FindPanelSession: UITextSearchingFindSession {
        override var allowsReplacement: Bool { true }
    }

    @Test func highlightedMatchCannotBeReplacedOnceTheBackingDocumentCloses() throws {
        var document: Chapters? = Chapters(initial: _TextRange(from: 0, to: 4))
        weak var released = document
        let session = FindPanelSession(searchableObject: try #require(document))
        session.performSearch(query: "Gate", options: nil)
        try #require(session.highlightedResultIndex == 0)
        #expect(session.allowsReplacementForCurrentlyHighlightedResult)
        document = nil
        #expect(released == nil)
        #expect(!session.allowsReplacementForCurrentlyHighlightedResult)
        #expect(session.resultCount == 1 && !session.supportsReplacement)
    }

    private final class DisconnectingStorageDelegate: NSObject, NSTextContentStorageDelegate {
        var requested = [NSRange]()
        func textContentStorage(_ storage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
            requested.append(range)
            storage.textStorage = nil
            return nil
        }
    }

    @Test func losingTheBackingStoreDuringParagraphEnumerationDoesNotResurrectText() throws {
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "Draft")
        let delegate = DisconnectingStorageDelegate()
        storage.delegate = delegate
        var paragraph: NSTextParagraph?
        _ = storage.enumerateTextElements(from: nil, options: []) {
            paragraph = $0 as? NSTextParagraph
            return false
        }
        #expect(delegate.requested == [NSRange(location: 0, length: 5)])
        #expect(paragraph?.attributedString.string == "")
        #expect(storage.documentRange.isEmpty && storage.textStorage == nil)
        storage.delegate = nil
        storage.attributedString = NSAttributedString(string: "Published")
        let current = try #require(storage.textElements(for: storage.documentRange).first as? NSTextParagraph)
        #expect(current.attributedString.string == "Published")
    }

    private final class ClosingRange: NSTextRange {
        weak var storage: NSTextContentStorage?
        override var location: any NSTextLocation {
            storage?.textStorage = nil
            return super.location
        }
    }

    @Test func aTerminalCaretKeepsItsPositionDuringDocumentClosure() throws {
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "Notes")
        let end = storage.documentRange.endLocation
        let selection = try #require(ClosingRange(location: end, end: end))
        selection.storage = storage
        let adjusted = try #require(storage.adjustedRange(from: selection, forEditingTextSelection: true))
        #expect(storage.documentRange.isEmpty)
        #expect(adjusted.isEmpty && adjusted.location.compare(end) == .orderedSame)
    }

    private final class PendingLayout: NSTextLayoutManager {
        let pending = NSTextLayoutFragment()
        var deferred = true
        var requests = 0
        override func enumerateTextLayoutFragments(from location: (any NSTextLocation)?,
                                                   options: NSTextLayoutFragment.EnumerationOptions,
                                                   using block: (NSTextLayoutFragment) -> Bool) -> (any NSTextLocation)? {
            if !deferred { return super.enumerateTextLayoutFragments(from: location, options: options, using: block) }
            requests += 1
            _ = block(pending)
            return pending.rangeInElement.endLocation
        }
    }

    @Test func textViewAcceptsAnEstimatedFragmentBeforeTheFirstCompletedLayout() {
        let storage = NSTextContentStorage()
        let manager = PendingLayout()
        let container = NSTextContainer(size: CGSize(width: 200, height: 0))
        manager.textContainer = container
        storage.addTextLayoutManager(manager)
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 120), textContainer: container)
        view.text = "Measuring"
        view.layoutIfNeeded()
        let pending = view.sizeThatFits(CGSize(width: 200, height: 300))
        #expect(manager.requests > 0 && pending.height.isFinite)
        #expect(view.textLayoutManager === manager)
        manager.deferred = false
        view.text = "Measuring\nThe next line"
        view.setNeedsLayout()
        view.layoutIfNeeded()
        #expect(view.sizeThatFits(CGSize(width: 200, height: 300)).height > pending.height)
        #expect(view.text == "Measuring\nThe next line")
    }
}
