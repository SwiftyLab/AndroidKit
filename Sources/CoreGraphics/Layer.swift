import Foundation

/// An offscreen drawing surface made to match a context: draw into its `context` once, then draw the layer into other
/// contexts as often as needed. Its backing bitmap has the reference context's scale, so it stays sharp when drawn
/// back at the size it was made for.
public final class CGLayer: Hashable, @unchecked Sendable {
    /// The layer's size in the reference context's user space.
    public let size: CGSize
    /// The context that draws into the layer. Its user space is `size`, origin at the bottom left as in any
    /// Core Graphics bitmap context.
    public let context: CGContext?

    /// A layer of `size` for drawing into `context` later. Fails for an empty size. `auxiliaryInfo` is unused, as on
    /// iOS.
    public init?(_ context: CGContext, size: CGSize, auxiliaryInfo: CFDictionary?) {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        let m = context.userSpaceToDeviceSpaceTransform
        let scale = Swift.max(1, (abs(m.a * m.d - m.b * m.c)).squareRoot())
        guard let backing = CGContext(
            data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        backing.scaleBy(x: scale, y: scale)
        self.size = size
        self.context = backing
    }

    /// A type identifier for layers, different from other Core Graphics types'.
    public class var typeID: CFTypeID { 0x4c41_5952 }

    public static func == (left: CGLayer, right: CGLayer) -> Bool { left === right }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

extension CGContext {
    /// Draws what's been drawn into `layer`, scaled to fill `rect`.
    public func draw(_ layer: CGLayer, in rect: CGRect) {
        guard let image = layer.context?.makeImage() else { return }
        draw(image, in: rect)
    }

    /// Draws what's been drawn into `layer` at its own size, its bottom-left corner at `point`.
    public func draw(_ layer: CGLayer, at point: CGPoint) {
        draw(layer, in: CGRect(origin: point, size: layer.size))
    }
}
