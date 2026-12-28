import CoreMedia
import Foundation
import Testing

@Suite struct TrackFormatJourneyTests {
    @Test(arguments: [true, false])
    func timedTextRestoresTheStyleAndFlipsTheTextBox(mobile: Bool) throws {
        var ext = CMFormatDescription.Extensions()
        ext[.fontTable] = .fontTable([4: "Sans"])
        ext[.displayFlags] = .textDisplayFlags([.scrollIn, .scrollDirection_rightToLeft])
        ext[.defaultTextBox] = .textRect(top: 20, left: 30, bottom: 60, right: 130)
        if mobile {
            ext[.defaultStyle] = .mobile3GPPTextDefaultStyle(startChar: 0, endChar: 6, localFontID: 4,
                fontFace: [.bold, .underline], fontSize: 18,
                foregroundColor: .mobile3GPPTextColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        } else {
            ext[.defaultStyle] = .qtTextDefaultStyle(startChar: 0, height: 20, ascent: 14, localFontID: 4,
                fontFace: [.bold, .underline], fontSize: 18,
                foregroundColor: .qtTextColor(red: 1, green: 0.5, blue: 0, alpha: 1), defaultFontName: "Sans")
        }
        let track = try CMFormatDescription(mediaType: .text, mediaSubType: mobile ? .mobile3GPP : .qt, extensions: ext)
        let style = try track.defaultStyle()
        #expect(style.localFontID == 4 && style.fontSize == 18)
        #expect(style.bold && !style.italic && style.underline)
        #expect(style.colorComponents[0] == 1 && style.colorComponents[2] == 0 && style.colorComponents[3] == 1)
        let expectedGreen = mobile ? 128.0 / 255.0 : 32768.0 / 65535.0
        #expect(abs(style.colorComponents[1] - expectedGreen) < 0.00001)
        #expect(try track.fontName(localFontID: style.localFontID) == "Sans")
        #expect(try track.displayFlags().scrollDirection == .scrollDirection_rightToLeft)
        let top = try track.defaultTextBox(originIsAtTopLeft: true, heightOfTextTrack: 240)
        let bottom = try track.defaultTextBox(originIsAtTopLeft: false, heightOfTextTrack: 240)
        #expect(top == CGRect(x: 30, y: 20, width: 100, height: 40))
        #expect(bottom == CGRect(x: 30, y: 180, width: 100, height: 40))
    }

    @Test func videoPresentationUsesTheApertureBeforeCorrectingPixelAspect() throws {
        var ext = CMFormatDescription.Extensions()
        ext[.cleanAperture] = .cleanAperture(width: (1200, 2), height: (800, 2), horizontalOffet: (4, 2), verticalOffset: (0, 1))
        ext[.pixelAspectRatio] = .pixelAspectRatio(horizontalSpacing: 4, verticalSpacing: 3)
        let track = try CMFormatDescription(videoCodecType: .h264, width: 640, height: 480, extensions: ext)
        #expect(CMFormatDescriptionGetTypeID() == CMFormatDescription.typeID)
        #expect(CMFormatDescriptionGetMediaSubType(track) == kCMVideoCodecType_H264)
        #expect(CMFormatDescriptionGetExtensions(track)?.count == 2)
        let aperture = CMVideoFormatDescriptionGetCleanAperture(track, originIsAtTopLeft: true)
        #expect(aperture == CGRect(x: 22, y: 40, width: 600, height: 400))
        let display = CMVideoFormatDescriptionGetPresentationDimensions(track, usePixelAspectRatio: true, useCleanAperture: true)
        #expect(display == CGSize(width: 800, height: 400))
        #expect(track.presentationDimensions(usePixelAspectRatio: false, useCleanAperture: false) == CGSize(width: 640, height: 480))
        let sharedKeys = CMFormatDescription.extensionKeysCommonWithImageBuffers
        #expect(sharedKeys.contains(.cleanAperture) && sharedKeys.contains(.pixelAspectRatio))
        let copy = CMFormatDescription(referencing: track)
        #expect(Set([copy, track]).count == 1)
        let plain = try CMFormatDescription(videoCodecType: .h264, width: 640, height: 480)
        let keys = [kCMFormatDescriptionExtension_CleanAperture, kCMFormatDescriptionExtension_PixelAspectRatio] as NSArray
        #expect(CMFormatDescriptionEqualIgnoringExtensionKeys(track, otherFormatDescription: plain,
            extensionKeysToIgnore: keys, sampleDescriptionExtensionAtomKeysToIgnore: nil))
        #expect(throws: (any Error).self) { try CMFormatDescription(videoCodecType: .h264, width: -1, height: 480) }
        #expect(throws: (any Error).self) { try CMFormatDescription(hevcParameterSets: []) }
    }

    @Test func timeCodeAndTransportDescriptorsAgreeAcrossInterfaces() throws {
        let mux = try CMFormatDescription(muxedStreamType: .mpeg2Transport)
        var recreated: CMMuxedFormatDescription?
        let status = CMMuxedFormatDescriptionCreate(allocator: nil, muxType: CMFormatDescriptionGetMediaSubType(mux),
            extensions: nil, formatDescriptionOut: &recreated)
        #expect(status == noErr && recreated == mux)
        let metadata = try CMFormatDescription(metadataFormatType: .boxed)
        #expect(metadata.mediaType == .metadata && CMFormatDescriptionGetMediaSubType(metadata) == kCMMetadataFormatType_Boxed)
        let duration = CMTime(value: 1001, timescale: 30000)
        var result: CMTimeCodeFormatDescription?
        let code = CMTimeCodeFormatDescriptionCreate(allocator: nil, timeCodeFormatType: kCMTimeCodeFormatType_TimeCode32,
            frameDuration: duration, frameQuanta: 30, flags: 1, extensions: nil, formatDescriptionOut: &result)
        try #require(code == noErr)
        let clock = try #require(result)
        #expect(CMTimeCodeFormatDescriptionGetFrameQuanta(clock) == 30)
        #expect(CMTimeCodeFormatDescriptionGetTimeCodeFlags(clock) == CMFormatDescription.TimeCode.Flag.dropFrame.rawValue)
        #expect(clock.frameDuration == duration)
        #expect(throws: (any Error).self) {
            try CMFormatDescription(timeCodeFormatType: .timeCode32, frameDuration: .invalid, frameQuanta: 30, flags: [])
        }
    }
}
