import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextNavigationRenderingPathTests {
        /// A layout client can know the document range before word boundaries and caret positions are available.
        private final class DeferredMetrics: NSTextLayoutManager {
            var boundariesReady = false
            var trailingStop = false
            var unrepresentableOffset: Int?

            override func location(_ location: any NSTextLocation, offsetBy offset: Int) -> (any NSTextLocation)? {
                if offset == unrepresentableOffset { return nil }
                return super.location(location, offsetBy: offset)
            }

            override func textRange(for unit: NSTextSelection.Granularity, enclosing location: any NSTextLocation) -> NSTextRange? {
                boundariesReady ? super.textRange(for: unit, enclosing: location) : nil
            }

            override func lineFragmentRange(for point: CGPoint, inContainerAt location: any NSTextLocation) -> NSTextRange? {
                documentRange
            }

            override func enumerateCaretOffsetsInLineFragment(at location: any NSTextLocation,
                    using block: (CGFloat, any NSTextLocation, Bool, UnsafeMutablePointer<ObjCBool>) -> Void) {
                if trailingStop {
                    var stop = ObjCBool(false)
                    block(12, location, false, &stop)
                }
            }

            override func enumerateSubstrings(from location: any NSTextLocation, options: NSString.EnumerationOptions,
                    using block: (String?, NSTextRange, NSTextRange?, UnsafeMutablePointer<ObjCBool>) -> Void) {
                super.enumerateSubstrings(from: location, options: options.union(.substringNotRequired), using: block)
            }
        }

        @Test func delayedBreaksPreserveSelectionsWhileBackwardDragsStillReachTheDocumentStart() throws {
            useTestFonts()
            let storage = NSTextContentStorage()
            storage.attributedString = NSAttributedString(string: "North gate")
            let manager = DeferredMetrics()
            manager.textContainer = NSTextContainer(size: CGSize(width: 220, height: 80))
            storage.addTextLayoutManager(manager)
            let doc = storage.documentRange
            let gate = try #require(storage.location(doc.location, offsetBy: 6))
            let tail = try #require(NSTextRange(location: gate, end: doc.endLocation))
            let anchor = NSTextSelection(range: tail, affinity: .downstream, granularity: .character)
            let nav = manager.textSelectionNavigation
            manager.unrepresentableOffset = -1
            let grown = nav.textSelection(for: .word, enclosing: anchor)
            #expect(grown.textRanges == [tail])
            #expect(grown.granularity == .word)
            let lineStart = nav.destinationSelection(for: anchor, direction: .backward, destination: .line,
                                                     extending: false, confined: false)
            #expect(lineStart?.textRanges == [NSTextRange(location: gate)])
            for trailing in [false, true] {
                manager.trailingStop = trailing
                let drag = nav.textSelections(interactingAt: CGPoint(x: 12, y: 8), inContainerAt: doc.location,
                                              anchors: [anchor], modifiers: [.extend], selecting: true,
                                              bounds: CGRect(x: 0, y: 0, width: 220, height: 80))
                #expect(drag.first?.textRanges == [doc])
            }
            manager.boundariesReady = true
            manager.unrepresentableOffset = nil
            let word = nav.textSelection(for: .word, enclosing: CGPoint(x: 12, y: 8), inContainerAt: doc.location)
            let selected = try #require(word?.textRanges.first)
            #expect(storage.offset(from: doc.location, to: selected.endLocation) == 5)
        }

        @Test func aRangeOnlyTextProviderCanDeleteAndNavigateWithoutDisclosingTheText() throws {
            useTestFonts()
            let storage = NSTextContentStorage()
            storage.attributedString = NSAttributedString(string: "Last stop.")
            let manager = DeferredMetrics()
            manager.boundariesReady = true
            manager.textContainer = NSTextContainer(size: CGSize(width: 220, height: 100))
            storage.addTextLayoutManager(manager)
            let doc = storage.documentRange
            let nav = manager.textSelectionNavigation
            let caret = NSTextSelection(doc.endLocation, affinity: .downstream)
            let deleted = nav.deletionRanges(for: caret, direction: .backward, destination: .character, allowsDecomposition: true)
            let last = try #require(deleted.first)
            #expect(storage.offset(from: last.location, to: last.endLocation) == 1)
            let fromStart = NSTextSelection(doc.location, affinity: .downstream)
            let throughLine = nav.destinationSelection(for: fromStart, direction: .forward, destination: .line,
                                                        extending: true, confined: false)
            #expect(throughLine?.textRanges == [doc])
            let vertical = nav.destinationSelection(for: fromStart, direction: .down, destination: .word,
                                                     extending: false, confined: false)
            #expect(vertical?.textRanges == [NSTextRange(location: doc.endLocation)])
            #expect(storage.attributedString?.string == "Last stop.")
        }

        private final class InsertionPoint: NSTextRange {
            required init?(location: any NSTextLocation, end endLocation: (any NSTextLocation)?) {
                if let endLocation, location.compare(endLocation) != .orderedSame { return nil }
                super.init(location: location, end: endLocation)
            }
        }

        @Test func customInsertionRangesStayCollapsedAndDuplicateAnchorsAreMerged() throws {
            let storage = NSTextContentStorage()
            storage.attributedString = NSAttributedString(string: "Exit")
            let doc = storage.documentRange
            let insertion = try #require(InsertionPoint(location: doc.location, end: nil))
            let result = insertion.union(doc)
            #expect(result.isEmpty && result.isEqual(to: insertion))
            let selection = NSTextSelection([insertion, doc, NSTextRange(location: doc.endLocation)],
                                            affinity: .upstream, granularity: .word)
            #expect(selection.textRanges == [doc, NSTextRange(location: doc.endLocation)])
        }

        @Test func anIndexRebuildSwitchesBetweenGreekAndDefaultAlphabetWithoutStaleSections() {
            let collation = UILocalizedIndexedCollation.current()
            collation._use(Locale(identifier: "el_GR"))
            #expect(collation.sectionTitles.first == "Α" && collation.sectionTitles.last == "#")
            #expect(collation.section(for: "Δέλτα", by: { $0 }) == 3)
            collation._use(Locale(identifier: ""))
            #expect(collation.sectionIndexTitles.first == "A")
            #expect(collation.section(for: "Δέλτα", by: { $0 }) == 26)
        }
    }
}
