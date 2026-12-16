import Compositor
import CoreText
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class Rows: NSObject, UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 6 }
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { _, _, done in done(true) }])
    }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = "Row \(indexPath.row)"
        let button = UIButton(frame: CGRect(x: 300, y: 5, width: 60, height: 40))
        cell.contentView.addSubview(button)
        return cell
    }
}

@MainActor private final class Cells: NSObject, UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 5 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath)
    }
}

extension SharedStateTests {
/// Regression tests for problems seen in the example app.
@MainActor @Suite(.serialized) struct ExampleAppRegressionTests {
    init() { useTestFonts() }

    private func window() -> UIWindow {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.isHidden = false
        return w
    }

    private func close(_ w: UIWindow) {
        _ = UIResponder._firstResponder?.resignFirstResponder()
        w.rootViewController = nil
        w.isHidden = true
    }

    private func views<T: UIView>(_ type: T.Type, in view: UIView) -> [T] {
        ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }

    // MARK: Bars

    @Test func aBarItemTakesItsActionsTitle() {
        let item = UIBarButtonItem(primaryAction: UIAction(title: "Browse") { _ in })
        #expect(item.title == "Browse")
        #expect(UIBarButtonItem(title: "Own", primaryAction: nil).title == "Own")

        let w = window()
        defer { close(w) }
        w.rootViewController = UIDocumentBrowserViewController(forOpening: [.plainText])
        w.layoutIfNeeded()
        #expect(views(UILabel.self, in: w).contains { $0.text == "Browse" } || views(UIButton.self, in: w).contains { $0.currentTitle == "Browse" })
    }

    private final class Creator: NSObject, UIDocumentBrowserViewControllerDelegate {
        var created: [String] = []
        var errors: [String] = []
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, UIDocumentBrowserViewController.ImportMode) -> Void) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Untitled-\(UUID().uuidString).txt")
            try? "New".write(to: url, atomically: true, encoding: .utf8)
            importHandler(url, .move)
        }
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL, toDestinationURL destinationURL: URL) {
            created.append(destinationURL.path)
        }
        func documentBrowser(_ controller: UIDocumentBrowserViewController, failedToImportDocumentAt documentURL: URL, error: (any Error)?) {
            errors.append("\(String(describing: error))")
        }
    }

    @Test func theDocumentBrowsersAddButtonCreatesADocument() throws {
        let w = window()
        defer { close(w) }
        let creator = Creator()
        let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
        browser.delegate = creator
        w.rootViewController = browser
        w.layoutIfNeeded()
        let bar = try #require(views(UINavigationBar.self, in: w).first)
        ScrollTouchDriver(window: w).tap(bar.convert(CGPoint(x: bar.bounds.maxX - 25, y: bar.bounds.maxY - 22), to: w))
        #expect(creator.errors == [])
        #expect(creator.created.count == 1)
        #expect(views(UITableView.self, in: w).first?.numberOfRows(inSection: 0) ?? 0 > 0)
        for path in creator.created { try FileManager.default.removeItem(atPath: path) }
    }

    @Test func symbolsTheDemosUseExist() {
        for name in ["doc.on.clipboard", "arrow.right.doc.on.clipboard", "leaf", "leaf.fill"] { #expect(UIImage(systemName: name) != nil, "\(name)") }
    }

    // MARK: Undoing text edits

    private func editor(_ text: String = "") -> (UIWindow, UITextView) {
        let w = window()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        w.addSubview(tv)
        tv.text = text
        return (w, tv)
    }

    @Test func typingUndoesAndRedoesInOneStep() async throws {
        let (w, tv) = editor("Hi")
        defer { close(w) }
        let manager = try #require(tv.undoManager)
        #expect(!manager.canUndo)
        for c in [" ", "y", "o", "u"] {
            tv.insertText(c)
            // Each key is an event of its own, so the undo manager closes its group.
            while manager.groupingLevel > 0 { try await Task.sleep(nanoseconds: 1_000_000) }
        }
        #expect(manager.canUndo)
        manager.undo()
        #expect(tv.text == "Hi")
        #expect(tv.selectedRange == NSRange(location: 2, length: 0))
        manager.redo()
        #expect(tv.text == "Hi you")
        manager.undo()
        #expect(tv.text == "Hi")
    }

    @Test func undoKeepsTheReplacedTextsAttributes() throws {
        let (w, tv) = editor()
        defer { close(w) }
        tv.attributedText = NSAttributedString(string: "bold", attributes: [.font: UIFont.boldSystemFont(ofSize: 30)])
        tv.selectedRange = NSRange(location: 0, length: 4)
        tv.insertText("x")
        #expect(tv.text == "x")
        tv.undoManager?.undo()
        #expect(tv.text == "bold")
        #expect((tv.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 30)
    }

    @Test func deletingUndoesAndSettingTheTextForgetsTheEdits() throws {
        let (w, tv) = editor("word")
        defer { close(w) }
        tv.selectedRange = NSRange(location: 4, length: 0)
        tv.deleteBackward(); tv.deleteBackward()
        #expect(tv.text == "wo")
        tv.undoManager?.undo()
        #expect(tv.text == "word")
        tv.insertText("!")
        tv.text = "new"
        #expect(tv.undoManager?.canUndo == false && tv.undoManager?.canRedo == false)
        tv.insertText("!")
        tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "")
        #expect(tv.undoManager?.canUndo == false)
    }

    @Test func passwordsDontReachTheUndoManager() {
        let w = window()
        defer { close(w) }
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        field.isSecureTextEntry = true
        w.addSubview(field)
        field.insertText("secret")
        #expect(field.undoManager?.canUndo == false)
    }

    // MARK: Text

    @Test func aTapPutsTheCaretAtAWordsNearerEnd() {
        let (w, tv) = editor("wonderful day")
        defer { close(w) }
        #expect(tv._editor.tapOffset(near: 2) == 0)
        #expect(tv._editor.tapOffset(near: 7) == 9)
        #expect(tv._editor.tapOffset(near: 9) == 9)
        // A second tap at the caret leaves it there (it opens the menu).
        #expect(tv._editor.tapOffset(near: 2, caret: NSRange(location: 2, length: 0)) == 2)
    }

    @Test func aDropIntoAReadOnlyTextViewIsAllowedByItsDelegateOnly() {
        let (w, tv) = editor("fixed")
        defer { close(w) }
        tv.isEditable = false
        tv._editor.replace(NSRange(location: 0, length: 0), with: "x")
        #expect(tv.text == "fixed")
        tv._acceptsDrop = true
        tv._editor.replace(NSRange(location: 0, length: 0), with: "x")
        #expect(tv.text == "xfixed")
    }

    @Test func aFieldsClearButtonIsAnAccessibilityElement() throws {
        let w = window()
        defer { close(w) }
        let field = UITextField(frame: CGRect(x: 20, y: 100, width: 200, height: 40))
        field.clearButtonMode = .always
        field.text = "abc"
        w.addSubview(field)
        w.layoutIfNeeded()
        let tree = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        #expect(tree.ordered.contains { $0.label == "Clear text" })
    }

    @Test func tabVisitsTheFieldsInReadingOrderAndWrapsAround() {
        let savedApp = UIApplication._shared, savedPlatform = Platforms.current
        let app = UIApplication()
        Platforms.current = HeadlessPlatform()
        UIApplication._shared = app
        _FocusEngine.reset()
        let w = window()
        defer { close(w); _FocusEngine.reset(); UIApplication._shared = savedApp; Platforms.current = savedPlatform }
        let fields = (0..<3).map { UITextField(frame: CGRect(x: 20, y: 100 + 60 * $0, width: 200, height: 40)) }
        for f in [fields[2], fields[0], fields[1]] { w.addSubview(f) }
        w.makeKeyAndVisible()
        fields[0].becomeFirstResponder()
        func tab(_ modifiers: UInt32 = 0) -> Int? {
            _ = _KeyRouter.handle(PlatformKey(code: 61, isDown: true, characters: "", modifiers: modifiers, timestamp: 1), app: app)
            return fields.firstIndex { $0.isFirstResponder }
        }
        #expect(tab() == 1)
        #expect(tab() == 2)
        #expect(tab() == 0)
        #expect(tab(KeyCodes.shiftOn) == 2)
    }

    @Test func aFormattingPanelShowsTheTextViewsAlignment() {
        let style = NSMutableParagraphStyle()
        style.alignment = .right
        let text = NSMutableAttributedString(string: "a\nb")
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 2, length: 1))
        var d = UITextFormattingViewController.FormattingDescriptor(string: text, range: NSRange(location: 0, length: 3))
        d._resolveNaturalAlignment(.center)
        #expect(d.textAlignments == [.center, .right])
    }

    @Test func searchSuggestionsStayOnScreenAndFollowTheirField() throws {
        let w = window()
        defer { close(w) }
        let scroll = UIScrollView(frame: w.bounds)
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentSize = CGSize(width: 400, height: 2000)
        w.addSubview(scroll)
        let field = UISearchTextField(frame: CGRect(x: 20, y: 740, width: 300, height: 40))
        field.searchSuggestions = ["a", "b", "c"].map { UISearchSuggestionItem(localizedSuggestion: $0) }
        scroll.addSubview(field)
        field.becomeFirstResponder()
        let card = try #require(views(_SearchSuggestionsView.self, in: w).first)
        // No room below: the card is above the field.
        #expect(card.frame.maxY <= 740)
        scroll.contentOffset.y = 600
        _SearchSuggestionsController.active?.place()
        #expect(card.frame.minY == 186)
        field.resignFirstResponder()
        #expect(card.superview == nil)
    }

    // MARK: Lists

    @Test func aTouchOnAnotherRowClosesSwipeActionsWithoutReachingItsControl() throws {
        let w = window()
        defer { close(w) }
        let model = Rows()
        let table = UITableView(frame: w.bounds, style: .plain)
        table.rowHeight = 50
        table.dataSource = model
        table.delegate = model
        w.addSubview(table)
        w.layoutIfNeeded()
        let point = CGPoint(x: 320, y: 125)
        #expect(table.hitTest(point, with: nil) is UIButton)
        table._swipeController.reveal(at: IndexPath(row: 0, section: 0), leading: false)
        #expect(table._swipeController.isOpen)
        w.layoutIfNeeded()
        #expect(table.hitTest(point, with: nil) === table)
        table._swipeController.close(animated: false)
        #expect(table.hitTest(point, with: nil) is UIButton)
    }

    @Test func aFlickIsNotATap() {
        let w = window()
        defer { close(w) }
        var taps = 0
        let view = UIView(frame: w.bounds)
        let tap = UITapGestureRecognizer()
        tap.addTarget { _ in taps += 1 }
        view.addGestureRecognizer(tap)
        w.addSubview(view)
        let tool = ScrollTouchDriver(window: w)
        tool.drag(from: CGPoint(x: 100, y: 400), to: CGPoint(x: 100, y: 300), steps: 2, duration: 0.03)
        #expect(taps == 0)
        tool.tap(CGPoint(x: 100, y: 400))
        #expect(taps == 1)
    }

    @Test func aFlowLayoutsShortLastRowKeepsTheSpacing() throws {
        let w = window()
        defer { close(w) }
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 90, height: 40)
        layout.minimumInteritemSpacing = 10
        let data = Cells()
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
        cv.dataSource = data
        w.addSubview(cv)
        w.layoutIfNeeded()
        let x = try (0..<5).map { try #require(layout.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))).frame.minX }
        #expect(x[0] == 0 && x[4] == 0)
        #expect(abs(x[1] - x[0] - 103.333) < 0.5)
    }

    // MARK: Wheel

    @Test func theMouseWheelScrollsTheInnermostScrollViewWithRoom() {
        let w = window()
        defer { close(w) }
        let outer = UIScrollView(frame: w.bounds), inner = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        outer.contentInsetAdjustmentBehavior = .never
        inner.contentInsetAdjustmentBehavior = .never
        outer.contentSize = CGSize(width: 400, height: 2000)
        inner.contentSize = CGSize(width: 400, height: 250)
        outer.addSubview(inner)
        w.addSubview(outer)
        w.layoutIfNeeded()
        func wheel(_ v: Float) -> Bool {
            _WheelScrolling.handle(PlatformScroll(x: 50, y: 50, vertical: v, timestamp: 0), windows: [w], scale: 1)
        }
        #expect(wheel(-1))
        #expect(inner.contentOffset.y == 50 && outer.contentOffset.y == 0)
        #expect(wheel(-1))
        #expect(inner.contentOffset.y == 50 && outer.contentOffset.y == 64)
        #expect(wheel(1))
        #expect(inner.contentOffset.y == 0)
        #expect(!_WheelScrolling.handle(PlatformScroll(x: 5000, y: 50, vertical: -1, timestamp: 0), windows: [w], scale: 1))
    }

    // MARK: Printing

    @Test func laterPagesDrawTheirOwnLinesFromTheTop() throws {
        let text = NSMutableAttributedString(string: (0..<200).map { "Line \($0)" }.joined(separator: "\n"), attributes: [.font: UIFont.systemFont(ofSize: 14)])
        let formatter = UISimpleTextPrintFormatter(attributedText: text)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        #expect(formatter.pageCount > 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func ink(_ page: Int) -> Int {
            let rect = CGRect(x: 0, y: 0, width: 500, height: 700)
            let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { _ in formatter.draw(in: rect, forPageAt: page) }
            guard let b = image.cgImage?.bitmap else { return 0 }
            return (0..<60).reduce(0) { n, y in n + (0..<200).filter { b.pixels[(y * b.width + $0) * 4 + 3] > 40 }.count }
        }
        #expect(ink(0) > 100)
        #expect(ink(1) > 100)
    }

    @Test func aPrintedViewDrawsThroughDrawForFormatter() {
        final class Drawn: UIView {
            var formatters: [UIViewPrintFormatter] = []
            override func draw(_ rect: CGRect, for formatter: UIViewPrintFormatter) { formatters.append(formatter) }
        }
        let view = Drawn(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let formatter = view.viewPrintFormatter()
        _ = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in
            formatter.draw(in: CGRect(x: 0, y: 0, width: 100, height: 100), forPageAt: 0)
        }
        #expect(view.formatters.first === formatter)
    }

    // MARK: Compositing

    @Test func separatorsLandOnThePixelGrid() throws {
        var root = RenderNode()
        root.bounds = SIMD4(0, 0, 100, 100)
        var line = RenderNode()
        line.bounds = SIMD4(0, 10.1, 50, 1 / 2.625)
        line.backgroundColor = .black
        root.children = [line]
        let item = try #require(DrawList.make(root, scale: 2.625, viewport: SIMD2(262, 262)).last)
        let top = item.rect.y * 2.625, height = item.rect.w * 2.625
        #expect(abs(top - top.rounded()) < 0.01)
        #expect(abs(height - 1) < 0.01)

        // At the fractional end of a row that clips, the line moves in rather than being cut off.
        var row = RenderNode()
        row.bounds = SIMD4(0, 0, 50, 44)
        row.masksToBounds = true
        line.bounds = SIMD4(0, 44 - 1 / 2.625, 50, 1 / 2.625)
        row.children = [line]
        root.children = [row]
        let last = try #require(DrawList.make(root, scale: 2.625, viewport: SIMD2(262, 262)).last)
        #expect(abs(last.rect.y * 2.625 - 114) < 0.01)
    }

    // MARK: Dark sheets

    @Test func sheetsUseElevatedColors() throws {
        let w = window()
        defer { close(w) }
        w.overrideUserInterfaceStyle = .dark
        let root = UIViewController()
        w.rootViewController = root
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .pageSheet
        root.present(sheet, animated: false)
        w.layoutIfNeeded()
        #expect(root.traitCollection.userInterfaceLevel == .base)
        #expect(sheet.traitCollection.userInterfaceLevel == .elevated)
        let base = UIColor.systemBackground.resolvedColor(with: root.traitCollection)
        let elevated = UIColor.systemBackground.resolvedColor(with: sheet.traitCollection)
        #expect(elevated != base)
        sheet.dismiss(animated: false)
        // Colors set before the view was shown (with the screen's traits) follow.
        let picker = UIColorPickerViewController()
        picker.loadViewIfNeeded()
        root.present(picker, animated: false)
        w.layoutIfNeeded()
        #expect(picker.view.layer.backgroundColor == elevated.cgColor)
        root.dismiss(animated: false)
    }
}
}
