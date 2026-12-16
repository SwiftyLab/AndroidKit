import Foundation
import CoreGraphics
import UIKitFoundationShims

// The focus defaults of views and view controllers, which their class bodies forward to (UIView.swift,
// UIViewController.swift), and the storage for the values apps set.

extension UIResponder {
    /// A focus value set on the responder; nil until one is set.
    func _focusValue<T>(_ key: String) -> T? { _axStorage?.values["focus." + key] as? T }

    func _setFocusValue(_ key: String, _ value: Any?) {
        let storage = _axStorage ?? _AccessibilityStorage()
        _axStorage = storage
        storage.values["focus." + key] = value
    }
}

/// A focus effect set on a view, nil included (which turns the halo off).
private struct _FocusEffectSetting { var effect: UIFocusEffect? }

extension UIView {
    /// As on iPad: text fields and editable text views can be focused, and so can the cells of lists that
    /// allow focus (and whose delegates don't refuse a row). Other views opt in by overriding
    /// `canBecomeFocused`.
    var _focusDefaultCanBecomeFocused: Bool {
        switch self {
        case let field as UITextField: return field.isEnabled
        case let text as UITextView: return text.isEditable
        case let cell as UITableViewCell:
            guard let table = cell._focusList as? UITableView, table.allowsFocus || table.allowsFocusDuringEditing && table.isEditing,
                  let ip = table.indexPath(for: cell) else { return false }
            return table._delegate.flatMap { d in _OptionalRequirement.probe { d.tableView(table, canFocusRowAt: ip) } } ?? true
        case let cell as UICollectionViewCell:
            guard let grid = cell._focusList as? UICollectionView, grid.allowsFocus || grid.allowsFocusDuringEditing && grid.isEditing,
                  let ip = grid.indexPath(for: cell) else { return false }
            return grid._delegate.flatMap { d in _OptionalRequirement.probe { d.collectionView(grid, canFocusItemAt: ip) } } ?? true
        default:
            return false
        }
    }

    /// The system's effect (a halo along the bounds) until one is set; setting nil turns it off.
    var _focusEffectValue: UIFocusEffect? {
        get { (_focusValue("effect") as _FocusEffectSetting?).map(\.effect) ?? UIView._systemFocusEffect }
        set { _setFocusValue("effect", _FocusEffectSetting(effect: newValue)) }
    }
    static let _systemFocusEffect = UIFocusEffect()

    var _focusGroupIdentifierValue: String? {
        get { _focusValue("group") }
        set { _setFocusValue("group", newValue) }
    }

    var _focusGroupPriorityValue: UIFocusGroupPriority {
        get { _focusValue("priority") ?? .ignored }
        set { _setFocusValue("priority", newValue) }
    }

    /// A view controller's root view belongs to the view controller; other views to their superview.
    var _focusParentEnvironment: (any UIFocusEnvironment)? {
        if let controller = next as? UIViewController, controller.viewIfLoaded === self { return controller }
        return superview
    }

    /// The focusable views inside the view whose frames meet `rect` (in the view's coordinates).
    func _focusItems(in rect: CGRect) -> [any UIFocusItem] {
        _FocusEngine.candidates(in: self).compactMap { object -> (any UIFocusItem)? in
            guard let view = object as? UIView, view !== self, view.convert(view.bounds, to: self).intersects(rect) else { return nil }
            return view
        }
    }

    /// The table or collection view a cell is in.
    var _focusList: UIScrollView? {
        var view = superview
        while let v = view {
            if v is UITableView || v is UICollectionView { return v as? UIScrollView }
            view = v.superview
        }
        return nil
    }
}

extension UIViewController {
    var _focusGroupIdentifierValue: String? {
        get { _focusValue("group") }
        set { _setFocusValue("group", newValue) }
    }

    var _restoresFocusValue: Bool {
        get { _focusValue("restores") ?? true }
        set { _setFocusValue("restores", newValue) }
    }

    /// The view the view controller's view is in, else its parent or presenter.
    var _focusParentEnvironment: (any UIFocusEnvironment)? {
        if let superview = viewIfLoaded?.superview { return superview }
        return parent ?? presentingViewController
    }

    /// Containers prefer the child on screen; other view controllers their view.
    var _focusDefaultPreferredEnvironments: [any UIFocusEnvironment] {
        if let nav = self as? UINavigationController, let top = nav.topViewController { return [top] }
        if let tabs = self as? UITabBarController, let selected = tabs.selectedViewController { return [selected] }
        return viewIfLoaded.map { [$0] } ?? []
    }
}
