@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AudioEncodingAndMixTests {
    private func buffer(channels: AVAudioChannelCount, frames: AVAudioFrameCount = 8) throws -> AVAudioPCMBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: channels))
        let memory = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        memory.frameLength = frames
        return memory
    }

    @Test func quadriphonicDownmixKeepsStereoPairsAndFillsUnmappedPlanesWithSilence() throws {
        let source = try buffer(channels: 4)
        let target = try buffer(channels: 2)
        let input = try #require(source.floatChannelData)
        let output = try #require(target.floatChannelData)
        #expect(source._planes == 4 && target._planes == 2)
        for frame in 0..<8 {
            input[0][frame] = 0.75
            input[1][frame] = -0.25
            input[2][frame] = 0.25
            input[3][frame] = -0.75
        }
        let converter = try #require(AVAudioConverter(from: source.format, to: target.format))
        converter.downmix = true
        try converter.convert(to: target, from: source)
        #expect(output[0][7] == 0.5 && output[1][7] == -0.5)
        converter.channelMap = [3]
        try converter.convert(to: target, from: source)
        #expect(output[0][0] == -0.75 && output[1][0] == 0)
        converter.channelMap = [1, 4]
        try converter.convert(to: target, from: source)
        #expect(output[0][0] == -0.25 && output[1][0] == 0)
        let mono = try buffer(channels: 1)
        let average = try #require(AVAudioConverter(from: source.format, to: mono.format))
        average.downmix = true
        try average.convert(to: mono, from: source)
        let mixed = try #require(mono.floatChannelData)
        #expect(mixed[0][0] == 0)
        source._copyFrames(from: target, at: 2, to: 1, count: 4)
        #expect(input[0][1] == -0.25 && input[1][1] == 0)
        #expect(input[2][1] == 0 && input[3][4] == 0)
        #expect(input[2][0] == 0.25 && input[3][5] == -0.75)
        let expand = try #require(AVAudioConverter(from: target.format, to: source.format))
        try expand.convert(to: source, from: target)
        #expect(input[2][0] == 0 && input[3][5] == 0)
    }

    @Test func volumeRampsAndSingleChangesFollowTheTimelineOfAnIndependentMix() throws {
        let controls = AVMutableAudioMixInputParameters()
        let start = CMTime(value: 1, timescale: 1)
        controls.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1,
                               timeRange: CMTimeRange(start: start, duration: CMTime(value: 2, timescale: 1)))
        controls.setVolume(0.25, at: CMTime(value: 5, timescale: 1))
        let mix = AVMutableAudioMix(inputParameters: [controls])
        let frozen = try #require(mix.inputParameters.first)
        controls.setVolume(0, at: CMTime(value: 4, timescale: 1))
        func ramp(_ parameters: AVAudioMixInputParameters, at seconds: Int64) -> (Float, Float, CMTimeRange)? {
            var first: Float = -1, last: Float = -1, range = CMTimeRange.invalid
            guard parameters.getVolumeRamp(for: CMTime(value: seconds, timescale: 1), startVolume: &first,
                                           endVolume: &last, timeRange: &range) else { return nil }
            return (first, last, range)
        }
        #expect(ramp(frozen, at: 0) == nil)
        let rising = try #require(ramp(frozen, at: 2))
        #expect(rising.0 == 0 && rising.1 == 1 && rising.2.start == start && rising.2.duration.seconds == 2)
        #expect(ramp(controls, at: 4)?.0 == 0)
        #expect(ramp(frozen, at: 6)?.0 == 0.25 && ramp(frozen, at: 6)?.1 == 0.25)
    }

    @Test func eightBitWaveUsesUnsignedSilenceAndRoundTripsBothPolarities() throws {
        let input = try buffer(channels: 1, frames: 4)
        let samples = try #require(input.floatChannelData)
        samples[0][0] = -1
        samples[0][1] = 0
        samples[0][2] = 1
        samples[0][3] = 0
        let path = _AudioCodec.temporaryURL("wav")
        defer { try? FileManager.default.removeItem(at: path) }
        let writer = try AVAudioFile(forWriting: path, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 8
        ])
        try writer.write(from: input)
        writer.close()
        let data = try Data(contentsOf: path)
        #expect(Array(data.suffix(4)) == [1, 128, 255, 128])
        let reader = try AVAudioFile(forReading: path)
        defer { reader.close() }
        let output = try buffer(channels: 1, frames: 4)
        try reader.read(into: output)
        let values = try #require(output.floatChannelData)
        #expect(values[0][0] < -0.99 && values[0][2] > 0.99)
        #expect(values[0][1] == 0 && values[0][3] == 0)
    }

    #if os(Android)
    @Test func offlineAACEncodingProducesADTSFramesAndAPlayableMPEG4Track() throws {
        let input = try buffer(channels: 1, frames: 8192)
        let samples = try #require(input.floatChannelData)
        for frame in 0..<Int(input.frameLength) {
            samples[0][frame] = frame == 2048 ? 0.5 : 0
        }
        for ext in ["aac", "m4a"] {
            let url = _AudioCodec.temporaryURL(ext)
            defer { try? FileManager.default.removeItem(at: url) }
            let writer = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue, AVEncoderBitRatePerChannelKey: 64_000
            ])
            try writer.write(from: input)
            writer.close()
            let bytes = try Data(contentsOf: url)
            try #require(bytes.count > 8)
            if ext == "aac" {
                #expect(bytes[0] == 0xff && bytes[1] == 0xf1)
                #expect((bytes[2] >> 2) & 0x0f == 3)
            } else {
                #expect(String(decoding: bytes[4..<8], as: UTF8.self) == "ftyp")
                let decoded = try AVAudioFile(forReading: url)
                defer { decoded.close() }
                #expect(decoded.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC)
                #expect(decoded.processingFormat.sampleRate == 48_000 && decoded.processingFormat.channelCount == 1)
                let output = try buffer(channels: 1, frames: 4096)
                try decoded.read(into: output)
                #expect(output.frameLength == 4096)
            }
        }
    }
    #endif
}
}
