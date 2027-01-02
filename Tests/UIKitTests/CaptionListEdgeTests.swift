import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct CaptionListEdgeTests {
        @Test func editorSelectsQuotedSentencesAndNavigatesBackFromTrailingLine() throws {
            useTestFonts()
            let view = UITextView(frame: CGRect(x: 0, y: 0, width: 400, height: 160))
            view.text = "  “Ready?!”   Gate 3.5.\nNext"
            let tokenizer = UITextInputStringTokenizer(textInput: view)
            let start = view.beginningOfDocument
            let end = view.endOfDocument
            let ahead = UITextDirection.storage(.forward)
            let back = UITextDirection.storage(.backward)
            let quoted = try #require(view.position(from: start, offset: 4))
            let sentence = try #require(tokenizer.rangeEnclosingPosition(quoted, with: .sentence, inDirection: ahead))
            #expect(view.text(in: sentence) == "“Ready?!”")
            let line = try #require(tokenizer.rangeEnclosingPosition(end, with: .line, inDirection: ahead))
            #expect(view.text(in: line) == "Next")
            let previous = try #require(tokenizer.position(from: line.start, toBoundary: .sentence, inDirection: back))
            let decimal = try #require(tokenizer.rangeEnclosingPosition(previous, with: .sentence, inDirection: ahead))
            #expect(view.text(in: decimal) == "Gate 3.5.")
            view.replace(decimal, withText: "Platform 4.")
            #expect(view.text == "  “Ready?!”   Platform 4.\nNext")
        }

        private final class CaptionStorage: NSTextStorage {
            var edits = [NSRange]()
            override func setAttributes(_ attrs: [NSAttributedString.Key: Any]?, range: NSRange) {
                edits.append(range)
                super.setAttributes(attrs, range: range)
            }
        }

        @Test func mergingStylesPreservesEachRunAndUpdatesOnlyOneLayoutManager() {
            useTestFonts()
            let caption = CaptionStorage()
            caption.replaceCharacters(in: NSRange(location: 0, length: 0), with: "ABCDEF")
            let all = NSRange(location: 0, length: 6)
            let right = NSRange(location: 3, length: 3)
            caption.setAttributes([.foregroundColor: UIColor.red], range: all)
            caption.addAttribute(.underlineStyle, value: 1, range: right)
            caption.edits = []
            caption.addAttributes([.foregroundColor: UIColor.blue, .kern: 2], range: all)
            #expect(caption.edits.contains(right))
            #expect(caption.attributes(at: 1, effectiveRange: nil)[.foregroundColor] as? UIColor == .blue)
            #expect(caption.attributes(at: 4, effectiveRange: nil)[.underlineStyle] as? Int == 1)

            let storage = NSTextStorage(attributedString: caption)
            let manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            storage.addLayoutManager(manager)
            #expect(storage.layoutManagers.count == 1)
            storage.removeAttribute(.kern, range: right)
            #expect(storage.attribute(.kern, at: 4, effectiveRange: nil) == nil)
            #expect(storage.attribute(.kern, at: 1, effectiveRange: nil) as? Int == 2)
            let box = NSTextContainer(size: CGSize(width: 240, height: 120))
            manager.addTextContainer(box)
            box.exclusionPaths = [140, 50].map {
                UIBezierPath(rect: CGRect(x: CGFloat($0), y: 0, width: 30, height: 40))
            }
            var next = CGRect.zero
            let band = CGRect(x: 0, y: 0, width: 240, height: 18)
            let first = box.lineFragmentRect(forProposedRect: band, at: 0, writingDirection: .leftToRight, remaining: &next)
            #expect(first.maxX == 50)
            #expect(next.minX == 80 && next.maxX == band.maxX)
            let second = box.lineFragmentRect(forProposedRect: next, at: 3, writingDirection: .leftToRight, remaining: nil)
            #expect(second.minX == 80 && second.maxX == 140)
            manager.ensureLayout(for: box)
            #expect(manager.usedRect(for: box).height > 0)
        }

        @Test func dynamicCaptionAttributesScaleWithoutChangingTheirOriginalFont() throws {
            useTestFonts()
            let descriptor = UIFontDescriptor(fontAttributes: [.textStyle: UIFont.TextStyle.headline])
            let headline = UIFont(descriptor: descriptor, size: 0)
            #expect(headline.pointSize == UIFont.preferredFont(forTextStyle: .headline).pointSize)
            let serif = try #require(descriptor.withDesign(.serif))
            #expect(UIFont(descriptor: serif, size: 20).pointSize == 20)
            let family = try #require(UIFont.familyNames.first)
            let explicit = UIFontDescriptor(fontAttributes: [.family: family.lowercased()])
            #expect(UIFont(descriptor: explicit, size: 16).familyName.lowercased() == family.lowercased())
            let attributes: [NSAttributedString.Key: Any] = [.font: headline, .foregroundColor: UIColor.red]
            let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
            let scaled = try #require(attributes._adjustingFont(compatibleWith: traits))
            let adjusted = try #require(scaled[.font] as? UIFont)
            #expect(adjusted.pointSize > headline.pointSize)
            #expect(scaled[.foregroundColor] as? UIColor == .red)
        }
    }
}

extension SharedStateTests.CaptionListEdgeTests {
    @Test func attachmentFramesAndOverlaysSurviveUnboundedLayout() throws {
        useTestFonts()
        let body = NSMutableAttributedString(string: "Map ")
        for width in [14, 32] {
            let pin = NSTextAttachment()
            pin.bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: 18)
            body.append(NSAttributedString(attachment: pin))
        }
        body.append(NSAttributedString(string: "\nDirections"))
        let storage = NSTextContentStorage()
        storage.attributedString = body
        let manager = NSTextLayoutManager()
        manager.textContainer = NSTextContainer(size: .zero)
        storage.addTextLayoutManager(manager)
        let start = storage.documentRange.location
        let firstPin = try #require(storage.location(start, offsetBy: 4))
        let secondPin = try #require(storage.location(start, offsetBy: 5))
        let nextLine = try #require(storage.location(start, offsetBy: 7))
        var fragments = [NSTextLayoutFragment]()
        manager.enumerateTextLayoutFragments(from: firstPin, options: .ensuresLayout) {
            fragments.append($0)
            return true
        }
        try #require(fragments.count == 2)
        let first = fragments[0]
        let small = first.frameForTextAttachment(at: firstPin)
        let large = first.frameForTextAttachment(at: secondPin)
        #expect(small.width == 14 && large.width == 32)
        #expect(large.minX >= small.maxX)
        #expect(first.frameForTextAttachment(at: start) == .zero)
        #expect(first.textAttachmentViewProviders.isEmpty)
        let occupied = manager.usageBoundsForTextContainer
        #expect(occupied.width.isFinite && occupied.width >= large.maxX)
        let directions = try #require(NSTextRange(location: nextLine, end: storage.documentRange.endLocation))
        let title = try #require(NSTextRange(location: start, end: firstPin))
        manager.setRenderingAttributes([.underlineStyle: 1], for: directions)
        manager.setRenderingAttributes([.foregroundColor: UIColor.blue], for: title)
        var runs = [NSTextRange]()
        manager.enumerateRenderingAttributes(from: start, reverse: false) { _, _, range in
            runs.append(range)
            return true
        }
        #expect(runs == [title, directions])
        #expect(manager.usageBoundsForTextContainer == occupied)
        #expect(storage.attributedString?.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
    }

    @Test func editorSelectsWhitespaceAndResolvesSoftWrapAffinity() throws {
        useTestFonts()
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "Visit   gallery. Walk through the east entrance.")
        let manager = NSTextLayoutManager()
        manager.textContainer = NSTextContainer(size: CGSize(width: 90, height: 0))
        storage.addTextLayoutManager(manager)
        let start = storage.documentRange.location
        let gap = try #require(storage.location(start, offsetBy: 6))
        let space = try #require(manager.textRange(for: .word, enclosing: gap))
        #expect(storage.offset(from: start, to: space.location) == 5)
        #expect(storage.offset(from: start, to: space.endLocation) == 8)
        let terminal = try #require(manager.textRange(for: .sentence, enclosing: storage.documentRange.endLocation))
        #expect(storage.offset(from: start, to: terminal.location) == 17)
        let fragment = try #require(manager.textLayoutFragment(for: start))
        let lines = fragment.textLineFragments
        try #require(lines.count > 1)
        let boundary = try #require(storage.location(start, offsetBy: lines[1].characterRange.location))
        #expect(fragment.textLineFragment(for: boundary, isUpstreamAffinity: true) === lines[0])
        #expect(fragment.textLineFragment(for: boundary, isUpstreamAffinity: false) === lines[1])
        let navigation = manager.textSelectionNavigation
        navigation.allowsNonContiguousRanges = true
        let anchor = NSTextSelection(range: terminal, affinity: .downstream, granularity: .word)
        let selected = navigation.textSelections(interactingAt: CGPoint(x: 6, y: 3), inContainerAt: start,
            anchors: [NSTextSelection(range: space, affinity: .downstream, granularity: .word), anchor],
            modifiers: [.multiple, .extend], selecting: true, bounds: manager.usageBoundsForTextContainer)
        try #require(selected.count == 2)
        #expect(selected.first?.textRanges == [space])
        #expect(selected.last?.textRanges == [storage.documentRange])
        #expect((start as? NSObject)?.isEqual(storage.documentRange.location) == true)
    }

    private final class BreakPolicy: NSObject, NSLayoutManagerDelegate {
        var candidates = [Int]()
        func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt charIndex: Int) -> Bool {
            candidates.append(charIndex)
            return candidates.count > 1
        }
    }

    @Test func justifiedParagraphSkipsExclusionAndRespectsVetoedBreak() throws {
        useTestFonts()
        let style = NSMutableParagraphStyle()
        style.alignment = .justified
        let words = String(repeating: "red blue green ", count: 8)
        let text = NSAttributedString(string: words, attributes: [.font: UIFont.systemFont(ofSize: 14), .paragraphStyle: style])
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let delegate = BreakPolicy()
        manager.delegate = delegate
        let container = NSTextContainer(size: CGSize(width: 180, height: 500))
        container.exclusionPaths = [UIBezierPath(rect: CGRect(x: 0, y: 0, width: 200, height: 22))]
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        var range = NSRange()
        let first = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: &range)
        try #require(delegate.candidates.count > 1)
        #expect(first.minY >= 22)
        #expect(delegate.candidates[0] > delegate.candidates[1])
        #expect(NSMaxRange(range) == delegate.candidates[1])
        #expect(manager.glyphRange(for: container).length == text.length)
    }

    @Test func fallbackLineEstimatesPlaceCaretsAcrossPartialLastLine() {
        let text = NSAttributedString(string: "ABCDE", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let lines = _TK2.estimatedLines(text, content: text.length, width: 16)
        #expect(lines.map(\.utf16Range) == [0..<2, 2..<4, 4..<5])
        #expect(lines.last?.carets.map(\.utf16Offset) == [4, 5])
        #expect(lines.last?.width == 8)
    }
}

extension SharedStateTests.CaptionListEdgeTests {
    @Test func navigationAtDocumentEdgesKeepsCaretInsideDocument() throws {
        useTestFonts()
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "  North. South.  ")
        let manager = NSTextLayoutManager()
        manager.textContainer = NSTextContainer(size: CGSize(width: 240, height: 100))
        storage.addTextLayoutManager(manager)
        let navigation = manager.textSelectionNavigation
        let units: [NSTextSelectionNavigation.Destination] = [.word, .sentence]
        for unit in units {
            for forward in [true, false] {
                let edge = forward ? storage.documentRange.endLocation : storage.documentRange.location
                let caret = NSTextSelection(edge, affinity: .downstream)
                let moved = try #require(navigation.destinationSelection(for: caret, direction: forward ? .forward : .backward,
                    destination: unit, extending: false, confined: true))
                #expect(moved.textRanges == caret.textRanges)
                let deleted = navigation.deletionRanges(for: caret, direction: forward ? .forward : .backward,
                    destination: unit, allowsDecomposition: false)
                #expect(deleted.isEmpty)
            }
        }
    }

    @Test func nestedListRestartsChildNumberingAndKeepsParentSequence() {
        useTestFonts()
        let body = NSMutableAttributedString(string: "")
        let parent = NSTextList(markerFormat: .decimal, options: 0)
        let child = NSTextList(markerFormat: .lowercaseRoman, options: 0)
        for (i, line) in ["North\n", "Museum\n", "Gallery\n", "South\n", "Lake"].enumerated() {
            let style = NSMutableParagraphStyle()
            style.textLists = i == 0 || i == 3 ? [parent] : [parent, child]
            style.headIndent = 44
            style.firstLineHeadIndent = 44
            body.append(NSAttributedString(string: line, attributes: [.paragraphStyle: style]))
        }
        let storage = NSTextContentStorage()
        storage.attributedString = body
        let manager = NSTextLayoutManager()
        manager.textContainer = NSTextContainer(size: CGSize(width: 240, height: 200))
        storage.addTextLayoutManager(manager)
        var markers = [String]()
        manager.enumerateTextLayoutFragments(from: nil, options: .ensuresLayout) {
            if let marker = $0._listMarker { markers.append(marker) }
            return true
        }
        #expect(markers == ["1.", "i.", "ii.", "2.", "i."])
        #expect(storage.attributedString?.string == body.string)
    }

    @Test func decimalTabStopsAlignValuesWithDifferentDigitCounts() {
        useTestFonts()
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: 140,
            options: [.columnTerminators: CharacterSet(charactersIn: ".")])]
        let text = NSAttributedString(string: "A\t7.25\nB\t120.5", attributes: [.paragraphStyle: style])
        let manager = NSLayoutManager()
        let storage = NSTextStorage(attributedString: text)
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size: CGSize(width: 200, height: 100))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        for decimal in [3, 12] {
            #expect(abs(manager.location(forGlyphAt: decimal).x - 140) < 0.5)
        }
    }
}
