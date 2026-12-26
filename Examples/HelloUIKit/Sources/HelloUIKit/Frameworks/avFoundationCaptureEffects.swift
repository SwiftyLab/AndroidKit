import AVFoundation
import UIKit

/// AVFAudio's effect units in a chain: a looping phrase from a player node through an equalizer, distortion, delay,
/// reverb and time-pitch unit into the mixer. The phrase is made at 22.05 kHz and resampled to the engine's rate with
/// AVAudioConverter.
final class AudioEffectsDemoViewController: AudioDemoScreen {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 2)
    private let distortion = AVAudioUnitDistortion()
    private let delay = AVAudioUnitDelay()
    private let reverb = AVAudioUnitReverb()
    private let timePitch = AVAudioUnitTimePitch()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Audio effects"
        let rate = engine.outputNode.inputFormat(forBus: 0).sampleRate
        let sampleRate = rate > 0 ? rate : 48000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        eq.bands[0].filterType = .lowShelf
        eq.bands[0].frequency = 200
        eq.bands[1].filterType = .highShelf
        eq.bands[1].frequency = 4000
        for band in eq.bands { band.bypass = false }
        distortion.loadFactoryPreset(.multiDecimated2)
        distortion.wetDryMix = 0
        delay.delayTime = 0.3
        delay.feedback = 40
        delay.wetDryMix = 0
        reverb.loadFactoryPreset(.largeHall)
        reverb.wetDryMix = 0

        let chain: [AVAudioNode] = [player, eq, distortion, delay, reverb, timePitch]
        chain.forEach(engine.attach)
        for (a, b) in zip(chain, chain.dropFirst()) { engine.connect(a, to: b, format: format) }
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)

        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        stack.addArrangedSubview(status)
        addButton("Play phrase") { [weak self] in self?.play(format: format) }
        addButton("Stop") { [weak self] in
            self?.player.stop()
            self?.engine.stop()
        }
        _ = addSlider("Bass (dB)", range: -24...24, value: 0) { [weak self] in self?.eq.bands[0].gain = $0 }
        _ = addSlider("Treble (dB)", range: -24...24, value: 0) { [weak self] in self?.eq.bands[1].gain = $0 }
        _ = addSlider("Distortion mix (%)", range: 0...100, value: 0) { [weak self] in self?.distortion.wetDryMix = $0 }
        _ = addSlider("Echo mix (%)", range: 0...100, value: 0) { [weak self] in self?.delay.wetDryMix = $0 }
        _ = addSlider("Reverb mix (%)", range: 0...100, value: 0) { [weak self] in self?.reverb.wetDryMix = $0 }
        _ = addSlider("Pitch (cents)", range: -1200...1200, value: 0) { [weak self] in self?.timePitch.pitch = $0 }
        _ = addSlider("Rate", range: 0.5...2, value: 1) { [weak self] in self?.timePitch.rate = $0 }
        status.text = "Units: " + [eq, distortion, delay, reverb, timePitch].map(\.name).joined(separator: " → ")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        engine.stop()
    }

    /// A short rising arpeggio at 22.05 kHz, converted to the engine's format.
    private func phrase(in format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sourceRate = 22050.0
        guard let source = AVAudioFormat(standardFormatWithSampleRate: sourceRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(sourceRate * 1.6)) else { return nil }
        buffer.frameLength = buffer.frameCapacity
        let notes = [261.63, 329.63, 392.0, 523.25]
        let noteLength = Int(sourceRate * 0.4)
        for i in 0..<Int(buffer.frameLength) {
            let note = notes[min(notes.count - 1, i / noteLength)]
            let t = Double(i % noteLength) / sourceRate
            buffer.floatChannelData![0][i] = Float(sin(2 * .pi * note * t) * exp(-6 * t)) * 0.4
        }
        guard let converter = AVAudioConverter(from: source, to: format),
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / sourceRate) + 64)
        else { return nil }
        var given = false
        let status = converter.convert(to: out, error: nil) { _, inputStatus in
            if given {
                inputStatus.pointee = .endOfStream
                return nil
            }
            given = true
            inputStatus.pointee = .haveData
            return buffer
        }
        return status == .error ? nil : out
    }

    private func play(format: AVAudioFormat) {
        guard let buffer = phrase(in: format) else {
            status.text = "Couldn't make the phrase."
            return
        }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            status.text = "Couldn't start: \(error.localizedDescription)"
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: [.interrupts, .loops])
        player.play()
    }
}
