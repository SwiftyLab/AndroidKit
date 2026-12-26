import Foundation
import Testing
import CoreGraphics
@testable import CoreImage
import UIKitPlatform

/// A generated QR code for `message`, `scale` pixels a module, on a white page `margin` pixels wider each side.
private func qrImage(_ message: String, level: String = "M", scale: CGFloat = 6, margin: CGFloat = 24,
                     turn: CGFloat = 0) throws -> CIImage {
    let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
    filter.setValue(Data(message.utf8), forKey: "inputMessage")
    filter.setValue(level, forKey: "inputCorrectionLevel")
    var code = try #require(filter.outputImage).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    if turn != 0 {
        let center = CGPoint(x: code.extent.midX, y: code.extent.midY)
        code = code.transformed(by: CGAffineTransform(translationX: -center.x, y: -center.y).rotated(by: turn)
            .translatedBy(x: 0, y: 0)).transformed(by: CGAffineTransform(translationX: center.x, y: center.y))
    }
    let page = code.extent.insetBy(dx: -margin, dy: -margin).integral
    return code.composited(over: CIImage(color: .white).cropped(to: page))
}

private func qrFeatures(_ image: CIImage) throws -> [CIQRCodeFeature] {
    let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
    return detector.features(in: image).compactMap { $0 as? CIQRCodeFeature }
}

@Suite struct QRCodeReaderTests {
    @Test func readsAGeneratedCode() throws {
        let image = try qrImage("https://example.com/menu?id=42")
        let features = try qrFeatures(image)
        #expect(features.count == 1)
        let feature = try #require(features.first)
        #expect(feature.type == CIFeatureTypeQRCode)
        #expect(feature.messageString == "https://example.com/menu?id=42")
        let descriptor = try #require(feature.symbolDescriptor)
        #expect(descriptor.errorCorrectionLevel == .levelM)
        #expect(descriptor.symbolVersion == 3)
        // The corners are the code's, in Core Image's coordinates (y up): the top left one is above the bottom left.
        #expect(feature.topLeft.y > feature.bottomLeft.y)
        #expect(feature.topRight.x > feature.topLeft.x)
        #expect(abs(feature.bounds.width - 29 * 6) < 8)
        #expect(image.extent.contains(feature.bounds))
    }

    @Test func readsEveryLevelAndLargerVersions() throws {
        for (level, expected) in [("L", CIQRCodeDescriptor.ErrorCorrectionLevel.levelL), ("Q", .levelQ), ("H", .levelH)] {
            let feature = try #require(try qrFeatures(qrImage("Level \(level)", level: level)).first)
            #expect(feature.messageString == "Level \(level)")
            #expect(feature.symbolDescriptor?.errorCorrectionLevel == expected)
        }
        // Version 7 and up carry version information and several alignment patterns.
        let long = String(repeating: "The quick brown fox jumps over the lazy dog. ", count: 6)
        let feature = try #require(try qrFeatures(qrImage(long, level: "L", scale: 4)).first)
        #expect(feature.messageString == long)
        #expect((feature.symbolDescriptor?.symbolVersion ?? 0) >= 7)
        // UTF-8 text.
        let text = "Grüße, 東京"
        #expect(try qrFeatures(qrImage(text)).first?.messageString == text)
    }

    @Test func readsATurnedCode() throws {
        for turn in [CGFloat.pi / 2, .pi, CGFloat.pi / 7] {
            let feature = try #require(try qrFeatures(qrImage("turned", scale: 8, margin: 60, turn: turn)).first, "turn \(turn)")
            #expect(feature.messageString == "turned")
        }
    }

    @Test func findsNothingInAnImageWithoutACode() throws {
        let page = CIImage(color: CIColor(red: 0.8, green: 0.8, blue: 0.8)).cropped(to: CGRect(x: 0, y: 0, width: 120, height: 90))
        #expect(try qrFeatures(page).isEmpty)
    }

    @Test func correctsDamagedModules() throws {
        let symbol = try #require(QRCode.encode(Array("Damaged but readable".utf8), level: .high))
        var modules = symbol.modules
        // Flip a run of modules in the data area, away from the finder patterns.
        for i in 0..<14 { modules[(symbol.size - 1 - i / 3) * symbol.size + symbol.size - 1 - i % 3].toggle() }
        let decoded = try #require(QRCode.decode(size: symbol.size) { x, y in modules[y * symbol.size + x] })
        #expect(decoded.message == "Damaged but readable")
        #expect(decoded.level == .high)
        #expect(decoded.mask == symbol.mask)
    }

    @Test func readsNumericAndAlphanumericSegments() {
        // Mode 1 (numeric) "0123" then mode 2 (alphanumeric) "AB", version 1.
        var bits: [Bool] = []
        func append(_ value: Int, _ count: Int) { for i in stride(from: count - 1, through: 0, by: -1) { bits.append((value >> i) & 1 == 1) } }
        append(1, 4); append(4, 10); append(12, 10); append(3, 4)
        append(2, 4); append(2, 9); append(10 * 45 + 11, 11)
        append(0, 4)
        while bits.count % 8 != 0 { bits.append(false) }
        var bytes = [UInt8](repeating: 0, count: bits.count / 8)
        for (i, bit) in bits.enumerated() where bit { bytes[i >> 3] |= 1 << (7 - UInt8(i & 7)) }
        #expect(QRCode.Segments.text(bytes, version: 1) == "0123AB")
    }
}

final class FakeFaceDetection: FaceDetectionService, @unchecked Sendable {
    var faces: [DetectedFace]
    private(set) var sizes: [(Int, Int)] = []
    init(_ faces: [DetectedFace]) { self.faces = faces }
    func detectFaces(argb: [UInt32], width: Int, height: Int, maximumCount: Int) -> [DetectedFace] {
        sizes.append((width, height))
        return Array(faces.prefix(maximumCount))
    }
}

@Suite(.serialized) struct FaceDetectorTests {
    @Test func facesComeFromThePlatformInImageCoordinates() throws {
        let service = FakeFaceDetection([DetectedFace(midpointX: 50, midpointY: 40, eyesDistance: 20, confidence: 0.6)])
        DeviceFeatureServices.faceDetectionOverride = service
        defer { DeviceFeatureServices.faceDetectionOverride = nil }
        let image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 101, height: 100))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeFace, context: CIContext(), options: nil))
        let face = try #require(detector.features(in: image).first as? CIFaceFeature)
        // An even width goes to the platform.
        #expect(service.sizes.first?.0 == 100)
        #expect(face.type == CIFeatureTypeFace)
        #expect(face.hasLeftEyePosition && face.hasRightEyePosition && face.hasMouthPosition)
        // y is up: the eyes are 40 pixels from the top of a 100-pixel image.
        #expect(face.leftEyePosition == CGPoint(x: 40, y: 60))
        #expect(face.rightEyePosition == CGPoint(x: 60, y: 60))
        #expect(face.mouthPosition.y < face.leftEyePosition.y)
        #expect(face.bounds.contains(face.leftEyePosition) && face.bounds.contains(face.mouthPosition))
        #expect(!face.hasSmile && !face.hasTrackingID)

        // Too small for the minimum size.
        let large = try #require(CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorMinFeatureSize: 0.9]))
        #expect(large.features(in: image).isEmpty)
        let none = try #require(CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorMaxFeatureCount: 0]))
        #expect(none.features(in: image).count == 1)
    }

    @Test func anOrientationTurnsTheImageForTheDetector() throws {
        let service = FakeFaceDetection([DetectedFace(midpointX: 30, midpointY: 30, eyesDistance: 10, confidence: 0.6)])
        DeviceFeatureServices.faceDetectionOverride = service
        defer { DeviceFeatureServices.faceDetectionOverride = nil }
        let image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 120, height: 80))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeFace, context: nil))
        let face = try #require(detector.features(in: image, options: [CIDetectorImageOrientation: 6]).first as? CIFaceFeature)
        // The detector saw the image turned upright (80 wide), and the face is put back in the image as given.
        #expect(service.sizes.first?.0 == 80)
        #expect(image.extent.insetBy(dx: -1, dy: -1).contains(face.leftEyePosition))
    }

    @Test func withoutThePlatformThereAreNoFaces() throws {
        DeviceFeatureServices.faceDetectionOverride = nil
        let detector = try #require(CIDetector(ofType: CIDetectorTypeFace, context: nil))
        #expect(detector.features(in: CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 10, height: 10))).isEmpty)
    }

    @Test func rectanglesAndTextArentDetected() {
        #expect(CIDetector(ofType: CIDetectorTypeRectangle, context: nil) == nil)
        #expect(CIDetector(ofType: CIDetectorTypeText, context: nil) == nil)
        #expect(CIDetector(ofType: "CIDetectorTypeUnknown", context: nil) == nil)
    }
}
