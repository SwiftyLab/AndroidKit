import Foundation
import CoreGraphics
import Rasterizer

public let kCIInputImageKey = "inputImage"
public let kCIInputBackgroundImageKey = "inputBackgroundImage"
public let kCIInputRadiusKey = "inputRadius"
public let kCIInputSaturationKey = "inputSaturation"
public let kCIInputBrightnessKey = "inputBrightness"
public let kCIInputContrastKey = "inputContrast"
public let kCIInputEVKey = "inputEV"
public let kCIInputTransformKey = "inputTransform"
public let kCIInputScaleKey = "inputScale"
public let kCIInputAspectRatioKey = "inputAspectRatio"
public let kCIInputColorKey = "inputColor"
public let kCIInputExtentKey = "inputExtent"
public let kCIInputIntensityKey = "inputIntensity"
public let kCIOutputImageKey = "outputImage"
public let kCIAttributeFilterName = "CIAttributeFilterName"
public let kCIAttributeFilterDisplayName = "CIAttributeFilterDisplayName"
public let kCICategoryBlur = "CICategoryBlur"
public let kCICategoryColorAdjustment = "CICategoryColorAdjustment"
public let kCICategoryColorEffect = "CICategoryColorEffect"
public let kCICategoryCompositeOperation = "CICategoryCompositeOperation"
public let kCICategoryGeometryAdjustment = "CICategoryGeometryAdjustment"
public let kCICategoryGenerator = "CICategoryGenerator"
public let kCICategoryBuiltIn = "CICategoryBuiltIn"

/// A filter by name, with its inputs set by key. Only the filters listed in `filterNames(inCategory:)` exist here;
/// `CIFilter(name:)` is nil for the rest.
open class CIFilter: NSObject, @unchecked Sendable {
    struct Definition {
        var categories: [String]
        var inputs: [String: Any]
        var output: (CIFilter) -> CIImage?
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let v as Double: return v
        case let v as CGFloat: return Double(v)
        case let v as Float: return Double(v)
        case let v as Int: return Double(v)
        case let v as NSNumber: return v.doubleValue
        default: return nil
        }
    }

    private static let definitions: [String: Definition] = coreDefinitions.merging(moreDefinitions) { a, _ in a }

    private static let coreDefinitions: [String: Definition] = [
        "CIGaussianBlur": Definition(categories: [kCICategoryBlur], inputs: [kCIInputRadiusKey: 10.0]) { f in
            f.image.map { $0.applyingGaussianBlur(sigma: f.number(kCIInputRadiusKey)) }
        },
        "CIColorControls": Definition(categories: [kCICategoryColorAdjustment],
                                      inputs: [kCIInputSaturationKey: 1.0, kCIInputBrightnessKey: 0.0, kCIInputContrastKey: 1.0]) { f in
            f.image.map {
                CIImage(recipe: .colorControls($0.recipe, saturation: Float(f.number(kCIInputSaturationKey)),
                                               brightness: Float(f.number(kCIInputBrightnessKey)), contrast: Float(f.number(kCIInputContrastKey))))
            }
        },
        "CIExposureAdjust": Definition(categories: [kCICategoryColorAdjustment], inputs: [kCIInputEVKey: 0.5]) { f in
            f.image.map { CIImage(recipe: .exposure($0.recipe, ev: Float(f.number(kCIInputEVKey)))) }
        },
        "CIColorInvert": Definition(categories: [kCICategoryColorEffect], inputs: [:]) { f in
            f.image.map { CIImage(recipe: .invert($0.recipe)) }
        },
        "CIPhotoEffectMono": Definition(categories: [kCICategoryColorEffect], inputs: [:]) { f in
            f.image.map { CIImage(recipe: .colorControls($0.recipe, saturation: 0, brightness: 0, contrast: 1)) }
        },
        "CIColorMatrix": Definition(categories: [kCICategoryColorAdjustment], inputs: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ]) { f in
            func v(_ key: String) -> SIMD4<Float> {
                let c = f.values[key] as? CIVector ?? CIVector(x: 0, y: 0, z: 0, w: 0)
                return SIMD4(Float(c.x), Float(c.y), Float(c.z), Float(c.w))
            }
            return f.image.map {
                CIImage(recipe: .colorMatrix($0.recipe, r: v("inputRVector"), g: v("inputGVector"), b: v("inputBVector"),
                                             a: v("inputAVector"), bias: v("inputBiasVector")))
            }
        },
        "CISourceOverCompositing": Definition(categories: [kCICategoryCompositeOperation], inputs: [:]) { f in
            guard let top = f.image else { return nil }
            guard let bottom = f.values[kCIInputBackgroundImageKey] as? CIImage else { return top }
            return top.composited(over: bottom)
        },
        "CIAffineTransform": Definition(categories: [kCICategoryGeometryAdjustment], inputs: [:]) { f in
            let t: CGAffineTransform
            switch f.values[kCIInputTransformKey] {
            case let value as CGAffineTransform: t = value
            case let value as CIVector: t = value.cgAffineTransformValue
            default: t = .identity
            }
            return f.image?.transformed(by: t, highQualityDownsample: true)
        },
        "CILanczosScaleTransform": Definition(categories: [kCICategoryGeometryAdjustment],
                                              inputs: [kCIInputScaleKey: 1.0, kCIInputAspectRatioKey: 1.0]) { f in
            let s = CGFloat(f.number(kCIInputScaleKey)), a = CGFloat(f.number(kCIInputAspectRatioKey))
            return f.image?.transformed(by: CGAffineTransform(scaleX: s * a, y: s), highQualityDownsample: true)
        },
        "CICrop": Definition(categories: [kCICategoryGeometryAdjustment], inputs: ["inputRectangle": CIVector(x: -8e307, y: -8e307, z: 1.7e308, w: 1.7e308)]) { f in
            guard let r = f.values["inputRectangle"] as? CIVector else { return f.image }
            return f.image?.cropped(to: r.cgRectValue)
        },
        "CIConstantColorGenerator": Definition(categories: [kCICategoryGenerator], inputs: [kCIInputColorKey: CIColor.black]) { f in
            CIImage(color: f.values[kCIInputColorKey] as? CIColor ?? .black)
        },
        "CIQRCodeGenerator": Definition(categories: [kCICategoryGenerator, kCICategoryStillImage],
                                        inputs: ["inputMessage": Data(), "inputCorrectionLevel": "M"]) { f in
            let message: [UInt8]
            switch f.values["inputMessage"] {
            case let data as Data: message = [UInt8](data)
            case let data as NSData: message = [UInt8](data as Data)
            default: return nil
            }
            guard !message.isEmpty, let level = QRCode.Level(letter: f.values["inputCorrectionLevel"] as? String ?? "M"),
                  let symbol = QRCode.encode(message, level: level) else { return nil }
            // One module a pixel, with a one-module light border; dark modules black, light ones white.
            let side = symbol.size + 2
            var pixels = [UInt8](repeating: 255, count: side * side * 4)
            for y in 0..<symbol.size {
                for x in 0..<symbol.size where symbol.dark(x, y) {
                    let i = ((y + 1) * side + x + 1) * 4
                    pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0
                }
            }
            return CIImage(cgImage: CGImage(bitmap: Bitmap(width: side, height: side, pixels: pixels)))
        },
    ]

    /// The filter's name; changing it renames the filter but keeps what it does.
    open var name: String
    /// The built-in filter this one is, if it is one.
    private let kind: String?
    /// The filter a registered constructor made for this name, which this one passes everything to.
    private let registered: CIFilter?
    var values: [String: Any]

    /// A filter of your own: subclass and override `outputImage`.
    public override init() {
        name = String(describing: type(of: self))
        kind = nil
        registered = nil
        values = [:]
        super.init()
    }

    public required init?(coder: NSCoder) {
        guard let name = coder.decodeObject(forKey: "name") as? String else { return nil }
        self.name = name
        kind = Self.definitions[name] == nil ? nil : name
        registered = nil
        values = kind.flatMap { Self.definitions[$0]?.inputs } ?? [:]
        super.init()
    }

    /// The filter with its default inputs; nil for a name that isn't built in here or registered.
    public init?(name: String) {
        if let definition = Self.definitions[name] {
            kind = name
            registered = nil
            values = definition.inputs
        } else if let entry = Self.registry.withLock({ $0[name] }), let made = entry.constructor.filter(withName: name) {
            kind = nil
            registered = made
            values = [:]
        } else {
            return nil
        }
        self.name = name
        super.init()
    }

    public convenience init?(name: String, parameters params: [String: Any]?) {
        self.init(name: name)
        for (key, value) in params ?? [:] { setValue(value, forKey: key) }
    }

    public convenience init?(name: String, withInputParameters params: [String: Any]?) {
        self.init(name: name, parameters: params)
    }

    // MARK: Registered filters

    private struct Registration {
        var constructor: any CIFilterConstructor
        var attributes: [String: Any]
    }

    private static let registry = LockedRegistry()

    private final class LockedRegistry: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String: Registration] = [:]
        func withLock<T>(_ body: (inout [String: Registration]) -> T) -> T {
            lock.lock(); defer { lock.unlock() }
            return body(&entries)
        }
    }

    /// Makes `CIFilter(name:)` return the constructor's filter for `name`, and lists it under the categories in
    /// `attributes[kCIAttributeFilterCategories]`. The filter you get from `CIFilter(name:)` passes its inputs and
    /// output to the constructed one, but isn't an instance of its class.
    open class func registerName(_ name: String, constructor anObject: any CIFilterConstructor, classAttributes attributes: [String: Any] = [:]) {
        registry.withLock { $0[name] = Registration(constructor: anObject, attributes: attributes) }
    }

    private static func registeredCategories(_ name: String) -> [String]? {
        registry.withLock { $0[name] }.map { $0.attributes[kCIAttributeFilterCategories] as? [String] ?? [] }
    }

    private static func allNames() -> [(String, [String])] {
        definitions.map { ($0.key, $0.value.categories) } + registry.withLock { $0.map { ($0.key, $0.value.attributes[kCIAttributeFilterCategories] as? [String] ?? []) } }
    }

    open class func filterNames(inCategory category: String?) -> [String] {
        allNames().filter { category == nil || category == kCICategoryBuiltIn && definitions[$0.0] != nil || $0.1.contains(category!) }.map(\.0).sorted()
    }

    open class func filterNames(inCategories categories: [String]?) -> [String] {
        guard let categories, !categories.isEmpty else { return filterNames(inCategory: nil) }
        return allNames().filter { d in
            categories.allSatisfy { ($0 == kCICategoryBuiltIn && definitions[d.0] != nil) || d.1.contains($0) }
        }.map(\.0).sorted()
    }

    // MARK: Names and descriptions

    /// "Gaussian Blur" for `CIGaussianBlur`; a registered filter's `kCIAttributeFilterDisplayName`. Nil for a name
    /// that isn't a filter here.
    open class func localizedName(forFilterName filterName: String) -> String? {
        if let entry = registry.withLock({ $0[filterName] }) {
            return entry.attributes[kCIAttributeFilterDisplayName] as? String ?? words(filterName)
        }
        return definitions[filterName] == nil ? nil : words(filterName)
    }

    /// "Color Adjustment" for `kCICategoryColorAdjustment`.
    open class func localizedName(forCategory category: String) -> String {
        words(category.hasPrefix("CICategory") ? String(category.dropFirst("CICategory".count)) : category)
    }

    /// What the filter does, in a sentence; a registered filter's `kCIAttributeDescription`.
    open class func localizedDescription(forFilterName filterName: String) -> String? {
        if let entry = registry.withLock({ $0[filterName] }) { return entry.attributes[kCIAttributeDescription] as? String }
        return descriptions[filterName] ?? moreDescriptions[filterName]
    }

    /// A registered filter's `kCIAttributeReferenceDocumentation`; nil for the built-in ones.
    open class func localizedReferenceDocumentation(forFilterName filterName: String) -> URL? {
        registry.withLock { $0[filterName] }.flatMap { $0.attributes[kCIAttributeReferenceDocumentation] as? URL }
    }

    private static let descriptions: [String: String] = [
        "CIGaussianBlur": "Blurs the image with a Gaussian of the given radius.",
        "CIColorControls": "Changes saturation, brightness and contrast.",
        "CIExposureAdjust": "Brightens or darkens the image by a number of photographic stops.",
        "CIColorInvert": "Inverts the colors.",
        "CIPhotoEffectMono": "Turns the image black and white.",
        "CIColorMatrix": "Multiplies the colors by a matrix and adds a bias.",
        "CISourceOverCompositing": "Places the image over the background image.",
        "CIAffineTransform": "Moves, scales or rotates the image by an affine transform.",
        "CILanczosScaleTransform": "Scales the image, averaging pixels when it shrinks.",
        "CICrop": "Cuts the image to a rectangle.",
        "CIConstantColorGenerator": "Makes an image of infinite extent in one color.",
        "CIQRCodeGenerator": "Makes a QR code of the input message, one pixel a module.",
    ]

    /// "CIGaussianBlur" → "Gaussian Blur".
    static func words(_ name: String) -> String {
        let base = name.hasPrefix("CI") ? String(name.dropFirst(2)) : name
        var out = ""
        let chars = Array(base)
        for (i, c) in chars.enumerated() {
            if i > 0, c.isUppercase, chars[i - 1].isLowercase || (i + 1 < chars.count && chars[i + 1].isLowercase && chars[i - 1].isUppercase) {
                out.append(" ")
            }
            out.append(c)
        }
        return out
    }

    // MARK: Inputs and output

    open var inputKeys: [String] {
        if let registered { return registered.inputKeys }
        guard let kind else { return [] }
        return ([kCIInputImageKey] + (Self.definitions[kind]?.inputs.keys.sorted() ?? [])).filter { $0 != kCIInputImageKey || !(Self.definitions[kind]?.categories.contains(kCICategoryGenerator) ?? false) }
    }
    open var outputKeys: [String] { registered?.outputKeys ?? [kCIOutputImageKey] }
    open var attributes: [String: Any] {
        var a: [String: Any] = registered?.attributes ?? [:]
        a[kCIAttributeFilterName] = name
        a[kCIAttributeFilterDisplayName] = Self.localizedName(forFilterName: name) ?? Self.words(name)
        if let kind { a[kCIAttributeFilterCategories] = Self.definitions[kind]?.categories }
        else if let categories = Self.registeredCategories(name) { a[kCIAttributeFilterCategories] = categories }
        return a
    }

    open func setValue(_ value: Any?, forKey key: String) {
        if let registered { registered.setValue(value, forKey: key); return }
        if key == kCIOutputImageKey { return }
        values[key] = value
    }

    open func value(forKey key: String) -> Any? {
        if let registered { return registered.value(forKey: key) }
        return key == kCIOutputImageKey ? outputImage : values[key]
    }

    open func setDefaults() {
        if let registered { registered.setDefaults(); return }
        let image = values[kCIInputImageKey], background = values[kCIInputBackgroundImageKey]
        values = kind.flatMap { Self.definitions[$0]?.inputs } ?? [:]
        values[kCIInputImageKey] = image
        values[kCIInputBackgroundImageKey] = background
    }

    /// The result for the current inputs; nil while a required input image is missing, and for a subclass that
    /// doesn't override it.
    open var outputImage: CIImage? {
        if let registered { return registered.outputImage }
        return kind.flatMap { Self.definitions[$0]?.output(self) }
    }

    var image: CIImage? { values[kCIInputImageKey] as? CIImage }
    func number(_ key: String) -> Double {
        Self.number(values[key]) ?? Self.number(kind.flatMap { Self.definitions[$0]?.inputs[key] }) ?? 0
    }
}

extension CIFilter: NSSecureCoding {
    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(name, forKey: "name")
    }
}

/// Makes filters by name, for `CIFilter.registerName(_:constructor:classAttributes:)`.
public protocol CIFilterConstructor {
    func filter(withName name: String) -> CIFilter?
}

/// What a filter class provides: its output, and optionally attributes describing it.
public protocol CIFilterProtocol {
    var outputImage: CIImage? { get }
    static func customAttributes() -> [String: Any]?
}

extension CIFilterProtocol {
    /// None, by default.
    public static func customAttributes() -> [String: Any]? { nil }
}
