import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// iOS's split view controller. In a regular width (a landscape phone of 600 points or more, a tablet) its
/// columns show side by side, or over the secondary, as the display mode says; in a compact width it
/// collapses into one navigation stack: the primary column's navigation controller, with the supplementary
/// and secondary columns' controllers pushed onto it, or the compact column's controller when there is one.
/// Column-style split view controllers (`init(style:)`) wrap each column in a navigation controller, as on
/// iOS; classic ones (`init(nibName:bundle:)`, `viewControllers`) show their controllers as they are and
/// collapse through the delegate and `collapseSecondaryViewController(_:for:)`.
@preconcurrency @MainActor open class UISplitViewController: UIViewController {
    private var _style: UISplitViewController.Style = .unspecified

    public init(style: UISplitViewController.Style) {
        _style = style
        super.init(nibName: nil, bundle: nil)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open var style: UISplitViewController.Style { _style }

    /// What column widths default to: the split view controller picks.
    public class var automaticDimension: CGFloat { -CGFloat(Float.greatestFiniteMagnitude) }

    // MARK: Delegate

    // Held weakly when it's an object, as on iOS (the protocol isn't class-bound here).
    private weak var _delegateObject: AnyObject?
    private var _delegateValue: (any UISplitViewControllerDelegate)?
    open var delegate: (any UISplitViewControllerDelegate)? {
        get { (_delegateObject as? any UISplitViewControllerDelegate) ?? _delegateValue }
        set {
            if let newValue, type(of: newValue) is AnyClass {
                _delegateObject = newValue as AnyObject
                _delegateValue = nil
            } else {
                _delegateObject = nil
                _delegateValue = newValue
            }
        }
    }

    // MARK: Columns

    private var _columns: [UISplitViewController.Column: UIViewController] = [:]
    /// Each column's navigation controller (column style): the one given, or one wrapping the controller given.
    private var _navs: [UISplitViewController.Column: UINavigationController] = [:]
    /// The classic style's controllers: the primary, then the secondary.
    private var _classic: [UIViewController] = []

    private var _isColumnStyle: Bool { _style != .unspecified }

    open func setViewController(_ vc: UIViewController?, for column: UISplitViewController.Column) {
        guard _isColumnStyle else {
            // Classic split view controllers take their columns through `viewControllers`.
            switch column {
            case .primary: if let vc { _setClassic(primary: vc, secondary: _classic.count > 1 ? _classic[1] : nil) }
            case .secondary: if let vc, let primary = _classic.first { _setClassic(primary: primary, secondary: vc) }
            default: break
            }
            return
        }
        if column == .supplementary, _style != .tripleColumn { return }
        _columns[column] = vc
        if column == .compact || column == .inspector {
            _columnsChanged()
            return
        }
        let oldNav = _navs[column]
        if let vc {
            let nav: UINavigationController
            if let given = vc as? UINavigationController {
                nav = given
            } else if let oldNav, oldNav._splitWrapper {
                nav = oldNav
                _replaceStack(of: column, nav: nav, with: [vc])
            } else {
                nav = UINavigationController(rootViewController: vc)
                nav._splitWrapper = true
            }
            if let oldNav, oldNav !== nav { _detach(oldNav) }
            _navs[column] = nav
        } else {
            if let oldNav { _detach(oldNav) }
            _navs[column] = nil
        }
        _columnsChanged()
    }

    @discardableResult open func viewController(for column: UISplitViewController.Column) -> UIViewController? {
        if !_isColumnStyle {
            switch column {
            case .primary: return _classic.first
            case .secondary: return _classic.count > 1 ? _classic[1] : nil
            default: return nil
            }
        }
        return _columns[column]
    }

    /// Classic: the primary and secondary controllers (just the primary while collapsed). Column style: the
    /// columns' navigation controllers.
    open var viewControllers: [UIViewController] {
        get {
            if !_isColumnStyle { return _isCollapsed ? Array(_classic.prefix(1)) : _classic }
            let order: [UISplitViewController.Column] = [.primary, .supplementary, .secondary]
            return order.compactMap { _navs[$0] }
        }
        set {
            if _isColumnStyle {
                if let first = newValue.first { setViewController(first, for: .primary) }
                if newValue.count > 1 { setViewController(newValue.last, for: .secondary) }
                return
            }
            guard let primary = newValue.first else { _setClassic(primary: nil, secondary: nil); return }
            _setClassic(primary: primary, secondary: newValue.count > 1 ? newValue[1] : nil)
        }
    }

    private func _setClassic(primary: UIViewController?, secondary: UIViewController?) {
        let new = [primary, secondary].compactMap { $0 }
        for vc in _classic where !new.contains(where: { $0 === vc }) { _detach(vc) }
        _classic = new
        _columnsChanged()
    }

    private func _detach(_ vc: UIViewController) {
        guard vc.parent === self else { return }
        _setDisplayed(_displayed.filter { $0 !== vc }, animated: false)
        vc.willMove(toParent: nil)
        vc.removeFromParent()
        setOverrideTraitCollection(nil, forChild: vc)
    }

    private func _adopt(_ vc: UIViewController) {
        guard vc.parent !== self else { return }
        addChild(vc)
        vc.didMove(toParent: self)
    }

    /// Replaces the controllers a column's navigation controller holds for the column (inside the primary's
    /// stack while collapsed).
    private func _replaceStack(of column: UISplitViewController.Column, nav: UINavigationController, with stack: [UIViewController]) {
        if _isCollapsed, column != .primary, let primary = _navs[.primary] {
            let kept = primary.viewControllers.filter { _columnOfCollapsed($0) != column }
            for vc in stack { _collapsedColumn[ObjectIdentifier(vc)] = column }
            if primary.viewControllers.contains(where: { _columnOfCollapsed($0) == column }) {
                primary.setViewControllers(kept + stack, animated: false)
                return
            }
        }
        nav.setViewControllers(stack, animated: false)
    }

    private func _columnsChanged() {
        if _isColumnStyle {
            for case let nav? in [_navs[.primary], _navs[.supplementary], _navs[.secondary]] { _adopt(nav) }
            if let compact = _columns[.compact] { _adopt(compact) }
        } else {
            for vc in _classic { _adopt(vc) }
        }
        _needsReconfigure = true
        viewIfLoaded?.setNeedsLayout()
        if isViewLoaded, view.window != nil { view.layoutIfNeeded() }
    }

    // MARK: Display mode

    open var preferredDisplayMode: UISplitViewController.DisplayMode = .automatic {
        didSet { _userDisplayMode = nil; _displayModeChanged(animated: false) }
    }
    open var preferredSplitBehavior: UISplitViewController.SplitBehavior = .automatic {
        didSet { _displayModeChanged(animated: false) }
    }

    /// A mode `show(_:)`, `hide(_:)` or the display mode button chose; a new size goes back to the preferred one.
    private var _userDisplayMode: UISplitViewController.DisplayMode?
    private var _currentMode: UISplitViewController.DisplayMode = .secondaryOnly

    open var displayMode: UISplitViewController.DisplayMode { _isCollapsed ? .secondaryOnly : _resolvedDisplayMode }

    open var splitBehavior: UISplitViewController.SplitBehavior {
        if preferredSplitBehavior != .automatic { return preferredSplitBehavior }
        let size = viewIfLoaded?.bounds.size ?? UIScreen.main.bounds.size
        return size.width >= size.height ? .tile : .overlay
    }

    private var _isTriple: Bool { _style == .tripleColumn }

    /// The mode the expanded layout shows.
    private var _resolvedDisplayMode: UISplitViewController.DisplayMode {
        var mode = _userDisplayMode ?? preferredDisplayMode
        if mode == .automatic {
            let size = viewIfLoaded?.bounds.size ?? UIScreen.main.bounds.size
            if size.width >= size.height {
                let fitsTwo = size.width - _primaryWidth - _supplementaryWidth >= _minimumSecondaryWidth
                mode = _isTriple && fitsTwo ? .twoBesideSecondary : .oneBesideSecondary
                if splitBehavior == .overlay { mode = _isTriple ? .twoOverSecondary : .oneOverSecondary }
            } else {
                mode = .secondaryOnly
            }
        }
        return _normalized(mode)
    }

    /// The mode as the style and split behavior allow it.
    private func _normalized(_ mode: UISplitViewController.DisplayMode) -> UISplitViewController.DisplayMode {
        var mode = mode
        if !_isTriple {
            switch mode {
            case .twoBesideSecondary, .twoDisplaceSecondary: mode = .oneBesideSecondary
            case .twoOverSecondary: mode = .oneOverSecondary
            default: break
            }
        }
        switch splitBehavior {
        case .tile:
            if mode == .oneOverSecondary { mode = .oneBesideSecondary }
            if mode == .twoOverSecondary || mode == .twoDisplaceSecondary { mode = .twoBesideSecondary }
        case .overlay:
            if mode == .oneBesideSecondary { mode = .oneOverSecondary }
            if mode == .twoBesideSecondary || mode == .twoDisplaceSecondary { mode = .twoOverSecondary }
        case .displace:
            if mode == .oneOverSecondary { mode = .oneBesideSecondary }
            if mode == .twoOverSecondary || mode == .twoBesideSecondary { mode = .twoDisplaceSecondary }
        default: break
        }
        return mode
    }

    private func _changeDisplayMode(to mode: UISplitViewController.DisplayMode, animated: Bool) {
        let target = _normalized(mode)
        guard target != _resolvedDisplayMode || _userDisplayMode == nil else { return }
        _userDisplayMode = target
        _displayModeChanged(animated: animated)
    }

    private func _displayModeChanged(animated: Bool) {
        guard isViewLoaded else { return }
        _needsReconfigure = true
        view.setNeedsLayout()
        if animated, _isVisible, view.window != nil { _animateNextLayout = true }
        view.layoutIfNeeded()
    }

    /// Which columns a mode shows.
    private func _shows(_ column: UISplitViewController.Column, in mode: UISplitViewController.DisplayMode) -> Bool {
        switch column {
        case .secondary: return true
        case .primary:
            if _isTriple { return [.twoBesideSecondary, .twoOverSecondary, .twoDisplaceSecondary].contains(mode) }
            return mode != .secondaryOnly
        case .supplementary:
            return _isTriple && mode != .secondaryOnly
        default: return false
        }
    }

    open func show(_ column: UISplitViewController.Column) {
        if _isCollapsed { _showCollapsed(column); return }
        let current = _resolvedDisplayMode
        guard !_shows(column, in: current) else { return }
        let behavior = splitBehavior
        let next: UISplitViewController.DisplayMode
        switch column {
        case .primary:
            if _isTriple { next = behavior == .tile ? .twoBesideSecondary : behavior == .displace ? .twoDisplaceSecondary : .twoOverSecondary }
            else { next = behavior == .overlay ? .oneOverSecondary : .oneBesideSecondary }
        case .supplementary:
            next = behavior == .overlay ? .oneOverSecondary : .oneBesideSecondary
        default:
            return
        }
        _changeDisplayMode(to: next, animated: true)
    }

    open func hide(_ column: UISplitViewController.Column) {
        if _isCollapsed { _hideCollapsed(column); return }
        let current = _resolvedDisplayMode
        guard _shows(column, in: current) else { return }
        let next: UISplitViewController.DisplayMode
        switch column {
        case .primary where _isTriple:
            next = splitBehavior == .overlay || current == .twoOverSecondary ? .oneOverSecondary : .oneBesideSecondary
        case .primary, .supplementary:
            next = .secondaryOnly
        default:
            return
        }
        _changeDisplayMode(to: next, animated: true)
    }

    @discardableResult open func isShowing(_ column: UISplitViewController.Column) -> Bool {
        if _isCollapsed {
            if column == .compact { return _columns[.compact] != nil }
            guard let top = (_collapsedRoot as? UINavigationController)?.topViewController else { return column == .primary }
            return _columnOfCollapsed(top) == column
        }
        return _shows(column, in: _resolvedDisplayMode)
    }

    // MARK: Widths

    open var preferredPrimaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var preferredPrimaryColumnWidthFraction: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var minimumPrimaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var maximumPrimaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var preferredSupplementaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var preferredSupplementaryColumnWidthFraction: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var minimumSupplementaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var maximumSupplementaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var minimumSecondaryColumnWidth: CGFloat = UISplitViewController.automaticDimension { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var preferredSecondaryColumnWidth: CGFloat = UISplitViewController.automaticDimension
    open var preferredSecondaryColumnWidthFraction: CGFloat = UISplitViewController.automaticDimension
    open var preferredInspectorColumnWidth: CGFloat = UISplitViewController.automaticDimension
    open var preferredInspectorColumnWidthFraction: CGFloat = UISplitViewController.automaticDimension
    open var minimumInspectorColumnWidth: CGFloat = UISplitViewController.automaticDimension
    open var maximumInspectorColumnWidth: CGFloat = UISplitViewController.automaticDimension

    private var _width: CGFloat { viewIfLoaded?.bounds.width ?? UIScreen.main.bounds.width }

    private static func _isAutomatic(_ value: CGFloat) -> Bool { value <= automaticDimension / 2 || value < 0 }

    private func _columnWidth(preferred: CGFloat, fraction: CGFloat, minimum: CGFloat, maximum: CGFloat, standard: CGFloat) -> CGFloat {
        let total = _width
        var w = standard
        if !Self._isAutomatic(preferred) { w = preferred } else if !Self._isAutomatic(fraction) { w = fraction * total }
        let lo = Self._isAutomatic(minimum) ? 0 : minimum
        let hi = Self._isAutomatic(maximum) ? max(standard, total * 0.4) : maximum
        return max(0, min(max(w, lo), hi, total))
    }

    private var _primaryWidth: CGFloat {
        _columnWidth(preferred: preferredPrimaryColumnWidth, fraction: preferredPrimaryColumnWidthFraction,
                     minimum: minimumPrimaryColumnWidth, maximum: maximumPrimaryColumnWidth, standard: 320)
    }

    private var _supplementaryWidth: CGFloat {
        guard _isTriple else { return 0 }
        return _columnWidth(preferred: preferredSupplementaryColumnWidth, fraction: preferredSupplementaryColumnWidthFraction,
                            minimum: minimumSupplementaryColumnWidth, maximum: maximumSupplementaryColumnWidth, standard: 320)
    }

    private var _minimumSecondaryWidth: CGFloat { Self._isAutomatic(minimumSecondaryColumnWidth) ? 320 : minimumSecondaryColumnWidth }

    open var primaryColumnWidth: CGFloat { _primaryWidth }
    open var supplementaryColumnWidth: CGFloat { _supplementaryWidth }

    open var primaryEdge: UISplitViewController.PrimaryEdge = .leading { didSet { viewIfLoaded?.setNeedsLayout() } }
    open var primaryBackgroundStyle: UISplitViewController.BackgroundStyle = .none
    open var presentsWithGesture = true
    open var showsSecondaryOnlyButton = false { didSet { _updateButtons() } }
    open var displayModeButtonVisibility: UISplitViewController.DisplayModeButtonVisibility = .automatic { didSet { _updateButtons() } }

    // MARK: Buttons

    private lazy var _displayModeButtonItem: UIBarButtonItem = {
        let item = UIBarButtonItem(image: _SplitGlyphs.sidebar, style: .plain, target: nil, action: nil)
        item.primaryAction = UIAction { [weak self] _ in self?._displayModeButtonTapped() }
        item.image = _SplitGlyphs.sidebar
        item.accessibilityLabel = "Sidebar"
        return item
    }()

    /// Shows and hides the primary column (iOS draws a sidebar glyph).
    open var displayModeButtonItem: UIBarButtonItem { _displayModeButtonItem }

    private lazy var _secondaryOnlyButtonItem: UIBarButtonItem = {
        let item = UIBarButtonItem(image: _SplitGlyphs.fullScreen, style: .plain, target: nil, action: nil)
        item.primaryAction = UIAction { [weak self] _ in self?._secondaryOnlyTapped() }
        item.image = _SplitGlyphs.fullScreen
        item.accessibilityLabel = "Full Screen"
        return item
    }()

    private var _modeBeforeSecondaryOnly: UISplitViewController.DisplayMode?

    private func _displayModeButtonTapped() {
        if let target = _OptionalRequirement.probe({ delegate?.targetDisplayModeForAction(in: self) }) ?? nil, target != .automatic {
            _changeDisplayMode(to: target, animated: true)
            return
        }
        if _isTriple {
            // Steps through the columns: hidden → supplementary → both.
            switch _resolvedDisplayMode {
            case .secondaryOnly: show(.supplementary)
            case .oneBesideSecondary, .oneOverSecondary: show(.primary)
            default: hide(.primary)
            }
        } else if _shows(.primary, in: _resolvedDisplayMode) {
            hide(.primary)
        } else {
            show(.primary)
        }
    }

    private func _secondaryOnlyTapped() {
        let mode = _resolvedDisplayMode
        if mode == .secondaryOnly {
            _changeDisplayMode(to: _modeBeforeSecondaryOnly ?? .twoBesideSecondary, animated: true)
        } else {
            _modeBeforeSecondaryOnly = mode
            _changeDisplayMode(to: .secondaryOnly, animated: true)
        }
    }

    /// The navigation items showing our buttons, so they can be taken off again.
    private var _buttonHosts: [UINavigationItem] = []

    /// Puts the display mode button (and the secondary-only button) on the leading side of the column whose
    /// bar comes first, as iOS does for column-style split view controllers, unless the app put its own there.
    private func _updateButtons() {
        for host in _buttonHosts {
            if let items = host.leftBarButtonItems, items.contains(where: { $0 === _displayModeButtonItem || $0 === _secondaryOnlyButtonItem }) {
                let rest = items.filter { $0 !== _displayModeButtonItem && $0 !== _secondaryOnlyButtonItem }
                host.leftBarButtonItems = rest.isEmpty ? nil : rest
            }
        }
        _buttonHosts = []
        guard _isColumnStyle, !_isCollapsed, displayModeButtonVisibility != .never else { return }
        let mode = _resolvedDisplayMode
        let hostColumn: UISplitViewController.Column
        if _shows(.primary, in: mode) { hostColumn = .primary } else if _shows(.supplementary, in: mode) { hostColumn = .supplementary } else { hostColumn = .secondary }
        var buttons = [_displayModeButtonItem]
        if hostColumn == .primary, displayModeButtonVisibility != .always, mode == .oneBesideSecondary || mode == .twoBesideSecondary, !presentsWithGesture {
            buttons = []
        }
        if let item = _navs[hostColumn]?.viewControllers.first?.navigationItem, !buttons.isEmpty,
           item.leftBarButtonItems?.isEmpty ?? true {
            item.leftBarButtonItems = buttons
            _buttonHosts.append(item)
        }
        if showsSecondaryOnlyButton, _isTriple, let item = _navs[.secondary]?.viewControllers.first?.navigationItem,
           item.leftBarButtonItems?.isEmpty ?? true {
            item.leftBarButtonItems = [_secondaryOnlyButtonItem]
            _buttonHosts.append(item)
        }
    }

    // MARK: Collapsing

    private var _isCollapsed = false
    private var _hasLaidOut = false
    private var _needsReconfigure = true
    private var _animateNextLayout = false
    private var _lastSize: CGSize = .zero

    open var isCollapsed: Bool { _isCollapsed }

    /// The column each controller pushed onto the primary's stack while collapsed came from.
    private var _collapsedColumn: [ObjectIdentifier: UISplitViewController.Column] = [:]
    /// What each column held when the split view collapsed, for expanding.
    private var _stacksAtCollapse: [UISplitViewController.Column: [UIViewController]] = [:]

    private func _columnOfCollapsed(_ vc: UIViewController) -> UISplitViewController.Column {
        guard let primary = _navs[.primary] else { return .primary }
        var column = UISplitViewController.Column.primary
        for item in primary.viewControllers {
            if let c = _collapsedColumn[ObjectIdentifier(item)] { column = c }
            if item === vc { return column }
        }
        return column
    }

    /// The controller a collapsed split view controller shows.
    private var _collapsedRoot: UIViewController? {
        if _isColumnStyle { return _columns[.compact] ?? _navs[.primary] }
        return _classic.first
    }

    private func _collapse(initial: Bool) {
        _isCollapsed = true
        if _isColumnStyle {
            guard _columns[.compact] == nil, let primary = _navs[.primary] else { _finishCollapse(); return }
            // iOS proposes the secondary column even when the split view controller starts out collapsed (apps
            // that want their list first return `.primary` from the delegate); without a secondary, the
            // column before it.
            var top: UISplitViewController.Column = .secondary
            if (_navs[.secondary]?.viewControllers.isEmpty ?? true) {
                top = _isTriple && !(_navs[.supplementary]?.viewControllers.isEmpty ?? true) ? .supplementary : .primary
            }
            if let delegate, let chosen = _OptionalRequirement.probe({ delegate.splitViewController(self, topColumnForCollapsingToProposedTopColumn: top) }) {
                top = chosen
            }
            _collapsedColumn = [:]
            _stacksAtCollapse = [:]
            var stack = primary.viewControllers
            var columns: [UISplitViewController.Column] = []
            if _isTriple, top != .primary { columns.append(.supplementary) }
            if top == .secondary { columns.append(.secondary) }
            for column in [UISplitViewController.Column.supplementary, .secondary] {
                guard let nav = _navs[column] else { continue }
                _stacksAtCollapse[column] = nav.viewControllers
                guard columns.contains(column) else { continue }
                let moved = nav.viewControllers
                nav.setViewControllers([], animated: false)
                if let first = moved.first { _collapsedColumn[ObjectIdentifier(first)] = column }
                stack += moved
            }
            primary.setViewControllers(stack, animated: false)
        } else if _classic.count > 1 {
            let primary = _classic[0], secondary = _classic[1]
            let collapsedOntoDelegate = delegate.flatMap { d in
                _OptionalRequirement.probe { d.splitViewController(self, collapseSecondary: secondary, onto: primary) }
            } ?? false
            if !collapsedOntoDelegate { primary.collapseSecondaryViewController(secondary, for: self) }
            if let replacement = delegate?.primaryViewController(forCollapsing: self), replacement !== primary {
                _classic[0] = replacement
                _adopt(replacement)
            }
        }
        _finishCollapse()
    }

    private func _finishCollapse() {
        _setDisplayed(_collapsedRoot.map { [$0] } ?? [], animated: false)
        for vc in children { setOverrideTraitCollection(nil, forChild: vc) }
        _updateButtons()
        delegate?.splitViewControllerDidCollapse(self)
    }

    private func _expand() {
        _isCollapsed = false
        if _isColumnStyle, let primary = _navs[.primary] {
            var byColumn: [UISplitViewController.Column: [UIViewController]] = [:]
            var column = UISplitViewController.Column.primary
            for vc in primary.viewControllers {
                if let c = _collapsedColumn[ObjectIdentifier(vc)] { column = c }
                if column == .supplementary, !_isTriple { column = .secondary }
                byColumn[column, default: []].append(vc)
            }
            let primaryStack = byColumn[.primary] ?? []
            if primaryStack.count != primary.viewControllers.count { primary.setViewControllers(primaryStack, animated: false) }
            for column in [UISplitViewController.Column.supplementary, .secondary] {
                guard let nav = _navs[column] else { continue }
                if let moved = byColumn[column], !moved.isEmpty {
                    nav.setViewControllers(moved, animated: false)
                } else if nav.viewControllers.isEmpty, let saved = _stacksAtCollapse[column], !saved.isEmpty {
                    nav.setViewControllers(saved, animated: false)
                }
            }
            _collapsedColumn = [:]
            _stacksAtCollapse = [:]
        } else if !_isColumnStyle, let primary = _classic.first {
            var expandedPrimary = primary
            if let replacement = delegate?.primaryViewController(forExpanding: self) { expandedPrimary = replacement }
            let separated = delegate?.splitViewController(self, separateSecondaryFrom: expandedPrimary)
                ?? expandedPrimary.separateSecondaryViewController(for: self)
            if expandedPrimary !== primary { _detach(primary); _adopt(expandedPrimary) }
            var secondary = _classic.count > 1 ? _classic[1] : nil
            if let separated { secondary = separated }
            _classic = [expandedPrimary] + (secondary.map { [$0] } ?? [])
            for vc in _classic { _adopt(vc) }
        }
        if let delegate, let mode = _OptionalRequirement.probe({ delegate.splitViewController(self, displayModeForExpandingToProposedDisplayMode: _resolvedDisplayMode) }),
           mode != .automatic {
            _userDisplayMode = _normalized(mode)
        }
        delegate?.splitViewControllerDidExpand(self)
    }

    private func _showCollapsed(_ column: UISplitViewController.Column) {
        guard _isColumnStyle, _columns[.compact] == nil, let primary = _navs[.primary] else { return }
        if let last = primary.viewControllers.last(where: { _columnOfCollapsed($0) == column }) {
            _ = primary.popToViewController(last, animated: _isVisible)
            return
        }
        guard let nav = _navs[column], !nav.viewControllers.isEmpty else { return }
        let moved = nav.viewControllers
        nav.setViewControllers([], animated: false)
        _collapsedColumn[ObjectIdentifier(moved[0])] = column
        if moved.count == 1 {
            primary.pushViewController(moved[0], animated: _isVisible)
        } else {
            primary.setViewControllers(primary.viewControllers + moved, animated: false)
        }
    }

    private func _hideCollapsed(_ column: UISplitViewController.Column) {
        guard _isColumnStyle, let primary = _navs[.primary], column != .primary else { return }
        guard let first = primary.viewControllers.firstIndex(where: { _columnOfCollapsed($0) == column }), first > 0 else { return }
        _ = primary.popToViewController(primary.viewControllers[first - 1], animated: _isVisible)
    }

    // MARK: Showing controllers

    open override func show(_ vc: UIViewController, sender: Any?) {
        if let delegate, _OptionalRequirement.probe({ delegate.splitViewController(self, show: vc, sender: sender) }) == true { return }
        if _isColumnStyle {
            guard let primary = _navs[.primary] else { present(vc, animated: true); return }
            primary.pushViewController(vc, animated: _isVisible)
            return
        }
        guard let primary = _classic.first else { _setClassic(primary: vc, secondary: nil); return }
        if let nav = primary as? UINavigationController {
            nav.pushViewController(vc, animated: _isVisible)
        } else {
            _setClassic(primary: vc, secondary: _classic.count > 1 ? _classic[1] : nil)
        }
    }

    open override func showDetailViewController(_ vc: UIViewController, sender: Any?) {
        if let delegate, _OptionalRequirement.probe({ delegate.splitViewController(self, showDetail: vc, sender: sender) }) == true { return }
        if _isColumnStyle {
            if _isCollapsed, _columns[.compact] == nil, let primary = _navs[.primary] {
                // Collapsed: the detail goes on the stack, as the secondary column's.
                let stack = (vc as? UINavigationController).map { nav -> [UIViewController] in
                    let vcs = nav.viewControllers
                    nav.setViewControllers([], animated: false)
                    return vcs
                } ?? [vc]
                guard let first = stack.first else { return }
                _collapsedColumn[ObjectIdentifier(first)] = .secondary
                let kept = primary.viewControllers.filter { _columnOfCollapsed($0) != .secondary }
                if kept.count == primary.viewControllers.count, stack.count == 1 {
                    primary.pushViewController(first, animated: _isVisible)
                } else {
                    primary.setViewControllers(kept + stack, animated: false)
                }
                return
            }
            setViewController(vc, for: .secondary)
            // An overlaid column gets out of the way.
            if [.oneOverSecondary, .twoOverSecondary, .twoDisplaceSecondary].contains(_resolvedDisplayMode) {
                _changeDisplayMode(to: .secondaryOnly, animated: true)
            }
            return
        }
        if _isCollapsed {
            if let nav = _classic.first as? UINavigationController {
                if let detailNav = vc as? UINavigationController {
                    let vcs = detailNav.viewControllers
                    detailNav.setViewControllers([], animated: false)
                    nav.setViewControllers(nav.viewControllers + vcs, animated: false)
                } else {
                    nav.pushViewController(vc, animated: _isVisible)
                }
            } else {
                present(vc, animated: true)
            }
            return
        }
        guard let primary = _classic.first else { return }
        _setClassic(primary: primary, secondary: vc)
        if _resolvedDisplayMode == .oneOverSecondary { _changeDisplayMode(to: .secondaryOnly, animated: true) }
    }

    // MARK: Layout

    private let _dimmingView = UIView()
    private let _overlayShadow = UIView()
    private var _separators: [UIView] = []
    private lazy var _edgePan: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer { [weak self] gesture in self?._edgePanned(gesture) }
        pan.delegate = _gestureDelegate
        return pan
    }()
    private let _gestureDelegate = _SplitGestureDelegate()

    open override func loadView() {
        let v = _SplitContainerView(frame: UIScreen.main.bounds)
        v._controller = self
        v.backgroundColor = .systemBackground
        _dimmingView.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        _dimmingView.isHidden = true
        // TalkBack reads it as a button that closes the overlaid column (activating it taps it).
        _dimmingView.isAccessibilityElement = true
        _dimmingView.accessibilityLabel = "Dismiss"
        _dimmingView.accessibilityTraits = .button
        _dimmingView.addGestureRecognizer(UITapGestureRecognizer { [weak self] gesture in
            guard gesture.state == .ended, let self else { return }
            if self._isTriple { self._changeDisplayMode(to: .secondaryOnly, animated: true) } else { self.hide(.primary) }
        })
        _overlayShadow.isHidden = true
        _overlayShadow.isUserInteractionEnabled = false
        _overlayShadow.backgroundColor = .systemBackground
        _overlayShadow.layer.shadowColor = UIColor.black.cgColor
        _overlayShadow.layer.shadowOpacity = 0.15
        _overlayShadow.layer.shadowRadius = 10
        v.addSubview(_overlayShadow)
        v.addSubview(_dimmingView)
        _gestureDelegate.owner = self
        v.addGestureRecognizer(_edgePan)
        view = v
    }

    /// Whether the primary column is on the left: the leading edge, which is the right one in a right-to-left
    /// layout.
    private var _primaryOnLeft: Bool {
        let rtl = viewIfLoaded?.effectiveUserInterfaceLayoutDirection == .rightToLeft
        return (primaryEdge == .leading) != rtl
    }

    /// Whether a swipe from the leading edge may show the primary column.
    func _edgePanShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard presentsWithGesture, !_isCollapsed, let view = viewIfLoaded else { return false }
        guard !_shows(.primary, in: _resolvedDisplayMode) || (_isTriple && !_shows(.supplementary, in: _resolvedDisplayMode)) else { return false }
        let p = gesture.location(in: view)
        let onLeft = _primaryOnLeft
        let fromLeading = onLeft ? p.x < 20 : p.x > view.bounds.width - 20
        guard fromLeading, let pan = gesture as? UIPanGestureRecognizer else { return false }
        let v = pan.velocity(in: view)
        return abs(v.x) > abs(v.y) && (onLeft ? v.x > 0 : v.x < 0)
    }

    private func _edgePanned(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .began:
            delegate?.splitViewControllerInteractivePresentationGestureWillBegin(self)
            if _isTriple, !_shows(.supplementary, in: _resolvedDisplayMode) { show(.supplementary) } else { show(.primary) }
        case .ended, .cancelled, .failed:
            delegate?.splitViewControllerInteractivePresentationGestureDidEnd(self)
        default: break
        }
    }

    /// The controllers whose views show, for appearance calls.
    private var _displayed: [UIViewController] = []
    override var _appearanceChildren: [UIViewController] { _displayed }

    /// Shows exactly these controllers' views, with appearance calls for those that come and go.
    private func _setDisplayed(_ vcs: [UIViewController], animated: Bool, removedFrames: [ObjectIdentifier: CGRect] = [:]) {
        let old = _displayed
        let removed = old.filter { o in !vcs.contains { $0 === o } }
        let added = vcs.filter { n in !old.contains { $0 === n } }
        let visible = _isVisible && isViewLoaded
        if visible {
            for vc in removed { vc._beginAppearance(false, animated: animated) }
            for vc in added { vc._beginAppearance(true, animated: animated) }
        }
        _displayed = vcs
        if let view = viewIfLoaded {
            for vc in added where vc.view.superview !== view { view.insertSubview(vc.view, belowSubview: _overlayShadow) }
        }
        let finish = {
            for vc in removed where !self._displayed.contains(where: { $0 === vc }) { vc.viewIfLoaded?.removeFromSuperview() }
            if visible {
                for vc in removed { vc._endAppearance(animated: animated) }
                for vc in added { vc._endAppearance(animated: animated) }
            }
        }
        if animated, !removedFrames.isEmpty {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut], animations: {
                for vc in removed { if let f = removedFrames[ObjectIdentifier(vc)] { vc.viewIfLoaded?.frame = f } }
            }, completion: { _ in finish() })
        } else {
            finish()
        }
    }

    func _layoutContainer() {
        guard let view = viewIfLoaded else { return }
        let size = view.bounds.size
        let compact = view.traitCollection.horizontalSizeClass == .compact
        if size != _lastSize {
            if _hasLaidOut { _userDisplayMode = nil }
            _lastSize = size
            _needsReconfigure = true
        }
        if !_hasLaidOut {
            _hasLaidOut = true
            _needsReconfigure = true
            if compact { _collapse(initial: true) } else { _isCollapsed = false }
        } else if compact != _isCollapsed {
            _needsReconfigure = true
            if compact { _collapse(initial: false) } else { _expand() }
        }
        if _isCollapsed {
            if _needsReconfigure {
                _needsReconfigure = false
                _setDisplayed(_collapsedRoot.map { [$0] } ?? [], animated: false)
            }
            _dimmingView.isHidden = true
            _overlayShadow.isHidden = true
            for s in _separators { s.isHidden = true }
            if let root = _collapsedRoot?.viewIfLoaded, root.superview === view, root._alUntransformedFrame != view.bounds { root._alSetFrame(view.bounds) }
            return
        }
        _layoutExpanded(in: view)
    }

    private func _layoutExpanded(in view: UIView) {
        let mode = _resolvedDisplayMode
        let previousMode = _currentMode
        let animated = _animateNextLayout
        _animateNextLayout = false
        if mode != previousMode || _needsReconfigure {
            if mode != previousMode { delegate?.splitViewController(self, willChangeTo: mode) }
            for column in [UISplitViewController.Column.primary, .supplementary] {
                let was = _shows(column, in: previousMode), will = _shows(column, in: mode)
                if was != will { if will { delegate?.splitViewController(self, willShow: column) } else { delegate?.splitViewController(self, willHide: column) } }
            }
        }
        let W = view.bounds.width, H = view.bounds.height
        let pw = _primaryWidth, sw = _supplementaryWidth
        let hairline = 1 / max(1, view.traitCollection.displayScale)
        var frames: [(UIViewController, CGRect)] = []
        var separatorXs: [CGFloat] = []
        var overlay: CGRect?
        var dimmed = false
        let primaryVC: UIViewController? = _isColumnStyle ? _navs[.primary] : _classic.first
        let supplementaryVC: UIViewController? = _isColumnStyle ? _navs[.supplementary] : nil
        let secondaryVC: UIViewController? = _isColumnStyle ? _navs[.secondary] : (_classic.count > 1 ? _classic[1] : nil)
        /// The single column a one-column mode shows: the supplementary in a triple-column split.
        let oneVC = _isTriple ? supplementaryVC : primaryVC
        let oneWidth = _isTriple ? sw : pw
        switch mode {
        case .oneBesideSecondary:
            if let oneVC { frames.append((oneVC, CGRect(x: 0, y: 0, width: oneWidth, height: H))); separatorXs.append(oneWidth) }
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: oneWidth + hairline, y: 0, width: max(0, W - oneWidth - hairline), height: H))) }
        case .oneOverSecondary:
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: 0, y: 0, width: W, height: H))) }
            if let oneVC { frames.append((oneVC, CGRect(x: 0, y: 0, width: oneWidth, height: H))); overlay = CGRect(x: 0, y: 0, width: oneWidth, height: H); dimmed = true }
        case .twoBesideSecondary:
            if let primaryVC { frames.append((primaryVC, CGRect(x: 0, y: 0, width: pw, height: H))); separatorXs.append(pw) }
            if let supplementaryVC { frames.append((supplementaryVC, CGRect(x: pw + hairline, y: 0, width: sw, height: H))); separatorXs.append(pw + hairline + sw) }
            let x = pw + sw + 2 * hairline
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: x, y: 0, width: max(0, W - x), height: H))) }
        case .twoOverSecondary:
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: 0, y: 0, width: W, height: H))) }
            if let primaryVC { frames.append((primaryVC, CGRect(x: 0, y: 0, width: pw, height: H))); separatorXs.append(pw) }
            if let supplementaryVC { frames.append((supplementaryVC, CGRect(x: pw + hairline, y: 0, width: sw, height: H))) }
            overlay = CGRect(x: 0, y: 0, width: pw + sw + hairline, height: H)
            dimmed = true
        case .twoDisplaceSecondary:
            if let primaryVC { frames.append((primaryVC, CGRect(x: 0, y: 0, width: pw, height: H))); separatorXs.append(pw) }
            if let supplementaryVC { frames.append((supplementaryVC, CGRect(x: pw + hairline, y: 0, width: sw, height: H))); separatorXs.append(pw + hairline + sw) }
            let x = pw + sw + 2 * hairline
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: x, y: 0, width: W, height: H))) }
            dimmed = true
        default:
            if let secondaryVC { frames.append((secondaryVC, CGRect(x: 0, y: 0, width: W, height: H))) }
        }
        // The trailing edge mirrors the layout.
        let primaryOnLeft = _primaryOnLeft
        func mirrored(_ r: CGRect) -> CGRect { primaryOnLeft ? r : CGRect(x: W - r.maxX, y: r.minY, width: r.width, height: r.height) }
        frames = frames.map { ($0.0, mirrored($0.1)) }
        overlay = overlay.map(mirrored)

        // Columns coming in slide from the edge, columns leaving slide out to it.
        let displayedVCs = frames.map(\.0)
        var removedFrames: [ObjectIdentifier: CGRect] = [:]
        for vc in _displayed where !displayedVCs.contains(where: { $0 === vc }) {
            if let v = vc.viewIfLoaded, vc !== secondaryVC {
                removedFrames[ObjectIdentifier(vc)] = v.frame.offsetBy(dx: primaryOnLeft ? -v.frame.maxX : W - v.frame.minX, dy: 0)
            }
        }
        let newlyShown = frames.filter { pair in !_displayed.contains { $0 === pair.0 } }.map(\.0)
        _setDisplayed(displayedVCs, animated: animated, removedFrames: removedFrames)

        // Expanded columns besides the secondary have a compact width, as on iOS.
        for (vc, _) in frames {
            let narrow = vc !== secondaryVC
            let current = overrideTraitCollection(forChild: vc)?.horizontalSizeClass
            if narrow, current != .compact { setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .compact), forChild: vc) }
            if !narrow, current != nil { setOverrideTraitCollection(nil, forChild: vc) }
        }

        // z-order: the secondary at the back, then the dimming and the overlay's shadow, then the columns over it.
        if let secondaryView = secondaryVC?.viewIfLoaded, secondaryView.superview === view { view.sendSubviewToBack(secondaryView) }
        while _separators.count < separatorXs.count {
            let s = UIView()
            s.backgroundColor = .separator
            s.isUserInteractionEnabled = false
            _separators.append(s)
            view.addSubview(s)
        }
        for (i, s) in _separators.enumerated() {
            s.isHidden = i >= separatorXs.count
            if i < separatorXs.count {
                s.frame = mirrored(CGRect(x: separatorXs[i], y: 0, width: hairline, height: H))
                view.bringSubviewToFront(s)
            }
        }
        view.bringSubviewToFront(_dimmingView)
        view.bringSubviewToFront(_overlayShadow)
        for (vc, _) in frames where vc !== secondaryVC { if let v = vc.viewIfLoaded { view.bringSubviewToFront(v) } }

        let apply = {
            for (vc, frame) in frames {
                guard let v = vc.viewIfLoaded else { continue }
                if v._alUntransformedFrame != frame { v._alSetFrame(frame) }
            }
            self._dimmingView.frame = view.bounds
            self._dimmingView.alpha = dimmed ? 1 : 0
            if let overlay { self._overlayShadow.frame = overlay }
            self._overlayShadow.alpha = overlay == nil ? 0 : 1
        }
        if animated {
            UIView.performWithoutAnimation {
                for vc in newlyShown where vc !== secondaryVC {
                    guard let v = vc.viewIfLoaded, let target = frames.first(where: { $0.0 === vc })?.1 else { continue }
                    v.frame = target.offsetBy(dx: primaryOnLeft ? -target.maxX : W - target.minX, dy: 0)
                }
                if dimmed && _dimmingView.isHidden { _dimmingView.alpha = 0 }
                if overlay != nil && _overlayShadow.isHidden { _overlayShadow.alpha = 0; _overlayShadow.frame = overlay!.offsetBy(dx: primaryOnLeft ? -overlay!.maxX : W - overlay!.minX, dy: 0) }
            }
            _dimmingView.isHidden = false
            _overlayShadow.isHidden = false
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut], animations: apply, completion: { _ in
                self._dimmingView.isHidden = !dimmed
                self._overlayShadow.isHidden = overlay == nil
            })
        } else {
            apply()
            _dimmingView.isHidden = !dimmed
            _overlayShadow.isHidden = overlay == nil
        }

        let changed = mode != previousMode || _needsReconfigure
        _currentMode = mode
        _needsReconfigure = false
        if changed {
            _updateButtons()
            for column in [UISplitViewController.Column.primary, .supplementary] {
                let was = _shows(column, in: previousMode), will = _shows(column, in: mode)
                if was != will { if will { delegate?.splitViewController(self, didShow: column) } else { delegate?.splitViewController(self, didHide: column) } }
            }
        }
    }

    open override var childForStatusBarStyle: UIViewController? { _isCollapsed ? _collapsedRoot : _displayed.last }
    open override var childForStatusBarHidden: UIViewController? { childForStatusBarStyle }

    // MARK: @generated stubs begin UISplitViewController
    // MARK: @generated stubs end
}

extension UISplitViewController.DisplayMode {
    public static var allVisible: UISplitViewController.DisplayMode { .oneBesideSecondary }
    public static var primaryHidden: UISplitViewController.DisplayMode { .secondaryOnly }
    public static var primaryOverlay: UISplitViewController.DisplayMode { .oneOverSecondary }
}

extension UINavigationController {
    /// Whether a split view controller made this navigation controller to wrap a column's controller.
    var _splitWrapper: Bool {
        get { _containmentStorage?.splitWrapper ?? false }
        set { _containment.splitWrapper = newValue }
    }
}

/// The split view controller's view: lays out the columns.
final class _SplitContainerView: UIView {
    weak var _controller: UISplitViewController?
    override func layoutSubviews() {
        super.layoutSubviews()
        _controller?._layoutContainer()
    }
}

@MainActor final class _SplitGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var owner: UISplitViewController?
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        owner?._edgePanShouldBegin(gestureRecognizer) ?? false
    }
}

/// Template glyphs for the split view controller's buttons, drawn in place of SF Symbols.
@MainActor enum _SplitGlyphs {
    /// `sidebar.left`: a rounded rectangle with a bar down its leading side.
    static let sidebar: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 20)).image { _ in
        UIColor.black.setStroke()
        UIColor.black.setFill()
        let frame = UIBezierPath(roundedRect: CGRect(x: 1, y: 2, width: 22, height: 16), cornerRadius: 3.5)
        frame.lineWidth = 1.8
        frame.stroke()
        let bar = UIBezierPath()
        bar.move(to: CGPoint(x: 9, y: 2))
        bar.addLine(to: CGPoint(x: 9, y: 18))
        bar.lineWidth = 1.8
        bar.stroke()
        for y in [6, 9, 12] as [CGFloat] {
            UIBezierPath(roundedRect: CGRect(x: 3.5, y: y - 0.75, width: 3.5, height: 1.5), cornerRadius: 0.75).fill()
        }
    }.withRenderingMode(.alwaysTemplate)

    /// `arrow.up.left.and.arrow.down.right`: two diagonal arrows.
    static let fullScreen: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in
        UIColor.black.setStroke()
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 3, y: 9)); path.addLine(to: CGPoint(x: 3, y: 3)); path.addLine(to: CGPoint(x: 9, y: 3))
        path.move(to: CGPoint(x: 3, y: 3)); path.addLine(to: CGPoint(x: 8.5, y: 8.5))
        path.move(to: CGPoint(x: 17, y: 11)); path.addLine(to: CGPoint(x: 17, y: 17)); path.addLine(to: CGPoint(x: 11, y: 17))
        path.move(to: CGPoint(x: 17, y: 17)); path.addLine(to: CGPoint(x: 11.5, y: 11.5))
        path.lineWidth = 1.8
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }.withRenderingMode(.alwaysTemplate)
}
