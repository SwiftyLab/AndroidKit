// Small value types around images: filter shapes, samplers and accumulators, and parsing vectors from strings.
import Foundation
import CoreGraphics

/// The region a filter covers, as a rectangle of whole pixels.
open class CIFilterShape: NSObject, NSCopying, @unchecked Sendable {
    private let rect: CGRect

    public init(rect r: CGRect) {
        rect = r.isNull || r.isInfinite ? r : r.integral
        super.init()
    }

    open var extent: CGRect { rect }

    /// The shape moved through the transform. With `interior`, the largest rectangle inside the moved shape; otherwise
    /// the smallest one around it.
    open func transform(by m: CGAffineTransform, interior flag: Bool) -> CIFilterShape {
        guard !rect.isNull, !rect.isInfinite else { return CIFilterShape(rect: rect) }
        let moved = rect.applying(m)
        let rotated = m.b != 0 || m.c != 0
        guard flag, rotated else { return CIFilterShape(rect: moved) }
        // The inscribed axis-aligned rectangle of a rotated one, centered on it.
        let w = rect.width * hypot(m.a, m.b), h = rect.height * hypot(m.c, m.d)
        let angle = atan2(m.b, m.a)
        let c = abs(cos(angle)), s = abs(sin(angle))
        let denominator = c * c - s * s
        var iw = w, ih = h
        if abs(denominator) > 1e-6 {
            iw = (w * c - h * s) / denominator
            ih = (h * c - w * s) / denominator
        }
        if iw <= 0 || ih <= 0 { iw = min(w, h) / (c + s); ih = iw }
        let inner = CGRect(x: moved.midX - iw / 2, y: moved.midY - ih / 2, width: iw, height: ih)
        return CIFilterShape(rect: CGRect(x: ceil(inner.minX), y: ceil(inner.minY),
                                          width: max(0, floor(inner.maxX) - ceil(inner.minX)),
                                          height: max(0, floor(inner.maxY) - ceil(inner.minY))))
    }

    open func insetBy(x dx: Int32, y dy: Int32) -> CIFilterShape {
        CIFilterShape(rect: rect.insetBy(dx: CGFloat(dx), dy: CGFloat(dy)))
    }

    open func union(with s2: CIFilterShape) -> CIFilterShape { CIFilterShape(rect: rect.union(s2.rect)) }
    open func union(with r: CGRect) -> CIFilterShape { CIFilterShape(rect: rect.union(r)) }
    open func intersect(with s2: CIFilterShape) -> CIFilterShape { CIFilterShape(rect: rect.intersection(s2.rect)) }
    open func intersect(with r: CGRect) -> CIFilterShape { CIFilterShape(rect: rect.intersection(r)) }

    open func copy(with zone: NSZone? = nil) -> Any { CIFilterShape(rect: rect) }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CIFilterShape)?.rect == rect }
    open override var hash: Int { "\(rect)".hashValue }
    open override var description: String { "<CIFilterShape \(rect)>" }
}

/// An image read by a kernel, with how it's sampled (`kCISamplerFilterMode`, `kCISamplerWrapMode`,
/// `kCISamplerAffineMatrix`).
open class CISampler: NSObject, NSCopying, @unchecked Sendable {
    let image: CIImage
    let options: [AnyHashable: Any]

    public init(image im: CIImage, options dict: [AnyHashable: Any]? = nil) {
        options = dict ?? [:]
        var sampled = im
        if let matrix = options[kCISamplerAffineMatrix] as? CIVector, matrix.count >= 6 {
            sampled = sampled.transformed(by: matrix.cgAffineTransformValue)
        }
        if (options[kCISamplerFilterMode] as? String) == kCISamplerFilterNearest {
            sampled = sampled.samplingNearest()
        }
        if (options[kCISamplerWrapMode] as? String) == kCISamplerWrapClamp {
            sampled = sampled.clampedToExtent()
        }
        image = sampled
        super.init()
    }

    public convenience init(image im: CIImage) { self.init(image: im, options: nil) }

    open var definition: CIFilterShape { CIFilterShape(rect: image.extent) }
    open var extent: CGRect { image.extent }

    open func copy(with zone: NSZone? = nil) -> Any { CISampler(image: image, options: [:]) }
}

/// An image you build up over time: each `setImage` renders into it, so the result doesn't depend on the images set
/// before staying alive.
open class CIImageAccumulator: NSObject, @unchecked Sendable {
    private let pixels: PixelRect
    private let _extent: CGRect
    private let _format: CIFormat
    private var plane: Plane
    private let lock = NSLock()

    public init?(extent: CGRect, format: CIFormat) {
        guard let rect = PixelRect(covering: extent), !rect.isEmpty, rect.width * rect.height <= 1 << 26 else { return nil }
        pixels = rect
        _extent = extent
        _format = format
        plane = Plane(rect: rect)
        super.init()
    }

    public convenience init?(extent: CGRect, format: CIFormat, colorSpace: CGColorSpace) {
        self.init(extent: extent, format: format)
    }

    open var extent: CGRect { _extent }
    open var format: CIFormat { _format }

    /// The accumulated pixels as an image.
    open func image() -> CIImage {
        lock.lock(); defer { lock.unlock() }
        return CIImage(recipe: .pixels(plane))
    }

    /// Replaces all of the pixels with the image's.
    open func setImage(_ image: CIImage) {
        let rendered = image.recipe.render(pixels)
        lock.lock(); plane = rendered; lock.unlock()
    }

    /// Replaces the pixels inside `dirtyRect` with the image's.
    open func setImage(_ image: CIImage, dirtyRect: CGRect) {
        guard let dirty = PixelRect(covering: dirtyRect)?.intersection(pixels), !dirty.isEmpty else { return }
        let rendered = image.recipe.render(dirty)
        lock.lock(); defer { lock.unlock() }
        for y in dirty.y..<dirty.maxY {
            for x in dirty.x..<dirty.maxX { plane.set(x, y, rendered.pixel(x, y)) }
        }
    }

    /// Makes every pixel clear.
    open func clear() {
        lock.lock(); plane = Plane(rect: pixels); lock.unlock()
    }
}

extension CIVector {
    /// A vector from its string representation: numbers separated by spaces or commas, optionally in brackets,
    /// as `stringRepresentation` writes them.
    public convenience init(string representation: String) {
        let cleaned = representation.trimmingCharacters(in: CharacterSet(charactersIn: "[] \t\n{}"))
        let values = cleaned.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\t" })
            .compactMap { Double($0.trimmingCharacters(in: CharacterSet(charactersIn: "{}[]"))) }.map { CGFloat($0) }
        self.init(_values: values)
    }
}
