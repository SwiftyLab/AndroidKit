import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import Rasterizer
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Finds and decodes images in the app's assets (the APK's `assets/` folder).
///
/// `UIImage(named: "logo")` looks for, in order: an asset catalog image set
/// (`<Catalog>.xcassets/logo.imageset/Contents.json`, any catalog listed in `assets/xcassets.txt` or
/// `Assets.xcassets`), then loose files `logo@3x.png`, `logo@2x.png`, `logo.png` (and `.jpg`, `.webp`),
/// preferring the scale closest to the screen's.
///
/// `UIImage(named:)` works on any thread: `caches` is locked only to look an image up or add it, not while one
/// loads. Threads that load the same image at once all get the first one added.
enum _ImageAssets {
    struct Caches {
        var images: [String: (CGImage, CGFloat)] = [:]
        var withoutDark: Set<String> = []
        var warnedSymbols: Set<String> = []
        /// The rendering mode an image set's `"template-rendering-intent"` gives, by name.
        var renderingModes: [String: UIImage.RenderingMode] = [:]
    }
    static let caches = _Locked(Caches())
    /// Names `loadDark` found no dark variant for.
    static var withoutDark: Set<String> { caches.withLock { $0.withoutDark } }

    static func cached(_ key: String) -> (CGImage, CGFloat)? { caches.withLock { $0.images[key] } }

    /// How a catalog image renders: its image set's `"properties": {"template-rendering-intent": ...}`, as Xcode's
    /// Render As setting writes it (`template`, `original`); `.automatic` without one, or for a loose file.
    static func renderingMode(named name: String) -> UIImage.RenderingMode {
        caches.withLock { $0.renderingModes[name] } ?? .automatic
    }

    /// Keeps `image` unless another thread got there first; returns the one kept.
    static func keep(_ image: (CGImage, CGFloat), as key: String) -> (CGImage, CGFloat) {
        caches.withLock {
            if let first = $0.images[key] { return first }
            $0.images[key] = image
            return image
        }
    }

    static func decode(_ bytes: [UInt8]) -> CGImage? {
        guard let bitmap = Platforms.current?.decodeImage(bytes) else { return nil }
        return CGImage(bitmap: bitmap)
    }

    static func load(named name: String) -> (CGImage, CGFloat)? {
        if let hit = cached(name) { return hit }
        guard let platform = Platforms.current else { return nil }
        let screen = UIScreen._mainScale
        var candidates: [(path: String, scale: CGFloat)] = []

        let catalogs = (platform.asset(named: "xcassets.txt").map { String(decoding: $0, as: UTF8.self) }?
            .split(whereSeparator: \.isNewline).map(String.init) ?? []) + ["Assets.xcassets"]
        for catalog in catalogs {
            let folder = "\(catalog)/\(name).imageset"
            guard let json = platform.asset(named: "\(folder)/Contents.json"),
                  let object = try? JSONSerialization.jsonObject(with: Data(json)) as? [String: Any],
                  let images = object["images"] as? [[String: Any]] else { continue }
            let intent = (object["properties"] as? [String: Any])?["template-rendering-intent"] as? String
            let mode: UIImage.RenderingMode? = intent == "template" ? .alwaysTemplate : intent == "original" ? .alwaysOriginal : nil
            if let mode { caches.withLock { $0.renderingModes[name] = mode } }
            for image in images {
                guard let file = image["filename"] as? String else { continue }
                if let appearances = image["appearances"] as? [Any], !appearances.isEmpty { continue }
                let scaleText = (image["scale"] as? String ?? "1x").replacingOccurrences(of: "x", with: "")
                candidates.append(("\(folder)/\(file)", CGFloat(Double(scaleText) ?? 1)))
            }
            if !candidates.isEmpty { break }
        }

        if candidates.isEmpty {
            let hasExtension = name.contains(".")
            let stem = hasExtension ? String(name[..<name.lastIndex(of: ".")!]) : name
            let extensions = hasExtension ? [String(name[name.index(after: name.lastIndex(of: ".")!)...])] : ["png", "jpg", "jpeg", "webp"]
            for ext in extensions {
                for scale in [3, 2, 1] {
                    let suffix = scale == 1 ? "" : "@\(scale)x"
                    candidates.append(("\(stem)\(suffix).\(ext)", CGFloat(scale)))
                }
            }
        }

        // Closest scale at or above the screen's first, then the largest below it.
        let ordered = candidates.sorted { a, b in
            let da = a.scale >= screen ? a.scale - screen : 100 + (screen - a.scale)
            let db = b.scale >= screen ? b.scale - screen : 100 + (screen - b.scale)
            return da < db
        }
        for candidate in ordered {
            guard let bytes = platform.asset(named: candidate.path), let image = decode(bytes) else { continue }
            return keep((image, candidate.scale), as: name)
        }
        return nil
    }

    /// The catalog image set's dark-appearance image (`"appearances": [{"appearance": "luminosity",
    /// "value": "dark"}]`), if it has one.
    static func loadDark(named name: String) -> (CGImage, CGFloat)? {
        let key = name + "~dark"
        if let hit = cached(key) { return hit }
        // Most images have no dark variant: remember that, rather than read the catalog again for every
        // `UIImage(named:)`.
        if caches.withLock({ $0.withoutDark.contains(name) }) { return nil }
        guard let platform = Platforms.current else { return nil }
        defer { caches.withLock { if $0.images[key] == nil { $0.withoutDark.insert(name) } } }
        let screen = UIScreen._mainScale
        let catalogs = (platform.asset(named: "xcassets.txt").map { String(decoding: $0, as: UTF8.self) }?
            .split(whereSeparator: \.isNewline).map(String.init) ?? []) + ["Assets.xcassets"]
        for catalog in catalogs {
            let folder = "\(catalog)/\(name).imageset"
            guard let json = platform.asset(named: "\(folder)/Contents.json"),
                  let object = try? JSONSerialization.jsonObject(with: Data(json)) as? [String: Any],
                  let images = object["images"] as? [[String: Any]] else { continue }
            var candidates: [(path: String, scale: CGFloat)] = []
            for image in images {
                guard let file = image["filename"] as? String,
                      let appearances = image["appearances"] as? [[String: Any]],
                      appearances.contains(where: { ($0["appearance"] as? String) == "luminosity" && ($0["value"] as? String) == "dark" })
                else { continue }
                let scaleText = (image["scale"] as? String ?? "1x").replacingOccurrences(of: "x", with: "")
                candidates.append(("\(folder)/\(file)", CGFloat(Double(scaleText) ?? 1)))
            }
            let ordered = candidates.sorted { abs($0.scale - screen) < abs($1.scale - screen) }
            for candidate in ordered {
                guard let bytes = platform.asset(named: candidate.path), let image = decode(bytes) else { continue }
                return keep((image, candidate.scale), as: key)
            }
        }
        return nil
    }

    /// `image` with every pixel's color replaced by `color`, keeping its coverage (template rendering).
    static func tinted(_ image: CGImage, with color: UIColor) -> CGImage {
        let c = color._components
        var bitmap = image.bitmap
        let r = Float(c.r), g = Float(c.g), b = Float(c.b), a = Float(c.a)
        bitmap.pixels.withUnsafeMutableBufferPointer { p in
            var i = 0
            while i < p.count {
                let coverage = Float(p[i + 3]) / 255 * a
                p[i] = UInt8(min(255, (r * coverage * 255).rounded()))
                p[i + 1] = UInt8(min(255, (g * coverage * 255).rounded()))
                p[i + 2] = UInt8(min(255, (b * coverage * 255).rounded()))
                p[i + 3] = UInt8(min(255, (coverage * 255).rounded()))
                i += 4
            }
        }
        return CGImage(bitmap: bitmap)
    }
}

/// Sendable, as on iOS: an image doesn't change once made (its asset link is kept under a lock).
nonisolated open class UIImage: NSObject, @unchecked Sendable, UIAccessibilityIdentification, UIItemProviderPresentationSizeProviding {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    var _cgImage: CGImage?
    var _scale: CGFloat = 1
    var _orientation: UIImage.Orientation = .up
    var _renderingMode: UIImage.RenderingMode = .automatic
    var _capInsets: UIEdgeInsets = .zero
    var _resizingMode: UIImage.ResizingMode = .tile
    var _alignmentRectInsets: UIEdgeInsets = .zero
    var _images: [UIImage]?
    var _duration: TimeInterval = 0
    /// Set for images from asset catalogs or bundled files, so `isSymbolImage`-style checks can tell.
    var _name: String?
    /// A system symbol: its name and the configuration it was drawn with.
    var _symbol: (name: String, configuration: UIImage.SymbolConfiguration)?
    var _configuration: UIImage.Configuration?
    /// Set as an image is made, or when `imageAsset` is first asked for, which any thread may do while others draw.
    var _asset: UIImageAsset? {
        get { UIImage._assetLock.withLock { _storedAsset } }
        set {
            // The old one is freed after unlocking: an app's subclass may ask for an asset in its deinit.
            let old = UIImage._assetLock.withLock { let old = _storedAsset; _storedAsset = newValue; return old }
            withExtendedLifetime(old) {}
        }
    }
    private var _storedAsset: UIImageAsset?
    private static let _assetLock = NSLock()
    var _baselineOffset: CGFloat?

    public override init() { super.init() }

    public init(cgImage: CGImage) {
        _cgImage = cgImage
        super.init()
    }

    public init(cgImage: CGImage, scale: CGFloat, orientation: UIImage.Orientation) {
        _cgImage = cgImage
        _scale = scale > 0 ? scale : 1
        _orientation = orientation
        super.init()
    }

    public init?(named name: String) {
        guard let (image, scale) = _ImageAssets.load(named: name) else { return nil }
        _cgImage = image
        _scale = scale
        _name = name
        _renderingMode = _ImageAssets.renderingMode(named: name)
        super.init()
        _attachAppearanceVariants()
    }

    /// A catalog image with a dark variant gets an asset holding both, so views show the one for their style.
    func _attachAppearanceVariants() {
        guard let name = _name, let (dark, darkScale) = _ImageAssets.loadDark(named: name) else { return }
        let asset = UIImageAsset()
        asset._entries.append((UITraitCollection(), _copy()))
        let darkImage = UIImage(cgImage: dark, scale: darkScale, orientation: .up)
        darkImage._renderingMode = _renderingMode
        asset._entries.append((UITraitCollection(userInterfaceStyle: .dark), darkImage))
        _asset = asset
    }

    public init?(named name: String, in bundle: Bundle?, compatibleWith traitCollection: UITraitCollection?) {
        guard let (image, scale) = _ImageAssets.load(named: name) else { return nil }
        _cgImage = image
        _scale = scale
        _name = name
        _renderingMode = _ImageAssets.renderingMode(named: name)
        super.init()
        _attachAppearanceVariants()
    }

    public init?(named name: String, in bundle: Bundle?, with configuration: UIImage.Configuration?) {
        guard let (image, scale) = _ImageAssets.load(named: name) else { return nil }
        _cgImage = image
        _scale = scale
        _name = name
        _renderingMode = _ImageAssets.renderingMode(named: name)
        super.init()
        _attachAppearanceVariants()
    }

    public init?(data: Data) {
        guard let image = _ImageAssets.decode([UInt8](data)) else { return nil }
        _cgImage = image
        super.init()
    }

    public init?(data: Data, scale: CGFloat) {
        guard let image = _ImageAssets.decode([UInt8](data)) else { return nil }
        _cgImage = image
        _scale = scale > 0 ? scale : 1
        super.init()
    }

    public init?(contentsOfFile path: String) {
        guard let data = FileManager.default.contents(atPath: path), let image = _ImageAssets.decode([UInt8](data)) else { return nil }
        _cgImage = image
        let file = (path as NSString).deletingPathExtension
        _scale = file.hasSuffix("@3x") ? 3 : file.hasSuffix("@2x") ? 2 : 1
        super.init()
    }

    /// One of the symbols UIKit draws (see `_Symbols`); nil for other names, as for an unknown name on iOS.
    public convenience init?(systemName name: String) {
        self.init(systemName: name, withConfiguration: nil)
    }

    public init?(systemName name: String, withConfiguration configuration: UIImage.Configuration?) {
        guard let drawing = _Symbols.drawing(named: name) else {
            _ImageAssets.warnSymbol(name)
            return nil
        }
        let symbolConfiguration = UIImage.SymbolConfiguration()
        if let configuration { symbolConfiguration._traitCollection = configuration._traitCollection; symbolConfiguration._apply(configuration) }
        guard let (image, scale) = _Symbols.render(named: name, drawing, configuration: symbolConfiguration) else { return nil }
        _cgImage = image
        _scale = scale
        _symbol = (name, symbolConfiguration)
        super.init()
    }

    public convenience init?(systemName name: String, compatibleWith traitCollection: UITraitCollection?) {
        self.init(systemName: name, withConfiguration: traitCollection.map { UIImage.Configuration(traitCollection: $0) })
    }

    public convenience init?(systemName name: String, variableValue: Double, configuration: UIImage.Configuration? = nil) {
        self.init(systemName: name, withConfiguration: configuration)
    }

    public convenience init?(named name: String, in bundle: Bundle? = nil, variableValue: Double, configuration: UIImage.Configuration? = nil) {
        self.init(named: name, in: bundle, with: configuration)
    }

    public required convenience init(imageLiteralResourceName name: String) {
        guard let image = _ImageAssets.load(named: name) else { fatalError("UIKit: no image named \(name) in the app's assets") }
        self.init(cgImage: image.0, scale: image.1, orientation: .up)
        _name = name
    }

    public required init?(coder: NSCoder) { super.init() }

    // MARK: Animated images

    open class func animatedImage(with images: [UIImage], duration: TimeInterval) -> UIImage? {
        guard let first = images.first else { return nil }
        let image = first._copy()
        image._images = images
        image._duration = duration
        return image
    }

    open var images: [UIImage]? { _images }
    open var duration: TimeInterval { _duration }

    // MARK: Attributes

    open var cgImage: CGImage? { _cgImage }
    open var scale: CGFloat { _scale }
    open var imageOrientation: UIImage.Orientation { _orientation }
    open var renderingMode: UIImage.RenderingMode { _renderingMode }
    open var capInsets: UIEdgeInsets { _capInsets }
    open var resizingMode: UIImage.ResizingMode { _resizingMode }
    open var alignmentRectInsets: UIEdgeInsets { _alignmentRectInsets }
    open var flipsForRightToLeftLayoutDirection: Bool { false }
    open var isHighDynamicRange: Bool { false }
    open var leftCapWidth: Int { Int(_capInsets.left) }
    open var topCapHeight: Int { Int(_capInsets.top) }

    /// In points, accounting for the orientation.
    open var size: CGSize {
        guard let cg = _cgImage else { return .zero }
        let w = CGFloat(cg.width) / _scale, h = CGFloat(cg.height) / _scale
        switch _orientation {
        case .left, .right, .leftMirrored, .rightMirrored: return CGSize(width: h, height: w)
        default: return CGSize(width: w, height: h)
        }
    }

    open var preferredPresentationSizeForItemProvider: CGSize { size }
    open var accessibilityIdentifier: String?

    // MARK: Variants

    func _copy() -> UIImage {
        let i = UIImage()
        i._cgImage = _cgImage; i._scale = _scale; i._orientation = _orientation; i._renderingMode = _renderingMode
        i._capInsets = _capInsets; i._resizingMode = _resizingMode; i._alignmentRectInsets = _alignmentRectInsets
        i._images = _images; i._duration = _duration; i._name = _name
        i._symbol = _symbol; i._configuration = _configuration; i._asset = _asset; i._baselineOffset = _baselineOffset
        return i
    }

    open func withRenderingMode(_ renderingMode: UIImage.RenderingMode) -> UIImage {
        let i = _copy(); i._renderingMode = renderingMode; return i
    }

    open func withTintColor(_ color: UIColor) -> UIImage { withTintColor(color, renderingMode: .alwaysOriginal) }

    open func withTintColor(_ color: UIColor, renderingMode: UIImage.RenderingMode) -> UIImage {
        let i = _copy()
        if let cg = _cgImage { i._cgImage = _ImageAssets.tinted(cg, with: color) }
        i._renderingMode = renderingMode
        return i
    }

    open func resizableImage(withCapInsets capInsets: UIEdgeInsets) -> UIImage {
        resizableImage(withCapInsets: capInsets, resizingMode: .tile)
    }

    open func resizableImage(withCapInsets capInsets: UIEdgeInsets, resizingMode: UIImage.ResizingMode) -> UIImage {
        let i = _copy(); i._capInsets = capInsets; i._resizingMode = resizingMode; return i
    }

    open func stretchableImage(withLeftCapWidth leftCapWidth: Int, topCapHeight: Int) -> UIImage {
        let w = size.width, h = size.height
        let insets = UIEdgeInsets(top: CGFloat(topCapHeight), left: CGFloat(leftCapWidth),
                                  bottom: max(0, h - CGFloat(topCapHeight) - 1), right: max(0, w - CGFloat(leftCapWidth) - 1))
        return resizableImage(withCapInsets: insets, resizingMode: .stretch)
    }

    open func withAlignmentRectInsets(_ alignmentInsets: UIEdgeInsets) -> UIImage {
        let i = _copy(); i._alignmentRectInsets = alignmentInsets; return i
    }

    open func withHorizontallyFlippedOrientation() -> UIImage {
        let i = _copy()
        switch _orientation {
        case .up: i._orientation = .upMirrored
        case .upMirrored: i._orientation = .up
        case .down: i._orientation = .downMirrored
        case .downMirrored: i._orientation = .down
        case .left: i._orientation = .rightMirrored
        case .rightMirrored: i._orientation = .left
        case .right: i._orientation = .leftMirrored
        case .leftMirrored: i._orientation = .right
        }
        return i
    }

    open func imageFlippedForRightToLeftLayoutDirection() -> UIImage { self }
    open func imageWithoutBaseline() -> UIImage { self }
    open func imageRestrictedToStandardDynamicRange() -> UIImage { self }
    open func preparingForDisplay() -> UIImage? { self }

    open func preparingThumbnail(of size: CGSize) -> UIImage? {
        UIGraphicsImageRenderer(size: size).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// The image with its orientation applied to the pixels, as `.up`.
    var _uprightCGImage: CGImage? {
        guard let cg = _cgImage else { return nil }
        if _orientation == .up { return cg }
        let format = UIGraphicsImageRendererFormat()
        format.scale = _scale
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(at: .zero) }
        return rendered.cgImage
    }

    // MARK: Drawing

    open func draw(at point: CGPoint) { draw(in: CGRect(origin: point, size: size)) }

    open func draw(at point: CGPoint, blendMode: CGBlendMode, alpha: CGFloat) {
        draw(in: CGRect(origin: point, size: size), blendMode: blendMode, alpha: alpha)
    }

    open func draw(in rect: CGRect, blendMode: CGBlendMode, alpha: CGFloat) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState(); ctx.setBlendMode(blendMode); ctx.setAlpha(alpha)
        draw(in: rect)
        ctx.restoreGState()
    }

    /// Draws upright in UIKit's flipped coordinates, applying the image's orientation. A resizable image draws
    /// its corners as they are and stretches or tiles its edges and center; an image with appearance variants
    /// draws the one for the current traits.
    open func draw(in rect: CGRect) {
        if let asset = _asset, asset._entries.count > 1 {
            let variant = asset.image(with: UITraitCollection.current)
            if variant._cgImage !== _cgImage {
                variant._asset = nil
                variant.draw(in: rect)
                return
            }
        }
        if _capInsets != .zero {
            _drawResizable(in: rect)
            return
        }
        _drawPlain(in: rect)
    }

    func _drawPlain(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let cg = _cgImage else { return }
        ctx.saveGState()
        // CGContext.draw puts the image's top row at the rect's max y; flip so it lands at min y.
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        let w = rect.width, h = rect.height
        switch _orientation {
        case .up: break
        case .upMirrored: ctx.translateBy(x: w, y: 0); ctx.scaleBy(x: -1, y: 1)
        case .down: ctx.translateBy(x: w, y: h); ctx.rotate(by: .pi)
        case .downMirrored: ctx.translateBy(x: 0, y: h); ctx.scaleBy(x: 1, y: -1)
        case .left: ctx.translateBy(x: w, y: 0); ctx.rotate(by: .pi / 2)
        case .leftMirrored: ctx.translateBy(x: w, y: h); ctx.rotate(by: .pi / 2); ctx.scaleBy(x: -1, y: 1)
        case .right: ctx.translateBy(x: 0, y: h); ctx.rotate(by: -.pi / 2)
        case .rightMirrored: ctx.rotate(by: -.pi / 2); ctx.scaleBy(x: -1, y: 1)
        }
        let rotated = _orientation == .left || _orientation == .right || _orientation == .leftMirrored || _orientation == .rightMirrored
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: rotated ? h : w, height: rotated ? w : h))
        ctx.restoreGState()
    }

    open func drawAsPattern(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        let s = size
        guard s.width > 0, s.height > 0 else { ctx.restoreGState(); return }
        var y = rect.minY
        while y < rect.maxY {
            var x = rect.minX
            while x < rect.maxX { draw(at: CGPoint(x: x, y: y)); x += s.width }
            y += s.height
        }
        ctx.restoreGState()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? UIImage else { return false }
        return o === self || (o._cgImage != nil && o._cgImage === _cgImage && o._scale == _scale && o._orientation == _orientation)
    }

    open override var hash: Int { _cgImage.map { ObjectIdentifier($0).hashValue } ?? 0 }

    // MARK: Symbols and configurations

    open var isSymbolImage: Bool { _symbol != nil }

    /// Tinted when shown: template images, and symbols unless they're asked to keep their color.
    var _isTemplate: Bool { _renderingMode == .alwaysTemplate || (_renderingMode == .automatic && _symbol != nil) }

    open var symbolConfiguration: UIImage.SymbolConfiguration? { _symbol?.configuration }

    open var configuration: UIImage.Configuration? { _symbol?.configuration ?? _configuration }

    /// The traits the image was made for (empty when it wasn't made for any).
    open var traitCollection: UITraitCollection { configuration?.traitCollection ?? UITraitCollection() }

    /// The asset holding this image's appearance variants; one is made (holding just this image) when asked.
    open var imageAsset: UIImageAsset? {
        if let _asset { return _asset }
        let asset = UIImageAsset()
        asset._entries.append((traitCollection, _copy()))
        return UIImage._assetLock.withLock {
            if let first = _storedAsset { return first }
            _storedAsset = asset
            return asset
        }
    }

    /// The symbol redrawn with the configuration applied on top of its own; nil for images that aren't symbols.
    @discardableResult open func applyingSymbolConfiguration(_ configuration: UIImage.SymbolConfiguration) -> UIImage? {
        guard let symbol = _symbol else { return nil }
        return _redrawnSymbol(symbol.name, symbol.configuration.applying(configuration))
    }

    /// A symbol redrawn with the configuration on top of its own, the asset's variant for the configuration's
    /// traits, or the image with the configuration recorded.
    @discardableResult open func withConfiguration(_ configuration: UIImage.Configuration) -> UIImage {
        if let symbol = _symbol {
            return _redrawnSymbol(symbol.name, symbol.configuration.applying(configuration)) ?? self
        }
        if let asset = _asset, asset._entries.count > 1, let traits = configuration.traitCollection {
            let variant = asset.image(with: traits)._copy()
            variant._asset = asset
            variant._configuration = configuration
            return variant
        }
        let copy = _copy()
        copy._configuration = configuration
        return copy
    }

    func _redrawnSymbol(_ name: String, _ configuration: UIImage.SymbolConfiguration) -> UIImage? {
        guard let drawing = _Symbols.drawing(named: name),
              let (image, scale) = _Symbols.render(named: name, drawing, configuration: configuration) else { return nil }
        let copy = _copy()
        copy._cgImage = image
        copy._scale = scale
        copy._symbol = (name, configuration)
        return copy
    }

    /// The symbol's baseline: a fifth of the way up, as text sits beside it.
    public var baselineOffsetFromBottom: CGFloat? {
        if let _baselineOffset { return _baselineOffset }
        return _symbol != nil ? size.height * 0.2 : nil
    }

    @discardableResult open func withBaselineOffset(fromBottom baselineOffset: CGFloat) -> UIImage {
        let copy = _copy()
        copy._baselineOffset = baselineOffset
        return copy
    }

    open class var add: UIImage { UIImage(systemName: "plus")! }
    open class var remove: UIImage { UIImage(systemName: "minus")! }
    open class var actions: UIImage { UIImage(systemName: "ellipsis")! }
    open class var checkmark: UIImage { UIImage(systemName: "checkmark")! }
    open class var strokedCheckmark: UIImage {
        UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(weight: .bold))!
    }

    // MARK: Animated images from assets

    /// `name0`, `name1`, ... (up to `name1024`) from the app's assets, as one animated image.
    @discardableResult open class func animatedImageNamed(_ name: String, duration: TimeInterval) -> UIImage? {
        var frames: [UIImage] = []
        for index in 0...1024 {
            guard let frame = UIImage(named: "\(name)\(index)") else {
                if index == 0 { continue }
                break
            }
            frames.append(frame)
        }
        return animatedImage(with: frames, duration: duration)
    }

    @discardableResult open class func animatedResizableImageNamed(_ name: String, capInsets: UIEdgeInsets, duration: TimeInterval) -> UIImage? {
        animatedResizableImageNamed(name, capInsets: capInsets, resizingMode: .tile, duration: duration)
    }

    @discardableResult open class func animatedResizableImageNamed(_ name: String, capInsets: UIEdgeInsets, resizingMode: UIImage.ResizingMode, duration: TimeInterval) -> UIImage? {
        guard let animated = animatedImageNamed(name, duration: duration), let frames = animated._images else { return nil }
        let resizable = frames.map { $0.resizableImage(withCapInsets: capInsets, resizingMode: resizingMode) }
        return animatedImage(with: resizable, duration: duration)
    }

    // MARK: Encoding

    /// A PNG file: Android's encoder (`AndroidBitmap_compress`), or UIKit's own uncompressed one without it.
    @discardableResult public func pngData() -> Data? {
        guard let cg = _uprightCGImage else { return nil }
        if let bytes = SystemPlatforms.current?.encodeImage(cg.bitmap, format: .png, quality: 100) { return Data(bytes) }
        return _PNGEncoder.encode(cg)
    }

    /// A JPEG file (`AndroidBitmap_compress`); nil without the system's encoder.
    @discardableResult public func jpegData(compressionQuality: CGFloat) -> Data? {
        guard let cg = _uprightCGImage else { return nil }
        let quality = Int((max(0, min(1, compressionQuality)) * 100).rounded())
        return SystemPlatforms.current?.encodeImage(cg.bitmap, format: .jpeg, quality: quality).map { Data($0) }
    }

    /// Android has no HEIF image encoder in the NDK: nil.
    @discardableResult public func heicData() -> Data? { nil }

    /// The CIImage the image was made from (`UIImage(ciImage:)`); nil for other images, as on iOS.
    open var ciImage: CIImage? { _ciImage }
    var _ciImage: CIImage?

    /// The CIImage rendered (in software) over its extent; empty for an image of infinite extent.
    public init(ciImage: CIImage) {
        _cgImage = _CoreImageRendering.render(ciImage)
        _ciImage = ciImage
        super.init()
    }

    public init(ciImage: CIImage, scale: CGFloat, orientation: UIImage.Orientation) {
        _cgImage = _CoreImageRendering.render(ciImage)
        _ciImage = ciImage
        _scale = scale > 0 ? scale : 1
        _orientation = orientation
        super.init()
    }

    /// The catalog image an asset symbol names; an empty image if the app's assets lack it.
    public convenience init(resource: ImageResource) {
        if let (image, scale) = _ImageAssets.load(named: resource.name) {
            self.init(cgImage: image, scale: scale, orientation: .up)
            _name = resource.name
            _attachAppearanceVariants()
        } else {
            self.init()
        }
    }

    open var imageRendererFormat: UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = _scale
        return format
    }

    // MARK: Preparing

    /// Decoded images are ready to draw already; the completion runs on a background queue, as on iOS.
    open func prepareForDisplay(completionHandler: @escaping @Sendable (UIImage?) -> Void) {
        nonisolated(unsafe) let image = self
        DispatchQueue.global(qos: .userInitiated).async { completionHandler(image.preparingForDisplay()) }
    }

    open func prepareThumbnail(of size: CGSize, completionHandler: @escaping @Sendable (UIImage?) -> Void) {
        nonisolated(unsafe) let image = self
        DispatchQueue.global(qos: .userInitiated).async { completionHandler(image.preparingThumbnail(of: size)) }
    }

    // MARK: Resizable drawing

    /// Nine slices: the corners at their size, the edges and center stretched or tiled to fill.
    func _drawResizable(in rect: CGRect) {
        guard let cg = _uprightCGImage else { return }
        let s = size, insets = _capInsets
        let left = min(insets.left, s.width), right = min(insets.right, s.width - left)
        let top = min(insets.top, s.height), bottom = min(insets.bottom, s.height - top)
        let sourceX: [CGFloat] = [0, left, s.width - right, s.width]
        let sourceY: [CGFloat] = [0, top, s.height - bottom, s.height]
        let destX: [CGFloat] = [rect.minX, rect.minX + left, max(rect.minX + left, rect.maxX - right), rect.maxX]
        let destY: [CGFloat] = [rect.minY, rect.minY + top, max(rect.minY + top, rect.maxY - bottom), rect.maxY]
        for row in 0..<3 {
            for column in 0..<3 {
                let source = CGRect(x: sourceX[column], y: sourceY[row], width: sourceX[column + 1] - sourceX[column],
                                    height: sourceY[row + 1] - sourceY[row])
                let dest = CGRect(x: destX[column], y: destY[row], width: destX[column + 1] - destX[column],
                                  height: destY[row + 1] - destY[row])
                guard source.width > 0, source.height > 0, dest.width > 0, dest.height > 0 else { continue }
                let pixels = CGRect(x: source.minX * _scale, y: source.minY * _scale, width: source.width * _scale,
                                    height: source.height * _scale).integral
                guard let piece = cg.cropping(to: pixels) else { continue }
                let slice = UIImage(cgImage: piece, scale: _scale, orientation: .up)
                let stretches = _resizingMode == .stretch || (row != 1 && column != 1)
                if stretches || (row == 1 && column == 1 && source.width == 1 && source.height == 1) {
                    slice._drawPlain(in: dest)
                } else {
                    slice._tile(in: dest, horizontally: column == 1, vertically: row == 1)
                }
            }
        }
    }

    /// Tiles along the axes given, stretching along the others.
    func _tile(in rect: CGRect, horizontally: Bool, vertically: Bool) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let s = size
        // A strip a point wide (the usual resizable image) looks the same stretched, and draws once.
        let w = horizontally && s.width > 1 ? s.width : rect.width, h = vertically && s.height > 1 ? s.height : rect.height
        guard w > 0, h > 0 else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        var y = rect.minY
        while y < rect.maxY {
            var x = rect.minX
            while x < rect.maxX {
                _drawPlain(in: CGRect(x: x, y: y, width: w, height: h))
                x += w
            }
            y += h
        }
        ctx.restoreGState()
    }

    // MARK: @generated stubs begin UIImage
    // MARK: @generated stubs end
}

extension _ImageAssets {
    static func warnSymbol(_ name: String) {
        guard caches.withLock({ $0.warnedSymbols.insert(name).inserted }) else { return }
        Platforms.current?.log(.warning, "UIKit: UIImage(systemName: \"\(name)\") is nil: it isn't one of the symbols UIKit draws on Android.")
    }
}
