// The camera calibration extension of a format description: one lens (mono) or two (stereo), each a dictionary
// of the lens's intrinsics, distortions and extrinsics under the `kCMFormatDescriptionCameraCalibration_…` keys.
// Pure Swift. The intrinsic matrix is kept as its 48 bytes (three columns of three floats, each column padded to
// 16 bytes): there's no `simd_float3x3` here, so it has no typed accessor.
import Foundation

extension CMFormatDescription.Extensions.Value {
    public static func cameraCalibrationDataLensCollection(
        _ value: CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection) -> CMFormatDescription.Extensions.Value {
        CMFormatDescription.Extensions.Value(any: value.rawValue)
    }

    /// The calibration of a camera's one lens, or of its left and right lenses.
    public enum CameraCalibrationDataLensCollection: RawRepresentable, @unchecked Sendable {
        case mono(CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection.Calibration)
        case stereo(left: CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection.Calibration,
                    right: CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection.Calibration)

        public typealias RawValue = CFArray

        /// One calibration whose role is mono, or two whose roles are left and right; nil for anything else.
        public init?(rawValue: CFArray) {
            let lenses = rawValue.compactMap { item -> Calibration? in
                guard let d = (item as? CFDictionary) ?? (item as? NSDictionary).map(_calibrationDictionary) else { return nil }
                return Calibration(rawValue: d)
            }
            guard lenses.count == rawValue.count else { return nil }
            switch lenses.count {
            case 1 where lenses[0].role == .mono:
                self = .mono(lenses[0])
            case 2:
                guard let left = lenses.first(where: { $0.role == .left }),
                      let right = lenses.first(where: { $0.role == .right }) else { return nil }
                self = .stereo(left: left, right: right)
            default:
                return nil
            }
        }

        public var rawValue: CFArray {
            switch self {
            case .mono(let lens): return [lens.rawValue]
            case .stereo(let left, let right): return [left.rawValue, right.rawValue]
            }
        }
    }
}

private func _calibrationDictionary(_ d: NSDictionary) -> CFDictionary {
    var out: [AnyHashable: Any] = [:]
    for (k, v) in d { if let k = k as? AnyHashable { out[k] = v } }
    return out
}

extension CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection {
    public enum AlgorithmKind: CFString, Sendable, Equatable, Hashable {
        case parametric = "ParametricLens"
    }

    public enum LensDomain: CFString, Sendable, Equatable, Hashable {
        case color = "Color"
    }

    public enum LensRole: CFString, Sendable, Equatable, Hashable {
        case mono = "Mono"
        case left = "Left"
        case right = "Right"
    }

    public enum ExtrinsicOriginSource: CFString, Sendable, Equatable, Hashable {
        case stereoCameraSystemBaseline = "StereoCameraSystemBaseline"
    }

    /// One lens's calibration.
    public struct Calibration: RawRepresentable, Equatable, @unchecked Sendable {
        public typealias RawValue = CFDictionary

        public var algorithmKind: AlgorithmKind
        public var identifier: Int32
        public var domain: LensDomain
        public var role: LensRole
        public var distortionCoefficients: SIMD4<Float>
        public var xFrameAdjustmentsPolynomial: SIMD3<Float>
        public var yFrameAdjustmentsPolynomial: SIMD3<Float>
        public var radialAngleLimit: Float
        /// The intrinsic matrix's bytes: three columns of three floats, each padded to 16 bytes.
        var _intrinsicMatrix: Data
        public var intrinsicMatrixProjectionOffset: Float
        public var intrinsicMatrixReferenceDimensions: CGSize
        public var extrinsicOriginSource: ExtrinsicOriginSource
        public var extrinsicOrientationQuaternion: SIMD3<Float>

        /// A calibration from its dictionary; nil when a key is missing or has a value of the wrong kind.
        public init?(rawValue: CFDictionary) {
            let d = _stringKeyed(rawValue)
            func string(_ key: CFString) -> String? {
                (d[key as String] as? String) ?? (d[key as String] as? NSString).map { String(describing: $0) }
            }
            func float(_ key: CFString) -> Float? { _number(d[key as String]).map(Float.init) }
            func floats(_ key: CFString, _ count: Int) -> [Float]? {
                let items = (d[key as String] as? [Any]) ?? (d[key as String] as? NSArray).map { $0.map { $0 } }
                guard let items, items.count == count else { return nil }
                let values = items.compactMap { _number($0).map(Float.init) }
                return values.count == count ? values : nil
            }
            guard let kind = string(kCMFormatDescriptionCameraCalibration_LensAlgorithmKind).flatMap(AlgorithmKind.init),
                  let identifier = _number(d[kCMFormatDescriptionCameraCalibration_LensIdentifier as String]),
                  let domain = string(kCMFormatDescriptionCameraCalibration_LensDomain).flatMap(LensDomain.init),
                  let role = string(kCMFormatDescriptionCameraCalibration_LensRole).flatMap(LensRole.init),
                  let distortions = floats(kCMFormatDescriptionCameraCalibration_LensDistortions, 4),
                  let x = floats(kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX, 3),
                  let y = floats(kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY, 3),
                  let limit = float(kCMFormatDescriptionCameraCalibration_RadialAngleLimit),
                  let matrix = (d[kCMFormatDescriptionCameraCalibration_IntrinsicMatrix as String] as? Data)
                    ?? (d[kCMFormatDescriptionCameraCalibration_IntrinsicMatrix as String] as? NSData).map({ Data(referencing: $0) }),
                  matrix.count == 48,
                  let offset = float(kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset),
                  let size = _stringKeyed((d[kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions as String] as? CFDictionary)
                    ?? (d[kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions as String] as? NSDictionary)
                    .map(_calibrationDictionary)) as [String: Any]?,
                  let width = _number(size["Width"]), let height = _number(size["Height"]),
                  let origin = string(kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource).flatMap(ExtrinsicOriginSource.init),
                  let quaternion = floats(kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion, 3) else { return nil }
            algorithmKind = kind
            self.identifier = Int32(clamping: Int64(identifier))
            self.domain = domain
            self.role = role
            distortionCoefficients = SIMD4(distortions[0], distortions[1], distortions[2], distortions[3])
            xFrameAdjustmentsPolynomial = SIMD3(x[0], x[1], x[2])
            yFrameAdjustmentsPolynomial = SIMD3(y[0], y[1], y[2])
            radialAngleLimit = limit
            _intrinsicMatrix = matrix
            intrinsicMatrixProjectionOffset = offset
            intrinsicMatrixReferenceDimensions = CGSize(width: width, height: height)
            extrinsicOriginSource = origin
            extrinsicOrientationQuaternion = SIMD3(quaternion[0], quaternion[1], quaternion[2])
        }

        public var rawValue: CFDictionary {
            func numbers<V: SIMD>(_ v: V) -> [NSNumber] where V.Scalar == Float { v.indices.map { NSNumber(value: v[$0]) } }
            return [
                kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: algorithmKind.rawValue,
                kCMFormatDescriptionCameraCalibration_LensIdentifier: NSNumber(value: identifier),
                kCMFormatDescriptionCameraCalibration_LensDomain: domain.rawValue,
                kCMFormatDescriptionCameraCalibration_LensRole: role.rawValue,
                kCMFormatDescriptionCameraCalibration_LensDistortions: numbers(distortionCoefficients),
                kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX: numbers(xFrameAdjustmentsPolynomial),
                kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY: numbers(yFrameAdjustmentsPolynomial),
                kCMFormatDescriptionCameraCalibration_RadialAngleLimit: NSNumber(value: radialAngleLimit),
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrix: _intrinsicMatrix,
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset: NSNumber(value: intrinsicMatrixProjectionOffset),
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions: [
                    "Width": NSNumber(value: Double(intrinsicMatrixReferenceDimensions.width)),
                    "Height": NSNumber(value: Double(intrinsicMatrixReferenceDimensions.height)),
                ] as [AnyHashable: Any],
                kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource: extrinsicOriginSource.rawValue,
                kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion: numbers(extrinsicOrientationQuaternion),
            ]
        }
    }
}
