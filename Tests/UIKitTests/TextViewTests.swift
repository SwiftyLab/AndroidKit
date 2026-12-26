import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

@MainActor private final class ViewDelegate: NSObject, UITextViewDelegate {
    var calls: [String] = []
    var allowChange = true
    func textViewDidBeginEditing(_ textView: UITextView) { calls.append("didBegin") }
    func textViewDidEndEditing(_ textView: UITextView) { calls.append("didEnd") }
    func textViewDidChange(_ textView: UITextView) { calls.append("didChange") }
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        calls.append("shouldChange \(range.location),\(range.length) \(text)")
        return allowChange
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextViewTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    /// Delivers a key as the platform would; returns whether UIKit handled it.
    private func send(_ key: PlatformKey) -> Bool { _KeyRouter.handle(key, app: app) }

    private func install() {
        Platforms.current = platform
        _Fonts._collection = nil
        _ = UIResponder._firstResponder?.resignFirstResponder()
        platform.softKeyboardRequests = []
    }

    @Test func editingWithNewlinesAndTheDelegate() {
        install()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let d = ViewDelegate()
        tv.delegate = d
        tv.text = "one"
        #expect(tv.becomeFirstResponder())
        #expect(platform.softKeyboardRequests == [true])
        tv.insertText("\n")
        tv.insertText("two")
        #expect(tv.text == "one\ntwo")
        #expect(tv.selectedRange == NSRange(location: 7, length: 0))
        d.allowChange = false
        tv.deleteBackward()
        #expect(tv.text == "one\ntwo")
        d.allowChange = true
        tv.selectedRange = NSRange(location: 0, length: 3)
        tv.insertText("1")
        #expect(tv.text == "1\ntwo")
        #expect(tv.resignFirstResponder())
        #expect(d.calls == ["didBegin", "shouldChange 3,0 \n", "didChange", "shouldChange 4,0 two", "didChange",
                            "shouldChange 6,1 ", "shouldChange 0,3 1", "didChange", "didEnd"])
    }

    @Test func aTapBelowTheTextPutsTheCaretAtTheEnd() {
        install()
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        window.isHidden = false
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        tv.text = "first line\nsecond line that is longer"
        window.addSubview(tv)
        window.layoutIfNeeded()
        let touches = ScrollTouchDriver(window: window)
        // Below the last line, to the left of where it ends.
        touches.tap(CGPoint(x: 20, y: 250))
        #expect(tv.isFirstResponder)
        #expect(tv.selectedRange == NSRange(location: (tv.text as NSString).length, length: 0))
        // On the first line, the caret goes to the nearest character, not to the end.
        touches.time += 1
        touches.tap(CGPoint(x: 2, y: 12))
        #expect(tv.selectedRange.location < 3)
        _ = tv.resignFirstResponder()
    }

    @Test func notEditableTextViewsDontTakeTheKeyboard() {
        install()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.text = "read only"
        tv.isEditable = false
        #expect(!tv.becomeFirstResponder())
        tv.insertText("x")
        #expect(tv.text == "read only")
        #expect(platform.softKeyboardRequests.isEmpty)
    }

    @Test func propertiesAndDefaults() {
        install()
        let tv = UITextView()
        #expect(tv.textContainerInset == UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0))
        #expect(tv.isEditable && tv.isSelectable)
        #expect(tv.text == "")
        tv.font = .systemFont(ofSize: 20)
        tv.textColor = .red
        tv.text = "styled"
        #expect((tv.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 20)
        #expect((tv.attributedText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor) == .red)
        tv.attributedText = NSAttributedString(string: "plain")
        #expect(tv.text == "plain")
        #expect(tv.selectedRange == NSRange(location: 5, length: 0))
    }

    @Test func withoutScrollingTheHeightFollowsTheText() {
        install()
        guard hasTestFonts() else { return }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        tv.font = .systemFont(ofSize: 17)
        tv.isScrollEnabled = false
        tv.text = "one"
        let one = tv.intrinsicContentSize
        #expect(one.width == UIView.noIntrinsicMetric)
        #expect(one.height >= ceil(UIFont.systemFont(ofSize: 17).lineHeight + 16))
        tv.text = "one\ntwo\nthree"
        let three = tv.intrinsicContentSize.height
        #expect(three > one.height * 2)
        // Wrapping at the width adds lines too.
        tv.text = String(repeating: "word ", count: 12)
        #expect(tv.intrinsicContentSize.height > three)
        // In Auto Layout the height comes from the text.
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
        let auto = UITextView()
        auto.isScrollEnabled = false
        auto.font = .systemFont(ofSize: 17)
        auto.text = "a\nb\nc"
        auto.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(auto)
        NSLayoutConstraint.activate([
            auto.topAnchor.constraint(equalTo: root.topAnchor),
            auto.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            auto.widthAnchor.constraint(equalToConstant: 200),
        ])
        root.layoutIfNeeded()
        #expect(close(auto.frame.height, auto.intrinsicContentSize.height, 1))
        #expect(auto.frame.height > 3 * 17)
    }

    @Test func caretMovesBetweenLinesAndStaysInView() throws {
        install()
        guard hasTestFonts() else { return }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        tv.font = .systemFont(ofSize: 17)
        tv.text = "first\nsecond"
        tv.layoutIfNeeded()
        tv.becomeFirstResponder()
        // The caret starts at the end; up goes to the first line, down comes back.
        let end = tv.caretRect(for: tv.endOfDocument)
        #expect(send(PlatformKey(code: 19, isDown: true, characters: "", modifiers: 0, timestamp: 1)))
        let up = tv.selectedRange.location
        #expect(up <= 5)
        #expect(tv.caretRect(for: tv.selectedTextRange!.start).minY < end.minY)
        #expect(send(PlatformKey(code: 20, isDown: true, characters: "", modifiers: 0, timestamp: 1)))
        #expect(tv.selectedRange.location > 6)
        // A tap's point maps to the line under it.
        let start = try #require(tv.closestPosition(to: CGPoint(x: 1, y: end.midY)))
        #expect(tv.offset(from: tv.beginningOfDocument, to: start) == 6)

        // Typing past the bottom scrolls the caret into view.
        tv.selectedRange = NSRange(location: (tv.text as NSString).length, length: 0)
        for _ in 0..<8 { tv.insertText("\nmore") }
        #expect(tv.contentSize.height > tv.bounds.height)
        #expect(tv.contentOffset.y > 0)
        let caret = tv.caretRect(for: tv.endOfDocument)
        #expect(caret.maxY <= tv.contentOffset.y + tv.bounds.height + 0.5)
        #expect(caret.minY >= tv.contentOffset.y)
    }

    @Test func longTextDrawsOnlyAroundWhatShows() throws {
        install()
        guard hasTestFonts() else { return }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.font = .systemFont(ofSize: 17)
        tv.text = (1...600).map { "line \($0)" }.joined(separator: "\n")
        tv.layoutIfNeeded()
        // 600 lines are far taller than a texture can be; tiles cover only what shows.
        #expect(tv.contentSize.height > 10_000)
        func shown() -> [CGRect] { tv._tiles.values.filter { !$0.isHidden }.map(\.frame).sorted { $0.minY < $1.minY } }
        var tiles = shown()
        #expect(tiles.first?.minY == 0)
        #expect(tiles.last.map { $0.maxY >= 100 } == true)
        #expect(tiles.last.map { $0.maxY <= 100 + 2 * UITextView._tileHeight } == true)
        // Scrolling far down moves them with the content, reusing the ones that left.
        tv.contentOffset = CGPoint(x: 0, y: 8000)
        tv.layoutIfNeeded()
        tiles = shown()
        #expect(tiles.first.map { $0.minY <= 8000 && $0.minY > 8000 - 1.5 * UITextView._tileHeight } == true)
        #expect(tiles.last.map { $0.maxY >= 8100 } == true)
        #expect(tv._tiles.count <= 3)
        tv.contentOffset = CGPoint(x: 0, y: 4000)
        tv.layoutIfNeeded()
        #expect(tv._tiles.count <= 3)
        #expect(tv.subviews.count(where: { $0 is _TextCanvasView }) <= 4)
        // With scrolling off, tiles cover everything.
        let all = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 1000))
        all.isScrollEnabled = false
        all.text = (1...60).map { "line \($0)" }.joined(separator: "\n")
        all.frame.size.height = all.intrinsicContentSize.height
        all.layoutIfNeeded()
        #expect(all._tiles.count == Int((all.bounds.height / UITextView._tileHeight).rounded(.up)))
        // The caret sits in content coordinates and geometry stays in the view's coordinates.
        tv.becomeFirstResponder()
        tv.selectedRange = NSRange(location: (tv.text as NSString).length, length: 0)
        let caret = tv.caretRect(for: tv.endOfDocument)
        #expect(tv._editor.caretView.superview === tv)
        #expect(abs(tv._editor.caretView.frame.minY - caret.minY) < 0.5)
        #expect(caret.minY > 10_000)
        let back = try #require(tv.closestPosition(to: CGPoint(x: caret.midX, y: caret.midY)))
        #expect(tv.offset(from: tv.endOfDocument, to: back) == 0)
    }

    @Test func aTrailingNewlinePutsTheCaretOnANewLine() {
        install()
        guard hasTestFonts() else { return }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.font = .systemFont(ofSize: 17)
        tv.text = "a"
        tv.layoutIfNeeded()
        let first = tv.caretRect(for: tv.endOfDocument)
        tv.becomeFirstResponder()
        tv.insertText("\n")
        let second = tv.caretRect(for: tv.endOfDocument)
        #expect(second.minY >= first.maxY - 0.5)
        #expect(second.minX <= first.minX)
    }

    @Test func wordAndParagraphBoundaries() {
        install()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        tv.text = "hello, wide world\nnext"
        let e = tv._editor
        #expect(e.wordRange(at: 9) == NSRange(location: 7, length: 4))
        #expect(e.wordRange(at: 11) == NSRange(location: 7, length: 4))
        #expect(e.wordStart(from: 12) == 7)
        #expect(e.wordEnd(from: 5) == 11)
        #expect(e.paragraphRange(at: 3) == NSRange(location: 0, length: 17))
        #expect(e.paragraphRange(at: 19) == NSRange(location: 18, length: 4))
        let word = tv.tokenizer.rangeEnclosingPosition(_TextPosition(8), with: .word, inDirection: .storage(.forward))
        #expect(word.flatMap { tv.text(in: $0) } == "wide")
    }

    @Test func typingKeepsTheCaretInViewInAnEnclosingScrollView() {
        install()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.makeKeyAndVisible()
        // A text view taller than what its scroll view shows, as above a keyboard in landscape.
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 60))
        window.addSubview(scrollView)
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        tv.text = "one"
        scrollView.addSubview(tv)
        scrollView.contentSize = CGSize(width: 400, height: 400)
        window.layoutIfNeeded()
        #expect(tv.becomeFirstResponder())
        for line in ["\ntwo", "\nthree", "\nfour", "\nfive"] { tv.insertText(line) }
        let caret = tv.convert(tv.caretRect(for: tv.endOfDocument), to: scrollView)
        #expect(scrollView.contentOffset.y > 0)
        #expect(scrollView.bounds.contains(CGPoint(x: caret.midX, y: caret.midY)), "\(caret) in \(scrollView.bounds)")
        _ = tv.resignFirstResponder()
        window.isHidden = true
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct KeyboardLayoutGuideTests {
    @Test func guideFollowsTheKeyboard() {
        let platform = HeadlessPlatform()
        Platforms.current = platform
        let saved = UIScreen.main._display
        defer {
            _KeyboardFrames.update(height: 0, screen: UIScreen.main.bounds)
            UIScreen.main._update(saved)
        }
        UIScreen.main._update(DisplayInfo(width: 400, height: 800, scale: 1, safeArea: SIMD4(40, 0, 20, 0)))
        let window = UIWindow(frame: UIScreen.main.bounds)
        let content = UIView(frame: window.bounds)
        window.addSubview(content)
        let bar = autoLayoutChild(of: content)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            bar.bottomAnchor.constraint(equalTo: content.keyboardLayoutGuide.topAnchor),
        ])
        window.layoutIfNeeded()
        // Hidden: the guide covers the bottom safe area.
        #expect(content.keyboardLayoutGuide.layoutFrame == CGRect(x: 0, y: 780, width: 400, height: 20))
        #expect(bar.frame == CGRect(x: 0, y: 736, width: 400, height: 44))

        _KeyboardFrames.update(height: 300, screen: UIScreen.main.bounds)
        window.layoutIfNeeded()
        #expect(content.keyboardLayoutGuide.layoutFrame == CGRect(x: 0, y: 500, width: 400, height: 300))
        #expect(bar.frame.maxY == 500)

        content.keyboardLayoutGuide.usesBottomSafeArea = false
        _KeyboardFrames.update(height: 0, screen: UIScreen.main.bounds)
        window.layoutIfNeeded()
        #expect(bar.frame.maxY == 800)
        #expect(content.keyboardLayoutGuide.identifier == "UIViewKeyboardLayoutGuide")
    }
}
}

/// A subclass that overrides UITextView's designated initializers, as iOS code does.
@MainActor private final class InsetTextView: UITextView {
    var configured = false
    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        configured = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configured = true
    }
}

extension SharedStateTests {
@MainActor @Suite struct TextViewInitializerTests {
    @Test func subclassesInheritInitWithFrame() {
        Platforms.current = HeadlessPlatform()
        let view = InsetTextView(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        #expect(view.configured)
        #expect(view.frame.width == 120)
        #expect(view.textContainer.widthTracksTextView)
    }
}
}
