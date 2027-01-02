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

@preconcurrency @MainActor open class UIWindow: UIView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        _windowSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _windowSetup()
    }

    public init(windowScene: UIWindowScene) {
        super.init(frame: windowScene.screen.bounds)
        _windowSetup()
        self.windowScene = windowScene
    }

    public convenience init() { self.init(frame: UIScreen.main.bounds) }

    private func _windowSetup() {
        // Windows start hidden, as on iOS; `makeKeyAndVisible()` shows them.
        super.isHidden = true
        // An appearance proxy isn't one of the app's windows.
        if _Appearance.isMakingProxy { return }
        UIApplication._shared?._windows.append(self)
    }

    /// Whether the window tracks the screen's size (it does unless given another frame).
    var _fillsScreen: Bool { frame.size == UIScreen.main.bounds.size || frame.size == .zero }

    open var screen: UIScreen = .main

    private weak var _windowScene: UIWindowScene?
    open var windowScene: UIWindowScene? {
        get { _windowScene }
        set {
            guard newValue !== _windowScene else { return }
            _windowScene?._windows.removeAll { $0 === self }
            _windowScene = newValue
            newValue?._windows.append(self)
            if let scene = newValue { screen = scene.screen }
            if frame.size == .zero { frame = UIScreen.main.bounds }
            // A window moved to another scene takes that scene's traits and size.
            if newValue != nil, _fillsScreen { frame = screen.bounds }
            _setNeedsLayoutRecursively()
        }
    }

    open var windowLevel: UIWindow.Level = .normal

    open override var next: UIResponder? { _windowScene ?? UIApplication._shared }

    open override var isHidden: Bool {
        get { super.isHidden }
        set {
            guard newValue != super.isHidden else { return }
            if !newValue { _rootViewController?._beginAppearance(true) } else { _rootViewController?._beginAppearance(false) }
            super.isHidden = newValue
            if !newValue { _rootViewController?._endAppearance() } else { _rootViewController?._endAppearance() }
            NotificationCenter.default.post(name: newValue ? UIWindow.didBecomeHiddenNotification : UIWindow.didBecomeVisibleNotification, object: self)
            // A hidden key window hands key status to the frontmost visible window, as on iOS.
            if newValue, isKeyWindow {
                _resignKeyStatus()
                let next = UIApplication._shared?.windows.reversed().first { !$0.isHidden && $0 !== self && $0.canBecomeKey }
                next?.makeKey()
            }
            _TintDimming.refresh()
        }
    }

    // MARK: Root view controller

    private var _rootViewController: UIViewController?
    open var rootViewController: UIViewController? {
        get { _rootViewController }
        set {
            guard newValue !== _rootViewController else { return }
            let old = _rootViewController
            let visible = !isHidden
            if visible { old?._beginAppearance(false) }
            old?.viewIfLoaded?.removeFromSuperview()
            if visible { old?._endAppearance() }
            _rootViewController = newValue
            guard let vc = newValue else { return }
            if visible { vc._beginAppearance(true) }
            let view = vc.view!
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
            if visible { vc._endAppearance() }
        }
    }

    // MARK: Key window

    open private(set) var isKeyWindow = false
    open var canBecomeKey: Bool { true }

    open func makeKey() {
        guard !isKeyWindow else { return }
        for w in UIApplication._shared?._windows ?? [] where w !== self && w.isKeyWindow { w._resignKeyStatus() }
        isKeyWindow = true
        becomeKey()
        NotificationCenter.default.post(name: UIWindow.didBecomeKeyNotification, object: self)
        _Accelerometer.windowBecameKey()
    }

    func _resignKeyStatus() {
        guard isKeyWindow else { return }
        isKeyWindow = false
        resignKey()
        NotificationCenter.default.post(name: UIWindow.didResignKeyNotification, object: self)
    }

    open func makeKeyAndVisible() {
        if _fillsScreen { frame = screen.bounds }
        makeKey()
        isHidden = false
    }

    /// Called after the window becomes key; subclasses override it (calling super), as on iOS.
    open func becomeKey() {}
    /// Called after the window stops being key; don't call it to resign (make another window key instead).
    open func resignKey() {}

    /// Delivers touches: to the gesture recognizers on the touched views, then to the views themselves.
    open func sendEvent(_ event: UIEvent) {
        _TouchRouter.shared.deliver(event, in: self)
    }

    var _safeAreaInsets: UIEdgeInsets {
        guard _fillsScreen else { return .zero }
        return screen._safeAreaInsets
    }

    func _setNeedsLayoutRecursively() {
        func mark(_ v: UIView) {
            v.setNeedsLayout()
            for s in v.subviews { mark(s) }
        }
        mark(self)
    }

    // MARK: Other members

    /// Stored; only Mac Catalyst windows resize to fit their content, so it changes nothing here.
    open var canResizeToFitContent: Bool = false

    /// Window coordinates are screen coordinates offset by the window's frame (windows aren't transformed).
    @discardableResult open func convert(_ point: CGPoint, to window: UIWindow?) -> CGPoint {
        let onScreen = CGPoint(x: point.x + frame.minX - bounds.minX, y: point.y + frame.minY - bounds.minY)
        guard let window else { return onScreen }
        return CGPoint(x: onScreen.x - window.frame.minX + window.bounds.minX, y: onScreen.y - window.frame.minY + window.bounds.minY)
    }
    @discardableResult open func convert(_ point: CGPoint, from window: UIWindow?) -> CGPoint {
        let onScreen = window.map { $0.convert(point, to: nil as UIWindow?) } ?? point
        return CGPoint(x: onScreen.x - frame.minX + bounds.minX, y: onScreen.y - frame.minY + bounds.minY)
    }
    @discardableResult open func convert(_ rect: CGRect, to window: UIWindow?) -> CGRect {
        CGRect(origin: convert(rect.origin, to: window), size: rect.size)
    }
    @discardableResult open func convert(_ rect: CGRect, from window: UIWindow?) -> CGRect {
        CGRect(origin: convert(rect.origin, from: window), size: rect.size)
    }

    private var _aspectFitGuide: _AspectFitLayoutGuide?
    /// A guide inside the safe area with the aspect ratio it's given, centered (the safe area when it's 0).
    open var safeAreaAspectFitLayoutGuide: any UILayoutGuide & UILayoutGuideAspectFitting {
        if let guide = _aspectFitGuide { return guide }
        let guide = _AspectFitLayoutGuide()
        _aspectFitGuide = guide
        guide._install(in: self)
        return guide
    }

    private var _undoManager: UndoManager?
    /// Each window has an undo manager, which the responders in it share unless they provide their own.
    open override var undoManager: UndoManager? {
        if let manager = _undoManager { return manager }
        let manager = UndoManager()
        _undoManager = manager
        return manager
    }

    // MARK: @generated stubs begin UIWindow
    nonisolated public static let didBecomeHiddenNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIWindowDidBecomeHiddenNotification")
    nonisolated public static let didBecomeKeyNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIWindowDidBecomeKeyNotification")
    nonisolated public static let didBecomeVisibleNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIWindowDidBecomeVisibleNotification")
    nonisolated public static let didResignKeyNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIWindowDidResignKeyNotification")
    // MARK: @generated stubs end
}
