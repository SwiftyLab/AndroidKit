// GraphicsContext: the drawing context a `Canvas` renderer gets.
//
// A context is a value: copying it and changing the copy's transform, opacity, blend mode, clips or filters leaves
// the original alone. Every drawing call applies the context's state around one Core Graphics drawing operation.
// While filters or layer masks are in effect, each operation is drawn into an offscreen bitmap first, which is
// filtered and masked pixel by pixel and then composited, so the filters really apply to what is drawn.

import UIKit
import struct Rasterizer.Bitmap

// MARK: - Supporting types

/// A 4×5 matrix that maps an RGBA color to another: each output component is the dot product of a row with
/// (r, g, b, a, 1).
@frozen public struct ColorMatrix: Equatable, Sendable {
    public var r1: Float = 1, r2: Float = 0, r3: Float = 0, r4: Float = 0, r5: Float = 0
    public var g1: Float = 0, g2: Float = 1, g3: Float = 0, g4: Float = 0, g5: Float = 0
    public var b1: Float = 0, b2: Float = 0, b3: Float = 1, b4: Float = 0, b5: Float = 0
    public var a1: Float = 0, a2: Float = 0, a3: Float = 0, a4: Float = 1, a5: Float = 0

    /// The identity matrix.
    @inlinable public init() {}

    func apply(_ c: (Float, Float, Float, Float)) -> (Float, Float, Float, Float) {
        (r1 * c.0 + r2 * c.1 + r3 * c.2 + r4 * c.3 + r5,
         g1 * c.0 + g2 * c.1 + g3 * c.2 + g4 * c.3 + g5,
         b1 * c.0 + b2 * c.1 + b3 * c.2 + b4 * c.3 + b5,
         a1 * c.0 + a2 * c.1 + a3 * c.2 + a4 * c.3 + a5)
    }

    static func rgb(_ m: [Float], offset: Float = 0) -> ColorMatrix {
        var matrix = ColorMatrix()
        matrix.r1 = m[0]; matrix.r2 = m[1]; matrix.r3 = m[2]; matrix.r5 = offset
        matrix.g1 = m[3]; matrix.g2 = m[4]; matrix.g3 = m[5]; matrix.g5 = offset
        matrix.b1 = m[6]; matrix.b2 = m[7]; matrix.b3 = m[8]; matrix.b5 = offset
        return matrix
    }
}

extension GraphicsContext {
    /// How drawing combines with what is already there.
    @frozen public struct BlendMode: RawRepresentable, Equatable, Sendable {
        public typealias RawValue = Int32
        public let rawValue: Int32
        @inlinable public init(rawValue: Int32) { self.rawValue = rawValue }

        public static var normal: BlendMode { BlendMode(rawValue: CGBlendMode.normal.rawValue) }
        public static var multiply: BlendMode { BlendMode(rawValue: CGBlendMode.multiply.rawValue) }
        public static var screen: BlendMode { BlendMode(rawValue: CGBlendMode.screen.rawValue) }
        public static var overlay: BlendMode { BlendMode(rawValue: CGBlendMode.overlay.rawValue) }
        public static var darken: BlendMode { BlendMode(rawValue: CGBlendMode.darken.rawValue) }
        public static var lighten: BlendMode { BlendMode(rawValue: CGBlendMode.lighten.rawValue) }
        public static var colorDodge: BlendMode { BlendMode(rawValue: CGBlendMode.colorDodge.rawValue) }
        public static var colorBurn: BlendMode { BlendMode(rawValue: CGBlendMode.colorBurn.rawValue) }
        public static var softLight: BlendMode { BlendMode(rawValue: CGBlendMode.softLight.rawValue) }
        public static var hardLight: BlendMode { BlendMode(rawValue: CGBlendMode.hardLight.rawValue) }
        public static var difference: BlendMode { BlendMode(rawValue: CGBlendMode.difference.rawValue) }
        public static var exclusion: BlendMode { BlendMode(rawValue: CGBlendMode.exclusion.rawValue) }
        public static var hue: BlendMode { BlendMode(rawValue: CGBlendMode.hue.rawValue) }
        public static var saturation: BlendMode { BlendMode(rawValue: CGBlendMode.saturation.rawValue) }
        public static var color: BlendMode { BlendMode(rawValue: CGBlendMode.color.rawValue) }
        public static var luminosity: BlendMode { BlendMode(rawValue: CGBlendMode.luminosity.rawValue) }
        public static var clear: BlendMode { BlendMode(rawValue: CGBlendMode.clear.rawValue) }
        public static var copy: BlendMode { BlendMode(rawValue: CGBlendMode.copy.rawValue) }
        public static var sourceIn: BlendMode { BlendMode(rawValue: CGBlendMode.sourceIn.rawValue) }
        public static var sourceOut: BlendMode { BlendMode(rawValue: CGBlendMode.sourceOut.rawValue) }
        public static var sourceAtop: BlendMode { BlendMode(rawValue: CGBlendMode.sourceAtop.rawValue) }
        public static var destinationOver: BlendMode { BlendMode(rawValue: CGBlendMode.destinationOver.rawValue) }
        public static var destinationIn: BlendMode { BlendMode(rawValue: CGBlendMode.destinationIn.rawValue) }
        public static var destinationOut: BlendMode { BlendMode(rawValue: CGBlendMode.destinationOut.rawValue) }
        public static var destinationAtop: BlendMode { BlendMode(rawValue: CGBlendMode.destinationAtop.rawValue) }
        public static var xor: BlendMode { BlendMode(rawValue: CGBlendMode.xor.rawValue) }
        public static var plusDarker: BlendMode { BlendMode(rawValue: CGBlendMode.plusDarker.rawValue) }
        public static var plusLighter: BlendMode { BlendMode(rawValue: CGBlendMode.plusLighter.rawValue) }

        var cgBlendMode: CGBlendMode { CGBlendMode(rawValue: rawValue) ?? .normal }
    }

    /// Options for `clip(to:style:options:)` and `clipToLayer(opacity:options:content:)`.
    @frozen public struct ClipOptions: OptionSet, Sendable {
        public typealias RawValue = UInt32
        public typealias Element = ClipOptions
        public typealias ArrayLiteralElement = ClipOptions
        public let rawValue: UInt32
        @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Keeps what is outside the shape instead of inside.
        public static var inverse: ClipOptions { ClipOptions(rawValue: 1) }
    }

    /// Options for a blur filter.
    @frozen public struct BlurOptions: OptionSet, Sendable {
        public typealias RawValue = UInt32
        public typealias Element = BlurOptions
        public typealias ArrayLiteralElement = BlurOptions
        public let rawValue: UInt32
        @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Treats the result as opaque.
        public static var opaque: BlurOptions { BlurOptions(rawValue: 2) }
        /// Dithers the result (no visible change at 8 bits per channel here).
        public static var dithersResult: BlurOptions { BlurOptions(rawValue: 4) }
    }

    /// Options for a filter.
    @frozen public struct FilterOptions: OptionSet, Sendable {
        public typealias RawValue = UInt32
        public typealias Element = FilterOptions
        public typealias ArrayLiteralElement = FilterOptions
        public let rawValue: UInt32
        @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Filters in linear color (AndroidKit filters the stored sRGB values).
        public static var linearColor: FilterOptions { FilterOptions(rawValue: 1) }
    }

    /// Options for a shadow filter.
    @frozen public struct ShadowOptions: OptionSet, Sendable {
        public typealias RawValue = UInt32
        public typealias Element = ShadowOptions
        public typealias ArrayLiteralElement = ShadowOptions
        public let rawValue: UInt32
        @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Draws the shadow over the content instead of under it.
        public static var shadowAbove: ShadowOptions { ShadowOptions(rawValue: 1) }
        /// Draws only the shadow.
        public static var shadowOnly: ShadowOptions { ShadowOptions(rawValue: 2) }
        /// Casts the shadow from the inverse of the content's alpha (an inner shadow).
        public static var invertsAlpha: ShadowOptions { ShadowOptions(rawValue: 4) }
        /// Shadows each drawing operation on its own (every operation is shadowed on its own here anyway).
        public static var disablesGroup: ShadowOptions { ShadowOptions(rawValue: 8) }
    }

    /// An effect applied to everything drawn after it is added.
    public struct Filter: Sendable {
        enum Kind: Sendable {
            case matrix(ColorMatrix, premultiplied: Bool)
            case luminanceToAlpha
            case alphaThreshold(min: Double, max: Double, color: CGColor)
            case alphaMultiply(CGColor)
            case blur(radius: CGFloat, opaque: Bool)
            case shadow(color: CGColor, radius: CGFloat, offset: CGSize, blendMode: BlendMode, options: ShadowOptions)
            case projection(ProjectionTransform)
        }
        let kind: Kind

        public static func colorMatrix(_ matrix: ColorMatrix) -> Filter { Filter(kind: .matrix(matrix, premultiplied: false)) }

        public static func colorMatrix(_ matrix: ColorMatrix, isPremultiplied: Bool) -> Filter {
            Filter(kind: .matrix(matrix, premultiplied: isPremultiplied))
        }

        /// Adds `amount` to each color component.
        public static func brightness(_ amount: Double) -> Filter {
            Filter(kind: .matrix(.rgb([1, 0, 0, 0, 1, 0, 0, 0, 1], offset: Float(amount)), premultiplied: false))
        }

        /// Scales each color component's distance from mid-gray by `amount`.
        public static func contrast(_ amount: Double) -> Filter {
            let a = Float(amount)
            return Filter(kind: .matrix(.rgb([a, 0, 0, 0, a, 0, 0, 0, a], offset: 0.5 * (1 - a)), premultiplied: false))
        }

        /// Scales saturation by `amount`: 0 is grayscale, 1 unchanged.
        public static func saturation(_ amount: Double) -> Filter {
            let s = Float(amount), lr: Float = 0.2126, lg: Float = 0.7152, lb: Float = 0.0722
            return Filter(kind: .matrix(.rgb([lr + (1 - lr) * s, lg - lg * s, lb - lb * s,
                                              lr - lr * s, lg + (1 - lg) * s, lb - lb * s,
                                              lr - lr * s, lg - lg * s, lb + (1 - lb) * s]), premultiplied: false))
        }

        /// Removes `amount` (0 to 1) of the color.
        public static func grayscale(_ amount: Double) -> Filter { saturation(1 - min(max(amount, 0), 1)) }

        /// Rotates hues by `angle`.
        public static func hueRotation(_ angle: Angle) -> Filter {
            let c = Float(cos(angle.radians)), s = Float(sin(angle.radians))
            return Filter(kind: .matrix(.rgb([
                0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928,
                0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283,
                0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072,
            ]), premultiplied: false))
        }

        /// Inverts `amount` (0 to 1) of each color component.
        public static func colorInvert(_ amount: Double = 1) -> Filter {
            let k = Float(1 - 2 * min(max(amount, 0), 1))
            return Filter(kind: .matrix(.rgb([k, 0, 0, 0, k, 0, 0, 0, k], offset: Float(min(max(amount, 0), 1))),
                                        premultiplied: false))
        }

        /// Multiplies each component by `color`'s.
        public static func colorMultiply(_ color: Color) -> Filter {
            let c = color._rgba
            var matrix = ColorMatrix.rgb([c.0, 0, 0, 0, c.1, 0, 0, 0, c.2])
            matrix.a4 = c.3
            return Filter(kind: .matrix(matrix, premultiplied: false))
        }

        /// Replaces each pixel's color with `color`, with its alpha multiplied by the pixel's.
        public static func alphaMultiply(_ color: Color) -> Filter { Filter(kind: .alphaMultiply(color._cgColor)) }

        /// Turns luminance into alpha, over black.
        public static var luminanceToAlpha: Filter { Filter(kind: .luminanceToAlpha) }

        /// `color` where the alpha is between `min` and `max`, clear elsewhere.
        public static func alphaThreshold(min: Double, max: Double = 1, color: Color = Color.black) -> Filter {
            Filter(kind: .alphaThreshold(min: min, max: max, color: color._cgColor))
        }

        /// Blurs by about `radius` points (three box passes, close to a Gaussian).
        public static func blur(radius: CGFloat, options: BlurOptions = BlurOptions()) -> Filter {
            Filter(kind: .blur(radius: radius, opaque: options.contains(.opaque)))
        }

        /// A shadow of what is drawn.
        public static func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat,
                                  x: CGFloat = 0, y: CGFloat = 0, blendMode: BlendMode = .normal,
                                  options: ShadowOptions = ShadowOptions()) -> Filter {
            Filter(kind: .shadow(color: color._cgColor, radius: radius, offset: CGSize(width: x, height: y),
                                 blendMode: blendMode, options: options))
        }

        /// Transforms what is drawn by `matrix` (its affine part; perspective is dropped).
        public static func projectionTransform(_ matrix: ProjectionTransform) -> Filter { Filter(kind: .projection(matrix)) }
    }
}

extension Color {
    /// The color's sRGB components outside any environment.
    var _rgba: (Float, Float, Float, Float) {
        let c = resolved(in: EnvironmentValues())
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Float(r), Float(g), Float(b), Float(a))
    }

    var _cgColor: CGColor { resolved(in: EnvironmentValues()).cgColor }
}

// MARK: - GraphicsContext

/// The drawing context a `Canvas` renderer gets.
public struct GraphicsContext {
    /// What every copy of a context draws into.
    final class Target {
        let cgContext: CGContext
        /// The Core Graphics transform from the canvas's coordinates to device space.
        let baseCTM: CGAffineTransform
        /// The canvas's bounds, in its coordinates.
        let bounds: CGRect
        let symbols: [AnyHashable: any View]
        var symbolCache: [AnyHashable: ResolvedSymbol] = [:]

        init(cgContext: CGContext, bounds: CGRect, symbols: [AnyHashable: any View] = [:]) {
            self.cgContext = cgContext
            baseCTM = cgContext.ctm
            self.bounds = bounds
            self.symbols = symbols
        }
    }

    struct Clip {
        let path: Path
        let style: FillStyle
        let inverse: Bool
    }

    let target: Target
    var clips: [Clip] = []
    var filters: [Filter] = []
    /// Alpha masks from `clipToLayer`, device-sized.
    var masks: [[Float]] = []

    /// The environment drawing resolves styles, text and images in.
    public var environment: EnvironmentValues
    /// The opacity everything drawn is multiplied by.
    public var opacity: Double = 1
    /// How drawing combines with what is there.
    public var blendMode: BlendMode = .normal
    /// The transform from the context's coordinates to the canvas's.
    public var transform: CGAffineTransform = .identity

    init(cgContext: CGContext, environment: EnvironmentValues, bounds: CGRect = .zero,
         symbols: [AnyHashable: any View] = [:]) {
        let bounds = bounds == .zero
            ? CGRect(x: 0, y: 0, width: CGFloat(cgContext.width), height: CGFloat(cgContext.height)) : bounds
        target = Target(cgContext: cgContext, bounds: bounds, symbols: symbols)
        self.environment = environment
    }

    var cgContext: CGContext { target.cgContext }

    // MARK: Transform

    public mutating func concatenate(_ matrix: CGAffineTransform) { transform = matrix.concatenating(transform) }
    public mutating func translateBy(x: CGFloat, y: CGFloat) { concatenate(CGAffineTransform(translationX: x, y: y)) }
    public mutating func scaleBy(x: CGFloat, y: CGFloat) { concatenate(CGAffineTransform(scaleX: x, y: y)) }
    public mutating func rotate(by angle: Angle) { concatenate(CGAffineTransform(rotationAngle: CGFloat(angle.radians))) }

    // MARK: Clipping

    /// Limits drawing to `path` (or, with `.inverse`, to outside it).
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions()) {
        clips.append(Clip(path: path.applying(transform), style: style, inverse: options.contains(.inverse)))
    }

    /// The bounds of the area drawing is limited to, in the context's coordinates.
    public var clipBoundingRect: CGRect {
        var rect = target.bounds
        for clip in clips where !clip.inverse { rect = rect.intersection(clip.path.boundingRect) }
        if rect.isNull { return .zero }
        return rect.applying(transform.inverted())
    }

    /// Limits drawing to where `content` draws, its alpha scaled by `opacity` (inverted with `.inverse`).
    public mutating func clipToLayer(opacity: Double = 1, options: ClipOptions = ClipOptions(),
                                     content: (inout GraphicsContext) throws -> Void) rethrows {
        let offscreen = makeOffscreen()
        var layer = GraphicsContext(child: self, drawingInto: offscreen)
        try content(&layer)
        let pixels = offscreen.bitmap.pixels
        let inverse = options.contains(.inverse)
        var mask = [Float](repeating: 0, count: pixels.count / 4)
        for i in 0..<mask.count {
            let a = Float(pixels[i * 4 + 3]) / 255 * Float(opacity)
            mask[i] = inverse ? 1 - a : a
        }
        masks.append(mask)
    }

    // MARK: Filters and layers

    /// Applies `filter` to everything drawn from now on.
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = FilterOptions()) { filters.append(filter) }

    /// Draws `content` as one group, then composites it with this context's opacity, blend mode, clips and filters.
    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        let offscreen = makeOffscreen()
        var layer = GraphicsContext(child: self, drawingInto: offscreen)
        try content(&layer)
        composite(offscreen.bitmap.pixels)
    }

    /// A context for a layer: this one's transform and environment, drawing into `cgContext`.
    init(child parent: GraphicsContext, drawingInto cgContext: CGContext) {
        target = Target(cgContext: cgContext, bounds: parent.target.bounds, symbols: parent.target.symbols)
        environment = parent.environment
        transform = parent.transform
    }

    // MARK: Drawing pipeline

    /// A clear device-sized bitmap context with the canvas's coordinates.
    func makeOffscreen() -> CGContext {
        let width = max(cgContext.width, 1), height = max(cgContext.height, 1)
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)!
        // The new context's transform is a flip; make it the main context's base transform.
        context.concatenate(target.baseCTM.concatenating(context.ctm.inverted()))
        return context
    }

    /// Runs `draw` with this context's state, in the context's coordinates.
    func render(_ draw: (CGContext) -> Void) {
        if filters.isEmpty && masks.isEmpty {
            cgContext.saveGState()
            applyClips(to: cgContext)
            cgContext.concatenate(transform)
            cgContext.setAlpha(CGFloat(opacity))
            cgContext.setBlendMode(blendMode.cgBlendMode)
            draw(cgContext)
            cgContext.restoreGState()
            return
        }
        let offscreen = makeOffscreen()
        offscreen.concatenate(transform)
        draw(offscreen)
        composite(offscreen.bitmap.pixels)
    }

    /// Filters, masks and draws device-sized `pixels` with this context's clips, opacity and blend mode.
    func composite(_ pixels: [UInt8]) {
        let width = max(cgContext.width, 1), height = max(cgContext.height, 1)
        var image = _PixelBuffer(width: width, height: height, pixels: pixels)
        for filter in filters.reversed() { image.apply(filter, scale: target.baseCTM.a.magnitude) }
        for mask in masks { image.mask(by: mask) }
        let cgImage = CGImage(bitmap: Bitmap(width: width, height: height, pixels: image.pixels))
        cgContext.saveGState()
        applyClips(to: cgContext)
        // Device space, with y flipped so the image's top row lands at the top.
        cgContext.concatenate(cgContext.ctm.inverted())
        cgContext.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(height)))
        cgContext.setAlpha(CGFloat(opacity))
        cgContext.setBlendMode(blendMode.cgBlendMode)
        cgContext.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        cgContext.restoreGState()
    }

    func applyClips(to context: CGContext) {
        for clip in clips {
            context.beginPath()
            if clip.inverse {
                context.addRect(target.bounds.insetBy(dx: -1e5, dy: -1e5))
                context.addPath(clip.path.cgPath)
                context.clip(using: .evenOdd)
            } else {
                context.addPath(clip.path.cgPath)
                context.clip(using: clip.style.isEOFilled ? .evenOdd : .winding)
            }
        }
    }

    // MARK: Paths

    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        let shading = resolve(shading)
        render { context in
            context.beginPath()
            context.addPath(path.cgPath)
            if case .color(let color) = shading.kind {
                context.setFillColor(color)
                context.fillPath(using: style.isEOFilled ? .evenOdd : .winding)
            } else {
                context.clip(using: style.isEOFilled ? .evenOdd : .winding)
                paint(shading, in: context, bounds: path.boundingRect)
            }
        }
    }

    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) {
        stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth))
    }

    /// Strokes `path`; a gradient or image stroke fills the stroke's outline.
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        let shading = resolve(shading)
        if case .color(let color) = shading.kind {
            render { context in
                context.beginPath()
                context.addPath(path.cgPath)
                context.setStrokeColor(color)
                context.setLineWidth(style.lineWidth)
                context.setLineCap(style.lineCap)
                context.setLineJoin(style.lineJoin)
                context.setMiterLimit(style.miterLimit)
                context.setLineDash(phase: style.dashPhase, lengths: style.dash)
                context.strokePath()
            }
        } else {
            fill(path.strokedPath(style), with: shading)
        }
    }

    /// Paints the clipped area with a resolved, non-color shading.
    private func paint(_ shading: Shading, in context: CGContext, bounds: CGRect) {
        switch shading.kind {
        case .color(let color):
            context.setFillColor(color)
            context.fill(bounds)
        case let .linear(gradient, start, end, _):
            guard let cg = cgGradient(gradient) else { return }
            context.drawLinearGradient(cg, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case let .radial(gradient, startCenter, startRadius, endCenter, endRadius, _):
            guard let cg = cgGradient(gradient) else { return }
            context.drawRadialGradient(cg, startCenter: startCenter, startRadius: startRadius, endCenter: endCenter,
                                       endRadius: endRadius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case let .conic(gradient, center, angle, _):
            paintConic(gradient, center: center, angle: angle, bounds: bounds, in: context)
        case let .tiled(image, origin, sourceRect, scale):
            guard let cgImage = image.uiImage(in: environment)?.cgImage else { return }
            let w = CGFloat(cgImage.width), h = CGFloat(cgImage.height)
            let crop = CGRect(x: sourceRect.minX * w, y: sourceRect.minY * h, width: sourceRect.width * w, height: sourceRect.height * h)
            let tile = (crop.integral == CGRect(x: 0, y: 0, width: w, height: h) ? cgImage : cgImage.cropping(to: crop)) ?? cgImage
            let size = CGSize(width: CGFloat(tile.width) * scale, height: CGFloat(tile.height) * scale)
            guard size.width > 0, size.height > 0 else { return }
            var y = origin.y - ((origin.y - bounds.minY) / size.height).rounded(.up) * size.height
            while y < bounds.maxY {
                var x = origin.x - ((origin.x - bounds.minX) / size.width).rounded(.up) * size.width
                while x < bounds.maxX {
                    drawUpright(tile, in: CGRect(origin: CGPoint(x: x, y: y), size: size), context: context)
                    x += size.width
                }
                y += size.height
            }
        case .backdrop:
            break
        }
    }

    /// Wedges around `center`, each in the gradient's color at its angle.
    private func paintConic(_ gradient: Gradient, center: CGPoint, angle: Angle, bounds: CGRect, in context: CGContext) {
        let (colors, locations) = gradient.resolved(in: environment)
        guard !colors.isEmpty else { return }
        let corners = [bounds.origin, CGPoint(x: bounds.maxX, y: bounds.minY), CGPoint(x: bounds.minX, y: bounds.maxY),
                       CGPoint(x: bounds.maxX, y: bounds.maxY)]
        let radius = corners.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 0
        let steps = 180
        for step in 0..<steps {
            let t0 = CGFloat(step) / CGFloat(steps), t1 = CGFloat(step + 1) / CGFloat(steps)
            let a0 = angle.radians + Double(t0) * 2 * .pi, a1 = angle.radians + Double(t1) * 2 * .pi + 0.002
            context.beginPath()
            context.move(to: center)
            context.addLine(to: CGPoint(x: center.x + radius * cos(a0), y: center.y + radius * sin(a0)))
            context.addLine(to: CGPoint(x: center.x + radius * cos(a1), y: center.y + radius * sin(a1)))
            context.closePath()
            context.setFillColor(Self.color(at: (t0 + t1) / 2, colors: colors, locations: locations).cgColor)
            context.fillPath()
        }
    }

    static func color(at t: CGFloat, colors: [UIColor], locations: [CGFloat]) -> UIColor {
        guard colors.count > 1 else { return colors.first ?? .clear }
        let stops = locations.count == colors.count ? locations : colors.indices.map { CGFloat($0) / CGFloat(colors.count - 1) }
        if t <= stops[0] { return colors[0] }
        for i in 1..<stops.count where t <= stops[i] {
            let span = stops[i] - stops[i - 1]
            let f = span > 0 ? (t - stops[i - 1]) / span : 1
            var r0: CGFloat = 0, g0: CGFloat = 0, b0: CGFloat = 0, a0: CGFloat = 0
            var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
            colors[i - 1].getRed(&r0, green: &g0, blue: &b0, alpha: &a0)
            colors[i].getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            return UIColor(red: r0 + (r1 - r0) * f, green: g0 + (g1 - g0) * f, blue: b0 + (b1 - b0) * f, alpha: a0 + (a1 - a0) * f)
        }
        return colors[colors.count - 1]
    }

    private func cgGradient(_ gradient: Gradient) -> CGGradient? {
        let (colors, locations) = gradient.resolved(in: environment)
        let cgColors = colors.map(\.cgColor)
        return locations.withUnsafeBufferPointer { buffer in
            CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors as CFArray, locations: buffer.baseAddress)
        }
    }

    /// Draws `image` with its top row at `rect`'s top, in the canvas's y-down coordinates.
    private func drawUpright(_ image: CGImage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: rect.minY + rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: rect)
        context.restoreGState()
    }

    /// Runs `body` with the Core Graphics context, set up with this context's transform, clips, opacity and blend
    /// mode (filters and layer masks don't apply to it).
    public func withCGContext(content body: (CGContext) throws -> Void) rethrows {
        cgContext.saveGState()
        defer { cgContext.restoreGState() }
        applyClips(to: cgContext)
        cgContext.concatenate(transform)
        cgContext.setAlpha(CGFloat(opacity))
        cgContext.setBlendMode(blendMode.cgBlendMode)
        try body(cgContext)
    }
}

// MARK: - Shading

extension GraphicsContext {
    /// What fills or strokes a path: a color, a gradient, an image, or the content behind.
    public struct Shading: @unchecked Sendable {
        enum Kind {
            case color(CGColor)
            case linear(Gradient, start: CGPoint, end: CGPoint, options: GradientOptions)
            case radial(Gradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat,
                        options: GradientOptions)
            case conic(Gradient, center: CGPoint, angle: Angle, options: GradientOptions)
            case tiled(Image, origin: CGPoint, sourceRect: CGRect, scale: CGFloat)
            case backdrop
        }
        let kind: Kind
        /// A style resolved when drawing, in the context's environment.
        let style: (any ShapeStyle)?
        /// Shadings to pick from by index (symbol layers use them; paths take the first).
        let palette: [Shading]

        init(kind: Kind) {
            self.kind = kind
            style = nil
            palette = []
        }

        init(style: any ShapeStyle) {
            kind = .color(UIColor.label.cgColor)
            self.style = style
            palette = []
        }

        init(palette: [Shading]) {
            kind = palette.first?.kind ?? .color(UIColor.label.cgColor)
            style = palette.first?.style
            self.palette = palette
        }

        public static func color(_ color: Color) -> Shading { Shading(style: color) }

        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double,
                                 opacity: Double = 1) -> Shading {
            Shading(style: Color(colorSpace, red: red, green: green, blue: blue, opacity: opacity))
        }

        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) -> Shading {
            Shading(style: Color(colorSpace, white: white, opacity: opacity))
        }

        /// The environment's foreground style.
        public static var foreground: Shading { Shading(style: ForegroundStyle()) }

        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(style: style) }

        /// Shadings for the layers of a multi-layer drawing; a path takes the first.
        public static func palette(_ array: [Shading]) -> Shading { Shading(palette: array) }

        /// What is already drawn behind; filling with it leaves the content as it is.
        public static var backdrop: Shading { Shading(kind: .backdrop) }

        /// A gradient along the line from `startPoint` to `endPoint`, in the context's coordinates.
        public static func linearGradient(_ gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .linear(gradient, start: startPoint, end: endPoint, options: options))
        }

        public static func linearGradient(_ gradient: AnyGradient, startPoint: CGPoint, endPoint: CGPoint,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            linearGradient(gradient.gradient, startPoint: startPoint, endPoint: endPoint, options: options)
        }

        /// A gradient in circles around `center`, from `startRadius` out to `endRadius`.
        public static func radialGradient(_ gradient: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            radialGradient(gradient, startCenter: center, startRadius: startRadius, endCenter: center, endRadius: endRadius,
                           options: options)
        }

        public static func radialGradient(_ gradient: Gradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint,
                                          endRadius: CGFloat, options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .radial(gradient, startCenter: startCenter, startRadius: startRadius, endCenter: endCenter,
                                  endRadius: endRadius, options: options))
        }

        public static func radialGradient(_ gradient: AnyGradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            radialGradient(gradient.gradient, center: center, startRadius: startRadius, endRadius: endRadius, options: options)
        }

        public static func radialGradient(_ gradient: AnyGradient, startCenter: CGPoint, startRadius: CGFloat,
                                          endCenter: CGPoint, endRadius: CGFloat,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            radialGradient(gradient.gradient, startCenter: startCenter, startRadius: startRadius, endCenter: endCenter,
                           endRadius: endRadius, options: options)
        }

        /// A gradient swept around `center`, starting at `angle`.
        public static func conicGradient(_ gradient: Gradient, center: CGPoint, angle: Angle = Angle(),
                                         options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .conic(gradient, center: center, angle: angle, options: options))
        }

        public static func conicGradient(_ gradient: AnyGradient, center: CGPoint, angle: Angle = Angle(),
                                         options: GradientOptions = GradientOptions()) -> Shading {
            conicGradient(gradient.gradient, center: center, angle: angle, options: options)
        }

        /// `image` repeated from `origin`: `sourceRect` (in unit coordinates) of it, at `scale`.
        public static func tiledImage(_ image: Image, origin: CGPoint = .zero,
                                      sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
                                      scale: CGFloat = 1) -> Shading {
            Shading(kind: .tiled(image, origin: origin, sourceRect: sourceRect, scale: scale))
        }
    }

    /// How a gradient continues past its ends. AndroidKit extends the end colors whatever the options.
    @frozen public struct GradientOptions: OptionSet, Sendable {
        public typealias RawValue = UInt32
        public typealias Element = GradientOptions
        public typealias ArrayLiteralElement = GradientOptions
        public let rawValue: UInt32
        @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static var `repeat`: GradientOptions { GradientOptions(rawValue: 1) }
        public static var mirror: GradientOptions { GradientOptions(rawValue: 2) }
        public static var linearColor: GradientOptions { GradientOptions(rawValue: 4) }
    }

    /// `shading` with any style resolved in this context's environment.
    public func resolve(_ shading: Shading) -> Shading {
        guard let style = shading.style else { return shading }
        switch style._resolve(in: environment) {
        case .color(let color):
            return Shading(kind: .color(color.cgColor))
        case let .gradient(colors, locations, start, end, kind):
            let stops = colors.enumerated().map { index, color in
                Gradient.Stop(color: Color(uiColor: color),
                              location: locations?[index] ?? (colors.count > 1 ? CGFloat(index) / CGFloat(colors.count - 1) : 0))
            }
            let gradient = Gradient(stops: stops)
            let rect = target.bounds.applying(transform.inverted())
            func point(_ unit: UnitPoint) -> CGPoint {
                CGPoint(x: rect.minX + unit.x * rect.width, y: rect.minY + unit.y * rect.height)
            }
            switch kind {
            case .linear: return Shading(kind: .linear(gradient, start: point(start), end: point(end), options: []))
            case .radial:
                return Shading(kind: .radial(gradient, startCenter: point(start), startRadius: 0, endCenter: point(start),
                                             endRadius: max(rect.width, rect.height) / 2, options: []))
            case .angular: return Shading(kind: .conic(gradient, center: point(start), angle: .zero, options: []))
            }
        }
    }
}

// MARK: - Images, text and symbols

extension GraphicsContext {
    /// An image ready to draw, in this context's environment.
    public struct ResolvedImage {
        let cgImage: CGImage?
        let isTemplate: Bool
        /// The image's size in points.
        public var size: CGSize
        /// The distance from the image's top to its baseline.
        public let baseline: CGFloat
        /// The shading a template image is drawn with (`nil` draws its own colors).
        public var shading: Shading?
    }

    /// Text ready to draw, in this context's environment.
    public struct ResolvedText {
        let attributed: NSAttributedString
        /// The ranges whose color the text doesn't set itself: the shading fills only these.
        var uncolored: [NSRange] = []
        /// The shading the text is drawn with.
        public var shading: Shading

        /// The size the text takes within `size`.
        public func measure(in size: CGSize) -> CGSize {
            let rect = attributed.boundingRect(with: size, options: [.usesLineFragmentOrigin], context: nil)
            return CGSize(width: rect.width.rounded(.up), height: rect.height.rounded(.up))
        }

        /// The first line's baseline, from the top.
        public func firstBaseline(in size: CGSize) -> CGFloat {
            let font = (attributed.length > 0 ? attributed.attribute(.font, at: 0, effectiveRange: nil) as? UIFont : nil)
                ?? UIFont.preferredFont(forTextStyle: .body)
            return font.ascender
        }

        /// The last line's baseline, from the top.
        public func lastBaseline(in size: CGSize) -> CGFloat {
            let font = (attributed.length > 0 ? attributed.attribute(.font, at: attributed.length - 1, effectiveRange: nil) as? UIFont : nil)
                ?? UIFont.preferredFont(forTextStyle: .body)
            return measure(in: size).height + font.descender
        }
    }

    /// A view from the canvas's symbols, drawn to an image.
    public struct ResolvedSymbol {
        let image: CGImage?
        /// The symbol's size in points.
        public var size: CGSize { _size }
        let _size: CGSize
    }

    public func resolve(_ image: Image) -> ResolvedImage {
        let uiImage = image.uiImage(in: environment)
        let size = uiImage?.size ?? .zero
        let isTemplate = uiImage?.renderingMode == .alwaysTemplate || image.isSymbol
        return ResolvedImage(cgImage: uiImage?.cgImage, isTemplate: isTemplate, size: size, baseline: size.height,
                             shading: isTemplate ? .foreground : nil)
    }

    public func resolve(_ text: Text) -> ResolvedText {
        // Laid out again with a marker for the default color, to find the runs without a color of their own.
        let marker = UIColor(red: 0, green: 0, blue: 0, alpha: 1)
        let markedString = text.attributedString(in: environment, base: TextStyle(font: environment.font ?? .body, color: marker))
        var uncolored: [NSRange] = []
        markedString.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: markedString.length)) { value, range, _ in
            if let value, (value as AnyObject) === marker { uncolored.append(range) }
        }
        return ResolvedText(attributed: text.attributedString(in: environment), uncolored: uncolored, shading: .foreground)
    }

    /// The canvas's symbol view tagged `id`, drawn to an image.
    public func resolveSymbol<ID: Hashable>(id: ID) -> ResolvedSymbol? {
        let key = AnyHashable(id)
        if let cached = target.symbolCache[key] { return cached }
        guard let view = target.symbols[key] else { return nil }
        let environment = environment
        let symbol: ResolvedSymbol = MainActor.assumeIsolated {
            let renderer = ImageRenderer(content: AnyView(any: view).environment(\.self, environment))
            renderer.scale = max(target.baseCTM.a.magnitude, 1)
            let image = renderer.cgImage
            let scale = renderer.scale
            let size = image.map { CGSize(width: CGFloat($0.width) / scale, height: CGFloat($0.height) / scale) } ?? .zero
            return ResolvedSymbol(image: image, _size: size)
        }
        target.symbolCache[key] = symbol
        return symbol
    }

    public func draw(_ image: ResolvedImage, in rect: CGRect, style: FillStyle = FillStyle()) {
        guard let cgImage = image.cgImage else { return }
        let tinted: CGImage
        if image.isTemplate, let shading = image.shading, case .color(let color) = resolve(shading).kind {
            tinted = Self.tint(cgImage, with: color) ?? cgImage
        } else {
            tinted = cgImage
        }
        render { context in drawUpright(tinted, in: rect, context: context) }
    }

    public func draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) {
        draw(resolve(image), in: rect, style: style)
    }

    public func draw(_ image: ResolvedImage, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(image, in: Self.rect(of: image.size, at: point, anchor: anchor))
    }

    public func draw(_ image: Image, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(resolve(image), at: point, anchor: anchor)
    }

    public func draw(_ text: ResolvedText, in rect: CGRect) {
        let attributed = NSMutableAttributedString(attributedString: text.attributed)
        if case .color(let color) = resolve(text.shading).kind {
            for range in text.uncolored where NSMaxRange(range) <= attributed.length {
                attributed.addAttribute(.foregroundColor, value: UIColor(cgColor: color), range: range)
            }
        }
        render { context in
            UIGraphicsPushContext(context)
            attributed.draw(in: rect)
            UIGraphicsPopContext()
        }
    }

    public func draw(_ text: Text, in rect: CGRect) { draw(resolve(text), in: rect) }

    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        let size = text.measure(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        draw(text, in: Self.rect(of: size, at: point, anchor: anchor))
    }

    public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(resolve(text), at: point, anchor: anchor)
    }

    public func draw(_ symbol: ResolvedSymbol, in rect: CGRect) {
        guard let image = symbol.image else { return }
        render { context in drawUpright(image, in: rect, context: context) }
    }

    public func draw(_ symbol: ResolvedSymbol, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(symbol, in: Self.rect(of: symbol.size, at: point, anchor: anchor))
    }

    static func rect(of size: CGSize, at point: CGPoint, anchor: UnitPoint) -> CGRect {
        CGRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height)
    }

    /// `image` in `color`, keeping its alpha.
    static func tint(_ image: CGImage, with color: CGColor) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let c = color.components ?? [0, 0, 0, 1]
        let rgb: (CGFloat, CGFloat, CGFloat) = c.count >= 3 ? (c[0], c[1], c[2]) : (c[0], c[0], c[0])
        let alpha = c.last ?? 1
        var pixels = context.bitmap.pixels
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = CGFloat(pixels[i + 3]) / 255 * alpha
            pixels[i] = UInt8(min(255, rgb.0 * a * 255 + 0.5))
            pixels[i + 1] = UInt8(min(255, rgb.1 * a * 255 + 0.5))
            pixels[i + 2] = UInt8(min(255, rgb.2 * a * 255 + 0.5))
            pixels[i + 3] = UInt8(min(255, a * 255 + 0.5))
        }
        return CGImage(bitmap: Bitmap(width: width, height: height, pixels: pixels))
    }
}

// MARK: - Pixel filters

/// Device-sized premultiplied RGBA pixels that filters run on.
struct _PixelBuffer {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    @inline(__always) func straight(_ i: Int) -> (Float, Float, Float, Float) {
        let a = Float(pixels[i + 3]) / 255
        guard a > 0 else { return (0, 0, 0, 0) }
        return (Float(pixels[i]) / 255 / a, Float(pixels[i + 1]) / 255 / a, Float(pixels[i + 2]) / 255 / a, a)
    }

    @inline(__always) mutating func store(straight c: (Float, Float, Float, Float), at i: Int) {
        let a = min(max(c.3, 0), 1)
        pixels[i] = UInt8(min(max(c.0, 0), 1) * a * 255 + 0.5)
        pixels[i + 1] = UInt8(min(max(c.1, 0), 1) * a * 255 + 0.5)
        pixels[i + 2] = UInt8(min(max(c.2, 0), 1) * a * 255 + 0.5)
        pixels[i + 3] = UInt8(a * 255 + 0.5)
    }

    mutating func mask(by mask: [Float]) {
        for p in 0..<min(mask.count, pixels.count / 4) {
            let m = min(max(mask[p], 0), 1)
            for k in 0..<4 { pixels[p * 4 + k] = UInt8(Float(pixels[p * 4 + k]) * m + 0.5) }
        }
    }

    /// Runs `filter`; `scale` is device pixels per point, for radii and offsets.
    mutating func apply(_ filter: GraphicsContext.Filter, scale: CGFloat) {
        switch filter.kind {
        case let .matrix(matrix, premultiplied):
            for i in stride(from: 0, to: pixels.count, by: 4) {
                if premultiplied {
                    let c = (Float(pixels[i]) / 255, Float(pixels[i + 1]) / 255, Float(pixels[i + 2]) / 255, Float(pixels[i + 3]) / 255)
                    let o = matrix.apply(c)
                    let a = min(max(o.3, 0), 1)
                    pixels[i] = UInt8(min(max(o.0, 0), a) * 255 + 0.5)
                    pixels[i + 1] = UInt8(min(max(o.1, 0), a) * 255 + 0.5)
                    pixels[i + 2] = UInt8(min(max(o.2, 0), a) * 255 + 0.5)
                    pixels[i + 3] = UInt8(a * 255 + 0.5)
                } else {
                    let c = straight(i)
                    guard c.3 > 0 || matrix.a5 > 0 else { continue }
                    store(straight: matrix.apply(c), at: i)
                }
            }
        case .luminanceToAlpha:
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let c = straight(i)
                let luminance = (0.2126 * c.0 + 0.7152 * c.1 + 0.0722 * c.2) * c.3
                store(straight: (0, 0, 0, luminance), at: i)
            }
        case let .alphaThreshold(minimum, maximum, color):
            let c = Self.components(color)
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let a = Double(pixels[i + 3]) / 255
                store(straight: a >= minimum && a <= maximum ? c : (0, 0, 0, 0), at: i)
            }
        case let .alphaMultiply(color):
            let c = Self.components(color)
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let a = Float(pixels[i + 3]) / 255
                store(straight: (c.0, c.1, c.2, c.3 * a), at: i)
            }
        case let .blur(radius, opaque):
            blur(radius: Int((radius * scale).rounded()))
            if opaque { for i in stride(from: 3, to: pixels.count, by: 4) { pixels[i] = 255 } }
        case let .shadow(color, radius, offset, _, options):
            shadow(color: color, radius: Int((radius * scale).rounded()),
                   dx: Int((offset.width * scale).rounded()), dy: Int((offset.height * scale).rounded()), options: options)
        case .projection(let matrix):
            project(matrix.affine, scale: scale)
        }
    }

    static func components(_ color: CGColor) -> (Float, Float, Float, Float) {
        let c = color.components ?? [0, 0, 0, 1]
        if c.count >= 4 { return (Float(c[0]), Float(c[1]), Float(c[2]), Float(c[3])) }
        if c.count == 2 { return (Float(c[0]), Float(c[0]), Float(c[0]), Float(c[1])) }
        return (0, 0, 0, 1)
    }

    /// Three box blurs of `radius` pixels, horizontally then vertically.
    mutating func blur(radius: Int) {
        guard radius > 0, width > 0, height > 0 else { return }
        let r = max(1, radius / 2)
        var channel = [Float](repeating: 0, count: width * height)
        for k in 0..<4 {
            for p in 0..<channel.count { channel[p] = Float(pixels[p * 4 + k]) }
            for _ in 0..<3 {
                Self.boxBlur(&channel, width: width, height: height, radius: r, horizontal: true)
                Self.boxBlur(&channel, width: width, height: height, radius: r, horizontal: false)
            }
            for p in 0..<channel.count { pixels[p * 4 + k] = UInt8(min(max(channel[p], 0), 255) + 0.5) }
        }
    }

    static func boxBlur(_ data: inout [Float], width: Int, height: Int, radius: Int, horizontal: Bool) {
        let lines = horizontal ? height : width, length = horizontal ? width : height
        var line = [Float](repeating: 0, count: length)
        let span = Float(2 * radius + 1)
        for l in 0..<lines {
            func index(_ i: Int) -> Int { horizontal ? l * width + i : i * width + l }
            for i in 0..<length { line[i] = data[index(i)] }
            var sum: Float = 0
            for i in -radius...radius { sum += line[min(max(i, 0), length - 1)] }
            for i in 0..<length {
                data[index(i)] = sum / span
                sum += line[min(i + radius + 1, length - 1)] - line[max(i - radius, 0)]
            }
        }
    }

    /// Composites a blurred, tinted, offset copy of the alpha under (or over) the content.
    mutating func shadow(color: CGColor, radius: Int, dx: Int, dy: Int, options: GraphicsContext.ShadowOptions) {
        let c = Self.components(color)
        let invert = options.contains(.invertsAlpha)
        var shadow = _PixelBuffer(width: width, height: height, pixels: [UInt8](repeating: 0, count: pixels.count))
        for y in 0..<height {
            for x in 0..<width {
                let sx = x - dx, sy = y - dy
                var a: Float = 0
                if sx >= 0, sx < width, sy >= 0, sy < height { a = Float(pixels[(sy * width + sx) * 4 + 3]) / 255 }
                if invert { a = 1 - a }
                shadow.store(straight: (c.0, c.1, c.2, c.3 * a), at: (y * width + x) * 4)
            }
        }
        shadow.blur(radius: radius)
        if invert {
            // An inner shadow shows only inside the content.
            var mask = [Float](repeating: 0, count: width * height)
            for p in 0..<mask.count { mask[p] = Float(pixels[p * 4 + 3]) / 255 }
            shadow.mask(by: mask)
        }
        if options.contains(.shadowOnly) {
            pixels = shadow.pixels
            return
        }
        let above = options.contains(.shadowAbove) || invert
        // One copy of the content to read from: taking `pixels` inside the loop would copy the whole buffer for
        // every pixel written.
        let content = pixels
        let (top, bottom) = above ? (shadow.pixels, content) : (content, shadow.pixels)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let ta = Float(top[i + 3]) / 255
            for k in 0..<4 {
                pixels[i + k] = UInt8(min(255, Float(top[i + k]) + Float(bottom[i + k]) * (1 - ta) + 0.5))
            }
        }
    }

    /// Resamples through `transform` (in points; `scale` pixels per point).
    mutating func project(_ transform: CGAffineTransform, scale: CGFloat) {
        let toDevice = CGAffineTransform(scaleX: 1 / scale, y: 1 / scale).concatenating(transform)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
        let inverse = toDevice.inverted()
        let source = pixels
        for y in 0..<height {
            for x in 0..<width {
                let p = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5).applying(inverse)
                let sx = Int(p.x.rounded(.down)), sy = Int(p.y.rounded(.down))
                let i = (y * width + x) * 4
                if sx >= 0, sx < width, sy >= 0, sy < height {
                    let j = (sy * width + sx) * 4
                    for k in 0..<4 { pixels[i + k] = source[j + k] }
                } else {
                    for k in 0..<4 { pixels[i + k] = 0 }
                }
            }
        }
    }
}

// MARK: - Canvas

/// A view you draw in with a graphics context, optionally with views (tagged in `symbols`) to draw as images.
nonisolated public struct Canvas<Symbols: View>: View {
    public var symbols: Symbols
    public var renderer: (inout GraphicsContext, CGSize) -> Void
    public var colorMode: ColorRenderingMode
    public var isOpaque: Bool
    /// Whether to draw off the main thread on iOS; AndroidKit draws when the view draws.
    public var rendersAsynchronously: Bool

    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                renderer: @escaping (inout GraphicsContext, CGSize) -> Void, @ViewBuilder symbols: () -> Symbols) {
        self.symbols = symbols()
        self.renderer = renderer
        self.colorMode = colorMode
        isOpaque = opaque
        self.rendersAsynchronously = rendersAsynchronously
    }

    @MainActor public var body: some View {
        _CanvasBody(renderer: renderer, symbols: Self.taggedSymbols(symbols), opaque: isOpaque)
    }

    @MainActor static func taggedSymbols(_ symbols: Symbols) -> [AnyHashable: any View] {
        var result: [AnyHashable: any View] = [:]
        for view in ViewInspection.flatten(symbols) {
            var current: any View = view
            while let modified = current as? any _AnyModifiedContent {
                if let layout = modified._anyModifier as? _LayoutValueModifier, layout.key == ObjectIdentifier(_TagKey.self),
                   let tag = (layout.value as? AnyHashable?) ?? nil {
                    result[tag] = view
                    break
                }
                guard let content = modified._anyContent as? any View else { break }
                current = content
            }
        }
        return result
    }
}

extension Canvas where Symbols == EmptyView {
    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        self.init(opaque: opaque, colorMode: colorMode, rendersAsynchronously: rendersAsynchronously, renderer: renderer) {
            EmptyView()
        }
    }
}

struct _CanvasBody: View {
    let renderer: (inout GraphicsContext, CGSize) -> Void
    let symbols: [AnyHashable: any View]
    let opaque: Bool
    @Environment(\.self) private var environment

    var body: some View {
        _CanvasRepresentable(renderer: renderer, environment: environment, symbols: symbols, opaque: opaque)
    }
}

@MainActor final class _CanvasView: UIView {
    var renderer: ((inout GraphicsContext, CGSize) -> Void)?
    var environment = EnvironmentValues()
    var symbols: [AnyHashable: any View] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = nil
        isOpaque = false
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func draw(_ rect: CGRect) {
        guard let renderer, let cgContext = UIGraphicsGetCurrentContext() else { return }
        var context = GraphicsContext(cgContext: cgContext, environment: environment, bounds: bounds, symbols: symbols)
        renderer(&context, bounds.size)
    }
}

struct _CanvasRepresentable: UIViewRepresentable {
    let renderer: (inout GraphicsContext, CGSize) -> Void
    let environment: EnvironmentValues
    let symbols: [AnyHashable: any View]
    let opaque: Bool

    func makeUIView(context: Context) -> _CanvasView { _CanvasView() }

    func updateUIView(_ view: _CanvasView, context: Context) {
        view.renderer = renderer
        view.environment = environment
        view.symbols = symbols
        view.isOpaque = opaque
        view.setNeedsDisplay()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: _CanvasView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}
