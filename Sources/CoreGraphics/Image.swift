import Foundation
import Rasterizer

public struct CGImageAlphaInfo: RawRepresentable, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let none = CGImageAlphaInfo(rawValue: 0)
    public static let premultipliedLast = CGImageAlphaInfo(rawValue: 1)
    public static let premultipliedFirst = CGImageAlphaInfo(rawValue: 2)
    public static let last = CGImageAlphaInfo(rawValue: 3)
    public static let first = CGImageAlphaInfo(rawValue: 4)
    public static let noneSkipLast = CGImageAlphaInfo(rawValue: 5)
    public static let noneSkipFirst = CGImageAlphaInfo(rawValue: 6)
    public static let alphaOnly = CGImageAlphaInfo(rawValue: 7)
}

public struct CGBitmapInfo: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let alphaInfoMask = CGBitmapInfo(rawValue: 0x1F)
    public static let byteOrder32Big = CGBitmapInfo(rawValue: 4 << 12)
    public static let byteOrder32Little = CGBitmapInfo(rawValue: 2 << 12)
}

public enum CGInterpolationQuality: Int32, Sendable { case `default` = 0, none, low, medium, high }

/// A bitmap image. On Android every CGImage is 8-bit premultiplied RGBA in device RGB.
public final class CGImage: @unchecked Sendable, Hashable {
    public let bitmap: Rasterizer.Bitmap

    public init(bitmap: Rasterizer.Bitmap) { self.bitmap = bitmap }

    public var width: Int { bitmap.width }
    public var height: Int { bitmap.height }
    public var bitsPerComponent: Int { 8 }
    public var bitsPerPixel: Int { 32 }
    public var bytesPerRow: Int { bitmap.width * 4 }
    public var alphaInfo: CGImageAlphaInfo { .premultipliedLast }
    public var bitmapInfo: CGBitmapInfo { CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue) }
    public var colorSpace: CGColorSpace? { CGColorSpaceCreateDeviceRGB() }
    /// A process-unique id, so renderers can cache textures per image.
    public let identifier = CGImage.nextIdentifier()

    public func cropping(to rect: CGRect) -> CGImage? {
        let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !r.isNull, r.width > 0, r.height > 0 else { return nil }
        var out = Rasterizer.Bitmap(width: Int(r.width), height: Int(r.height))
        for y in 0..<out.height {
            let src = ((Int(r.minY) + y) * width + Int(r.minX)) * 4
            out.pixels.replaceSubrange((y * out.width * 4)..<((y + 1) * out.width * 4), with: bitmap.pixels[src..<(src + out.width * 4)])
        }
        return CGImage(bitmap: out)
    }

    public static func == (a: CGImage, b: CGImage) -> Bool { a === b }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(self)) }

    nonisolated(unsafe) private static var counter = 0
    private static let lock = NSLock()
    private static func nextIdentifier() -> Int { lock.lock(); defer { lock.unlock() }; counter += 1; return counter }
}
