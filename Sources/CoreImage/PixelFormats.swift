// Reading and writing pixels in the CIFormat layouts, for render destinations, image processor kernels and
// accumulators. Planes hold premultiplied RGBA floats with row 0 at the bottom; memory here has its top row first
// unless asked otherwise.
import Foundation

struct PixelLayout {
    enum Channel { case r, g, b, a, l, x }
    enum Scalar { case u8, u16, f16, f32 }

    var channels: [Channel]
    var scalar: Scalar

    var scalarSize: Int {
        switch scalar {
        case .u8: return 1
        case .u16, .f16: return 2
        case .f32: return 4
        }
    }
    var bytesPerPixel: Int { channels.count * scalarSize }
    var hasAlpha: Bool { channels.contains(.a) }

    /// The layout of a format; nil for one the renderer can't read or write (RGB10).
    init?(_ format: CIFormat) {
        let table: [CIFormat: ([Channel], Scalar)] = [
            .ARGB8: ([.a, .r, .g, .b], .u8), .BGRA8: ([.b, .g, .r, .a], .u8), .RGBA8: ([.r, .g, .b, .a], .u8),
            .ABGR8: ([.a, .b, .g, .r], .u8), .RGBX8: ([.r, .g, .b, .x], .u8),
            .RGBA16: ([.r, .g, .b, .a], .u16), .RGBX16: ([.r, .g, .b, .x], .u16),
            .RGBAh: ([.r, .g, .b, .a], .f16), .rgbXh: ([.r, .g, .b, .x], .f16),
            .RGBAf: ([.r, .g, .b, .a], .f32), .rgbXf: ([.r, .g, .b, .x], .f32),
            .A8: ([.a], .u8), .A16: ([.a], .u16), .Ah: ([.a], .f16), .Af: ([.a], .f32),
            .L8: ([.l], .u8), .L16: ([.l], .u16), .Lh: ([.l], .f16), .Lf: ([.l], .f32),
            .R8: ([.r], .u8), .R16: ([.r], .u16), .Rh: ([.r], .f16), .Rf: ([.r], .f32),
            .RG8: ([.r, .g], .u8), .RG16: ([.r, .g], .u16), .RGh: ([.r, .g], .f16), .RGf: ([.r, .g], .f32),
            .LA8: ([.l, .a], .u8), .LA16: ([.l, .a], .u16), .LAh: ([.l, .a], .f16), .LAf: ([.l, .a], .f32),
        ]
        guard let (channels, scalar) = table[format] else { return nil }
        self.channels = channels
        self.scalar = scalar
    }

    @inline(__always) private func load(_ p: UnsafeRawPointer, _ offset: Int) -> Float {
        switch scalar {
        case .u8: return Float(p.load(fromByteOffset: offset, as: UInt8.self)) / 255
        case .u16: return Float(p.loadUnaligned(fromByteOffset: offset, as: UInt16.self)) / 65535
        case .f16: return Float(p.loadUnaligned(fromByteOffset: offset, as: Float16.self))
        case .f32: return p.loadUnaligned(fromByteOffset: offset, as: Float.self)
        }
    }

    @inline(__always) private func store(_ v: Float, _ p: UnsafeMutableRawPointer, _ offset: Int, clamp: Bool) {
        switch scalar {
        case .u8: p.storeBytes(of: UInt8(max(0, min(1, v)) * 255 + 0.5), toByteOffset: offset, as: UInt8.self)
        case .u16: p.storeBytes(of: UInt16(max(0, min(1, v)) * 65535 + 0.5), toByteOffset: offset, as: UInt16.self)
        case .f16: p.storeBytes(of: Float16(clamp ? max(0, min(1, v)) : v), toByteOffset: offset, as: Float16.self)
        case .f32: p.storeBytes(of: clamp ? max(0, min(1, v)) : v, toByteOffset: offset, as: Float.self)
        }
    }

    /// One pixel, premultiplied RGBA, from memory holding premultiplied values.
    func read(_ p: UnsafeRawPointer, at offset: Int) -> SIMD4<Float> {
        var c = SIMD4<Float>(0, 0, 0, hasAlpha ? 0 : 1)
        for (i, channel) in channels.enumerated() {
            let v = load(p, offset + i * scalarSize)
            switch channel {
            case .r: c.x = v
            case .g: c.y = v
            case .b: c.z = v
            case .a: c.w = v
            case .l: c.x = v; c.y = v; c.z = v
            case .x: break
            }
        }
        return c
    }

    /// Writes one premultiplied pixel, unpremultiplied first when `unpremultiply` is set.
    func write(_ color: SIMD4<Float>, _ p: UnsafeMutableRawPointer, at offset: Int, unpremultiply: Bool, clamp: Bool) {
        var c = color
        if unpremultiply, c.w > 0 { c = SIMD4(c.x / c.w, c.y / c.w, c.z / c.w, c.w) }
        for (i, channel) in channels.enumerated() {
            let v: Float
            switch channel {
            case .r: v = c.x
            case .g: v = c.y
            case .b: v = c.z
            case .a: v = c.w
            case .l: v = 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
            case .x: v = 1
            }
            store(v, p, offset + i * scalarSize, clamp: clamp)
        }
    }
}

extension Plane {
    /// Writes the plane's pixels inside `region` to memory, `bytesPerRow` apart. With `topRowFirst`, the first row in
    /// memory is the region's top.
    func write(_ region: PixelRect, to base: UnsafeMutableRawPointer, bytesPerRow: Int, layout: PixelLayout,
               topRowFirst: Bool = true, unpremultiply: Bool = false, clamp: Bool = true) {
        guard !region.isEmpty else { return }
        for row in 0..<region.height {
            let y = topRowFirst ? region.maxY - 1 - row : region.y + row
            for col in 0..<region.width {
                layout.write(pixel(region.x + col, y), base, at: row * bytesPerRow + col * layout.bytesPerPixel,
                             unpremultiply: unpremultiply, clamp: clamp)
            }
        }
    }

    /// A plane over `region` read from memory laid out as `write` writes it.
    static func read(_ region: PixelRect, from base: UnsafeRawPointer, bytesPerRow: Int, layout: PixelLayout,
                     topRowFirst: Bool = true) -> Plane {
        var out = Plane(rect: region)
        guard !region.isEmpty else { return out }
        for row in 0..<region.height {
            let y = topRowFirst ? region.maxY - 1 - row : region.y + row
            for col in 0..<region.width {
                out.set(region.x + col, y, layout.read(base, at: row * bytesPerRow + col * layout.bytesPerPixel))
            }
        }
        return out
    }
}
