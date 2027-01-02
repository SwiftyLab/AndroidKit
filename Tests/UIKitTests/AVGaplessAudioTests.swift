@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

/// Stands in for Android's AAC encoder: 1024-frame packets after 2112 frames of priming, as Apple's encoder has.
private final class PrimingEncoder: _PacketEncoder {
    let formatDescription: CMFormatDescription?
    let primingFrames = 2112
    private var pending = 2112

    init() throws {
        let asbd = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
                                               mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
        formatDescription = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil,
                                                    magicCookie: _MediaCodecs.esDescriptor(audioSpecificConfig: Data([0x12, 0x08]), bitRate: 64000))
    }

    private func packets(_ count: Int) -> [Data] { (0..<count).map { Data(repeating: UInt8($0 & 0xFF), count: 12) } }

    func encode(interleavedInt16 data: Data, frames: Int) throws -> [Data] {
        pending += frames
        let ready = pending / 1024
        pending -= ready * 1024
        return packets(ready)
    }

    func finish() throws -> [Data] {
        defer { pending = 0 }
        return packets(pending > 0 ? 1 : 0)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVGaplessAudioTests {
    /// One second of 44.1 kHz mono PCM, in tenths, encoded to AAC.
    private func writeSecond(_ type: AVFileType, ext: String) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Gapless-\(UUID().uuidString).\(ext)")
        _MediaCodecs.makeAACEncoder = { _, _, _ in try? PrimingEncoder() }
        defer { _MediaCodecs.makeAACEncoder = nil }
        var asbd = AudioStreamBasicDescription()
        asbd.mSampleRate = 44100; asbd.mFormatID = kAudioFormatLinearPCM
        asbd.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        asbd.mBitsPerChannel = 16; asbd.mChannelsPerFrame = 1; asbd.mFramesPerPacket = 1; asbd.mBytesPerFrame = 2; asbd.mBytesPerPacket = 2
        let format = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
        let writer = try AVAssetWriter(outputURL: url, fileType: type)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
                                                                           AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000],
                                       sourceFormatHint: format)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for part in 0..<10 {
            let buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(Data(count: 8820)), formatDescription: format, numSamples: 4410,
                                            presentationTimeStamp: CMTime(value: Int64(part * 4410), timescale: 44100), packetDescriptions: [])
            #expect(input.append(buffer))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        return url
    }

    @Test(arguments: ["m4a", "mp4"])
    func encodedAudioPlaysForTheFramesWrittenWithoutPrimingOrPadding(ext: String) async throws {
        let url = try await writeSecond(ext == "m4a" ? .m4a : .mp4, ext: ext)
        defer { try? FileManager.default.removeItem(at: url) }
        // iOS writes the same tone as 46 packets: 2112 frames of priming, 44100 played, 892 of padding.
        let bytes = try Data(contentsOf: url)
        #expect((bytes.range(of: Data("iTunSMPB".utf8)) != nil) == (ext == "m4a"))
        #expect((bytes.range(of: Data("elst".utf8)) != nil) == (ext == "mp4"))
        if ext == "m4a" {
            #expect(bytes.range(of: Data(" 00000000 00000840 0000037C 000000000000AC44".utf8)) != nil)
        }
        let asset = AVURLAsset(url: url)
        let second = CMTime(value: 44100, timescale: 44100)
        #expect(try await asset.load(.duration) == second)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let range = try await track.load(.timeRange)
        #expect(range.start == .zero && range.duration == second)
        let segment = try #require(try await track.load(.segments).first)
        #expect(segment.timeMapping.source.start == CMTime(value: 2112, timescale: 44100))
        #expect(segment.timeMapping.target == CMTimeRange(start: .zero, duration: second))

        // The packets come out as stored, all 46, with the priming and padding marked to trim.
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        #expect(reader.startReading())
        var packets = 0
        var played = CMTime.zero
        var first: CMSampleBuffer?
        while let buffer = output.copyNextSampleBuffer() {
            if first == nil { first = buffer }
            packets += buffer.numSamples
            played = played + buffer.outputDuration
        }
        #expect(packets == 46)
        #expect(played == second)
        let start = try #require(first)
        #expect(start.presentationTimeStamp == CMTime(value: -2112, timescale: 44100))
        #expect(start.outputPresentationTimeStamp == .zero)
    }
}
}
