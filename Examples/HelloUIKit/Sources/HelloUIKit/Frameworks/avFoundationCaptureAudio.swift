import UIKit
import AVFoundation

/// A scrolling column of controls, shared by the audio demos.
class AudioDemoScreen: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    @discardableResult
    func addButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        stack.addArrangedSubview(button)
        return button
    }

    func addLabel(_ text: String = "", font: UIFont = .systemFont(ofSize: 14)) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.numberOfLines = 0
        stack.addArrangedSubview(label)
        return label
    }

    func addSlider(_ title: String, range: ClosedRange<Float>, value: Float, changed: @escaping (Float) -> Void) -> UISlider {
        let label = addLabel(title, font: .systemFont(ofSize: 13))
        label.textColor = .secondaryLabel
        let slider = UISlider()
        slider.minimumValue = range.lowerBound
        slider.maximumValue = range.upperBound
        slider.value = value
        slider.addAction(UIAction { _ in changed(slider.value) }, for: .valueChanged)
        stack.addArrangedSubview(slider)
        return slider
    }
}

// MARK: - Speech synthesis

/// AVSpeechSynthesizer: speaks the text with the chosen voice, rate and pitch, highlighting each word as it's spoken,
/// with pause, continue and stop.
final class SpeechSynthesisDemoViewController: AudioDemoScreen, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let textView = UITextView()
    private let status = UILabel()
    private let voiceButton = UIButton(type: .system)
    private var voice: AVSpeechSynthesisVoice?
    private var rate = AVSpeechUtteranceDefaultSpeechRate
    private var pitch: Float = 1
    private var spokenText = ""
    private var observer: NSObjectProtocol?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Speech synthesis"
        synthesizer.delegate = self
        textView.text = "The quick brown fox jumps over the lazy dog. Speech synthesis reads this text aloud, one word at a time."
        textView.font = .systemFont(ofSize: 17)
        textView.layer.borderColor = UIColor.separator.cgColor
        textView.layer.borderWidth = 1
        textView.layer.cornerRadius = 8
        textView.heightAnchor.constraint(equalToConstant: 140).isActive = true
        stack.addArrangedSubview(textView)
        voiceButton.contentHorizontalAlignment = .leading
        voiceButton.showsMenuAsPrimaryAction = true
        stack.addArrangedSubview(voiceButton)
        updateVoices()
        observer = NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVoices() }
        }
        _ = addSlider("Rate", range: AVSpeechUtteranceMinimumSpeechRate...AVSpeechUtteranceMaximumSpeechRate, value: rate) { [weak self] in
            self?.rate = $0
        }
        _ = addSlider("Pitch", range: 0.5...2, value: pitch) { [weak self] in self?.pitch = $0 }
        addButton("Speak") { [weak self] in self?.speak() }
        let row = UIStackView()
        row.distribution = .fillEqually
        row.spacing = 8
        for (title, action) in [("Pause", { [weak self] in _ = self?.synthesizer.pauseSpeaking(at: .word) }),
                                ("Continue", { [weak self] in _ = self?.synthesizer.continueSpeaking() }),
                                ("Stop", { [weak self] in _ = self?.synthesizer.stopSpeaking(at: .immediate) })] as [(String, () -> Void)] {
            var configuration = UIButton.Configuration.gray()
            configuration.title = title
            row.addArrangedSubview(UIButton(configuration: configuration, primaryAction: UIAction { _ in action() }))
        }
        stack.addArrangedSubview(row)
        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.text = "Language: \(AVSpeechSynthesisVoice.currentLanguageCode())"
        stack.addArrangedSubview(status)
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func updateVoices() {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let current = voice?.language ?? AVSpeechSynthesisVoice.currentLanguageCode()
        var actions = [UIAction(title: "Default for \(current)") { [weak self] _ in
            self?.voice = nil
            self?.voiceButton.setTitle("Voice: default", for: .normal)
        }]
        actions += voices.prefix(40).map { v in
            UIAction(title: "\(v.name) (\(v.identifier))") { [weak self] _ in
                self?.voice = v
                self?.voiceButton.setTitle("Voice: \(v.name)", for: .normal)
            }
        }
        voiceButton.menu = UIMenu(title: "\(voices.count) voices", children: actions)
        if voice == nil { voiceButton.setTitle("Voice: default (\(voices.count) available)", for: .normal) }
    }

    private func speak() {
        spokenText = textView.text ?? ""
        let utterance = AVSpeechUtterance(string: spokenText)
        utterance.voice = voice ?? AVSpeechSynthesisVoice(language: nil)
        utterance.rate = rate
        utterance.pitchMultiplier = pitch
        synthesizer.speak(utterance)
    }

    private func highlight(_ range: NSRange?) {
        let text = NSMutableAttributedString(string: spokenText, attributes: [.font: UIFont.systemFont(ofSize: 17),
                                                                              .foregroundColor: UIColor.label])
        if let range, range.location + range.length <= (spokenText as NSString).length {
            text.addAttributes([.backgroundColor: UIColor.systemYellow], range: range)
        }
        textView.attributedText = text
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { status.text = "Speaking" }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) { status.text = "Paused" }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) { status.text = "Speaking" }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        status.text = "Finished"
        highlight(nil)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        status.text = "Stopped"
        highlight(nil)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                           utterance: AVSpeechUtterance) {
        highlight(characterRange)
    }
}

// MARK: - Audio engine

/// AVAudioEngine: a tone from an AVAudioSourceNode and a chord scheduled on an AVAudioPlayerNode, mixed by the main
/// mixer, with a tap on the mixer showing the output level.
final class AudioEngineDemoViewController: AudioDemoScreen {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var source: AVAudioSourceNode!
    private let level = UIProgressView(progressViewStyle: .default)
    private let status = UILabel()
    private let frequency = Frequency()

    /// The tone's settings, read on the render thread.
    private final class Frequency: @unchecked Sendable {
        var hertz: Double = 440
        var gain: Float = 0
        var phase: Double = 0
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Audio engine"
        let format = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : 48000
        let tone = frequency
        source = AVAudioSourceNode { _, _, frameCount, list -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for frame in 0..<Int(frameCount) {
                let value = Float(sin(tone.phase)) * tone.gain
                tone.phase += 2 * .pi * tone.hertz / sampleRate
                if tone.phase > 2 * .pi { tone.phase -= 2 * .pi }
                for buffer in buffers { buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = value }
            }
            return noErr
        }
        let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        engine.attach(source)
        engine.attach(player)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
        engine.connect(player, to: engine.mainMixerNode, format: mono)
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }
            var peak: Float = 0
            for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(data[0][i])) }
            DispatchQueue.main.async { self?.level.progress = min(1, peak) }
        }

        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        stack.addArrangedSubview(status)
        addButton("Start engine") { [weak self] in self?.start() }
        addButton("Stop engine") { [weak self] in
            self?.engine.stop()
            self?.update()
        }
        let toneSwitch = UISwitch()
        toneSwitch.addAction(UIAction { [weak self] _ in self?.frequency.gain = toneSwitch.isOn ? 0.2 : 0 }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [addLabel("Tone (AVAudioSourceNode)"), toneSwitch])
        row.spacing = 8
        stack.addArrangedSubview(row)
        _ = addSlider("Tone frequency", range: 110...1760, value: 440) { [weak self] in self?.frequency.hertz = Double($0) }
        addButton("Play chord (AVAudioPlayerNode)") { [weak self] in self?.playChord(sampleRate: sampleRate) }
        _ = addSlider("Player pan", range: -1...1, value: 0) { [weak self] in self?.player.pan = $0 }
        _ = addSlider("Mixer volume", range: 0...1, value: 1) { [weak self] in self?.engine.mainMixerNode.outputVolume = $0 }
        let levelLabel = addLabel("Output level (tap on the main mixer)", font: .systemFont(ofSize: 13))
        levelLabel.textColor = .secondaryLabel
        stack.addArrangedSubview(level)
        update()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        engine.stop()
    }

    private func start() {
        do {
            try engine.start()
        } catch {
            status.text = "Couldn't start: \(error.localizedDescription)"
            return
        }
        update()
    }

    private func update() {
        let format = engine.outputNode.outputFormat(forBus: 0)
        status.text = "Running: \(engine.isRunning ? "yes" : "no") — output \(Int(format.sampleRate)) Hz, \(format.channelCount) channels, "
            + String(format: "latency %.0f ms", engine.outputNode.presentationLatency * 1000)
    }

    /// A second of a C major chord, fading out.
    private func playChord(sampleRate: Double) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleRate)) else { return }
        buffer.frameLength = buffer.frameCapacity
        let notes = [261.63, 329.63, 392.0]
        for i in 0..<Int(buffer.frameLength) {
            let t = Double(i) / sampleRate
            let envelope = Float(1 - t)
            buffer.floatChannelData![0][i] = notes.reduce(Float(0)) { $0 + Float(sin(2 * .pi * $1 * t)) } * 0.15 * envelope
        }
        if !engine.isRunning { start() }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }
}
