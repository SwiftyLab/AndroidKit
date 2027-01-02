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

/// When in the frame an update link's action runs. Android has one update pass per vsync, so the phases
/// only order the actions within it.
@preconcurrency @MainActor open class UIUpdateActionPhase: NSObject {
    let _order: Int
    init(_ order: Int) {
        _order = order
        super.init()
    }

    private static let phases = (0..<12).map { UIUpdateActionPhase($0) }
    open class var beforeEventDispatch: UIUpdateActionPhase { phases[0] }
    open class var afterEventDispatch: UIUpdateActionPhase { phases[1] }
    open class var beforeLowLatencyEventDispatch: UIUpdateActionPhase { phases[2] }
    open class var afterLowLatencyEventDispatch: UIUpdateActionPhase { phases[3] }
    open class var beforeCADisplayLinkDispatch: UIUpdateActionPhase { phases[4] }
    open class var afterCADisplayLinkDispatch: UIUpdateActionPhase { phases[5] }
    open class var beforeCATransactionCommit: UIUpdateActionPhase { phases[6] }
    open class var afterCATransactionCommit: UIUpdateActionPhase { phases[7] }
    open class var beforeLowLatencyCATransactionCommit: UIUpdateActionPhase { phases[8] }
    open class var afterLowLatencyCATransactionCommit: UIUpdateActionPhase { phases[9] }
    open class var afterUpdateScheduled: UIUpdateActionPhase { phases[10] }
    open class var afterUpdateComplete: UIUpdateActionPhase { phases[11] }

    // MARK: @generated stubs begin UIUpdateActionPhase
    // MARK: @generated stubs end UIUpdateActionPhase
}

/// Timing of the frame being updated.
@preconcurrency @MainActor open class UIUpdateInfo: NSObject {
    let _modelTime: TimeInterval
    let _deadline: TimeInterval
    let _presentation: TimeInterval
    nonisolated(unsafe) static var _current: UIUpdateInfo?

    init(modelTime: TimeInterval, deadline: TimeInterval, presentation: TimeInterval) {
        _modelTime = modelTime
        _deadline = deadline
        _presentation = presentation
        super.init()
    }

    open var modelTime: TimeInterval { _modelTime }
    open var completionDeadlineTime: TimeInterval { _deadline }
    open var estimatedPresentationTime: TimeInterval { _presentation }
    open var isImmediatePresentationExpected: Bool { false }
    open var isLowLatencyEventDispatchConfirmed: Bool { false }
    open var isPerformingLowLatencyPhases: Bool { false }

    /// The update being performed, while update link actions run.
    @discardableResult open class func current(for view: UIView) -> Self? { _current.map { unsafeDowncast($0, to: self) } }
    @discardableResult open class func current(for windowScene: UIWindowScene) -> Self? { _current.map { unsafeDowncast($0, to: self) } }

    // MARK: @generated stubs begin UIUpdateInfo
    // MARK: @generated stubs end UIUpdateInfo
}

/// Calls its actions once per frame while enabled (and while its view is in a window), on top of a display
/// link. Actions run in phase order.
@preconcurrency @MainActor open class UIUpdateLink: NSObject {
    private weak var _view: UIView?
    private var _actions: [(phase: Int, run: (UIUpdateLink, UIUpdateInfo) -> Void)] = []
    private var _link: CADisplayLink?
    private var _info: UIUpdateInfo?

    open var isEnabled = false { didSet { _update() } }
    open var preferredFrameRateRange = CAFrameRateRange.default { didSet { _link?.preferredFrameRateRange = preferredFrameRateRange } }
    /// Android always updates every frame while enabled, so this only records the request.
    open var requiresContinuousUpdates = false
    open var wantsImmediatePresentation = false
    open var wantsLowLatencyEventDispatch = false

    public override init() { super.init() }
    public init(view: UIView) {
        super.init()
        _view = view
    }
    public init(view: UIView, actionHandler handler: @escaping (UIUpdateLink, UIUpdateInfo) -> Void) {
        super.init()
        _view = view
        addAction(handler: handler)
    }
    public init(view: UIView, actionTarget target: Any, selector: Selector) {
        super.init()
        _view = view
        addAction(target: target, selector: selector)
    }
    public init(windowScene: UIWindowScene) { super.init() }
    public init(windowScene: UIWindowScene, actionHandler handler: @escaping (UIUpdateLink, UIUpdateInfo) -> Void) {
        super.init()
        addAction(handler: handler)
    }
    public init(windowScene: UIWindowScene, actionTarget target: Any, selector: Selector) {
        super.init()
        addAction(target: target, selector: selector)
    }

    open func addAction(handler: @escaping (UIUpdateLink, UIUpdateInfo) -> Void) {
        addAction(to: .beforeCADisplayLinkDispatch, handler: handler)
    }
    open func addAction(to phase: UIUpdateActionPhase, handler: @escaping (UIUpdateLink, UIUpdateInfo) -> Void) {
        _actions.append((phase._order, handler))
        _actions.sort { $0.phase < $1.phase }
    }
    /// The target must adopt `SelectorPerforming` to be called on Android; it gets the update info.
    open func addAction(target: Any, selector: Selector) {
        addAction(to: .beforeCADisplayLinkDispatch, target: target, selector: selector)
    }
    open func addAction(to phase: UIUpdateActionPhase, target: Any, selector: Selector) {
        let target = target as AnyObject
        addAction(to: phase) { [weak target] _, info in (target as? SelectorPerforming)?.perform(selector, with: info) }
    }

    @discardableResult open func currentUpdateInfo() -> UIUpdateInfo? { _info }

    private func _update() {
        if isEnabled, _link == nil {
            let link = CADisplayLink { [weak self] link in
                guard let self else { link.invalidate(); return }
                self._fire(link)
            }
            link.preferredFrameRateRange = preferredFrameRateRange
            link.add(to: .main, forMode: .common)
            _link = link
        } else if !isEnabled {
            _link?.invalidate()
            _link = nil
        }
    }

    private func _fire(_ link: CADisplayLink) {
        if let view = _view, view.window == nil { return }
        let info = UIUpdateInfo(modelTime: link.timestamp, deadline: link.targetTimestamp, presentation: link.targetTimestamp)
        _info = info
        UIUpdateInfo._current = info
        for a in _actions { a.run(self, info) }
        UIUpdateInfo._current = nil
        _info = nil
    }

    // MARK: @generated stubs begin UIUpdateLink
    // MARK: @generated stubs end UIUpdateLink
}
