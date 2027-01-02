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

/// What a view controller keeps for the less common parts of its API (storyboards and segues, legacy layout
/// guides, previewing, preferred transitions, property updates), made on first use.
@MainActor final class _ViewControllerExtras {
    weak var storyboard: UIStoryboard?
    /// Held strongly while the controller came from it (iOS keeps the storyboard alive for its controllers).
    var storyboardStrong: UIStoryboard? { didSet { storyboard = storyboardStrong } }
    var storyboardIdentifier: String?
    var nibName: String?
    var nibBundle: Bundle?
    /// Builds the view of a scene from a generated storyboard (see InterfaceBuilder.swift).
    var interfaceBuilderView: ((UIViewController) -> Void)?
    /// The scene's other top-level objects, which the controller keeps alive (see `IBRuntime.keepTopLevelObjects`).
    var topLevelObjects: [AnyObject] = []
    var segues: [String: UIStoryboardSegue._Template] = [:]
    var automaticallyAdjustsScrollViewInsets = true
    var interactionActivityTrackingBaseName: String?
    var preferredTransition: UIViewController.Transition?
    var transitionDelegate: _ZoomTransitioning?
    var previewing: [_PreviewingContext] = []
    var searchDisplayController: UISearchDisplayController?
    var needsUpdateProperties = true
    var updatingProperties = false
    var viewRespectsSystemMinimumLayoutMargins = true
    var topLayoutSupport: _LayoutSupport?
    var bottomLayoutSupport: _LayoutSupport?
}

extension _ViewControllerExtras {
    func setStoryboard(_ board: UIStoryboard) { storyboardStrong = board }
}

extension UIViewController {
    var _extras: _ViewControllerExtras {
        if let e = _extrasStorage { return e }
        let e = _ViewControllerExtras()
        _extrasStorage = e
        return e
    }

    // MARK: Legacy layout guides

    /// `topLayoutGuide` and `bottomLayoutGuide` (deprecated): guides between the view's edges and its safe area.
    func _layoutSupport(top: Bool) -> _LayoutSupport {
        if let made = top ? _extrasStorage?.topLayoutSupport : _extrasStorage?.bottomLayoutSupport { return made }
        let made = _LayoutSupport(view: view, top: top)
        if top { _extras.topLayoutSupport = made } else { _extras.bottomLayoutSupport = made }
        return made
    }

    // MARK: Layout margins

    /// iOS's minimum root view margins: 16 points at the sides in compact widths, 20 in regular ones.
    var _systemMinimumLayoutMargins: NSDirectionalEdgeInsets {
        let side: CGFloat = traitCollection.horizontalSizeClass == .regular ? 20 : 16
        return NSDirectionalEdgeInsets(top: 0, leading: side, bottom: 0, trailing: side)
    }

    // MARK: Property updates (iOS 26)

    func _setNeedsUpdateProperties() {
        _extras.needsUpdateProperties = true
        viewIfLoaded?.setNeedsLayout()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isViewLoaded else { return }
            self.updatePropertiesIfNeeded()
        }
    }

    func _updatePropertiesIfNeeded() {
        let extras = _extras
        guard extras.needsUpdateProperties, !extras.updatingProperties else { return }
        extras.needsUpdateProperties = false
        extras.updatingProperties = true
        defer { extras.updatingProperties = false }
        updateProperties()
    }

    /// Before the view's layout: runs a pending property update, as iOS does before `viewWillLayoutSubviews()`.
    func _updatePropertiesBeforeLayout() {
        guard _extrasStorage?.needsUpdateProperties ?? true else { return }
        updatePropertiesIfNeeded()
    }

    // MARK: Previewing (3D Touch, shown as context menus)

    func _registerForPreviewing(_ delegate: any UIViewControllerPreviewingDelegate, sourceView: UIView) -> any UIViewControllerPreviewing {
        let context = _PreviewingContext(delegate: delegate, sourceView: sourceView)
        _extras.previewing.append(context)
        return context
    }

    func _unregisterForPreviewing(_ previewing: any UIViewControllerPreviewing) {
        guard let context = previewing as? _PreviewingContext else { return }
        context.unregister()
        _extrasStorage?.previewing.removeAll { $0 === context }
    }

    // MARK: Preferred transition

    /// The built-in transitions become the modal transition style; a zoom presents (and dismisses) through a
    /// transitioning delegate that grows the presented view out of the source view.
    func _setPreferredTransition(_ transition: UIViewController.Transition?) {
        let extras = _extras
        if let old = extras.transitionDelegate, transitioningDelegate === old { transitioningDelegate = nil }
        extras.transitionDelegate = nil
        extras.preferredTransition = transition
        guard let transition else { return }
        switch transition._kind {
        case let .style(style):
            modalTransitionStyle = style
        case .zoom:
            if transitioningDelegate == nil {
                let delegate = _ZoomTransitioning(transition: transition, zoomed: self)
                extras.transitionDelegate = delegate
                transitioningDelegate = delegate
            }
        }
    }

    // MARK: Memory warnings

    /// Tells every view controller in the app's windows (children and presented ones too), as iOS does.
    static func _broadcastMemoryWarning() {
        guard let app = UIApplication._shared else { return }
        var seen = Set<ObjectIdentifier>()
        func visit(_ vc: UIViewController) {
            guard seen.insert(ObjectIdentifier(vc)).inserted else { return }
            vc.didReceiveMemoryWarning()
            for child in vc.children { visit(child) }
            if let presented = vc._presentation.presented { visit(presented) }
        }
        for window in app.windows { if let root = window.rootViewController { visit(root) } }
    }
}

/// `topLayoutGuide` / `bottomLayoutGuide`: a layout guide from the view's top edge to its safe area's top (or
/// from the safe area's bottom to the view's bottom edge).
@MainActor final class _LayoutSupport: NSObject, UILayoutSupport {
    private let guide = UILayoutGuide()
    private weak var view: UIView?
    private let top: Bool

    init(view: UIView, top: Bool) {
        self.view = view
        self.top = top
        super.init()
        view.addLayoutGuide(guide)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate(top ? [
            guide.topAnchor.constraint(equalTo: view.topAnchor),
            guide.bottomAnchor.constraint(equalTo: safe.topAnchor),
            guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guide.widthAnchor.constraint(equalToConstant: 0),
        ] : [
            guide.topAnchor.constraint(equalTo: safe.bottomAnchor),
            guide.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guide.widthAnchor.constraint(equalToConstant: 0),
        ])
    }

    var length: CGFloat {
        guard let view else { return 0 }
        return top ? view.safeAreaInsets.top : view.safeAreaInsets.bottom
    }
    var topAnchor: NSLayoutYAxisAnchor { guide.topAnchor }
    var bottomAnchor: NSLayoutYAxisAnchor { guide.bottomAnchor }
    var heightAnchor: NSLayoutDimension { guide.heightAnchor }
}

// MARK: - Transitions

extension UIViewController {
    /// A transition a view controller prefers when it's presented: one of the modal transition styles, or iOS
    /// 18's zoom from a source view.
    open class Transition: NSObject {
        enum _Kind {
            case style(UIModalTransitionStyle)
            case zoom(options: ZoomOptions?, view: ((ZoomSourceViewProviderContext) -> UIView?)?, item: ((ZoomSourceViewProviderContext) -> UIBarButtonItem?)?)
        }
        var _kind: _Kind = .style(.coverVertical)

        public required override init() { super.init() }

        static func _make(_ kind: _Kind) -> Self {
            let t = Self()
            t._kind = kind
            return t
        }

        public static var coverVertical: Self { _make(.style(.coverVertical)) }
        public static var crossDissolve: Self { _make(.style(.crossDissolve)) }
        public static var flipHorizontal: Self { _make(.style(.flipHorizontal)) }
        /// Drawn as a cover vertical, as `modalTransitionStyle = .partialCurl` is here.
        public static var partialCurl: Self { _make(.style(.partialCurl)) }
        public static func zoom(options: UIViewController.Transition.ZoomOptions? = nil, sourceBarButtonItemProvider: @escaping (UIViewController.Transition.ZoomSourceViewProviderContext) -> UIBarButtonItem?) -> Self {
            _make(.zoom(options: options, view: nil, item: sourceBarButtonItemProvider))
        }
        public static func zoom(options: UIViewController.Transition.ZoomOptions? = nil, sourceViewProvider: @escaping (UIViewController.Transition.ZoomSourceViewProviderContext) -> UIView?) -> Self {
            _make(.zoom(options: options, view: sourceViewProvider, item: nil))
        }
    }

    /// Android-only property wrapper storage: `@ViewLoading` loads the view controller's view before the
    /// property is read or written, as on iOS.
    @propertyWrapper public struct ViewLoading<Value> {
        var _value: Value?

        @available(*, unavailable, message: "@ViewLoading is only available on properties of view controllers")
        public var wrappedValue: Value {
            get { fatalError("UIKit: @ViewLoading is only available on view controllers") }
            set { fatalError("UIKit: @ViewLoading is only available on view controllers") }
        }

        public init() {}
        public init(wrappedValue: Value) { _value = wrappedValue }

        @preconcurrency @MainActor public static subscript<EnclosingSelf: UIViewController>(
            _enclosingInstance instance: EnclosingSelf,
            wrapped wrappedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Value>,
            storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, ViewLoading<Value>>
        ) -> Value {
            get {
                instance.loadViewIfNeeded()
                guard let value = instance[keyPath: storageKeyPath]._value else {
                    fatalError("UIKit: a @ViewLoading property was read before loadView() or viewDidLoad() set it")
                }
                return value
            }
            set {
                instance.loadViewIfNeeded()
                instance[keyPath: storageKeyPath]._value = newValue
            }
        }
    }
}

extension UIViewController.Transition {
    open class ZoomOptions: NSObject {
        public override init() { super.init() }
        public var alignmentRectProvider: ((UIViewController.Transition.ZoomOptions.AlignmentRectContext) -> CGRect?)?
        open var dimmingColor: UIColor?
        open var dimmingVisualEffect: UIBlurEffect?
        /// Asked before an interactive dismissal; the zoom here has none (a swipe dismisses a sheet as usual).
        open var interactiveDismissShouldBegin: ((UIViewController.Transition.ZoomOptions.InteractionContext) -> Bool)?
    }

    open class ZoomSourceViewProviderContext: NSObject {
        private weak var _source: UIViewController?
        private let _zoomed: UIViewController
        init(source: UIViewController?, zoomed: UIViewController) {
            _source = source
            _zoomed = zoomed
            super.init()
        }
        open var sourceViewController: UIViewController { _source ?? _zoomed }
        open var zoomedViewController: UIViewController { _zoomed }
    }
}

extension UIViewController.Transition.ZoomOptions {
    open class AlignmentRectContext: NSObject {
        private let _sourceView: UIView
        private let _zoomed: UIViewController
        init(sourceView: UIView, zoomed: UIViewController) {
            _sourceView = sourceView
            _zoomed = zoomed
            super.init()
        }
        open var sourceView: UIView { _sourceView }
        open var zoomedViewController: UIViewController { _zoomed }
    }

    open class InteractionContext: NSObject {
        private let _location: CGPoint
        private let _velocity: CGVector
        private let _willBegin: Bool
        init(location: CGPoint, velocity: CGVector, willBegin: Bool) {
            _location = location
            _velocity = velocity
            _willBegin = willBegin
            super.init()
        }
        open var location: CGPoint { _location }
        open var velocity: CGVector { _velocity }
        open var willBegin: Bool { _willBegin }
    }
}

/// The zoom transition: the presented view grows out of the source view (and shrinks back into it on
/// dismissal), with the dimming color behind it. Without a source view it cross-dissolves.
@MainActor final class _ZoomTransitioning: NSObject, UIViewControllerTransitioningDelegate {
    let transition: UIViewController.Transition
    weak var zoomed: UIViewController?
    weak var presenter: UIViewController?

    init(transition: UIViewController.Transition, zoomed: UIViewController) {
        self.transition = transition
        self.zoomed = zoomed
        super.init()
    }

    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        presenter = source
        return _ZoomAnimator(owner: self, presenting: true)
    }

    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        _ZoomAnimator(owner: self, presenting: false)
    }

    /// The source view's frame in `container`, if there's one in the same window.
    func sourceFrame(in container: UIView) -> CGRect? {
        guard let zoomed, case let .zoom(options, viewProvider, itemProvider) = transition._kind else { return nil }
        let context = UIViewController.Transition.ZoomSourceViewProviderContext(source: presenter, zoomed: zoomed)
        var view = viewProvider?(context)
        if view == nil, let item = itemProvider?(context) { view = item._view }
        guard let view, view.window != nil, view.window === container.window else { return nil }
        if let provider = options?.alignmentRectProvider,
           let rect = provider(UIViewController.Transition.ZoomOptions.AlignmentRectContext(sourceView: view, zoomed: zoomed)) {
            return container.convert(rect, from: zoomed.view)
        }
        return container.convert(view.bounds, from: view)
    }

    var dimmingColor: UIColor? {
        if case let .zoom(options, _, _) = transition._kind { return options?.dimmingColor }
        return nil
    }
}

@MainActor final class _ZoomAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    let owner: _ZoomTransitioning
    let presenting: Bool

    init(owner: _ZoomTransitioning, presenting: Bool) {
        self.owner = owner
        self.presenting = presenting
        super.init()
    }

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { presenting ? 0.45 : 0.35 }

    func animateTransition(using context: any UIViewControllerContextTransitioning) {
        let container = context.containerView
        let key: UITransitionContextViewControllerKey = presenting ? .to : .from
        guard let vc = context.viewController(forKey: key), let view = context.view(forKey: presenting ? .to : .from) ?? vc.viewIfLoaded else {
            context.completeTransition(true)
            return
        }
        let final = context.finalFrame(for: vc).isEmpty ? container.bounds : context.finalFrame(for: vc)
        let full = presenting ? final : view.frame
        if presenting { container.addSubview(view); view.frame = full }
        let dim = UIView(frame: container.bounds)
        dim.backgroundColor = owner.dimmingColor ?? UIColor.black.withAlphaComponent(0.2)
        dim.isUserInteractionEnabled = false
        container.insertSubview(dim, belowSubview: view)
        let source = owner.sourceFrame(in: container)
        // The view scales about its center: from the source's frame, or from 80% with a fade without one.
        func transform(to rect: CGRect?) -> CGAffineTransform {
            guard let rect, full.width > 0, full.height > 0 else { return CGAffineTransform(scaleX: 0.8, y: 0.8) }
            let scale = max(rect.width / full.width, rect.height / full.height)
            return CGAffineTransform(translationX: rect.midX - full.midX, y: rect.midY - full.midY).scaledBy(x: scale, y: scale)
        }
        let collapsed = transform(to: source)
        let radius = view.layer.cornerRadius
        let clips = view.clipsToBounds
        view.clipsToBounds = true
        if presenting {
            UIView.performWithoutAnimation {
                view.transform = collapsed
                view.alpha = source == nil ? 0 : 1
                view.layer.cornerRadius = 12
                dim.alpha = 0
            }
        }
        let duration = transitionDuration(using: context)
        UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: presenting ? 0.85 : 1, initialSpringVelocity: 0,
                       options: [.curveEaseInOut], animations: {
            view.transform = self.presenting ? .identity : collapsed
            view.alpha = self.presenting || source != nil ? 1 : 0
            view.layer.cornerRadius = self.presenting ? radius : 12
            dim.alpha = self.presenting ? 1 : 0
        }, completion: { _ in
            dim.removeFromSuperview()
            view.transform = .identity
            view.layer.cornerRadius = radius
            view.clipsToBounds = clips
            if !self.presenting && !context.transitionWasCancelled { view.alpha = 1 }
            context.completeTransition(!context.transitionWasCancelled)
        })
    }
}
