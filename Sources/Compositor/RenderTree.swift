import Rasterizer

/// A layer's pixels, uploaded once per `(id, version)`.
public struct Texture: Sendable {
    /// Stable for the life of the source (a `CGImage` or a layer's backing store).
    public var id: UInt64
    /// Changes whenever the pixels do.
    public var version: Int
    public var bitmap: Bitmap
    public var nearest: Bool

    public init(id: UInt64, version: Int, bitmap: Bitmap, nearest: Bool = false) {
        self.id = id
        self.version = version
        self.bitmap = bitmap
        self.nearest = nearest
    }
}

/// An immutable snapshot of one `CALayer`, made once per frame. Lengths are in points.
public struct RenderNode: Sendable {
    public struct Contents: Sendable {
        public var texture: Texture
        /// Where the contents go, in the layer's coordinates (`x, y, width, height`), after gravity.
        public var frame: SIMD4<Float>
        /// The part of the texture to show, in unit coordinates (`u0, v0, u1, v1`).
        public var uv: SIMD4<Float>
        /// Rounded like the background even when the layer doesn't mask to its bounds (a gradient's).
        public var rounded = false

        public init(texture: Texture, frame: SIMD4<Float>, uv: SIMD4<Float> = SIMD4(0, 0, 1, 1)) {
            self.texture = texture
            self.frame = frame
            self.uv = uv
        }
    }

    public struct Shadow: Sendable {
        public var color: Color
        public var radius: Float
        public var offset: SIMD2<Float>
        /// The shadow's shape in the layer's coordinates: `shadowPath`'s bounds, or the bounds.
        public var rect: SIMD4<Float>
        public var cornerRadius: Float
        /// Drawn only outside the shape itself (`rect` before the offset), so a translucent layer doesn't show
        /// its own shadow through it.
        public var excludesShape: Bool

        public init(color: Color, radius: Float, offset: SIMD2<Float>, rect: SIMD4<Float>, cornerRadius: Float,
                    excludesShape: Bool = false) {
            self.color = color
            self.radius = radius
            self.offset = offset
            self.rect = rect
            self.cornerRadius = cornerRadius
            self.excludesShape = excludesShape
        }
    }

    /// Blurs what's already drawn behind the node's bounds (rounded and clipped like its background) before
    /// the node draws: `UIVisualEffectView`'s material.
    public struct Backdrop: Sendable {
        /// Blur radius in points (the Gaussian's standard deviation is half of it).
        public var radius: Float
        /// 1 keeps the colors, 0 makes them gray, above 1 makes them more vivid.
        public var saturation: Float

        public init(radius: Float, saturation: Float = 1) {
            self.radius = radius
            self.saturation = saturation
        }
    }

    /// Maps the layer's coordinates (its bounds, origin included) to its parent's.
    public var transform: Matrix4 = .identity
    /// `bounds` as `x, y, width, height`.
    public var bounds: SIMD4<Float> = .zero
    public var opacity: Float = 1
    /// Premultiplied.
    public var backgroundColor: Color?
    public var cornerRadius: Float = 0
    /// Which corners are rounded: bit 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right (`CACornerMask`).
    public var maskedCorners: UInt8 = 0xF
    /// Per-corner radii in draw order (top-left, top-right, bottom-right, bottom-left), when they differ;
    /// they replace `cornerRadius` and `maskedCorners`.
    public var cornerRadii: SIMD4<Float>?
    public var borderWidth: Float = 0
    public var borderColor: Color = .black
    public var masksToBounds = false
    public var shadow: Shadow?
    public var backdrop: Backdrop?
    /// Multiplies the colors of the node and everything under it, as straight `r, g, b, a`
    /// (`CAReplicatorLayer`'s instance colors).
    public var colorMultiplier: SIMD4<Float>?
    /// Filters on everything the node draws (its background, contents, sublayers and border), flattened first
    /// into an image of its own, in order. The node's opacity applies after them.
    public var filters: [LayerFilter] = []
    /// Draws the node and its sublayers into an image of their own before its opacity applies, so overlapping
    /// sublayers don't show through each other (SwiftUI's `compositingGroup` and `drawingGroup`).
    public var isolatesGroup = false
    public var contents: Contents?
    public var children: [RenderNode] = []

    public init() {}

    /// Per-corner radii in draw order (top-left, top-right, bottom-right, bottom-left).
    public var radii: SIMD4<Float> {
        if let cornerRadii { return cornerRadii }
        let r = cornerRadius
        return SIMD4(maskedCorners & 1 != 0 ? r : 0, maskedCorners & 2 != 0 ? r : 0,
                     maskedCorners & 8 != 0 ? r : 0, maskedCorners & 4 != 0 ? r : 0)
    }
}

/// A color matrix on straight (unpremultiplied) `r, g, b, a` in 0…1: each output component is its row's dot
/// product with the color plus its offset, clamped to 0…1.
public struct ColorMatrix: Equatable, Sendable {
    public var r: SIMD4<Float>
    public var g: SIMD4<Float>
    public var b: SIMD4<Float>
    public var a: SIMD4<Float>
    public var offset: SIMD4<Float>

    public init(r: SIMD4<Float> = SIMD4(1, 0, 0, 0), g: SIMD4<Float> = SIMD4(0, 1, 0, 0), b: SIMD4<Float> = SIMD4(0, 0, 1, 0),
                a: SIMD4<Float> = SIMD4(0, 0, 0, 1), offset: SIMD4<Float> = .zero) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
        self.offset = offset
    }

    public static let identity = ColorMatrix()

    /// Whether the matrix changes no 8-bit color: every entry within a millionth of the identity's.
    public var isNearlyIdentity: Bool {
        let e: Float = 1e-6
        func near(_ u: SIMD4<Float>, _ v: SIMD4<Float>) -> Bool { ((u - v) * (u - v)).max() <= e * e }
        let i = ColorMatrix.identity
        return near(r, i.r) && near(g, i.g) && near(b, i.b) && near(a, i.a) && near(offset, i.offset)
    }

    /// The matrix applied to a straight color, clamped.
    @inline(__always)
    public func apply(_ c: SIMD4<Float>) -> SIMD4<Float> {
        var out = SIMD4((r * c).sum(), (g * c).sum(), (b * c).sum(), (a * c).sum()) + offset
        out = out.replacing(with: 0, where: out .< 0)
        return out.replacing(with: 1, where: out .> 1)
    }

    /// The matrix applied to a premultiplied color: unpremultiplied, mapped, clamped and premultiplied again. A
    /// clear color counts as clear black.
    @inline(__always)
    public func applyPremultiplied(_ c: SIMD4<Float>) -> SIMD4<Float> {
        let straight = c.w > 0 ? SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, c.w) : .zero
        var out = apply(straight)
        out = SIMD4(out.x * out.w, out.y * out.w, out.z * out.w, out.w)
        return out
    }
}

/// A filter on a node's flattened drawing (`RenderNode.filters`).
public enum LayerFilter: Equatable, Sendable {
    /// Maps each pixel's color.
    case colorMatrix(ColorMatrix)
    /// A Gaussian blur whose standard deviation is `radius` points. An opaque blur stays inside the node's bounds,
    /// repeats the edge pixels past them, and comes out opaque.
    case blur(radius: Float, opaque: Bool)
}
