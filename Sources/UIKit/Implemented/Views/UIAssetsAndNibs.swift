import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import Symbols

// Data assets from the app's asset catalogs, nibs (which don't load on Android), and symbol content
// transitions.

/// Data from an asset catalog's data set (`<Catalog>.xcassets/<name>.dataset`), or a file of that name in the
/// app's assets (the APK's `assets/` folder).
open class NSDataAsset: NSObject {
    open private(set) var name: NSDataAssetName
    open private(set) var data: Data
    /// The data set's universal type identifier, or one guessed from the file's extension.
    open private(set) var typeIdentifier: String

    public convenience init?(name: NSDataAssetName) {
        self.init(name: name, bundle: .main)
    }

    public init?(name: NSDataAssetName, bundle: Bundle) {
        guard let (bytes, type) = _DataAssets.load(named: name) else { return nil }
        self.name = name
        data = Data(bytes)
        typeIdentifier = type
        super.init()
    }

    public override init() {
        name = ""
        data = Data()
        typeIdentifier = "public.data"
        super.init()
    }
}

enum _DataAssets {
    static func load(named name: String) -> ([UInt8], String)? {
        guard let platform = Platforms.current else { return nil }
        let catalogs = (platform.asset(named: "xcassets.txt").map { String(decoding: $0, as: UTF8.self) }?
            .split(whereSeparator: \.isNewline).map(String.init) ?? []) + ["Assets.xcassets"]
        for catalog in catalogs {
            let folder = "\(catalog)/\(name).dataset"
            guard let json = platform.asset(named: "\(folder)/Contents.json"),
                  let object = try? JSONSerialization.jsonObject(with: Data(json)) as? [String: Any],
                  let entries = object["data"] as? [[String: Any]] else { continue }
            for entry in entries {
                guard let file = entry["filename"] as? String, let bytes = platform.asset(named: "\(folder)/\(file)") else { continue }
                return (bytes, entry["universal-type-identifier"] as? String ?? typeIdentifier(forFile: file))
            }
        }
        if let bytes = platform.asset(named: name) { return (bytes, typeIdentifier(forFile: name)) }
        return nil
    }

    static func typeIdentifier(forFile file: String) -> String {
        switch (file as NSString).pathExtension.lowercased() {
        case "json": return "public.json"
        case "txt": return "public.plain-text"
        case "png": return "public.png"
        case "jpg", "jpeg": return "public.jpeg"
        case "pdf": return "com.adobe.pdf"
        case "xml": return "public.xml"
        case "mp3": return "public.mp3"
        case "wav": return "com.microsoft.waveform-audio"
        case "zip": return "public.zip-archive"
        default: return "public.data"
        }
    }
}

/// Interface Builder files. Android has no compiled nibs (and no ObjC runtime to decode them), so the app's
/// .xib files are compiled to Swift by Tools/IBCodegen, whose code registers each one by name
/// (`register(name:bundle:_:)`). A nib nobody registered instantiates nothing. A nib finds its registration
/// when it instantiates, so one made before the registration (in a `static let`) still loads.
@preconcurrency @MainActor open class UINib: NSObject {
    struct _Entry {
        let bundle: Bundle?
        let instantiate: (IBDocumentLoader) -> [Any]
    }

    /// Nibs registered by name (and bundle, when given).
    static var _registry: [String: _Entry] = [:]
    static var _hasRegistrations: Bool { !_registry.isEmpty }

    /// The registry key: the name alone for any bundle, else the name in the bundle (nil meaning the main
    /// bundle, as on iOS).
    static func _key(_ name: String, _ bundle: Bundle?) -> String {
        "\(name)@\((bundle ?? .main).bundlePath)"
    }

    let _name: String?
    let _bundle: Bundle?

    /// Android-only, for code Tools/IBCodegen generates: registers a nib under `name` (in `bundle`, or any
    /// bundle when nil). `instantiate` builds its top-level objects and connects them to the loader's owner.
    /// Registering a name again replaces the earlier registration, and logs a warning.
    public static func register(name: String, bundle: Bundle? = nil, _ instantiate: @escaping (IBDocumentLoader) -> [Any]) {
        let key = bundle == nil ? name : _key(name, bundle)
        if _registry[key] != nil {
            Platforms.current?.log(.warning, "UIKit: a nib named '\(name)' was already registered\(bundle.map { " in \($0.bundlePath)" } ?? ""); the new registration replaces it. Documents with the same name need different bundles.")
        }
        _registry[key] = _Entry(bundle: bundle, instantiate: instantiate)
    }

    /// Android-only: removes a registered nib.
    public static func unregister(name: String, bundle: Bundle? = nil) {
        _registry[bundle == nil ? name : _key(name, bundle)] = nil
    }

    /// Android-only: whether a nib is registered under `name` that `bundle` (nil meaning the main bundle) finds.
    public static func isRegistered(name: String, bundle: Bundle? = nil) -> Bool {
        _lookup(name, bundle) != nil
    }

    /// The registration for `name` in `bundle` (nil meaning the main bundle), else the one for any bundle.
    static func _lookup(_ name: String, _ bundle: Bundle?) -> _Entry? {
        _registry[_key(name, bundle)] ?? _registry[name]
    }

    /// The registered nib named `name`, or nil.
    static func _registered(_ name: String, bundle: Bundle?) -> UINib? {
        guard _lookup(name, bundle) != nil else { return nil }
        return UINib(nibName: name, bundle: bundle)
    }

    /// The registration this nib loads from, looked up each time, so registering after making the nib works.
    var _entry: _Entry? { _name.flatMap { Self._lookup($0, _bundle) } }

    public init(nibName name: String, bundle bundleOrNil: Bundle?) {
        _name = name
        _bundle = bundleOrNil
        super.init()
    }

    /// Nib data can't be decoded on Android: the nib instantiates nothing.
    public init(data: Data, bundle bundleOrNil: Bundle?) {
        _name = nil
        _bundle = bundleOrNil
        super.init()
    }

    public override init() {
        _name = nil
        _bundle = nil
        super.init()
    }

    /// Builds the nib's objects, connects their outlets and actions to the owner and external objects, sends
    /// them `awakeFromNib`, and returns the top-level ones. A nib that isn't registered logs and returns none.
    @discardableResult open func instantiate(withOwner ownerOrNil: Any?, options optionsOrNil: [UINib.OptionsKey : Any]? = nil) -> [Any] {
        guard let entry = _entry else {
            Platforms.current?.log(.warning, "UIKit: no nib named '\(_name ?? "data")' is registered; it instantiates nothing. Generate it with Tools/IBCodegen.")
            return []
        }
        let external = optionsOrNil?[.externalObjects] as? [String: Any] ?? [:]
        let loader = IBDocumentLoader(owner: ownerOrNil, bundle: _bundle ?? entry.bundle, externalObjects: external)
        let objects = entry.instantiate(loader)
        Self._holdUntilNextTurn(objects)
        return objects
    }

    /// Top-level objects of the nibs instantiated during this turn of the main run loop.
    private static var _heldObjects: [[Any]] = []

    /// iOS hands back a nib's top-level objects autoreleased: one nothing else holds (an object the nib makes for
    /// a weak outlet) lives until the main run loop's turn ends, so the code that loaded the nib can still use it.
    static func _holdUntilNextTurn(_ objects: [Any]) {
        guard !objects.isEmpty else { return }
        if _heldObjects.isEmpty {
            DispatchQueue.main.async { MainActor.assumeIsolated { UINib._heldObjects.removeAll() } }
        }
        _heldObjects.append(objects)
    }
}

extension Bundle {
    /// Instantiates the registered nib `name` with `owner` (see `UINib`). A nib that isn't registered logs and
    /// returns nil, where iOS raises.
    @discardableResult @preconcurrency @MainActor public func loadNibNamed(_ name: String, owner: Any?, options: [UINib.OptionsKey : Any]? = nil) -> [Any]? {
        guard UINib.isRegistered(name: name, bundle: self) else {
            Platforms.current?.log(.warning, "UIKit: no nib named '\(name)' is registered; loadNibNamed returns nil. Generate it with Tools/IBCodegen.")
            return nil
        }
        return UINib(nibName: name, bundle: self).instantiate(withOwner: owner, options: options)
    }
}

/// How a button's symbol changes when its configuration's image does. Symbol effects aren't drawn here, so
/// the image just changes.
open class UISymbolContentTransition: NSObject {
    public let contentTransition: any ContentTransitionSymbolEffect & SymbolEffect
    public let options: SymbolEffectOptions

    init(_contentTransition: any ContentTransitionSymbolEffect & SymbolEffect, options: SymbolEffectOptions) {
        contentTransition = _contentTransition
        self.options = options
        super.init()
    }

    public convenience init(_ contentTransition: any ContentTransitionSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default) {
        self.init(_contentTransition: contentTransition, options: options)
    }

    /// Archives don't carry symbol effects here: nil.
    public required init?(coder: NSCoder) { return nil }
}

/// What a symbol effect's completion handler is told; effects finish at once here.
@preconcurrency @MainActor public struct UISymbolEffectCompletionContext: Sendable {
    nonisolated(unsafe) let _effect: any SymbolEffect
    let _isFinished: Bool
    weak var _sender: AnyObject?

    init(effect: any SymbolEffect, isFinished: Bool, sender: AnyObject?) {
        _effect = effect
        _isFinished = isFinished
        _sender = sender
    }

    @preconcurrency @MainActor public var effect: any SymbolEffect { _effect }
    @preconcurrency @MainActor public var isFinished: Bool { _isFinished }
    @preconcurrency @MainActor public var sender: AnyObject? { _sender }
}
