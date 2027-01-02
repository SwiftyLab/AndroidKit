import AVFoundation
import UIKit

/// Styled captions on a timeline: a slider picks the time, the renderer draws what's shown then, and the list shows
/// the groups a caption grouper makes of them.
final class CaptionsDemoViewController: UIViewController {
    private let renderer = AVCaptionRenderer()
    private let canvas = UIImageView()
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private let groupsLabel = UILabel()
    private let duration = 8.0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Captions"
        view.backgroundColor = .systemBackground

        let captions = Self.makeCaptions()
        renderer.captions = captions

        let grouper = AVCaptionGrouper()
        captions.forEach(grouper.add)
        let groups = grouper.flushAddedCaptions(upTo: CMTime(seconds: duration, preferredTimescale: 600))
        groupsLabel.numberOfLines = 0
        groupsLabel.font = .preferredFont(forTextStyle: .footnote)
        groupsLabel.text = groups.map { group in
            let range = String(format: "%.1f–%.1f s", group.timeRange.start.seconds, group.timeRange.end.seconds)
            let text = group.captions.map(\.text).joined(separator: " + ")
            return "\(range): \(text.isEmpty ? "(none)" : text)"
        }.joined(separator: "\n")

        canvas.backgroundColor = .darkGray
        canvas.layer.cornerRadius = 8
        canvas.clipsToBounds = true
        slider.maximumValue = Float(duration)
        slider.addAction(UIAction { [weak self] _ in self?.timeChanged() }, for: .valueChanged)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)

        let heading = UILabel()
        heading.text = "Groups from AVCaptionGrouper"
        heading.font = .preferredFont(forTextStyle: .headline)
        let stack = UIStackView(arrangedSubviews: [canvas, slider, timeLabel, heading, groupsLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            canvas.heightAnchor.constraint(equalTo: canvas.widthAnchor, multiplier: 9.0 / 16.0),
        ])
        slider.value = 1.5
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        draw()
    }

    private func timeChanged() { draw() }

    private func draw() {
        let size = canvas.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let time = CMTime(seconds: Double(slider.value), preferredTimescale: 600)
        renderer.bounds = CGRect(origin: .zero, size: size)
        canvas.image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor(white: 0.2, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            renderer.render(in: context.cgContext, for: time)
        }
        let scene = renderer.captionSceneChanges(in: CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600)))
            .first { $0.timeRange.containsTime(time) }
        timeLabel.text = String(format: "%.2f s — %@", time.seconds, scene?.hasActiveCaptions == true ? "captions shown" : "no captions")
    }

    private static func makeCaptions() -> [AVCaption] {
        let t = { (s: Double) in CMTime(seconds: s, preferredTimescale: 600) }
        let first = AVMutableCaption("Welcome to the captions demo", timeRange: CMTimeRange(start: t(0.5), end: t(3)))
        first.setFontWeight(.bold, in: NSRange(location: 0, length: 7))
        first.region = .appleITTBottom
        first.textAlignment = .center

        let second = AVMutableCaption("Speaker two, in yellow", timeRange: CMTimeRange(start: t(2), end: t(5)))
        second.setTextColor(UIColor.systemYellow.cgColor, in: NSRange(location: 0, length: 11))
        second.setDecoration(.underline, in: NSRange(location: 15, length: 7))
        second.region = .appleITTTop
        second.textAlignment = .center

        let third = AVMutableCaption("Revealed one letter at a time", timeRange: CMTimeRange(start: t(5.5), end: t(7.5)))
        third.animation = .characterReveal
        third.setFontStyle(.italic, in: NSRange(location: 0, length: 8))
        third.region = .appleITTBottom
        return [first, second, third]
    }
}

/// A running timecode from a frame-count source, and the volumes an audio mix's ramps give over time.
final class TimecodeMixDemoViewController: UIViewController {
    private let generator = AVCaptureTimecodeGenerator()
    private var timecode = AVCaptureTimecode()
    private let timecodeLabel = UILabel()
    private let mixLabel = UILabel()
    private var timer: DispatchSourceTimer?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Timecodes and audio mixes"
        view.backgroundColor = .systemBackground

        generator.timecodeFrameDuration = CMTime(value: 1, timescale: 30)
        generator.startSynchronization(source: AVCaptureTimecodeGenerator.frameCountSource)
        timecode = generator.generateInitialTimecode()
        timecodeLabel.font = .monospacedDigitSystemFont(ofSize: 34, weight: .medium)
        timecodeLabel.textAlignment = .center

        let parameters = AVMutableAudioMixInputParameters(track: nil)
        parameters.setVolume(0.2, at: .zero)
        parameters.setVolumeRamp(fromStartVolume: 0.2, toEndVolume: 1, timeRange: CMTimeRange(start: CMTime(value: 2, timescale: 1),
                                                                                              duration: CMTime(value: 3, timescale: 1)))
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        var lines = ["Volume ramp of an AVMutableAudioMix (0.2 → 1 from 2 s to 5 s):"]
        for second in stride(from: 0.0, through: 6, by: 1) {
            var start: Float = 0, end: Float = 0, range = CMTimeRange.invalid
            let time = CMTime(seconds: second, preferredTimescale: 600)
            if mix.inputParameters[0].getVolumeRamp(for: time, startVolume: &start, endVolume: &end, timeRange: &range) {
                let fraction = range.duration.seconds > 0 ? min(1, max(0, (second - range.start.seconds) / range.duration.seconds)) : 0
                lines.append(String(format: "%.0f s: %.2f", second, start + (end - start) * Float(fraction)))
            } else {
                lines.append(String(format: "%.0f s: 1.00 (no ramp yet)", second))
            }
        }
        mixLabel.text = lines.joined(separator: "\n")
        mixLabel.numberOfLines = 0
        mixLabel.font = .preferredFont(forTextStyle: .body)

        let sources = UILabel()
        sources.text = "Sources: " + generator.availableSources.map(\.displayName).joined(separator: ", ")
        sources.font = .preferredFont(forTextStyle: .footnote)
        sources.textColor = .secondaryLabel
        sources.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [timecodeLabel, sources, mixLabel])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
        ])
        show()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // A dispatch timer: a block Timer waits for a RunLoop, which Android's main thread doesn't run.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1.0 / 30, repeating: 1.0 / 30)
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.timecode = AVCaptureTimecode.advanced(self.timecode, by: 1)
                self.show()
            }
        }
        timer.resume()
        self.timer = timer
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.cancel()
        timer = nil
    }

    private func show() {
        timecodeLabel.text = String(format: "%02d:%02d:%02d:%02d", timecode.hours, timecode.minutes, timecode.seconds, timecode.frames)
    }
}
