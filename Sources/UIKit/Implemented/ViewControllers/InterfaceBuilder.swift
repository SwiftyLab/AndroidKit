import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

// Interface Builder documents on Android. iOS compiles .xib and .storyboard files into nibs that the ObjC
// runtime decodes; Android has neither, so Tools/IBCodegen compiles them into Swift ahead of time. The
// generated code registers each nib (`UINib.register(name:bundle:_:)`) and storyboard
// (`UIStoryboard.register(name:bundle:initialViewControllerIdentifier:_:)`), and builds their objects with
// the helpers here. Apps don't call these themselves.

/// Android-only: the coder that objects from a generated document are initialized with. It holds what iOS
/// decodes in `init(coder:)` and can't be changed later: a button's type ("buttonType"), a table's style
/// ("style"), a cell's style and reuse identifier ("cellStyle", "reuseIdentifier"), a collection view's layout
/// ("collectionViewLayout"). Any other key decodes as absent, so an `init(coder:)` that reads its own keys
/// gets nil or zero instead of stopping.
open class IBCoder: NSCoder {
    public let values: [String: Any]

    public init(_ values: [String: Any] = [:]) {
        self.values = values
        super.init()
    }

    open override var allowsKeyedCoding: Bool { true }
    open override func containsValue(forKey key: String) -> Bool { values[key] != nil }
    open override func decodeObject(forKey key: String) -> Any? { values[key] }
    open override func decodeBool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    open override func decodeInteger(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    open override func decodeInt32(forKey key: String) -> Int32 { (values[key] as? Int).map { Int32(truncatingIfNeeded: $0) } ?? 0 }
    open override func decodeInt64(forKey key: String) -> Int64 { (values[key] as? Int).map { Int64($0) } ?? 0 }
    open override func decodeDouble(forKey key: String) -> Double { values[key] as? Double ?? 0 }
    open override func decodeFloat(forKey key: String) -> Float { (values[key] as? Double).map { Float($0) } ?? 0 }

    /// The value for `key`, if it's a `T`.
    public func value<T>(_ key: String, as type: T.Type = T.self) -> T? { values[key] as? T }
}

extension NSCoder {
    /// A value an `IBCoder` carries (nil from any other coder).
    func _interfaceBuilderValue<T>(_ key: String, as type: T.Type = T.self) -> T? { (self as? IBCoder)?.value(key) }
}

/// Android-only: one load of a generated document: its owner, bundle and external objects, and the lookups
/// its code makes (localized strings, asset colors and images).
@preconcurrency @MainActor public final class IBDocumentLoader {
    /// File's Owner: the object passed to `instantiate(withOwner:options:)`, or a storyboard scene's controller.
    public let owner: Any?
    /// The bundle strings and assets come from.
    public let bundle: Bundle
    private let externalObjects: [String: Any]

    public init(owner: Any?, bundle: Bundle?, externalObjects: [String: Any] = [:]) {
        self.owner = owner
        self.bundle = bundle ?? .main
        self.externalObjects = externalObjects
    }

    /// The coder for an object, carrying what its `init(coder:)` reads.
    public func coder(_ values: [String: Any] = [:]) -> NSCoder { IBCoder(values) }

    /// The asset catalog's color, or the value Interface Builder saved for it when the app has no such color.
    public func color(named name: String, fallback: UIColor?) -> UIColor {
        UIColor(named: name, in: bundle, compatibleWith: nil) ?? fallback ?? .clear
    }

    public func image(named name: String) -> UIImage? {
        UIImage(named: name, in: bundle, compatibleWith: nil)
    }

    /// A localized document's string from its strings table (`<document>.strings`), as iOS looks them up.
    public func localized(_ key: String, _ value: String, table: String) -> String {
        bundle.localizedString(forKey: key, value: value, table: table)
    }

    /// An object passed with `UINib.OptionsKey.externalObjects`.
    public func externalObject(_ identifier: String) -> Any? { externalObjects[identifier] }

    /// Sends `awakeFromNib` to the objects the document made, once all of them are connected.
    public func awakeFromNib(_ objects: [AnyObject]) {
        for o in objects { (o as? UIResponder)?.awakeFromNib() }
    }
}

/// Android-only: what code generated from Interface Builder documents calls.
@preconcurrency @MainActor public enum IBRuntime {
    // MARK: Objects

    /// Makes a view with its required `init(coder:)`, as nib loading does.
    public static func make<T: UIView>(_ type: T.Type, _ coder: NSCoder) -> T {
        guard let made = type.init(coder: coder) else { fatalError("UIKit: \(type).init(coder:) returned nil for an object in a nib") }
        return made
    }

    /// Makes a storyboard scene's controller with its required `init(coder:)`.
    public static func make<T: UIViewController>(_ type: T.Type, _ coder: NSCoder) -> T {
        guard let made = type.init(coder: coder) else { fatalError("UIKit: \(type).init(coder:) returned nil for a storyboard scene") }
        return made
    }

    /// Makes a view of a class found by its runtime name (`Module.Class`), for a document whose module can't
    /// import the class's: iOS looks every custom class up this way. A class that isn't there, or isn't a `T`,
    /// logs and makes a `T` instead, as iOS does for an unknown class.
    public static func make<T: UIView>(className: String, _ fallback: T.Type, _ coder: NSCoder) -> T {
        make(_class(named: className, fallback), coder)
    }

    /// Makes a storyboard scene's controller of a class found by its runtime name (see the view version).
    public static func make<T: UIViewController>(className: String, _ fallback: T.Type, _ coder: NSCoder) -> T {
        make(_class(named: className, fallback), coder)
    }

    private static func _class<T: AnyObject>(named name: String, _ fallback: T.Type) -> T.Type {
        if let found = NSClassFromString(name) as? T.Type { return found }
        print("UIKit: Unknown class \(name) in Interface Builder file; making a \(fallback) instead")
        return fallback
    }

    // MARK: Key-value coding

    private static var keyValueCoders: [(module: String, setValue: @MainActor (Any?, String, AnyObject) -> Bool,
                                         perform: @MainActor (String, AnyObject, Any?, UIEvent?) -> Bool)] = []

    /// Registers what a module's generated code sets and calls by name on its classes: the outlets, runtime
    /// attributes and actions that other modules' documents connect, where they can't name them (an internal
    /// class or member), as key-value coding reaches them on iOS. Each returns whether it knew the key or
    /// selector. Registering a module again replaces what it registered.
    public static func registerKeyValueCoding(module: String, setValue: @escaping @MainActor (Any?, String, AnyObject) -> Bool,
                                              perform: @escaping @MainActor (String, AnyObject, Any?, UIEvent?) -> Bool) {
        keyValueCoders.removeAll { $0.module == module }
        keyValueCoders.append((module, setValue, perform))
    }

    /// Sets an outlet or runtime attribute by name, through the modules registered with
    /// `registerKeyValueCoding`. A key none of them knows logs, as iOS logs a runtime attribute it can't set.
    public static func setValue(_ value: Any?, forKey key: String, of object: AnyObject?) {
        guard let object else { return }
        for coder in keyValueCoders where coder.setValue(value, key, object) { return }
        print("UIKit: Failed to set (\(key)) on (\(type(of: object))) from an Interface Builder document: no module registered the key")
    }

    /// Calls an action by its selector, through the modules registered with `registerKeyValueCoding`, or else a
    /// target that adopts `SelectorPerforming`.
    public static func perform(_ selector: Selector, on target: AnyObject?, sender: Any?, event: UIEvent?) {
        guard let target else { return }
        for coder in keyValueCoders where coder.perform(selector.name, target, sender, event) { return }
        if let performer = target as? SelectorPerforming {
            performer.perform(selector, with: sender)
            return
        }
        print("UIKit: \(type(of: target)) doesn't respond to \(selector.name), an action of an Interface Builder document")
    }

    /// The value key-value coding would set for a property of type `T`: the value itself, or a number converted
    /// to the property's numeric type (a document's numbers are saved without one).
    public static func keyValue<T>(_ value: Any?) -> T {
        if let v = value as? T { return v }
        let number: Double? = (value as? Double) ?? (value as? Int).map(Double.init) ?? (value as? CGFloat).map(Double.init)
            ?? (value as? Float).map(Double.init) ?? (value as? Bool).map { $0 ? 1 : 0 }
        if let number {
            for converted in [CGFloat(number), number, Float(number), Int(number), number != 0] as [Any] {
                if let v = converted as? T { return v }
            }
        }
        return cast(value)
    }

    /// Makes `view` the cell's content view: a document's content view of a custom class, which iOS decodes as
    /// that class and gives the cell in place of its own.
    public static func contentView<T: UIView>(_ view: T, of cell: UICollectionViewCell) -> T {
        cell._replaceContentView(with: view)
        return view
    }

    /// Makes `view` the table cell's content view (see the collection view cell version).
    public static func contentView<T: UIView>(_ view: T, of cell: UITableViewCell) -> T {
        cell._replaceContentView(with: view)
        return view
    }

    /// What takes a custom view's place in its document: what its `awakeAfter(using:)` returns, which must be
    /// a `T` as well (nil keeps the view).
    public static func awakeAfter<T: UIView>(_ view: T, _ coder: NSCoder) -> T {
        guard let replacement = view.awakeAfter(using: coder) else { return view }
        guard let typed = replacement as? T else {
            fatalError("UIKit: \(type(of: view)).awakeAfter(using:) returned a \(type(of: replacement)) where a \(T.self) is needed")
        }
        return typed
    }

    /// The value as the type an outlet or argument needs. On iOS, key-value coding puts an object of the wrong
    /// class into an object outlet unchecked (a document's `UILabel` in a `MyLabel?` outlet), and the app goes
    /// on; Swift can't hold it, so an optional outlet stays nil, with a warning. Anything else stops the app.
    public static func cast<T>(_ value: Any?) -> T { cast(value, connection: nil) }

    /// `cast(_:)` for an outlet: `connection` names it ("Card.xib: outlet title of CardView") in the warning or
    /// error a value of the wrong class gives.
    public static func cast<T>(_ value: Any?, connection: String?) -> T {
        if let v = value as? T { return v }
        if let v = value, let array = v as? [Any], let typed = array as? T { return typed }
        let what = connection.map { "the Interface Builder connection \($0)" } ?? "an Interface Builder connection"
        if let optional = T.self as? any _IBOptionalOutlet.Type, let none = optional._none as? T {
            Platforms.current?.log(.warning, "UIKit: \(what) has a \(value.map { "\(type(of: $0))" } ?? "nil") where \(T.self) is needed: it's left nil")
            return none
        }
        fatalError("UIKit: \(what) can't set a \(value.map { "\(type(of: $0))" } ?? "nil") where \(T.self) is needed")
    }

    /// The event an action passes, or an empty one when there was none.
    public static func event(_ event: UIEvent?) -> UIEvent { event ?? UIEvent() }

    // MARK: Actions

    /// Connects a control's action. `call` calls the target's method directly (the generated code knows it);
    /// the control holds an object that makes the call, as its target. Without `call` (a target whose class
    /// the document doesn't name), the target itself gets the selector, so it must adopt `SelectorPerforming`.
    /// A nil target sends the selector up the responder chain.
    public static func connect(_ control: UIControl, action: Selector, for events: UIControl.Event, to target: AnyObject?,
                               call: (@MainActor (Any?, UIEvent?) -> Void)?) {
        control.addTarget(_target(target, action, call, retainIn: &control._retainedActionTargets), action: action, for: events)
    }

    /// Connects a bar button item's action (see `connect(_:action:for:to:call:)`).
    public static func connect(_ item: UIBarButtonItem, action: Selector, to target: AnyObject?, call: (@MainActor (Any?, UIEvent?) -> Void)?) {
        item.target = _target(target, action, call, retainIn: &item._retainedActionTargets)
        item.action = action
    }

    /// Connects a gesture recognizer's action (see `connect(_:action:for:to:call:)`).
    /// The recognizer holds the object that makes the call; the target itself is held weakly, as on iOS.
    public static func connect(_ recognizer: UIGestureRecognizer, action: Selector, to target: AnyObject?, call: (@MainActor (Any?, UIEvent?) -> Void)?) {
        guard let target else {
            recognizer.addTarget(handler: { r in UIApplication.shared.sendAction(action, to: nil, from: r, for: nil) })
            return
        }
        // The recognizer holds its targets weakly, so it keeps the forwarding object itself, and that object holds
        // the target weakly.
        let forward = call ?? { [weak target] sender, event in
            guard let target else { return }
            UIApplication.shared.sendAction(action, to: target, from: sender, for: event)
        }
        let forwarder = _IBActionTarget(action: action, call: forward)
        recognizer._retainedActionTargets.append(forwarder)
        recognizer.addTarget(forwarder, action: action)
    }

    private static func _target(_ target: AnyObject?, _ action: Selector, _ call: (@MainActor (Any?, UIEvent?) -> Void)?,
                                retainIn retained: inout [AnyObject]) -> AnyObject? {
        guard let target else { return nil }
        // The generated call reaches the method even where `@SelectorTarget` can't (methods in extensions).
        guard let call else { return target }
        let trampoline = _IBActionTarget(action: action, call: call)
        retained.append(trampoline)
        return trampoline
    }

    // MARK: Segues

    /// A segue that starts when the control is tapped: the controller asks `shouldPerformSegue(withIdentifier:sender:)`
    /// and performs it with the control as sender.
    public static func connectSegue(_ control: UIControl, key: String, from source: UIViewController) {
        control.addAction(UIAction { [weak source, weak control] _ in source?._triggerSegue(key, sender: control) }, for: .touchUpInside)
    }

    public static func connectSegue(_ item: UIBarButtonItem, key: String, from source: UIViewController) {
        let trampoline = _IBActionTarget(action: "_performSegue:") { [weak source, weak item] _, _ in source?._triggerSegue(key, sender: item) }
        item._retainedActionTargets.append(trampoline)
        item.target = trampoline
        item.action = "_performSegue:"
    }

    public static func connectSegue(_ recognizer: UIGestureRecognizer, key: String, from source: UIViewController) {
        recognizer.addTarget { [weak source] r in
            if r.state == .ended || r.state == .recognized { source?._triggerSegue(key, sender: r) }
        }
    }

    /// Runs an embed segue as the source's view loads: the destination becomes a child filling `container`. As on
    /// iOS, a segue with an identifier asks `shouldPerformSegue(withIdentifier:sender:)` first; when that refuses,
    /// the controller can embed it later with `performSegue(withIdentifier:sender:)`.
    public static func embed(_ destination: UIStoryboardDefinition.SegueDestination, identifier: String?, in container: UIView,
                             from source: UIViewController) {
        let embedInto: (UIStoryboardSegue) -> Void = { [weak source, weak container] segue in
            guard let source, let container else { return }
            let child = segue.destination
            source.addChild(child)
            let view: UIView = child.view
            container.addSubview(view)
            if view.translatesAutoresizingMaskIntoConstraints {
                view.frame = container.bounds
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            } else {
                // A view the app lays out with constraints (set in `prepare(for:sender:)`) is pinned to the
                // container's edges, as on iOS, so its own size can size the container.
                NSLayoutConstraint.activate([
                    view.topAnchor.constraint(equalTo: container.topAnchor),
                    view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                    container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                    container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                ])
            }
            child.didMove(toParent: source)
        }
        if let identifier {
            source._extras.segues[identifier] = UIStoryboardSegue._Template(identifier: identifier, kind: .custom(embedInto),
                                                                             destination: .generated(destination))
            if !source.shouldPerformSegue(withIdentifier: identifier, sender: nil) { return }
        }
        guard let child = source._makeDestination(destination) else { return }
        let segue = UIStoryboardSegue(identifier: identifier, source: source, destination: child)
        segue._kind = .custom(embedInto)
        source.prepare(for: segue, sender: nil)
        segue.perform()
    }

    /// A container's relationship segues: a navigation controller's root, a tab bar or split view
    /// controller's children.
    public static func setRelationship(_ relationship: String, of vc: UIViewController, to destinations: [UIStoryboardDefinition.SegueDestination]) {
        let made = destinations.compactMap { vc._makeDestination($0) }
        switch (relationship, vc) {
        case ("rootViewController", let nav as UINavigationController):
            nav.setViewControllers(made, animated: false)
        case ("viewControllers", let tabs as UITabBarController):
            tabs.setViewControllers(made, animated: false)
        case ("viewControllers", let split as UISplitViewController):
            split.viewControllers = made
        case ("masterViewController", let split as UISplitViewController):
            split.viewControllers = made + split.viewControllers.dropFirst()
        case ("detailViewController", let split as UISplitViewController):
            split.viewControllers = Array(split.viewControllers.prefix(1)) + made
        default:
            Platforms.current?.log(.warning, "UIKit: the storyboard relationship '\(relationship)' of \(type(of: vc)) isn't supported")
        }
    }

    /// A modal segue's kind. Without a style of its own it keeps the destination's.
    public static func presentation(style: UIModalPresentationStyle?, transition: UIModalTransitionStyle?, animated: Bool) -> UIStoryboardSegue.Kind {
        if let style, animated { return .present(style, transition ?? .coverVertical) }
        return .custom { segue in
            if let style { segue.destination.modalPresentationStyle = style }
            if let transition { segue.destination.modalTransitionStyle = transition }
            segue.source.present(segue.destination, animated: animated)
        }
    }

    // MARK: Storyboard scenes

    /// The loader for a scene's code: the controller is its owner.
    public static func loader(for vc: UIViewController) -> IBDocumentLoader {
        let board = vc.storyboard
        return IBDocumentLoader(owner: vc, bundle: board?._bundle ?? board?._definition.bundle ?? vc.nibBundle)
    }

    /// What builds the scene's view when the controller loads it.
    public static func setViewLoader(_ vc: UIViewController, _ load: @escaping (UIViewController) -> Void) {
        vc._extras.interfaceBuilderView = load
    }

    /// Keeps a scene's top-level objects besides its controller (objects, gesture recognizers, bar items) alive
    /// for as long as the controller, as iOS does for a storyboard's scenes.
    public static func keepTopLevelObjects(_ objects: [AnyObject], of vc: UIViewController) {
        vc._extras.topLevelObjects = objects
    }

    /// `automaticallyAdjustsScrollViewInsets = false`, which iOS deprecated.
    public static func disableAutomaticScrollViewInsets(_ vc: UIViewController) {
        vc._extras.automaticallyAdjustsScrollViewInsets = false
    }

    // MARK: Prototype cells

    /// A table's prototype cell: dequeuing `reuseIdentifier` builds one with `make`, connected to `owner`.
    public static func registerPrototype(_ table: UITableView, reuseIdentifier: String, loader: IBDocumentLoader, owner: AnyObject?,
                                         make: @escaping (IBDocumentLoader) -> UITableViewCell) {
        let bundle = loader.bundle
        table._registerCellMaker(reuseIdentifier) { [weak owner] in make(IBDocumentLoader(owner: owner, bundle: bundle)) }
    }

    /// A collection view's prototype cell.
    public static func registerPrototype(_ collection: UICollectionView, reuseIdentifier: String, loader: IBDocumentLoader, owner: AnyObject?,
                                         make: @escaping (IBDocumentLoader) -> UICollectionViewCell) {
        let bundle = loader.bundle
        collection._registerCellMaker(reuseIdentifier) { [weak owner] in make(IBDocumentLoader(owner: owner, bundle: bundle)) }
    }

    /// A flow layout's prototype header or footer.
    public static func registerPrototype(_ collection: UICollectionView, kind: String, reuseIdentifier: String, loader: IBDocumentLoader,
                                         owner: AnyObject?, make: @escaping (IBDocumentLoader) -> UICollectionReusableView) {
        let bundle = loader.bundle
        collection._registerSupplementaryMaker(kind, reuseIdentifier) { [weak owner] in make(IBDocumentLoader(owner: owner, bundle: bundle)) }
    }

    // MARK: Text

    /// An attributed string from runs of text and their attributes.
    public static func attributedString(_ runs: [(String, [NSAttributedString.Key: Any])]) -> NSAttributedString {
        let out = NSMutableAttributedString(string: "")
        for (text, attributes) in runs { out.append(NSAttributedString(string: text, attributes: attributes)) }
        return out
    }

    public static func paragraphStyle(alignment: NSTextAlignment?, lineBreakMode: NSLineBreakMode?, lineSpacing: CGFloat?,
                                      lineHeightMultiple: CGFloat?, minimumLineHeight: CGFloat?, maximumLineHeight: CGFloat?) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        if let alignment { style.alignment = alignment }
        if let lineBreakMode { style.lineBreakMode = lineBreakMode }
        if let lineSpacing { style.lineSpacing = lineSpacing }
        if let lineHeightMultiple { style.lineHeightMultiple = lineHeightMultiple }
        if let minimumLineHeight { style.minimumLineHeight = minimumLineHeight }
        if let maximumLineHeight { style.maximumLineHeight = maximumLineHeight }
        return style
    }
}

/// Receives a connected action for a target that doesn't adopt `SelectorPerforming`, and calls the target's
/// method as the generated code says.
final class _IBActionTarget: NSObject, SelectorPerforming {
    let action: Selector
    let call: @MainActor (Any?, UIEvent?) -> Void

    init(action: Selector, call: @escaping @MainActor (Any?, UIEvent?) -> Void) {
        self.action = action
        self.call = call
        super.init()
    }

    func perform(_ selector: Selector, with sender: Any?) {
        guard selector == action else { return }
        MainActor.assumeIsolated { call(sender, UIApplication._actionEvent) }
    }
}

extension UIViewController {
    /// A storyboard segue's destination, made from the controller's storyboard.
    func _makeDestination(_ destination: UIStoryboardDefinition.SegueDestination) -> UIViewController? {
        switch destination {
        case let .scene(key, creator):
            guard let board = storyboard else {
                Platforms.current?.log(.warning, "UIKit: \(type(of: self)) has no storyboard to make the scene '\(key)' from")
                return nil
            }
            guard let made = board._make(key, creator: creator.map { make in { [unowned self] coder in make(self, coder) } }) else {
                fatalError("UIKit: Storyboard doesn't contain a view controller with identifier '\(key)'")
            }
            return made
        case let .reference(name, identifier):
            let board: UIStoryboard
            if let name {
                board = UIStoryboard(name: name, bundle: storyboard?._bundle)
            } else if let own = storyboard {
                board = own
            } else {
                return nil
            }
            if let identifier { return board.instantiateViewController(withIdentifier: identifier) }
            guard let initial = board.instantiateInitialViewController() else {
                fatalError("UIKit: the storyboard '\(name ?? "")' a segue refers to has no initial view controller")
            }
            return initial
        case .unwind:
            return nil
        }
    }

    /// A segue from a control: performed unless `shouldPerformSegue(withIdentifier:sender:)` says no.
    func _triggerSegue(_ key: String, sender: Any?) {
        guard let template = _segueTemplate(key) else {
            fatalError("UIKit: Receiver (\(self)) has no segue with identifier '\(key)'")
        }
        if let identifier = template.identifier, !shouldPerformSegue(withIdentifier: identifier, sender: sender) { return }
        _performSegue(withIdentifier: key, sender: sender)
    }

    /// Builds the view from the controller's storyboard scene, or from a registered nib: the one
    /// `init(nibName:bundle:)` named, or else one named after the class ("ListViewController" looks for
    /// "ListView", then "ListViewController"), as iOS does. Returns whether it loaded one.
    func _loadInterfaceBuilderView() -> Bool {
        if let load = _extrasStorage?.interfaceBuilderView {
            load(self)
            return viewIfLoaded != nil
        }
        guard UINib._hasRegistrations else { return false }
        let names: [String]
        if let name = nibName {
            names = [name]
        } else {
            let cls = String(describing: type(of: self))
            names = (cls.hasSuffix("Controller") ? [String(cls.dropLast("Controller".count))] : []) + [cls]
        }
        for name in names {
            guard let nib = UINib._registered(name, bundle: nibBundle) else { continue }
            nib.instantiate(withOwner: self, options: nil)
            if viewIfLoaded == nil {
                fatalError("UIKit: -[\(type(of: self)) loadView] loaded the \"\(name)\" nib but the view outlet was not set.")
            }
            return true
        }
        if let name = nibName {
            Platforms.current?.log(.warning, "UIKit: no nib named '\(name)' is registered (generate it with Tools/IBCodegen); \(type(of: self)) gets an empty view")
        }
        return false
    }
}

/// Lets `IBRuntime.cast` leave an optional outlet nil.
protocol _IBOptionalOutlet { static var _none: Self { get } }
extension Optional: _IBOptionalOutlet { static var _none: Self { nil } }
