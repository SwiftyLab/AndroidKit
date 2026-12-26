// Finds faces and QR codes in an image. QR codes are read here, in Swift; faces come from the platform (Android's
// `android.media.FaceDetector`, through UIKitPlatform's `FaceDetectionService`).
import Foundation
import CoreGraphics
import UIKitPlatform

/// Finds features in images: faces (`CIDetectorTypeFace`) and QR codes (`CIDetectorTypeQRCode`). Rectangles and
/// text aren't found on Android: the initializer returns nil for them, as iOS does for a type it doesn't know.
open class CIDetector: NSObject, @unchecked Sendable {
    let detectorType: String
    let detectorOptions: [String: Any]

    init(detectorType: String, options: [String: Any]) {
        self.detectorType = detectorType
        detectorOptions = options
        super.init()
    }

    /// A detector of `type`. The context isn't needed: images are rendered on the CPU. Of the options,
    /// `CIDetectorMaxFeatureCount` and `CIDetectorMinFeatureSize` are applied to faces; the rest are kept.
    public convenience init?(ofType type: String, context: CIContext?, options: [String: Any]? = nil) {
        guard type == CIDetectorTypeFace || type == CIDetectorTypeQRCode else { return nil }
        self.init(detectorType: type, options: options ?? [:])
    }

    @discardableResult
    open func features(in image: CIImage) -> [CIFeature] {
        features(in: image, options: nil)
    }

    /// The features in `image`, in its coordinates. `CIDetectorImageOrientation` (an EXIF orientation, 1 to 8) says
    /// which way up the image's content is, for faces, which are found upright only.
    @discardableResult
    open func features(in image: CIImage, options: [String: Any]? = nil) -> [CIFeature] {
        let extent = image.extent
        guard !extent.isNull, !extent.isInfinite, extent.width >= 1, extent.height >= 1 else { return [] }
        switch detectorType {
        case CIDetectorTypeQRCode:
            return qrCodes(in: image)
        case CIDetectorTypeFace:
            let orientation = Self.int(options?[CIDetectorImageOrientation]) ?? 1
            guard (2...8).contains(orientation) else { return faces(in: image) }
            // Find the faces upright, then put them back where they are in the image as given.
            let upright = image.oriented(forExifOrientation: Int32(orientation))
            let back = image.orientationTransform(forExifOrientation: Int32(orientation)).inverted()
            return faces(in: upright).map { $0.applying(back) }
        default:
            return []
        }
    }

    static func int(_ value: Any?) -> Int? {
        switch value {
        case let value as Int: value
        case let value as Int32: Int(value)
        case let value as NSNumber: value.intValue
        case let value as Double: Int(value)
        case let value as CGFloat: Int(value)
        default: nil
        }
    }

    static func double(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: value
        case let value as CGFloat: Double(value)
        case let value as Float: Double(value)
        case let value as Int: Double(value)
        case let value as NSNumber: value.doubleValue
        default: nil
        }
    }

    // MARK: Pixels

    /// The image's pixels, composited over white, shrunk by a whole factor so the longer side is at most
    /// `maximumSide`: 0xAARRGGBB values, row by row from the top, and the factor.
    static func pixels(of image: CIImage, maximumSide: Int) -> (argb: [UInt32], width: Int, height: Int, scale: Int)? {
        guard let rect = PixelRect(covering: image.extent), !rect.isEmpty, rect.width * rect.height <= 1 << 28 else { return nil }
        let bitmap = image.recipe.render(rect).bitmap()
        let scale = max(1, (max(bitmap.width, bitmap.height) + maximumSide - 1) / maximumSide)
        let width = bitmap.width / scale, height = bitmap.height / scale
        guard width > 0, height > 0 else { return nil }
        var argb = [UInt32](repeating: 0, count: width * height)
        bitmap.pixels.withUnsafeBufferPointer { src in
            for y in 0..<height {
                for x in 0..<width {
                    var r = 0, g = 0, b = 0
                    for dy in 0..<scale {
                        for dx in 0..<scale {
                            let s = ((y * scale + dy) * bitmap.width + x * scale + dx) * 4
                            let a = 255 - Int(src[s + 3])
                            r += Int(src[s]) + a
                            g += Int(src[s + 1]) + a
                            b += Int(src[s + 2]) + a
                        }
                    }
                    let n = scale * scale
                    argb[y * width + x] = 0xFF00_0000 | UInt32(min(255, r / n)) << 16 | UInt32(min(255, g / n)) << 8 | UInt32(min(255, b / n))
                }
            }
        }
        return (argb, width, height, scale)
    }

    // MARK: QR codes

    private func qrCodes(in image: CIImage) -> [CIFeature] {
        guard let (argb, width, height, scale) = Self.pixels(of: image, maximumSide: 4096) else { return [] }
        let luminance = argb.map { pixel -> UInt8 in
            let r = Int(pixel >> 16 & 0xFF), g = Int(pixel >> 8 & 0xFF), b = Int(pixel & 0xFF)
            return UInt8((r * 299 + g * 587 + b * 114) / 1000)
        }
        let extent = image.extent
        func point(_ p: (x: Double, y: Double)) -> CGPoint {
            CGPoint(x: extent.minX + CGFloat(p.x * Double(scale)), y: extent.maxY - CGFloat(p.y * Double(scale)))
        }
        return QRLocator.find(luminance: luminance, width: width, height: height).map { found in
            let symbol = found.symbol
            let level: CIQRCodeDescriptor.ErrorCorrectionLevel = switch symbol.level {
            case .low: .levelL
            case .medium: .levelM
            case .quartile: .levelQ
            case .high: .levelH
            }
            let descriptor = CIQRCodeDescriptor(payload: Data(symbol.dataCodewords), symbolVersion: symbol.version,
                                                maskPattern: UInt8(symbol.mask), errorCorrectionLevel: level)
            let quad = Quad(topLeft: point(found.topLeft), topRight: point(found.topRight),
                            bottomLeft: point(found.bottomLeft), bottomRight: point(found.bottomRight))
            return CIQRCodeFeature(quad: quad, message: symbol.message, descriptor: descriptor)
        }
    }

    // MARK: Faces

    private func faces(in image: CIImage) -> [CIFaceFeature] {
        guard let service = DeviceFeatureServices.faceDetection,
              let (argb, width, height, scale) = Self.pixels(of: image, maximumSide: 1024) else { return [] }
        // Android's detector takes an even width.
        let evenWidth = width & ~1
        guard evenWidth >= 2 else { return [] }
        var pixels = argb
        if evenWidth != width {
            pixels = (0..<height).flatMap { argb[($0 * width)..<($0 * width + evenWidth)] }
        }
        let maximum = max(1, Self.int(detectorOptions[CIDetectorMaxFeatureCount]) ?? 16)
        let minimumSize = Self.double(detectorOptions[CIDetectorMinFeatureSize]) ?? 0
        let extent = image.extent
        let s = Double(scale)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: extent.minX + CGFloat(x * s), y: extent.maxY - CGFloat(y * s))
        }
        return service.detectFaces(argb: pixels, width: evenWidth, height: height, maximumCount: maximum).compactMap { face in
            let d = face.eyesDistance
            guard d > 0 else { return nil }
            // A face is about 2.2 eye distances wide and 2.6 tall, with the eyes a little above its middle.
            let left = face.midpointX - 1.1 * d, top = face.midpointY - 1.0 * d
            let width = 2.2 * d, height = 2.6 * d
            guard width * s >= minimumSize * Double(min(extent.width, extent.height)) else { return nil }
            let corner = point(left, top + height)
            let bounds = CGRect(x: corner.x, y: corner.y, width: CGFloat(width * s), height: CGFloat(height * s))
            let parts = CIFaceFeature.Parts(leftEye: point(face.midpointX - d / 2, face.midpointY),
                                            rightEye: point(face.midpointX + d / 2, face.midpointY),
                                            mouth: point(face.midpointX, face.midpointY + 1.1 * d))
            return CIFaceFeature(bounds: bounds, parts: parts)
        }
    }
}

extension CIFaceFeature {
    /// The same face with its rectangle and points moved by `transform`.
    func applying(_ transform: CGAffineTransform) -> CIFaceFeature {
        var moved = parts
        moved.leftEye = moved.leftEye?.applying(transform)
        moved.rightEye = moved.rightEye?.applying(transform)
        moved.mouth = moved.mouth?.applying(transform)
        return CIFaceFeature(bounds: bounds.applying(transform), parts: moved)
    }
}
