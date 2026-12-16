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

/// Interface Builder files. Android has no compiled nibs (and no ObjC runtime to connect outlets), so a nib
/// holds its name and instantiates nothing: build views in code.
@MainActor open class UINib: NSObject {
    let _name: String?

    public init(nibName name: String, bundle bundleOrNil: Bundle?) {
        _name = name
        super.init()
    }

    public init(data: Data, bundle bundleOrNil: Bundle?) {
        _name = nil
        super.init()
    }

    public override init() {
        _name = nil
        super.init()
    }

    /// Unsupported: logs, and returns no objects.
    @discardableResult open func instantiate(withOwner ownerOrNil: Any?, options optionsOrNil: [UINib.OptionsKey : Any]? = nil) -> [Any] {
        Platforms.current?.log(.warning, "UIKit: nibs don't load on Android; UINib(\(_name ?? "data")) instantiates nothing. Build the views in code.")
        return []
    }
}

extension Bundle {
    /// Unsupported (see UINib): logs, and returns nil, as iOS does for a nib it can't find.
    @discardableResult @MainActor public func loadNibNamed(_ name: String, owner: Any?, options: [UINib.OptionsKey : Any]? = nil) -> [Any]? {
        Platforms.current?.log(.warning, "UIKit: nibs don't load on Android; loadNibNamed(\"\(name)\") returns nil. Build the views in code.")
        return nil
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
@MainActor public struct UISymbolEffectCompletionContext: Sendable {
    nonisolated(unsafe) let _effect: any SymbolEffect
    let _isFinished: Bool
    weak var _sender: AnyObject?

    init(effect: any SymbolEffect, isFinished: Bool, sender: AnyObject?) {
        _effect = effect
        _isFinished = isFinished
        _sender = sender
    }

    @MainActor public var effect: any SymbolEffect { _effect }
    @MainActor public var isFinished: Bool { _isFinished }
    @MainActor public var sender: AnyObject? { _sender }
}
