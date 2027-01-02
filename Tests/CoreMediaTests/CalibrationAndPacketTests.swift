import CoreMedia
import Foundation
import Testing

@Suite struct CalibrationAndPacketTests {
    @Test func invalidFieldsRejectAnOtherwiseCompleteCalibrationRecord() throws {
        typealias Lens = CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection.Calibration
        let sample: [CFString: Any] = [
            kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: "ParametricLens",
            kCMFormatDescriptionCameraCalibration_LensIdentifier: 7,
            kCMFormatDescriptionCameraCalibration_LensDomain: "Color",
            kCMFormatDescriptionCameraCalibration_LensRole: "Mono",
            kCMFormatDescriptionCameraCalibration_LensDistortions: [0, 0, 0, 0],
            kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX: [1, 0, 0],
            kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY: [0, 1, 0],
            kCMFormatDescriptionCameraCalibration_RadialAngleLimit: 1.2,
            kCMFormatDescriptionCameraCalibration_IntrinsicMatrix: Data(count: 48),
            kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset: 1,
            kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions: ["Width": 720, "Height": 480],
            kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource: "StereoCameraSystemBaseline",
            kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion: [0, 0, 0],
        ]
        let original = try #require(Lens(rawValue: sample))
        for key in sample.keys {
            var copy = sample
            copy[key] = NSNull()
            #expect(Lens(rawValue: copy) == nil)
        }
        #expect(Lens(rawValue: original.rawValue) == original)
    }

    @Test func queueIteratorRetainsTheOriginalOrderWhileTheLiveQueueIsReused() throws {
        let queue = try CMBufferQueue(capacity: 2, handlers: .init { _ in })
        let a = NSObject(), b = NSObject()
        try queue.enqueue(a)
        try queue.enqueue(b)
        var snapshot = queue.buffers.makeIterator()
        #expect(queue.dequeue() === a)
        try queue.reset()
        try queue.enqueue(a)
        #expect(snapshot.next() === a)
        #expect(snapshot.next() === b)
        #expect(snapshot.next() == nil)
        #expect(queue.dequeue() === a)
        #expect(queue.dequeue() == nil)
    }
}

extension CalibrationAndPacketTests {
    @Test func mutablePacketRemainsNonemptyAcrossAppendAndReplacement() {
        var packet = CMMutableDataBlockBuffer(count: 1)
        packet[0] = 12
        let initiallyEmpty = packet.isEmpty
        #expect(!initiallyEmpty)
        var tail = CMMutableDataBlockBuffer(count: 1)
        tail[0] = 17
        packet += tail
        packet[0] = 42
        #expect(!packet.isEmpty && packet.count == 2)
        #expect(packet[0] == 42 && packet[1] == 17)
    }
}

extension CalibrationAndPacketTests {
    @Test func subtitleAndVideoContainersIgnoreNonStringExtensionKeys() throws {
        let fonts: [AnyHashable: Any] = ["9": "Book", 8: "Discarded"]
        var subtitle: CMTextFormatDescription?
        try #require(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Text,
            mediaSubType: kCMTextFormatType_3GText, extensions: [kCMTextFormatDescriptionExtension_FontTable: fonts],
            formatDescriptionOut: &subtitle) == noErr)
        let text = try #require(subtitle)
        var block: CMBlockBuffer?
        try #require(CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(
            allocator: nil, textFormatDescription: text, flavor: nil, blockBufferOut: &block) == noErr)
        let textBlock = try #require(block)
        let bytes = try textBlock.dataBytes()
        #expect(bytes.range(of: Data("Book".utf8)) != nil)
        #expect(bytes.range(of: Data("Discarded".utf8)) == nil)

        let atoms: [AnyHashable: Any] = ["mark": Data("Marker".utf8), 1234: Data("Discarded".utf8)]
        var video: CMFormatDescription?
        try #require(CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_H264,
            width: 64, height: 32, extensions: [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: atoms],
            formatDescriptionOut: &video) == noErr)
        let image = try #require(video)
        var container: CMBlockBuffer?
        try #require(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(
            allocator: nil, videoFormatDescription: image, stringEncoding: 0x0800_0100,
            flavor: nil, blockBufferOut: &container) == noErr)
        let videoBlock = try #require(container)
        let payload = try videoBlock.dataBytes()
        #expect(payload.range(of: Data("Marker".utf8)) != nil)
        #expect(payload.range(of: Data("Discarded".utf8)) == nil)
    }
}
