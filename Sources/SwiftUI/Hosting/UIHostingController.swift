// UIHostingController and its view: SwiftUI content inside UIKit.
import UIKit

/// How a hosting controller tells UIKit its content's size.
public struct UIHostingControllerSizingOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Keep `preferredContentSize` at the content's ideal size.
    public static let preferredContentSize = UIHostingControllerSizingOptions(rawValue: 1)
    /// Keep the view's `intrinsicContentSize` at the content's ideal size, for Auto Layout.
    public static let intrinsicContentSize = UIHostingControllerSizingOptions(rawValue: 2)
}

/// The safe area regions content stays inside.
public struct SafeAreaRegions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let container = SafeAreaRegions(rawValue: 1)
    public static let keyboard = SafeAreaRegions(rawValue: 2)
    public static let all: SafeAreaRegions = [.container, .keyboard]
}

/// A UIView showing SwiftUI content, laid out to fill it.
@preconcurrency @MainActor open class _UIHostingView<Content: View>: UIView {
    let host = ViewHost()
    /// The environment values the host sets below its own (for presented and pushed content).
    var inheritedEnvironment: EnvironmentValues?
    var safeAreaRegions: SafeAreaRegions = .all { didSet { setNeedsLayout() } }
    var sizingOptions: UIHostingControllerSizingOptions = []
    weak var hostingController: UIViewController?

    public var rootView: Content {
        didSet { host.setRootView(rootView) }
    }

    public required init(rootView: Content) {
        self.rootView = rootView
        super.init(frame: .zero)
        host.view = self
        host.environment = makeEnvironment()
        environmentSignature = currentEnvironmentSignature()
        host.setRootView(rootView)
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The environment for the content: the inherited values, the traits, and actions that need the controller.
    func makeEnvironment() -> EnvironmentValues {
        var environment = inheritedEnvironment ?? EnvironmentValues()
        environment.adopt(traitCollection)
        // As on iOS, the content's default tint and accent color are the tint this view inherits in UIKit.
        environment.hostTint = tintColor
        var accessibility = environment.accessibility
        accessibility.voiceOverEnabled = UIAccessibility.isVoiceOverRunning
        accessibility.enabled = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
        accessibility.reduceMotion = UIAccessibility.isReduceMotionEnabled
        accessibility.reduceTransparency = UIAccessibility.isReduceTransparencyEnabled
        accessibility.differentiateWithoutColor = UIAccessibility.shouldDifferentiateWithoutColor
        accessibility.invertColors = UIAccessibility.isInvertColorsEnabled
        accessibility.boldText = UIAccessibility.isBoldTextEnabled
        accessibility.switchControlEnabled = UIAccessibility.isSwitchControlRunning
        environment.accessibility = accessibility
        if inheritedEnvironment == nil || hostingController?.presentingViewController != nil
            || (hostingController?.navigationController?.viewControllers.first !== hostingController && hostingController?.navigationController != nil) {
            environment.dismiss = DismissAction(action: { [weak self] in self?.dismissHost() }, owner: ObjectIdentifier(self))
            environment.isPresented = hostingController?.presentingViewController != nil
        }
        return environment
    }

    /// Pops or dismisses the controller showing this view.
    func dismissHost() {
        guard let controller = hostingController ?? sequence(first: next, next: { $0?.next }).compactMap({ $0 as? UIViewController }).first else { return }
        if let navigation = controller.navigationController, navigation.viewControllers.first !== controller,
           let index = navigation.viewControllers.firstIndex(where: { $0 === controller }) {
            navigation.popToViewController(navigation.viewControllers[index - 1], animated: true)
        } else if controller.presentingViewController != nil {
            controller.dismiss(animated: true)
        } else if let presented = controller.navigationController ?? controller.tabBarController, presented.presentingViewController != nil {
            presented.dismiss(animated: true)
        }
    }

    private var environmentSignature: [AnyHashable]?

    /// Updates the content's environment, if anything it's made from changed.
    func environmentDidChange() {
        let signature = currentEnvironmentSignature()
        guard signature != environmentSignature else { return }
        environmentSignature = signature
        host.setEnvironment(makeEnvironment())
    }

    /// What the environment is made from.
    private func currentEnvironmentSignature() -> [AnyHashable] {
        let traits = traitCollection
        let a = UIAccessibility.self
        var signature: [AnyHashable] = [
            traits.userInterfaceStyle.rawValue, traits.preferredContentSizeCategory.rawValue, traits.horizontalSizeClass.rawValue,
            traits.verticalSizeClass.rawValue, traits.layoutDirection.rawValue, traits.displayScale, traits.accessibilityContrast.rawValue,
            traits.legibilityWeight.rawValue, a.isVoiceOverRunning, a.isSwitchControlRunning, a.isReduceMotionEnabled,
            a.isReduceTransparencyEnabled, a.shouldDifferentiateWithoutColor, a.isInvertColorsEnabled, a.isBoldTextEnabled,
            hostingController?.presentingViewController != nil, hostingController?.navigationController != nil,
            _undimmedTintColor, tintAdjustmentMode.rawValue,
            // Lists and the other views drawn in the theme's look follow a change of it.
            traits.theme,
        ]
        if let inherited = inheritedEnvironment { signature.append(ObjectIdentifier(inherited.storage)) }
        return signature
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        environmentDidChange()
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        environmentDidChange()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { environmentDidChange() }
    }

    /// The bounds the content is laid out in: inside the safe area unless the regions say otherwise.
    var contentBounds: CGRect {
        safeAreaRegions.contains(.container) ? bounds.inset(by: safeAreaInsets) : bounds
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        host.layout(in: contentBounds)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let w: CGFloat? = size.width > 0 && size.width < .greatestFiniteMagnitude ? size.width : nil
        let h: CGFloat? = size.height > 0 && size.height < .greatestFiniteMagnitude ? size.height : nil
        return host.sizeThatFits(ProposedViewSize(width: w, height: h))
    }

    open override var intrinsicContentSize: CGSize {
        guard sizingOptions.contains(.intrinsicContentSize) else { return super.intrinsicContentSize }
        return host.sizeThatFits(.unspecified)
    }

    open override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }
}

/// A view controller showing SwiftUI content.
@preconcurrency @MainActor open class UIHostingController<Content: View>: UIViewController {
    private var hostingView: _UIHostingView<Content>?
    private var pendingRootView: Content
    var inheritedEnvironment: EnvironmentValues?
    /// Called once the controller has been dismissed or popped, e.g. to reset a sheet's binding.
    var onRemoval: (() -> Void)?

    /// The content.
    public var rootView: Content {
        get { hostingView?.rootView ?? pendingRootView }
        set {
            pendingRootView = newValue
            hostingView?.rootView = newValue
        }
    }

    /// How the controller tells UIKit its content's size.
    public var sizingOptions: UIHostingControllerSizingOptions = [] {
        didSet {
            hostingView?.sizingOptions = sizingOptions
            hostingView?.invalidateIntrinsicContentSize()
            updatePreferredContentSize()
        }
    }

    /// The safe area regions the content stays inside.
    public var safeAreaRegions: SafeAreaRegions = .all { didSet { hostingView?.safeAreaRegions = safeAreaRegions } }

    public init(rootView: Content) {
        pendingRootView = rootView
        super.init(nibName: nil, bundle: nil)
    }

    public init?(coder aDecoder: NSCoder, rootView: Content) {
        pendingRootView = rootView
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported: use init(rootView:)") }

    open override func loadView() {
        let hostingView = _UIHostingView(rootView: pendingRootView)
        hostingView.hostingController = self
        hostingView.inheritedEnvironment = inheritedEnvironment
        hostingView.host.viewController = self
        hostingView.sizingOptions = sizingOptions
        hostingView.safeAreaRegions = safeAreaRegions
        hostingView.host.didUpdate = { [weak self] in self?.updatePreferredContentSize() }
        hostingView.backgroundColor = .systemBackground
        self.hostingView = hostingView
        view = hostingView
        // Environment-dependent modifiers such as presentationBackground can read the controller's
        // view immediately. Install it first so those reads don't enter loadView again.
        hostingView.environmentDidChange()
        updatePreferredContentSize()
    }

    /// The content's size for `size`: a dimension of 0 or infinity asks for the ideal size.
    open func sizeThatFits(in size: CGSize) -> CGSize {
        loadViewIfNeeded()
        let w: CGFloat? = size.width > 0 && size.width.isFinite ? size.width : nil
        let h: CGFloat? = size.height > 0 && size.height.isFinite ? size.height : nil
        return hostingView?.host.sizeThatFits(ProposedViewSize(width: w, height: h)) ?? .zero
    }

    private func updatePreferredContentSize() {
        guard sizingOptions.contains(.preferredContentSize), let hostingView else { return }
        let size = hostingView.host.sizeThatFits(.unspecified)
        if preferredContentSize != size { preferredContentSize = size }
        if sizingOptions.contains(.intrinsicContentSize) { hostingView.invalidateIntrinsicContentSize() }
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Shown again after being dismissed or popped: the content starts over, as it would in a new controller.
        hostingView?.host.remountIfNeeded()
        hostingView?.environmentDidChange()
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        let dismissed = isBeingDismissed || isMovingFromParent
            || navigationController.map { $0.isBeingDismissed || $0.isMovingFromParent } == true
        if dismissed || presentingViewController == nil && parent == nil && navigationController == nil {
            onRemoval?()
        }
        // Dismissed or popped: remove the content, so `onDisappear` runs and tasks are cancelled, as on iOS.
        if dismissed { hostingView?.host.tearDown() }
    }

    // The rest of the view controller life cycle and appearance hooks keep UIKit's behavior.
    open override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated) }
    open override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated) }
    open override func viewWillLayoutSubviews() { super.viewWillLayoutSubviews() }
    open override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        hostingView?.setNeedsLayout()
    }
    open override func willMove(toParent parent: UIViewController?) { super.willMove(toParent: parent) }
    open override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        hostingView?.environmentDidChange()
    }
    open override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
    }
    open override var isModalInPresentation: Bool {
        get { super.isModalInPresentation }
        set { super.isModalInPresentation = newValue }
    }
    open override var preferredStatusBarStyle: UIStatusBarStyle { super.preferredStatusBarStyle }
    open override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { super.preferredStatusBarUpdateAnimation }
    open override var childForStatusBarStyle: UIViewController? { super.childForStatusBarStyle }
    open override var childForStatusBarHidden: UIViewController? { super.childForStatusBarHidden }
    open override var childForHomeIndicatorAutoHidden: UIViewController? { super.childForHomeIndicatorAutoHidden }
    open override var childForScreenEdgesDeferringSystemGestures: UIViewController? { super.childForScreenEdgesDeferringSystemGestures }
    /// UIKit's, then the keyboard shortcuts of the buttons in the content.
    open override var keyCommands: [UIKeyCommand]? {
        let own = hostingView?.host.keyCommands ?? []
        guard !own.isEmpty else { return super.keyCommands }
        return (super.keyCommands ?? []) + own
    }
    open override var undoManager: UndoManager? { super.undoManager }
    open override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        super.canPerformAction(action, withSender: sender)
    }
    open override func target(forAction action: Selector, withSender sender: Any?) -> Any? {
        super.target(forAction: action, withSender: sender)
    }

    /// Updates the content's environment, e.g. after the traits changed.
    func setInheritedEnvironment(_ environment: EnvironmentValues?) {
        inheritedEnvironment = environment
        hostingView?.inheritedEnvironment = environment
        hostingView?.environmentDidChange()
    }

    /// Lays the content out now, outside UIKit's layout pass (for tests and sizing).
    func _layoutNow() { hostingView?.layoutIfNeeded() }

    /// What the content asks of the system bars, through `statusBarHidden(_:)`, `persistentSystemOverlays(_:)` and
    /// `defersSystemGestures(on:)`.
    var _systemBars = _HostingSystemBars() {
        didSet {
            guard _systemBars != oldValue else { return }
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
            setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        }
    }

    open override var prefersStatusBarHidden: Bool { _systemBars.statusBarHidden ?? super.prefersStatusBarHidden }

    open override var prefersHomeIndicatorAutoHidden: Bool { _systemBars.overlaysHidden ?? super.prefersHomeIndicatorAutoHidden }

    open override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        _systemBars.deferredEdges ?? super.preferredScreenEdgesDeferringSystemGestures
    }
}

extension UIHostingController: _HostingSystemBarsOwner {}
