import AVFoundation
import CoreMedia
import Foundation
import Testing

// Step the real offline graph after each enqueue. The async methods can then wait for the
// player's own completion queue without using a timer or an audio device.
private final class SteppedAudioPlayer: AVAudioPlayerNode, @unchecked Sendable {
    var renders: [[Float]] = []

    private func step() {
        guard let engine,
              let output = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 8),
              (try? engine.renderOffline(8, to: output)) == .success,
              let samples = output.floatChannelData?[0] else {
            Issue.record("Unable to render the scheduled audio")
            stop()
            return
        }
        renders.append(Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength))))
    }

    override func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions,
                                 completionHandler: AVAudioNodeCompletionHandler?) {
        super.scheduleBuffer(buffer, at: when, options: options, completionHandler: completionHandler)
        step()
    }

    override func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions,
                                 completionCallbackType type: AVAudioPlayerNodeCompletionCallbackType,
                                 completionHandler: AVAudioPlayerNodeCompletionHandler?) {
        super.scheduleBuffer(buffer, at: when, options: options, completionCallbackType: type, completionHandler: completionHandler)
        step()
    }

    override func scheduleSegment(_ file: AVAudioFile, startingFrame start: AVAudioFramePosition, frameCount count: AVAudioFrameCount,
                                  at when: AVAudioTime?, completionHandler: AVAudioNodeCompletionHandler?) {
        super.scheduleSegment(file, startingFrame: start, frameCount: count, at: when, completionHandler: completionHandler)
        step()
    }

    override func scheduleSegment(_ file: AVAudioFile, startingFrame start: AVAudioFramePosition, frameCount count: AVAudioFrameCount,
                                  at when: AVAudioTime?, completionCallbackType type: AVAudioPlayerNodeCompletionCallbackType,
                                  completionHandler: AVAudioPlayerNodeCompletionHandler?) {
        super.scheduleSegment(file, startingFrame: start, frameCount: count, at: when, completionCallbackType: type,
                              completionHandler: completionHandler)
        step()
    }
}

@Suite struct AVAudioScheduleJourneyTests {
    @Test func asyncPlaybackPreservesFileSegmentsAndCompletionTypes() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(PCMFormat: format, frameCapacity: 4))
        let samples: [Float] = [0.125, 0.25, 0.375, 0.5]
        buffer.frameLength = 4
        for (i, value) in samples.enumerated() { buffer.floatChannelData?[0][i] = value }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let writer = try AVAudioFile(forWriting: url, settings: format.settings)
            try writer.write(from: buffer)
        }
        let file = try AVAudioFile(forReading: url)
        try #require(file.length == 4)
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 8)
        let driver = SteppedAudioPlayer()
        let player: AVAudioPlayerNode = driver
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        defer { engine.stop() }
        player.prepare(withFrameCount: 8)
        try player.playAudio()
        try #require(player.isPlaying)
        await player.scheduleBuffer(buffer)
        await player.scheduleBuffer(buffer, at: nil, options: [])
        let rendered = await player.scheduleBuffer(buffer, completionCallbackType: .dataRendered)
        let played = await player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack)
        #expect(rendered == .dataRendered && played == .dataPlayedBack)
        player.pause()
        #expect(!player.isPlaying)
        try player.playAudio(at: AVAudioTime(sampleTime: engine.manualRenderingSampleTime, atRate: 8000))
        await player.scheduleFile(file, at: nil)
        let consumed = await player.scheduleFile(file, at: nil, completionCallbackType: .dataConsumed)
        await player.scheduleSegment(file, startingFrame: 1, frameCount: 2, at: nil)
        let segment = await player.scheduleSegment(file, startingFrame: 1, frameCount: 2, at: nil, completionCallbackType: .dataRendered)
        #expect(consumed == .dataConsumed && segment == .dataRendered)
        player.scheduleBuffer(buffer, atTime: nil, completionCallbackType: .dataConsumed, completionHandler: nil)
        try #require(driver.renders.count == 9)
        for i in driver.renders.indices {
            let expected = (6...7).contains(i) ? Array(samples[1...2]) : samples
            #expect(driver.renders[i] == expected + Array(repeating: 0, count: 8 - expected.count))
        }
        let node = AVAudioTime(sampleTime: engine.manualRenderingSampleTime, atRate: 8000)
        let local = try #require(player.playerTime(forNodeTime: node))
        #expect(player.nodeTime(forPlayerTime: local)?.sampleTime == node.sampleTime)
        player.reset()
        #expect(!player.isPlaying && player.playerTime(forNodeTime: node) == nil)
    }

    @Test func channelLayoutsSurviveConversionAndFormatDescriptionRoundTrips() throws {
        let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Stereo))
        let clone = AVAudioChannelLayout(layout: layout.layout)
        #expect(layout.channelCount == 2 && clone.layoutTag == kAudioChannelLayoutTag_Stereo)
        #expect(clone.isEqual(layout) && clone.hash == layout.hash)
        let source = AVAudioFormat(standardFormatWithSampleRate: 48000, channelLayout: layout)
        let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24000, interleaved: true, channelLayout: clone)
        let first = AVAudioFormat(cmAudioFormatDescription: source.formatDescription)
        let second = AVAudioFormat(CMAudioFormatDescription: target.formatDescription)
        #expect(first == source && first.hash == source.hash)
        #expect(second == target && second.channelCount == 2)
        source.magicCookie = Data([2, 4, 8])
        #expect(source.magicCookie == Data([2, 4, 8]))
        let converter = try #require(AVAudioConverter(fromFormat: source, toFormat: target))
        #expect(converter.inputFormat === source && converter.outputFormat === target)
        #expect(converter.maximumOutputPacketSize == 4)
        #expect(converter.availableEncodeBitRates == nil && converter.applicableEncodeBitRates == nil)
        #expect(converter.availableEncodeSampleRates == nil && converter.applicableEncodeSampleRates == nil)
        #expect(converter.availableEncodeChannelLayoutTags == nil)
        converter.primeInfo = AVAudioConverterPrimeInfo(leadingFrames: 2, trailingFrames: 3)
        converter.reset()
        #expect(converter.primeInfo.leadingFrames == 2 && converter.primeInfo.trailingFrames == 3)
    }

    @Test func borrowedPCMStorageReflectsChangesWhileCopiesKeepOriginalAudio() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(PCMFormat: format, frameCapacity: 16))
        buffer.frameLength = 8
        buffer.floatChannelData?[0][2] = 0.25
        let saved = try #require(buffer.copy(with: nil) as? AVAudioPCMBuffer)
        let editable = try #require(buffer.mutableCopy(with: nil) as? AVAudioPCMBuffer)
        try buffer.withUnsafeAudioBufferList { list in
            let alias = try #require(AVAudioPCMBuffer(PCMFormat: format, bufferListNoCopy: list))
            #expect(alias.frameCapacity == 8 && alias.frameLength == 8)
            alias.floatChannelData?[0][2] = 0.75
        }
        editable.floatChannelData?[0][2] = 0.5
        #expect(buffer.floatChannelData?[0][2] == 0.75)
        #expect(saved.floatChannelData?[0][2] == 0.25 && editable.floatChannelData?[0][2] == 0.5)
        let packets = AVAudioCompressedBuffer(format: format, packetCapacity: 8)
        #expect(packets.maximumPacketSize == 4 && packets.byteCapacity == 32)
        packets.packetCount = 3
        packets.byteLength = 12
        let copied = try #require(packets.copy(with: nil) as? AVAudioCompressedBuffer)
        let mutable = try #require(packets.mutableCopy(with: nil) as? AVAudioCompressedBuffer)
        #expect(copied.packetCount == 3 && mutable.audioBufferList.pointee.mBuffers.mDataByteSize == 12)
    }

    @Test func audioMixKeepsAnIndependentSnapshotOfTheTrackEnvelope() throws {
        let track = AVMutableAudioMixInputParameters()
        track.trackID = 27
        track.audioTimePitchAlgorithm = AVAudioTimePitchAlgorithm("Spectral")
        track.setVolume(0.75, at: .zero)
        let mix = AVMutableAudioMix(inputParameters: [track])
        track.trackID = 12
        track.audioTimePitchAlgorithm = .varispeed
        let original = try #require(mix.inputParameters.first)
        #expect(original.trackID == 27 && original.audioTimePitchAlgorithm == .spectral)
        let edit = try #require(original.mutableCopy(with: nil) as? AVMutableAudioMixInputParameters)
        #expect(edit.trackID == 27 && edit.audioTimePitchAlgorithm == .spectral)
        var volume: Float = 0
        let found = edit.getVolumeRamp(for: .zero, startVolume: &volume, endVolume: nil, timeRange: nil)
        #expect(found && volume == 0.75)
        #expect(AVAudioSpatializationFormats.monoAndStereo.union(.multichannel) == .monoStereoAndMultichannel)
    }
}
