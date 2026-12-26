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
