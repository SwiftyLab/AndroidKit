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

// Storyboards and segues. Xcode compiles storyboards into nibs that need the Objective-C runtime, so Android
// has none to load; instead an app registers each storyboard in code (Android-only API): its scenes as view
// controller factories by storyboard identifier, its initial scene, and its segues. `UIStoryboard(name:bundle:)`
// then finds it, `instantiateViewController(withIdentifier:)` makes its scenes, and `performSegue(withIdentifier:
// sender:)` runs its segues as iOS does (destination made, `prepare(for:sender:)`, `perform()`).
//
//     UIStoryboard.register(name: "Main", initialViewControllerIdentifier: "list") { board in
//         board.viewController("list") { ListViewController() }
//         board.viewController("detail") { DetailViewController() }
//         board.segue("showDetail", from: "list", to: "detail", kind: .show)
//         board.unwindSegue("done", from: "detail", action: "unwindToList:")
//     }
//
// As on iOS, naming a storyboard nobody registered, or a scene or segue it doesn't have, stops the app with
// the exception message iOS raises.

/// A storyboard registered in code (see `UIStoryboard.register(name:bundle:initialViewControllerIdentifier:_:)`).
@MainActor public final class UIStoryboardDefinition {
    let name: String
    /// The scene `instantiateInitialViewController()` makes.
    public var initialViewControllerIdentifier: String?
    var factories: [String: () -> UIViewController] = [:]
    var segues: [String: [String: UIStoryboardSegue._Template]] = [:]

    init(name: String) { self.name = name }

    /// Adds a scene: `make` builds its view controller each time it's instantiated.
    public func viewController(_ identifier: String, _ make: @escaping () -> UIViewController) {
        factories[identifier] = make
    }

    /// Adds a segue from the scene `source` to the scene `destination`.
    public func segue(_ identifier: String, from source: String, to destination: String, kind: UIStoryboardSegue.Kind = .show) {
        segues[source, default: [:]][identifier] = UIStoryboardSegue._Template(identifier: identifier, kind: kind, destination: .scene(destination))
    }

    /// Adds an unwind segue from the scene `source`: it finds the controller that can perform `action` (one that
    /// adopts `SelectorPerforming` and doesn't refuse in `canPerformUnwindSegueAction(_:from:sender:)`), sends it
    /// `action` with the segue, and unwinds to it.
    public func unwindSegue(_ identifier: String, from source: String, action: Selector) {
        segues[source, default: [:]][identifier] = UIStoryboardSegue._Template(identifier: identifier, kind: .show, destination: .unwind(action))
    }
}

@MainActor open class UIStoryboard: NSObject {
    let _definition: UIStoryboardDefinition
    let _bundle: Bundle?

    /// Storyboards registered by name (and bundle, when given).
    static var _registry: [String: UIStoryboardDefinition] = [:]

    private static func _key(_ name: String, _ bundle: Bundle?) -> String {
        bundle.map { "\(name)@\($0.bundlePath)" } ?? name
    }

    /// Android-only: registers a storyboard under `name` (in `bundle`, or any bundle when nil). Registering a
    /// name again replaces the storyboard.
    public static func register(name: String, bundle: Bundle? = nil, initialViewControllerIdentifier: String? = nil,
                                _ build: (UIStoryboardDefinition) -> Void) {
        let definition = UIStoryboardDefinition(name: name)
        definition.initialViewControllerIdentifier = initialViewControllerIdentifier
        build(definition)
        _registry[_key(name, bundle)] = definition
    }

    /// Android-only: removes a registered storyboard.
    public static func unregister(name: String, bundle: Bundle? = nil) {
        _registry[_key(name, bundle)] = nil
    }

    /// Whether a storyboard is registered under `name`.
    public static func isRegistered(name: String, bundle: Bundle? = nil) -> Bool {
        _registry[_key(name, bundle)] != nil || _registry[name] != nil
    }

    /// The registered storyboard named `name`. Stops the app, as iOS raises, when there's none.
    public init(name: String, bundle storyboardBundleOrNil: Bundle?) {
        guard let definition = Self._registry[Self._key(name, storyboardBundleOrNil)] ?? Self._registry[name] else {
            fatalError("UIKit: Could not find a storyboard named '\(name)' in bundle \(storyboardBundleOrNil?.bundlePath ?? "main"). "
                       + "On Android, register it first with UIStoryboard.register(name:bundle:initialViewControllerIdentifier:_:)")
        }
        _definition = definition
        _bundle = storyboardBundleOrNil
        super.init()
    }

    /// An empty storyboard, which has no scenes.
    public override init() {
        _definition = UIStoryboardDefinition(name: "")
        _bundle = nil
        super.init()
    }

    /// Makes the scene `identifier`, or nil if the storyboard has none by that name.
    func _make(_ identifier: String, creator: ((NSCoder) -> UIViewController?)? = nil) -> UIViewController? {
        guard let factory = _definition.factories[identifier] else { return nil }
        let vc = creator?(NSCoder()) ?? factory()
        vc._extras.setStoryboard(self)
        vc._extras.storyboardIdentifier = identifier
        return vc
    }

    @discardableResult open func instantiateInitialViewController() -> UIViewController? {
        guard let id = _definition.initialViewControllerIdentifier else { return nil }
        return _make(id)
    }

    @MainActor public func instantiateInitialViewController<ViewController>(creator: ((NSCoder) -> ViewController?)? = nil) -> ViewController? where ViewController : UIViewController {
        guard let id = _definition.initialViewControllerIdentifier else { return nil }
        guard let made = _make(id, creator: creator.map { c in { coder in c(coder) } }) else { return nil }
        guard let typed = made as? ViewController else {
            fatalError("UIKit: the initial view controller of storyboard '\(_definition.name)' is a \(type(of: made)), not a \(ViewController.self)")
        }
        return typed
    }

    @MainActor public func instantiateViewController<ViewController>(identifier: String, creator: ((NSCoder) -> ViewController?)? = nil) -> ViewController where ViewController : UIViewController {
        guard let made = _make(identifier, creator: creator.map { c in { coder in c(coder) } }) else { _missing(identifier) }
        guard let typed = made as? ViewController else {
            fatalError("UIKit: the view controller '\(identifier)' in storyboard '\(_definition.name)' is a \(type(of: made)), not a \(ViewController.self)")
        }
        return typed
    }

    @discardableResult open func instantiateViewController(withIdentifier identifier: String) -> UIViewController {
        guard let made = _make(identifier) else { _missing(identifier) }
        return made
    }

    private func _missing(_ identifier: String) -> Never {
        fatalError("UIKit: Storyboard '\(_definition.name)' doesn't contain a view controller with identifier '\(identifier)'")
    }
}

// MARK: - Segues

@MainActor open class UIStoryboardSegue: NSObject {
    /// Android-only: how a segue registered in code shows its destination.
    public enum Kind {
        /// `show(_:sender:)`: a push in a navigation controller, else a presentation.
        case show
        /// `showDetailViewController(_:sender:)`.
        case showDetail
        /// A modal presentation in a style (and transition).
        case present(UIModalPresentationStyle = .automatic, UIModalTransitionStyle = .coverVertical)
        /// A popover from the sender (a view or bar button item), else the source's view.
        case popover
        /// A custom segue: the closure performs it.
        case custom((UIStoryboardSegue) -> Void)
    }

    struct _Template {
        enum Destination { case scene(String), make(() -> UIViewController), unwind(Selector) }
        let identifier: String
        let kind: Kind
        let destination: Destination
    }

    private let _identifier: String?
    private let _source: UIViewController
    private let _destination: UIViewController
    var _performHandler: (() -> Void)?
    var _kind: Kind?
    /// The sender `performSegue` was called with (a popover's anchor).
    var _sender: Any?

    public init(identifier: String?, source: UIViewController, destination: UIViewController) {
        _identifier = identifier
        _source = source
        _destination = destination
        super.init()
    }

    public convenience init(identifier: String?, source: UIViewController, destination: UIViewController, performHandler: @escaping () -> Void) {
        self.init(identifier: identifier, source: source, destination: destination)
        _performHandler = performHandler
    }

    /// A segue with no source or destination of its own (both empty controllers).
    public override convenience init() {
        self.init(identifier: nil, source: UIViewController(), destination: UIViewController())
    }

    open var identifier: String? { _identifier }
    open var source: UIViewController { _source }
    open var destination: UIViewController { _destination }

    /// Runs the perform handler, or shows the destination as the registered kind says. A plain segue made in
    /// code without either does nothing, as on iOS (subclasses override this).
    open func perform() {
        if let handler = _performHandler { handler(); return }
        guard let kind = _kind else { return }
        switch kind {
        case .show:
            source.show(destination, sender: _sender)
        case .showDetail:
            source.showDetailViewController(destination, sender: _sender)
        case .present:
            // The style and transition were set before `prepare(for:sender:)`, which may change them.
            source.present(destination, animated: true)
        case .popover:
            // The anchor is the sender, unless `prepare(for:sender:)` already gave the popover one.
            if let popover = destination.popoverPresentationController,
               popover.sourceView == nil, popover.barButtonItem == nil, popover.sourceItem == nil {
                switch _sender {
                case let item as UIBarButtonItem: popover.barButtonItem = item
                case let view as UIView: popover.sourceView = view
                default: popover.sourceView = source.view
                }
            }
            source.present(destination, animated: true)
        case let .custom(body):
            body(self)
        }
    }
}

/// A segue registered as a popover: its popover controller wraps the destination's popover presentation.
@MainActor open class UIStoryboardPopoverSegue: UIStoryboardSegue {
    private var _popover: UIPopoverController?
    open var popoverController: UIPopoverController {
        if let _popover { return _popover }
        let made = UIPopoverController(contentViewController: destination)
        _popover = made
        return made
    }

    open override func perform() {
        if _performHandler != nil || _kind == nil { super.perform(); return }
        let anchor = _sender
        if let item = anchor as? UIBarButtonItem {
            popoverController.present(from: item, permittedArrowDirections: .any, animated: true)
        } else {
            let view = (anchor as? UIView) ?? source.view!
            popoverController.present(from: view.bounds, in: view, permittedArrowDirections: .any, animated: true)
        }
    }
}

/// What an unwind segue starts from: its source, the action it sends, and the sender.
@MainActor open class UIStoryboardUnwindSegueSource: NSObject {
    private let _source: UIViewController
    private let _action: Selector
    private let _sender: Any?

    init(_source source: UIViewController, action: Selector, sender: Any?) {
        _source = source
        _action = action
        _sender = sender
        super.init()
    }

    open var source: UIViewController { _source }
    open var unwindAction: Selector { _action }
    open var sender: Any? { _sender }
}

/// The segue an unwind performs: each container from the destination down to the source's branch unwinds
/// toward it (`unwind(for:towards:)`), and anything presented over the destination is dismissed.
@MainActor final class _UnwindSegue: UIStoryboardSegue {
    override func perform() {
        if _performHandler != nil { super.perform(); return }
        let dest = destination
        // Containers from the destination's root down to it pop or select toward it.
        var chain: [UIViewController] = [dest]
        while let parent = chain.last?.parent { chain.append(parent) }
        for (i, container) in chain.enumerated().reversed() where i > 0 {
            container.unwind(for: self, towards: chain[i - 1])
        }
        // Then whatever covers the destination goes away.
        let presenter = chain.first { $0.presentedViewController != nil && $0.presentedViewController !== dest }
        if let presenter, presenter.presentedViewController != nil {
            presenter.dismiss(animated: true)
        }
    }
}

// MARK: - Per-source segues

extension UIViewController {
    /// Android-only: registers a segue on this controller, for `performSegue(withIdentifier:sender:)`; `make`
    /// builds the destination each time. Segues registered here come before the storyboard's.
    public func registerSegue(withIdentifier identifier: String, kind: UIStoryboardSegue.Kind = .show,
                              destination make: @escaping () -> UIViewController) {
        _extras.segues[identifier] = UIStoryboardSegue._Template(identifier: identifier, kind: kind, destination: .make(make))
    }

    /// Android-only: registers an unwind segue on this controller (see `UIStoryboardDefinition.unwindSegue`).
    public func registerUnwindSegue(withIdentifier identifier: String, action: Selector) {
        _extras.segues[identifier] = UIStoryboardSegue._Template(identifier: identifier, kind: .show, destination: .unwind(action))
    }

    func _segueTemplate(_ identifier: String) -> UIStoryboardSegue._Template? {
        if let own = _extrasStorage?.segues[identifier] { return own }
        guard let board = _extrasStorage?.storyboard, let id = _extrasStorage?.storyboardIdentifier else { return nil }
        return board._definition.segues[id]?[identifier]
    }

    func _performSegue(withIdentifier identifier: String, sender: Any?) {
        guard let template = _segueTemplate(identifier) else {
            fatalError("UIKit: Receiver (\(self)) has no segue with identifier '\(identifier)'")
        }
        switch template.destination {
        case let .unwind(action):
            _performUnwind(identifier: identifier, action: action, sender: sender)
        case let .scene(id):
            guard let board = _extrasStorage?.storyboard, let destination = board._make(id) else {
                fatalError("UIKit: Storyboard doesn't contain a view controller with identifier '\(id)'")
            }
            _runSegue(template, destination: destination, sender: sender)
        case let .make(make):
            let destination = make()
            if destination._extrasStorage?.storyboard == nil, let board = _extrasStorage?.storyboard { destination._extras.setStoryboard(board) }
            _runSegue(template, destination: destination, sender: sender)
        }
    }

    private func _runSegue(_ template: UIStoryboardSegue._Template, destination: UIViewController, sender: Any?) {
        // A popover segue presents with `.popover`, as "Present As Popover" does since iOS 8: it adapts to a sheet in
        // compact widths, and a popover presentation delegate set in `prepare(for:sender:)` is kept. (The deprecated
        // `UIStoryboardPopoverSegue` would force a popover and take over that delegate.)
        let segue = UIStoryboardSegue(identifier: template.identifier, source: self, destination: destination)
        // As a storyboard does, the destination gets the segue's presentation style before `prepare(for:sender:)`, so
        // it can reach (and configure) `popoverPresentationController` there.
        switch template.kind {
        case let .present(style, transition):
            destination.modalPresentationStyle = style
            destination.modalTransitionStyle = transition
        case .popover:
            destination.modalPresentationStyle = .popover
        default:
            break
        }
        segue._kind = template.kind
        segue._sender = sender
        prepare(for: segue, sender: sender)
        segue.perform()
    }

    // MARK: Unwinding

    /// iOS asks `respondsToSelector:`; here a controller that adopts `SelectorPerforming` can perform any
    /// unwind action (refuse ones you don't handle by overriding this).
    func _canPerformUnwind(_ action: Selector, from source: UIViewController) -> Bool {
        self !== source && self is SelectorPerforming
    }

    /// The child whose branch (children and what they present) holds `vc`.
    func _childContaining(_ vc: UIViewController) -> UIViewController? {
        for child in children where child._branchContains(vc) { return child }
        return nil
    }

    func _branchContains(_ vc: UIViewController) -> Bool {
        if self === vc { return true }
        if children.contains(where: { $0._branchContains(vc) }) { return true }
        if let presented = _presentation.presented, presented._presentation.presenting === self, presented._branchContains(vc) { return true }
        return false
    }

    func _forUnwindSegueAction(_ action: Selector, from source: UIViewController, sender: Any?) -> UIViewController? {
        if canPerformUnwindSegueAction(action, from: source, sender: sender) { return self }
        for child in children.reversed() where !child._branchContains(source) {
            if let found = child._forUnwindSegueAction(action, from: source, sender: sender) { return found }
        }
        return nil
    }

    /// Finds the unwind destination as iOS does: from the source's parent (or presenter) up, each controller's
    /// allowed children first, then the controller itself.
    func _unwindDestination(_ unwindSource: UIStoryboardUnwindSegueSource) -> UIViewController? {
        func search(_ vc: UIViewController) -> UIViewController? {
            for child in vc.allowedChildrenForUnwinding(from: unwindSource).reversed() {
                if let found = search(child) { return found }
            }
            if vc !== unwindSource.source,
               vc.canPerformUnwindSegueAction(unwindSource.unwindAction, from: unwindSource.source, sender: unwindSource.sender) {
                return vc
            }
            return nil
        }
        var current: UIViewController? = parent ?? presentingViewController
        while let vc = current {
            if let found = search(vc) { return found }
            current = vc.parent ?? vc.presentingViewController
        }
        return nil
    }

    func _performUnwind(identifier: String?, action: Selector, sender: Any?) {
        let unwindSource = UIStoryboardUnwindSegueSource(_source: self, action: action, sender: sender)
        guard let destination = _unwindDestination(unwindSource) else {
            Platforms.current?.log(.warning, "UIKit: no view controller handles the unwind action \(action); the unwind segue '\(identifier ?? "")' does nothing")
            return
        }
        let segue = destination.segueForUnwinding(to: destination, from: self, identifier: identifier)
            ?? _UnwindSegue(identifier: identifier, source: self, destination: destination)
        prepare(for: segue, sender: sender)
        (destination as? SelectorPerforming)?.perform(action, with: segue)
        segue.perform()
    }

    /// The containers' default unwinding: a navigation controller pops to the child, a tab bar controller selects
    /// it, a split view controller shows it; any controller dismisses what it presents.
    func _defaultUnwind(towards vc: UIViewController) {
        if let nav = self as? UINavigationController, nav.viewControllers.contains(where: { $0 === vc }), nav.topViewController !== vc {
            _ = nav.popToViewController(vc, animated: true)
        } else if let tabs = self as? UITabBarController, tabs.viewControllers?.contains(where: { $0 === vc }) == true {
            tabs.selectedViewController = vc
        }
    }
}
