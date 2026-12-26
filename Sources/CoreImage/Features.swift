// What a detector finds in an image: `CIDetector` makes faces and QR codes; the other kinds are plain values.
import Foundation
import CoreGraphics

/// Something found in an image.
open class CIFeature: NSObject, @unchecked Sendable {
    private let _type: String
    private let _bounds: CGRect

    init(type: String, bounds: CGRect) {
        _type = type
        _bounds = bounds
        super.init()
    }

    /// `CIFeatureTypeFace`, `CIFeatureTypeRectangle`, `CIFeatureTypeQRCode` or `CIFeatureTypeText`.
    open var type: String { _type }
    /// Where the feature is, in the image's coordinates.
    open var bounds: CGRect { _bounds }
}

/// A face, with the positions of its eyes and mouth when they were found.
open class CIFaceFeature: CIFeature, @unchecked Sendable {
    struct Parts {
        var leftEye: CGPoint?, rightEye: CGPoint?, mouth: CGPoint?
        var trackingID: Int32?, trackingFrameCount: Int32?
        var faceAngle: Float?
        var smile = false, leftEyeClosed = false, rightEyeClosed = false
    }

    let parts: Parts

    init(bounds: CGRect, parts: Parts) {
        self.parts = parts
        super.init(type: CIFeatureTypeFace, bounds: bounds)
    }

    open override var bounds: CGRect { super.bounds }
    open var hasLeftEyePosition: Bool { parts.leftEye != nil }
    open var leftEyePosition: CGPoint { parts.leftEye ?? .zero }
    open var hasRightEyePosition: Bool { parts.rightEye != nil }
    open var rightEyePosition: CGPoint { parts.rightEye ?? .zero }
    open var hasMouthPosition: Bool { parts.mouth != nil }
    open var mouthPosition: CGPoint { parts.mouth ?? .zero }
    open var hasTrackingID: Bool { parts.trackingID != nil }
    open var trackingID: Int32 { parts.trackingID ?? 0 }
    open var hasTrackingFrameCount: Bool { parts.trackingFrameCount != nil }
    open var trackingFrameCount: Int32 { parts.trackingFrameCount ?? 0 }
    open var hasFaceAngle: Bool { parts.faceAngle != nil }
    open var faceAngle: Float { parts.faceAngle ?? 0 }
    open var hasSmile: Bool { parts.smile }
    open var leftEyeClosed: Bool { parts.leftEyeClosed }
    open var rightEyeClosed: Bool { parts.rightEyeClosed }
}

/// The four corners of a feature that may be seen at an angle.
struct Quad {
    var topLeft: CGPoint, topRight: CGPoint, bottomLeft: CGPoint, bottomRight: CGPoint

    var bounds: CGRect {
        let xs = [topLeft.x, topRight.x, bottomLeft.x, bottomRight.x], ys = [topLeft.y, topRight.y, bottomLeft.y, bottomRight.y]
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}

/// A rectangle, which may be seen in perspective.
open class CIRectangleFeature: CIFeature, @unchecked Sendable {
    private let quad: Quad
    init(quad: Quad) {
        self.quad = quad
        super.init(type: CIFeatureTypeRectangle, bounds: quad.bounds)
    }
    open override var bounds: CGRect { super.bounds }
    open var topLeft: CGPoint { quad.topLeft }
    open var topRight: CGPoint { quad.topRight }
    open var bottomLeft: CGPoint { quad.bottomLeft }
    open var bottomRight: CGPoint { quad.bottomRight }
}

/// A QR code and its message.
open class CIQRCodeFeature: CIFeature, @unchecked Sendable {
    private let quad: Quad
    private let message: String?
    private let descriptor: CIQRCodeDescriptor?
    init(quad: Quad, message: String?, descriptor: CIQRCodeDescriptor?) {
        self.quad = quad
        self.message = message
        self.descriptor = descriptor
        super.init(type: CIFeatureTypeQRCode, bounds: quad.bounds)
    }
    open override var bounds: CGRect { super.bounds }
    open var topLeft: CGPoint { quad.topLeft }
    open var topRight: CGPoint { quad.topRight }
    open var bottomLeft: CGPoint { quad.bottomLeft }
    open var bottomRight: CGPoint { quad.bottomRight }
    open var messageString: String? { message }
    open var symbolDescriptor: CIQRCodeDescriptor? { descriptor }
}

/// A region of text, with its lines or characters as sub-features when asked for.
open class CITextFeature: CIFeature, @unchecked Sendable {
    private let quad: Quad
    private let parts: [Any]?
    init(quad: Quad, subFeatures: [Any]?) {
        self.quad = quad
        parts = subFeatures
        super.init(type: CIFeatureTypeText, bounds: quad.bounds)
    }
    open override var bounds: CGRect { super.bounds }
    open var topLeft: CGPoint { quad.topLeft }
    open var topRight: CGPoint { quad.topRight }
    open var bottomLeft: CGPoint { quad.bottomLeft }
    open var bottomRight: CGPoint { quad.bottomRight }
    open var subFeatures: [Any]? { parts }
}
