// lint-allow: loosened: the fragment count depends on the font; the checks after it require exactly the fragments that meet the viewport.
import Foundation
import Rasterizer
import Testing
@testable import UIKit

extension SharedStateTests {
/// TextKit 2: content storage, layout manager, fragments, viewport layout, selections and navigation.
@MainActor @Suite(.serialized) struct TextKit2Tests {
    let font = UIFont.systemFont(ofSize: 16)

    /// A content storage holding `text` and a layout manager laying it out `width` points wide.
    private func stack(_ text: String, width: CGFloat = 200) -> (NSTextContentStorage, NSTextLayoutManager, NSTextContainer) {
        useTestFonts()
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: text, attributes: [.font: font])
        let manager = NSTextLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width, height: 0))
        manager.textContainer = container
        storage.addTextLayoutManager(manager)
        return (storage, manager, container)
    }

    private func loc(_ storage: NSTextContentStorage, _ offset: Int) -> any NSTextLocation {
        storage.location(storage.documentRange.location, offsetBy: offset)!
    }

    private func range(_ storage: NSTextContentStorage, _ a: Int, _ b: Int) -> NSTextRange {
        NSTextRange(location: loc(storage, a), end: loc(storage, b))!
    }

    private func offsets(_ storage: NSTextContentStorage, _ r: NSTextRange?) -> [Int] {
        guard let r else { return [] }
        let start = storage.documentRange.location
        return [storage.offset(from: start, to: r.location), storage.offset(from: start, to: r.endLocation)]
    }

    private func offset(_ storage: NSTextContentStorage, _ l: (any NSTextLocation)?) -> Int? {
        l.map { storage.offset(from: storage.documentRange.location, to: $0) }
    }

    // MARK: Ranges and elements

    @Test func rangesCompareContainAndCombine() {
        let (s, _, _) = stack("0123456789")
        let a = range(s, 2, 5), b = range(s, 4, 8), c = range(s, 6, 7)
        #expect(NSTextRange(location: loc(s, 5), end: loc(s, 2)) == nil)
        #expect(!a.isEmpty && NSTextRange(location: loc(s, 3)).isEmpty)
        #expect(a.contains(loc(s, 2)) && a.contains(loc(s, 4)) && !a.contains(loc(s, 5)))
        #expect(range(s, 0, 9).contains(b) && !a.contains(b))
        #expect(a.intersects(b) && !a.intersects(c))
        #expect(!range(s, 2, 4).intersects(range(s, 4, 6)))
        #expect(NSTextRange(location: loc(s, 4)).intersects(range(s, 2, 4)))
        #expect(offsets(s, a.intersection(b)) == [4, 5])
        #expect(a.intersection(c) == nil)
        #expect(offsets(s, a.union(c)) == [2, 7])
        #expect(a.isEqual(to: range(s, 2, 5)) && a == range(s, 2, 5))
        #expect(s.location(loc(s, 9), offsetBy: 2) == nil && s.location(loc(s, 0), offsetBy: -1) == nil)
    }

    @Test func contentStorageMakesParagraphs() {
        let (s, _, _) = stack("One\nTwo two\r\n\nFour")
        var texts: [String] = []
        var ranges: [[Int]] = []
        let end = s.enumerateTextElements(from: nil, options: []) { element in
            let p = element as! NSTextParagraph
            texts.append(p.attributedString.string)
            ranges.append(offsets(s, p.elementRange))
            return true
        }
        #expect(texts == ["One\n", "Two two\r\n", "\n", "Four"])
        #expect(ranges == [[0, 4], [4, 13], [13, 14], [14, 18]])
        #expect(offset(s, end) == 18)
        let second = s.textElements(for: range(s, 5, 6)).first as! NSTextParagraph
        #expect(offsets(s, second.paragraphContentRange) == [4, 11])
        #expect(offsets(s, second.paragraphSeparatorRange) == [11, 13])
        #expect((s.textElements(for: range(s, 15, 16)).first as! NSTextParagraph).paragraphSeparatorRange == nil)
        #expect(s.textElements(for: range(s, 2, 14)).count == 3)

        var reversed: [String] = []
        _ = s.enumerateTextElements(from: loc(s, 5), options: .reverse) { e in
            reversed.append((e as! NSTextParagraph).attributedString.string)
            return true
        }
        #expect(reversed == ["Two two\r\n", "One\n"])
        // Stopping early returns where enumeration ended.
        let stop = s.enumerateTextElements(from: nil, options: []) { _ in false }
        #expect(offset(s, stop) == 4)
        #expect(s.attributedString(for: second)?.string == "Two two\r\n")
        #expect((s.textElement(for: NSAttributedString(string: "x")) as? NSTextParagraph)?.attributedString.string == "x")
        #expect(s.textStorage != nil && !s.includesTextListMarkers)
    }

    private final class StorageDelegate: NSObject, NSTextContentStorageDelegate {
        func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
            let text = textContentStorage.attributedString!.attributedSubstring(from: range).string
            guard text.hasPrefix("#") else { return nil }
            return NSTextParagraph(attributedString: NSAttributedString(string: text.uppercased()))
        }
        func textContentManager(_ textContentManager: NSTextContentManager, shouldEnumerate textElement: NSTextElement,
                                options: NSTextContentManager.EnumerationOptions) -> Bool {
            (textElement as? NSTextParagraph)?.attributedString.string.hasPrefix("skip") != true
        }
    }

    @Test func storageDelegateMakesAndHidesParagraphs() {
        let (s, manager, _) = stack("# title\nskip me\nbody")
        let delegate = StorageDelegate()
        defer { withExtendedLifetime(delegate) {} }
        s.delegate = delegate
        s.performEditingTransaction {}
        var texts: [String] = []
        _ = s.enumerateTextElements(from: nil, options: []) { texts.append(($0 as! NSTextParagraph).attributedString.string); return true }
        #expect(texts == ["# TITLE\n", "body"])
        var fragments = 0
        manager.enumerateTextLayoutFragments(from: nil) { _ in fragments += 1; return true }
        #expect(fragments == 2)
    }

    @Test func adjustedRangeKeepsGraphemeClustersWhole() {
        let (s, _, _) = stack("a👍🏽b")
        // 👍🏽 is 4 UTF-16 units at 1..<5.
        #expect(offsets(s, s.adjustedRange(from: range(s, 2, 3), forEditingTextSelection: true)) == [1, 5])
        #expect(offsets(s, s.adjustedRange(from: NSTextRange(location: loc(s, 3)), forEditingTextSelection: true)) == [1, 1])
    }

    // MARK: Layout

    @Test func fragmentsStackAndWrap() throws {
        let long = String(repeating: "wrapping words ", count: 12)
        let (s, manager, _) = stack("Short\n\(long)\nEnd")
        var frames: [CGRect] = []
        var states: [NSTextLayoutFragment.State] = []
        manager.enumerateTextLayoutFragments(from: nil) { f in states.append(f.state); return true }
        #expect(states.allSatisfy { $0 == .estimatedUsageBounds || $0 == .none })
        manager.enumerateTextLayoutFragments(from: nil, options: .ensuresLayout) { f in
            frames.append(f.layoutFragmentFrame)
            #expect(f.state == .layoutAvailable)
            return true
        }
        #expect(frames.count == 3)
        #expect(frames[0].minY == 0 && frames[1].minY == frames[0].maxY && frames[2].minY == frames[1].maxY)
        #expect(frames.allSatisfy { $0.width == 200 })
        let middle = try #require(manager.textLayoutFragment(for: loc(s, 10)))
        #expect(middle.textLineFragments.count > 2)
        #expect(middle.leadingPadding == 5 && middle.trailingPadding == 5)
        // Lines tile the paragraph, the last one taking its separator.
        let lines = middle.textLineFragments
        #expect(lines.first?.characterRange.location == 0)
        #expect(NSMaxRange(lines.last!.characterRange) == long.utf16.count + 1)
        for (a, b) in zip(lines, lines.dropFirst()) {
            #expect(NSMaxRange(a.characterRange) == b.characterRange.location)
            #expect(b.typographicBounds.minY == a.typographicBounds.maxY)
            #expect(a.typographicBounds.width <= 200)
        }
        #expect(lines[0].glyphOrigin.x == 5 && lines[0].glyphOrigin.y > 0)
        #expect(manager.usageBoundsForTextContainer == CGRect(x: 0, y: 0, width: 200, height: frames[2].maxY))
        #expect(manager.textLayoutFragment(for: CGPoint(x: 10, y: frames[1].midY)) === middle)
        #expect(manager.textLayoutFragment(for: CGPoint(x: 10, y: frames[2].maxY + 50)) == nil)
    }

    @Test func containerWidthChangesRelayout() throws {
        let (s, manager, container) = stack(String(repeating: "word ", count: 20))
        let narrow = try #require(manager.textLayoutFragment(for: loc(s, 0))).textLineFragments.count
        container.size = CGSize(width: 1000, height: 0)
        let wide = try #require(manager.textLayoutFragment(for: loc(s, 0))).textLineFragments.count
        #expect(wide < narrow)
        #expect(container.textLayoutManager === manager)
        // No width limit: lines run to the paragraph's end.
        container.size = .zero
        #expect(try #require(manager.textLayoutFragment(for: loc(s, 0))).textLineFragments.count == 1)
    }

    @Test func editingRelaysOutOnlyChangedParagraphs() throws {
        let (s, manager, _) = stack("alpha\nbeta\ngamma")
        manager.ensureLayout(for: s.documentRange)
        let first = try #require(manager.textLayoutFragment(for: loc(s, 0)))
        manager.replaceContents(in: range(s, 6, 10), with: NSAttributedString(string: "BETA BETA\nnew", attributes: [.font: font]))
        #expect(s.attributedString?.string == "alpha\nBETA BETA\nnew\ngamma")
        var texts: [String] = []
        var states: [NSTextLayoutFragment.State] = []
        manager.enumerateTextLayoutFragments(from: nil) { f in
            texts.append((f.textElement as! NSTextParagraph).attributedString.string)
            states.append(f.state)
            return true
        }
        #expect(texts == ["alpha\n", "BETA BETA\n", "new\n", "gamma"])
        // The first and last paragraphs kept their layout; the new ones are estimated.
        #expect(states == [.layoutAvailable, .estimatedUsageBounds, .estimatedUsageBounds, .layoutAvailable])
        #expect(manager.textLayoutFragment(for: loc(s, 0)) === first)

        var inside = false
        s.performEditingTransaction {
            inside = s.hasEditingTransaction
            s.replaceContents(in: range(s, 0, 6), with: nil)
        }
        #expect(inside && !s.hasEditingTransaction)
        #expect(s.attributedString?.string == "BETA BETA\nnew\ngamma")
        #expect(offsets(s, manager.textLayoutFragment(for: loc(s, 0))?.rangeInElement) == [0, 10])
    }

    @Test func editsKeepTheElementsAndFragmentsTheyDontTouch() throws {
        let text = (0..<30).map { "Paragraph \($0)" }.joined(separator: "\n")
        let (s, manager, _) = stack(text)
        manager.ensureLayout(for: s.documentRange)
        var before: [NSTextLayoutFragment] = []
        manager.enumerateTextLayoutFragments(from: nil) { before.append($0); return true }
        let elementsBefore = before.map { $0.textElement! }
        // Type two characters into paragraph 10, then delete across paragraphs 20 and 21.
        let p10 = try #require(before[10].textElement?.elementRange)
        let at = s.offset(from: s.documentRange.location, to: p10.location) + 3
        manager.replaceContents(in: range(s, at, at), with: NSAttributedString(string: "xy", attributes: [.font: font]))
        let p20 = (s.attributedString!.string as NSString).range(of: "Paragraph 20").location
        manager.replaceContents(in: range(s, p20 + 2, p20 + 15), with: NSAttributedString(string: "", attributes: [.font: font]))
        var after: [NSTextLayoutFragment] = []
        manager.enumerateTextLayoutFragments(from: nil) { after.append($0); return true }
        #expect(after.count == 29)
        let string = s.attributedString!.string as NSString
        for (i, f) in after.enumerated() {
            // Every fragment's range holds exactly its element's text.
            let r = NSRange(location: offset(s, f.rangeInElement.location)!, length: s.offset(from: f.rangeInElement.location, to: f.rangeInElement.endLocation))
            #expect(string.substring(with: r) == (f.textElement as! NSTextParagraph).attributedString.string, "fragment \(i)")
            #expect(f.textElement?.elementRange?.isEqual(to: f.rangeInElement) == true)
        }
        // Untouched paragraphs before and after the edits are the same objects, still laid out.
        for i in [0, 9, 11, 19, 22, 29] {
            let j = i > 21 ? i - 1 : i
            #expect(after[j] === before[i] && after[j].textElement === elementsBefore[i] && after[j].state == .layoutAvailable, "paragraph \(i)")
        }
        #expect(after[10] !== before[10] && after[20] !== before[20])
        #expect((after[10].textElement as! NSTextParagraph).attributedString.string == "Parxyagraph 10\n")
        // Frames still stack after the moves.
        for (a, b) in zip(after, after.dropFirst()) { #expect(b.layoutFragmentFrame.minY == a.layoutFragmentFrame.maxY) }
    }

    @Test func pointsAndBoundsFindFragmentsInALongDocument() throws {
        let text = (0..<500).map { "Line \($0)" }.joined(separator: "\n")
        let (s, manager, _) = stack(text)
        let target = try #require(manager.textLayoutFragment(for: loc(s, (text as NSString).range(of: "Line 300").location)))
        let frame = target.layoutFragmentFrame
        #expect(manager.textLayoutFragment(for: CGPoint(x: 5, y: frame.midY)) === target)
        #expect(manager.textLayoutFragment(for: CGPoint(x: 5, y: frame.minY)) === target)
        manager.ensureLayout(for: CGRect(x: 0, y: frame.minY, width: 200, height: frame.height * 3))
        var laidOut: [Int] = []
        manager.enumerateTextLayoutFragments(from: nil) { f in
            if f.state == .layoutAvailable { laidOut.append(offset(s, f.rangeInElement.location)!) }
            return true
        }
        #expect(laidOut.count >= 3 && laidOut.count <= 6)
        #expect(laidOut.contains(offset(s, target.rangeInElement.location)!))
    }

    @Test func extraLineFragmentAfterAFinalNewline() {
        let (s, manager, _) = stack("one\n")
        var count = 0
        manager.enumerateTextLayoutFragments(from: nil) { _ in count += 1; return true }
        #expect(count == 1)
        var frames: [CGRect] = []
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) { f in
            frames.append(f.layoutFragmentFrame)
            return true
        }
        #expect(frames.count == 2 && frames[1].minY == frames[0].maxY && frames[1].height > 0)
        #expect(manager.usageBoundsForTextContainer.height == frames[1].maxY)
        // A caret at the end sits on the empty last line.
        var caret: CGRect?
        manager.enumerateTextSegments(in: NSTextRange(location: loc(s, 4)), type: .selection) { _, rect, _, _ in caret = rect; return false }
        #expect(caret?.minY == frames[1].minY && caret?.width == 0)
        // An empty document still has a line for the caret.
        let (empty, emptyManager, _) = stack("")
        var emptyCaret: CGRect?
        emptyManager.enumerateTextSegments(in: NSTextRange(location: empty.documentRange.location), type: .standard) { _, r, _, _ in
            emptyCaret = r; return true
        }
        #expect(emptyCaret?.height ?? 0 > 0)
    }

    private final class BubbleFragment: NSTextLayoutFragment {}
    private final class LayoutDelegate: NSObject, NSTextLayoutManagerDelegate {
        func textLayoutManager(_ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
                               in textElement: NSTextElement) -> NSTextLayoutFragment {
            BubbleFragment(textElement: textElement, range: textElement.elementRange)
        }
    }

    @Test func delegateMakesFragments() {
        let (storage, manager, _) = stack("a\nb")
        let delegate = LayoutDelegate()
        manager.delegate = delegate
        var kinds: [Bool] = []
        manager.enumerateTextLayoutFragments(from: nil) { kinds.append($0 is BubbleFragment); return true }
        #expect(kinds == [true, true])
        withExtendedLifetime((storage, delegate)) {}
    }

    // MARK: Segments and drawing

    @Test func selectionSegmentsCoverLines() throws {
        let (s, manager, _) = stack("first line\nsecond")
        var rects: [CGRect] = []
        var ranges: [[Int]] = []
        manager.enumerateTextSegments(in: range(s, 2, 14), type: .selection) { r, rect, baseline, _ in
            rects.append(rect); ranges.append(offsets(s, r)); #expect(baseline > 0); return true
        }
        #expect(ranges == [[2, 11], [11, 14]])
        #expect(rects.count == 2)
        // The selected newline extends the first line's highlight to the container's edge (less padding).
        #expect(rects[0].maxX == 195 && rects[0].minX > 5)
        #expect(rects[1].minX == 5 && rects[1].maxX < 100 && rects[1].minY == rects[0].maxY)
        var standard: [CGRect] = []
        manager.enumerateTextSegments(in: range(s, 2, 14), type: .standard) { _, rect, _, _ in standard.append(rect); return true }
        #expect(standard[0].maxX < 195)
        var nilRanges = 0
        manager.enumerateTextSegments(in: range(s, 2, 14), type: .highlight, options: [.rangeNotRequired, .headSegmentExtended]) { r, rect, _, _ in
            if r == nil { nilRanges += 1 }
            if nilRanges == 1 { #expect(rect.minX == 5) }
            return true
        }
        #expect(nilRanges == 2)
        // A caret: a zero-width segment at its position.
        var caret: CGRect?
        manager.enumerateTextSegments(in: NSTextRange(location: loc(s, 3)), type: .selection) { _, rect, _, _ in caret = rect; return true }
        let line = try #require(manager.textLayoutFragment(for: loc(s, 0))?.textLineFragments.first)
        #expect(caret?.width == 0 && caret?.minX == line.locationForCharacter(at: 3).x)
    }

    @Test func caretOffsetsAndLineFragmentHitTesting() throws {
        let (s, manager, _) = stack("abc def")
        var stops: [(CGFloat, Int, Bool)] = []
        manager.enumerateCaretOffsetsInLineFragment(at: loc(s, 2)) { x, l, leading, _ in stops.append((x, offset(s, l)!, leading)) }
        #expect(stops.count == 14)
        #expect(stops[0].0 == 5 && stops[0].1 == 0 && stops[0].2 && !stops[1].2)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.0 <= $1.0 })
        let line = try #require(manager.textLayoutFragment(for: loc(s, 0))?.textLineFragments.first)
        let x = line.locationForCharacter(at: 4).x
        #expect(line.characterIndex(for: CGPoint(x: x + 1, y: 5)) == 4)
        #expect(line.fractionOfDistanceThroughGlyph(for: CGPoint(x: x + 0.5, y: 5)) < 0.5)
        #expect(offsets(s, manager.lineFragmentRange(for: CGPoint(x: 50, y: 5), inContainerAt: loc(s, 0))) == [0, 7])
        #expect(manager.baseWritingDirection(at: loc(s, 0)) == .leftToRight)
    }

    @Test func standaloneLineFragment() {
        useTestFonts()
        let line = NSTextLineFragment(string: "Hello world", attributes: [.font: font], range: NSRange(location: 6, length: 5))
        #expect(line.characterRange == NSRange(location: 6, length: 5))
        #expect(line.typographicBounds.width > 10 && line.typographicBounds.height > 10)
        #expect(line.locationForCharacter(at: 6).x == 0 && line.locationForCharacter(at: 8).x > 0)
        #expect(line.characterIndex(for: CGPoint(x: -5, y: 0)) == 6)
    }

    @Test func fragmentsDrawTheirText() throws {
        let (s, manager, _) = stack("Drawn text")
        let fragment = try #require(manager.textLayoutFragment(for: loc(s, 0)))
        func inked(_ draw: (CGContext) -> Void) -> Int {
            let ctx = CGContext(bitmap: Bitmap(width: 200, height: 40))
            ctx.translateBy(x: 0, y: 40)
            ctx.scaleBy(x: 1, y: -1)
            draw(ctx)
            return stride(from: 3, to: ctx.bitmap.pixels.count, by: 4).filter { ctx.bitmap.pixels[$0] > 0 }.count
        }
        let plain = inked { fragment.draw(at: .zero, in: $0) }
        #expect(plain > 20)
        #expect(inked { fragment.textLineFragments[0].draw(at: fragment.textLineFragments[0].typographicBounds.origin, in: $0) } == plain)
        // A background rendering attribute paints behind the text.
        manager.addRenderingAttribute(.backgroundColor, value: UIColor.yellow, for: range(s, 0, 5))
        #expect(inked { fragment.draw(at: .zero, in: $0) } > plain + 100)
    }

    // MARK: Rendering attributes

    @Test func renderingAttributesSplitAndMerge() {
        let (s, manager, _) = stack("0123456789")
        manager.addRenderingAttribute(.foregroundColor, value: UIColor.red, for: range(s, 2, 6))
        manager.addRenderingAttribute(.underlineStyle, value: 1, for: range(s, 4, 8))
        manager.removeRenderingAttribute(.foregroundColor, for: range(s, 3, 4))
        var runs: [([Int], [String])] = []
        manager.enumerateRenderingAttributes(from: loc(s, 0), reverse: false) { _, attrs, r in
            runs.append((offsets(s, r), attrs.keys.map(\.rawValue).sorted())); return true
        }
        #expect(runs.map(\.0) == [[2, 3], [4, 6], [6, 8]])
        #expect(runs.map(\.1) == [["NSColor"], ["NSColor", "NSUnderline"], ["NSUnderline"]])
        var reversed: [[Int]] = []
        manager.enumerateRenderingAttributes(from: loc(s, 5), reverse: true) { _, _, r in reversed.append(offsets(s, r)); return true }
        #expect(reversed == [[4, 6], [2, 3]])
        manager.setRenderingAttributes([:], for: range(s, 0, 10))
        var any = false
        manager.enumerateRenderingAttributes(from: loc(s, 0), reverse: false) { _, _, _ in any = true; return true }
        #expect(!any)
        // Edits move them with the text.
        manager.addRenderingAttribute(.foregroundColor, value: UIColor.red, for: range(s, 5, 7))
        manager.replaceContents(in: range(s, 0, 0), with: NSAttributedString(string: "ab"))
        manager.enumerateRenderingAttributes(from: loc(s, 0), reverse: false) { _, _, r in #expect(offsets(s, r) == [7, 9]); return true }
        let link = NSTextLayoutManager.linkRenderingAttributes
        #expect(link[.foregroundColor] is UIColor && link[.underlineStyle] != nil)
        #expect(manager.renderingAttributes(forLink: "https://example.com", at: loc(s, 0)).count == link.count)
    }

    // MARK: Viewport

    private final class ViewportDelegate: NSObject, NSTextViewportLayoutControllerDelegate {
        var bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
        var calls: [String] = []
        var configured: [NSTextLayoutFragment] = []
        func viewportBounds(for textViewportLayoutController: NSTextViewportLayoutController) -> CGRect { bounds }
        func textViewportLayoutControllerWillLayout(_ c: NSTextViewportLayoutController) { calls.append("will"); configured = [] }
        func textViewportLayoutController(_ c: NSTextViewportLayoutController, configureRenderingSurfaceFor f: NSTextLayoutFragment) {
            calls.append("configure"); configured.append(f)
        }
        func textViewportLayoutControllerDidLayout(_ c: NSTextViewportLayoutController) { calls.append("did") }
        func textViewportLayoutControllerReceivedSetNeedsLayout(_ c: NSTextViewportLayoutController) { calls.append("setNeedsLayout") }
    }

    @Test func viewportLaysOutOnlyWhatsVisible() throws {
        // Paragraphs that wrap: how many meet the viewport depends on the font's line height, so the check is
        // that exactly those that meet it are laid out, not a fixed count.
        let text = (1...200).map { "Paragraph \($0) of the long document." }.joined(separator: "\n")
        let (s, manager, _) = stack(text, width: 150)
        let controller = manager.textViewportLayoutController
        #expect(controller.textLayoutManager === manager)
        let delegate = ViewportDelegate()
        defer { withExtendedLifetime(delegate) {} }
        controller.delegate = delegate
        var validated = 0
        manager.renderingAttributesValidator = { _, _ in validated += 1 }
        controller.layoutViewport()
        #expect(delegate.calls.first == "will" && delegate.calls.last == "did")
        let viewport = delegate.bounds
        #expect(delegate.configured.count > 1 && delegate.configured.count < 200)
        #expect(delegate.configured.contains { $0.textLineFragments.count > 1 })
        #expect(delegate.configured.allSatisfy { $0.layoutFragmentFrame.maxY >= viewport.minY && $0.layoutFragmentFrame.minY <= viewport.maxY })
        #expect(delegate.configured.first.map { $0.layoutFragmentFrame.minY <= viewport.minY } == true)
        #expect(delegate.configured.last.map { $0.layoutFragmentFrame.maxY >= viewport.maxY } == true)
        #expect(validated == delegate.configured.count)
        #expect(delegate.configured.allSatisfy { $0.state == .layoutAvailable })
        #expect(controller.viewportBounds == delegate.bounds)
        #expect(offset(s, controller.viewportRange?.location) == 0)
        var laidOut = 0
        manager.enumerateTextLayoutFragments(from: nil) { if $0.state == .layoutAvailable { laidOut += 1 }; return true }
        #expect(laidOut == delegate.configured.count)

        // Scrolled down: fragments there, starting past the first.
        delegate.bounds.origin.y = 2000
        controller.layoutViewport()
        let first = try #require(delegate.configured.first)
        #expect(first.layoutFragmentFrame.maxY >= 2000 && first.layoutFragmentFrame.minY <= 2000)
        #expect(offset(s, controller.viewportRange?.location)! > 0)
        // Revalidation only for fragments marked again.
        let before = validated
        manager.invalidateRenderingAttributes(for: first.rangeInElement)
        #expect(delegate.calls.last == "setNeedsLayout")
        controller.layoutViewport()
        #expect(validated == before + 1)

        let y = controller.relocateViewport(to: loc(s, (text as NSString).length - 3))
        #expect(y > 2000)
        let usage = manager.usageBoundsForTextContainer
        controller.adjustViewport(byVerticalOffset: -10)
        #expect(manager.usageBoundsForTextContainer.maxY == usage.maxY - 10)
    }

    // MARK: Selection and navigation

    @Test func selectionsNormalizeTheirRanges() {
        let (s, _, _) = stack("0123456789")
        let sel = NSTextSelection([range(s, 5, 8), range(s, 1, 3), range(s, 2, 6), NSTextRange(location: loc(s, 9))],
                                  affinity: .upstream, granularity: .word)
        #expect(sel.textRanges.map { offsets(s, $0) } == [[1, 8], [9, 9]])
        #expect(sel.affinity == .upstream && sel.granularity == .word && sel.isLogical && !sel.isTransient)
        sel.typingAttributes = [.font: font]
        sel.anchorPositionOffset = 12
        let other = sel.textSelection([range(s, 0, 1)])
        #expect(other.granularity == .word && other.typingAttributes.count == 1 && other.anchorPositionOffset == 12)
        let caret = NSTextSelection(loc(s, 4), affinity: .downstream)
        #expect(caret.textRanges.count == 1 && caret.textRanges[0].isEmpty && caret.granularity == .character)
        #expect(caret.secondarySelectionLocation == nil)
    }

    private func move(_ m: NSTextLayoutManager, _ s: NSTextContentStorage, from sel: NSTextSelection, _ direction: NSTextSelectionNavigation.Direction,
                      _ destination: NSTextSelectionNavigation.Destination, extending: Bool = false) -> NSTextSelection {
        m.textSelectionNavigation.destinationSelection(for: sel, direction: direction, destination: destination, extending: extending, confined: false)!
    }

    private func caret(_ s: NSTextContentStorage, _ offset: Int) -> NSTextSelection { NSTextSelection(loc(s, offset), affinity: .downstream) }
    private func at(_ s: NSTextContentStorage, _ sel: NSTextSelection) -> [Int] { offsets(s, sel.textRanges.first) }

    @Test func navigationMovesByUnits() {
        let (s, m, _) = stack("Hello wide world. Next one!\nSecond 👍🏽 line\nThird")
        #expect(m.textSelectionNavigation.textSelectionDataSource === m)
        #expect(at(s, move(m, s, from: caret(s, 0), .forward, .character)) == [1, 1])
        #expect(at(s, move(m, s, from: caret(s, 35), .forward, .character)) == [39, 39]) // over the emoji
        #expect(at(s, move(m, s, from: caret(s, 39), .left, .character)) == [35, 35])
        #expect(at(s, move(m, s, from: caret(s, 0), .backward, .character)) == [0, 0])
        #expect(at(s, move(m, s, from: caret(s, 1), .forward, .word)) == [5, 5])
        #expect(at(s, move(m, s, from: caret(s, 5), .forward, .word)) == [10, 10])
        #expect(at(s, move(m, s, from: caret(s, 8), .backward, .word)) == [6, 6])
        #expect(at(s, move(m, s, from: caret(s, 3), .forward, .sentence)) == [17, 17])
        #expect(at(s, move(m, s, from: caret(s, 20), .backward, .sentence)) == [18, 18])
        #expect(at(s, move(m, s, from: caret(s, 3), .forward, .paragraph)) == [27, 27])
        #expect(at(s, move(m, s, from: caret(s, 27), .forward, .paragraph)) == [44, 44])
        #expect(at(s, move(m, s, from: caret(s, 30), .backward, .paragraph)) == [28, 28])
        #expect(at(s, move(m, s, from: caret(s, 28), .backward, .paragraph)) == [0, 0])
        #expect(at(s, move(m, s, from: caret(s, 30), .forward, .document)) == [50, 50])
        #expect(at(s, move(m, s, from: caret(s, 30), .backward, .document)) == [0, 0])
        // A selection collapses to its end or start before moving by a character.
        let selected = NSTextSelection(range: range(s, 2, 4), affinity: .downstream, granularity: .character)
        #expect(at(s, move(m, s, from: selected, .forward, .character)) == [4, 4])
        #expect(at(s, move(m, s, from: selected, .backward, .character)) == [2, 2])
        // Extending grows the end, then shrinks back past the anchor.
        let grown = move(m, s, from: selected, .forward, .word, extending: true)
        #expect(at(s, grown) == [2, 5])
        let back = move(m, s, from: caret(s, 4), .backward, .character, extending: true)
        #expect(at(s, back) == [3, 4])
        #expect(at(s, move(m, s, from: back, .backward, .character, extending: true)) == [2, 4])
    }

    @Test func navigationMovesBetweenLines() {
        let long = String(repeating: "abcd ", count: 16) // wraps in 200 points
        let (s, m, _) = stack("\(long)\nshort\n\nlast")
        let lines = m.textLayoutFragment(for: loc(s, 0))!.textLineFragments
        #expect(lines.count >= 2)
        let secondLineStart = lines[1].characterRange.location
        // Down keeps the column.
        let down = move(m, s, from: caret(s, 2), .down, .line)
        let downAt = at(s, down)[0]
        #expect(downAt >= secondLineStart + 1 && downAt <= secondLineStart + 3)
        #expect(down.anchorPositionOffset > 0)
        #expect(at(s, move(m, s, from: down, .up, .line)) == [2, 2])
        // Up from the first line goes to the start, down from the last to the end.
        #expect(at(s, move(m, s, from: caret(s, 3), .up, .character)) == [0, 0])
        let end = (s.attributedString!.string as NSString).length
        #expect(at(s, move(m, s, from: caret(s, end - 2), .down, .character)) == [end, end])
        // Onto an empty line and off it.
        let shortStart = long.utf16.count + 1
        let onEmpty = move(m, s, from: caret(s, shortStart + 3), .down, .line)
        #expect(at(s, onEmpty) == [shortStart + 6, shortStart + 6])
        // Line ends: before the separator, with upstream affinity.
        let lineEnd = move(m, s, from: caret(s, 1), .forward, .line)
        #expect(at(s, lineEnd)[0] == NSMaxRange(lines[0].characterRange) && lineEnd.affinity == .upstream)
        #expect(at(s, move(m, s, from: caret(s, shortStart + 2), .forward, .line)) == [shortStart + 5, shortStart + 5])
        #expect(at(s, move(m, s, from: caret(s, shortStart + 2), .backward, .line)) == [shortStart, shortStart])
    }

    @Test func tapsAndDragsMakeSelections() throws {
        let (s, m, _) = stack("one two three")
        let nav = m.textSelectionNavigation
        let line = try #require(m.textLayoutFragment(for: loc(s, 0))?.textLineFragments.first)
        let xTwo = line.locationForCharacter(at: 5).x
        let tap = nav.textSelections(interactingAt: CGPoint(x: xTwo, y: 5), inContainerAt: loc(s, 0), anchors: [],
                                     modifiers: [], selecting: false, bounds: .zero)
        #expect(tap.map { at(s, $0) } == [[5, 5]])
        let xThree = line.locationForCharacter(at: 10).x
        let shiftTap = nav.textSelections(interactingAt: CGPoint(x: xThree, y: 5), inContainerAt: loc(s, 0), anchors: tap,
                                          modifiers: .extend, selecting: false, bounds: .zero)
        #expect(shiftTap.map { at(s, $0) } == [[5, 10]])
        let word = try #require(nav.textSelection(for: .word, enclosing: CGPoint(x: xTwo, y: 5), inContainerAt: loc(s, 0)))
        #expect(at(s, word) == [4, 7] && word.granularity == .word)
        // Dragging from a word selection extends by words.
        let drag = nav.textSelections(interactingAt: CGPoint(x: line.locationForCharacter(at: 1).x, y: 5), inContainerAt: loc(s, 0),
                                      anchors: [word], modifiers: [], selecting: true, bounds: .zero)
        #expect(drag.map { at(s, $0) } == [[0, 7]])
        let paragraph = nav.textSelection(for: .paragraph, enclosing: caret(s, 5))
        #expect(at(s, paragraph) == [0, 13])
        let sentence = nav.textSelection(for: .word, enclosing: NSTextSelection(range: range(s, 1, 5), affinity: .downstream, granularity: .character))
        #expect(at(s, sentence) == [0, 7])
        // Multiple selections only when allowed.
        #expect(nav.textSelections(interactingAt: CGPoint(x: xThree, y: 5), inContainerAt: loc(s, 0), anchors: tap,
                                   modifiers: .multiple, selecting: false, bounds: .zero).count == 1)
        nav.allowsNonContiguousRanges = true
        #expect(nav.textSelections(interactingAt: CGPoint(x: xThree, y: 5), inContainerAt: loc(s, 0), anchors: tap,
                                   modifiers: .multiple, selecting: false, bounds: .zero).count == 2)
        #expect(nav.rotatesCoordinateSystemForLayoutOrientation)
        nav.flushLayoutCache()
    }

    @Test func deletionRanges() {
        let (s, m, _) = stack("ab 👍🏽 cd")
        let nav = m.textSelectionNavigation
        func ranges(_ sel: NSTextSelection, _ d: NSTextSelectionNavigation.Direction, _ dest: NSTextSelectionNavigation.Destination,
                    decomposing: Bool = false) -> [[Int]] {
            nav.deletionRanges(for: sel, direction: d, destination: dest, allowsDecomposition: decomposing).map { offsets(s, $0) }
        }
        #expect(ranges(caret(s, 7), .backward, .character) == [[3, 7]])
        #expect(ranges(caret(s, 7), .backward, .character, decomposing: true) == [[5, 7]])
        #expect(ranges(caret(s, 0), .backward, .character) == [])
        #expect(ranges(caret(s, 0), .forward, .word) == [[0, 2]])
        #expect(ranges(NSTextSelection(range: range(s, 1, 2), affinity: .downstream, granularity: .character), .backward, .character) == [[1, 2]])
        #expect(offset(s, nav.resolvedInsertionLocation(for: caret(s, 2), writingDirection: .leftToRight)) == 2)
    }

    @Test func shortFormsUseNoOptions() {
        let (s, m, _) = stack("One\nTwo")
        var texts: [String] = []
        s.enumerateTextElements(from: nil) { texts.append(($0 as! NSTextParagraph).attributedString.string); return true }
        #expect(texts == ["One\n", "Two"])
        var lines: [String] = []
        m.enumerateSubstrings(from: loc(s, 0)) { line, _, _, _ in lines.append(line ?? "") }
        #expect(lines == ["One", "Two"])
        s.synchronizeToBackingStore()
        let attachment = NSTextAttachment(image: UIImage())
        let image = attachment.image(for: CGRect(x: 0, y: 0, width: 4, height: 4), location: loc(s, 0), textContainer: nil)
        #expect(image === attachment.image(forBounds: CGRect(x: 0, y: 0, width: 4, height: 4), textContainer: nil, characterIndex: 0))
    }

    @Test func layoutManagerSubstringsAndRanges() {
        let (s, m, _) = stack("It's 3.5 km. Go!\nNext")
        var words: [String] = []
        m.enumerateSubstrings(from: loc(s, 0), options: _TK2.byWords) { w, _, _, _ in words.append(w ?? "") }
        #expect(words == ["It's", "3.5", "km", "Go", "Next"])
        var sentences: [String] = []
        m.enumerateSubstrings(from: loc(s, 0), options: _TK2.bySentences) { w, _, _, _ in sentences.append(w ?? "") }
        #expect(sentences == ["It's 3.5 km.", "Go!", "Next"])
        var back: [String] = []
        m.enumerateSubstrings(from: loc(s, 9), options: _TK2.byWords.union(.reverse)) { w, _, _, stop in
            back.append(w ?? ""); if back.count == 2 { stop.pointee = true }
        }
        #expect(back == ["3.5", "It's"])
        var paragraphs: [String] = []
        m.enumerateSubstrings(from: loc(s, 0), options: .byParagraphs) { w, _, enclosing, _ in
            paragraphs.append(w ?? ""); #expect(enclosing != nil)
        }
        #expect(paragraphs == ["It's 3.5 km. Go!", "Next"])
        #expect(offsets(s, m.textRange(for: .word, enclosing: loc(s, 6))) == [5, 8])
        #expect(offsets(s, m.textRange(for: .word, enclosing: loc(s, 4))) == [0, 4]) // just after a word
        #expect(offsets(s, m.textRange(for: .character, enclosing: loc(s, 1))) == [1, 2])
        #expect(offsets(s, m.textRange(for: .sentence, enclosing: loc(s, 14))) == [13, 16])
        #expect(offsets(s, m.textRange(for: .paragraph, enclosing: loc(s, 2))) == [0, 17])
        #expect(offsets(s, m.textRange(for: .line, enclosing: loc(s, 18))) == [17, 21])
        #expect(m.offset(from: loc(s, 3), to: loc(s, 10)) == 7)
        #expect(offset(s, m.location(loc(s, 3), offsetBy: 4)) == 7)
        #expect(offsets(s, m.documentRange) == [0, 21])
    }

    // MARK: Content manager plumbing

    @Test func contentManagerKeepsLayoutManagers() {
        let (s, m, _) = stack("text")
        #expect(s.textLayoutManagers.count == 1 && s.primaryTextLayoutManager === m && m.textContentManager === s)
        let other = NSTextLayoutManager()
        s.addTextLayoutManager(other)
        s.primaryTextLayoutManager = other
        #expect(s.primaryTextLayoutManager === other)
        s.primaryTextLayoutManager = NSTextLayoutManager() // not one of them: ignored
        #expect(s.primaryTextLayoutManager === other)
        let elsewhere = NSTextContentStorage()
        other.replace(elsewhere)
        #expect(s.textLayoutManagers.count == 1 && elsewhere.textLayoutManagers.first === other && s.primaryTextLayoutManager == nil)
        s.removeTextLayoutManager(m)
        #expect(m.textContentManager == nil && s.textLayoutManagers.isEmpty)
        #expect(s.automaticallySynchronizesTextLayoutManagers && s.automaticallySynchronizesToBackingStore)
        var synced = false
        s.synchronizeTextLayoutManagers { _ in }
        s.synchronizeToBackingStore { error in #expect(error == nil) }
        synced = true
        #expect(synced)
        // The base class has no content.
        let base = NSTextContentManager()
        #expect(base.documentRange.isEmpty && base.enumerateTextElements(from: nil, options: []) { _ in true } == nil)
    }

    @Test func manualSynchronizationWaitsForTheCall() {
        let (s, m, _) = stack("one\ntwo")
        s.automaticallySynchronizesTextLayoutManagers = false
        var count = 0
        m.enumerateTextLayoutFragments(from: nil) { _ in count += 1; return true }
        #expect(count == 2)
        s.performEditingTransaction { s.replaceContents(in: range(s, 3, 4), with: nil) }
        count = 0
        m.enumerateTextLayoutFragments(from: nil) { _ in count += 1; return true }
        #expect(count == 2) // not told yet
        s.synchronizeTextLayoutManagers()
        count = 0
        m.enumerateTextLayoutFragments(from: nil) { _ in count += 1; return true }
        #expect(count == 1)
    }

    @Test func storedPropertiesAndUnsupportedFeatures() throws {
        let (s, m, _) = stack("text")
        #expect(m.layoutQueue == nil && !m.limitsLayoutForSuspiciousContents && m.usesFontLeading && !m.usesHyphenation)
        m.usesHyphenation = true
        m.resolvesNaturalAlignmentWithBaseWritingDirection = true
        #expect(m.usesHyphenation && m.resolvesNaturalAlignmentWithBaseWritingDirection)
        let f = try #require(m.textLayoutFragment(for: loc(s, 0)))
        #expect(f.layoutQueue == nil && f.textLayoutManager === m && f.textAttachmentViewProviders.isEmpty)
        #expect(f.frameForTextAttachment(at: loc(s, 1)) == .zero)
        #expect(f.renderingSurfaceBounds.size.height >= f.layoutFragmentFrame.height)
        #expect(f.topMargin == 0 && f.bottomMargin == 0)
        m.textSelections = [caret(s, 1)]
        #expect(m.textSelections.count == 1)
        f.invalidateLayout()
        #expect(f.state != .layoutAvailable)
        #expect(f.textLineFragment(forVerticalOffset: 1, requiresExactMatch: true) != nil)
        #expect(f.textLineFragment(forVerticalOffset: 500, requiresExactMatch: true) == nil)
        #expect(f.textLineFragment(forVerticalOffset: 500, requiresExactMatch: false) != nil)
    }

    // MARK: Lists

    @Test func textListsMarkTheirItems() {
        let decimal = NSTextList(markerFormat: NSTextList.MarkerFormat("{decimal}."), options: 0)
        #expect(decimal.isOrdered && decimal.startingItemNumber == 1)
        #expect(decimal.marker(forItemNumber: 3) == "3.")
        #expect(NSTextList(markerFormat: .lowercaseRoman, options: 0).marker(forItemNumber: 14) == "xiv")
        #expect(NSTextList(markerFormat: .uppercaseAlpha, options: 0).marker(forItemNumber: 28) == "AB")
        #expect(NSTextList(markerFormat: .disc, options: 0).marker(forItemNumber: 2) == "\u{2022}")
        #expect(!NSTextList(markerFormat: .disc, options: 0).isOrdered)
        #expect(NSTextList(markerFormat: .lowercaseHexadecimal, options: [], startingItemNumber: 255).marker(forItemNumber: 255) == "ff")
        #expect(!NSTextList.includesTextListMarkers)

        let bullets = NSTextList(markerFormat: .hyphen, options: 0)
        let child = NSTextListElement(contents: NSAttributedString(string: "nested"), textList: bullets, children: nil)
        let first = NSTextListElement(contents: NSAttributedString(string: "first"), textList: decimal, children: [child])
        let second = NSTextListElement(contents: NSAttributedString(string: "second"), markerAttributes: [.font: font],
                                       textList: decimal, children: nil)
        let list = NSTextListElement(children: [first, second], textList: decimal, nestingLevel: 0)!
        #expect(NSTextListElement(children: [], textList: decimal, nestingLevel: 0) == nil)
        #expect(list.childElements.count == 2 && first.parent === list && child.parent === first)
        #expect(first.attributedString.string == "\t1.\tfirst")
        #expect(second.attributedString.string == "\t2.\tsecond")
        #expect(second.attributedString.attribute(.font, at: 0, effectiveRange: nil) as? UIFont == font)
        #expect(child.attributedString.string == "\t\t\u{2043}\tnested")
        #expect(first.contents?.string == "first" && first.textList === decimal && second.markerAttributes?.count == 1)
        #expect(list.attributedString.string.isEmpty && !list.isRepresentedElement)

        // List items lay out like paragraphs.
        let (storage, _, _) = stack("")
        storage.performEditingTransaction {
            storage.replaceContents(in: storage.documentRange, with: [first, NSTextParagraph(attributedString: NSAttributedString(string: "\n")), second])
        }
        #expect(storage.attributedString?.string == "\t1.\tfirst\n\t2.\tsecond")
    }
}
}
