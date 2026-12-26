import Foundation
import CoreGraphics
import UIKitFoundationShims

/// What a view controller keeps for navigation and editing: its toolbar items, editing state and edit
/// button, and the insets its navigation controller's bars cover. (Content scroll views are kept with the
/// containment state, UIViewController+Containment.swift.)
@MainActor final class _ViewControllerNavigationState {
    var toolbarItems: [UIBarButtonItem]?
    var isEditing = false
    var editButtonItem: UIBarButtonItem?
    /// The insets the navigation controller's bars cover, added to the view's safe area.
    var barSafeAreaInsets = UIEdgeInsets.zero
}

extension UIViewController {
    // MARK: Editing

    func _setEditing(_ editing: Bool, animated: Bool) {
        _navigationState.isEditing = editing
        if let item = _navigationState.editButtonItem { _styleEditButton(item) }
    }

    /// An Edit / Done item that toggles editing, as on iOS.
    var _editButtonItem: UIBarButtonItem {
        if let item = _navigationState.editButtonItem { return item }
        let item = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        item.primaryAction = UIAction { [weak self] _ in
            guard let self else { return }
            self.setEditing(!self.isEditing, animated: true)
        }
        _navigationState.editButtonItem = item
        _styleEditButton(item)
        return item
    }

    private func _styleEditButton(_ item: UIBarButtonItem) {
        item.title = isEditing ? "Done" : "Edit"
        item.style = isEditing ? .prominent : .plain
    }

    // MARK: Toolbar items

    func _setToolbarItems(_ items: [UIBarButtonItem]?, animated: Bool) {
        _navigationState.toolbarItems = items
        navigationController?._toolbarItemsChanged(for: self, animated: animated)
    }

    // MARK: Content scroll views

    /// The scroll view whose top edge the navigation bar follows (its large title collapses as it scrolls,
    /// and its scroll edge appearance shows while it's at the top).
    @preconcurrency @MainActor public func setContentScrollView(_ scrollView: UIScrollView?) {
        setContentScrollView(scrollView, for: [.top, .bottom])
    }

    // MARK: Safe area

    /// Called by a navigation controller with the part of the view its bars cover.
    func _setBarSafeAreaInsets(_ insets: UIEdgeInsets) {
        guard insets != _navigationState.barSafeAreaInsets else { return }
        _navigationState.barSafeAreaInsets = insets
        _extraSafeAreaDidChange()
    }
}

extension UIView {
    /// The safe area, in window coordinates, that this view's safe area insets come from: the window's,
    /// narrowed by the extra insets of the view controllers whose views contain this one.
    func _safeRect(in window: UIWindow) -> CGRect {
        let windowSafe = window.bounds.inset(by: window._safeAreaInsets)
        // Until a view controller adds to a safe area, every view's is the window's.
        guard _ViewControllerContainment.extraSafeAreaInUse else { return windowSafe }
        var v: UIView? = self
        while let current = v, current !== window {
            if let vc = current._viewController, vc._extraSafeAreaInsets != .zero {
                // That controller's view: the safe area it got from above, inset by its extra insets.
                let above = current.superview.map { $0 === window ? windowSafe : $0._safeRect(in: window) } ?? windowSafe
                let frame = current._untransformedRect(in: window)
                let extra = vc._extraSafeAreaInsets
                let insets = UIEdgeInsets(top: max(0, above.minY - frame.minY) + extra.top, left: max(0, above.minX - frame.minX) + extra.left,
                                          bottom: max(0, frame.maxY - above.maxY) + extra.bottom, right: max(0, frame.maxX - above.maxX) + extra.right)
                return frame.inset(by: insets)
            }
            v = current.superview
        }
        return windowSafe
    }

    /// The view's bounds in `window`'s coordinates as if no view had a transform. Safe areas follow layout,
    /// not transforms: a view sliding by its transform in a navigation transition keeps its insets, as on iOS.
    func _untransformedRect(in window: UIWindow) -> CGRect {
        var rect = bounds
        var v: UIView = self
        while v !== window, let parent = v.superview {
            let frame = v._alUntransformedFrame
            rect = rect.offsetBy(dx: frame.minX - v.bounds.minX, dy: frame.minY - v.bounds.minY)
            v = parent
        }
        return v === window ? rect : convert(bounds, to: window)
    }
}
