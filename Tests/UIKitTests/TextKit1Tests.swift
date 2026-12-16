import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

@MainActor private final class StorageDelegate: NSObject, NSTextStorageDelegate {
    var calls: [String] = []
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorage.EditActions, range editedRange: NSRange,
                     changeInLength delta: Int) {
        calls.append("will \(editedMask.rawValue) \(editedRange.location),\(editedRange.length) \(delta)")
    }
    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorage.EditActions, range editedRange: NSRange,
                     changeInLength delta: Int) {
        calls.append("did \(editedMask.rawValue) \(editedRange.location),\(editedRange.length) \(delta)")
    }
}

@MainActor private final class LinkDelegate: NSObject, UITextViewDelegate {
    var urls: [URL] = []
    var allow = false
    func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        urls.append(URL)
        return allow
    }
}

@MainActor private final class ActionDelegate: NSObject, UITextViewDelegate {
    var items: [UITextItem] = []
    var performed = 0
    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
        items.append(textItem)
        return UIAction(title: "Custom", image: nil, identifier: nil, handler: { [weak self] _ in self?.performed += 1 })
    }
}

private final class SpacingDelegate: NSObject, NSLayoutManagerDelegate {
    var completed = 0
    func layoutManager(_ layoutManager: NSLayoutManager, lineSpacingAfterGlyphAt glyphIndex: Int, withProposedLineFragmentRect rect: CGRect) -> CGFloat { 10 }
    func layoutManager(_ layoutManager: NSLayoutManager, didCompleteLayoutFor textContainer: NSTextContainer?, atEnd layoutFinishedFlag: Bool) {
        if layoutFinishedFlag { completed += 1 }
    }
}

/// A provider whose view is a fixed-size box.
private final class BoxProvider: NSTextAttachmentViewProvider {
    override func loadView() {
        MainActor.assumeIsolated { view = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 24)) }
    }
}

private final class BoxAttachment: NSTextAttachment {
    override func viewProvider(for parentView: UIView?, location: any NSTextLocation, textContainer: NSTextContainer?) -> NSTextAttachmentViewProvider? {
        let provider = BoxProvider(textAttachment: self, parentView: parentView, textLayoutManager: nil, location: location)
        provider.tracksTextAttachmentViewBounds = true
        return provider
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextKit1Tests {
    init() { useTestFonts() }

    /// Layout managers don't keep their text storage, as on iOS: the tests keep it.
    private static var kept: [NSTextStorage] = []

    /// A storage, layout manager and container `size` (0 = no limit), with no line fragment padding.
    private func stack(_ text: NSAttributedString, size: CGSize = CGSize(width: 200, height: 0))
        -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let storage = NSTextStorage(attributedString: text)
        Self.kept.append(storage)
        let lm = NSLayoutManager()
        storage.addLayoutManager(lm)
        let container = NSTextContainer(size: size)
        container.lineFragmentPadding = 0
        lm.addTextContainer(container)
        return (storage, lm, container)
    }

    private let font = UIFont.systemFont(ofSize: 16)

    private func text(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: font]) }

    // MARK: NSTextStorage

    @Test func textStorageReportsEditsToItsDelegateAndBatchesThemInBeginEditing() {
        let storage = NSTextStorage(string: "hello")
        let delegate = StorageDelegate()
        storage.delegate = delegate
        var notes: [String] = []
        let tokens = [NSTextStorage.willProcessEditingNotification, NSTextStorage.didProcessEditingNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: storage, queue: nil) { n in notes.append(n.name.rawValue) }
        }
        defer { tokens.forEach(NotificationCenter.default.removeObserver) }
        storage.replaceCharacters(in: NSRange(location: 5, length: 0), with: " world")
        #expect(storage.string == "hello world")
        #expect(delegate.calls == ["will 2 5,6 6", "did 2 5,6 6"])
        #expect(notes == ["NSTextStorageWillProcessEditingNotification", "NSTextStorageDidProcessEditingNotification"])
        #expect(storage.editedMask == [])

        delegate.calls = []
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 5))
        storage.deleteCharacters(in: NSRange(location: 0, length: 6))
        #expect(delegate.calls.isEmpty)
        #expect(storage.editedMask == [.editedAttributes, .editedCharacters])
        storage.endEditing()
        #expect(delegate.calls.count == 2)
        #expect(delegate.calls.first?.hasPrefix("will 3 ") == true)
        #expect(storage.string == "world")
    }

    @Test func layoutManagersFollowTheirStorage() {
        let (storage, lm, container) = stack(text("one two three"))
        #expect(storage.layoutManagers.first === lm)
        #expect(lm.textStorage === storage)
        #expect(container.layoutManager === lm)
        let before = lm.usedRect(for: container)
        storage.append(text(" four five six seven eight nine ten eleven twelve"))
        #expect(lm.numberOfGlyphs == storage.length)
        #expect(lm.usedRect(for: container).height > before.height)
        storage.removeLayoutManager(lm)
        #expect(storage.layoutManagers.isEmpty)
    }

    // MARK: Geometry

    @Test func wrappedLinesHaveFragmentsAndHitTesting() {
        let (_, lm, container) = stack(text("alpha beta gamma delta epsilon zeta eta theta iota kappa"), size: CGSize(width: 120, height: 0))
        var lines: [(CGRect, NSRange)] = []
        lm.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: lm.numberOfGlyphs)) { rect, _, _, range, _ in
            lines.append((rect, range))
        }
        #expect(lines.count >= 3)
        #expect(lines.allSatisfy { $0.0.width <= 120.5 })
        for (a, b) in zip(lines, lines.dropFirst()) {
            #expect(b.0.minY >= a.0.maxY - 0.5)
            #expect(NSMaxRange(a.1) == b.1.location)
        }
        // A glyph's own rect hit-tests back to it.
        let g = 7
        let rect = lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: container)
        #expect(rect.width > 0)
        #expect(lm.glyphIndex(for: CGPoint(x: rect.midX - rect.width / 4, y: rect.midY), in: container) == g)
        #expect(lm.characterIndex(for: CGPoint(x: rect.minX + 0.5, y: rect.midY), in: container, fractionOfDistanceBetweenInsertionPoints: nil) == g)
        // Every glyph is in the container's range.
        #expect(lm.glyphRange(for: container) == NSRange(location: 0, length: lm.numberOfGlyphs))
    }

    @Test func theDelegateSpacesLinesAndHearsLayoutFinish() {
        let (_, lm, _) = stack(text("one\ntwo"))
        let plain = lm.lineFragmentRect(forGlyphAt: 4, effectiveRange: nil).minY
        let delegate = SpacingDelegate()
        lm.delegate = delegate
        lm.invalidateLayout(forCharacterRange: NSRange(location: 0, length: 7), actualCharacterRange: nil)
        #expect(close(lm.lineFragmentRect(forGlyphAt: 4, effectiveRange: nil).minY, plain + 10, 0.5))
        #expect(delegate.completed == 1)
    }

    @Test func textFlowsIntoTheNextContainer() {
        let (storage, lm, first) = stack(text(String(repeating: "word ", count: 60)), size: CGSize(width: 100, height: 40))
        let second = NSTextContainer(size: CGSize(width: 100, height: 0))
        lm.addTextContainer(second)
        let r1 = lm.glyphRange(for: first), r2 = lm.glyphRange(for: second)
        #expect(r1.length > 0)
        #expect(r2.location == NSMaxRange(r1))
        #expect(NSMaxRange(r2) == storage.length)
        #expect(lm.textContainer(forGlyphAt: storage.length - 1, effectiveRange: nil) === second)
        #expect(lm.usedRect(for: first).height <= 40)
    }

    @Test func exclusionPathsPushLinesAside() {
        let (_, lm, container) = stack(text(String(repeating: "flow around ", count: 30)), size: CGSize(width: 240, height: 0))
        container.exclusionPaths = [UIBezierPath(rect: CGRect(x: 0, y: 0, width: 100, height: 60))]
        #expect(!container.isSimpleRectangularTextContainer)
        var beside = 0
        lm.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: lm.numberOfGlyphs)) { rect, used, _, _, _ in
            if rect.minY < 60 {
                #expect(rect.minX >= 100 - 0.5)
                beside += 1
            }
        }
        #expect(beside > 0)
        // The container itself answers the same way.
        var remaining = CGRect.zero
        let fragment = container.lineFragmentRect(forProposedRect: CGRect(x: 0, y: 10, width: 240, height: 20), at: 0,
                                                  writingDirection: .leftToRight, remaining: &remaining)
        #expect(fragment.minX >= 100)
    }

    @Test func maximumNumberOfLinesTruncatesTheLastLine() {
        let (_, lm, container) = stack(text(String(repeating: "truncate me please ", count: 10)), size: CGSize(width: 150, height: 0))
        container.maximumNumberOfLines = 2
        container.lineBreakMode = .byTruncatingTail
        var count = 0
        var last = 0
        lm.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: lm.numberOfGlyphs)) { _, _, _, range, _ in
            count += 1
            last = range.location
        }
        #expect(count == 2)
        #expect(lm.truncatedGlyphRange(inLineFragmentForGlyphAt: last).length > 0)
    }

    @Test func tabStopsPlaceTheTextAfterATab() {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .left, location: 100), NSTextTab(textAlignment: .right, location: 180)]
        let (_, lm, _) = stack(NSAttributedString(string: "a\tb\tcc", attributes: [.font: font, .paragraphStyle: style]))
        #expect(close(lm.location(forGlyphAt: 2).x, 100, 0.5))
        // A right tab ends the text at its location.
        let end = lm.location(forGlyphAt: 4).x + lm.boundingRect(forGlyphRange: NSRange(location: 4, length: 2), in: lm.textContainers[0]).width
        #expect(close(end, 180, 1))
        #expect(style.tabStops.map(\.location) == [100, 180])
        #expect(NSParagraphStyle.default.tabStops.count == 12)
    }

    @Test func listMarkersAndIndents() {
        let list = NSTextList(markerFormat: .decimal, options: 0)
        #expect(list.marker(forItemNumber: 3) == "3")
        #expect(NSTextList(markerFormat: .lowercaseRoman, options: 0).marker(forItemNumber: 14) == "xiv")
        #expect(NSTextList(markerFormat: .uppercaseAlpha, options: 0).marker(forItemNumber: 28) == "AB")
        #expect(NSTextList(markerFormat: .disc, options: 0).marker(forItemNumber: 1) == "•")
        #expect(list.isOrdered)
        let style = NSMutableParagraphStyle()
        style.textLists = [list]
        let (_, lm, _) = stack(NSAttributedString(string: "first\nsecond", attributes: [.font: font, .paragraphStyle: style]))
        // The items' text is indented past their markers.
        #expect(lm.location(forGlyphAt: 0).x + lm.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).minX >= 24
            || lm.boundingRect(forGlyphRange: NSRange(location: 0, length: 1), in: lm.textContainers[0]).minX >= 24)
    }

    @Test func tableCellsSitSideBySide() {
        let table = NSTextTable()
        table.numberOfColumns = 2
        let left = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: 0, columnSpan: 1)
        let right = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: 1, columnSpan: 1)
        left.setWidth(1, type: .absolute, for: .border)
        let s1 = NSMutableParagraphStyle(); s1.textBlocks = [left]
        let s2 = NSMutableParagraphStyle(); s2.textBlocks = [right]
        let text = NSMutableAttributedString(string: "cell one\n", attributes: [.font: font, .paragraphStyle: s1])
        text.append(NSAttributedString(string: "cell two", attributes: [.font: font, .paragraphStyle: s2]))
        let (_, lm, container) = stack(text, size: CGSize(width: 300, height: 0))
        let a = lm.boundingRect(forGlyphRange: NSRange(location: 0, length: 1), in: container)
        let b = lm.boundingRect(forGlyphRange: NSRange(location: 9, length: 1), in: container)
        #expect(b.minX >= 140)
        // The bordered cell's text sits inside its 1 pt border.
        #expect(abs(a.minY - b.minY) <= 1.5)
        #expect(left.width(for: .border, rectEdge: .minXEdge) == 1)
    }

    @Test func attachmentsTakeTheirBounds() {
        let attachment = NSTextAttachment()
        attachment.bounds = CGRect(x: 0, y: 0, width: 40, height: 30)
        let text = NSMutableAttributedString(attributedString: self.text("a"))
        text.append(NSAttributedString(attachment: attachment))
        text.append(self.text("b"))
        #expect(text.containsAttachments(in: NSRange(location: 0, length: text.length)))
        let (_, lm, container) = stack(text)
        let rect = lm.boundingRect(forGlyphRange: NSRange(location: 1, length: 1), in: container)
        #expect(close(rect.width, 40, 0.5))
        #expect(lm.lineFragmentRect(forGlyphAt: 1, effectiveRange: nil).height >= 30)
        #expect(lm.attachmentSize(forGlyphAt: 1) == CGSize(width: 40, height: 30))
    }

    @Test func registeredViewProviderClassesCantBeMadeWithoutTheObjCRuntime() {
        NSTextAttachment.registerViewProviderClass(BoxProvider.self, forFileType: "test.box")
        let attachment = NSTextAttachment(data: nil, ofType: "test.box")
        #expect(NSTextAttachment.textAttachmentViewProviderClass(forFileType: "test.box") != nil)
        #expect(attachment.viewProvider(for: nil, location: _TextKit2Location(0), textContainer: nil) == nil)
        #expect(!attachment.usesTextAttachmentView)
    }

    // MARK: Drawing

    @Test func stringDrawingContextScalesTextDown() {
        let context = NSStringDrawingContext()
        context.minimumScaleFactor = 0.3
        let text = NSAttributedString(string: "A rather long line that won't fit", attributes: [.font: UIFont.systemFont(ofSize: 20)])
        let rect = text.boundingRect(with: CGSize(width: 120, height: 30), options: [.usesLineFragmentOrigin], context: context)
        #expect(context.actualScaleFactor < 1)
        #expect(context.actualScaleFactor >= 0.3)
        #expect(rect.height <= 30.5)
        let plain = NSStringDrawingContext()
        _ = text.boundingRect(with: CGSize(width: 1000, height: 100), options: [.usesLineFragmentOrigin], context: plain)
        #expect(plain.actualScaleFactor == 1)
    }

    @Test func layoutManagerDrawsIntoAnImage() {
        let (_, lm, _) = stack(NSAttributedString(string: "Ink", attributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black,
                                                                         .backgroundColor: UIColor.yellow, .underlineStyle: 1]))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 50), format: format).image { _ in
            let range = lm.glyphRange(for: lm.textContainers[0])
            lm.drawBackground(forGlyphRange: range, at: .zero)
            lm.drawGlyphs(forGlyphRange: range, at: .zero)
        }
        #expect(image.size == CGSize(width: 100, height: 50))
        #expect(image.cgImage != nil)
    }

    // MARK: Export

    @Test func plainTextExportsAndFileWrappersAreUnsupported() throws {
        let text = NSAttributedString(string: "héllo")
        let data = try text.data(from: NSRange(location: 0, length: 5), documentAttributes: [.documentType: "NSPlainText"])
        #expect(String(data: data, encoding: .utf8) == "héllo")
        let html = try text.data(from: NSRange(location: 0, length: 5), documentAttributes: [.documentType: "NSHTML"])
        #expect(String(data: html, encoding: .utf8)?.contains("llo") == true)
        #expect(throws: (any Error).self) { try text.fileWrapper(from: NSRange(location: 0, length: 5), documentAttributes: [:]) }
    }

    // MARK: UITextView on TextKit 1

    @Test func textViewIsBuiltOnTextKit1() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(tv.textLayoutManager == nil)
        #expect(tv.layoutManager.textStorage === tv.textStorage)
        #expect(tv.textContainer.layoutManager === tv.layoutManager)
        #expect(tv.textContainer.widthTracksTextView)
        tv.text = "hello"
        #expect(tv.textStorage.string == "hello")
        tv.layoutIfNeeded()
        #expect(close(tv.textContainer.size.width, 200))
        // A view made for TextKit 2 falls back to TextKit 1 once its layout manager is asked for.
        let modern = UITextView(usingTextLayoutManager: true)
        #expect(modern.textLayoutManager != nil)
        _ = modern.layoutManager
        #expect(modern.textLayoutManager == nil)
    }

    @Test func editsToTheTextStorageShowInTheView() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        tv.text = "world"
        tv.selectedRange = NSRange(location: 2, length: 0)
        tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "hello ")
        #expect(tv.text == "hello world")
        #expect(tv.selectedRange == NSRange(location: 8, length: 0))
        let before = tv.contentSize.height
        tv.textStorage.append(NSAttributedString(string: String(repeating: "\nmore", count: 10)))
        tv.layoutIfNeeded()
        #expect(tv.contentSize.height > before)
    }

    @Test func textViewUsesTheContainerItIsGiven() {
        let storage = NSTextStorage(string: "shared")
        let lm = NSLayoutManager()
        storage.addLayoutManager(lm)
        let container = NSTextContainer(size: CGSize(width: 150, height: 0))
        lm.addTextContainer(container)
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100), textContainer: container)
        #expect(tv.textContainer === container)
        #expect(tv.layoutManager === lm)
        #expect(tv.textStorage === storage)
        #expect(tv.text == "shared")
        tv.layoutIfNeeded()
        // The container doesn't track the view's width unless asked.
        #expect(container.size.width == 150)
    }

    @Test func textViewFlowsAroundItsExclusionPaths() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        tv.font = .systemFont(ofSize: 14)
        tv.text = String(repeating: "around the path ", count: 30)
        tv.textContainer.exclusionPaths = [UIBezierPath(rect: CGRect(x: 0, y: 0, width: 120, height: 80))]
        tv.layoutIfNeeded()
        let first = tv.layoutManager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
        #expect(first.minX >= 120)
        // The caret follows the layout.
        #expect(tv.caretRect(for: tv.beginningOfDocument).minX >= 120 + tv.textContainerInset.left)
    }

    @Test func linksGetTheLinkAttributesAndTapsAskTheDelegate() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        tv.isEditable = false
        let text = NSMutableAttributedString(string: "Go to example now", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        text.addAttribute(.link, value: URL(string: "https://example.com")!, range: NSRange(location: 6, length: 7))
        tv.attributedText = text
        tv.linkTextAttributes = [.foregroundColor: UIColor.red]
        tv.layoutIfNeeded()
        let shown = tv.layoutManager._displayText?(tv.textStorage)
        #expect(shown?.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? UIColor == .red)
        #expect(tv.textStorage.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? UIColor != .red)

        let delegate = LinkDelegate()
        tv.delegate = delegate
        let rect = tv.layoutManager.boundingRect(forGlyphRange: NSRange(location: 8, length: 1), in: tv.textContainer)
        let point = CGPoint(x: rect.midX + tv.textContainerInset.left, y: rect.midY + tv.textContainerInset.top)
        let item = tv._textItem(at: point)
        #expect(item?.range == NSRange(location: 6, length: 7))
        if let item { tv._interact(with: item) }
        #expect(delegate.urls == [URL(string: "https://example.com")!])
        #expect(tv._textItem(at: CGPoint(x: 290, y: 90)) == nil)

        let actions = ActionDelegate()
        tv.delegate = actions
        if let item { tv._interact(with: item) }
        #expect(actions.performed == 1)
        if case .link(let url)? = actions.items.first?.content { #expect(url.host == "example.com") } else { Issue.record("no link") }
    }

    @Test func dataDetectorsFindLinksAndPhoneNumbersInTextThatIsntEditable() {
        let found = _LinkDetector.links(in: "See www.example.org, mail a@b.co or call +1 (555) 123-4567.", types: [.link, .phoneNumber])
        #expect(found.map(\.url.absoluteString) == ["http://www.example.org", "mailto:a@b.co", "tel:+15551234567"])
        #expect(_LinkDetector.links(in: "call 555 123 4567", types: [.link]).isEmpty)

        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        tv.text = "visit https://swift.org today"
        tv.dataDetectorTypes = [.link]
        #expect(tv.layoutManager._displayText?(tv.textStorage).attribute(.link, at: 8, effectiveRange: nil) == nil)
        tv.isEditable = false
        #expect(tv.layoutManager._displayText?(tv.textStorage).attribute(.link, at: 8, effectiveRange: nil) as? URL == URL(string: "https://swift.org"))
        // Detected links show, but don't change the text.
        #expect(tv.textStorage.attribute(.link, at: 8, effectiveRange: nil) == nil)
    }

    @Test func clearsOnInsertionReplacesTheTextOnTheFirstEdit() {
        Platforms.current = Platforms.current ?? HeadlessPlatform()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.text = "old text"
        tv.clearsOnInsertion = true
        #expect(tv.becomeFirstResponder())
        tv.insertText("n")
        tv.insertText("ew")
        #expect(tv.text == "new")
        _ = tv.resignFirstResponder()
    }

    @Test func attachmentViewProvidersHostTheirViewsInline() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        let text = NSMutableAttributedString(string: "box: ", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let attachment = BoxAttachment()
        text.append(NSAttributedString(attachment: attachment))
        tv.attributedText = text
        tv.layoutIfNeeded()
        #expect(attachment.usesTextAttachmentView)
        let view = tv.subviews.first { $0.bounds.size == CGSize(width: 30, height: 24) }
        #expect(view != nil)
        let rect = tv.layoutManager.boundingRect(forGlyphRange: NSRange(location: 5, length: 1), in: tv.textContainer)
        #expect(close(rect.width, 30, 0.5))
        #expect(close(view?.frame.minX ?? -1, rect.minX + tv.textContainerInset.left, 0.5))
        // Taking the attachment out removes its view.
        tv.text = "gone"
        tv.layoutIfNeeded()
        #expect(view?.superview == nil)
        #expect(!attachment.usesTextAttachmentView)
    }

    @Test func textViewMessagesAndStateRoundTrip() {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let note = UITextView.TextDidChangeMessage.makeNotification(UITextView.TextDidChangeMessage(textView: tv))
        #expect(note.name == UITextView.textDidChangeNotification)
        #expect(UITextView.TextDidChangeMessage.makeMessage(note)?.textView === tv)
        #expect(UITextView.TextDidBeginEditingMessage.makeMessage(note) == nil)
        tv.text = "some text"
        tv.selectedRange = NSRange(location: 2, length: 3)
        let state = tv.interactionState
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.interactionState = state
        #expect(tv.selectedRange == NSRange(location: 2, length: 3))
        #expect(tv.selectedRanges == [NSRange(location: 2, length: 3)])
        #expect(!tv.isWritingToolsActive)
        #expect(tv.findInteraction == nil)
        #expect(!tv.isTextDragActive && !tv.isTextDropActive)
    }

    @Test func labelKeepsItsVibrancyAndExpansionSettings() {
        let label = UILabel()
        #expect(label.preferredVibrancy == .none)
        label.preferredVibrancy = .automatic
        label.showsExpansionTextWhenTruncated = true
        #expect(label.preferredVibrancy == .automatic)
        #expect(label.showsExpansionTextWhenTruncated)
    }
}
}
