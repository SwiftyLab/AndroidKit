import Rasterizer

/// A device-space clip: a rounded rectangle (`minX, minY, maxX, maxY` in pixels), each corner with its own
/// radius.
public struct Clip: Equatable, Sendable {
    public var rect: SIMD4<Float>
    /// The corners' radii in pixels, in draw order: top-left, top-right, bottom-right, bottom-left.
    public var radii: SIMD4<Float>

    public init(rect: SIMD4<Float>, radius: Float = 0) {
        self.rect = rect
        self.radii = SIMD4(repeating: radius)
    }

    public init(rect: SIMD4<Float>, radii: SIMD4<Float>) {
        self.rect = rect
        self.radii = radii
    }

    /// The largest corner radius.
    public var radius: Float { radii.max() }

    /// The two clips' overlap. It's one rounded rectangle again: each corner of the overlap keeps the rounding
    /// of a clip whose rounded corner it's in, so a sublayer that clips itself at its parent's edge (a photo at
    /// the top of a card with rounded top corners) keeps the parent's corners, and its other corners stay square.
    public func intersected(_ other: Clip) -> Clip {
        let r = SIMD4(max(rect.x, other.rect.x), max(rect.y, other.rect.y), min(rect.z, other.rect.z), min(rect.w, other.rect.w))
        var radii = SIMD4<Float>.zero
        for corner in 0..<4 { radii[corner] = max(cornerRadius(corner, of: r), other.cornerRadius(corner, of: r)) }
        return Clip(rect: r, radii: radii)
    }

    /// The radius corner `corner` (draw order) of `r`, inside this clip, needs to stay inside its rounding:
    /// this clip's radius there, less how far the corner is in from this clip's corner.
    private func cornerRadius(_ corner: Int, of r: SIMD4<Float>) -> Float {
        let radius = radii[corner]
        guard radius > 0 else { return 0 }
        let left = corner == 0 || corner == 3, top = corner == 0 || corner == 1
        let dx = left ? r.x - rect.x : rect.z - r.z
        let dy = top ? r.y - rect.y : rect.w - r.w
        let inset = max(dx, dy)
        return inset < radius ? radius - inset : 0
    }

    public var isEmpty: Bool { rect.x >= rect.z || rect.y >= rect.w }
}

/// One quad for a backend: a rounded rectangle filled with a color, a texture or a blurred shadow,
/// or the ring of its border.
public struct DrawItem: Sendable {
    public enum Fill: Sendable {
        case color
        /// The texture, tinted by `color` (premultiplied opacity), over `uv`.
        case texture(Texture, uv: SIMD4<Float>)
        /// A Gaussian-blurred rounded rectangle, standard deviation in local units.
        case shadow(sigma: Float)
        /// What's already drawn under the rounded rectangle, blurred (standard deviation in local units) and
        /// with its saturation scaled; `color`'s alpha fades it in.
        case backdrop(sigma: Float, saturation: Float)
        /// A group drawn into an image of its own and filtered, then drawn like a texture (tinted by `color`)
        /// over the item's rect, which is the group's size in pixels, one texel a pixel.
        case group(DrawGroup)
    }

    /// Maps local points to device pixels.
    public var transform: Matrix4
    /// `x, y, width, height` in local points.
    public var rect: SIMD4<Float>
    /// Corner radii: top-left, top-right, bottom-right, bottom-left.
    public var radii: SIMD4<Float>
    /// Premultiplied, with opacity applied.
    public var color: Color
    /// When positive, only the border ring of this width is drawn.
    public var borderWidth: Float
    public var fill: Fill
    public var clip: Clip?
    /// For a shadow: nothing is drawn inside the same rounded rect moved by this much (local units), the
    /// shape that casts it.
    public var knockout: SIMD2<Float>?

    public init(transform: Matrix4, rect: SIMD4<Float>, radii: SIMD4<Float> = .zero, color: Color,
                borderWidth: Float = 0, fill: Fill = .color, clip: Clip? = nil, knockout: SIMD2<Float>? = nil) {
        self.transform = transform
        self.rect = rect
        self.radii = radii
        self.color = color
        self.borderWidth = borderWidth
        self.fill = fill
        self.clip = clip
        self.knockout = knockout
    }

    /// The area the quad has to cover locally: the rect, grown by a shadow's blur.
    public var coveredRect: SIMD4<Float> {
        guard case .shadow(let sigma) = fill else { return rect }
        let grow = sigma * 3
        return SIMD4(rect.x - grow, rect.y - grow, rect.z + 2 * grow, rect.w + 2 * grow)
    }
}

/// A node with filters, or an isolated group (`RenderNode.filters`, `isolatesGroup`): its items, drawn into an
/// image of `width` by `height` pixels, then filtered in order.
public struct DrawGroup: Sendable {
    public enum Filter: Equatable, Sendable {
        case colorMatrix(ColorMatrix)
        /// A Gaussian blur, standard deviation in pixels. An opaque one repeats the image's edge pixels instead of
        /// blurring in clear, and sets the alpha to 1.
        case blur(sigma: Float, opaque: Bool)
    }

    /// In the group's pixels, whose origin is the image's top-left corner.
    public var items: [DrawItem]
    public var width: Int
    public var height: Int
    public var filters: [Filter]

    public init(items: [DrawItem], width: Int, height: Int, filters: [Filter]) {
        self.items = items
        self.width = width
        self.height = height
        self.filters = filters
    }
}

/// Turns a render tree into the draw list a backend renders, back to front.
public enum DrawList {
    /// The largest group image, in pixels a side.
    static let maxGroupSize = 4096
    /// The largest blur, in pixels of standard deviation.
    static let maxGroupSigma: Float = 256

    /// - Parameters:
    ///   - root: the window's layer tree, in points.
    ///   - scale: device pixels per point.
    ///   - viewport: the surface's size in pixels.
    public static func make(_ root: RenderNode, scale: Float, viewport: SIMD2<Float>) -> [DrawItem] {
        var items: [DrawItem] = []
        let screen = Clip(rect: SIMD4(0, 0, viewport.x, viewport.y))
        visit(root, parent: .scale(scale, scale), opacity: 1, clip: screen, tint: nil, into: &items)
        return items
    }

    /// A line one pixel thin (a separator) moved onto the pixel grid, where it would otherwise blur over two
    /// rows or columns and look lighter than its neighbours. It stays inside the clip it was in: a row's
    /// separator at the row's fractional end would be cut off there.
    private static func hairline(_ rect: SIMD4<Float>, _ m: Matrix4, in clip: Clip) -> SIMD4<Float> {
        guard m.isAxisAligned, m.m[0] > 0, m.m[5] > 0 else { return rect }
        func snapped(_ start: Float, from low: Float, to high: Float) -> Float {
            let whole = start.rounded()
            let inside = max(min(whole, high.rounded(.down) - 1), low.rounded(.up))
            return abs(inside - start) < 1.5 ? inside : whole
        }
        var r = rect
        let width = rect.z * m.m[0], height = rect.w * m.m[5]
        if height > 0.5, height < 1.5, width > 2 {
            r.y = (snapped(rect.y * m.m[5] + m.m[13], from: clip.rect.y, to: clip.rect.w) - m.m[13]) / m.m[5]
            r.w = 1 / m.m[5]
        } else if width > 0.5, width < 1.5, height > 2 {
            r.x = (snapped(rect.x * m.m[0] + m.m[12], from: clip.rect.x, to: clip.rect.z) - m.m[12]) / m.m[0]
            r.z = 1 / m.m[0]
        }
        return r
    }

    /// A layer's corner radii (draw order, in points) as a clip's, in device pixels: they follow the corners
    /// through mirroring; a rotated or skewed layer clips to its bounds' box, square.
    private static func clipRadii(_ radii: SIMD4<Float>, _ m: Matrix4) -> SIMD4<Float> {
        guard m.isAxisAligned else { return .zero }
        var r = radii * m.approximateScale
        // Mirrored horizontally: left and right corners swap; vertically: top and bottom.
        if m.m[0] < 0 { r = SIMD4(r[1], r[0], r[3], r[2]) }
        if m.m[5] < 0 { r = SIMD4(r[3], r[2], r[1], r[0]) }
        return r
    }

    /// - Parameter tint: the color multipliers above the node, premultiplied (`colorMultiplier`).
    private static func visit(_ node: RenderNode, parent: Matrix4, opacity: Float, clip: Clip, tint parentTint: SIMD4<Float>?,
                              into items: inout [DrawItem]) {
        var tint = parentTint
        if let c = node.colorMultiplier {
            // Straight (r, g, b, a) multiplies premultiplied colors by (r a, g a, b a, a).
            let k = SIMD4(c.x * c.w, c.y * c.w, c.z * c.w, c.w)
            tint = (tint ?? SIMD4(repeating: 1)) * k
        }
        let alpha = opacity * node.opacity
        guard alpha > 0.001, (tint?.w ?? 1) > 0.001 else { return }
        let m = node.transform.concat(parent)
        // An isolated group without opacity or a tint looks the same drawn directly.
        if !node.filters.isEmpty || (node.isolatesGroup && (alpha < 0.999 || tint != nil)) {
            if group(node, parent: parent, m: m, alpha: alpha, clip: clip, tint: tint, into: &items) { return }
            // Filters that change nothing (a blur of radius 0, brightness 0) draw the node as it is.
            var plain = node
            plain.filters = []
            plain.isolatesGroup = false
            visit(plain, parent: parent, opacity: opacity, clip: clip, tint: parentTint, into: &items)
            return
        }
        let radii = node.radii
        func colored(_ c: Color) -> Color {
            guard let t = tint else { return c }
            return Color(r: c.r * t.x, g: c.g * t.y, b: c.b * t.z, a: c.a * t.w)
        }

        if let s = node.shadow, s.color.a > 0 {
            let rect = SIMD4(s.rect.x + s.offset.x, s.rect.y + s.offset.y, s.rect.z, s.rect.w)
            items.append(DrawItem(transform: m, rect: rect, radii: SIMD4(repeating: s.cornerRadius),
                                  color: colored(s.color.scaled(alpha)), fill: .shadow(sigma: max(s.radius / 2, 0.01)), clip: clip,
                                  knockout: s.excludesShape ? -s.offset : nil))
        }
        if let b = node.backdrop, b.radius > 0.01 || abs(b.saturation - 1) > 0.001 {
            items.append(DrawItem(transform: m, rect: node.bounds, radii: radii, color: Color(r: alpha, g: alpha, b: alpha, a: alpha),
                                  fill: .backdrop(sigma: max(b.radius / 2, 0), saturation: b.saturation), clip: clip))
        }
        if let bg = node.backgroundColor, bg.a > 0 {
            items.append(DrawItem(transform: m, rect: hairline(node.bounds, m, in: clip), radii: radii, color: colored(bg.scaled(alpha)), clip: clip))
        }

        var inner = clip
        if node.masksToBounds {
            let r = m.bounds(of: node.bounds)
            let own = Clip(rect: r, radii: clipRadii(radii, m))
            inner = clip.intersected(own)
        }
        if let c = node.contents, !inner.isEmpty {
            // Contents follow the corner radius only when the layer masks to its bounds.
            let contentRadii = (node.masksToBounds || c.rounded) && c.frame == node.bounds ? radii : .zero
            items.append(DrawItem(transform: m, rect: c.frame, radii: contentRadii, color: colored(Color(r: alpha, g: alpha, b: alpha, a: alpha)),
                                  fill: .texture(c.texture, uv: c.uv), clip: inner))
        }
        if !inner.isEmpty {
            for child in node.children { visit(child, parent: m, opacity: alpha, clip: inner, tint: tint, into: &items) }
        }
        // The border goes above the contents and sublayers.
        if node.borderWidth > 0, node.borderColor.a > 0 {
            items.append(DrawItem(transform: m, rect: node.bounds, radii: radii, color: colored(node.borderColor.scaled(alpha)),
                                  borderWidth: node.borderWidth, clip: clip))
        }
    }

    /// Draws `node` into a group of its own: everything it draws at full opacity, in device pixels, shifted to the
    /// group's image, then drawn as one item with the node's opacity and tint. False when the filters change nothing
    /// and the group needn't be isolated, for the node to be drawn directly.
    private static func group(_ node: RenderNode, parent: Matrix4, m: Matrix4, alpha: Float, clip: Clip, tint: SIMD4<Float>?,
                              into items: inout [DrawItem]) -> Bool {
        let scale = m.approximateScale
        var filters: [DrawGroup.Filter] = []
        var variance: Float = 0
        var opaque = false
        for filter in node.filters {
            switch filter {
            case .colorMatrix(let matrix):
                if !matrix.isNearlyIdentity { filters.append(.colorMatrix(matrix)) }
            case let .blur(radius, isOpaque):
                let sigma = min(max(radius, 0) * scale, maxGroupSigma)
                if isOpaque { opaque = true }
                guard sigma > 0.01 || isOpaque else { continue }
                filters.append(.blur(sigma: sigma, opaque: isOpaque))
                variance += sigma * sigma
            }
        }
        guard !filters.isEmpty || (node.isolatesGroup && (alpha < 0.999 || tint != nil)) else { return false }
        // How far the blurs reach: what's that far outside the clip still shows inside it.
        let margin = (3 * variance.squareRoot()).rounded(.up)
        let reach = SIMD4(clip.rect.x - margin, clip.rect.y - margin, clip.rect.z + margin, clip.rect.w + margin)
        var own = node
        own.filters = []
        own.isolatesGroup = false
        own.opacity = 1
        own.colorMultiplier = nil
        var region: SIMD4<Float>
        var inner: [DrawItem] = []
        if opaque {
            // An opaque blur keeps to the node's bounds.
            let b = m.bounds(of: node.bounds)
            region = SIMD4(max(b.x, reach.x), max(b.y, reach.y), min(b.z, reach.z), min(b.w, reach.w))
            region = SIMD4(region.x.rounded(.down), region.y.rounded(.down), region.z.rounded(.up), region.w.rounded(.up))
            guard region.x < region.z, region.y < region.w else { return true }
            visit(own, parent: parent, opacity: 1, clip: Clip(rect: region), tint: nil, into: &inner)
        } else {
            visit(own, parent: parent, opacity: 1, clip: Clip(rect: reach), tint: nil, into: &inner)
            guard !inner.isEmpty else { return true }
            var lo = SIMD2<Float>(.infinity, .infinity), hi = SIMD2<Float>(-.infinity, -.infinity)
            for item in inner {
                var box = item.transform.bounds(of: item.coveredRect)
                if let c = item.clip { box = SIMD4(max(box.x, c.rect.x), max(box.y, c.rect.y), min(box.z, c.rect.z), min(box.w, c.rect.w)) }
                guard box.x < box.z, box.y < box.w else { continue }
                lo = pointwiseMin(lo, SIMD2(box.x, box.y))
                hi = pointwiseMax(hi, SIMD2(box.z, box.w))
            }
            guard lo.x < hi.x, lo.y < hi.y else { return true }
            region = SIMD4((max(lo.x - margin, reach.x)).rounded(.down), (max(lo.y - margin, reach.y)).rounded(.down),
                           (min(hi.x + margin, reach.z)).rounded(.up), (min(hi.y + margin, reach.w)).rounded(.up))
        }
        // Keep the image to a size a backend can make; the part nearest the clip's middle stays.
        let limit = Float(maxGroupSize)
        if region.z - region.x > limit {
            let mid = min(max((clip.rect.x + clip.rect.z) / 2, region.x + limit / 2), region.z - limit / 2)
            region.x = (mid - limit / 2).rounded(.down); region.z = region.x + limit
        }
        if region.w - region.y > limit {
            let mid = min(max((clip.rect.y + clip.rect.w) / 2, region.y + limit / 2), region.w - limit / 2)
            region.y = (mid - limit / 2).rounded(.down); region.w = region.y + limit
        }
        let width = Int(region.z - region.x), height = Int(region.w - region.y)
        guard width > 0, height > 0, !inner.isEmpty else { return true }
        let shift = Matrix4.translation(-region.x, -region.y)
        for i in inner.indices {
            inner[i].transform = inner[i].transform.concat(shift)
            if var c = inner[i].clip {
                c.rect -= SIMD4(region.x, region.y, region.x, region.y)
                inner[i].clip = c
            }
        }
        let k = tint ?? SIMD4(repeating: 1)
        let color = Color(r: alpha * k.x, g: alpha * k.y, b: alpha * k.z, a: alpha * k.w)
        let group = DrawGroup(items: inner, width: width, height: height, filters: filters)
        items.append(DrawItem(transform: .translation(region.x, region.y), rect: SIMD4(0, 0, Float(width), Float(height)),
                              color: color, fill: .group(group), clip: clip))
        return true
    }
}
