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

@preconcurrency @MainActor open class UIViewController: UIResponder, UITraitChangeObservable, UIAppearanceContainer, UITraitEnvironment, UIContentContainer, UIFocusEnvironment, UIStateRestoring {

    public init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init()
        if nibNameOrNil != nil || nibBundleOrNil != nil { _extras.nibName = nibNameOrNil; _extras.nibBundle = nibBundleOrNil }
    }

    /// There are no storyboards on Android: this makes a controller whose `loadView()` builds the view.
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    public override convenience init() { self.init(nibName: nil, bundle: nil) }

    // MARK: View

    private var _view: UIView?
    open var view: UIView! {
        get {
            if _view == nil { loadViewIfNeeded() }
            return _view
        }
        set {
            _view?._viewController = nil
            _view = newValue
            newValue?._viewController = self
        }
    }

    open var viewIfLoaded: UIView? { _view }
    open var isViewLoaded: Bool { _view != nil }

    /// Builds the view: the storyboard scene's or the nib's when there is one (see InterfaceBuilder.swift),
    /// else an empty view.
    open func loadView() {
        if _loadInterfaceBuilderView() { return }
        view = UIView(frame: UIScreen.main.bounds)
    }

    open func loadViewIfNeeded() {
        guard _view == nil else { return }
        loadView()
        if _view == nil { view = UIView(frame: UIScreen.main.bounds) }
        viewDidLoad()
    }

    open func viewDidLoad() {}
    open func viewWillAppear(_ animated: Bool) {}
    open func viewIsAppearing(_ animated: Bool) {}
    open func viewDidAppear(_ animated: Bool) {}
    open func viewWillDisappear(_ animated: Bool) {}
    open func viewDidDisappear(_ animated: Bool) {}
    open func viewWillLayoutSubviews() {}
    open func viewDidLayoutSubviews() {}
    open func viewSafeAreaInsetsDidChange() {}
    /// Auto Layout's update pass calls this for the controller's view; the default updates the view.
    open func updateViewConstraints() { _view?.updateConstraints() }

    open var title: String? {
        didSet {
            if _navigationItem?.title == nil || _navigationItem?.title == oldValue { _navigationItem?.title = title }
            if let item = _containmentStorage?.tabBarItem, item.title == nil || item.title == oldValue { item.title = title }
            navigationController?._updateBar()
        }
    }

    open var preferredContentSize: CGSize = .zero { didSet { if preferredContentSize != oldValue { _preferredContentSizeDidChange() } } }
    open var additionalSafeAreaInsets: UIEdgeInsets = .zero { didSet { if additionalSafeAreaInsets != oldValue { _extraSafeAreaDidChange() } } }
    open var edgesForExtendedLayout: UIRectEdge = .all { didSet { parent?.viewIfLoaded?.setNeedsLayout() } }
    open var extendedLayoutIncludesOpaqueBars = false { didSet { parent?.viewIfLoaded?.setNeedsLayout() } }
    open var hidesBottomBarWhenPushed = false
    open var modalPresentationStyle: UIModalPresentationStyle = .automatic
    open var modalTransitionStyle: UIModalTransitionStyle = .coverVertical
    open var overrideUserInterfaceStyle: UIUserInterfaceStyle = .unspecified {
        didSet { if oldValue != overrideUserInterfaceStyle { _TraitChanges.setNeedsUpdate() } }
    }
    open var preferredStatusBarStyle: UIStatusBarStyle { .default }
    open var prefersStatusBarHidden: Bool { false }
    /// The status bar follows the new preference at the next frame (`_StatusBarContent`); this asks for one.
    open func setNeedsStatusBarAppearanceUpdate() { _StatusBarContent.update(); _SystemBars.update() }
    open var toolbarItems: [UIBarButtonItem]? {
        get { _navigationState.toolbarItems }
        set { setToolbarItems(newValue, animated: false) }
    }
    open func setToolbarItems(_ toolbarItems: [UIBarButtonItem]?, animated: Bool) { _setToolbarItems(toolbarItems, animated: animated) }

    // Navigation and editing (see UIViewController+Navigation.swift)
    let _navigationState = _ViewControllerNavigationState()
    open var isEditing: Bool {
        get { _navigationState.isEditing }
        set { setEditing(newValue, animated: false) }
    }
    open func setEditing(_ editing: Bool, animated: Bool) { _setEditing(editing, animated: animated) }
    open var editButtonItem: UIBarButtonItem { _editButtonItem }

    /// The parent's (or where the view is), with the view controller's overrides (UITraits.swift).
    open var traitCollection: UITraitCollection { _resolvedTraitCollection }
    var _traitState: _TraitState?

    /// Called when the screen's traits change (size classes on rotation, the content size category), for
    /// view controllers whose views are in a window.
    open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {}

    open override var next: UIResponder? { _view?.superview ?? parent ?? presentingViewController }

    // MARK: Navigation item

    private var _navigationItem: UINavigationItem?
    open var navigationItem: UINavigationItem {
        if let item = _navigationItem { return item }
        let item = UINavigationItem(title: title ?? "")
        item.title = title
        item._owner = self
        _navigationItem = item
        return item
    }

    // MARK: Containment

    open private(set) weak var parent: UIViewController?
    open private(set) var children: [UIViewController] = []

    /// Puts the children in `order` first (those it names), keeping any others after them.
    func _orderChildren(_ order: [UIViewController]) {
        let named = order.filter { vc in children.contains { $0 === vc } }
        children = named + children.filter { vc in !named.contains { $0 === vc } }
    }

    open func addChild(_ childController: UIViewController) {
        guard childController.parent !== self else { return }
        childController.removeFromParent()
        childController.willMove(toParent: self)
        children.append(childController)
        childController.parent = self
    }

    open func removeFromParent() {
        guard let p = parent else { return }
        p.children.removeAll { $0 === self }
        parent = nil
        // What the old parent overrode for it goes with it.
        if _traitState?.childOverride != nil { _traitState?.childOverride = nil; _TraitChanges.setNeedsUpdate() }
        didMove(toParent: nil)
    }

    open func willMove(toParent parent: UIViewController?) {}
    open func didMove(toParent parent: UIViewController?) {}

    open var isMovingToParent: Bool { _moving == .toParent }
    open var isMovingFromParent: Bool { _moving == .fromParent }
    open var isBeingPresented: Bool { _moving == .presented }
    open var isBeingDismissed: Bool { _moving == .dismissed }
    enum Moving { case none, toParent, fromParent, presented, dismissed }
    var _moving = Moving.none

    open var navigationController: UINavigationController? {
        var p = parent
        while let current = p {
            if let nav = current as? UINavigationController { return nav }
            p = current.parent
        }
        return nil
    }

    open var tabBarController: UITabBarController? { _ancestor(UITabBarController.self) }

    // MARK: Appearance

    /// Whether the view is on screen, or on its way.
    private var _appearing: Bool?
    private var _visible = false
    /// Whether the transition under way is animated, for `endAppearanceTransition()`.
    private var _appearanceAnimated = false

    /// Starts an appearance transition, and the same for children that forward to it.
    func _beginAppearance(_ appearing: Bool, animated: Bool = false) {
        guard appearing != _visible || _appearing != nil else { return }
        _appearing = appearing
        _appearanceAnimated = animated
        if appearing {
            loadViewIfNeeded()
            viewWillAppear(animated)
        } else {
            viewWillDisappear(animated)
        }
        guard shouldAutomaticallyForwardAppearanceMethods else { return }
        for c in _appearanceChildren { c._beginAppearance(appearing, animated: animated) }
    }

    func _endAppearance(animated: Bool = false) {
        guard let appearing = _appearing else { return }
        _appearing = nil
        _visible = appearing
        if appearing {
            viewIsAppearing(animated)
            viewDidAppear(animated)
        } else {
            viewDidDisappear(animated)
        }
        _moving = .none
        guard shouldAutomaticallyForwardAppearanceMethods else { return }
        for c in _appearanceChildren { c._endAppearance(animated: animated) }
    }

    /// Children whose appearance follows this controller's: all, unless a container says otherwise.
    var _appearanceChildren: [UIViewController] { children.filter { $0.viewIfLoaded?.superview != nil } }

    var _isVisible: Bool { _visible }
    /// Whether an appearance transition is under way, and which way.
    var _appearanceInProgress: Bool? { _appearing }

    // MARK: Presentation (see Presentation/ViewControllerPresentation.swift)

    let _presentation = _PresentationState()
    open var presentedViewController: UIViewController? { _presentedByChain }
    open var presentingViewController: UIViewController? { _presentingByChain }

    open func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {
        _present(viewControllerToPresent, animated: flag, completion: completion)
    }

    open func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        _dismiss(animated: flag, completion: completion)
    }

    open var definesPresentationContext: Bool {
        get { _presentation.definesPresentationContext } set { _presentation.definesPresentationContext = newValue }
    }
    open var providesPresentationContextTransitionStyle: Bool {
        get { _presentation.providesPresentationContextTransitionStyle } set { _presentation.providesPresentationContextTransitionStyle = newValue }
    }
    open var isModalInPresentation: Bool {
        get { _presentation.isModalInPresentation } set { _presentation.isModalInPresentation = newValue }
    }
    open var isModalInPopover: Bool {
        get { _presentation.isModalInPopover } set { _presentation.isModalInPopover = newValue }
    }
    open var modalPresentationCapturesStatusBarAppearance: Bool {
        get { _presentation.capturesStatusBarAppearance } set { _presentation.capturesStatusBarAppearance = newValue }
    }
    open weak var transitioningDelegate: (any UIViewControllerTransitioningDelegate)?
    open var presentationController: UIPresentationController? { _currentPresentationController }
    open var popoverPresentationController: UIPopoverPresentationController? { _currentPresentationController as? UIPopoverPresentationController }
    open var sheetPresentationController: UISheetPresentationController? { _currentPresentationController as? UISheetPresentationController }
    open var activePresentationController: UIPresentationController? { _activePresentationController }
    open var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? { _transitionCoordinator }
    open var disablesAutomaticKeyboardDismissal: Bool { modalPresentationStyle == .formSheet }

    open func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        for c in children { c.viewWillTransition(to: self.size(forChildContentContainer: c, withParentContainerSize: size), with: coordinator) }
    }
    open func willTransition(to newCollection: UITraitCollection, with coordinator: any UIViewControllerTransitionCoordinator) {
        for c in children { c.willTransition(to: newCollection, with: coordinator) }
    }
    open func size(forChildContentContainer container: any UIContentContainer, withParentContainerSize parentSize: CGSize) -> CGSize { parentSize }
    open func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {}
    open func systemLayoutFittingSizeDidChange(forChildContentContainer container: any UIContentContainer) {}

    open func show(_ vc: UIViewController, sender: Any?) {
        // As on iOS: the nearest container that shows (a navigation or split view controller), else a presentation.
        if let target = targetViewController(forAction: "showViewController:sender:", sender: sender), target !== self {
            target.show(vc, sender: sender)
        } else {
            present(vc, animated: true)
        }
    }

    // MARK: Containment (see UIViewController+Containment.swift)

    var _containmentStorage: _ViewControllerContainment?
    var _containment: _ViewControllerContainment {
        if let c = _containmentStorage { return c }
        let c = _ViewControllerContainment()
        _containmentStorage = c
        return c
    }

    open func beginAppearanceTransition(_ isAppearing: Bool, animated: Bool) { _beginAppearance(isAppearing, animated: animated) }
    open func endAppearanceTransition() { _endAppearance(animated: _appearanceAnimated) }
    open var shouldAutomaticallyForwardAppearanceMethods: Bool { true }
    open var childForStatusBarStyle: UIViewController? { nil }
    open var childForStatusBarHidden: UIViewController? { nil }
    open var childForHomeIndicatorAutoHidden: UIViewController? { nil }
    open var childForScreenEdgesDeferringSystemGestures: UIViewController? { nil }
    open var childForInterfaceOrientationLock: UIViewController? { nil }
    open func transition(from fromViewController: UIViewController, to toViewController: UIViewController, duration: TimeInterval,
                         options: UIView.AnimationOptions = [], animations: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {
        _transition(from: fromViewController, to: toViewController, duration: duration, options: options,
                    animations: animations, completion: completion)
    }
    open func setOverrideTraitCollection(_ collection: UITraitCollection?, forChild childViewController: UIViewController) {
        _setOverrideTraits(collection, forChild: childViewController)
    }
    @discardableResult open func overrideTraitCollection(forChild childViewController: UIViewController) -> UITraitCollection? {
        childViewController.parent === self ? childViewController._traitState?.childOverride : nil
    }
    @discardableResult open func targetViewController(forAction action: Selector, sender: Any?) -> UIViewController? {
        _targetViewController(forAction: action, sender: sender)
    }
    open func showDetailViewController(_ vc: UIViewController, sender: Any?) {
        if let target = targetViewController(forAction: "showDetailViewController:sender:", sender: sender), target !== self {
            target.showDetailViewController(vc, sender: sender)
        } else {
            show(vc, sender: sender)
        }
    }
    open var tabBarItem: UITabBarItem! {
        get { _defaultTabBarItem() }
        set { _containment.tabBarItem = newValue; _tabBarItemDidChange() }
    }
    open var tab: UITab? { _containment.tab }
    open var splitViewController: UISplitViewController? { _ancestor(UISplitViewController.self) }
    open func collapseSecondaryViewController(_ secondaryViewController: UIViewController, for splitViewController: UISplitViewController) {
        _defaultCollapseSecondary(secondaryViewController)
    }
    @discardableResult open func separateSecondaryViewController(for splitViewController: UISplitViewController) -> UIViewController? {
        _defaultSeparateSecondary()
    }
    @discardableResult open func contentScrollView(for edge: NSDirectionalRectEdge) -> UIScrollView? { _contentScrollView(for: edge) }
    open func setContentScrollView(_ scrollView: UIScrollView?, for edge: NSDirectionalRectEdge) {
        _setContentScrollView(scrollView, for: edge)
    }

    // MARK: Content unavailable

    private var _contentUnavailableConfiguration: (any UIContentConfiguration)?
    private var _contentUnavailableView: (any UIView & UIContentView)?
    private var _needsContentUnavailableUpdate = true  // asked once before the view first lays out, as on iOS

    /// A configuration shown over the view controller's view while its content is unavailable (empty,
    /// loading, or no search results); nil removes it.
    @preconcurrency @MainActor public var contentUnavailableConfiguration: (any UIContentConfiguration)? {
        get { _contentUnavailableConfiguration }
        set {
            _contentUnavailableConfiguration = newValue
            _applyContentUnavailableConfiguration()
        }
    }

    @preconcurrency @MainActor open var contentUnavailableConfigurationState: UIContentUnavailableConfigurationState {
        UIContentUnavailableConfigurationState(traitCollection: viewIfLoaded?.traitCollection ?? UITraitCollection.current)
    }

    /// Asks for `updateContentUnavailableConfiguration(using:)` before the view's next layout.
    open func setNeedsUpdateContentUnavailableConfiguration() {
        _needsContentUnavailableUpdate = true
        viewIfLoaded?.setNeedsLayout()
    }

    /// Override to set `contentUnavailableConfiguration` for the current state.
    @preconcurrency @MainActor open func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {}

    func _updateContentUnavailableIfNeeded() {
        _updatePropertiesBeforeLayout()
        guard _needsContentUnavailableUpdate else { return }
        _needsContentUnavailableUpdate = false
        updateContentUnavailableConfiguration(using: contentUnavailableConfigurationState)
    }

    private func _applyContentUnavailableConfiguration() {
        guard let config = _contentUnavailableConfiguration else {
            _contentUnavailableView?.removeFromSuperview()
            _contentUnavailableView = nil
            return
        }
        let resolved = config.updated(for: contentUnavailableConfigurationState)
        if let v = _contentUnavailableView, v.supports(resolved) {
            v.configuration = resolved
        } else {
            _contentUnavailableView?.removeFromSuperview()
            _contentUnavailableView = resolved.makeContentView()
        }
        _layoutContentUnavailableView()
    }

    /// The content-unavailable view covers the view controller's view, above its content.
    func _layoutContentUnavailableView() {
        guard let v = _contentUnavailableView, let host = viewIfLoaded else { return }
        if v.superview !== host { host.addSubview(v) } else if host.subviews.last !== v { host.bringSubviewToFront(v) }
        if v.frame != host.bounds { v.frame = host.bounds }
    }

    // MARK: Orientation and state restoration

    /// All on a pad, all but upside down on a phone, as on iOS.
    open var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        traitCollection.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }
    open var shouldAutorotate: Bool { true }
    open var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        let current = _SystemEnvironment.interfaceOrientation
        return supportedInterfaceOrientations.contains(UIInterfaceOrientationMask(_orientation: current)) ? current : .portrait
    }
    @available(*, deprecated)
    open var interfaceOrientation: UIInterfaceOrientation { _SystemEnvironment.interfaceOrientation }
    /// Re-reads `supportedInterfaceOrientations` (and the app's) at the next frame, and asks Android for the
    /// orientations they allow.
    open func setNeedsUpdateOfSupportedInterfaceOrientations() {
        _OrientationLock.setNeedsUpdate()
        _AppHost.current?.platform.requestFrame()
    }

    /// Opts the view controller into state restoration (see `UIApplicationDelegate`'s
    /// `application(_:shouldSaveSecureApplicationState:)`).
    open var restorationIdentifier: String?
    open var restorationClass: (any UIViewControllerRestoration.Type)?
    open func encodeRestorableState(with coder: NSCoder) {}
    open func decodeRestorableState(with coder: NSCoder) {}
    open func applicationFinishedRestoringState() {}

    // MARK: Storyboards, segues, system bars and legacy rotation (UIViewController+AppControllers.swift)

    var _extrasStorage: _ViewControllerExtras?
    open var storyboard: UIStoryboard? { _extrasStorage?.storyboard }
    open var nibName: String? { _extrasStorage?.nibName }
    open var nibBundle: Bundle? { _extrasStorage?.nibBundle }
    open func performSegue(withIdentifier identifier: String, sender: Any?) { _performSegue(withIdentifier: identifier, sender: sender) }
    @discardableResult open func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool { true }
    open func prepare(for segue: UIStoryboardSegue, sender: Any?) {}
    @discardableResult open func canPerformUnwindSegueAction(_ action: Selector, from fromViewController: UIViewController, sender: Any?) -> Bool {
        _canPerformUnwind(action, from: fromViewController)
    }
    @discardableResult open func canPerformUnwindSegueAction(_ action: Selector, from fromViewController: UIViewController, withSender sender: Any) -> Bool {
        canPerformUnwindSegueAction(action, from: fromViewController, sender: sender)
    }
    @discardableResult open func allowedChildrenForUnwinding(from source: UIStoryboardUnwindSegueSource) -> [UIViewController] {
        let containing = childContaining(source)
        return children.filter { $0 !== containing }
    }
    @discardableResult open func childContaining(_ source: UIStoryboardUnwindSegueSource) -> UIViewController? { _childContaining(source.source) }
    @discardableResult open func forUnwindSegueAction(_ action: Selector, from fromViewController: UIViewController, withSender sender: Any?) -> UIViewController? {
        _forUnwindSegueAction(action, from: fromViewController, sender: sender)
    }
    @discardableResult open func segueForUnwinding(to toViewController: UIViewController, from fromViewController: UIViewController, identifier: String?) -> UIStoryboardSegue? {
        _UnwindSegue(identifier: identifier, source: fromViewController, destination: toViewController)
    }
    open func unwind(for unwindSegue: UIStoryboardSegue, towards subsequentVC: UIViewController) { _defaultUnwind(towards: subsequentVC) }
    open var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }
    open var prefersHomeIndicatorAutoHidden: Bool { false }
    open func setNeedsUpdateOfHomeIndicatorAutoHidden() { _SystemBars.update() }
    open var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [] }
    open func setNeedsUpdateOfScreenEdgesDeferringSystemGestures() { _SystemBars.update() }
    open var prefersPointerLocked: Bool { false }
    open var childViewControllerForPointerLock: UIViewController? { nil }
    open func setNeedsUpdateOfPrefersPointerLocked() {}
    open var prefersInterfaceOrientationLocked: Bool { false }
    open func setNeedsUpdateOfPrefersInterfaceOrientationLocked() { _OrientationLock.setNeedsUpdate() }
    open var preferredVerticalBarBehavior: UIVerticalBarBehavior { .automatic }
    open var childForPreferredVerticalBarBehavior: UIViewController? { nil }
    open func setNeedsUpdateOfVerticalBarConfiguration() {}
    open var arrangementViewController: UIArrangementViewController? { _ancestor(UIArrangementViewController.self) }
    open var automaticallyAdjustsScrollViewInsets: Bool {
        get { _extrasStorage?.automaticallyAdjustsScrollViewInsets ?? true } set { _extras.automaticallyAdjustsScrollViewInsets = newValue }
    }
    open var topLayoutGuide: any UILayoutSupport { _layoutSupport(top: true) }
    open var bottomLayoutGuide: any UILayoutSupport { _layoutSupport(top: false) }
    open func didReceiveMemoryWarning() {}
    open class func attemptRotationToDeviceOrientation() { _OrientationLock.setNeedsUpdate() }
    open func willRotate(to toInterfaceOrientation: UIInterfaceOrientation, duration: TimeInterval) {}
    open func willAnimateRotation(to toInterfaceOrientation: UIInterfaceOrientation, duration: TimeInterval) {}
    open func didRotate(from fromInterfaceOrientation: UIInterfaceOrientation) {}
    @discardableResult open func rotatingHeaderView() -> UIView? { nil }
    @discardableResult open func rotatingFooterView() -> UIView? { nil }
    @discardableResult open func shouldAutomaticallyForwardRotationMethods() -> Bool { true }
    open var extensionContext: NSExtensionContext? { nil }
    open var interactionActivityTrackingBaseName: String? {
        get { _extrasStorage?.interactionActivityTrackingBaseName } set { _extras.interactionActivityTrackingBaseName = newValue }
    }
    open var performsActionsWhilePresentingModally: Bool { false }
    open var preferredTransition: UIViewController.Transition? {
        get { _extrasStorage?.preferredTransition } set { _setPreferredTransition(newValue) }
    }
    open var previewActionItems: [any UIPreviewActionItem] { [] }
    @discardableResult open func registerForPreviewing(with delegate: any UIViewControllerPreviewingDelegate, sourceView: UIView) -> any UIViewControllerPreviewing {
        _registerForPreviewing(delegate, sourceView: sourceView)
    }
    open func unregisterForPreviewing(withContext previewing: any UIViewControllerPreviewing) { _unregisterForPreviewing(previewing) }
    @discardableResult open func registerSceneAccessory(_ accessory: UISceneAccessory) -> UISceneAccessoryRegistration {
        UISceneAccessoryRegistration(_accessory: accessory)
    }
    open func unregisterSceneAccessory(_ registration: UISceneAccessoryRegistration) {}
    open var searchDisplayController: UISearchDisplayController? { _extrasStorage?.searchDisplayController }
    open func setNeedsUpdateProperties() { _setNeedsUpdateProperties() }
    open func updateProperties() {}
    open func updatePropertiesIfNeeded() { _updatePropertiesIfNeeded() }
    open var systemMinimumLayoutMargins: NSDirectionalEdgeInsets { _systemMinimumLayoutMargins }
    open var viewRespectsSystemMinimumLayoutMargins: Bool {
        get { _extrasStorage?.viewRespectsSystemMinimumLayoutMargins ?? true }
        set {
            _extras.viewRespectsSystemMinimumLayoutMargins = newValue
            viewIfLoaded?._layoutMarginsMayHaveChanged()
            viewIfLoaded?.setNeedsLayout()
        }
    }
    open func viewLayoutMarginsDidChange() {}

    // MARK: Focus (Interaction/Focus)

    open var focusGroupIdentifier: String? { get { _focusGroupIdentifierValue } set { _focusGroupIdentifierValue = newValue } }
    open var restoresFocusAfterTransition: Bool { get { _restoresFocusValue } set { _restoresFocusValue = newValue } }
    @preconcurrency @MainActor public func contains(_ environment: any UIFocusEnvironment) -> Bool { _FocusEngine.environment(self, contains: environment) }
    open func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}
    open var focusItemContainer: (any UIFocusItemContainer)? { viewIfLoaded }
    open var parentFocusEnvironment: (any UIFocusEnvironment)? { _focusParentEnvironment }
    open var preferredFocusEnvironments: [any UIFocusEnvironment] { _focusDefaultPreferredEnvironments }
    open func setNeedsFocusUpdate() { _FocusEngine.setNeedsFocusUpdate(self) }
    open func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { true }
    open func updateFocusIfNeeded() { _FocusEngine.updateFocusIfNeeded(self) }

    // MARK: @generated stubs begin UIViewController
    public static let hierarchyInconsistencyException: NSExceptionName = NSExceptionName(rawValue: "UIViewControllerHierarchyInconsistency")
    nonisolated public static let showDetailTargetDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIViewControllerShowDetailTargetDidChangeNotification")
    // MARK: @generated stubs end
}
