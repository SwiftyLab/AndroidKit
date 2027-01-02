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

// The focus system's public types. The engine that moves focus is in FocusEngine.swift.

/// The app's focus system. Android has one window scene, so there is one, which `focusSystem(for:)` returns for
/// any environment in a window; every instance reads and moves the same focus.
@preconcurrency @MainActor open class UIFocusSystem: NSObject {
    public static let animationCoordinatorUserInfoKey: String = "UIFocusUpdateAnimationCoordinatorKey"
    nonisolated public static let didUpdateNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIFocusDidUpdateNotification")
    public static let focusUpdateContextUserInfoKey: String = "UIFocusUpdateContextKey"
    nonisolated public static let movementDidFailNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIFocusMovementDidFailNotification")

    /// The focus system of the environment's window; nil while the environment isn't in one.
    @preconcurrency @MainActor public class func focusSystem(for environment: any UIFocusEnvironment) -> UIFocusSystem? {
        _FocusEngine.window(of: environment) == nil ? nil : _FocusEngine.system
    }

    public init?(for environment: any UIFocusEnvironment) {
        guard _FocusEngine.window(of: environment) != nil else { return nil }
        super.init()
    }

    public override init() { super.init() }

    /// The focused item, or nil when nothing has focus (the keyboard hasn't moved focus yet).
    open var focusedItem: (any UIFocusItem)? { _FocusEngine.focusedItem }

    /// Moves focus to the environment's preferred item at the next update, even when focus is elsewhere.
    open func requestFocusUpdate(to environment: any UIFocusEnvironment) { _FocusEngine.requestFocusUpdate(to: environment) }

    /// Performs a requested update now.
    open func updateFocusIfNeeded() { _FocusEngine.performPendingUpdate() }

    // MARK: @generated stubs begin UIFocusSystem
    // MARK: @generated stubs end
}

/// What a focus update changes: the item losing focus, the item gaining it, and the direction.
@preconcurrency @MainActor open class UIFocusUpdateContext: NSObject {
    private weak var _previous: AnyObject?
    private weak var _next: AnyObject?
    var _heading: UIFocusHeading = []

    public override init() { super.init() }

    func _configure(previous: (any UIFocusItem)?, next: (any UIFocusItem)?, heading: UIFocusHeading) {
        _previous = previous
        _next = next
        _heading = heading
    }

    open var previouslyFocusedItem: (any UIFocusItem)? { _previous as? any UIFocusItem }
    open var nextFocusedItem: (any UIFocusItem)? { _next as? any UIFocusItem }
    open var previouslyFocusedView: UIView? { _previous as? UIView }
    open var nextFocusedView: UIView? { _next as? UIView }
    /// The arrow or Tab that moved focus; empty for programmatic updates.
    open var focusHeading: UIFocusHeading { _heading }

    // MARK: @generated stubs begin UIFocusUpdateContext
    // MARK: @generated stubs end
}

/// The context a table view's delegate gets: the rows losing and gaining focus.
@preconcurrency @MainActor open class UITableViewFocusUpdateContext: UIFocusUpdateContext {
    var _previousIndexPath: IndexPath?
    var _nextIndexPath: IndexPath?
    open var previouslyFocusedIndexPath: IndexPath? { _previousIndexPath }
    open var nextFocusedIndexPath: IndexPath? { _nextIndexPath }

    // MARK: @generated stubs begin UITableViewFocusUpdateContext
    // MARK: @generated stubs end
}

/// The context a collection view's delegate gets: the items losing and gaining focus.
@preconcurrency @MainActor open class UICollectionViewFocusUpdateContext: UIFocusUpdateContext {
    var _previousIndexPath: IndexPath?
    var _nextIndexPath: IndexPath?
    open var previouslyFocusedIndexPath: IndexPath? { _previousIndexPath }
    open var nextFocusedIndexPath: IndexPath? { _nextIndexPath }

    // MARK: @generated stubs begin UICollectionViewFocusUpdateContext
    // MARK: @generated stubs end
}

/// Animations that run alongside a focus change: they start after every `didUpdateFocus(in:with:)` call,
/// in one animation.
@preconcurrency @MainActor open class UIFocusAnimationCoordinator: NSObject {
    private var animations: [() -> Void] = []
    private var focusing: [(any UIFocusAnimationContext) -> Void] = []
    private var unfocusing: [(any UIFocusAnimationContext) -> Void] = []
    private var completions: [() -> Void] = []

    public override init() { super.init() }

    open func addCoordinatedAnimations(_ animations: (() -> Void)?, completion: (() -> Void)? = nil) {
        if let animations { self.animations.append(animations) }
        if let completion { completions.append(completion) }
    }

    open func addCoordinatedFocusingAnimations(_ animations: ((any UIFocusAnimationContext) -> Void)?, completion: (() -> Void)? = nil) {
        if let animations { focusing.append(animations) }
        if let completion { completions.append(completion) }
    }

    open func addCoordinatedUnfocusingAnimations(_ animations: ((any UIFocusAnimationContext) -> Void)?, completion: (() -> Void)? = nil) {
        if let animations { unfocusing.append(animations) }
        if let completion { completions.append(completion) }
    }

    /// iOS's focus animations take about a fifth of a second.
    static let duration: TimeInterval = 0.2

    func _run() {
        let context = _FocusAnimationContext(duration: Self.duration)
        let (all, focusing, unfocusing, completions) = (animations, self.focusing, self.unfocusing, self.completions)
        animations = []; self.focusing = []; self.unfocusing = []; self.completions = []
        guard !(all.isEmpty && focusing.isEmpty && unfocusing.isEmpty) else {
            completions.forEach { $0() }
            return
        }
        UIView.animate(withDuration: Self.duration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            unfocusing.forEach { $0(context) }
            focusing.forEach { $0(context) }
            all.forEach { $0() }
        }, completion: { _ in completions.forEach { $0() } })
    }

    // MARK: @generated stubs begin UIFocusAnimationCoordinator
    // MARK: @generated stubs end
}

final class _FocusAnimationContext: NSObject, UIFocusAnimationContext {
    let duration: TimeInterval
    init(duration: TimeInterval) { self.duration = duration }
}

/// An invisible region focus can move into, which sends it on to its preferred environments: a way to reach
/// items no arrow points at directly.
@preconcurrency @MainActor open class UIFocusGuide: UILayoutGuide {
    open var isEnabled = true
    private var preferred: [_WeakFocusEnvironment] = []

    /// Where focus goes when it moves into the guide; empty sends it nowhere.
    open var preferredFocusEnvironments: [any UIFocusEnvironment]! {
        get { preferred.compactMap(\.value) }
        set { preferred = (newValue ?? []).map(_WeakFocusEnvironment.init) }
    }

    @available(*, deprecated, message: "Use preferredFocusEnvironments")
    open var preferredFocusedView: UIView? {
        get { preferredFocusEnvironments.first as? UIView }
        set { preferredFocusEnvironments = newValue.map { [$0] } ?? [] }
    }

    // MARK: @generated stubs begin UIFocusGuide
    // MARK: @generated stubs end
}

/// A focus environment held weakly, as UIKit holds a guide's.
final class _WeakFocusEnvironment {
    private weak var object: AnyObject?
    init(_ environment: any UIFocusEnvironment) { object = environment }
    @MainActor var value: (any UIFocusEnvironment)? { object as? any UIFocusEnvironment }
}

/// The halo drawn around the focused item: a ring in its tint color following a rectangle, a rounded
/// rectangle or a path (drawn along the path's bounds with the view's corner radius; see docs/uikit/limits.md).
open class UIFocusHaloEffect: UIFocusEffect {
    enum _Shape { case rect(CGRect), roundedRect(CGRect, CGFloat, CALayerCornerCurve), path(UIBezierPath) }
    var _shape: _Shape?

    public convenience init(rect: CGRect) {
        self.init()
        _shape = .rect(rect)
    }

    public convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat, curve: CALayerCornerCurve) {
        self.init()
        _shape = .roundedRect(rect, cornerRadius, curve)
    }

    public convenience init(path bezierPath: UIBezierPath) {
        self.init()
        _shape = .path(bezierPath)
    }

    /// The view the halo is clipped to; nil uses the item's nearest scroll view, or the window.
    open weak var containerView: UIView?
    /// The view the halo's shape is relative to; nil is the item.
    open weak var referenceView: UIView?
    open var position: UIFocusHaloEffect.Position = .automatic

    // MARK: @generated stubs begin UIFocusHaloEffect
    // MARK: @generated stubs end
}

/// tvOS's hint of a focus movement on a touch surface. Android has no such remote, so the focus system never
/// hints: `didHintFocusMovement(_:)` isn't called, and a hint reads as no movement.
open class UIFocusMovementHint: NSObject {
    open var movementDirection: CGVector { .zero }
    open var perspectiveTransform: CATransform3D { CATransform3DIdentity }
    open var rotation: CGVector { .zero }
    open var translation: CGVector { .zero }
    open var interactionTransform: CATransform3D { CATransform3DIdentity }

    // MARK: @generated stubs begin UIFocusMovementHint
    // MARK: @generated stubs end
}

extension UIFocusEnvironment {
    /// Whether `environment` is this one or inside it (through `parentFocusEnvironment`).
    @preconcurrency @MainActor public func contains(_ environment: any UIFocusEnvironment) -> Bool {
        _FocusEngine.environment(self, contains: environment)
    }
}

extension UIFocusItem {
    /// Whether the focus system has focused this item.
    @preconcurrency @MainActor public var isFocused: Bool { _FocusEngine.focusedItem === self }
}
