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

// Text drag and drop: UITextView and UITextField carry a drag interaction that lifts the selected text (a
// press on the selection) and a drop interaction that inserts dropped strings where the finger is, with
// a drop cursor following it. A drag inside an editable view moves the text; anywhere else it copies (a
// drop delegate can propose a move, which then takes the text out of an editable source).

// MARK: - UITextView / UITextField (their drag and drop members are in the classes)

extension UIView {
    /// Adds a text view's or field's drag and drop interactions (called from their initialisers).
    func _installTextDragAndDrop() {
        guard let input = self as? (any UIView & UITextInput) else { return }
        let source = _TextDragSource(view: input)
        let drag = UIDragInteraction(delegate: source)
        drag._retainedDelegate = source
        drag._liftDelayOverride = 0.3
        source.interaction = drag
        addInteraction(drag)
        let target = _TextDropTarget(view: input)
        let drop = UIDropInteraction(delegate: target)
        drop._retainedDelegate = target
        target.interaction = drop
        addInteraction(drop)
    }

    var _textDragSource: _TextDragSource? {
        for case let i as UIDragInteraction in interactions { if let s = i._retainedDelegate as? _TextDragSource { return s } }
        return nil
    }

    var _textDropTarget: _TextDropTarget? {
        for case let i as UIDropInteraction in interactions { if let t = i._retainedDelegate as? _TextDropTarget { return t } }
        return nil
    }

    /// Whether the text can change: a text view's `isEditable`, an enabled text field.
    var _textIsEditable: Bool {
        if let v = self as? UITextView { return v.isEditable }
        if let f = self as? UITextField { return f.isEnabled }
        return false
    }
}

// MARK: - Requests

final class _TextDragRequest: NSObject, UITextDragRequest {
    let dragRange: UITextRange
    let dragSession: any UIDragSession
    let existingItems: [UIDragItem]
    let isSelected: Bool
    let suggestedItems: [UIDragItem]

    init(dragRange: UITextRange, dragSession: any UIDragSession, existingItems: [UIDragItem], isSelected: Bool, suggestedItems: [UIDragItem]) {
        self.dragRange = dragRange
        self.dragSession = dragSession
        self.existingItems = existingItems
        self.isSelected = isSelected
        self.suggestedItems = suggestedItems
        super.init()
    }
}

final class _TextDropRequest: NSObject, UITextDropRequest {
    let dropPosition: UITextPosition
    let dropSession: any UIDropSession
    let isSameView: Bool
    let suggestedProposal: UITextDropProposal

    init(dropPosition: UITextPosition, dropSession: any UIDropSession, isSameView: Bool, suggestedProposal: UITextDropProposal) {
        self.dropPosition = dropPosition
        self.dropSession = dropSession
        self.isSameView = isSameView
        self.suggestedProposal = suggestedProposal
        super.init()
    }
}

// MARK: - Drag source

/// A text view's drag interaction delegate: a press on the selection lifts its text.
final class _TextDragSource: NSObject, UIDragInteractionDelegate {
    weak var view: (any UIView & UITextInput)?
    weak var interaction: UIDragInteraction?
    weak var delegate: (any UITextDragDelegate)?
    var options: UITextDragOptions = []
    /// The range being dragged, while a session runs.
    var range: NSRange?
    var isActive = false

    init(view: any UIView & UITextInput) {
        self.view = view
        super.init()
    }

    private var draggable: (any UIView & UITextDraggable)? { view as? (any UIView & UITextDraggable) }

    /// The selected range, when the point is on it.
    private func selection(at point: CGPoint) -> UITextRange? {
        guard let v = view, let range = v.selectedTextRange, !range.isEmpty else { return nil }
        let hit = v.selectionRects(for: range).contains { $0.rect.insetBy(dx: -4, dy: -4).contains(point) }
        return hit ? range : nil
    }

    static func nsRange(_ range: UITextRange, in v: any UITextInput) -> NSRange {
        let start = v.offset(from: v.beginningOfDocument, to: range.start)
        return NSRange(location: start, length: v.offset(from: range.start, to: range.end))
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        // A password stays in its field: dragging it would hand it over as plain text.
        guard let v = view, (v as? any UITextInputTraits)?.isSecureTextEntry != true,
              let range = selection(at: session.location(in: v)), let text = v.text(in: range), !text.isEmpty else { return [] }
        let item = UIDragItem(itemProvider: NSItemProvider(object: text as NSString))
        var items = [item]
        if let d = delegate, let d2 = draggable {
            let request = _TextDragRequest(dragRange: range, dragSession: session, existingItems: [], isSelected: true, suggestedItems: items)
            items = _OptionalRequirement.probe { d.textDraggableView(d2, itemsForDrag: request) } ?? items
        }
        if !items.isEmpty { self.range = Self.nsRange(range, in: v) }
        return items
    }

    /// The selected text alone, where it is in the view: not the text around it, the selection's tint or the
    /// caret, as lifting the view itself would show.
    func defaultPreview() -> UITargetedDragPreview? {
        guard let v = view, let host = v as? any _TextSelectionHost, let range = v.selectedTextRange, !range.isEmpty else { return nil }
        let rects = v.selectionRects(for: range).map(\.rect).filter { !$0.isEmpty }
        guard !rects.isEmpty else { return nil }
        let bounds = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
        let selected = Self.nsRange(range, in: v), editor = host._editor
        func offset(_ point: CGPoint) -> Int { v.closestPosition(to: point).map { v.offset(from: v.beginningOfDocument, to: $0) } ?? selected.location }
        var defaults: [NSAttributedString.Key: Any] = [:]
        if let field = v as? UITextField { defaults = [.font: field.font ?? .systemFont(ofSize: 17), .foregroundColor: field.textColor ?? UIColor.label] }
        let image = UIGraphicsImageRenderer(size: bounds.size).image { _ in
            for (i, r) in rects.enumerated() {
                let start = i == 0 ? selected.location : max(selected.location, offset(CGPoint(x: r.minX + 0.5, y: r.midY)))
                let end = i == rects.count - 1 ? NSMaxRange(selected) : min(NSMaxRange(selected), offset(CGPoint(x: r.maxX - 0.5, y: r.midY)))
                guard end > start, end <= editor.length else { continue }
                let line = NSMutableAttributedString(attributedString: editor.storage.attributedSubstring(from: NSRange(location: start, length: end - start)))
                let all = NSRange(location: 0, length: line.length)
                // The line is placed by its rect, so its paragraph's alignment and indents don't apply again.
                line.removeAttribute(.paragraphStyle, range: all)
                line.enumerateAttributes(in: all, options: []) { attributes, range, _ in
                    for (key, value) in defaults where attributes[key] == nil { line.addAttribute(key, value: value, range: range) }
                }
                while line.string.hasSuffix("\n") { line.deleteCharacters(in: NSRange(location: line.length - 1, length: 1)) }
                line.draw(at: CGPoint(x: r.minX - bounds.minX, y: r.minY - bounds.minY))
            }
        }
        let lifted = UIImageView(image: image)
        lifted.frame = CGRect(origin: .zero, size: bounds.size)
        let parameters = UIDragPreviewParameters()
        let path = UIBezierPath()
        for r in rects { path.append(UIBezierPath(roundedRect: r.offsetBy(dx: -bounds.minX, dy: -bounds.minY), cornerRadius: 4)) }
        parameters.visiblePath = path
        return UITargetedDragPreview(view: lifted, parameters: parameters, target: UIDragPreviewTarget(container: v, center: CGPoint(x: bounds.midX, y: bounds.midY)))
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession) -> UITargetedDragPreview? {
        if let d = delegate, let d2 = draggable, let preview = d.textDraggableView(d2, dragPreviewForLiftingItem: item, session: session) { return preview }
        return defaultPreview()
    }

    func dragInteraction(_ interaction: UIDragInteraction, willAnimateLiftWith animator: any UIDragAnimating, session: any UIDragSession) {
        if let d = delegate, let d2 = draggable { d.textDraggableView(d2, willAnimateLiftWith: animator, session: session) }
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
        isActive = true
        if let d = delegate, let d2 = draggable { d.textDraggableView(d2, dragSessionWillBegin: session) }
    }

    /// Moving text out of a view needs it to be editable.
    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: any UIDragSession) -> Bool {
        view?._textIsEditable ?? false
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForCancelling item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        defaultPreview
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation) {
        isActive = false
        // A move into another view takes the text out of this one (a move inside this view already has).
        if operation == .move, let v = view, let r = range, !_TextDropTarget.movedWithinSource,
           let start = v.position(from: v.beginningOfDocument, offset: r.location),
           let end = v.position(from: start, offset: r.length), let textRange = v.textRange(from: start, to: end) {
            v.replace(textRange, withText: "")
        }
        _TextDropTarget.movedWithinSource = false
        range = nil
        if let d = delegate, let d2 = draggable { d.textDraggableView(d2, dragSessionDidEnd: session, with: operation) }
    }
}

// MARK: - Drop target

/// A text view's drop interaction delegate: strings drop at the finger, where a drop cursor shows.
final class _TextDropTarget: NSObject, UIDropInteractionDelegate {
    weak var view: (any UIView & UITextInput)?
    weak var interaction: UIDropInteraction?
    weak var delegate: (any UITextDropDelegate)?
    var isActive = false
    private var cursor: UIView?
    private var proposal: UITextDropProposal?
    private var position: UITextPosition?
    /// Set when a drop moved text within its own view, so the source doesn't delete it again.
    static var movedWithinSource = false

    init(view: any UIView & UITextInput) {
        self.view = view
        super.init()
    }

    private var droppable: (any UIView & UITextDroppable)? { view as? (any UIView & UITextDroppable) }

    private func source(of session: any UIDropSession) -> _TextDragSource? {
        guard let local = session.localDragSession, let item = local.items.first, let v = item._sourceView else { return nil }
        return v._textDragSource
    }

    private func isSameView(_ session: any UIDropSession) -> Bool {
        guard let v = view, let s = source(of: session) else { return false }
        return s.view === v
    }

    private func editability(_ session: any UIDropSession, position: UITextPosition) -> UITextDropEditability {
        guard let v = view else { return .no }
        if let d = delegate, let d2 = droppable {
            let request = _TextDropRequest(dropPosition: position, dropSession: session, isSameView: isSameView(session),
                                           suggestedProposal: UITextDropProposal(operation: .copy))
            if let answer = _OptionalRequirement.probe({ d.textDroppableView(d2, willBecomeEditableForDrop: request) }) { return answer }
        }
        return v._textIsEditable ? .yes : .no
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        session.canLoadObjects(ofClass: NSString.self)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) {
        isActive = true
        if let d = delegate, let d2 = droppable { d.textDroppableView(d2, dropSessionDidEnter: session) }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        guard let v = view, let position = v.closestPosition(to: session.location(in: v)) else { return UIDropProposal(operation: .cancel) }
        self.position = position
        guard editability(session, position: position) != .no else {
            hideCursor()
            return UIDropProposal(operation: .forbidden)
        }
        let same = isSameView(session)
        // A drop back onto the dragged text itself does nothing.
        if same, let r = source(of: session)?.range {
            let offset = v.offset(from: v.beginningOfDocument, to: position)
            if offset > r.location && offset < r.location + r.length {
                hideCursor()
                return UIDropProposal(operation: .cancel)
            }
        }
        let suggested = UITextDropProposal(operation: same && v._textIsEditable ? .move : .copy)
        var proposal = suggested
        if let d = delegate, let d2 = droppable {
            let request = _TextDropRequest(dropPosition: position, dropSession: session, isSameView: same, suggestedProposal: suggested)
            proposal = _OptionalRequirement.probe { d.textDroppableView(d2, proposalForDrop: request) } ?? suggested
            d.textDroppableView(d2, dropSessionDidUpdate: session)
        }
        self.proposal = proposal
        if proposal.dropAction == .insert { showCursor(at: position) } else { hideCursor() }
        return proposal
    }

    private func showCursor(at position: UITextPosition) {
        guard let v = view else { return }
        var rect = v.caretRect(for: position)
        rect.size.width = max(rect.width, 2)
        let c = cursor ?? {
            let c = UIView()
            c.isUserInteractionEnabled = false
            c.layer.cornerRadius = 1
            v.addSubview(c)
            cursor = c
            return c
        }()
        c.backgroundColor = v.tintColor
        c.frame = rect
        c.isHidden = false
        v.bringSubviewToFront(c)
    }

    private func hideCursor() { cursor?.isHidden = true }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: any UIDropSession) {
        hideCursor()
        if let d = delegate, let d2 = droppable { d.textDroppableView(d2, dropSessionDidExit: session) }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: any UIDropSession) {
        isActive = false
        cursor?.removeFromSuperview()
        cursor = nil
        if let d = delegate, let d2 = droppable { d.textDroppableView(d2, dropSessionDidEnd: session) }
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        guard let v = view, let position else { return }
        let proposal = self.proposal ?? UITextDropProposal(operation: .copy)
        let same = isSameView(session)
        if let d = delegate, let d2 = droppable {
            let request = _TextDropRequest(dropPosition: position, dropSession: session, isSameView: same, suggestedProposal: proposal)
            d.textDroppableView(d2, willPerformDrop: request)
        }
        guard proposal.dropPerformer == .view else { return }
        // The delegate may allow a drop on text that isn't editable: for good (`.yes`) or just for this one.
        let textView = v as? UITextView
        if let textView, !textView.isEditable, editability(session, position: position) == .yes { textView.isEditable = true }
        // The range the text goes into, by the proposal's action.
        var target: NSRange
        let offset = v.offset(from: v.beginningOfDocument, to: position)
        switch proposal.dropAction {
        case .insert: target = NSRange(location: offset, length: 0)
        case .replaceSelection: target = v.selectedTextRange.map { _TextDragSource.nsRange($0, in: v) } ?? NSRange(location: offset, length: 0)
        case .replaceAll: target = NSRange(location: 0, length: v.offset(from: v.beginningOfDocument, to: v.endOfDocument))
        }
        // A move inside the view takes the text out of its old place too (the source leaves that to the drop).
        let moved = same && proposal.operation == .move ? source(of: session)?.range : nil
        if moved != nil { _TextDropTarget.movedWithinSource = true }
        _ = session.loadObjects(ofClass: NSString.self) { [weak self] objects in
            guard let self, let v = self.view else { return }
            let text = objects.compactMap { ($0 as? NSString).map { String(describing: $0) } }.joined()
            guard !objects.isEmpty else { return }
            textView?._acceptsDrop = true
            defer { textView?._acceptsDrop = false }
            var old = moved.flatMap { $0.length > 0 ? $0 : nil }
            if let range = old, target.length > 0, NSIntersectionRange(target, range).length > 0 {
                // The text replaced includes (some of) the text moved: both go at once.
                target = NSUnionRange(target, range)
                old = nil
            }
            // The text goes in before it leaves its old place, so it isn't lost if the delegate refuses it.
            guard self.replace(target, with: text, in: v) else { return }
            let length = (text as NSString).length
            if var range = old {
                let isAfter = range.location >= NSMaxRange(target)
                if isAfter { range.location += length - target.length }
                if self.replace(range, with: "", in: v), !isAfter { target.location -= range.length }
            }
            if let s = v.position(from: v.beginningOfDocument, offset: target.location), let e = v.position(from: s, offset: length) {
                v.selectedTextRange = v.textRange(from: s, to: e)
            }
        }
    }

    /// Replaces text as typing does; false if the range has gone or the text's delegate refused.
    private func replace(_ range: NSRange, with text: String, in v: any UIView & UITextInput) -> Bool {
        guard let start = v.position(from: v.beginningOfDocument, offset: range.location),
              let end = v.position(from: start, offset: range.length), let textRange = v.textRange(from: start, to: end) else { return false }
        let expected = v.text(in: textRange)
        let before = v.offset(from: v.beginningOfDocument, to: v.endOfDocument)
        v.replace(textRange, withText: text)
        let after = v.offset(from: v.beginningOfDocument, to: v.endOfDocument)
        return expected == text || after != before || v.position(from: start, offset: range.length)
            .flatMap { v.textRange(from: start, to: $0) }.flatMap { v.text(in: $0) } != expected
    }

    func dropInteraction(_ interaction: UIDropInteraction, previewForDropping item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview) -> UITargetedDragPreview? {
        if let d = delegate, let d2 = droppable, let preview = d.textDroppableView(d2, previewForDroppingAllItemsWithDefault: defaultPreview) { return preview }
        // The text lands at the drop cursor.
        guard let v = view, let position else { return nil }
        let caret = v.caretRect(for: position)
        return defaultPreview.retargetedPreview(with: UIDragPreviewTarget(container: v, center: CGPoint(x: caret.maxX, y: caret.midY),
                                                                          transform: CGAffineTransform(scaleX: 0.5, y: 0.5)))
    }
}

// MARK: - UITextDropProposal

/// A text drop's proposal: the operation, and how the text goes in.
@preconcurrency @MainActor open class UITextDropProposal: UIDropProposal {
    open var dropAction: UITextDropProposal.Action = .insert
    open var dropPerformer: UITextDropProposal.Performer = .view
    open var dropProgressMode: UITextDropProposal.ProgressMode = .system
    open var useFastSameViewOperations = false

    // MARK: @generated stubs begin UITextDropProposal
    // MARK: @generated stubs end
}

// MARK: - UITextCursorDropPositionAnimator

/// Moves a custom text cursor view to drop positions, animating as iOS does.
@preconcurrency @MainActor open class UITextCursorDropPositionAnimator: NSObject {
    private weak var _cursorView: (any UIView & UITextCursorView)?
    private weak var _textInput: (any UIView & UITextInput)?

    public init!(textCursorView cursorView: (any UIView & UITextCursorView)!, textInput: (any UIView & UITextInput)!) {
        _cursorView = cursorView
        _textInput = textInput
        super.init()
    }

    public override init() { super.init() }

    open var cursorView: (any UIView & UITextCursorView)! { _cursorView }
    open var textInput: (any UIView & UITextInput)! { _textInput }

    open func setCursorVisible(_ visible: Bool, animated: Bool) {
        guard let c = _cursorView else { return }
        let change = { c.alpha = visible ? 1 : 0 }
        if animated { UIView.animate(withDuration: 0.2, animations: change) } else { change() }
        if visible { c.resetBlinkAnimation() }
    }

    open func placeCursor(at position: UITextPosition!, animated: Bool) {
        guard let c = _cursorView, let input = _textInput, let position else { return }
        var rect = input.caretRect(for: position)
        if let parent = c.superview, parent !== input { rect = parent.convert(rect, from: input) }
        let change = { c.frame = rect }
        if animated {
            UIView.animate(withDuration: 0.15, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: change)
        } else {
            change()
        }
    }

    open func animate(alongsideChanges animation: (() -> Void)?, completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState], animations: { animation?() }, completion: { _ in completion?() })
    }

    // MARK: @generated stubs begin UITextCursorDropPositionAnimator
    // MARK: @generated stubs end
}

// MARK: - UITextDragPreviewRenderer

/// Draws a text range of a TextKit 1 layout manager as a drag preview image, with the rects of its first,
/// middle and last lines.
@preconcurrency @MainActor open class UITextDragPreviewRenderer: NSObject {
    private let _layoutManager: NSLayoutManager
    private let _range: NSRange
    private let _unify: Bool
    private var _rects: (first: CGRect, body: CGRect, last: CGRect)?

    public convenience init(layoutManager: NSLayoutManager, range: NSRange) {
        self.init(layoutManager: layoutManager, range: range, unifyRects: true)
    }

    public init(layoutManager: NSLayoutManager, range: NSRange, unifyRects: Bool) {
        _layoutManager = layoutManager
        _range = range
        _unify = unifyRects
        super.init()
    }

    public override init() {
        _layoutManager = NSLayoutManager()
        _range = NSRange(location: 0, length: 0)
        _unify = true
        super.init()
    }

    open var layoutManager: NSLayoutManager { _layoutManager }
    open var firstLineRect: CGRect { _lineRects().first }
    open var bodyRect: CGRect { _lineRects().body }
    open var lastLineRect: CGRect { _lineRects().last }

    /// The range's line rects in its text container, from the layout manager.
    private func _lineRects() -> (first: CGRect, body: CGRect, last: CGRect) {
        if let r = _rects { return r }
        var lines: [CGRect] = []
        if let container = _layoutManager.textContainers.first, _range.length > 0 {
            let glyphs = _layoutManager.glyphRange(forCharacterRange: _range, actualCharacterRange: nil)
            _layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                                   in: container) { rect, _ in lines.append(rect) }
        }
        var first = lines.first ?? .zero
        var last = lines.count > 1 ? lines[lines.count - 1] : .zero
        var body = lines.count > 2 ? lines[1..<(lines.count - 1)].reduce(lines[1]) { $0.union($1) } : .zero
        if _unify { adjust(firstLineRect: &first, bodyRect: &body, lastLineRect: &last, textOrigin: .zero) }
        let r = (first, body, last)
        _rects = r
        return r
    }

    /// Lines the rects up: the body spans the first and last lines' widths, and the first line runs to its
    /// right edge, the last from its left. Subclasses adjust them further.
    open func adjust(firstLineRect: UnsafeMutablePointer<CGRect>, bodyRect: UnsafeMutablePointer<CGRect>,
                     lastLineRect: UnsafeMutablePointer<CGRect>, textOrigin origin: CGPoint) {
        var first = firstLineRect.pointee, body = bodyRect.pointee, last = lastLineRect.pointee
        guard !last.isEmpty else { return }
        let minX = [first, body, last].filter { !$0.isEmpty }.map(\.minX).min() ?? first.minX
        let maxX = [first, body, last].filter { !$0.isEmpty }.map(\.maxX).max() ?? first.maxX
        first.size.width = maxX - first.minX
        last.size.width = last.maxX - minX
        last.origin.x = minX
        if !body.isEmpty {
            body.origin.x = minX
            body.size.width = maxX - minX
        }
        firstLineRect.pointee = first.offsetBy(dx: origin.x, dy: origin.y)
        bodyRect.pointee = body.isEmpty ? body : body.offsetBy(dx: origin.x, dy: origin.y)
        lastLineRect.pointee = last.offsetBy(dx: origin.x, dy: origin.y)
    }

    /// The range's glyphs drawn on a clear background.
    open var image: UIImage {
        let r = _lineRects()
        let bounds = [r.first, r.body, r.last].filter { !$0.isEmpty }.reduce(CGRect.null) { $0.union($1) }
        guard !bounds.isNull, bounds.width > 0, bounds.height > 0 else { return UIImage() }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: bounds.size, format: format).image { _ in
            let glyphs = _layoutManager.glyphRange(forCharacterRange: _range, actualCharacterRange: nil)
            _layoutManager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: -bounds.minX, y: -bounds.minY))
        }
    }

    // MARK: @generated stubs begin UITextDragPreviewRenderer
    // MARK: @generated stubs end
}
