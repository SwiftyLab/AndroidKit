import Foundation
import QuartzCore
import UIKit

/// What a GLKViewController asks before each frame.
@preconcurrency @MainActor public protocol GLKViewControllerDelegate: NSObjectProtocol {
    /// Updates what the next frame draws (`timeSinceLastUpdate` says how long since the last update).
    func glkViewControllerUpdate(_ controller: GLKViewController)
    /// The controller is about to pause (true) or resume (false) its frames.
    func glkViewController(_ controller: GLKViewController, willPause pause: Bool)
}

extension GLKViewControllerDelegate {
    public func glkViewController(_ controller: GLKViewController, willPause pause: Bool) {}
}

/// A view controller that redraws its GLKView every frame, at `framesPerSecond`, while its view is on screen and it
/// isn't paused: it asks the delegate (or its own `update` selector, for a `SelectorResponding` subclass) to update,
/// then has the view display. Its view is a GLKView whose delegate is the controller, so a subclass draws by
/// overriding `glkView(_:drawIn:)`. The frames come from a CADisplayLink, which Android's vsync drives.
@preconcurrency @MainActor open class GLKViewController: UIViewController, GLKViewDelegate {
    open weak var delegate: (any GLKViewControllerDelegate)?

    /// The rate the controller asks for; it runs at the nearest rate the display can keep (`framesPerSecond`).
    open var preferredFramesPerSecond = 30 {
        didSet { _link?.preferredFramesPerSecond = framesPerSecond }
    }

    /// The rate frames come at: the display's rate divided by a whole number, the highest such rate no higher than
    /// `preferredFramesPerSecond`.
    open var framesPerSecond: Int {
        let display = max(1, UIScreen.main.maximumFramesPerSecond)
        guard preferredFramesPerSecond > 0, preferredFramesPerSecond < display else { return display }
        let divisor = Int((Double(display) / Double(preferredFramesPerSecond)).rounded(.up))
        return display / max(1, divisor)
    }

    /// Stops (true) or restarts (false) the frames; the delegate hears of it first.
    open var isPaused = false {
        willSet {
            if newValue != isPaused { delegate?.glkViewController(self, willPause: newValue) }
        }
        didSet {
            guard oldValue != isPaused else { return }
            if !isPaused { _resumed(at: CACurrentMediaTime()) }
            _updateLink()
        }
    }

    /// Frames drawn since the controller first resumed.
    open private(set) var framesDisplayed = 0
    open var timeSinceFirstResume: TimeInterval { _firstResume.map { CACurrentMediaTime() - $0 } ?? 0 }
    open var timeSinceLastResume: TimeInterval { _lastResume.map { CACurrentMediaTime() - $0 } ?? 0 }
    /// How long before this update the previous one ran (0 for the first).
    open private(set) var timeSinceLastUpdate: TimeInterval = 0
    /// How long before this draw the previous one ran (0 for the first).
    open private(set) var timeSinceLastDraw: TimeInterval = 0
    /// Whether the controller pauses when the app stops being active.
    open var pauseOnWillResignActive = true
    /// Whether the controller resumes when the app becomes active again.
    open var resumeOnDidBecomeActive = true

    private var _link: CADisplayLink?
    private var _appearing = false
    private var _firstResume: CFTimeInterval?
    private var _lastResume: CFTimeInterval?
    private var _lastUpdate: CFTimeInterval?
    private var _lastDraw: CFTimeInterval?
    private var _observers: [NSObjectProtocol] = []

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _observeApp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _observeApp()
    }

    deinit {
        let link = _link, observers = _observers
        nonisolated(unsafe) let work = {
            link?.invalidate()
            for o in observers { NotificationCenter.default.removeObserver(o) }
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async { work() } }
    }

    private func _observeApp() {
        let center = NotificationCenter.default
        _observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.pauseOnWillResignActive else { return }
                self._setPaused(true)
            }
        })
        _observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.resumeOnDidBecomeActive else { return }
                self._setPaused(false)
            }
        })
    }

    private func _setPaused(_ paused: Bool) {
        if paused != isPaused { isPaused = paused }
    }

    // MARK: The view

    /// Makes a GLKView filling the screen, unless the storyboard or nib gave the controller its view.
    open override func loadView() {
        super.loadView()
        if let plain = viewIfLoaded, type(of: plain) == UIView.self, plain.subviews.isEmpty {
            view = GLKView(frame: plain.frame)
        }
        (viewIfLoaded as? GLKView).map { if $0.delegate == nil { $0.delegate = self } }
    }

    /// Draws a frame of the controller's view. Override it to draw; the default draws nothing.
    open func glkView(_ view: GLKView, drawIn rect: CGRect) {}

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        _appearing = true
        if _firstResume == nil, !isPaused { _resumed(at: CACurrentMediaTime()) }
        _updateLink()
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        _appearing = false
        _updateLink()
    }

    // MARK: Frames

    private func _resumed(at time: CFTimeInterval) {
        if _firstResume == nil { _firstResume = time }
        _lastResume = time
        _lastUpdate = nil
        _lastDraw = nil
    }

    private func _updateLink() {
        let running = _appearing && !isPaused
        if running {
            if _link == nil {
                let link = CADisplayLink { [weak self] link in
                    MainActor.assumeIsolated { self?._frame(at: link.timestamp) }
                }
                link.preferredFramesPerSecond = framesPerSecond
                link.add(to: .main, forMode: .common)
                _link = link
            }
            _link?.isPaused = false
        } else {
            _link?.isPaused = true
        }
    }

    /// One frame: update, then display.
    func _frame(at time: CFTimeInterval) {
        timeSinceLastUpdate = _lastUpdate.map { time - $0 } ?? 0
        _lastUpdate = time
        if let delegate {
            delegate.glkViewControllerUpdate(self)
        } else if let target = self as? any SelectorResponding, target.responds(to: Selector("update")) {
            target.perform(Selector("update"), with: nil)
        }
        timeSinceLastDraw = _lastDraw.map { time - $0 } ?? 0
        _lastDraw = time
        (viewIfLoaded as? GLKView)?.display()
        framesDisplayed += 1
    }
}
