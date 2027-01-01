import AVFoundation
import UIKit

/// Manual camera controls: a preview with custom exposure (duration and ISO), a locked lens position, locked white
/// balance gains and a frame rate, and the values the camera reports back for its frames.
final class ManualCameraDemoViewController: AudioDemoScreen {
    private let session = AVCaptureSession()
    private let previewView = UIView()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let readout = UILabel()
    private var device: AVCaptureDevice?
    private var timer: MainTicker?
    private var duration: Float = 0.5, iso: Float = 0.5
    private let frameRateLabel = UILabel()
    private let frameRatePicker = UISegmentedControl(items: [])
    private let whiteBalanceLock = UISwitch()
    private let photoOutput = AVCapturePhotoOutput()
    private let bracketLabel = UILabel()
    private var bracketDelegate: BracketDelegate?
    /// The frame rates offered by the picker, one per segment.
    private var frameRates: [Double] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Manual camera"
        previewView.backgroundColor = .black
        previewView.layer.cornerRadius = 12
        previewView.clipsToBounds = true
        previewView.heightAnchor.constraint(equalTo: previewView.widthAnchor, multiplier: 3.0 / 4.0).isActive = true
        stack.addArrangedSubview(previewView)
        readout.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        readout.textColor = .secondaryLabel
        readout.numberOfLines = 0
        readout.text = "Asking for the camera…"
        stack.addArrangedSubview(readout)

        _ = addSlider("Exposure time (custom mode)", range: 0...1, value: duration) { [weak self] in
            self?.duration = $0
            self?.applyExposure()
        }
        _ = addSlider("ISO (custom mode)", range: 0...1, value: iso) { [weak self] in
            self?.iso = $0
            self?.applyExposure()
        }
        _ = addSlider("Lens position (0 near, 1 far)", range: 0...1, value: 1) { [weak self] value in
            self?.configure { $0.setFocusModeLocked(lensPosition: value) }
        }
        _ = addSlider("White balance temperature (K)", range: 2500...8000, value: 5500) { [weak self] kelvin in
            self?.configure { device in
                guard device.isLockingWhiteBalanceWithCustomDeviceGainsSupported else {
                    device.whiteBalanceMode = .locked
                    return
                }
                let gains = device.deviceWhiteBalanceGains(for: .init(temperature: kelvin, tint: 0))
                let top = device.maxWhiteBalanceGain
                device.setWhiteBalanceModeLocked(with: .init(redGain: min(top, max(1, gains.redGain)),
                                                             greenGain: min(top, max(1, gains.greenGain)),
                                                             blueGain: min(top, max(1, gains.blueGain))))
            }
        }
        frameRateLabel.text = "Frame rate: waiting for the camera…"
        frameRateLabel.font = .systemFont(ofSize: 14)
        stack.addArrangedSubview(frameRateLabel)
        frameRatePicker.addAction(UIAction { [weak self] _ in self?.pickFrameRate() }, for: .valueChanged)
        stack.addArrangedSubview(frameRatePicker)
        let lockRow = UIStackView()
        lockRow.spacing = 8
        let lockLabel = UILabel()
        lockLabel.text = "Lock white balance at the current gains"
        lockLabel.font = .systemFont(ofSize: 14)
        lockLabel.numberOfLines = 0
        whiteBalanceLock.addAction(UIAction { [weak self] _ in self?.toggleWhiteBalanceLock() }, for: .valueChanged)
        lockRow.addArrangedSubview(lockLabel)
        lockRow.addArrangedSubview(whiteBalanceLock)
        stack.addArrangedSubview(lockRow)
        addButton("Take a bracket: −1, 0 and +1 EV") { [weak self] in self?.takeBracket() }
        bracketLabel.font = .systemFont(ofSize: 13)
        bracketLabel.textColor = .secondaryLabel
        bracketLabel.numberOfLines = 0
        stack.addArrangedSubview(bracketLabel)
        addButton("Back to automatic") { [weak self] in
            self?.configure { device in
                device.exposureMode = .continuousAutoExposure
                if let mode = [.continuousAutoFocus, .autoFocus, .locked].first(where: device.isFocusModeSupported) {
                    device.focusMode = mode
                }
                device.whiteBalanceMode = .continuousAutoWhiteBalance
                device.activeVideoMinFrameDuration = .invalid
                device.activeVideoMaxFrameDuration = .invalid
            }
            self?.whiteBalanceLock.isOn = false
            self?.frameRatePicker.selectedSegmentIndex = UISegmentedControl.noSegment
        }

        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                if granted { self.start() } else { self.readout.text = "Camera access was denied." }
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = previewView.bounds
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        session.stopRunning()
    }

    private func start() {
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            readout.text = "This device has no camera."
            return
        }
        device = camera
        session.addInput(input)
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = previewView.bounds
        previewView.layer.addSublayer(layer)
        previewLayer = layer
        session.startRunning()
        fillFrameRates()
        timer = MainTicker(every: 0.25) { [weak self] in
            self?.showState()
        }
    }

    private func configure(_ change: (AVCaptureDevice) -> Void) {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            change(device)
            device.unlockForConfiguration()
        } catch {
            readout.text = "Couldn't configure the camera: \(error.localizedDescription)"
        }
    }

    /// One segment per frame rate the active format can hold: each range's ends, and the common rates inside it.
    private func fillFrameRates() {
        guard let device else { return }
        var rates = Set<Double>()
        for range in device.activeFormat.videoSupportedFrameRateRanges {
            rates.insert(range.minFrameRate)
            rates.insert(range.maxFrameRate)
            for common in [15.0, 24, 30, 60] where common > range.minFrameRate && common < range.maxFrameRate {
                rates.insert(common)
            }
        }
        frameRates = rates.sorted()
        frameRatePicker.removeAllSegments()
        for (index, rate) in frameRates.enumerated() {
            frameRatePicker.insertSegment(withTitle: String(format: "%.0f", rate), at: index, animated: false)
        }
        frameRateLabel.text = frameRates.isEmpty ? "This camera lists no frame rates." : "Frame rate (fps)"
    }

    private func pickFrameRate() {
        let index = frameRatePicker.selectedSegmentIndex
        guard frameRates.indices.contains(index) else { return }
        let rate = frameRates[index]
        configure { device in
            // A duration from the format's own ranges; anything else stops the app, as on iOS.
            guard let range = device.activeFormat.videoSupportedFrameRateRanges
                .first(where: { $0.minFrameRate <= rate && rate <= $0.maxFrameRate }) else { return }
            let frame = rate == range.maxFrameRate ? range.minFrameDuration
                : rate == range.minFrameRate ? range.maxFrameDuration
                : CMTime(value: 1, timescale: CMTimeScale(rate))
            device.activeVideoMinFrameDuration = frame
            device.activeVideoMaxFrameDuration = frame
        }
    }

    /// Three photos, each at a different exposure bias; the camera's exposure goes back afterwards.
    private func takeBracket() {
        guard photoOutput.maxBracketedCapturePhotoCount >= 3 else {
            bracketLabel.text = "This camera can't take brackets."
            return
        }
        let biases: [Float] = [-1, 0, 1]
        let settings = AVCapturePhotoBracketSettings(
            rawPixelFormatType: 0, processedFormat: nil,
            bracketedSettings: biases.map { AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: $0) })
        bracketLabel.text = "Taking \(biases.count) photos…"
        let delegate = BracketDelegate { [weak self] lines in self?.bracketLabel.text = lines.joined(separator: "\n") }
        bracketDelegate = delegate
        photoOutput.capturePhoto(with: settings, delegate: delegate)
    }

    private func toggleWhiteBalanceLock() {
        let lock = whiteBalanceLock.isOn
        configure { device in
            if lock {
                // Keeps whatever gains the automatic white balance had reached.
                device.setWhiteBalanceModeLocked(with: AVCaptureDevice.currentWhiteBalanceGains) { [weak self] _ in
                    MainActor.assumeIsolated { self?.showState() }
                }
            } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        }
    }

    private func applyExposure() {
        configure { device in
            guard device.isExposureModeSupported(.custom) else { return }
            let format = device.activeFormat
            // The sliders go along a logarithmic scale of the format's ranges.
            let low = max(format.minExposureDuration.seconds, 1e-6), high = max(low, min(format.maxExposureDuration.seconds, 0.25))
            let seconds = low * pow(high / low, Double(duration))
            let sensitivity = format.minISO * powf(format.maxISO / max(1, format.minISO), iso)
            device.setExposureModeCustom(duration: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000), iso: sensitivity)
        }
    }

    private func showState() {
        guard let device else { return }
        let gains = device.deviceWhiteBalanceGains
        let temperature = device.temperatureAndTintValues(for: gains).temperature
        let custom = device.isExposureModeSupported(.custom) ? "yes" : "no"
        let lens = device.isLockingFocusWithCustomLensPositionSupported ? "yes" : "no"
        let balance = device.isLockingWhiteBalanceWithCustomDeviceGainsSupported ? "yes" : "no"
        readout.text = [
            "Custom exposure: \(custom), lens position: \(lens), white balance gains: \(balance)",
            String(format: "Exposure 1/%.0f s, ISO %.0f, f/%.1f%@", 1 / max(device.exposureDuration.seconds, 1e-6), device.iso,
                   device.lensAperture, device.isAdjustingExposure ? " (adjusting)" : ""),
            String(format: "Lens position %.2f%@", device.lensPosition, device.isAdjustingFocus ? " (focusing)" : ""),
            String(format: "Gains R %.2f G %.2f B %.2f, about %.0f K%@", gains.redGain, gains.greenGain, gains.blueGain, temperature,
                   device.isAdjustingWhiteBalance ? " (adjusting)" : ""),
            {
                let gray = device.grayWorldDeviceWhiteBalanceGains
                let xy = device.chromaticityValues(for: gray)
                return String(format: "White balance %@; gray world R %.2f G %.2f B %.2f (x %.3f y %.3f)",
                              Self.name(device.whiteBalanceMode), gray.redGain, gray.greenGain, gray.blueGain, xy.x, xy.y)
            }(),
            String(format: "Frames every %.1f–%.1f ms%@", device.activeVideoMinFrameDuration.seconds * 1000,
                   device.activeVideoMaxFrameDuration.seconds * 1000, device.isVideoFrameDurationLocked ? " (locked)" : ""),
            "Frame rates: " + device.activeFormat.videoSupportedFrameRateRanges
                .map { String(format: "%.0f–%.0f", $0.minFrameRate, $0.maxFrameRate) }.joined(separator: ", "),
        ].joined(separator: "\n")
    }

    private static func name(_ mode: AVCaptureDevice.WhiteBalanceMode) -> String {
        switch mode {
        case .locked: "locked"
        case .autoWhiteBalance: "auto once"
        case .continuousAutoWhiteBalance: "continuous"
        }
    }
}

/// Lists each bracketed photo as it arrives: its place, bias and JPEG size.
private final class BracketDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private var lines: [String] = []
    private let show: ([String]) -> Void

    init(show: @escaping ([String]) -> Void) { self.show = show }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let bias = (photo.bracketSettings as? AVCaptureAutoExposureBracketedStillImageSettings)?.exposureTargetBias ?? 0
        let bytes = photo.fileDataRepresentation()?.count ?? 0
        lines.append(error.map { "Photo \(photo.photoCount): \($0.localizedDescription)" }
            ?? String(format: "Photo %d of %d at %+.0f EV: %d KB", photo.photoCount, photo.resolvedSettings.expectedPhotoCount, bias, bytes / 1024))
        show(lines)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        lines.append("Done; exposure is back to where it was.")
        show(lines)
    }
}

/// The microphone through a capture session's audio data output: buffers counted, their format, and the
/// connection's level meter.
final class MicrophoneSamplesDemoViewController: AudioDemoScreen, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "microphone samples")
    private let level = UIProgressView(progressViewStyle: .default)
    private let status = UILabel()
    private var timer: MainTicker?
    private let counter = Counter()

    private final class Counter: @unchecked Sendable {
        let lock = NSLock()
        var buffers = 0, frames = 0
        var format = ""
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Microphone samples"
        status.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        status.numberOfLines = 0
        status.text = "Asking for the microphone…"
        stack.addArrangedSubview(status)
        let levelLabel = addLabel("Average level (AVCaptureAudioChannel)", font: .systemFont(ofSize: 13))
        levelLabel.textColor = .secondaryLabel
        stack.addArrangedSubview(level)
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                if granted { self.start() } else { self.status.text = "Microphone access was denied." }
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        session.stopRunning()
    }

    private func start() {
        guard let microphone = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: microphone),
              session.canAddInput(input), session.canAddOutput(output) else {
            status.text = "This device has no microphone."
            return
        }
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        session.startRunning()
        timer = MainTicker(every: 0.1) { [weak self] in
            self?.show()
        }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        var format = ""
        if let d = sampleBuffer.formatDescription?.audioStreamBasicDescription {
            format = "\(Int(d.mSampleRate)) Hz, \(d.mChannelsPerFrame) channel(s), \(d.mBitsPerChannel)-bit"
        }
        counter.lock.withLock {
            counter.buffers += 1
            counter.frames += sampleBuffer.numSamples
            counter.format = format
        }
    }

    private func show() {
        let (buffers, frames, format) = counter.lock.withLock { (counter.buffers, counter.frames, counter.format) }
        let channel = output.connection(with: .audio)?.audioChannels.first
        let average = channel?.averagePowerLevel ?? -160, peak = channel?.peakHoldLevel ?? -160
        status.text = "\(buffers) buffers, \(frames) frames\n\(format)\n" + String(format: "Average %.1f dB, peak %.1f dB", average, peak)
        // -60 dB to 0 dB across the bar.
        level.progress = Float(max(0, min(1, (average + 60) / 60)))
    }
}

/// Removable storage: the volumes, their sizes, and the next file names a capture would use on each.
final class ExternalStorageDemoViewController: AudioDemoScreen {
    private let list = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "External storage"
        list.numberOfLines = 0
        list.font = .systemFont(ofSize: 14)
        stack.addArrangedSubview(list)
        addButton("Refresh") { [weak self] in self?.refresh() }
        refresh()
    }

    private func refresh() {
        guard let discovery = AVExternalStorageDeviceDiscoverySession.shared else {
            list.text = "External storage isn't supported."
            return
        }
        let devices = discovery.externalStorageDevices
        guard !devices.isEmpty else {
            list.text = "No SD card or USB drive is connected."
            return
        }
        let formatter = ByteCountFormatter()
        list.text = devices.map { device in
            let next = (try? device.nextAvailableURLs(withPathExtensions: ["jpg", "mov"]))?.map(\.lastPathComponent).joined(separator: ", ") ?? "none"
            return "\(device.displayName ?? "Volume") — \(formatter.string(fromByteCount: Int64(device.freeSize))) free of "
                + "\(formatter.string(fromByteCount: Int64(device.totalSize)))\nUUID \(device.uuid?.uuidString ?? "unknown")\nNext files: \(next)"
        }.joined(separator: "\n\n")
    }
}
