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

// The scene API around activation, destruction, windowing and placement. Android shows an app in one
// window, as an iPhone does: `UIApplication.supportsMultipleScenes` is false, so requests for another scene
// fail with `UISceneError.multipleScenesNotSupported` (UISceneErrorDomain), activation interactions and
// actions never open one, and the windowing and screenshot options are kept without any visible effect.

public var UISceneErrorDomain: String { UISceneError.errorDomain }

/// Bridged to NSError, a scene error has the scene error domain and its code's raw value, as on iOS.
extension UISceneError: CustomNSError {
    public var errorCode: Int { code.rawValue }
}

extension UIScene {
    /// What a request to activate a scene asks for. Kept: Android has one scene, so no other scene is
    /// activated (see `UIApplication.activateSceneSession(for:errorHandler:)`).
    @preconcurrency @MainActor open class ActivationRequestOptions: NSObject {
        public override init() { super.init() }
        open var requestingScene: UIScene?
    }

    /// When the system may destroy a scene (iOS 26's destruction conditions).
    public struct DestructionCondition: Hashable, Equatable, Sendable {
        let _name: String
        init(_name: String) { self._name = _name }
        public var description: String { _name }
    }

    /// iOS 18's locked and hidden apps. Android has no per-app authentication the app can read: off.
    @preconcurrency @MainActor open class SystemProtectionManager: NSObject {
        public override init() { super.init() }
        open var isUserAuthenticationEnabled: Bool { false }
    }
}

extension UIWindowScene {
    /// A menu action that would open a new window. Android has one window per app (as an iPhone has), so
    /// performing it asks its configuration provider and opens nothing.
    open class ActivationAction: UIAction {
        @preconcurrency @MainActor public convenience init(title: String? = nil, subtitle: String? = nil, image: UIImage? = nil, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], alternate: UIAction? = nil, _ configuration: @escaping UIWindowScene.ActivationAction.ConfigurationProvider) {
            let box = _WeakBox<UIWindowScene.ActivationAction>()
            self.init(title: title ?? "", subtitle: subtitle, image: image, identifier: identifier, discoverabilityTitle: discoverabilityTitle,
                      attributes: attributes, state: .off) { _ in
                guard let action = box.value else { return }
                if let made = configuration(action) {
                    UIApplication.shared.activateSceneSession(for: UISceneSessionActivationRequest(userActivity: made.userActivity, options: made.options))
                }
            }
            box.value = self
            _alternate = alternate
        }
        var _alternate: UIAction?
    }

    /// What a scene activation (from an interaction or action) opens.
    open class ActivationConfiguration: NSObject {
        let _userActivity: NSUserActivity
        public init(userActivity: NSUserActivity) {
            _userActivity = userActivity
            super.init()
        }
        public convenience init(userActivity: NSUserActivity, options: UIWindowScene.ActivationRequestOptions? = nil, preview: UITargetedPreview? = nil) {
            self.init(userActivity: userActivity)
            self.options = options
            self.preview = preview
        }
        open var options: UIWindowScene.ActivationRequestOptions?
        open var preview: UITargetedPreview?
        open var userActivity: NSUserActivity { _userActivity }
    }

    /// The pinch-to-open-a-window interaction. A device that can't show another window never begins it, so
    /// neither its configuration provider nor its error handler runs.
    @preconcurrency @MainActor open class ActivationInteraction: NSObject, UIInteraction {
        let _provider: UIWindowScene.ActivationInteraction.ConfigurationProvider
        let _errorHandler: (any Error) -> Void
        public init(_ configurationProvider: @escaping UIWindowScene.ActivationInteraction.ConfigurationProvider, errorHandler: @escaping (any Error) -> Void) {
            _provider = configurationProvider
            _errorHandler = errorHandler
            super.init()
        }
        public override convenience init() { self.init({ _, _ in nil }, errorHandler: { _ in }) }
        open func willMove(to view: UIView?) {}
        open func didMove(to view: UIView?) { _view = view }
        private weak var _view: UIView?
        open var view: UIView? { _view }
    }

    /// Options for activating a window scene: kept, as no other scene is activated.
    open class ActivationRequestOptions: UIScene.ActivationRequestOptions {
        @preconcurrency @MainActor public var placement: (any UIWindowScenePlacement)?
        open var preferredPresentationStyle: UIWindowScene.PresentationStyle = .automatic
    }

    /// The window controls' style on iPad and Mac. Android draws its own (or none), so it's kept only.
    open class WindowingControlStyle: NSObject {
        let _name: String
        init(_name: String) { self._name = _name; super.init() }
        public override convenience init() { self.init(_name: "automatic") }
        open class var automatic: UIWindowScene.WindowingControlStyle { UIWindowScene.WindowingControlStyle(_name: "automatic") }
        open class var minimal: UIWindowScene.WindowingControlStyle { UIWindowScene.WindowingControlStyle(_name: "minimal") }
        open class var unified: UIWindowScene.WindowingControlStyle { UIWindowScene.WindowingControlStyle(_name: "unified") }
        open override func isEqual(_ object: Any?) -> Bool { (object as? UIWindowScene.WindowingControlStyle)?._name == _name }
        open override var hash: Int { _name.hashValue }
    }
}

/// A request to activate a scene session. Android can't show another scene, so
/// `UIApplication.activateSceneSession(for:errorHandler:)` reports `multipleScenesNotSupported` for it.
public struct UISceneSessionActivationRequest: Hashable, Equatable {
    private let _role: UISceneSession.Role
    private let _session: UISceneSession?
    public var userActivity: NSUserActivity?
    public var options: UIScene.ActivationRequestOptions?

    public init(role: UISceneSession.Role = .windowApplication, userActivity: NSUserActivity? = nil, options: UIScene.ActivationRequestOptions? = nil) {
        _role = role
        _session = nil
        self.userActivity = userActivity
        self.options = options
    }

    public init(session: UISceneSession, userActivity: NSUserActivity? = nil, options: UIScene.ActivationRequestOptions? = nil) {
        _role = MainActor.assumeIsolated { session.role }
        _session = session
        self.userActivity = userActivity
        self.options = options
    }

    public var role: UISceneSession.Role { _role }
    public var session: UISceneSession? { _session }

    public static func == (a: Self, b: Self) -> Bool {
        a._role == b._role && a._session === b._session && a.userActivity === b.userActivity && a.options === b.options
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(_role)
        hasher.combine(_session.map(ObjectIdentifier.init))
        hasher.combine(userActivity.map(ObjectIdentifier.init))
        hasher.combine(options.map(ObjectIdentifier.init))
    }
}

/// Which target content a scene can and prefers to activate for. With one scene, it always activates for
/// everything; the predicates are kept.
@preconcurrency @MainActor open class UISceneActivationConditions: NSObject {
    public override init() { super.init() }
    public required init?(coder aDecoder: NSCoder) { super.init() }
    /// TRUEPREDICATE by default, as on iOS.
    open var canActivateForTargetContentIdentifierPredicate = NSPredicate(value: true)
    /// FALSEPREDICATE by default, as on iOS.
    open var prefersToActivateForTargetContentIdentifierPredicate = NSPredicate(value: false)
}

/// The alert a Mac or iPad window shows before it closes. Android's windows aren't closed by the user apart
/// from the app, so it's kept and never shown.
@preconcurrency @MainActor open class UISceneClosureConfirmation: NSObject {
    var _title: String?
    var _message: String?
    var _actions: [UIAlertAction] = []
    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }
    public convenience init(title: String?, message: String?, actions: [UIAlertAction]) {
        self.init()
        _title = title
        _message = message
        _actions = actions
    }
}

/// Whether a Mac or iPad window can be closed or minimized. Android's window has no such controls: kept only
/// (`UIWindowScene.windowingBehaviors` is nil, as on iPhone).
@preconcurrency @MainActor open class UISceneWindowingBehaviors: NSObject {
    public override init() { super.init() }
    open var isClosable = true
    open var isMiniaturizable = true
}

@preconcurrency @MainActor open class UIWindowSceneDestructionRequestOptions: UISceneDestructionRequestOptions {
    /// How the window goes away when the app's scene is destroyed. Android animates its task itself.
    open var windowDismissalAnimation: UIWindowScene.DismissalAnimation = .standard
}

/// Dragging a window by its content (iPadOS 26). Android's window doesn't move, so the interaction's gesture
/// never begins.
@preconcurrency @MainActor open class UIWindowSceneDragInteraction: NSObject, UIInteraction {
    private let _gesture: UIGestureRecognizer = {
        let g = UIPanGestureRecognizer()
        g.isEnabled = false
        return g
    }()
    private weak var _view: UIView?
    public override init() { super.init() }
    /// A recognizer that never recognizes, for apps that make theirs wait for it to fail.
    open var gestureForFailureRelationships: UIGestureRecognizer { _gesture }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }
    open var view: UIView? { _view }
}

public protocol UIWindowScenePlacement: Hashable {}

extension UIWindowScenePlacement where Self == UIWindowSceneProminentPlacement {
    public static func prominent() -> Self { UIWindowSceneProminentPlacement() }
}

extension UIWindowScenePlacement where Self == UIWindowSceneStandardPlacement {
    public static func standard() -> Self { UIWindowSceneStandardPlacement() }
}

/// Where a new window would go. Kept in activation options, as no new window opens.
public struct UIWindowSceneProminentPlacement: Hashable, Equatable, UIWindowScenePlacement {
    public init() {}
    public static func prominent() -> Self { Self() }
}

public struct UIWindowSceneStandardPlacement: Hashable, Equatable, UIWindowScenePlacement {
    public init() {}
    public static func standard() -> Self { Self() }
}

/// Full-page screenshots as PDF. Android's screenshots are images the app never hears about, so a window
/// scene has no service (`UIWindowScene.screenshotService` is nil, as on a device without the feature) and
/// a service made by hand never asks its delegate.
@preconcurrency @MainActor open class UIScreenshotService: NSObject {
    public override init() { super.init() }
    open weak var delegate: (any UIScreenshotServiceDelegate)?
    weak var _windowScene: UIWindowScene?
    open var windowScene: UIWindowScene? { _windowScene }
}

/// Scene accessories (the camera capture extension's scene, external displays without interaction).
/// Android offers neither: registrations made for them are never available.
@preconcurrency @MainActor open class UISceneAccessory: NSObject {
    var _configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
    var _userInfo: Any?
    var _kind = "none"
    public required override init() { super.init() }
    static func _make(_ kind: String, _ configuration: UISceneConfiguration, _ userInfo: Any?) -> Self {
        let a = Self()
        a._kind = kind
        a._configuration = configuration
        a._userInfo = userInfo
        return a
    }
    @discardableResult open class func cameraCapture(sceneConfiguration: UISceneConfiguration) -> Self {
        _make("cameraCapture", sceneConfiguration, nil)
    }
    @discardableResult open class func cameraCapture(sceneConfiguration: UISceneConfiguration, userInfo: Any) -> Self {
        _make("cameraCapture", sceneConfiguration, userInfo)
    }
    @discardableResult open class func externalNonInteractive(sceneConfiguration: UISceneConfiguration) -> Self {
        _make("externalNonInteractive", sceneConfiguration, nil)
    }
    @discardableResult open class func externalNonInteractive(sceneConfiguration: UISceneConfiguration, userInfo: Any) -> Self {
        _make("externalNonInteractive", sceneConfiguration, userInfo)
    }
}

/// A view controller's registration of a scene accessory: never available on Android.
@preconcurrency @MainActor open class UISceneAccessoryRegistration: NSObject {
    let _accessory: UISceneAccessory?
    init(_accessory accessory: UISceneAccessory?) {
        _accessory = accessory
        super.init()
    }
    public override convenience init() { self.init(_accessory: nil) }
    open var isAvailable: Bool { false }
    open var isEnabled = true
}

/// A weak reference, for closures made before the object they refer to.
final class _WeakBox<T: AnyObject> {
    weak var value: T?
    init(_ value: T? = nil) { self.value = value }
}

/// The URL string that opens the app's notification settings (Android's app notification settings page).
nonisolated public var UIApplicationOpenNotificationSettingsURLString: String { UIApplication.openNotificationSettingsURLString }

/// The current device's idiom, as `UIDevice.current.userInterfaceIdiom`.
@discardableResult public func UI_USER_INTERFACE_IDIOM() -> UIUserInterfaceIdiom {
    guard Thread.isMainThread else { return .phone }
    return MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom }
}
