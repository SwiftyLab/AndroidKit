import Testing
import Foundation
import Dispatch
import CoreMedia

// Tags, block buffer values, ready sample buffers, metadata identifiers and descriptions, sample description
// serialization, and the smaller format description values. Expected bytes are what the description layouts
// give for the inputs.

private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

private func bytes(_ buffer: CMBlockBuffer?) -> [UInt8] {
    guard let buffer else { return [] }
    var out = [UInt8](repeating: 0, count: CMBlockBufferGetDataLength(buffer))
    _ = out.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(buffer, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
    return out
}

private func audioDescription(_ asbd: AudioStreamBasicDescription) -> CMAudioFormatDescription {
    var asbd = asbd
    var out: CMAudioFormatDescription?
    #expect(CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                           extensions: nil, formatDescriptionOut: &out) == noErr)
    return out!
}

private let int16Stereo = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
                                                      mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                                      mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2,
                                                      mBitsPerChannel: 16, mReserved: 0)
private let floatMono = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM,
                                                    mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
                                                    mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32,
                                                    mReserved: 0)
private let aacStereo = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
                                                    mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0,
                                                    mReserved: 0)

@Suite struct CoreMediaTagTests {
    @Test func tagsAndCategories() {
        let video = CMTag.mediaType(.video)
        #expect(video.value == .video)
        #expect(video.description.contains("mdia"))
        let track = CMTag.trackID(7)
        let tags: [CMTag] = [video, track, CMTag.videoLayerID(1)]
        #expect(tags.firstValue(matchingCategory: .trackID) == 7)
        #expect(tags.filter(matchingCategory: .videoLayerID).map(\.value) == [1])
        #expect(tags.first(matchingCategory: .channelID) == nil)
        #expect(track.value(onlyIfMatching: .trackID) == 7)
        #expect(track.value(onlyIfMatching: .channelID) == nil)
        #expect(CMTag(rawCategory: track.rawCategory, rawTagValue: track.rawTagValue) == track)
    }
}

@Suite struct CoreMediaDataBlockBufferTests {
    @Test func readOnlyBuffers() {
        let a = CMReadOnlyDataBlockBuffer(Data([1, 2, 3]))
        let b = CMReadOnlyDataBlockBuffer(Data([4, 5]))
        let joined = a + b
        #expect(Array(joined) == [1, 2, 3, 4, 5])
        let slice = joined[1..<4]
        #expect(slice.startIndex == 1 && Array(slice) == [2, 3, 4])
        #expect(joined.regions.count >= 1)
    }

    @Test func mutableBuffers() {
        var m = CMMutableDataBlockBuffer(count: 4)
        m[0] = 9
        m.replaceSubrange(1..<3, with: [7, 8])
        var out = [UInt8](repeating: 0, count: 4)
        out.withUnsafeMutableBytes { m.copyBytes(to: $0) }
        #expect(out == [9, 7, 8, 0])
        let frozen = CMReadOnlyDataBlockBuffer(consume m)
        #expect(Array(frozen) == [9, 7, 8, 0])
    }

    @Test func blockBufferReferencesShareBytes() throws {
        let block = try CMBlockBuffer(length: 4)
        try block.assureBlockMemory()
        let other = CMBlockBuffer(referencing: block)
        #expect(other == block)
        #expect(other.dataLength == 4)
    }
}

@Suite struct CoreMediaReadySampleBufferTests {
    @Test func markerOnly() {
        let marker = CMReadySampleBuffer<Never>(markerAt: CMTime(value: 3, timescale: 1), duration: CMTime(value: 1, timescale: 1))
        #expect(marker.markerTimeStamp == CMTime(value: 3, timescale: 1))
        #expect(marker.duration == CMTime(value: 1, timescale: 1))
        let dynamic = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>(marker)
        if case .markerOnly = dynamic.content {} else { Issue.record("expected a marker-only buffer") }
    }

    @Test func dataBuffer() throws {
        let format = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        let properties = CMSampleBuffer.SamplePropertiesCollection([
            CMSampleBuffer.SampleProperties(size: 3, timing: CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                                                                presentationTimeStamp: .zero, decodeTimeStamp: .invalid)),
        ])
        let ready = CMReadySampleBuffer(dataBuffer: CMReadOnlyDataBlockBuffer(Data([1, 2, 3])), formatDescription: format,
                                        sampleProperties: properties)
        #expect(ready.sampleCount == 1)
        #expect(ready.totalSampleSize == 3)
        #expect(Array(ready.content) == [1, 2, 3])
        #expect(ready.contentType == .dataBuffer)
    }
}

@Suite struct CoreMediaMetadataTests {
    @Test func identifiers() {
        var id: CFString?
        #expect(CMMetadataCreateIdentifierForKeyAndKeySpace(allocator: nil, key: "com.example.k" as NSString, keySpace: "mdta",
                                                            identifierOut: &id) == noErr)
        #expect(id == "mdta/com.example.k")
        var space: CFString?
        #expect(CMMetadataCreateKeySpaceFromIdentifier(allocator: nil, identifier: "mdta/com.example.k", keySpaceOut: &space) == noErr)
        #expect(space == "mdta")
        var bad: CFString?
        #expect(CMMetadataCreateIdentifierForKeyAndKeySpace(allocator: nil, key: "toolong" as NSString, keySpace: "udta",
                                                            identifierOut: &bad) != noErr)
    }

    @Test func registry() {
        #expect(CMMetadataDataTypeRegistryDataTypeIsBaseDataType(kCMMetadataBaseDataType_UTF8))
        #expect(CMMetadataDataTypeRegistryDataTypeConformsToDataType(kCMMetadataDataType_QuickTimeMetadataUUID,
                                                                     conformsTo: kCMMetadataBaseDataType_UTF8))
        #expect(!CMMetadataDataTypeRegistryDataTypeConformsToDataType(kCMMetadataDataType_QuickTimeMetadataUUID,
                                                                      conformsTo: kCMMetadataBaseDataType_RawData))
        #expect(CMMetadataDataTypeRegistryRegisterDataType("com.example.type.unique", description: "test",
                                                           conformingDataTypes: [kCMMetadataBaseDataType_UTF8] as CFArray) == noErr)
        #expect(CMMetadataDataTypeRegistryGetBaseDataTypeForConformingDataType("com.example.type.unique") == kCMMetadataBaseDataType_UTF8)
    }

    @Test func boxedDescriptionRoundTrip() {
        var md: CMMetadataFormatDescription?
        let specs = [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: "mdta/com.example.k",
                      kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataBaseDataType_UTF8]] as CFArray
        #expect(CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
                                                                            metadataSpecifications: specs, formatDescriptionOut: &md) == noErr)
        #expect(md?.identifiers == ["mdta/com.example.k"])
        var bb: CMBlockBuffer?
        #expect(CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(allocator: nil, metadataFormatDescription: md!,
                                                                                         flavor: nil, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "000000496d656278000000000000ffff000000396b6579730000003100000001000000196b6579646d647461"
                + "636f6d2e6578616d706c652e6b00000010647479700000000000000001")
        var back: CMMetadataFormatDescription?
        #expect(CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionBlockBuffer(
            allocator: nil, bigEndianMetadataDescriptionBlockBuffer: bb!, flavor: nil, formatDescriptionOut: &back) == noErr)
        #expect(back?.identifiers == ["mdta/com.example.k"])
    }
}

@Suite struct CoreMediaSampleDescriptionTests {
    @Test func soundDescriptions() {
        let pcm = audioDescription(int16Stereo)
        var bb: CMBlockBuffer?
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: pcm, flavor: nil,
                                                                                   blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "00000034736f7774000000000000ffff000100000000000000020010ffff0000ac44000000000001000000020000000400000002")
        #expect(CMDoesBigEndianSoundDescriptionRequireLegacyCBRSampleTableLayout(bb!, flavor: nil))
        var back: CMAudioFormatDescription?
        #expect(CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionBlockBuffer(allocator: nil, bigEndianSoundDescriptionBlockBuffer: bb!,
                                                                                       flavor: nil, formatDescriptionOut: &back) == noErr)
        let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(back!)!.pointee
        #expect(asbd.mFormatFlags == 12 && asbd.mBitsPerChannel == 16 && asbd.mChannelsPerFrame == 2 && asbd.mSampleRate == 44100)

        bb = nil
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: audioDescription(floatMono),
                                                                                   flavor: nil, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "0000005a666c3332000000000000ffff000100000000000000010010ffff0000bb800000000000010000000400000004000000"
                + "0200000026776176650000000c66726d61666c33320000000a656e646100010000000800000000")
        back = nil
        #expect(CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionBlockBuffer(allocator: nil, bigEndianSoundDescriptionBlockBuffer: bb!,
                                                                                       flavor: nil, formatDescriptionOut: &back) == noErr)
        #expect(CMAudioFormatDescriptionGetStreamBasicDescription(back!)!.pointee.mFormatFlags == 9)

        bb = nil
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: pcm,
                                                                                   flavor: .quickTimeMovieV2, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "000000486c70636d000000000000ffff000200000000000000030010fffe0000000100000000004840e5888000000000"
                + "000000027f000000000000100000000c0000000400000001")
        #expect(!CMDoesBigEndianSoundDescriptionRequireLegacyCBRSampleTableLayout(bb!, flavor: .quickTimeMovieV2))

        let aac = audioDescription(aacStereo)
        bb = nil
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: aac, flavor: .isoFamily,
                                                                                   blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "000000246d703461000000000000ffff00000000000000000002001000000000ac440000")
        bb = nil
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: pcm, flavor: .isoFamily,
                                                                                   blockBufferOut: &bb) != noErr)
    }

    @Test func imageDescriptions() {
        var video: CMVideoFormatDescription?
        #expect(CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_H264, width: 640, height: 480, extensions: nil,
                                               formatDescriptionOut: &video) == noErr)
        var bb: CMBlockBuffer?
        #expect(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(allocator: nil, videoFormatDescription: video!,
                                                                                   stringEncoding: 0x0800_0100, flavor: nil, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "0000005661766331000000000000ffff00000000000000000000020000000200028001e000480000004800000000000000010627"
                + "6176633127000000000000000000000000000000000000000000000000000018ffff")
        var back: CMVideoFormatDescription?
        #expect(CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionBlockBuffer(
            allocator: nil, bigEndianImageDescriptionBlockBuffer: bb!, stringEncoding: 0x0800_0100, flavor: nil, formatDescriptionOut: &back) == noErr)
        #expect(CMVideoFormatDescriptionGetDimensions(back!).width == 640)
        #expect(CMFormatDescriptionGetExtension(back!, extensionKey: kCMFormatDescriptionExtension_FormatName) as? String == "'avc1'")

        // Host order and back gives the same bytes.
        var raw = bytes(bb)
        raw.withUnsafeMutableBufferPointer { p in
            #expect(CMSwapBigEndianImageDescriptionToHost(p.baseAddress!, p.count) == noErr)
            #expect(CMSwapHostEndianImageDescriptionToBig(p.baseAddress!, p.count) == noErr)
        }
        #expect(raw == bytes(bb))
    }

    @Test func timeCodeAndCaptionDescriptions() {
        var tc: CMTimeCodeFormatDescription?
        #expect(CMTimeCodeFormatDescriptionCreate(allocator: nil, timeCodeFormatType: kCMTimeCodeFormatType_TimeCode32,
                                                  frameDuration: CMTime(value: 1001, timescale: 30000), frameQuanta: 30,
                                                  flags: kCMTimeCodeFlag_DropFrame, extensions: nil, formatDescriptionOut: &tc) == noErr)
        var bb: CMBlockBuffer?
        #expect(CMTimeCodeFormatDescriptionCopyAsBigEndianTimeCodeDescriptionBlockBuffer(allocator: nil, timeCodeFormatDescription: tc!,
                                                                                         flavor: nil, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "00000022746d6364000000000000ffff000000000000000100007530000003e91e00")
        var back: CMTimeCodeFormatDescription?
        #expect(CMTimeCodeFormatDescriptionCreateFromBigEndianTimeCodeDescriptionBlockBuffer(
            allocator: nil, bigEndianTimeCodeDescriptionBlockBuffer: bb!, flavor: nil, formatDescriptionOut: &back) == noErr)
        #expect(CMTimeCodeFormatDescriptionGetFrameDuration(back!) == CMTime(value: 1001, timescale: 30000))
        #expect(CMTimeCodeFormatDescriptionGetFrameQuanta(back!) == 30)

        var cc: CMClosedCaptionFormatDescription?
        #expect(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_ClosedCaption, mediaSubType: kCMClosedCaptionFormatType_CEA608,
                                          extensions: nil, formatDescriptionOut: &cc) == noErr)
        bb = nil
        #expect(CMClosedCaptionFormatDescriptionCopyAsBigEndianClosedCaptionDescriptionBlockBuffer(
            allocator: nil, closedCaptionFormatDescription: cc!, flavor: nil, blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "0000001063363038000000000000ffff")
    }

    @Test func textDescriptions() {
        let ext: [CFString: Any] = [
            kCMTextFormatDescriptionExtension_DisplayFlags: 0x2000_0000,
            kCMTextFormatDescriptionExtension_BackgroundColor: [kCMTextFormatDescriptionColor_Red: 0, kCMTextFormatDescriptionColor_Green: 0,
                                                                kCMTextFormatDescriptionColor_Blue: 0, kCMTextFormatDescriptionColor_Alpha: 255],
            kCMTextFormatDescriptionExtension_DefaultTextBox: [kCMTextFormatDescriptionRect_Top: 0, kCMTextFormatDescriptionRect_Left: 0,
                                                               kCMTextFormatDescriptionRect_Bottom: 60, kCMTextFormatDescriptionRect_Right: 400],
            kCMTextFormatDescriptionExtension_DefaultStyle: [
                kCMTextFormatDescriptionStyle_StartChar: 0, kCMTextFormatDescriptionStyle_EndChar: 0, kCMTextFormatDescriptionStyle_Font: 1,
                kCMTextFormatDescriptionStyle_FontFace: 0, kCMTextFormatDescriptionStyle_FontSize: 18,
                kCMTextFormatDescriptionStyle_ForegroundColor: [kCMTextFormatDescriptionColor_Red: 255, kCMTextFormatDescriptionColor_Green: 255,
                                                                kCMTextFormatDescriptionColor_Blue: 255, kCMTextFormatDescriptionColor_Alpha: 255],
            ] as [CFString: Any],
            kCMTextFormatDescriptionExtension_FontTable: ["1": "Sans"],
            kCMTextFormatDescriptionExtension_HorizontalJustification: 1,
            kCMTextFormatDescriptionExtension_VerticalJustification: -1,
        ]
        var text: CMTextFormatDescription?
        #expect(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Text, mediaSubType: kCMTextFormatType_3GText,
                                          extensions: ext as CFDictionary, formatDescriptionOut: &text) == noErr)
        var bb: CMBlockBuffer?
        #expect(CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(allocator: nil, textFormatDescription: text!, flavor: nil,
                                                                                 blockBufferOut: &bb) == noErr)
        #expect(hex(bytes(bb)) == "0000003f74783367000000000000ffff2000000001ff000000ff00000000003c01900000000000010012ffffffff"
                + "0000001166746162000100010453616e73")
        var back: CMTextFormatDescription?
        #expect(CMTextFormatDescriptionCreateFromBigEndianTextDescriptionBlockBuffer(
            allocator: nil, bigEndianTextDescriptionBlockBuffer: bb!, flavor: nil, mediaType: kCMMediaType_Text, formatDescriptionOut: &back) == noErr)
        var name: CFString?
        #expect(CMTextFormatDescriptionGetFontName(back!, localFontID: 1, fontNameOut: AutoreleasingUnsafeMutablePointer(&name)) == noErr)
        #expect(name == "Sans")
        #expect(CMTextFormatDescriptionGetFontName(back!, localFontID: 2, fontNameOut: AutoreleasingUnsafeMutablePointer(&name))
                == kCMFormatDescriptionError_InvalidParameter)
    }
}

@Suite struct CoreMediaFormatValueTests {
    @Test func contentColorVolume() {
        typealias Volume = CMFormatDescription.Extensions.Value.ContentColorVolume
        let primaries = Volume.ColorPrimaries(x: .init(green: 8500, blue: 6550, red: 35400), y: .init(green: 39850, blue: 2300, red: 14600))
        let volume = Volume(colorPrimaries: primaries, minimumLuminance: 50, maximumLuminance: 10_000_000, averageLuminance: 2_000_000)
        let data = volume.rawValue.propertyListRepresentation as? NSData
        #expect(data.map { hex([UInt8](Data(referencing: $0))) }
                == "3c3421000096190000488a0000aa9b0000fc0800000839000032000000809698008084" + "1e00")
        #expect(Volume(rawValue: volume.rawValue) == volume)
        #expect(hex([UInt8]((Volume(maximumLuminance: 1000).rawValue.propertyListRepresentation as! NSData) as Data)) == "08e8030000")
        #expect(Volume(rawValue: .init(NSString(string: "x"))) == nil)
    }

    @Test func cameraCalibration() {
        typealias Lenses = CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection
        func lens(_ role: String) -> CFDictionary {
            [kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: "ParametricLens", kCMFormatDescriptionCameraCalibration_LensIdentifier: 3,
             kCMFormatDescriptionCameraCalibration_LensDomain: "Color", kCMFormatDescriptionCameraCalibration_LensRole: role,
             kCMFormatDescriptionCameraCalibration_LensDistortions: [0.1, 0.2, 0.3, 0.4],
             kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX: [1, 2, 3],
             kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY: [4, 5, 6],
             kCMFormatDescriptionCameraCalibration_RadialAngleLimit: 1.5,
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrix: Data(count: 48),
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset: 0.5,
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions: ["Width": 640, "Height": 480],
             kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource: "StereoCameraSystemBaseline",
             kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion: [0.01, 0.02, 0.03]] as [CFString: Any]
        }
        let left = Lenses.Calibration(rawValue: lens("Left"))
        #expect(left?.identifier == 3 && left?.role == .left && left?.intrinsicMatrixReferenceDimensions == CGSize(width: 640, height: 480))
        #expect(left?.distortionCoefficients == SIMD4<Float>(0.1, 0.2, 0.3, 0.4))
        #expect(Lenses.Calibration(rawValue: [:] as CFDictionary) == nil)
        #expect(Lenses(rawValue: [lens("Left")] as CFArray) == nil)
        if case .mono(let m)? = Lenses(rawValue: [lens("Mono")] as CFArray) { #expect(m.role == .mono) } else { Issue.record("expected mono") }
        if case .stereo(let l, let r)? = Lenses(rawValue: [lens("Right"), lens("Left")] as CFArray) {
            #expect(l.role == .left && r.role == .right)
        } else {
            Issue.record("expected stereo")
        }
        #expect(Lenses.Calibration(rawValue: left!.rawValue) == left)
    }

    @Test func audioSummary() {
        var summary: CMAudioFormatDescription?
        #expect(CMAudioFormatDescriptionCreateSummary(allocator: nil, formatDescriptionArray: [audioDescription(int16Stereo),
                                                                                              audioDescription(floatMono)] as CFArray,
                                                      flags: 0, formatDescriptionOut: &summary) == noErr)
        let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(summary!)!.pointee
        #expect(asbd.mSampleRate == 48000 && asbd.mChannelsPerFrame == 2 && asbd.mFormatFlags == 9 && asbd.mBytesPerFrame == 8)
        #expect(CMAudioFormatDescriptionCreateSummary(allocator: nil, formatDescriptionArray: [] as CFArray, flags: 0,
                                                      formatDescriptionOut: &summary) == kCMFormatDescriptionError_InvalidParameter)
    }

    @Test func namedValues() {
        #expect(CMFormatDescription.Extensions.Value.LogTransferFunction.appleLog2.rawValue == kCMFormatDescriptionLogTransferFunction_AppleLog2)
        #expect(CMClock.Error.preferredStartTimeNotAvailable.code == Int(kCMClockError_PreferredStartTimeNotAvailable))
        #expect(CMSoundDescriptionFlavor("QuickTimeMovie") == .quickTimeMovie)
        #expect(COREMEDIA_SUPPORTS_GENLOCK_CLOCK == 0)
    }
}

@Suite struct CoreMediaReferenceTests {
    @Test func queuesShareState() throws {
        let queue = try CMSimpleQueue(capacity: 2)
        let same = CMSimpleQueue(referencing: queue)
        #expect(same == queue)
        let element = UnsafeRawPointer(bitPattern: 0x10)!
        try same.enqueue(element)
        #expect(queue.count == 1 && queue.dequeue() == element)

        let buffers = try CMBufferQueue(capacity: 0, handlers: .unsortedSampleBuffers)
        let other = CMBufferQueue(referencing: buffers)
        #expect(other == buffers)
        try other.markEndOfData()
        #expect(buffers.containsEndOfData)
    }

    @Test func timebasesShareState() throws {
        let timebase = try CMTimebase(sourceClock: .hostTimeClock)
        let same = CMTimebase(referencing: timebase)
        #expect(same == timebase)
        try same.setTime(CMTime(value: 5, timescale: 1))
        #expect(timebase.time.seconds >= 5)
        #expect(CMClock(referencing: .hostTimeClock) == .hostTimeClock)
    }

    @Test func audioClockMightDrift() {
        var clock: CMClock?
        #expect(CMAudioClockCreate(allocator: nil, clockOut: &clock) == noErr)
        #expect(clock!.mightDrift(relativeTo: CMClock.hostTimeClock))
        #expect(!CMClock.hostTimeClock.mightDrift(relativeTo: CMClock.hostTimeClock))
        #expect((clock!.time - CMClock.hostTimeClock.time).seconds.magnitude < 1)
    }

    @Test func dispatchSourceTimers() async throws {
        let timebase = try CMTimebase(sourceClock: .hostTimeClock)
        let fired = DispatchSemaphore(value: 0)
        let source = DispatchSource.makeTimerSource(queue: .global())
        source.setEventHandler { fired.signal() }
        source.activate()
        defer { source.cancel() }
        #expect(CMTimebaseAddTimerDispatchSource(timebase, timerSource: source as! DispatchSource) == noErr)
        #expect(CMTimebaseSetTimerDispatchSourceNextFireTime(timebase, timerSource: source as! DispatchSource,
                                                             fireTime: CMTime(value: 1, timescale: 100), flags: 0) == noErr)
        try timebase.setRate(1)
        #expect(fired.wait(timeout: .now() + 5) == .success)
        #expect(CMTimebaseRemoveTimerDispatchSource(timebase, timerSource: source as! DispatchSource) == noErr)
    }
}
