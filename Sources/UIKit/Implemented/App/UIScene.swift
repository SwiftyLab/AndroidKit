import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import UIKitPlatform
import Symbols
import DeveloperToolsSupport

@preconcurrency @MainActor open class UIScene: UIResponder {
    open private(set) var session: UISceneSession
    open var activationState: UIScene.ActivationState = .unattached
    private var _delegate: (any UISceneDelegate)?
    /// Strong, as on iOS: the scene owns its delegate.
    open var delegate: (any UISceneDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }
    open var title: String! = ""
    open var subtitle: String = ""

    public init(session: UISceneSession, connectionOptions: UIScene.ConnectionOptions) {
        self.session = session
        super.init()
        session._scene = self
    }

    public required init?(coder: NSCoder) {
        session = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
        super.init(coder: coder)
    }

    public override convenience init() {
        let config = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
        self.init(session: UISceneSession(role: .windowApplication, configuration: config), connectionOptions: UIScene.ConnectionOptions())
    }

    open override var next: UIResponder? { UIApplication.shared }

    open var activationConditions = UISceneActivationConditions()
    @preconcurrency @MainActor public var destructionConditions: Set<UIScene.DestructionCondition> = []
    open var pointerLockState: UIPointerLockState? { nil }
    open var systemProtectionManager: UIScene.SystemProtectionManager? { nil }
    open func completeStateRestoration() {}
    open func extendStateRestoration() {}

    /// Opens the URL in the app that handles it (see `UIApplication.open(_:options:completionHandler:)`).
    open func open(_ url: URL, options: UIScene.OpenExternalURLOptions?, completionHandler completion: ((Bool) -> Void)? = nil) {
        let opened = UIApplication.shared._open(url, nonBrowserOnly: options?.universalLinksOnly ?? false)
        if let completion { DispatchQueue.main.async { completion(opened) } }
    }

    nonisolated public static let didActivateNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneDidActivateNotification")
    nonisolated public static let didDisconnectNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneDidDisconnectNotification")
    nonisolated public static let didEnterBackgroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneDidEnterBackgroundNotification")
    nonisolated public static let systemProtectionDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneSystemProtectionDidChangeNotification")
    nonisolated public static let willConnectNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneWillConnectNotification")
    nonisolated public static let willDeactivateNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneWillDeactivateNotification")
    nonisolated public static let willEnterForegroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "UISceneWillEnterForegroundNotification")

    // MARK: @generated stubs begin UIScene
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIWindowScene: UIScene, UITraitChangeObservable, UITraitEnvironment {
    /// Held weakly, as on iOS (see UIApplication's).
    var _windows: [UIWindow] {
        get { _windowRefs.compactMap(\.window) }
        set { _windowRefs = newValue.map(_WeakWindow.init) }
    }
    private var _windowRefs: [_WeakWindow] = []
    open var windows: [UIWindow] { _windows }
    open var keyWindow: UIWindow? { _windows.first { $0.isKeyWindow } }
    open var screen: UIScreen { UIScreen.main }
    /// The screen's traits with the scene's `traitOverrides`.
    open var traitCollection: UITraitCollection { _madeTraitState.resolve(screen.traitCollection, style: .unspecified) }
    open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {}
    /// From the display's rotation (Android's `Display.getRotation()`).
    open var interfaceOrientation: UIInterfaceOrientation { _SystemEnvironment.interfaceOrientation }
    open var coordinateSpace: any UICoordinateSpace { screen.coordinateSpace }
    open var effectiveGeometry: UIWindowScene.Geometry {
        UIWindowScene.Geometry(_coordinateSpace: coordinateSpace, interfaceOrientation: interfaceOrientation,
                               locked: _OrientationLock.isLocked)
    }
    /// The app fills Android's window: full screen unless the system shows it in split screen or a freeform window.
    open var isFullScreen: Bool { screen.bounds.size == UIScreen.main.bounds.size }
    open var statusBarManager: UIStatusBarManager? { _statusBarManager }
    private lazy var _statusBarManager = UIStatusBarManager(_scene: self)
    /// Nil on a phone, as on iOS; on a pad, restrictions Android doesn't apply (it sizes the window itself).
    open var sizeRestrictions: UISceneSizeRestrictions? {
        traitCollection.userInterfaceIdiom == .pad ? _sizeRestrictions : nil
    }
    private lazy var _sizeRestrictions = UISceneSizeRestrictions()
    open var screenshotService: UIScreenshotService? { nil }
    open var focusSystem: UIFocusSystem? { _FocusEngine.system }
    open var windowingBehaviors: UISceneWindowingBehaviors? { nil }
    open var activityItemsConfigurationSource: (any UIActivityItemsConfigurationProviding)?
    open var closureConfirmation: UISceneClosureConfirmation?

    var _traitState: _TraitState?
    var _madeTraitState: _TraitState {
        if let state = _traitState { return state }
        let state = _TraitState()
        _traitState = state
        return state
    }
    /// The orientations `requestGeometryUpdate(_:)` last asked for.
    var _requestedOrientations: UIInterfaceOrientationMask?
    /// The frame (`_OrientationLock.frame`) the request was made in.
    var _requestFrame = 0

    public override init(session: UISceneSession, connectionOptions: UIScene.ConnectionOptions) {
        super.init(session: session, connectionOptions: connectionOptions)
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    /// `.iOS(interfaceOrientations:)` limits the orientations to those (and the app's and view controller's), and
    /// rotates the interface (Android's `Activity.setRequestedOrientation`) if it isn't in one of them. Mac
    /// preferences report `geometryRequestUnsupported`.
    open func requestGeometryUpdate(_ geometryPreferences: UIWindowScene.GeometryPreferences, errorHandler: ((any Error) -> Void)? = nil) {
        guard let preferences = geometryPreferences as? UIWindowScene.GeometryPreferences.iOS else {
            errorHandler?(UISceneError(.geometryRequestUnsupported))
            return
        }
        guard let mask = preferences.interfaceOrientations else { return }
        let supported = _OrientationLock.supportedOrientations(for: self, ignoringRequest: true)
        guard !mask.intersection(supported).isEmpty else {
            errorHandler?(UISceneError(.geometryRequestDenied))
            return
        }
        _requestedOrientations = mask
        _requestFrame = _OrientationLock.frame
        _OrientationLock.update(self, force: true)
    }

    // MARK: Traits

    @preconcurrency @MainActor public var traitOverrides: UITraitOverrides {
        get { _traitState?.overrides ?? UITraitOverrides() }
        set {
            _madeTraitState.overrides = newValue
            _TraitChanges.setNeedsUpdate()
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], action: Selector) -> any UITraitChangeRegistration {
        _madeTraitState.register(traits) { [weak self] previous in (self as? SelectorPerforming)?.perform(action, with: previous) }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges<TraitEnvironment>(_ traits: [UITrait], handler: @escaping UIWindowScene.TraitChangeHandler<TraitEnvironment>) -> any UITraitChangeRegistration where TraitEnvironment : UITraitEnvironment {
        _madeTraitState.register(traits) { [weak self] previous in
            if let environment = self as? TraitEnvironment { handler(environment, previous) }
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], target: Any, action: Selector) -> any UITraitChangeRegistration {
        let target = target as AnyObject
        return _madeTraitState.register(traits) { [weak target] previous in (target as? SelectorPerforming)?.perform(action, with: previous) }
    }

    @preconcurrency @MainActor public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        _traitState?.unregister(registration)
    }

    /// Tells the scene (and its delegate's geometry callback) when its traits changed.
    func _checkTraits(fallback: UITraitCollection?) {
        let state = _madeTraitState
        let current = traitCollection
        let before = state.reported ?? fallback
        state.reported = current
        guard let before, current._differs(from: before) else { return }
        current.performAsCurrent {
            traitCollectionDidChange(before)
            state.fireRegistrations(previous: before, current: current)
        }
    }

    // MARK: Display links

    @preconcurrency @MainActor public func displayLink(action: @escaping @Sendable (CADisplayLink) -> Void) -> CADisplayLink? {
        CADisplayLink(handler: action)
    }

    @discardableResult open func displayLink(target: Any, selector sel: Selector) -> CADisplayLink? {
        CADisplayLink(target: target, selector: sel)
    }

    // MARK: @generated stubs begin UIWindowScene
    // MARK: @generated stubs end
}

extension UIWindowScene {
    /// The scene's geometry at one moment.
    open class Geometry: NSObject {
        private let _coordinateSpace: any UICoordinateSpace
        private let _interfaceOrientation: UIInterfaceOrientation
        private let _locked: Bool

        init(_coordinateSpace: any UICoordinateSpace, interfaceOrientation: UIInterfaceOrientation, locked: Bool) {
            self._coordinateSpace = _coordinateSpace
            _interfaceOrientation = interfaceOrientation
            _locked = locked
            super.init()
        }

        open var coordinateSpace: any UICoordinateSpace { _coordinateSpace }
        open var interfaceOrientation: UIInterfaceOrientation { _interfaceOrientation }
        open var isInteractivelyResizing: Bool { false }
        open var isInterfaceOrientationLocked: Bool { _locked }
    }

    open class GeometryPreferences: NSObject {
    }
}

extension UIWindowScene.GeometryPreferences {
    open class iOS: UIWindowScene.GeometryPreferences {
        public var interfaceOrientations: UIInterfaceOrientationMask?

        public override init() { super.init() }
        public convenience init(interfaceOrientations: UIInterfaceOrientationMask) {
            self.init()
            self.interfaceOrientations = interfaceOrientations
        }
    }

    open class Mac: UIWindowScene.GeometryPreferences {
        public var systemFrame: CGRect?

        public override init() { super.init() }
        public convenience init(systemFrame: CGRect) {
            self.init()
            self.systemFrame = systemFrame
        }
    }
}

/// The status bar, as UIKit sees it: Android's status bar inset, which the app draws under.
@preconcurrency @MainActor open class UIStatusBarManager: NSObject {
    private weak var _scene: UIWindowScene?

    init(_scene scene: UIWindowScene) {
        _scene = scene
        super.init()
    }

    open var isStatusBarHidden: Bool { _SystemBars.current.statusBarHidden || statusBarFrame.height == 0 }
    open var statusBarFrame: CGRect { UIApplication._shared?._statusBarFrame ?? .zero }
    /// The top view controller's preference (through `childForStatusBarStyle`), else dark content in light
    /// mode and light content in dark mode.
    open var statusBarStyle: UIStatusBarStyle {
        // An app that makes its windows without a scene has them in none.
        Self._style(in: _scene?.keyWindow ?? _scene?.windows.first ?? _SystemBars.window)
    }

    static func _style(in window: UIWindow?) -> UIStatusBarStyle {
        // The root, or the presented controller that covers the screen or captures the status bar.
        var top = _SystemBars.appearanceController(in: window)
        // Containers hand the choice to the child they show (a navigation controller's top, a tab's).
        while let child = top?.childForStatusBarStyle, child !== top { top = child }
        let style = top?.preferredStatusBarStyle ?? .default
        if style != .default { return style }
        // The default follows that controller's interface style (its `overrideUserInterfaceStyle` too).
        return (top?.traitCollection ?? window?.traitCollection ?? UIScreen.main.traitCollection).userInterfaceStyle == .dark
            ? .lightContent : .darkContent
    }
}

/// Size limits for a resizable scene. Android sizes the app's window itself, so these are kept but not applied.
@preconcurrency @MainActor open class UISceneSizeRestrictions: NSObject {
    open var minimumSize: CGSize = .zero
    open var maximumSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    open var allowsFullScreen = true
}

extension UIScene {
    /// What the scene was connected with: the URL that launched the app, the shortcut chosen, the activity to
    /// restore.
    @preconcurrency @MainActor open class ConnectionOptions: NSObject {
        var _urlContexts: Set<UIOpenURLContext> = []
        var _shortcutItem: UIApplicationShortcutItem?
        var _userActivities: Set<NSUserActivity> = []
        var _sourceApplication: String?

        public override init() { super.init() }

        open var urlContexts: Set<UIOpenURLContext> { _urlContexts }
        open var shortcutItem: UIApplicationShortcutItem? { _shortcutItem }
        open var userActivities: Set<NSUserActivity> { _userActivities }
        open var handoffUserActivityType: String? { nil }
        open var sourceApplication: String? { _sourceApplication }
        open var notificationResponse: UNNotificationResponse? { nil }
        open var sceneAccessoryUserInfo: Any? { nil }
    }

    /// How a URL reached the app.
    @preconcurrency @MainActor open class OpenURLOptions: NSObject {
        let _sourceApplication: String?

        init(_sourceApplication: String?) {
            self._sourceApplication = _sourceApplication
            super.init()
        }

        open var sourceApplication: String? { _sourceApplication }
        open var annotation: Any? { nil }
        open var openInPlace: Bool { false }
        open var eventAttribution: UIEventAttribution? { nil }
    }

    @preconcurrency @MainActor open class OpenExternalURLOptions: NSObject {
        open var universalLinksOnly = false
        open var eventAttribution: UIEventAttribution?
    }
}

/// A URL the app was asked to open, with how it came.
@preconcurrency @MainActor open class UIOpenURLContext: NSObject {
    private let _url: URL
    private let _options: UIScene.OpenURLOptions

    init(_url url: URL, options: UIScene.OpenURLOptions) {
        _url = url
        _options = options
        super.init()
    }

    open var url: URL { _url }
    open var options: UIScene.OpenURLOptions { _options }
}

/// A Home Screen quick action: on Android, a dynamic launcher shortcut (see `UIApplication.shortcutItems`).
open class UIApplicationShortcutItem: NSObject {
    var _type: String
    var _localizedTitle: String
    var _localizedSubtitle: String?
    var _icon: UIApplicationShortcutIcon?
    var _userInfo: [String: any NSSecureCoding]?
    var _targetContentIdentifier: Any?

    public init(type: String, localizedTitle: String, localizedSubtitle: String?, icon: UIApplicationShortcutIcon?, userInfo: [String : any NSSecureCoding]? = nil) {
        _type = type
        _localizedTitle = localizedTitle
        _localizedSubtitle = localizedSubtitle
        _icon = icon
        _userInfo = userInfo
        super.init()
    }

    public convenience init(type: String, localizedTitle: String) {
        self.init(type: type, localizedTitle: localizedTitle, localizedSubtitle: nil, icon: nil, userInfo: nil)
    }

    public override init() {
        _type = ""
        _localizedTitle = ""
        super.init()
    }

    open var type: String { _type }
    open var localizedTitle: String { _localizedTitle }
    open var localizedSubtitle: String? { _localizedSubtitle }
    open var icon: UIApplicationShortcutIcon? { _icon }
    open var userInfo: [String : any NSSecureCoding]? { _userInfo }
    open var targetContentIdentifier: Any? { _targetContentIdentifier }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UIApplicationShortcutItem else { return false }
        return other._type == _type && other._localizedTitle == _localizedTitle && other._localizedSubtitle == _localizedSubtitle
    }

    open override var hash: Int { _type.hashValue }
}

open class UIMutableApplicationShortcutItem: UIApplicationShortcutItem {
    open override var type: String { get { _type } set { _type = newValue } }
    open override var localizedTitle: String { get { _localizedTitle } set { _localizedTitle = newValue } }
    open override var localizedSubtitle: String? { get { _localizedSubtitle } set { _localizedSubtitle = newValue } }
    open override var icon: UIApplicationShortcutIcon? { get { _icon } set { _icon = newValue } }
    open override var userInfo: [String : any NSSecureCoding]? { get { _userInfo } set { _userInfo = newValue } }
    open override var targetContentIdentifier: Any? { get { _targetContentIdentifier } set { _targetContentIdentifier = newValue } }
}

/// Keeps the interface in the orientations the app, the scene's geometry request and the top view controller
/// support, through Android's requested orientation. Nothing is requested until a view controller, the app or
/// a geometry request narrows the default (all but upside down on a phone, all on a pad).
@MainActor enum _OrientationLock {
    private static var applied: RequestedOrientation?
    static var needsUpdate = true

    static var isLocked: Bool {
        guard let applied else { return false }
        return applied != .unspecified && applied != .fullUser && applied != .user && applied != .fullSensor
    }

    /// The view controller whose orientations count: the root's topmost presented view controller, or the root.
    static func topViewController(_ scene: UIWindowScene?) -> UIViewController? {
        let window = scene?.keyWindow ?? UIApplication._shared?.keyWindow
        var top = window?.rootViewController
        // Only a presentation that covers the screen takes over the orientations, as on iOS: a sheet leaves
        // them with the view controller under it.
        while let presented = top?.presentedViewController, !presented.isBeingDismissed,
              presented.modalPresentationStyle == .fullScreen || presented.modalPresentationStyle == .overFullScreen {
            top = presented
        }
        return top
    }

    /// The orientations a view controller supports. A navigation or tab bar controller doesn't ask its top or
    /// selected view controller (as on iOS); its delegate's `navigationControllerSupportedInterfaceOrientations(_:)`
    /// or `tabBarControllerSupportedInterfaceOrientations(_:)` answers for it.
    static func orientations(of controller: UIViewController) -> UIInterfaceOrientationMask {
        if let navigation = controller as? UINavigationController, let delegate = navigation.delegate,
           let mask = _OptionalRequirement.probe({ delegate.navigationControllerSupportedInterfaceOrientations(navigation) }) {
            return mask
        }
        // Likewise a tab bar controller's delegate (`tabBarControllerSupportedInterfaceOrientations(_:)`).
        if let tabs = controller as? UITabBarController, let delegate = tabs.delegate,
           let mask = _OptionalRequirement.probe({ delegate.tabBarControllerSupportedInterfaceOrientations(tabs) }) {
            return mask
        }
        return controller.supportedInterfaceOrientations
    }

    static func supportedOrientations(for scene: UIWindowScene?, ignoringRequest: Bool = false) -> UIInterfaceOrientationMask {
        guard let app = UIApplication._shared else { return .all }
        let window = scene?.keyWindow ?? app.keyWindow
        var mask = app.supportedInterfaceOrientations(for: window)
        if let scene, let delegate = scene.delegate as? UIWindowSceneDelegate,
           let sceneMask = _OptionalRequirement.probe({ delegate.supportedInterfaceOrientations(for: scene) }) {
            mask.formIntersection(sceneMask)
        }
        if let top = topViewController(scene) {
            let vcMask = mask.intersection(orientations(of: top))
            if !vcMask.isEmpty { mask = vcMask }
        }
        if !ignoringRequest, let requested = scene?._requestedOrientations {
            let narrowed = mask.intersection(requested)
            if !narrowed.isEmpty { mask = narrowed }
        }
        return mask
    }

    static func requested(for mask: UIInterfaceOrientationMask) -> RequestedOrientation {
        switch mask {
        case .all: return .fullUser
        case .allButUpsideDown: return .unspecified
        case .portrait: return .portrait
        case .portraitUpsideDown: return .reversePortrait
        case [.portrait, .portraitUpsideDown]: return .userPortrait
        case .landscape: return .userLandscape
        case .landscapeRight: return .landscape
        case .landscapeLeft: return .reverseLandscape
        default: return .user
        }
    }

    /// Counts frames, so a geometry request can tell whether it was made in this turn of the run loop.
    private(set) static var frame = 0
    /// The top view controller at the last frame: a new one (presented, dismissed, a new root) re-reads the
    /// orientations, as iOS does when the top full-screen view controller changes.
    private static var lastTop: ObjectIdentifier?

    /// `setNeedsUpdateOfSupportedInterfaceOrientations()`: re-read the orientations at the next frame. A geometry
    /// request made before this turn ends then, as iOS's request is a one-time rotation rather than a lasting
    /// limit (so an app that widens its view controller's orientations and calls this is free to rotate again).
    static func setNeedsUpdate() {
        needsUpdate = true
        for case let scene as UIWindowScene in UIApplication._shared?._scenes ?? [] where scene._requestFrame < frame {
            scene._requestedOrientations = nil
        }
    }

    /// Applies the orientations now when something asked (`setNeedsUpdateOfSupportedInterfaceOrientations()`, a
    /// geometry request, activation, a new top view controller) or with `force`. UIKit calls it every frame.
    static func update(_ scene: UIWindowScene?, force: Bool = false) {
        if !force {
            let top = topViewController(scene).map(ObjectIdentifier.init)
            if top != lastTop {
                lastTop = top
                needsUpdate = true
                // A request made along with the change (in this turn) is for the new view controller.
                if let scene, scene._requestFrame < frame { scene._requestedOrientations = nil }
            }
            frame += 1
        }
        guard force || needsUpdate else { return }
        needsUpdate = false
        let target = requested(for: supportedOrientations(for: scene))
        // Untouched until something narrows the default, so the manifest's orientation stays in charge.
        if applied == nil && target == .unspecified { return }
        guard target != applied else { return }
        applied = target
        _SystemEnvironment.service?.setRequestedOrientation(target)
    }

    /// A recreated activity starts with the manifest's orientation again.
    static func reapply() {
        guard let applied else { return }
        _SystemEnvironment.service?.setRequestedOrientation(applied)
    }
}

@preconcurrency @MainActor open class UISceneSession: NSObject {
    open private(set) var role: UISceneSession.Role
    open private(set) var configuration: UISceneConfiguration
    open internal(set) var persistentIdentifier = UUID().uuidString
    weak var _scene: UIScene?
    open var scene: UIScene? { _scene }
    open var userInfo: [String: Any]?

    init(role: UISceneSession.Role, configuration: UISceneConfiguration) {
        self.role = role
        self.configuration = configuration
        super.init()
    }

    public required init?(coder: NSCoder) {
        role = .windowApplication
        configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
        super.init()
    }

    public override convenience init() {
        self.init(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
    }

    /// The activity the scene delegate's `stateRestorationActivity(for:)` gave when the app last went to the
    /// background; kept in the app's files directory, so the next launch after the system ended the app gets it.
    open var stateRestorationActivity: NSUserActivity?

    // MARK: @generated stubs begin UISceneSession
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UISceneConfiguration: NSObject {
    open private(set) var name: String?
    open private(set) var role: UISceneSession.Role
    open var delegateClass: AnyClass?
    open var sceneClass: AnyClass?

    public init(name: String?, sessionRole: UISceneSession.Role) {
        self.name = name
        role = sessionRole
        super.init()
    }

    public convenience init(name: String?) { self.init(name: name, sessionRole: .windowApplication) }
    public override convenience init() { self.init(name: nil, sessionRole: .windowApplication) }

    public required init?(coder: NSCoder) {
        role = .windowApplication
        super.init()
    }

    /// The storyboard whose initial view controller becomes the scene delegate's window at connection.
    open var storyboard: UIStoryboard?

    // MARK: @generated stubs begin UISceneConfiguration
    // MARK: @generated stubs end
}
