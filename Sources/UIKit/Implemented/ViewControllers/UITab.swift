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

/// A tab of iOS 18's tab API (`UITabBarController(tabs:)`). The tab bar shows its title, image and badge;
/// its view controller comes from the provider the first time the tab is needed.
@preconcurrency @MainActor open class UITab: NSObject, UIPopoverPresentationControllerSourceItem, UISpringLoadedInteractionSupporting, UIAccessibilityIdentification {
    private var _identifier: String
    private let _provider: ((UITab) -> UIViewController)?

    public init(title: String, image: UIImage?, identifier: String, viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        _title = title
        _image = image
        _identifier = identifier
        _provider = viewControllerProvider
        super.init()
        _syncItem()
    }

    public override init() {
        _title = ""
        _identifier = ""
        _provider = nil
        super.init()
        _syncItem()
    }

    open var identifier: String { _identifier }

    private var _title: String
    open var title: String { get { _title } set { _title = newValue; _changed() } }
    private var _image: UIImage?
    open var image: UIImage? { get { _image } set { _image = newValue; _changed() } }
    open var selectedImage: UIImage? { didSet { _changed() } }
    open var subtitle: String? { didSet { _changed() } }
    open var badgeValue: String? { didSet { _changed() } }
    open var isEnabled = true { didSet { _changed() } }
    open var isHidden = false { didSet { if isHidden != oldValue { _changed(visibility: true) } } }
    open var isHiddenByDefault = false
    open var allowsHiding = false
    open var preferredPlacement: UITab.Placement = .automatic
    open var userInfo: Any?
    open var isSpringLoaded = false
    @preconcurrency @MainActor open var accessibilityIdentifier: String? { didSet { _changed() } }

    open internal(set) weak var tabBarController: UITabBarController?
    open internal(set) weak var parent: UITabGroup?

    /// The group whose navigation controller shows this tab (its nearest ancestor that manages one).
    open var managingTabGroup: UITabGroup? {
        var group = parent
        while let g = group {
            if g.managingNavigationController != nil || g.parent == nil { return g }
            group = g.parent
        }
        return nil
    }

    /// Whether the tab shows in the tab bar now.
    open var hasVisiblePlacement: Bool {
        guard !isHidden, let tabBarController else { return false }
        return tabBarController.tabBar.items?.contains { $0 === _item } ?? false
    }

    public func frame(in referenceView: UIView) -> CGRect? { _item.frame(in: referenceView) }

    // MARK: View controller

    private var _viewController: UIViewController?
    /// The tab's view controller, made by the provider on first use (a plain one without a provider).
    open var viewController: UIViewController? { _resolvedViewController() }
    var _loadedViewController: UIViewController? { _viewController }

    func _resolvedViewController() -> UIViewController {
        if let vc = _viewController { return vc }
        let vc = _makeViewController()
        vc._containment.tab = self
        _viewController = vc
        return vc
    }

    func _makeViewController() -> UIViewController { _provider?(self) ?? UIViewController() }

    // MARK: Tab bar item

    /// The item the tab bar shows for the tab.
    let _item = UITabBarItem()

    func _syncItem() {
        _item.title = _title
        _item.image = _image
        _item.selectedImage = selectedImage
        _item.badgeValue = badgeValue
        _item.isEnabled = isEnabled
        _item.accessibilityIdentifier = accessibilityIdentifier
    }

    func _changed(visibility: Bool = false) {
        _syncItem()
        if visibility { tabBarController?._tabsDidChange() }
        parent?._childChanged(self, visibility: visibility)
    }

    // MARK: @generated stubs begin UITab
    // MARK: @generated stubs end
}

/// A tab that holds other tabs. In a tab bar it shows as one tab, whose view controller is the provider's,
/// or a navigation controller showing the selected child's.
@preconcurrency @MainActor open class UITabGroup: UITab {
    public init(title: String, image: UIImage?, identifier: String, children: [UITab], viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        _children = children
        _hasProvider = viewControllerProvider != nil
        super.init(title: title, image: image, identifier: identifier, viewControllerProvider: viewControllerProvider)
        _adoptChildren()
    }

    public override init(title: String, image: UIImage?, identifier: String, viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        _hasProvider = viewControllerProvider != nil
        super.init(title: title, image: image, identifier: identifier, viewControllerProvider: viewControllerProvider)
    }

    public override init() {
        _hasProvider = false
        super.init()
    }

    private let _hasProvider: Bool
    private var _children: [UITab] = []
    open var children: [UITab] {
        get { _children }
        set {
            for c in _children where !newValue.contains(where: { $0 === c }) { c.parent = nil }
            _children = newValue
            _adoptChildren()
            if let selected = selectedChild, !newValue.contains(where: { $0 === selected }) { _selectedChild = nil }
            _showSelectedChild()
        }
    }

    private func _adoptChildren() {
        for c in _children {
            c.parent = self
            c.tabBarController = tabBarController
        }
    }

    open var allowsReordering = false
    open var defaultChildIdentifier: String?
    open var isCollapsedByDefault = false
    open var isSidebarDestination = false
    open var sidebarActions: [UIAction] = []
    open var sidebarAppearance: UITabGroup.SidebarAppearance = .automatic
    open var managingNavigationController: UINavigationController?

    private var _displayOrderIdentifiers: [String]?
    open var displayOrderIdentifiers: [String] {
        get { _displayOrderIdentifiers ?? _children.map(\.identifier) }
        set { _displayOrderIdentifiers = newValue }
    }

    /// The children in display order: those `displayOrderIdentifiers` names first, in its order.
    open var displayOrder: [UITab] {
        let order = displayOrderIdentifiers
        let named = order.compactMap { id in _children.first { $0.identifier == id } }
        return named + _children.filter { c in !named.contains { $0 === c } }
    }

    private weak var _selectedChild: UITab?
    open var selectedChild: UITab? {
        get { _selectedChild }
        set {
            guard newValue.map({ c in _children.contains { $0 === c } }) ?? true else { return }
            _selectedChild = newValue
            _showSelectedChild()
        }
    }

    @discardableResult open func tab(forIdentifier identifier: String) -> UITab? {
        for c in _children {
            if c.identifier == identifier { return c }
            if let group = c as? UITabGroup, let found = group.tab(forIdentifier: identifier) { return found }
        }
        return nil
    }

    /// The child the group shows: the selected one, else the default, else the first.
    var _shownChild: UITab? {
        _selectedChild ?? defaultChildIdentifier.flatMap { id in _children.first { $0.identifier == id } } ?? displayOrder.first
    }

    override func _makeViewController() -> UIViewController {
        if _hasProvider { return super._makeViewController() }
        let nav = managingNavigationController ?? UINavigationController()
        managingNavigationController = nav
        if let child = _shownChild { nav._setViewControllers([child._resolvedViewController()], animated: false, allowingNavigationControllers: true) }
        return nav
    }

    /// Shows the selected child in the group's navigation controller, if it has made one.
    private func _showSelectedChild() {
        guard !_hasProvider, _loadedViewController != nil, let nav = managingNavigationController, let child = _shownChild else { return }
        let vc = child._resolvedViewController()
        if nav.viewControllers.first !== vc { nav._setViewControllers([vc], animated: false, allowingNavigationControllers: true) }
    }

    func _childChanged(_ child: UITab, visibility: Bool) {
        if visibility, child.isHidden, child === _selectedChild { _selectedChild = nil; _showSelectedChild() }
    }

    // MARK: @generated stubs begin UITabGroup
    // MARK: @generated stubs end
}
