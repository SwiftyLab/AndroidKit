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

// MARK: - UICollectionViewTransitionLayout

/// A layout between two others: each element sits `transitionProgress` of the way from where the current
/// layout puts it to where the next one does. Elements only one of the layouts has fade in or out.
/// `startInteractiveTransition(to:completion:)` installs one; a gesture then drives `transitionProgress`.
@preconcurrency @MainActor open class UICollectionViewTransitionLayout: UICollectionViewLayout {
    private var _current: UICollectionViewLayout
    private var _next: UICollectionViewLayout
    private var _values: [String: CGFloat] = [:]
    /// Whether the two layouts have to prepare again (not for a change of progress alone).
    private var _innerInvalid = true
    private var _innerSize = CGSize(width: -1, height: -1)

    open var currentLayout: UICollectionViewLayout { _current }
    open var nextLayout: UICollectionViewLayout { _next }

    /// From 0 (the current layout) to 1 (the next one). Values outside overshoot.
    open var transitionProgress: CGFloat = 0 {
        didSet {
            guard transitionProgress != oldValue else { return }
            _progressChanged = true
            invalidateLayout(with: _makeInvalidationContext())
            _progressChanged = false
        }
    }
    private var _progressChanged = false

    public init(currentLayout: UICollectionViewLayout, nextLayout newLayout: UICollectionViewLayout) {
        _current = currentLayout
        _next = newLayout
        super.init()
    }

    public override init() {
        _current = UICollectionViewLayout()
        _next = UICollectionViewLayout()
        super.init()
    }

    public required init?(coder: NSCoder) {
        _current = UICollectionViewLayout()
        _next = UICollectionViewLayout()
        super.init(coder: coder)
    }

    /// Custom values a subclass interpolates alongside the progress (read back in its own attributes).
    open func updateValue(_ value: CGFloat, forAnimatedKey key: String) { _values[key] = value }
    @discardableResult open func value(forAnimatedKey key: String) -> CGFloat { _values[key] ?? 0 }

    open override func invalidateLayout(with context: UICollectionViewLayoutInvalidationContext) {
        if !_progressChanged { _innerInvalid = true }
        super.invalidateLayout(with: context)
    }

    open override func prepare() {
        super.prepare()
        guard let cv = collectionView else { return }
        _current._collectionView = cv
        _next._collectionView = cv
        guard _innerInvalid || cv.bounds.size != _innerSize else { return }
        _innerInvalid = false
        _innerSize = cv.bounds.size
        _current.prepare()
        _next.prepare()
    }

    private func _mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * transitionProgress }

    open override var collectionViewContentSize: CGSize {
        let a = _current.collectionViewContentSize, b = _next.collectionViewContentSize
        return CGSize(width: _mix(a.width, b.width), height: _mix(a.height, b.height))
    }

    /// One element between its two layouts; nil when neither has it.
    private func _blend(_ from: UICollectionViewLayoutAttributes?, _ to: UICollectionViewLayoutAttributes?) -> UICollectionViewLayoutAttributes? {
        let p = transitionProgress
        switch (from, to) {
        case (nil, nil):
            return nil
        case let (a?, nil):
            let c = a.copy() as! UICollectionViewLayoutAttributes
            c.alpha = a.alpha * max(0, 1 - p)
            return c
        case let (nil, b?):
            let c = b.copy() as! UICollectionViewLayoutAttributes
            c.alpha = b.alpha * min(1, max(0, p))
            return c
        case let (a?, b?):
            let c = a.copy() as! UICollectionViewLayoutAttributes
            c.center = CGPoint(x: _mix(a.center.x, b.center.x), y: _mix(a.center.y, b.center.y))
            c.size = CGSize(width: _mix(a.size.width, b.size.width), height: _mix(a.size.height, b.size.height))
            c.alpha = _mix(a.alpha, b.alpha)
            let t = a.transform, u = b.transform
            c.transform = CGAffineTransform(a: _mix(t.a, u.a), b: _mix(t.b, u.b), c: _mix(t.c, u.c), d: _mix(t.d, u.d),
                                            tx: _mix(t.tx, u.tx), ty: _mix(t.ty, u.ty))
            c.zIndex = p < 0.5 ? a.zIndex : b.zIndex
            c.isHidden = a.isHidden && b.isHidden
            return c
        }
    }

    private struct _Key: Hashable {
        let category: Int
        let kind: String
        let indexPath: IndexPath
    }

    private func _key(_ a: UICollectionViewLayoutAttributes) -> _Key {
        _Key(category: Int(a.representedElementCategory.rawValue), kind: a.representedElementKind ?? "", indexPath: a.indexPath)
    }

    @discardableResult open override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        // An element on screen mid-transition can be anywhere in either layout, so both are asked for all of
        // their content.
        func all(_ layout: UICollectionViewLayout) -> [UICollectionViewLayoutAttributes] {
            let size = layout.collectionViewContentSize
            let area = CGRect(x: -1, y: -1, width: max(size.width, rect.maxX) + 2, height: max(size.height, rect.maxY) + 2)
            return layout.layoutAttributesForElements(in: area) ?? []
        }
        var from: [_Key: UICollectionViewLayoutAttributes] = [:]
        var order: [_Key] = []
        for a in all(_current) { let k = _key(a); if from[k] == nil { order.append(k) }; from[k] = a }
        var to: [_Key: UICollectionViewLayoutAttributes] = [:]
        for a in all(_next) { let k = _key(a); if from[k] == nil && to[k] == nil { order.append(k) }; to[k] = a }
        return order.compactMap { _blend(from[$0], to[$0]) }.filter { $0.frame.intersects(rect) }
    }

    @discardableResult open override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        _blend(_current.layoutAttributesForItem(at: indexPath), _next.layoutAttributesForItem(at: indexPath))
    }

    @discardableResult open override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        _blend(_current.layoutAttributesForSupplementaryView(ofKind: elementKind, at: indexPath),
               _next.layoutAttributesForSupplementaryView(ofKind: elementKind, at: indexPath))
    }

    @discardableResult open override func layoutAttributesForDecorationView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        _blend(_current.layoutAttributesForDecorationView(ofKind: elementKind, at: indexPath),
               _next.layoutAttributesForDecorationView(ofKind: elementKind, at: indexPath))
    }

    // MARK: @generated stubs begin UICollectionViewTransitionLayout
    // MARK: @generated stubs end
}

/// The interactive transition a collection view is in.
@MainActor final class _InteractiveLayoutTransition {
    let layout: UICollectionViewTransitionLayout
    let completion: UICollectionView.LayoutInteractiveTransitionCompletion?
    init(layout: UICollectionViewTransitionLayout, completion: UICollectionView.LayoutInteractiveTransitionCompletion?) {
        self.layout = layout
        self.completion = completion
    }
}

extension UICollectionView {
    /// Installs a transition layout (the delegate's, or a plain one) between the current layout and `layout`.
    func _startInteractiveTransition(to layout: UICollectionViewLayout,
                                     completion: UICollectionView.LayoutInteractiveTransitionCompletion?) -> UICollectionViewTransitionLayout {
        // iOS throws when a transition is already running; here the old one is cancelled on the spot.
        if _interactiveTransition != nil { _endInteractiveTransition(finish: false, animated: false) }
        let old = collectionViewLayout
        let transition: UICollectionViewTransitionLayout
        if let d = _delegate, let t = _OptionalRequirement.probe({ d.collectionView(self, transitionLayoutForOldLayout: old, newLayout: layout) }) {
            transition = t
        } else {
            transition = UICollectionViewTransitionLayout(currentLayout: old, nextLayout: layout)
        }
        layout._collectionView = self
        old.prepareForTransition(to: layout)
        layout.prepareForTransition(from: old)
        _interactiveTransition = _InteractiveLayoutTransition(layout: transition, completion: completion)
        _installLayout(transition)
        return transition
    }

    /// Ends the transition on the next layout (`finish`) or back on the current one; the cells glide to
    /// their final places, then the completion runs with `(completed: finish, finished: true)`.
    func _endInteractiveTransition(finish: Bool, animated: Bool = true) {
        guard let t = _interactiveTransition else { return }
        _interactiveTransition = nil
        layoutIfNeeded()
        let current = t.layout.currentLayout, next = t.layout.nextLayout
        let target = finish ? next : current
        let other = finish ? current : next
        let animation = animated ? _beginUpdateAnimation() : nil
        if let animation {
            for cell in visibleCells {
                guard let ip = indexPath(for: cell) else { continue }
                animation.oldFrames[ip] = cell.frame
                animation.oldSuperviews[ip] = cell.superview
            }
        }
        _installLayout(target)
        if other._collectionView === self { other._collectionView = nil }
        let done: (Bool) -> Void = { _ in
            current.finalizeLayoutTransition()
            next.finalizeLayoutTransition()
            t.completion?(finish, true)
        }
        if let animation {
            animation.completions.append(done)
            _pendingUpdateAnimation = animation
        } else {
            layoutIfNeeded()
            done(true)
        }
    }
}

// MARK: - UICollectionViewUpdateItem

/// One change of a batch update, as the layout's `prepare(forCollectionViewUpdates:)` sees it. A section
/// change has `NSNotFound` for its item.
@preconcurrency @MainActor open class UICollectionViewUpdateItem: NSObject {
    private let _before: IndexPath?
    private let _after: IndexPath?
    private let _action: UICollectionViewUpdateItem.Action

    init(before: IndexPath?, after: IndexPath?, action: UICollectionViewUpdateItem.Action) {
        _before = before
        _after = after
        _action = action
        super.init()
    }

    public override init() {
        _before = nil
        _after = nil
        _action = .none
        super.init()
    }

    open var indexPathBeforeUpdate: IndexPath? { _before }
    open var indexPathAfterUpdate: IndexPath? { _after }
    open var updateAction: UICollectionViewUpdateItem.Action { _action }

    open override var description: String {
        "<UICollectionViewUpdateItem: \(_action) \(_before.map { "\($0)" } ?? "nil") -> \(_after.map { "\($0)" } ?? "nil")>"
    }

    /// An update's items in iOS's order: deletions, insertions, then reloads.
    static func _items(for updates: _ListUpdates) -> [UICollectionViewUpdateItem] {
        var items: [UICollectionViewUpdateItem] = []
        func section(_ s: Int) -> IndexPath { IndexPath(item: NSNotFound, section: s) }
        for s in updates.deletedSections { items.append(.init(before: section(s), after: nil, action: .delete)) }
        for (s, set) in updates.deletedItems.sorted(by: { $0.key < $1.key }) {
            for i in set { items.append(.init(before: IndexPath(item: i, section: s), after: nil, action: .delete)) }
        }
        for s in updates.insertedSections { items.append(.init(before: nil, after: section(s), action: .insert)) }
        for (s, set) in updates.insertedItems.sorted(by: { $0.key < $1.key }) {
            for i in set { items.append(.init(before: nil, after: IndexPath(item: i, section: s), action: .insert)) }
        }
        for s in updates.reloadedSections { items.append(.init(before: section(s), after: section(s), action: .reload)) }
        for ip in updates.reloadedItems.sorted() { items.append(.init(before: ip, after: ip, action: .reload)) }
        return items
    }

    // MARK: @generated stubs begin UICollectionViewUpdateItem
    // MARK: @generated stubs end
}
