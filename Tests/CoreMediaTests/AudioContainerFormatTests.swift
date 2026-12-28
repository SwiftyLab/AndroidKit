import Foundation
import CoreMedia
import Testing

@Suite struct AudioContainerFormatTests {
    private let aac = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC,
        mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0,
        mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)

    private func roundTrip(_ format: CMFormatDescription, flavor: CMSoundDescriptionFlavor) throws -> CMFormatDescription {
        var encoded: CMBlockBuffer?
        try #require(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(
            allocator: nil, audioFormatDescription: format, flavor: flavor, blockBufferOut: &encoded) == noErr)
        let block = try #require(encoded)
        var decoded: CMFormatDescription?
        try #require(CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionBlockBuffer(
            allocator: nil, bigEndianSoundDescriptionBlockBuffer: block, flavor: flavor,
            formatDescriptionOut: &decoded) == noErr)
        return try #require(decoded)
    }

    @Test func aacAndPCMDescriptionsPreservePacketLayoutAcrossContainers() throws {
        let configuration = Data([0x11, 0x90])
        let encoded = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: configuration)
        for flavor in [CMSoundDescriptionFlavor.isoFamily, .mobile3GPFamily] {
            let audio = try roundTrip(encoded, flavor: flavor)
            #expect(audio.audioStreamBasicDescription == aac)
            #expect(audio.magicCookie == configuration)
        }
        let atom = Data([0, 0, 0, 10, 0x63, 0x6f, 0x6e, 0x66, 0x11, 0x90])
        let wrapped = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: atom)
        for flavor in [CMSoundDescriptionFlavor.quickTimeMovie, .quickTimeMovieV2] {
            let audio = try roundTrip(wrapped, flavor: flavor)
            #expect(audio.audioStreamBasicDescription == aac)
            #expect(audio.magicCookie == atom)
        }
        for rate in [44100.0, 96000.5] {
            let stream = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 6, mFramesPerPacket: 1, mBytesPerFrame: 6,
                mChannelsPerFrame: 2, mBitsPerChannel: 24, mReserved: 0)
            let pcm = try CMFormatDescription(audioStreamBasicDescription: stream, layoutSize: 0, layout: nil, magicCookie: nil)
            let audio = try roundTrip(pcm, flavor: .quickTimeMovie)
            #expect(audio.audioStreamBasicDescription == stream && audio.magicCookie == nil)
            var unsupported: CMBlockBuffer?
            #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(
                allocator: nil, audioFormatDescription: pcm, flavor: .isoFamily, blockBufferOut: &unsupported) != noErr)
            #expect(unsupported == nil)
        }
    }

    @Test func channelLayoutIsCopiedAndComparedWithTheCodecConfiguration() throws {
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = kAudioChannelLayoutTag_Stereo
        let cookie = Data([0x11, 0x90])
        let swift = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: &layout, magicCookie: cookie)
        var stream = aac
        var created: CMAudioFormatDescription?
        let status = cookie.withUnsafeBytes { buffer in
            CMAudioFormatDescriptionCreate(allocator: nil, asbd: &stream, layoutSize: MemoryLayout<AudioChannelLayout>.size,
                layout: &layout, magicCookieSize: buffer.count, magicCookie: buffer.baseAddress,
                extensions: nil, formatDescriptionOut: &created)
        }
        try #require(status == noErr)
        let bridged = try #require(created)
        #expect(swift == bridged)
        layout.mChannelLayoutTag = kAudioChannelLayoutTag_StereoHeadphones
        let headphones = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: &layout, magicCookie: cookie)
        #expect(headphones != swift)
        var size = 0
        let copied = try #require(CMAudioFormatDescriptionGetChannelLayout(swift, sizeOut: &size))
        #expect(copied.pointee.mChannelLayoutTag == kAudioChannelLayoutTag_Stereo)
        #expect(size == MemoryLayout<AudioChannelLayout>.size)
        #expect(CMAudioFormatDescriptionCreate(allocator: nil, asbd: &stream, layoutSize: 1, layout: &layout,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &created) == kCMFormatDescriptionError_InvalidParameter)
    }

    @Test func repeatedExtensionAtomsSurviveQuickTimeImageDescriptionRoundTrip() throws {
        let repeated = [Data([2, 3]), Data([5, 7])]
        let atoms: [String: Any] = ["tags": repeated, "mark": Data([1])]
        let info: [String: Any] = [
            kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: atoms,
            kCMFormatDescriptionExtension_FormatName: "Preview",
            kCMFormatDescriptionExtension_Vendor: "demo"
        ]
        var source: CMFormatDescription?
        try #require(CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_H264, width: 640, height: 360,
            extensions: info as CFDictionary, formatDescriptionOut: &source) == noErr)
        let video = try #require(source)
        var block: CMBlockBuffer?
        try #require(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(
            allocator: nil, videoFormatDescription: video, stringEncoding: 0x0800_0100, flavor: nil, blockBufferOut: &block) == noErr)
        let bytes = try #require(block)
        var decoded: CMFormatDescription?
        try #require(CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionBlockBuffer(
            allocator: nil, bigEndianImageDescriptionBlockBuffer: bytes, stringEncoding: 0x0800_0100,
            flavor: nil, formatDescriptionOut: &decoded) == noErr)
        let image = try #require(decoded)
        #expect(image.dimensions == video.dimensions)
        #expect(CMFormatDescriptionGetExtension(image, extensionKey: kCMFormatDescriptionExtension_FormatName) as? String == "Preview")
        #expect(CMFormatDescriptionGetExtension(image, extensionKey: kCMFormatDescriptionExtension_Vendor) as? String == "demo")
        let fields = try #require(CMFormatDescriptionGetExtension(image,
            extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms) as? [String: Any])
        #expect(fields["tags"] as? [Data] == repeated)
        #expect(fields["mark"] as? Data == Data([1]))
        #expect(image.audioFormatList.isEmpty && image.magicCookie == nil)
        var size = 9
        #expect(CMAudioFormatDescriptionGetChannelLayout(image, sizeOut: &size) == nil && size == 0)
        size = 9
        #expect(CMAudioFormatDescriptionGetMagicCookie(image, sizeOut: &size) == nil && size == 0)
    }
}
