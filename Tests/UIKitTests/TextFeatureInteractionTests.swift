import CoreText
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
/// Features that meet: text views on either TextKit, find, formatting and dragging in them, cells and focus,
/// document undo items, printing and Core Text alignment.
@MainActor @Suite(.serialized) struct TextFeatureInteractionTests {
    init() { useTestFonts() }

    private static var windows: [UIWindow] = []

    private func window() -> UIWindow {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.isHidden = false
        Self.windows.append(w)
        return w
    }

    private func close() {
        for w in Self.windows { w.isHidden = true; w.rootViewController = nil }
        Self.windows = []
    }

    private func textView(textKit2: Bool, width: CGFloat = 200) -> UITextView {
        let tv = UITextView(usingTextLayoutManager: textKit2)
        tv.frame = CGRect(x: 0, y: 0, width: width, height: 300)
        tv.font = .systemFont(ofSize: 16)
        return tv
    }

    /// The alpha drawn into an image of the view, per row.
    private func inkRows(_ view: UIView) -> Set<Int> {
        view.backgroundColor = .clear
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { view.layer.render(in: $0.cgContext) }
        guard let bitmap = image.cgImage?.bitmap else { return [] }
        var rows = Set<Int>()
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width where bitmap.pixels[(y * bitmap.width + x) * 4 + 3] > 40 { rows.insert(y); break }
        }
        return rows
    }

    // MARK: Text views on TextKit 2

    @Test func textKit2TextViewLaysOutLikeTextKit1() {
        let one = textView(textKit2: false), two = textView(textKit2: true)
        let text = "The quick brown fox jumps over the lazy dog.\nSecond paragraph, also long enough to wrap onto more lines.\n"
        for tv in [one, two] { tv.text = text; tv.layoutIfNeeded() }
        #expect(two.textLayoutManager != nil)
        #expect(abs(one.contentSize.height - two.contentSize.height) < 1)
        #expect(one.sizeThatFits(CGSize(width: 120, height: 1000)).height > one.contentSize.height)
        #expect(abs(one.sizeThatFits(CGSize(width: 120, height: 1000)).height - two.sizeThatFits(CGSize(width: 120, height: 1000)).height) < 1)
        for i in [0, 10, 30, 50, (text as NSString).length] {
            let a = one._editor.caretRect(at: i), b = two._editor.caretRect(at: i)
            #expect(abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1, "caret at \(i): \(a) \(b)")
        }
        #expect(two.textLayoutManager != nil)
    }

    @Test func textKit2TextViewEditsAndDraws() {
        let tv = textView(textKit2: true)
        tv.text = "one"
        let first = inkRows(tv)
        #expect(!first.isEmpty)
        tv.selectedRange = NSRange(location: 3, length: 0)
        tv.insertText("\ntwo")
        tv.layoutIfNeeded()
        #expect(tv.text == "one\ntwo")
        #expect(tv.selectedRange == NSRange(location: 7, length: 0))
        #expect((inkRows(tv).max() ?? 0) > (first.max() ?? 0) + 10)
        tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: 4), with: "")
        #expect(tv.text == "two" && tv.selectedRange.location == 3)
        #expect(tv.textLayoutManager?.textContentManager != nil)
    }

    @Test func askingForTheLayoutManagerKeepsTheText() {
        let tv = textView(textKit2: true)
        tv.text = "some text to keep"
        tv.layoutIfNeeded()
        let before = tv.contentSize
        _ = tv.layoutManager
        #expect(tv.textLayoutManager == nil)
        #expect(tv.text == "some text to keep")
        tv.setNeedsLayout()
        tv.layoutIfNeeded()
        #expect(abs(tv.contentSize.height - before.height) < 1)
        tv.insertText("!")
        #expect(tv.layoutManager.textStorage?.string == tv.text)
    }

    @Test func textKit2TextViewFindsFormatsAndHostsLinks() throws {
        let w = window()
        defer { close() }
        let tv = textView(textKit2: true)
        w.addSubview(tv)
        let text = NSMutableAttributedString(string: "see apple and apple here", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        text.addAttribute(.link, value: URL(string: "https://example.com")!, range: NSRange(location: 0, length: 3))
        tv.attributedText = text
        tv.isFindInteractionEnabled = true
        let session = try #require(tv.findInteraction(tv.findInteraction!, sessionFor: tv) as? UITextSearchingFindSession)
        session.performSearch(query: "apple", options: nil)
        #expect(session.resultCount == 2 && tv._foundTextStyles.count == 2)
        tv.isFindInteractionEnabled = false
        tv.selectedRange = NSRange(location: 4, length: 5)
        _TextFormatting.apply(.bold(true), to: tv, styles: [])
        let font = tv.textStorage.attribute(.font, at: 4, effectiveRange: nil) as? UIFont
        #expect(font?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
        #expect(tv.textLayoutManager != nil)
        // The link's text is found where it was laid out.
        let caret = tv._editor.caretRect(at: 1)
        #expect(tv._textItem(at: CGPoint(x: caret.midX + 2, y: caret.midY)) != nil)
    }

    @Test func textKit2TextViewHostsAttachmentViews() {
        let tv = textView(textKit2: true)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 60)).image { $0.fill(CGRect(x: 0, y: 0, width: 30, height: 60)) }
        let text = NSMutableAttributedString(string: "a", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        text.append(NSAttributedString(attachment: NSTextAttachment(image: image)))
        tv.attributedText = text
        tv.layoutIfNeeded()
        #expect(tv.contentSize.height >= 60)
        #expect(inkRows(tv).count >= 58)
    }

    @Test func formattingAlignsOnlyTheSelectedParagraphs() {
        for textKit2 in [false, true] {
            let tv = textView(textKit2: textKit2)
            tv.text = "one\ntwo"
            tv.selectedRange = NSRange(location: 5, length: 1)
            _TextFormatting.apply(.textAlignment(.right), to: tv, styles: [])
            tv.layoutIfNeeded()
            #expect(tv._editor.caretRect(at: 0).minX < 20)
            #expect(tv._editor.caretRect(at: 4).minX > 100)
        }
    }

    // MARK: Dragging text

    @Test func textInputsHaveDragAndDropInteractions() {
        for input in [textView(textKit2: false), textView(textKit2: true)] {
            #expect(input.textDragInteraction != nil && input.textDropInteraction != nil)
            #expect(!input.isTextDragActive && !input.isTextDropActive)
        }
        let field = UITextField()
        #expect(field.textDragInteraction != nil && field.textDropInteraction != nil)
        #expect(!field.isTextDragActive && !field.isTextDropActive)
    }

    // MARK: Cells and focus

    private final class FocusableRows: NSObject, UITableViewDataSource, UITableViewDelegate {
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            UITableViewCell(style: .default, reuseIdentifier: nil)
        }
        func tableView(_ tableView: UITableView, canFocusRowAt indexPath: IndexPath) -> Bool { true }
    }

    @Test func cellConfigurationStateFollowsFocus() throws {
        let savedApp = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { _FocusEngine.reset(); UIApplication._shared = savedApp }
        let w = window()
        defer { close() }
        let rows = FocusableRows()
        let table = UITableView(frame: w.bounds)
        table.dataSource = rows
        table.delegate = rows
        table.allowsFocus = true
        w.addSubview(table)
        w.makeKeyAndVisible()
        w.layoutIfNeeded()
        let cell = try #require(table.cellForRow(at: IndexPath(row: 1, section: 0)))
        var states: [Bool] = []
        cell.configurationUpdateHandler = { _, state in states.append(state.isFocused) }
        cell.layoutIfNeeded()
        #expect(states.last == false)
        _ = _FocusEngine.update(to: cell, heading: [])
        #expect(cell.isFocused && cell.configurationState.isFocused)
        cell.layoutIfNeeded()
        #expect(states.last == true)
        _ = _FocusEngine.update(to: table.cellForRow(at: IndexPath(row: 2, section: 0)), heading: [])
        cell.layoutIfNeeded()
        #expect(states.last == false)
    }

    // MARK: Pasting

    @Test func pasteControlReachesAnOverriddenPaste() {
        final class Sink: UIView {
            var pasted = 0
            override func paste(itemProviders: [NSItemProvider]) { pasted += itemProviders.count }
        }
        let w = window()
        defer { close() }
        let sink = Sink(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        w.addSubview(sink)
        sink.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.utf8-plain-text"])
        #expect(sink.canPaste([NSItemProvider(object: "text" as NSString)]))
        #expect(!sink.canPaste([]))
        UIPasteboard.general.string = "text"
        let control = UIPasteControl()
        control.target = sink
        control._paste()
        #expect(sink.pasted == 1)
    }

    // MARK: Documents

    @Test func documentUndoItemsFollowTheUndoManager() async throws {
        let document = UIDocument(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("undo-items.txt"))
        let controller = UIDocumentViewController(document: document)
        let items = controller.undoRedoItemGroup.barButtonItems
        try #require(items.count == 2)
        #expect(!items[0].isEnabled && !items[1].isEnabled)
        final class Box: @unchecked Sendable { var value = 0 }
        let box = Box()
        let manager = try #require(document.undoManager)
        manager.beginUndoGrouping()
        manager.registerUndo(withTarget: box) { box in
            box.value -= 1
            manager.registerUndo(withTarget: box) { $0.value += 1 }
        }
        manager.endUndoGrouping()
        for _ in 0..<50 where !items[0].isEnabled { try await Task.sleep(for: .milliseconds(10)) }
        #expect(items[0].isEnabled && !items[1].isEnabled)
        items[0].primaryAction?._perform(sender: items[0])
        #expect(box.value == -1)
        #expect(!items[0].isEnabled && items[1].isEnabled)
    }

    // MARK: Printing

    @Test func aTextViewPrintsAllItsText() {
        let tv = textView(textKit2: false)
        tv.text = Array(repeating: "A line of text", count: 200).joined(separator: "\n")
        let renderer = UIPrintPageRenderer()
        let formatter = tv.viewPrintFormatter()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        #expect(formatter.view === tv)
        #expect(formatter.pageCount > 1)
    }

    // MARK: Core Text

    @Test func textAlignmentsConvertToCoreText() {
        #expect(CTTextAlignment(.left) == .left)
        #expect(CTTextAlignment(.center) == .center)
        #expect(CTTextAlignment(.right) == .right)
        #expect(CTTextAlignment(.justified) == .justified)
        #expect(CTTextAlignment(.natural) == .natural)
    }
}
}
