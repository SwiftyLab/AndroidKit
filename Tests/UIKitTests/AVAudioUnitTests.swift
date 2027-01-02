import Testing
import Foundation
import CoreMedia
import UIKitPlatform
@testable import AVFoundation

// AVFAudio's effect units, converter and sample-buffer renderer, checked by rendering offline.

private func mono(_ values: [Float], sampleRate: Double = 44100) -> AVAudioPCMBuffer {
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, values.count)))!
    buffer.frameLength = AVAudioFrameCount(values.count)
    for (i, v) in values.enumerated() { buffer.floatChannelData![0][i] = v }
    return buffer
}

private func values(_ buffer: AVAudioPCMBuffer) -> [Float] {
    (0..<Int(buffer.frameLength)).map { buffer.floatChannelData![0][$0] }
}

private func sine(_ frequency: Double, frames: Int, sampleRate: Double = 44100, amplitude: Float = 0.5) -> [Float] {
    (0..<frames).map { amplitude * Float(sin(2 * Double.pi * frequency * Double($0) / sampleRate)) }
}

private func rms(_ v: ArraySlice<Float>) -> Float {
    (v.reduce(0) { $0 + $1 * $1 } / Float(max(1, v.count))).squareRoot()
}

/// Plays `input` through `unit` into an offline engine and returns `frames` rendered frames.
private func render(_ input: [Float], through unit: AVAudioNode, frames: Int) throws -> [Float] {
    let engine = AVAudioEngine()
    let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    let player = AVAudioPlayerNode()
    engine.attach(player)
    engine.attach(unit)
    engine.connect(player, to: unit, format: format)
    engine.connect(unit, to: engine.mainMixerNode, format: format)
    player.scheduleBuffer(mono(input))
    try engine.start()
    player.play()
    var out: [Float] = []
    let chunk = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 1024)!
    while out.count < frames {
        _ = try engine.renderOffline(AVAudioFrameCount(min(1024, frames - out.count)), to: chunk)
        out += values(chunk)
    }
    engine.stop()
    return out
}

@Suite struct AVAudioUnitEffectTests {
    @Test func bypassedEffectsPassAudioThrough() throws {
        let input = sine(440, frames: 2048)
        for unit in [AVAudioUnitEQ(numberOfBands: 2), AVAudioUnitReverb(), AVAudioUnitDelay(), AVAudioUnitDistortion()] as [AVAudioUnitEffect] {
            unit.bypass = true
            let out = try render(input, through: unit, frames: 2048)
            #expect(zip(out, input).allSatisfy { abs($0 - $1) < 1e-5 }, "\(unit.name)")
        }
    }

    @Test func equalizerBandsShapeTheSpectrum() throws {
        let eq = AVAudioUnitEQ(numberOfBands: 1)
        #expect(eq.bands.count == 1 && eq.bands[0].bypass)
        #expect(AVAudioUnitEQ().bands.count == 16)
        eq.bands[0].filterType = .lowPass
        eq.bands[0].frequency = 500
        eq.bands[0].bypass = false
        let low = try render(sine(100, frames: 8192), through: eq, frames: 8192)
        let high = try render(sine(8000, frames: 8192), through: eq, frames: 8192)
        #expect(rms(low[4096...]) > 0.3)
        #expect(rms(high[4096...]) < 0.02)

        // The global gain scales everything.
        let gained = AVAudioUnitEQ(numberOfBands: 0)
        gained.globalGain = -6
        let half = try render(sine(440, frames: 4096), through: gained, frames: 4096)
        #expect(abs(rms(half[1024...]) / rms(sine(440, frames: 4096)[1024...]) - 0.501) < 0.01)
    }

    @Test func unitsStartWithTheSettingsTheyHaveOnIOS() {
        // Measured on the iOS simulator.
        let reverb = AVAudioUnitReverb(), delay = AVAudioUnitDelay(), distortion = AVAudioUnitDistortion()
        #expect(reverb.wetDryMix == 0.5)
        #expect(delay.delayTime == 1 && delay.feedback == 50 && delay.lowPassCutoff == 15000 && delay.wetDryMix == 50)
        #expect(distortion.preGain == -0.9 && distortion.wetDryMix == 44.6)
        let sixteen = AVAudioUnitEQ().bands.map(\.frequency)
        let expected: [Float] = [40, 57.79931, 83.519005, 120.683525, 174.38562, 251.9842, 364.11285, 526.1368, 760.2586,
                                 1098.5605, 1587.401, 2293.767, 3314.454, 4789.329, 6920.4976, 10000]
        #expect(zip(sixteen, expected).allSatisfy { abs($0 - $1) / $1 < 1e-5 })
        #expect(AVAudioUnitEQ(numberOfBands: 2).bands.map(\.frequency).elementsEqual([40, 57.79931]) { abs($0 - $1) < 1e-3 })
        // More than 16 bands: the first 8 keep their places, the rest spread out to 10 kHz.
        let seventeen = AVAudioUnitEQ(numberOfBands: 17).bands.map(\.frequency)
        #expect(abs(seventeen[7] - 526.1368) < 1e-3 && abs(seventeen[8] - 632.4555) < 1e-3 && abs(seventeen[16] - 10000) < 0.01)
        #expect(AVAudioUnitEQ(numberOfBands: 4).bands.allSatisfy { $0.bypass && $0.bandwidth == 0.5 && $0.gain == 0 && $0.filterType == .parametric })
    }

    @Test func delayRepeatsAfterItsTime() throws {
        let delay = AVAudioUnitDelay()
        delay.delayTime = 0.01
        delay.feedback = 0
        delay.wetDryMix = 100
        delay.lowPassCutoff = 22000
        var click = [Float](repeating: 0, count: 2048)
        click[0] = 1
        let out = try render(click, through: delay, frames: 2048)
        let echo = out.indices.max { abs(out[$0]) < abs(out[$1]) }!
        #expect(abs(echo - 441) <= 1)
        #expect(abs(out[0]) < 0.01)
    }

    @Test func reverbTailOutlastsTheSound() throws {
        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.largeHall)
        reverb.wetDryMix = 100
        var burst = sine(440, frames: 2048)
        burst += [Float](repeating: 0, count: 22050)
        let out = try render(burst, through: reverb, frames: burst.count)
        #expect(rms(out[8000..<12000]) > 0.001)
    }

    @Test func distortionAddsHarmonicsAndClips() throws {
        let distortion = AVAudioUnitDistortion()
        distortion.loadFactoryPreset(.drumsBitBrush)
        distortion.wetDryMix = 100
        distortion.preGain = 20
        let out = try render(sine(440, frames: 4096, amplitude: 0.9), through: distortion, frames: 4096)
        #expect(out.allSatisfy { $0.isFinite && abs($0) <= 1.0001 })
        #expect(zip(out, sine(440, frames: 4096, amplitude: 0.9)).contains { abs($0 - $1) > 0.05 })
    }

    @Test func varispeedChangesLength() throws {
        let varispeed = AVAudioUnitVarispeed()
        varispeed.rate = 2
        let out = try render([Float](repeating: 0.5, count: 2000), through: varispeed, frames: 2000)
        // Twice as fast: the 2000 frames are done in about 1000.
        #expect(out[10..<990].allSatisfy { abs($0 - 0.5) < 1e-3 })
        #expect(out[1010...].allSatisfy { abs($0) < 1e-3 })
        varispeed.rate = 10
        #expect(varispeed.rate == 4)
    }

    @Test func timePitchKeepsTheLengthAtUnitRate() throws {
        let timePitch = AVAudioUnitTimePitch()
        timePitch.pitch = 1200
        let input = sine(220, frames: 16384)
        let out = try render(input, through: timePitch, frames: 16384)
        #expect(out.allSatisfy { $0.isFinite })
        #expect(rms(out[8192..<12288]) > 0.1)
        // An octave up crosses zero about twice as often.
        let crossings = { (v: ArraySlice<Float>) in zip(v, v.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count }
        let ratio = Double(crossings(out[4096..<12288])) / Double(crossings(input[4096..<12288]))
        #expect(ratio > 1.7 && ratio < 2.3)
    }
}

@Suite struct AVAudioConverterTests {
    @Test func convertsSampleFormatsAndChannels() throws {
        let from = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 8000, channels: 1, interleaved: true)!
        let to = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 2)!
        let converter = try #require(AVAudioConverter(from: from, to: to))
        let input = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: 4)!
        input.frameLength = 4
        for (i, v) in [Int16(0), 16384, -16384, 32767].enumerated() { input.int16ChannelData![0][i] = v }
        let output = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: 4)!
        try converter.convert(to: output, from: input)
        #expect(output.frameLength == 4)
        for c in 0..<2 {
            let got = (0..<4).map { output.floatChannelData![c][$0] }
            #expect(zip(got, [0, 0.5, -0.5, 0.99997]).allSatisfy { abs($0 - $1) < 1e-4 })
        }
        // The simple form doesn't change rates.
        let faster = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        let resampler = try #require(AVAudioConverter(from: to, to: faster))
        #expect(throws: (any Error).self) { try resampler.convert(to: AVAudioPCMBuffer(pcmFormat: faster, frameCapacity: 8)!, from: output) }
        // Only linear PCM.
        let aac = AVAudioFormat(settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1])
        if let aac { #expect(AVAudioConverter(from: to, to: aac) == nil) }
    }

    @Test func resamplesAStream() throws {
        let from = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        let to = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        let converter = try #require(AVAudioConverter(from: from, to: to))
        let source = sine(1000, frames: 4800, sampleRate: 48000)
        var offset = 0
        var collected: [Float] = []
        let output = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: 256)!
        var status = AVAudioConverterOutputStatus.haveData
        var rounds = 0
        while status != .endOfStream && rounds < 100 {
            rounds += 1
            status = converter.convert(to: output, error: nil) { count, inputStatus in
                guard offset < source.count else {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                let n = min(Int(count), source.count - offset)
                let chunk = mono(Array(source[offset..<offset + n]), sampleRate: 48000)
                offset += n
                inputStatus.pointee = .haveData
                return chunk
            }
            collected += values(output)
        }
        #expect(status == .endOfStream)
        // A third as many frames, at the same level.
        #expect(abs(collected.count - 1600) <= 16)
        let expected = sine(1000, frames: 1600, sampleRate: 16000)
        #expect(abs(rms(collected[200..<1400]) - rms(expected[200..<1400])) < 0.01)
    }
}

@Suite(.serialized) struct AVSampleBufferRendererTests {
    /// A buffer of 16-bit mono samples at `time`.
    private func pcm(frames: Int, at time: Double, rate: Double = 8000) throws -> CMSampleBuffer {
        let description = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: description, layoutSize: 0, layout: nil, magicCookie: nil)
        let samples = (0..<frames).map { Int16(truncatingIfNeeded: $0 * 100) }
        let block = try CMBlockBuffer(length: frames * 2)
        try samples.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        return try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: frames,
                                  presentationTimeStamp: CMTime(seconds: time, preferredTimescale: 8000), packetDescriptions: [])
    }

    @Test func rendererFollowsTheSynchronizer() async throws {
        let renderer = AVSampleBufferAudioRenderer()
        let synchronizer = AVSampleBufferRenderSynchronizer()
        synchronizer.addRenderer(renderer)
        #expect(synchronizer.renderers.count == 1)
        #expect(renderer.status == .unknown)
        renderer.enqueue(try pcm(frames: 4000, at: 0))
        #expect(renderer.status == .rendering)
        #expect(renderer.hasSufficientMediaDataForReliablePlaybackStart)
        #expect(renderer.isReadyForMoreMediaData)

        let ticks = Locked(0)
        let observer = synchronizer.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .global()) { _ in
            ticks.update { $0 += 1 }
        }
        defer { synchronizer.removeTimeObserver(observer) }
        let clock = ContinuousClock()
        let started = clock.now
        synchronizer.setRate(1, time: .zero)
        #expect(synchronizer.rate == 1)
        // Waits for the time to pass 0.15 s and for two ticks, rather than sleeping a fixed time that a busy
        // machine can overrun.
        let deadline = started + .seconds(10)
        while synchronizer.currentTime().seconds < 0.15 || ticks.value < 2, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let now = synchronizer.currentTime().seconds
        let elapsed = (clock.now - started) / .seconds(1)
        #expect(now >= 0.15)
        // At rate 1 the time follows the clock: it can't have moved further than the time since it started.
        #expect(now <= elapsed + 0.001)
        #expect(ticks.value >= 2)
        synchronizer.rate = 0
        let paused = synchronizer.currentTime()
        try await Task.sleep(for: .milliseconds(50))
        #expect(synchronizer.currentTime() == paused)

        renderer.flush()
        #expect(renderer.hasSufficientMediaDataForReliablePlaybackStart == false)
        #expect(await synchronizer.removeRenderer(renderer, at: .invalid))
        #expect(synchronizer.renderers.isEmpty)
    }

    @Test func rendererAsksForMoreWhenItCanTakeIt() async throws {
        let renderer = AVSampleBufferAudioRenderer()
        let asked = Locked(0)
        renderer.requestMediaDataWhenReady(on: DispatchQueue(label: "feeder")) { asked.update { $0 += 1 } }
        for _ in 0..<100 where asked.value == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(asked.value > 0)
        renderer.stopRequestingMediaData()
    }

    @Test func rendererRejectsCompressedAudio() throws {
        let renderer = AVSampleBufferAudioRenderer()
        let format = try CMFormatDescription(mediaType: .audio, mediaSubType: CMFormatDescription.MediaSubType(string: "aac "))
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1024, timescale: 44100), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        let buffer = try CMSampleBuffer(dataBuffer: CMBlockBuffer(length: 4), formatDescription: format, numSamples: 1,
                                        sampleTimings: [timing], sampleSizes: [4])
        renderer.enqueue(buffer)
        #expect(renderer.status == .failed)
        #expect(renderer.error != nil)
    }
}

/// A value shared with a background queue.
private final class Locked<T>: @unchecked Sendable {
    private var stored: T
    private let lock = NSLock()
    init(_ value: T) { stored = value }
    var value: T { lock.withLock { stored } }
    func update(_ body: (inout T) -> Void) { lock.withLock { body(&stored) } }
}

@Suite(.serialized) struct AVAudioSessionPreferenceTests {
    @Test func preferencesAreKeptAndChecked() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setPreferredSampleRate(44100)
        #expect(session.preferredSampleRate == 44100)
        try session.setPreferredSampleRate(0)
        try session.setPreferredIOBufferDuration(0.005)
        #expect(session.preferredIOBufferDuration == 0.005)
        try session.setPreferredInputNumberOfChannels(1)
        #expect(session.preferredInputNumberOfChannels == 1)
        #expect(throws: (any Error).self) { try session.setPreferredInputNumberOfChannels(64) }
        #expect(!session.isInputGainSettable && session.inputGain == 1)
        #expect(throws: (any Error).self) { try session.setInputGain(0.5) }
        #expect(session.inputDataSources == nil && session.currentRoute.inputs.first?.dataSources == nil)
        try session.setInputDataSource(nil)
        try session.setPreferredInputOrientation(.landscapeLeft)
        #expect(session.preferredInputOrientation == .landscapeLeft && session.inputOrientation == .none)
        try session.setPreferredInputOrientation(.none)
        #expect(session.renderingMode == .monoStereo && session.promptStyle == .normal)

        let input = try #require(session.availableInputs?.first)
        try session.setPreferredInput(input)
        #expect(session.preferredInput == input)
        try session.setPreferredInput(nil)
        #expect(session.preferredInput == nil)
        let stranger = AVAudioSessionPortDescription(portType: .usbAudio, portName: "Elsewhere", uid: "999")
        #expect(throws: (any Error).self) { try session.setPreferredInput(stranger) }
    }

    @Test func mutingTheAppSilencesInputAndNotifies() async throws {
        let app = AVAudioApplication.shared
        #expect(!app.isInputMuted)
        let posted = Locked(0)
        let observer = NotificationCenter.default.addObserver(forName: AVAudioApplication.inputMuteStateChangeNotification, object: nil,
                                                              queue: nil) { note in
            if note.userInfo?[AVAudioApplication.muteStateKey] as? Bool == true { posted.update { $0 += 1 } }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try app.setInputMuted(true)
        defer { try? app.setInputMuted(false) }
        #expect(app.isInputMuted)
        for _ in 0..<100 where posted.value == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(posted.value == 1)
        #expect(app.microphoneInjectionPermission == .serviceDisabled)
    }
}
