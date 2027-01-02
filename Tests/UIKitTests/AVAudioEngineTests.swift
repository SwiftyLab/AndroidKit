import Testing
import Foundation
import CoreMedia
import UIKitPlatform
@testable import AVFoundation

// AVFAudio's formats, buffers, files, engine and players: PCM written and read back here, and the engine run in
// offline manual rendering mode so its output can be checked sample by sample.

private func temporaryURL(_ ext: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("avaudio-\(UUID().uuidString).\(ext)")
}

/// A mono float buffer holding `values`.
private func buffer(_ values: [Float], sampleRate: Double = 44100, channels: AVAudioChannelCount = 1) -> AVAudioPCMBuffer {
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(values.count))!
    buffer.frameLength = AVAudioFrameCount(values.count)
    for c in 0..<Int(channels) {
        for (i, v) in values.enumerated() { buffer.floatChannelData![c][i] = v }
    }
    return buffer
}

/// Waits up to a second for something a background queue does (completion handlers and taps run there, as on iOS).
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(nanoseconds: 5_000_000) }
}

private func samples(_ buffer: AVAudioPCMBuffer, channel: Int = 0) -> [Float] {
    (0..<Int(buffer.frameLength)).map { buffer.floatChannelData![channel][$0] }
}

/// A value shared with a background queue.
private final class Locked<T>: @unchecked Sendable {
    private var stored: T
    private let lock = NSLock()
    init(_ value: T) { stored = value }
    var value: T { lock.withLock { stored } }
    func set(_ value: T) { lock.withLock { stored = value } }
    func update(_ body: (inout T) -> Void) { lock.withLock { body(&stored) } }
}

@Suite struct AVAudioFormatTests {
    @Test func standardFormat() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        #expect(format.isStandard)
        #expect(format.commonFormat == .pcmFormatFloat32)
        #expect(format.sampleRate == 48000)
        #expect(format.channelCount == 2)
        #expect(!format.isInterleaved)
        let d = format.streamDescription.pointee
        #expect(d.mFormatID == kAudioFormatLinearPCM)
        #expect(d.mBytesPerFrame == 4)
        #expect(d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0)
    }

    @Test func settingsRoundTrip() {
        let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 22050, channels: 1, interleaved: true)!
        let settings = format.settings
        #expect((settings[AVFormatIDKey] as? NSNumber)?.uint32Value == kAudioFormatLinearPCM)
        #expect((settings[AVLinearPCMBitDepthKey] as? NSNumber)?.intValue == 16)
        let again = AVAudioFormat(settings: settings)!
        #expect(again == format)
        #expect(again.commonFormat == .pcmFormatInt16)
    }

    @Test func formatDescriptionBridges() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let description = format.formatDescription
        #expect(CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee.mSampleRate == 44100)
        #expect(AVAudioFormat(formatDescription: description) == format)
    }

    @Test func pcmBufferCapacityAndLength() {
        let format = AVAudioFormat(commonFormat: .pcmFormatInt32, sampleRate: 8000, channels: 2, interleaved: true)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 100)!
        #expect(buffer.frameCapacity == 100)
        #expect(buffer.frameLength == 0)
        #expect(buffer.stride == 2)
        #expect(buffer.int32ChannelData != nil && buffer.floatChannelData == nil)
        buffer.frameLength = 10
        #expect(buffer.audioBufferList.pointee.mBuffers.mDataByteSize == 80)
    }
}

@Suite struct AVAudioFileTests {
    @Test(arguments: ["wav", "aif", "caf"])
    func writesAndReadsPCM(ext: String) throws {
        let url = temporaryURL(ext)
        defer { try? FileManager.default.removeItem(at: url) }
        let values: [Float] = (0..<1000).map { Float(sin(Double($0) / 10)) * 0.5 }
        do {
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0,
                                           AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]
            let file = try AVAudioFile(forWriting: url, settings: settings)
            try file.write(from: buffer(values, sampleRate: 16000))
            #expect(file.length == 1000)
        }
        let file = try AVAudioFile(forReading: url)
        #expect(file.length == 1000)
        #expect(file.fileFormat.sampleRate == 16000)
        #expect(file.fileFormat.streamDescription.pointee.mBitsPerChannel == 16)
        #expect(file.processingFormat.commonFormat == .pcmFormatFloat32)
        let read = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2000)!
        try file.read(into: read)
        #expect(read.frameLength == 1000)
        let back = samples(read)
        #expect(zip(back, values).allSatisfy { abs($0 - $1) < 0.001 })
        #expect(file.framePosition == 1000)
    }

    @Test func seeksAndReadsInParts() throws {
        let url = temporaryURL("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let values: [Float] = (0..<100).map { Float($0) / 200 }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0,
                                                                  AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
                                                                  AVLinearPCMIsFloatKey: true])
            try file.write(from: buffer(values, sampleRate: 8000))
        }
        let file = try AVAudioFile(forReading: url)
        file.framePosition = 40
        let part = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 100)!
        try file.read(into: part, frameCount: 10)
        #expect(samples(part) == Array(values[40..<50]))
    }

    @Test func missingFileThrows() {
        #expect(throws: (any Error).self) { try AVAudioFile(forReading: URL(fileURLWithPath: "/nonexistent/x.wav")) }
    }
}

@Suite struct AVAudioEngineTests {
    private func offlineEngine(sampleRate: Double = 44100, channels: AVAudioChannelCount = 1) throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!,
                                             maximumFrameCount: 4096)
        return engine
    }

    @Test func playerNodeRendersScheduledBuffer() async throws {
        let engine = try offlineEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let done = Locked(false)
        player.scheduleBuffer(buffer([0.25, 0.5, -0.5, 1]), completionHandler: { done.set(true) })
        try engine.start()
        player.play()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 8)!
        #expect(try engine.renderOffline(8, to: out) == .success)
        #expect(samples(out) == [0.25, 0.5, -0.5, 1, 0, 0, 0, 0])
        #expect(engine.manualRenderingSampleTime == 8)
        await eventually { done.value }
        #expect(done.value)
        #expect(player.lastRenderTime != nil)
        engine.stop()
    }

    @Test func mixerSumsAndAppliesVolume() throws {
        let engine = try offlineEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let a = AVAudioPlayerNode(), b = AVAudioPlayerNode()
        engine.attach(a)
        engine.attach(b)
        engine.connect(a, to: engine.mainMixerNode, format: format)
        engine.connect(b, to: engine.mainMixerNode, format: format)
        b.volume = 0.5
        a.scheduleBuffer(buffer([0.1, 0.1]))
        b.scheduleBuffer(buffer([0.4, 0.4]))
        try engine.start()
        a.play()
        b.play()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 2)!
        _ = try engine.renderOffline(2, to: out)
        #expect(samples(out).allSatisfy { abs($0 - 0.3) < 1e-6 })
        engine.mainMixerNode.outputVolume = 0
        a.scheduleBuffer(buffer([0.1]))
        _ = try engine.renderOffline(1, to: out)
        #expect(samples(out) == [0])
    }

    @Test func loopingBufferRepeats() throws {
        let engine = try offlineEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!)
        player.scheduleBuffer(buffer([1, 2]), at: nil, options: .loops)
        try engine.start()
        player.play()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 5)!
        _ = try engine.renderOffline(5, to: out)
        #expect(samples(out) == [1, 2, 1, 2, 1])
    }

    @Test func sourceNodeAndTap() async throws {
        let engine = try offlineEngine()
        var phase: Float = 0
        let source = AVAudioSourceNode { _, _, frameCount, list -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for frame in 0..<Int(frameCount) {
                phase += 1
                for b in buffers { b.mData!.assumingMemoryBound(to: Float.self)[frame] = phase / 100 }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!)
        let tapped = Locked([Float]())
        // Taps hand over buffers of the size asked for, though not smaller than 64 frames.
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 64, format: nil) { buffer, _ in
            let values = samples(buffer)
            tapped.update { $0 += values }
        }
        try engine.start()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 64)!
        _ = try engine.renderOffline(4, to: out)
        #expect(samples(out).map { ($0 * 100).rounded() } == [1, 2, 3, 4])
        _ = try engine.renderOffline(60, to: out)
        await eventually { tapped.value.count >= 64 }
        #expect(tapped.value.count == 64)
        #expect(tapped.value.prefix(5).map { ($0 * 100).rounded() } == [1, 2, 3, 4, 5])
        engine.mainMixerNode.removeTap(onBus: 0)
    }

    @Test func resamplesToTheOutputRate() throws {
        let engine = try offlineEngine(sampleRate: 48000)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!)
        player.scheduleBuffer(buffer([Float](repeating: 0.5, count: 100), sampleRate: 24000))
        try engine.start()
        player.play()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 300)!
        _ = try engine.renderOffline(300, to: out)
        let rendered = samples(out)
        // 100 frames at 24 kHz last 200 frames at 48 kHz.
        #expect(rendered[10..<190].allSatisfy { abs($0 - 0.5) < 1e-4 })
        #expect(rendered[210...].allSatisfy { $0 == 0 })
    }

    @Test func connectionPoints() throws {
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        #expect(engine.attachedNodes.contains(player))
        engine.connect(player, to: engine.mainMixerNode, format: nil)
        let point = engine.outputConnectionPoints(for: player, outputBus: 0)
        #expect(point.count == 1 && point.first?.node === engine.mainMixerNode)
        #expect(engine.inputConnectionPoint(for: engine.mainMixerNode, inputBus: 0)?.node === player)
        engine.disconnectNodeOutput(player)
        #expect(engine.outputConnectionPoints(for: player, outputBus: 0).isEmpty)
        engine.detach(player)
        #expect(!engine.attachedNodes.contains(player))
    }

    @Test func playsFileThroughPlayerNode() throws {
        let url = temporaryURL("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100.0,
                                                                  AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
                                                                  AVLinearPCMIsFloatKey: true])
            try file.write(from: buffer([0.125, 0.25, 0.375]))
        }
        let engine = try offlineEngine()
        let file = try AVAudioFile(forReading: url)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
        player.scheduleFile(file, at: nil)
        try engine.start()
        player.play()
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4)!
        _ = try engine.renderOffline(4, to: out)
        #expect(samples(out) == [0.125, 0.25, 0.375, 0])
    }
}

@Suite(.serialized) struct AVAudioPlayerTests {
    @Test func loadsAndReportsDuration() throws {
        let url = temporaryURL("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0,
                                                                  AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
            try file.write(from: buffer([Float](repeating: 0.1, count: 4000), sampleRate: 8000))
        }
        let player = try AVAudioPlayer(contentsOf: url)
        #expect(abs(player.duration - 0.5) < 1e-9)
        #expect(player.numberOfChannels == 1)
        #expect(player.prepareToPlay())
        player.currentTime = 0.25
        #expect(abs(player.currentTime - 0.25) < 0.01)
        let fromData = try AVAudioPlayer(data: Data(contentsOf: url))
        #expect(abs(fromData.duration - 0.5) < 1e-9)
    }

    @Test func rejectsGarbage() {
        #expect(throws: (any Error).self) { try AVAudioPlayer(data: Data([1, 2, 3, 4])) }
    }

    @Test func channelAssignmentsRouteTheFileToThePortsChannels() async throws {
        let url = temporaryURL("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0,
                                                                  AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16])
            try file.write(from: buffer([Float](repeating: 0.1, count: 400), sampleRate: 8000, channels: 2))
        }
        let player = try AVAudioPlayer(contentsOf: url)
        #expect(player.channelAssignments == nil)
        let port = "7"
        let channels = (1...4).map { AVAudioSessionChannelDescription(channelName: "Out \($0)", owningPortUID: port, channelNumber: $0) }
        // The file's first channel on the port's fourth, its second on the port's second.
        player.channelAssignments = [channels[3], channels[1]]
        #expect(player.channelAssignments?.map(\.channelNumber) == [4, 2])
        #expect(player._route == _ChannelRoute(assigning: [channels[3], channels[1]]))
        #expect(player._route?.deviceID == 7)
        #expect(player._route?.sources == [nil, 1, nil, 0])
        // A count other than the file's channels plays as usual.
        player.channelAssignments = [channels[0]]
        #expect(player._route == nil)
        player.channelAssignments = [channels[0], channels[1]]
        let finished = Locked(false)
        player._onFinish = { finished.set(true) }
        #expect(player.play())
        await eventually { finished.value }
        #expect(finished.value)
    }

    @Test func routesKeepOnePortAndReplicate() {
        let a = AVAudioSessionChannelDescription(channelName: "A 1", owningPortUID: "3", channelNumber: 1)
        let b = AVAudioSessionChannelDescription(channelName: "A 3", owningPortUID: "3", channelNumber: 3)
        let other = AVAudioSessionChannelDescription(channelName: "B 2", owningPortUID: "9", channelNumber: 2)
        let speech = _ChannelRoute(replicatingTo: [a, other, b])
        #expect(speech?.deviceID == 3)
        #expect(speech?.sources == [0, nil, 0])
        // A port that isn't one of Android's devices plays on the system's output.
        let builtIn = AVAudioSessionChannelDescription(channelName: "Speaker 1", owningPortUID: "builtInSpeaker", channelNumber: 1)
        #expect(_ChannelRoute(assigning: [builtIn])?.deviceID == nil)
        #expect(_ChannelRoute(assigning: []) == nil)
    }

    @Test func recorderWritesAFile() async throws {
        let url = temporaryURL("caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let recorder = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0,
                                                                AVNumberOfChannelsKey: 1])
        #expect(recorder.prepareToRecord())
        #expect(recorder.record())
        #expect(recorder.isRecording)
        // The microphone can take a while to deliver its first buffer on a busy device.
        let deadline = Date().addingTimeInterval(5)
        while recorder.currentTime <= 0 && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(recorder.currentTime > 0)
        recorder.stop()
        #expect(!recorder.isRecording)
        let file = try AVAudioFile(forReading: url)
        #expect(file.fileFormat.sampleRate == 16000)
        #expect(file.length > 0)
    }
}
