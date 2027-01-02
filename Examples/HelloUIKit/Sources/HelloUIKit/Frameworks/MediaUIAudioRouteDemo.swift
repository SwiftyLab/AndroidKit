import AVFoundation
import UIKit

/// `AVAudioSession` routes: the current inputs and outputs, a call-style session (`.playAndRecord` in
/// `.voiceChat`, which plays on the receiver), the speaker override, and the route changes posted as headphones
/// come and go.
final class MediaUIAudioRouteDemoViewController: MediaUIDemoBase {
    private var routeLabel = UILabel()
    private var sessionLabel = UILabel()
    private var changesLabel = UILabel()
    private var changes: [String] = []
    private var observer: NSObjectProtocol?
    private var speakerSwitch = UISwitch()
    private var callActive = false
    private var channelsLabel = UILabel()
    private let synthesizer = AVSpeechSynthesizer()
    private var tonePlayer: AVAudioPlayer?
    private var toneURL: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Current route")
        routeLabel = note()
        button("Refresh") { [weak self] in self?.showRoute() }

        header("Call session")
        sessionLabel = note("Start a call-style session: Android goes into communication mode, which plays on the receiver.")
        button("Start or end the call session") { [weak self] in self?.toggleCall() }
        let row = UIStackView()
        row.spacing = 12
        let label = UILabel()
        label.text = "Speaker"
        row.addArrangedSubview(label)
        speakerSwitch.addAction(UIAction { [weak self] _ in self?.overrideSpeaker() }, for: .valueChanged)
        row.addArrangedSubview(speakerSwitch)
        stack.addArrangedSubview(row)

        header("Output channels")
        channelsLabel = note("Speak on one channel of the current output, or play a tone on each channel in turn.")
        button("Speak on the first channel") { [weak self] in self?.speakOnFirstChannel() }
        button("Tone on each channel") { [weak self] in self?.playToneOnEachChannel() }

        header("Route changes")
        changesLabel = note("Connect or disconnect headphones, or flip the speaker switch.")

        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init) ?? .unknown
            let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            MainActor.assumeIsolated { self?.record(reason, previous: previous) }
        }
        showRoute()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if callActive { toggleCall() }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private var outputChannels: [AVAudioSessionChannelDescription] {
        AVAudioSession.sharedInstance().currentRoute.outputs.first?.channels ?? []
    }

    /// `AVSpeechSynthesizer.outputChannels`: the speech replicated to the chosen channels only.
    private func speakOnFirstChannel() {
        guard let first = outputChannels.first else {
            channelsLabel.text = "The output doesn't say how many channels it has."
            return
        }
        synthesizer.outputChannels = [first]
        synthesizer.speak(AVSpeechUtterance(string: "This is \(first.channelName)"))
        channelsLabel.text = "Speaking on \(first.channelName) of \(outputChannels.count)."
    }

    /// `AVAudioPlayer.channelAssignments`: a mono tone moved from one output channel to the next.
    private func playToneOnEachChannel() {
        let channels = outputChannels
        guard !channels.isEmpty, let url = makeTone() else {
            channelsLabel.text = "No channels to play on."
            return
        }
        var index = 0
        func next() {
            guard index < channels.count, let player = try? AVAudioPlayer(contentsOf: url) else {
                channelsLabel.text = "Played a tone on each of \(channels.count) channels."
                return
            }
            player.channelAssignments = [channels[index]]
            channelsLabel.text = "Tone on \(channels[index].channelName)"
            tonePlayer = player
            player.play()
            index += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + player.duration + 0.2) { next() }
        }
        next()
    }

    /// Half a second of a 440 Hz tone, mono.
    private func makeTone() -> URL? {
        if let toneURL { return toneURL }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("channel-tone.wav")
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 22050),
              let file = try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100.0,
                                                                       AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        else { return nil }
        buffer.frameLength = 22050
        for i in 0..<22050 { buffer.floatChannelData![0][i] = 0.3 * sinf(Float(i) * 2 * .pi * 440 / 44100) }
        guard (try? file.write(from: buffer)) != nil else { return nil }
        toneURL = url
        return url
    }

    private func describe(_ ports: [AVAudioSessionPortDescription]) -> String {
        ports.isEmpty ? "none" : ports.map { "\($0.portName) (\($0.portType.rawValue))" }.joined(separator: ", ")
    }

    private func showRoute() {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        let inputs = session.availableInputs ?? []
        routeLabel.text = "Out: \(describe(route.outputs))\nIn: \(describe(route.inputs))\nConnected inputs: \(describe(inputs))"
    }

    private func toggleCall() {
        let session = AVAudioSession.sharedInstance()
        do {
            if callActive {
                try session.setActive(false)
                try session.setCategory(.soloAmbient, mode: .default, options: [])
            } else {
                try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
                try session.setActive(true)
            }
            callActive.toggle()
            if !callActive { speakerSwitch.isOn = false }
            sessionLabel.text = callActive ? "Call session active (\(session.category.rawValue), \(session.mode.rawValue))." : "No call session."
        } catch {
            sessionLabel.text = "Couldn't change the session: \(error)"
        }
        showRoute()
    }

    private func overrideSpeaker() {
        do {
            try AVAudioSession.sharedInstance().overrideOutputAudioPort(speakerSwitch.isOn ? .speaker : .none)
        } catch {
            speakerSwitch.isOn = false
            sessionLabel.text = "The override takes the .playAndRecord category: start the call session first (\((error as NSError).code))."
        }
        showRoute()
    }

    private func record(_ reason: AVAudioSession.RouteChangeReason, previous: AVAudioSessionRouteDescription?) {
        let name: String
        switch reason {
        case .newDeviceAvailable: name = "new device"
        case .oldDeviceUnavailable: name = "device gone"
        case .categoryChange: name = "category change"
        case .override: name = "override"
        default: name = "other (\(reason.rawValue))"
        }
        changes.insert("\(name), was \(describe(previous?.outputs ?? []))", at: 0)
        changesLabel.text = changes.prefix(6).joined(separator: "\n")
        showRoute()
    }
}
