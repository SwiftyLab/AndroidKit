// Image: an asset, a system symbol or a UIImage, drawn by a UIImageView.
import UIKit

/// An image: from the app's assets, a system symbol (`Image(systemName:)`), or a UIImage. It's drawn at its own
/// size unless it's `resizable()`.
public struct Image: Equatable, View, _PrimitiveView {
    enum Source: Equatable {
        case named(String, Bundle?)
        case system(String)
        case platform(PlatformImage)
    }

    struct PlatformImage: Equatable {
        let image: UIImage
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.image === rhs.image }
    }

    var source: Source
    var isResizable = false
    var capInsets = EdgeInsets()
    var renderingMode: TemplateRenderingMode?
    var label: String?

    public init(_ name: String, bundle: Bundle? = nil) {
        source = .named(name, bundle)
        label = name
    }

    public init(_ name: String, bundle: Bundle? = nil, label: Text) {
        source = .named(name, bundle)
        self.label = label.plainString(in: EnvironmentValues())
    }

    public init(decorative name: String, bundle: Bundle? = nil) { source = .named(name, bundle) }

    /// A system symbol, from AndroidKit's symbol set (see the Symbols module).
    public init(systemName: String) {
        source = .system(systemName)
        label = systemName
    }

    public init(systemName: String, variableValue: Double?) { self.init(systemName: systemName) }

    public init(uiImage: UIImage) { source = .platform(PlatformImage(image: uiImage)) }

    /// An image from the app's assets. Variable-value symbols aren't drawn partly filled on Android, so
    /// `variableValue` isn't used.
    public init(_ name: String, variableValue: Double?, bundle: Bundle? = nil) { self.init(name, bundle: bundle) }

    public init(_ name: String, variableValue: Double?, bundle: Bundle? = nil, label: Text) { self.init(name, bundle: bundle, label: label) }

    public init(decorative name: String, variableValue: Double?, bundle: Bundle? = nil) { self.init(decorative: name, bundle: bundle) }

    /// A bitmap, at `scale` pixels a point, turned by `orientation`.
    public init(_ cgImage: CGImage, scale: CGFloat, orientation: Image.Orientation = .up, label: Text) {
        self.init(decorative: cgImage, scale: scale, orientation: orientation)
        self.label = label.plainString(in: EnvironmentValues())
    }

    public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Image.Orientation = .up) {
        let uiOrientation: UIImage.Orientation = switch orientation {
        case .up: .up
        case .upMirrored: .upMirrored
        case .down: .down
        case .downMirrored: .downMirrored
        case .left: .left
        case .leftMirrored: .leftMirrored
        case .right: .right
        case .rightMirrored: .rightMirrored
        }
        source = .platform(PlatformImage(image: UIImage(cgImage: cgImage, scale: scale, orientation: uiOrientation)))
    }

    public init(_ resource: ImageResource) { self.init(resource.name, bundle: resource.bundle) }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ImageNode() }

    /// Lets the image stretch to the size it's offered.
    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image {
        var image = self
        image.isResizable = true
        image.capInsets = capInsets
        return image
    }

    /// Draws the image in its own colors or as a template in the foreground color.
    public func renderingMode(_ renderingMode: TemplateRenderingMode?) -> Image {
        var image = self
        image.renderingMode = renderingMode
        return image
    }

    public func interpolation(_ interpolation: Interpolation) -> Image { self }
    public func antialiased(_ isAntialiased: Bool) -> Image { self }
    public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> Image { self }

    public enum ResizingMode: Hashable, Sendable { case tile, stretch }
    public enum TemplateRenderingMode: Hashable, Sendable { case template, original }
    public enum Interpolation: Hashable, Sendable { case none, low, medium, high }
    public enum Scale: Hashable, Sendable { case small, medium, large }
    public enum Orientation: UInt8, Hashable, CaseIterable, Sendable {
        case up, upMirrored, down, downMirrored, left, leftMirrored, right, rightMirrored
    }

    /// The UIImage for `environment`: symbols are sized by its font.
    func uiImage(in environment: EnvironmentValues) -> UIImage? {
        switch source {
        case let .named(name, bundle):
            return UIImage(named: name, in: bundle, compatibleWith: environment.traitCollection)
        case let .system(name):
            var font = (environment.font ?? .body).uiFont(compatibleWith: environment.traitCollection)
            switch environment.imageScale {
            case .small: font = font.withSize(font.pointSize * 0.8)
            case .large: font = font.withSize(font.pointSize * 1.3)
            case .medium: break
            }
            return UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(font: font))
        case let .platform(platform):
            return platform.image
        }
    }

    var isSymbol: Bool {
        if case .system = source { return true }
        return false
    }
}

/// An image in the app's asset catalog, by name.
public struct ImageResource: Hashable, Sendable {
    let name: String
    nonisolated(unsafe) let bundle: Bundle
    public init(name: String, bundle: Bundle) {
        self.name = name
        self.bundle = bundle
    }
}

/// How a symbol's layers are colored. AndroidKit's symbols have one layer.
public struct SymbolRenderingMode: Hashable, Sendable {
    let rawValue: Int
    public static let monochrome = SymbolRenderingMode(rawValue: 0)
    public static let multicolor = SymbolRenderingMode(rawValue: 1)
    public static let hierarchical = SymbolRenderingMode(rawValue: 2)
    public static let palette = SymbolRenderingMode(rawValue: 3)
}

@MainActor final class _ImageView: UIImageView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    override init(image: UIImage?) {
        super.init(image: image)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

@MainActor final class ImageNode: ViewNode {
    let imageView = _ImageView(frame: .zero)
    private var image: Image?
    private var resolved: UIImage?

    override func update(_ view: any View) {
        let image = view as! Image
        self.image = image
        var uiImage = image.uiImage(in: environment)
        if let mode = image.renderingMode {
            uiImage = uiImage?.withRenderingMode(mode == .template ? .alwaysTemplate : .alwaysOriginal)
        }
        resolved = uiImage
        if imageView.image !== uiImage { imageView.image = uiImage }
        imageView.contentMode = image.isResizable ? .scaleToFill : .center
        let tint = environment.foregroundColor
        if imageView.tintColor?.isEqual(tint) != true { imageView.tintColor = tint }
        imageView.accessibilityLabel = image.label
        imageView.isAccessibilityElement = image.label != nil
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let natural = resolved?.size ?? .zero
        guard image?.isResizable == true else { return natural }
        return CGSize(width: proposal.width.map { $0.isFinite ? $0 : natural.width } ?? natural.width,
                      height: proposal.height.map { $0.isFinite ? $0 : natural.height } ?? natural.height)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(imageView, to: container, rect: rect)
    }

    override func removeViews() { imageView.removeFromSuperview() }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        guard image?.isSymbol == true else { return nil }
        let font = (environment.font ?? .body).uiFont(compatibleWith: environment.traitCollection)
        return size.height / 2 + font.capHeight / 2
    }
}
