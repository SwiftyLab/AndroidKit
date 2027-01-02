import Foundation
import CoreMedia
import Testing
@testable import AVFoundation

struct OfflineRenderSceneFlowTests {
    @Test func resettingAConverterAfterAnEmptyStreamAcceptsNewSamples() throws {
        let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let converter = try #require(AVAudioConverter(from: input, to: input))
        let output = try #require(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 2))
        let status = converter.convert(to: output, error: nil) { _, state in
            state.pointee = .endOfStream
            return nil
        }
        #expect(status == .endOfStream)
        #expect(output.frameLength == 0)

        converter.reset()
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 2))
        samples.frameLength = 2
        let channel = try #require(samples.floatChannelData?[0])
        channel[0] = -0.25
        channel[1] = 0.75
        let next = converter.convert(to: output, error: nil) { _, state in
            state.pointee = .haveData
            return samples
        }
        #expect(next == .haveData && output.frameLength == 2)
        #expect(output.floatChannelData?[0][0] == -0.25 && output.floatChannelData?[0][1] == 0.75)
    }

    @Test func consecutiveFileReadsGrowThePlaybackBufferWithoutRepeatingTheFirstSamples() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 5004))
        samples.frameLength = 5004
        let channels = try #require(samples.floatChannelData)
        for i in 0..<5004 {
            channels[0][i] = i < 4 ? 0.125 : 0.375
            channels[1][i] = i < 4 ? -0.125 : -0.375
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100.0, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            ])
            try file.write(from: samples)
        }

        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 5010)
        let file = try AVAudioFile(forReading: url)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
        player.scheduleFile(file, at: nil)
        try engine.start()
        defer { engine.stop() }
        player.play()
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 5010))
        #expect(try engine.renderOffline(4, to: output) == .success)
        #expect(output.floatChannelData?[0][3] == 0.125)
        #expect(output.floatChannelData?[1][3] == -0.125)
        // A bus awaiting a renegotiated format uses the standard stereo rate.
        player._outputFormats.removeValue(forKey: 0)
        #expect(try engine.renderOffline(5002, to: output) == .success)
        let rendered = try #require(output.floatChannelData)
        #expect(rendered[0][0] == 0.375 && rendered[1][0] == -0.375)
        #expect(rendered[0][4999] == 0.375 && rendered[1][4999] == -0.375)
        #expect(rendered[0][5000] == 0 && rendered[1][5000] == 0)
        #expect(engine.manualRenderingSampleTime == 5006)
    }

    @Test func disconnectedInputTapStillAdvancesOnTheOfflineOutputClock() throws {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 32)
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 128, format: nil) { _, _ in }
        defer { input.removeTap(onBus: 0) }
        try engine.start()
        defer { engine.stop() }
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32))
        for sample in [0, 32] {
            #expect(try engine.renderOffline(32, to: output) == .success)
            #expect(input.lastRenderTime?.sampleTime == Int64(sample))
            #expect(output.floatChannelData?[0][0] == 0)
        }
    }

    @Test func anUnknownBoxCodeDoesNotHideTheFollowingValidMovie() throws {
        let header = Data([0, 0, 0, 8, 0x80, 0x81, 0x8F, 0x9F])
        let bytes = header + MP4Builder.movie()
        var reader = _Bytes(bytes)
        let preview = reader.peekType(at: 0)
        let box = reader.nextBox()
        let first = try #require(box)
        #expect(first.typeCode == 0x80818F9F && first.type == preview)
        #expect(first.payload.isEmpty)
        #expect(_MP4Reader.read(data: bytes) != nil)
        let url = try MP4Builder.write(bytes)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(_MP4Reader.read(url: url) == nil)
    }
}
