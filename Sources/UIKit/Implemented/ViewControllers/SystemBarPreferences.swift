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

/// The view controller preferences that reach Android's system bars (`SystemBarsService`), checked every frame
/// like the status bar's content color, so pushes, presentations and the `setNeedsUpdateOf…` calls all take
/// effect at the next frame:
///
/// - `prefersStatusBarHidden` hides the status bar.
/// - `prefersHomeIndicatorAutoHidden` hides the navigation bar (gesture handle) until a swipe from the edge
///   shows it for a moment: Android's immersive mode.
/// - `preferredScreenEdgesDeferringSystemGestures` keeps the back gesture off the left and right edges
///   (gesture exclusion); Android can't defer the top or bottom edge.
///
/// Each is read from the controller that owns it, as on iOS: the key window's root, then each presented
/// controller that is full screen or sets `modalPresentationCapturesStatusBarAppearance`, then down the
/// `childFor…` chain.
@MainActor enum _SystemBars {
    struct State: Equatable {
        var statusBarHidden = false
        var navigationBarHidden = false
        var deferredEdges: UIRectEdge = []
        var size: CGSize = .zero
    }

    /// What Android was last told.
    private(set) static var applied = State()
    private static var appliedOnce = false
    /// Whether Android may have forgotten what it was told (see `reapply()`).
    private static var mayBeReset = false
    /// What the app's preferences say now (the last update's), for `UIStatusBarManager`.
    private(set) static var current = State()

    static var service: (any SystemBarsService)? {
        SystemBarsServices.override ?? (Platforms.current as? any SystemBarsServiceProviding)?.systemBars
    }

    /// The window whose controllers decide.
    static var window: UIWindow? {
        guard let app = UIApplication._shared else { return nil }
        return app.keyWindow ?? app.windows.first { !$0.isHidden }
    }

    /// The controller that owns the status bar's appearance: the root, then presented controllers that cover
    /// the screen or capture the status bar.
    static func appearanceController(in window: UIWindow?) -> UIViewController? {
        guard let root = window?.rootViewController else { return nil }
        var owner = root, vc = root
        while let presented = vc.presentedViewController, presented !== vc {
            vc = presented
            let style = presented.presentationController?.presentationStyle ?? presented.modalPresentationStyle
            if style == .fullScreen || style == .overFullScreen || presented.modalPresentationCapturesStatusBarAppearance {
                owner = presented
            }
        }
        return owner
    }

    private static func follow(_ start: UIViewController?, _ child: (UIViewController) -> UIViewController?) -> UIViewController? {
        var vc = start
        var steps = 0
        // A navigation controller defers to its top view controller, as on iOS.
        func step(_ vc: UIViewController) -> UIViewController? { child(vc) ?? (vc as? UINavigationController)?.topViewController }
        while let current = vc, let next = step(current), next !== current, steps < 64 { vc = next; steps += 1 }
        return vc
    }

    static func evaluate() -> State {
        let window = window
        let owner = appearanceController(in: window)
        var state = State()
        state.statusBarHidden = follow(owner) { $0.childForStatusBarHidden }?.prefersStatusBarHidden
            ?? (UIApplication._shared?.isStatusBarHidden ?? false)
        state.navigationBarHidden = follow(owner) { $0.childForHomeIndicatorAutoHidden }?.prefersHomeIndicatorAutoHidden ?? false
        let edges = follow(owner) { $0.childForScreenEdgesDeferringSystemGestures }?.preferredScreenEdgesDeferringSystemGestures ?? []
        // Android can only keep the back gesture off the side edges.
        state.deferredEdges = edges.intersection([.left, .right])
        state.size = state.deferredEdges.isEmpty ? .zero : (window?.bounds.size ?? .zero)
        return state
    }

    /// Tells Android what changed (UIKit calls it every frame).
    static func update() {
        let state = evaluate()
        current = state
        guard let service else { return }
        /// Whether Android has something else now: what it was told last, or the defaults if it was reset.
        func differs<T: Equatable>(_ value: KeyPath<State, T>) -> Bool {
            state[keyPath: value] != applied[keyPath: value] || mayBeReset && state[keyPath: value] != State()[keyPath: value]
        }
        if !appliedOnce || differs(\.statusBarHidden) { service.setStatusBarHidden(state.statusBarHidden) }
        if !appliedOnce || differs(\.navigationBarHidden) { service.setNavigationBarHidden(state.navigationBarHidden) }
        if differs(\.deferredEdges) || differs(\.size) {
            // Right to left swaps the sides: `.left` and `.right` are physical edges on iOS too.
            service.setSystemGestureExclusion(left: state.deferredEdges.contains(.left), right: state.deferredEdges.contains(.right))
        }
        applied = state
        appliedOnce = true
        mayBeReset = false
    }

    /// The activity may be new, with its bars and gestures at their defaults, or the same one, with what it was
    /// told: what differs from either is sent at the next update.
    static func reapply() { mayBeReset = true }

    /// Starts from scratch (tests).
    static func _reset() {
        applied = State()
        current = State()
        appliedOnce = false
        mayBeReset = false
    }
}

/// `UIDevice.playInputClick()`: the system's key click, played (as on iOS) only while a visible input view or
/// input accessory view of the first responder adopts `UIInputViewAudioFeedback` and enables input clicks.
/// Android's own touch-sound setting decides whether it's heard.
@MainActor enum _InputClick {
    static func play() {
        guard let first = UIResponder._firstResponder else { return }
        let views = [first.inputView, first.inputAccessoryView].compactMap { $0 }
        let enabled = views.contains { view in
            var v: UIView? = view
            while let current = v {
                if let feedback = current as? any UIInputViewAudioFeedback, feedback.enableInputClicksWhenVisible { return true }
                v = current.superview
            }
            return false
        }
        guard enabled else { return }
        _SystemBars.service?.playInputClick()
    }
}
