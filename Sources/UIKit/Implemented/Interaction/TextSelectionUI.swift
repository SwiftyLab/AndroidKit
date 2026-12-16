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

// Text selection on touch screens, as on iOS: the selection's two grab handles (a bar with a round knob at
// each end), dragging them to change the selection, and the edit menu (Cut, Copy, Paste, Select, Select All)
// over the selection or caret. Text fields and text views show it while they edit; their touches decide
// when the menu shows (double tap, long press, a tap on the caret).

/// A text control that shows selection handles and the edit menu.
@MainActor protocol _TextSelectionHost: UIView {
    var _editor: _TextEditor { get }
    /// The delegate's edit menu for a range, or nil for the suggested one.
    func _delegateEditMenu(for range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu?
    func _editMenuWillPresent(_ animator: any UIEditMenuInteractionAnimating)
    func _editMenuWillDismiss(_ animator: any UIEditMenuInteractionAnimating)
}

extension UITextField: _TextSelectionHost {
    func _delegateEditMenu(for range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let delegate else { return nil }
        return delegate.textField(self, editMenuForCharactersInRanges: [NSValue(range: range)], suggestedActions: suggestedActions)
            ?? delegate.textField(self, editMenuForCharactersIn: range, suggestedActions: suggestedActions)
    }
    func _editMenuWillPresent(_ animator: any UIEditMenuInteractionAnimating) { delegate?.textField(self, willPresentEditMenuWith: animator) }
    func _editMenuWillDismiss(_ animator: any UIEditMenuInteractionAnimating) { delegate?.textField(self, willDismissEditMenuWith: animator) }
}

extension UITextView: _TextSelectionHost {
    func _delegateEditMenu(for range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let delegate = delegate as? any UITextViewDelegate else { return nil }
        return delegate.textView(self, editMenuForTextInRanges: [NSValue(range: range)], suggestedActions: suggestedActions)
            ?? delegate.textView(self, editMenuForTextIn: range, suggestedActions: suggestedActions)
    }
    func _editMenuWillPresent(_ animator: any UIEditMenuInteractionAnimating) { (delegate as? any UITextViewDelegate)?.textView(self, willPresentEditMenuWith: animator) }
    func _editMenuWillDismiss(_ animator: any UIEditMenuInteractionAnimating) { (delegate as? any UITextViewDelegate)?.textView(self, willDismissEditMenuWith: animator) }
}

/// One of the selection's grab handles: a 2 pt bar the height of the line, with a 10 pt knob above the
/// start or below the end, in the tint color.
final class _SelectionHandleView: UIView {
    static let knob: CGFloat = 10
    let isStart: Bool
    var color: UIColor = .systemBlue { didSet { setNeedsDisplay() } }

    init(isStart: Bool) {
        self.isStart = isStart
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    /// Places the handle along a caret rect (in the superview's coordinates).
    func place(along caret: CGRect) {
        let k = Self.knob
        frame = CGRect(x: caret.midX - k / 2, y: isStart ? caret.minY - k : caret.minY, width: k, height: caret.height + k)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let k = Self.knob, b = bounds
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: b.midX - 1, y: isStart ? k / 2 : 0, width: 2, height: b.height - k / 2))
        ctx.fillEllipse(in: CGRect(x: 0, y: isStart ? 0 : b.height - k, width: k, height: k))
    }
}

/// Takes the touches that start on a selection handle (the edit menu host routes them here) and moves that
/// end of the selection.
final class _SelectionDragView: UIView {
    weak var selection: _TextSelectionUI?
    var pending: _SelectionHandleView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let handle = pending else { return }
        selection?.beginDrag(handle, at: t.location(in: nil))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        selection?.drag(to: t.location(in: nil))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { selection?.endDrag() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { selection?.endDrag() }
}

@MainActor final class _TextSelectionUI {
    /// The editing text control's selection UI (one control edits at a time).
    static var active: _TextSelectionUI?

    private(set) weak var host: (any _TextSelectionHost)?
    let startHandle = _SelectionHandleView(isStart: true)
    let endHandle = _SelectionHandleView(isStart: false)
    private let dragView = _SelectionDragView()
    private var dragging: _SelectionHandleView?
    private var grabOffset = CGPoint.zero
    /// The magnifier over the moving end while a handle is dragged.
    private var loupe: UITextLoupeSession?
    private(set) var menu: _EditMenuView?
    /// The selection the visible menu is for; when the selection changes otherwise, the menu closes.
    private var menuSelection: NSRange?

    private var keyboardObserver: NSObjectProtocol?

    init(host: any _TextSelectionHost) {
        self.host = host
        dragView.selection = self
        dragView.backgroundColor = .clear
        keyboardObserver = NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidChangeFrameNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.keyboardDidChange() }
        }
    }

    // MARK: Following the editor

    /// The editor's selection or caret changed, or editing began or ended.
    static func editorDidUpdate(_ editor: _TextEditor) {
        guard let host = editor.host as? any _TextSelectionHost else { return }
        guard editor.showsCaret, host.window != nil else {
            if let active, active.host === host { active.tearDown() }
            return
        }
        ui(for: host).update()
    }

    static func ui(for host: any _TextSelectionHost) -> _TextSelectionUI {
        if let active, active.host === host { return active }
        active?.tearDown()
        let ui = _TextSelectionUI(host: host)
        active = ui
        return ui
    }

    func tearDown() {
        if let keyboardObserver { NotificationCenter.default.removeObserver(keyboardObserver) }
        keyboardObserver = nil
        startHandle.removeFromSuperview()
        endHandle.removeFromSuperview()
        dragView.removeFromSuperview()
        loupe?.invalidate()
        loupe = nil
        menu?.dismiss(animated: false)
        menu = nil
        if Self.active === self { Self.active = nil }
    }

    /// The view the editor's geometry is in.
    private var canvas: UIView? { host?._editor.caretView.superview }

    func update() {
        guard let host, let canvas else { return }
        let editor = host._editor
        let selection = editor.selection
        if let menuSelection, menuSelection != selection, dragging == nil {
            menu?.dismiss(animated: true)
            self.menuSelection = nil
        }
        guard selection.length > 0, editor.markedRange == nil else {
            startHandle.removeFromSuperview()
            endHandle.removeFromSuperview()
            return
        }
        let tint = host.tintColor ?? .systemBlue
        // The visible part of the canvas, in the host (a text field clips its text to its canvas).
        let visible = canvas.convert(canvas.bounds, to: host).insetBy(dx: -2, dy: -2)
        for (handle, offset) in [(startHandle, selection.location), (endHandle, selection.location + selection.length)] {
            handle.color = tint
            let caret = canvas.convert(editor.caretRect(at: offset), to: host)
            handle.place(along: caret)
            // A knob past the edge of a control that clips goes in the view around it, which shows it whole.
            let cut = host.clipsToBounds && (handle.frame.minY < host.bounds.minY || handle.frame.maxY > host.bounds.maxY)
            let parent = cut ? host.superview ?? host : host
            if handle.superview !== parent { parent.addSubview(handle) } else { parent.bringSubviewToFront(handle) }
            if parent !== host { handle.place(along: host.convert(caret, to: parent)) }
            handle.isHidden = !visible.contains(CGPoint(x: caret.midX, y: caret.midY))
        }
        if let window = host.window { _ = _EditMenuHost.host(in: window) }
    }

    // MARK: Handles

    /// The drag view, when a point (in the edit menu host) is on a visible handle.
    func handleTouchView(at point: CGPoint, in overlay: UIView) -> UIView? {
        guard let host, host.window === overlay.window else { return nil }
        var best: (_SelectionHandleView, CGFloat)?
        for handle in [startHandle, endHandle] where handle.superview != nil && !handle.isHidden {
            let frame = handle.convert(handle.bounds, to: overlay).insetBy(dx: -14, dy: -10)
            guard frame.contains(point) else { continue }
            let d = hypot(point.x - frame.midX, point.y - frame.midY)
            if best == nil || d < best!.1 { best = (handle, d) }
        }
        guard let handle = best?.0 else { return nil }
        if dragView.superview !== overlay { overlay.insertSubview(dragView, at: 0) }
        dragView.frame = .zero
        dragView.pending = handle
        return dragView
    }

    func beginDrag(_ handle: _SelectionHandleView, at windowPoint: CGPoint) {
        guard let host, let canvas else { return }
        dragging = handle
        menu?.dismiss(animated: true)
        menu = nil
        menuSelection = nil
        let editor = host._editor
        let offset = handle.isStart ? editor.selection.location : editor.selection.location + editor.selection.length
        let caret = editor.caretRect(at: offset)
        let touch = canvas.convert(windowPoint, from: nil)
        grabOffset = CGPoint(x: caret.midX - touch.x, y: caret.midY - touch.y)
        loupe = UITextLoupeSession.begin(at: canvas.convert(CGPoint(x: caret.midX, y: caret.midY), to: host), fromSelectionWidgetView: handle, in: host)
    }

    func drag(to windowPoint: CGPoint) {
        guard let dragging, let host, let canvas else { return }
        let editor = host._editor
        let touch = canvas.convert(windowPoint, from: nil)
        let offset = editor.closestOffset(to: CGPoint(x: touch.x + grabOffset.x, y: touch.y + grabOffset.y))
        let start = editor.selection.location, end = start + editor.selection.length
        let range: NSRange
        if dragging.isStart {
            let s = min(offset, editor.previousCharacter(before: end))
            range = NSRange(location: s, length: end - s)
            editor.anchor = end
        } else {
            let e = max(offset, editor.nextCharacter(after: start))
            range = NSRange(location: start, length: e - start)
            editor.anchor = start
        }
        guard range != editor.selection else { return }
        editor.setSelection(range)
        host._scrollSelectionEndVisible(offset: dragging.isStart ? range.location : range.location + range.length)
        let caret = canvas.convert(editor.caretRect(at: dragging.isStart ? range.location : range.location + range.length), to: host)
        loupe?.move(to: CGPoint(x: caret.midX, y: caret.midY), withCaretRect: caret, trackingCaret: true)
    }

    func endDrag() {
        guard dragging != nil else { return }
        dragging = nil
        loupe?.invalidate()
        loupe = nil
        showMenu()
    }

    // MARK: The edit menu

    /// Shows the edit menu over the selection (or caret).
    func showMenu() {
        guard let host, canvas != nil, let window = host.window else { return }
        let editor = host._editor
        let selection = editor.selection
        let suggested = _TextSpelling.menu(adding: _StandardEditAction.suggestedMenu(for: host), editor: editor)
        let menu = host._delegateEditMenu(for: selection, suggestedActions: suggested.children) ?? suggested
        guard !_EditMenuView.leaves(of: menu).isEmpty else { return }
        let target = menuTarget(in: window)
        let menuView = _EditMenuView(menu: menu, target: target, in: window)
        menuView.responderView = host
        menuView.willDismiss = { [weak self, weak host] in
            let animator = _ContextMenuAnimator(previewViewController: nil)
            host?._editMenuWillDismiss(animator)
            animator.runAnimations(duration: 0.15)
            animator.runCompletions()
            if let self, self.menu != nil, self.menu?.isDismissing == true { self.menu = nil; self.menuSelection = nil }
        }
        self.menu = menuView
        menuSelection = selection
        let animator = _ContextMenuAnimator(previewViewController: nil)
        host._editMenuWillPresent(animator)
        menuView.present()
        animator.runAnimations(duration: 0.15)
        animator.runCompletions()
    }

    /// What the menu points at, in the window: the selection (with room for the start handle's knob), or
    /// the caret.
    private func menuTarget(in window: UIWindow) -> CGRect {
        guard let host, let canvas else { return .zero }
        let editor = host._editor
        let selection = editor.selection
        var target: CGRect
        if selection.length > 0 {
            target = editor.selectionRects(for: selection).reduce(CGRect.null) { $0.union($1) }
            if target.isNull { target = editor.caretRect(at: selection.location) }
        } else {
            target = editor.caretRect(at: selection.location)
        }
        target = canvas.convert(target, to: host).intersection(host.bounds.insetBy(dx: 0, dy: -4))
        if target.isNull { target = host.bounds }
        if selection.length > 0 { target = target.insetBy(dx: 0, dy: -_SelectionHandleView.knob) }
        return host.convert(target, to: window)
    }

    /// The keyboard came or went (and the text scrolled to stay in view): the menu follows the selection.
    private func keyboardDidChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isMenuVisible, let menu = self.menu, let window = self.host?.window else { return }
                menu.move(to: self.menuTarget(in: window))
            }
        }
    }

    var isMenuVisible: Bool { menu.map { !$0.isDismissing } ?? false }

    /// A tap on the caret: shows the menu, or hides it if it's showing.
    func toggleMenu(menuWasJustClosed: Bool) {
        if isMenuVisible {
            menu?.dismiss(animated: true)
        } else if !menuWasJustClosed {
            showMenu()
        }
    }
}

extension _TextSelectionHost {
    /// Keeps a dragged selection end in view in a scrolling text view.
    func _scrollSelectionEndVisible(offset: Int) {
        guard let scroll = self as? UIScrollView, let canvas = _editor.caretView.superview else { return }
        let caret = canvas.convert(_editor.caretRect(at: offset), to: scroll)
        scroll.scrollRectToVisible(caret.insetBy(dx: 0, dy: -8), animated: false)
    }

    /// Shows the edit menu for the current selection (after a long press, double tap or Select).
    func _showEditMenu() {
        guard _editor.showsCaret else { return }
        _TextSelectionUI.ui(for: self).update()
        _TextSelectionUI.active?.showMenu()
    }
}

extension _TextSelectionUI {
    /// A text field's press and hold: selects the word there and shows the edit menu on lifting.
    static func longPress(for field: UITextField) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer { [weak field] recognizer in
            guard let field, field.isEnabled else { return }
            let editor = field._editor
            switch recognizer.state {
            case .began:
                if !field.isFirstResponder, !field.becomeFirstResponder() { return }
                let offset = editor.closestOffset(to: recognizer.location(in: field._canvas))
                editor.anchor = nil
                editor.setSelection(field.isSecureTextEntry ? NSRange(location: offset, length: 0) : editor.wordRange(at: offset))
            case .ended:
                field._showEditMenu()
            default:
                break
            }
        }
        recognizer.minimumPressDuration = 0.5
        return recognizer
    }
}
