import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// Text interactions for custom views that adopt UITextInput, as on iOS:
//
// - `UITextSelectionDisplayInteraction` draws a text input's selection: a blinking caret
//   (`UIStandardTextCursorView`), the highlight behind selected text and the two grab handles, from the text
//   input's `caretRect(for:)` and `selectionRects(for:)`.
// - `UITextInteraction` adds the gestures: a tap places the caret (and makes an editable view first
//   responder), a double tap selects a word, a press and hold moves the caret with the loupe (editable) or
//   selects a word (non-editable), dragging a handle changes the selection, and a tap on the caret, a double tap
//   or the end of a press shows the edit menu with the standard actions the responder chain can perform.
// - `UITextLoupeSession` shows the loupe, a magnified live copy of the text around a point.
//
// The display follows the selection when the text input tells its `inputDelegate` (selectionDidChange,
// textDidChange) and when `setNeedsSelectionUpdate()` is called.

// MARK: - Selection rects, ranges, placeholders

/// A highlighted area of a selection. Text inputs return subclasses from `selectionRects(for:)`; the base
/// class describes an empty rect.
@preconcurrency @MainActor open class UITextSelectionRect: NSObject {
    open var rect: CGRect { .zero }
    open var writingDirection: NSWritingDirection { .natural }
    open var containsStart: Bool { false }
    open var containsEnd: Bool { false }
    open var isVertical: Bool { false }
    open var transform: CGAffineTransform { .identity }

    // MARK: @generated stubs begin UITextSelectionRect
    // MARK: @generated stubs end
}

/// A range of a text input's text, between two positions. Text inputs return subclasses that know their
/// positions; the base class's are placeholders, and it's empty when they're equal.
@preconcurrency @MainActor open class UITextRange: NSObject {
    private static let placeholder = UITextPosition()
    open var start: UITextPosition { Self.placeholder }
    open var end: UITextPosition { Self.placeholder }
    open var isEmpty: Bool { start === end || start.isEqual(end) }

    // MARK: @generated stubs begin UITextRange
    // MARK: @generated stubs end
}

/// Where dictation or other pending input will go. The base class has no rects.
@preconcurrency @MainActor open class UITextPlaceholder: NSObject {
    open var rects: [UITextSelectionRect] { [] }

    // MARK: @generated stubs begin UITextPlaceholder
    // MARK: @generated stubs end
}

// MARK: - Cursor, highlight and handle views

/// The standard caret: a 2 pt bar in the tint color that blinks (on 0.5 s, off 0.5 s) while `isBlinking`.
open class UIStandardTextCursorView: UIView, UITextCursorView {
    private var blinkGeneration = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 1
        backgroundColor = tintColor
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        isUserInteractionEnabled = false
        backgroundColor = tintColor
    }

    open var isBlinking = true {
        didSet { if isBlinking != oldValue { resetBlinkAnimation() } }
    }

    /// Shows the caret solidly, then blinks again if it blinks.
    open func resetBlinkAnimation() {
        blinkGeneration &+= 1
        alpha = 1
        guard isBlinking else { return }
        blink(blinkGeneration, visible: true)
    }

    private func blink(_ generation: Int, visible: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.blinkGeneration == generation, self.isBlinking, self.window != nil else { return }
                self.alpha = visible ? 0 : 1
                self.blink(generation, visible: !visible)
            }
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        backgroundColor = tintColor
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { resetBlinkAnimation() }
    }

    // MARK: @generated stubs begin UIStandardTextCursorView
    // MARK: @generated stubs end
}

/// Draws the selection's rects in the tint color at a quarter opacity.
final class _TextSelectionHighlightView: UIView, UITextSelectionHighlightView {
    var selectionRects: [UITextSelectionRect] = [] { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(_TextEditing.selectionColor(tintColor, traits: traitCollection).cgColor)
        for r in selectionRects where !r.rect.isEmpty { ctx.fill(r.rect) }
    }
}

/// A grab handle: a 2 pt bar along the caret with a 10 pt knob above the start or below the end.
final class _TextSelectionHandleView: UIView, UITextSelectionHandleView {
    static let knob: CGFloat = 10
    var direction: NSDirectionalRectEdge { didSet { setNeedsDisplay() } }
    var customShape: UIBezierPath? { didSet { setNeedsDisplay() } }
    var isVertical: Bool { false }
    private var isStart: Bool { direction.contains(.leading) || direction.contains(.top) }

    init(direction: NSDirectionalRectEdge) {
        self.direction = direction
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        direction = .leading
        super.init(coder: coder)
    }

    /// The handle's frame for a caret rect, in the same coordinates.
    func preferredFrame(for rect: CGRect) -> CGRect {
        let k = Self.knob
        return CGRect(x: rect.midX - k / 2, y: isStart ? rect.minY - k : rect.minY, width: k, height: rect.height + k)
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(tintColor.cgColor)
        if let customShape {
            ctx.addPath(customShape.cgPath)
            ctx.fillPath()
            return
        }
        let k = Self.knob, b = bounds
        ctx.fill(CGRect(x: b.midX - 1, y: isStart ? k / 2 : 0, width: 2, height: b.height - k / 2))
        ctx.fillEllipse(in: CGRect(x: 0, y: isStart ? 0 : b.height - k, width: k, height: k))
    }
}

// MARK: - Selection display

/// Shows a text input's caret, selection highlight and handles in a view, while activated.
@preconcurrency @MainActor open class UITextSelectionDisplayInteraction: NSObject, UIInteraction {
    private weak var _textInput: (any UITextInput)?
    private weak var _delegate: (any UITextSelectionDisplayInteractionDelegate)?
    private weak var _view: UIView?
    private var updatePending = false

    public init(textInput: any UITextInput, delegate: any UITextSelectionDisplayInteractionDelegate) {
        _textInput = textInput
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var textInput: (any UITextInput)? { _textInput }
    open var delegate: (any UITextSelectionDisplayInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }

    func _setTextInput(_ input: (any UITextInput)?) {
        _textInput = input
        setNeedsSelectionUpdate()
    }

    /// Whether the caret or selection shows.
    open var isActivated = false {
        didSet {
            guard isActivated != oldValue else { return }
            if isActivated { (cursorView as? UIStandardTextCursorView)?.resetBlinkAnimation() }
            layoutManagedSubviews()
        }
    }

    open var cursorView: any UIView & UITextCursorView = UIStandardTextCursorView(frame: .zero) {
        willSet { cursorView.removeFromSuperview() }
        didSet { setNeedsSelectionUpdate() }
    }

    open var highlightView: any UIView & UITextSelectionHighlightView = _TextSelectionHighlightView(frame: .zero) {
        willSet { highlightView.removeFromSuperview() }
        didSet { setNeedsSelectionUpdate() }
    }

    open var handleViews: [any UIView & UITextSelectionHandleView] = [
        _TextSelectionHandleView(direction: .leading), _TextSelectionHandleView(direction: .trailing),
    ] {
        willSet { for h in handleViews { h.removeFromSuperview() } }
        didSet { setNeedsSelectionUpdate() }
    }

    open func willMove(to view: UIView?) {
        guard view == nil else { return }
        removeManagedViews()
        _TextInteractions.remove(self)
    }

    open func didMove(to view: UIView?) {
        _view = view
        if view != nil {
            _TextInteractions.add(self)
            setNeedsSelectionUpdate()
        }
    }

    /// Lays the views out again on the next turn of the main queue.
    open func setNeedsSelectionUpdate() {
        guard !updatePending else { return }
        updatePending = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.updatePending = false
                self.layoutManagedSubviews()
            }
        }
    }

    private func removeManagedViews() {
        cursorView.removeFromSuperview()
        highlightView.removeFromSuperview()
        for h in handleViews { h.removeFromSuperview() }
    }

    /// The selection, in the view's coordinates: its caret rect when empty, else its rects and its ends.
    struct Geometry {
        var caret: CGRect?
        var rects: [UITextSelectionRect] = []
        var startCaret: CGRect?
        var endCaret: CGRect?
    }

    func geometry() -> Geometry? {
        guard let input = _textInput, let view = _view, let range = input.selectedTextRange else { return nil }
        let source = _TextInteractions.inputView(of: input, default: view)
        func convert(_ r: CGRect) -> CGRect { source === view ? r : source.convert(r, to: view) }
        if range.isEmpty {
            return Geometry(caret: convert(input.caretRect(for: range.start)))
        }
        let rects = input.selectionRects(for: range).map { r -> UITextSelectionRect in
            _TextSelectionRect(rect: convert(r.rect), containsStart: r.containsStart, containsEnd: r.containsEnd)
        }
        let start = rects.first(where: \.containsStart).map { CGRect(x: $0.rect.minX - 1, y: $0.rect.minY, width: 2, height: $0.rect.height) }
            ?? convert(input.caretRect(for: range.start))
        let end = rects.last(where: \.containsEnd).map { CGRect(x: $0.rect.maxX - 1, y: $0.rect.minY, width: 2, height: $0.rect.height) }
            ?? convert(input.caretRect(for: range.end))
        return Geometry(rects: rects, startCaret: start, endCaret: end)
    }

    /// Places the caret, highlight and handles for the current selection.
    open func layoutManagedSubviews() {
        guard let view = _view, isActivated, let g = geometry() else {
            removeManagedViews()
            return
        }
        if let caret = g.caret {
            highlightView.removeFromSuperview()
            for h in handleViews { h.removeFromSuperview() }
            if cursorView.superview !== view { view.addSubview(cursorView) } else { view.bringSubviewToFront(cursorView) }
            if cursorView.frame != caret {
                cursorView.frame = caret
                cursorView.resetBlinkAnimation()
            }
            return
        }
        cursorView.removeFromSuperview()
        let container = _delegate.flatMap { $0.selectionContainerViewBelowText(for: self) } ?? view
        if highlightView.superview !== container {
            if container === view { view.insertSubview(highlightView, at: 0) } else { container.addSubview(highlightView) }
        }
        highlightView.frame = container.bounds
        highlightView.selectionRects = container === view ? g.rects : g.rects.map {
            _TextSelectionRect(rect: view.convert($0.rect, to: container), containsStart: $0.containsStart, containsEnd: $0.containsEnd)
        }
        for (i, handle) in handleViews.enumerated() {
            guard let caret = i == 0 ? g.startCaret : g.endCaret else { continue }
            if handle.superview !== view { view.addSubview(handle) } else { view.bringSubviewToFront(handle) }
            handle.frame = handle.preferredFrame(for: caret)
        }
    }

    // MARK: @generated stubs begin UITextSelectionDisplayInteraction
    // MARK: @generated stubs end
}

// MARK: - Text interaction

/// Selection gestures and the edit menu for a custom text input.
@preconcurrency @MainActor open class UITextInteraction: NSObject, UIInteraction {
    private var mode: UITextInteractionMode = .editable
    private weak var _view: UIView?
    private weak var _textInput: (any UIResponder & UITextInput)?
    private weak var _delegate: (any UITextInteractionDelegate)?
    let _display = UITextSelectionDisplayInteraction()
    private var recognizers: [UIGestureRecognizer] = []
    private lazy var gestureDelegate = _TextInteractionGestureDelegate(self)
    private var loupe: UITextLoupeSession?
    private var menu: _EditMenuView?
    private var menuSelection: NSRange?
    /// Set while a handle is dragged: which one (0 start, 1 end) and the fixed end's offset.
    private var dragging: (handle: Int, anchor: Int, grab: CGPoint)?
    private var pendingHandle: Int?

    public convenience init(for mode: UITextInteractionMode) {
        self.init()
        self.mode = mode
    }

    open var textInteractionMode: UITextInteractionMode { mode }
    open var view: UIView? { _view }
    open var delegate: (any UITextInteractionDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    /// The text input the interaction edits: set it, or it's the view when that adopts UITextInput.
    open var textInput: (any UIResponder & UITextInput)? {
        get { _textInput ?? (_view as? any UIResponder & UITextInput) }
        set {
            _textInput = newValue
            _display._setTextInput(textInput)
            updateActivation()
        }
    }

    /// The taps other recognizers on the view should wait for.
    open var gesturesForFailureRequirements: [UIGestureRecognizer] {
        recognizers.filter { $0 is UITapGestureRecognizer }
    }

    open func willMove(to view: UIView?) {
        guard let old = _view else { return }
        dismissMenu()
        loupe?.invalidate()
        loupe = nil
        dragging = nil
        for r in recognizers { old.removeGestureRecognizer(r) }
        recognizers = []
        old.removeInteraction(_display)
        _TextInteractions.remove(self)
    }

    open func didMove(to view: UIView?) {
        _view = view
        guard let view else { return }
        _display._setTextInput(textInput)
        view.addInteraction(_display)
        let tap = UITapGestureRecognizer { [weak self] r in if r.state == .ended { self?.tapped(r) } }
        let double = UITapGestureRecognizer { [weak self] r in if r.state == .ended { self?.doubleTapped(r) } }
        double.numberOfTapsRequired = 2
        tap.require(toFail: double)
        let press = UILongPressGestureRecognizer { [weak self] r in self?.pressed(r as! UILongPressGestureRecognizer) }
        press.minimumPressDuration = 0.5
        let drag = UIPanGestureRecognizer { [weak self] r in self?.draggedHandle(r as! UIPanGestureRecognizer) }
        drag.delegate = gestureDelegate
        drag.name = "UITextInteraction.handle"
        recognizers = [drag, double, tap, press]
        for r in recognizers { view.addGestureRecognizer(r) }
        _TextInteractions.add(self)
        updateActivation()
    }

    // MARK: State

    private var isEditable: Bool { mode == .editable }

    /// Offsets from the start of the document, for comparing selections.
    private func nsRange(_ range: UITextRange?, in input: any UITextInput) -> NSRange? {
        guard let range else { return nil }
        let a = input.offset(from: input.beginningOfDocument, to: range.start)
        let b = input.offset(from: input.beginningOfDocument, to: range.end)
        return NSRange(location: min(a, b), length: abs(b - a))
    }

    private func position(_ offset: Int, in input: any UITextInput) -> UITextPosition? {
        input.position(from: input.beginningOfDocument, offset: offset)
    }

    /// The display shows while an editable input is first responder, or while a non-editable one has a selection.
    func updateActivation() {
        guard let input = textInput else { _display.isActivated = false; return }
        // Without an input method connection, nothing else listens to the input's changes.
        if input.inputDelegate == nil { input.inputDelegate = _TextInteractionInputDelegate.shared }
        if isEditable {
            _display.isActivated = input.isFirstResponder
        } else {
            _display.isActivated = input.selectedTextRange.map { !$0.isEmpty } ?? false
        }
        _display.setNeedsSelectionUpdate()
        if let menuSelection, nsRange(input.selectedTextRange, in: input) != menuSelection { dismissMenu() }
        if !_display.isActivated { dismissMenu() }
    }

    private func shouldBegin(at point: CGPoint) -> Bool {
        guard let delegate = _delegate else { return true }
        return _OptionalRequirement.probe { delegate.interactionShouldBegin(self, at: point) } ?? true
    }

    private func begin() -> Bool {
        guard let input = textInput else { return false }
        _delegate?.interactionWillBegin(self)
        if isEditable, !input.isFirstResponder, !input.becomeFirstResponder() {
            _delegate?.interactionDidEnd(self)
            return false
        }
        return true
    }

    private func end() {
        _delegate?.interactionDidEnd(self)
        updateActivation()
    }

    private func select(_ range: UITextRange?) {
        guard let input = textInput else { return }
        input.selectedTextRange = range
        updateActivation()
    }

    // MARK: Gestures

    private func tapped(_ r: UIGestureRecognizer) {
        guard let input = textInput, let view = _view else { return }
        let point = r.location(in: _TextInteractions.inputView(of: input, default: view))
        guard shouldBegin(at: r.location(in: view)) else { return }
        let wasFirst = input.isFirstResponder
        let before = input.selectedTextRange
        guard begin() else { return }
        defer { end() }
        guard isEditable else {
            // A tap clears a read-only selection.
            if let before, !before.isEmpty { select(input.textRange(from: before.start, to: before.start)) }
            dismissMenu()
            return
        }
        guard var pos = input.closestPosition(to: point) else { return }
        // At the nearer end of the word tapped, unless the tap is on the caret.
        if before.map({ $0.isEmpty && input.compare(pos, to: $0.start) == .orderedSame }) != true,
           let word = input.tokenizer.rangeEnclosingPosition(pos, with: .word, inDirection: UITextDirection.storage(.forward)),
           input.compare(word.start, to: pos) == .orderedAscending, input.compare(pos, to: word.end) == .orderedAscending {
            pos = input.offset(from: word.start, to: pos) < input.offset(from: pos, to: word.end) ? word.start : word.end
        }
        // A tap on the caret of an input already editing toggles the menu.
        if wasFirst, let before, before.isEmpty, input.compare(pos, to: before.start) == .orderedSame {
            if isMenuVisible { dismissMenu() } else if !_EditMenuHost.lastTouchClosedMenu { showMenu() }
            return
        }
        dismissMenu()
        select(input.textRange(from: pos, to: pos))
    }

    private func doubleTapped(_ r: UIGestureRecognizer) {
        guard let input = textInput, let view = _view, shouldBegin(at: r.location(in: view)), begin() else { return }
        defer { end() }
        selectWord(at: r.location(in: _TextInteractions.inputView(of: input, default: view)))
        showMenu()
    }

    private func selectWord(at point: CGPoint) {
        guard let input = textInput, let pos = input.closestPosition(to: point) else { return }
        let word = input.tokenizer.rangeEnclosingPosition(pos, with: .word, inDirection: UITextDirection.storage(.forward))
            ?? input.tokenizer.rangeEnclosingPosition(pos, with: .word, inDirection: UITextDirection.storage(.backward))
        select(word ?? input.textRange(from: pos, to: pos))
    }

    private func pressed(_ r: UILongPressGestureRecognizer) {
        guard let input = textInput, let view = _view else { return }
        let point = r.location(in: _TextInteractions.inputView(of: input, default: view))
        switch r.state {
        case .began:
            guard shouldBegin(at: r.location(in: view)), begin() else { r.state = .failed; return }
            dismissMenu()
            if isEditable {
                if let pos = input.closestPosition(to: point) { select(input.textRange(from: pos, to: pos)) }
                loupe = UITextLoupeSession.begin(at: r.location(in: view), fromSelectionWidgetView: nil, in: view)
                moveLoupe(to: r.location(in: view))
            } else {
                selectWord(at: point)
            }
        case .changed:
            guard isEditable, let pos = input.closestPosition(to: point) else { return }
            select(input.textRange(from: pos, to: pos))
            moveLoupe(to: r.location(in: view))
        case .ended:
            loupe?.invalidate()
            loupe = nil
            showMenu()
            end()
        case .cancelled, .failed:
            loupe?.invalidate()
            loupe = nil
            end()
        default:
            break
        }
    }

    private func moveLoupe(to point: CGPoint) {
        guard let loupe, let view = _view, let g = _display.geometry() else { return }
        let caret = g.caret ?? g.endCaret ?? CGRect(origin: point, size: .zero)
        loupe.move(to: point, withCaretRect: caret, trackingCaret: view.bounds.contains(point))
    }

    // MARK: Handles

    /// Which handle (0 start, 1 end) a point in the view is on, if any.
    func handle(at point: CGPoint) -> Int? {
        guard _display.isActivated, let view = _view else { return nil }
        var best: (Int, CGFloat)?
        for (i, h) in _display.handleViews.enumerated() where h.superview != nil && !h.isHidden {
            let frame = h.convert(h.bounds, to: view).insetBy(dx: -16, dy: -12)
            guard frame.contains(point) else { continue }
            let d = hypot(point.x - frame.midX, point.y - frame.midY)
            if best == nil || d < best!.1 { best = (i, d) }
        }
        return best?.0
    }

    func touchBegan(at point: CGPoint) -> Bool {
        pendingHandle = handle(at: point)
        return pendingHandle != nil
    }

    private func draggedHandle(_ r: UIPanGestureRecognizer) {
        guard let input = textInput, let view = _view, let range = nsRange(input.selectedTextRange, in: input) else { return }
        let point = r.location(in: view)
        switch r.state {
        case .began:
            guard let handle = pendingHandle, let g = _display.geometry() else { r.state = .failed; return }
            dismissMenu()
            let caret = (handle == 0 ? g.startCaret : g.endCaret) ?? .zero
            let start = r.location(in: view)
            dragging = (handle, handle == 0 ? range.location + range.length : range.location,
                        CGPoint(x: caret.midX - start.x, y: caret.midY - start.y))
            loupe = UITextLoupeSession.begin(at: point, fromSelectionWidgetView: _display.handleViews[handle], in: view)
            moveLoupe(to: point)
        case .changed:
            guard let dragging else { return }
            let target = CGPoint(x: point.x + dragging.grab.x, y: point.y + dragging.grab.y)
            let source = _TextInteractions.inputView(of: input, default: view)
            let inInput = source === view ? target : view.convert(target, to: source)
            guard let pos = input.closestPosition(to: inInput) else { return }
            var offset = input.offset(from: input.beginningOfDocument, to: pos)
            // A selection keeps at least one character.
            if dragging.handle == 0 { offset = min(offset, dragging.anchor - 1) } else { offset = max(offset, dragging.anchor + 1) }
            let lo = min(offset, dragging.anchor), hi = max(offset, dragging.anchor)
            guard lo >= 0, let a = position(lo, in: input), let b = position(hi, in: input) else { return }
            select(input.textRange(from: a, to: b))
            _display.layoutManagedSubviews()
            moveLoupe(to: target)
        case .ended, .cancelled, .failed:
            guard dragging != nil else { return }
            dragging = nil
            loupe?.invalidate()
            loupe = nil
            if r.state == .ended { showMenu() }
        default:
            break
        }
    }

    // MARK: Edit menu

    private var isMenuVisible: Bool { menu.map { !$0.isDismissing } ?? false }

    private func dismissMenu() {
        menu?.dismiss(animated: true)
        menu = nil
        menuSelection = nil
    }

    /// Shows the edit menu over the selection or caret: the standard edit actions the responder chain can
    /// perform, plus Select and Select All when the responder doesn't handle them itself.
    func showMenu() {
        guard let input = textInput, let view = _view, let window = view.window, let g = _display.geometry() else { return }
        var elements = _StandardEditAction.suggestedMenu(for: input).children
        let selection = nsRange(input.selectedTextRange, in: input) ?? NSRange(location: 0, length: 0)
        let length = input.offset(from: input.beginningOfDocument, to: input.endOfDocument)
        let titles = Set(elements.compactMap { ($0 as? UICommand)?.title })
        if selection.length == 0, length > 0, !titles.contains("Select") {
            elements.append(UIAction(title: "Select") { [weak self] _ in
                guard let self, let input = self.textInput, let g = self._display.geometry(), let caret = g.caret else { return }
                let source = _TextInteractions.inputView(of: input, default: view)
                let point = source === view ? CGPoint(x: caret.midX, y: caret.midY) : view.convert(CGPoint(x: caret.midX, y: caret.midY), to: source)
                self.selectWord(at: point)
                self.showMenu()
            })
        }
        if selection.length < length, !titles.contains("Select All") {
            elements.append(UIAction(title: "Select All") { [weak self] _ in
                guard let self, let input = self.textInput else { return }
                self.select(input.textRange(from: input.beginningOfDocument, to: input.endOfDocument))
                self.showMenu()
            })
        }
        guard !elements.isEmpty else { return }
        dismissMenu()
        var target = g.rects.reduce(CGRect.null) { $0.union($1.rect) }
        if target.isNull { target = g.caret ?? view.bounds }
        if g.caret == nil { target = target.insetBy(dx: 0, dy: -_TextSelectionHandleView.knob) }
        let menuView = _EditMenuView(menu: UIMenu(title: "", options: .displayInline, children: elements),
                                     target: view.convert(target, to: window), in: window)
        menuView.responderView = input
        menu = menuView
        menuSelection = selection
        menuView.present()
    }

    // MARK: @generated stubs begin UITextInteraction
    // MARK: @generated stubs end
}

/// Lets the handle drag recognizer take only touches that start on a handle.
final class _TextInteractionGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    private weak var interaction: UITextInteraction?

    init(_ interaction: UITextInteraction) {
        self.interaction = interaction
        super.init()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let interaction, let view = interaction.view else { return false }
        return interaction.touchBegan(at: touch.location(in: view))
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { false }
}

/// Hears a text input's changes for its interactions while nothing else is its input delegate.
final class _TextInteractionInputDelegate: NSObject, UITextInputDelegate {
    static let shared = _TextInteractionInputDelegate()
    func selectionWillChange(_ textInput: (any UITextInput)?) {}
    func selectionDidChange(_ textInput: (any UITextInput)?) { _TextInteractions.inputDidChange(textInput) }
    func textWillChange(_ textInput: (any UITextInput)?) {}
    func textDidChange(_ textInput: (any UITextInput)?) { _TextInteractions.inputDidChange(textInput) }
    func conversationContext(_ context: UIConversationContext?, didChange textInput: (any UITextInput)?) {}
}

/// The text interactions and selection displays in use, so a text input's changes reach them.
@MainActor enum _TextInteractions {
    private static var displays: [WeakBox] = []

    private struct WeakBox {
        weak var object: AnyObject?
    }

    static func add(_ object: AnyObject) {
        displays.removeAll { $0.object == nil || $0.object === object }
        displays.append(WeakBox(object: object))
    }

    static func remove(_ object: AnyObject) {
        displays.removeAll { $0.object == nil || $0.object === object }
    }

    /// A text input's text or selection changed (through its input delegate).
    static func inputDidChange(_ input: (any UITextInput)?) {
        for box in displays {
            if let display = box.object as? UITextSelectionDisplayInteraction, input == nil || display.textInput === input {
                display.setNeedsSelectionUpdate()
            } else if let interaction = box.object as? UITextInteraction, input == nil || interaction.textInput === input {
                interaction.updateActivation()
            }
        }
    }

    /// The view a text input's geometry is in: its `textInputView`, an optional requirement that iOS takes to be
    /// the input itself (or the interaction's view) when the input doesn't implement it.
    static func inputView(of input: any UITextInput, default view: UIView) -> UIView {
        if let v = _OptionalRequirement.probe({ input.textInputView }) { return v }
        return input as? UIView ?? view
    }

    /// The first responder changed: editable interactions show or hide their caret.
    static func firstResponderDidChange() {
        guard !displays.isEmpty else { return }
        for box in displays { (box.object as? UITextInteraction)?.updateActivation() }
    }
}

// MARK: - Loupe

/// The loupe: a capsule over the text that shows the text around a point, magnified, as a live copy of the
/// view (a layer portal). It follows the caret while tracking it, else the touch.
@preconcurrency @MainActor open class UITextLoupeSession: NSObject {
    private let container = UIView()
    private let clip = UIView()
    private var portal: _PortalView?
    private weak var interactionView: UIView?
    static let size = CGSize(width: 120, height: 40)
    static let magnification: CGFloat = 1.25

    @discardableResult
    open class func begin(at point: CGPoint, fromSelectionWidgetView selectionWidget: UIView?, in interactionView: UIView) -> Self? {
        guard interactionView.window != nil else { return nil }
        let session = self.init()
        session.start(in: interactionView)
        session.move(to: point, withCaretRect: CGRect(origin: point, size: .zero), trackingCaret: false)
        return session
    }

    public required override init() { super.init() }

    private func start(in view: UIView) {
        guard let window = view.window else { return }
        interactionView = view
        let size = Self.size
        container.bounds = CGRect(origin: .zero, size: size)
        container.isUserInteractionEnabled = false
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOpacity = 0.25
        container.layer.shadowRadius = 8
        container.layer.shadowOffset = CGSize(width: 0, height: 2)
        clip.frame = container.bounds
        clip.layer.cornerRadius = size.height / 2
        clip.clipsToBounds = true
        clip.backgroundColor = view.backgroundColor ?? .systemBackground
        clip.layer.borderWidth = 0.5
        clip.layer.borderColor = UIColor.separator.cgColor
        container.addSubview(clip)
        let portal = _PortalView(source: view)
        clip.addSubview(portal)
        self.portal = portal
        _EditMenuHost.host(in: window).addSubview(container)
        container.alpha = 0
        container.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction]) {
            self.container.alpha = 1
            self.container.transform = .identity
        }
    }

    /// Centers the loupe on the caret (when tracking it) or the point, both in the interaction view's coordinates.
    open func move(to point: CGPoint, withCaretRect caretRect: CGRect, trackingCaret tracksCaret: Bool) {
        guard let view = interactionView, let portal, let host = container.superview else { return }
        let focus = tracksCaret && !caretRect.isNull ? CGPoint(x: caretRect.midX, y: caretRect.midY) : point
        let size = Self.size, m = Self.magnification
        // The loupe sits above the focus, clear of the finger.
        let anchor = view.convert(CGPoint(x: focus.x, y: (tracksCaret ? caretRect.minY : focus.y) - 12), to: host)
        container.center = CGPoint(x: anchor.x, y: anchor.y - size.height / 2)
        portal.bounds = CGRect(origin: .zero, size: view.bounds.size)
        portal.transform = CGAffineTransform(scaleX: m, y: m)
        // The view's own coordinates start at its bounds' origin (a scroll view's offset).
        let local = CGPoint(x: focus.x - view.bounds.minX, y: focus.y - view.bounds.minY)
        portal.center = CGPoint(x: size.width / 2 + (view.bounds.width / 2 - local.x) * m,
                                y: size.height / 2 + (view.bounds.height / 2 - local.y) * m)
    }

    open func invalidate() {
        let container = self.container
        UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction], animations: {
            container.alpha = 0
            container.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        }, completion: { _ in container.removeFromSuperview() })
        portal = nil
    }

    // MARK: @generated stubs begin UITextLoupeSession
    // MARK: @generated stubs end
}
