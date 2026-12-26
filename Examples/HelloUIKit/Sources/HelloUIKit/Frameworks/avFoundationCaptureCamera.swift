import AVFoundation
import UIKit

/// A camera screen: the live preview, a shutter that shows the last photo, the torch, zoom, tap to focus, switching
/// between cameras and recording a movie.
final class CaptureCameraDemoViewController: UIViewController, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let previewView = TapReportingView()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let status = UILabel()
    private let thumbnail = UIImageView()
    private let zoom = UISlider()
    private let torchSwitch = UISwitch()
    private let recordButton = UIButton(type: .system)
    private var device: AVCaptureDevice?
    private var observers: [NSObjectProtocol] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Camera"
        view.backgroundColor = .systemBackground

        previewView.backgroundColor = .black
        previewView.layer.cornerRadius = 12
        previewView.clipsToBounds = true
        previewView.onTap = { [weak self] point in self?.focus(at: point) }

        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.text = "Asking for the camera…"

        thumbnail.contentMode = .scaleAspectFill
        thumbnail.clipsToBounds = true
        thumbnail.layer.cornerRadius = 6
        thumbnail.backgroundColor = .secondarySystemBackground

        let shutter = UIButton(type: .system)
        shutter.setTitle("Take photo", for: .normal)
        shutter.addAction(UIAction { [weak self] _ in self?.takePhoto() }, for: .touchUpInside)
        recordButton.setTitle("Record", for: .normal)
        recordButton.addAction(UIAction { [weak self] _ in self?.toggleRecording() }, for: .touchUpInside)
        let flip = UIButton(type: .system)
        flip.setTitle("Switch camera", for: .normal)
        flip.addAction(UIAction { [weak self] _ in self?.switchCamera() }, for: .touchUpInside)

        torchSwitch.addAction(UIAction { [weak self] _ in self?.torchChanged() }, for: .valueChanged)
        let torchLabel = UILabel()
        torchLabel.text = "Torch"
        zoom.minimumValue = 1
        zoom.maximumValue = 1
        zoom.addAction(UIAction { [weak self] _ in self?.zoomChanged() }, for: .valueChanged)

        let buttons = UIStackView(arrangedSubviews: [shutter, recordButton, flip])
        buttons.distribution = .equalSpacing
        let torchRow = UIStackView(arrangedSubviews: [torchLabel, torchSwitch, zoom])
        torchRow.spacing = 12
        torchRow.alignment = .center
        let bottom = UIStackView(arrangedSubviews: [thumbnail, status])
        bottom.spacing = 12
        bottom.alignment = .top

        let stack = UIStackView(arrangedSubviews: [previewView, buttons, torchRow, bottom])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            previewView.heightAnchor.constraint(equalTo: previewView.widthAnchor, multiplier: 4.0 / 3.0),
            thumbnail.widthAnchor.constraint(equalToConstant: 72),
            thumbnail.heightAnchor.constraint(equalToConstant: 96),
        ])

        observers.append(NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session,
                                                                queue: .main) { [weak self] note in
            let message = (note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "unknown"
            MainActor.assumeIsolated { self?.status.text = "Camera error: \(message)" }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.status.text = "Interrupted: another app has the camera, or the app went to the background." }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVCaptureSession.didStartRunningNotification, object: session,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showDevice() }
        })

        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                if granted {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in
                        DispatchQueue.main.async { self.configure(position: .back) }
                    }
                } else {
                    self.status.text = "Camera access was denied."
                }
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = previewView.bounds
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if movieOutput.isRecording { movieOutput.stopRecording() }
        session.stopRunning()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func configure(position: AVCaptureDevice.Position) {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                ?? AVCaptureDevice.default(for: .video) else {
            status.text = "This device has no camera."
            return
        }
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        do {
            let input = try AVCaptureDeviceInput(device: camera)
            if session.canAddInput(input) { session.addInput(input) }
            if let microphone = AVCaptureDevice.default(for: .audio),
               AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
               let audio = try? AVCaptureDeviceInput(device: microphone), session.canAddInput(audio) {
                session.addInput(audio)
            }
        } catch {
            status.text = "Couldn't use the camera: \(error.localizedDescription)"
            session.commitConfiguration()
            return
        }
        if session.outputs.isEmpty {
            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
            if session.canAddOutput(movieOutput) { session.addOutput(movieOutput) }
        }
        session.sessionPreset = .high
        session.commitConfiguration()
        device = camera

        if previewLayer == nil {
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = previewView.bounds
            previewView.layer.addSublayer(layer)
            previewLayer = layer
        }
        if !session.isRunning { session.startRunning() }
        showDevice()
    }

    private func showDevice() {
        guard let device else { return }
        zoom.maximumValue = Float(min(device.maxAvailableVideoZoomFactor, 8))
        zoom.value = Float(device.videoZoomFactor)
        torchSwitch.isEnabled = device.hasTorch
        torchSwitch.isOn = device.torchMode == .on
        status.text = "\(device.localizedName), \(session.isRunning ? "running" : "stopped"). Tap the preview to focus there."
    }

    private func focus(at location: CGPoint) {
        guard let device, let layer = previewLayer else { return }
        let point = layer.captureDevicePointConverted(fromLayerPoint: location)
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
            status.text = String(format: "Focusing at (%.2f, %.2f) of the sensor.", point.x, point.y)
        } catch {
            status.text = "Couldn't focus: \(error.localizedDescription)"
        }
    }

    private func takePhoto() {
        let settings = AVCapturePhotoSettings()
        if photoOutput.supportedFlashModes.contains(.auto) { settings.flashMode = .auto }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    private func toggleRecording() {
        if movieOutput.isRecording {
            movieOutput.stopRecording()
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).mov")
        movieOutput.startRecording(to: url, recordingDelegate: self)
    }

    private func switchCamera() {
        let next: AVCaptureDevice.Position = device?.position == .front ? .back : .front
        configure(position: next)
    }

    private func torchChanged() {
        guard let device, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if torchSwitch.isOn { try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel) } else { device.torchMode = .off }
            device.unlockForConfiguration()
        } catch {
            status.text = "Couldn't change the torch: \(error.localizedDescription)"
        }
    }

    private func zoomChanged() {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = CGFloat(zoom.value)
            device.unlockForConfiguration()
        } catch {}
    }

    // MARK: AVCapturePhotoCaptureDelegate

    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        DispatchQueue.main.async {
            self.previewView.alpha = 0.3
            UIView.animate(withDuration: 0.25) { self.previewView.alpha = 1 }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = photo.fileDataRepresentation()
        DispatchQueue.main.async {
            if let error {
                self.status.text = "The photo failed: \(error.localizedDescription)"
            } else if let data, let image = UIImage(data: data) {
                self.thumbnail.image = image
                self.status.text = "Photo: \(Int(image.size.width))×\(Int(image.size.height)), \(data.count / 1024) KB of JPEG."
            }
        }
    }

    // MARK: AVCaptureFileOutputRecordingDelegate

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async {
            self.recordButton.setTitle("Stop", for: .normal)
            self.status.text = "Recording…"
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: (any Error)?) {
        let size = (try? FileManager.default.attributesOfItem(atPath: outputFileURL.path)[.size] as? NSNumber)?.intValue ?? 0
        DispatchQueue.main.async {
            self.recordButton.setTitle("Record", for: .normal)
            if let error {
                self.status.text = "The recording failed: \(error.localizedDescription)"
            } else {
                self.status.text = "Recorded \(size / 1024) KB into \(outputFileURL.lastPathComponent)."
            }
            try? FileManager.default.removeItem(at: outputFileURL)
        }
    }
}

/// A view that reports where a touch lifted inside it.
final class TapReportingView: UIView {
    var onTap: ((CGPoint) -> Void)?

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        if bounds.contains(point) { onTap?(point) }
    }
}

/// Lists the cameras and microphone with what they can do.
final class CaptureDevicesDemoViewController: UITableViewController {
    private var rows: [(title: String, detail: String)] = []

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Cameras"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera, .builtInDualWideCamera,
                          .builtInTripleCamera, .external, .microphone],
            mediaType: nil, position: .unspecified)
        rows = discovery.devices.map { device in
            var lines = ["\(device.uniqueID), \(device.deviceType.rawValue)"]
            if device.hasMediaType(.video) {
                let format = device.activeFormat
                lines.append(String(format: "Field of view %.0f°, zoom up to %.1f×", format.videoFieldOfView, device.maxAvailableVideoZoomFactor))
                lines.append("\(device.formats.count) formats; torch: \(device.hasTorch ? "yes" : "no"); autofocus: \(device.isFocusModeSupported(.continuousAutoFocus) ? "yes" : "no")")
                lines.append(String(format: "Exposure bias %.1f to %.1f EV, ISO %.0f to %.0f", device.minExposureTargetBias,
                                    device.maxExposureTargetBias, format.minISO, format.maxISO))
                lines.append("Stabilization: \(format.isVideoStabilizationModeSupported(.standard) ? "yes" : "no"); Center Stage: \(format.isCenterStageSupported ? "yes" : "no")")
                lines.append("Frame rates: " + format.videoSupportedFrameRateRanges
                    .map { String(format: "%.0f–%.0f fps", $0.minFrameRate, $0.maxFrameRate) }.joined(separator: ", "))
                lines.append("Photo sizes: " + format.supportedMaxPhotoDimensions.map { "\($0.width)×\($0.height)" }.joined(separator: ", "))
                lines.append("Manual exposure: \(device.isExposureModeSupported(.custom) ? "yes" : "no"); lens position: "
                             + "\(device.isLockingFocusWithCustomLensPositionSupported ? "yes" : "no"); white balance gains: "
                             + "\(device.isLockingWhiteBalanceWithCustomDeviceGainsSupported ? "yes" : "no")")
            }
            return (device.localizedName, lines.joined(separator: "\n"))
        }
        if rows.isEmpty { rows = [("No cameras", "This device lists no cameras or microphone.")] }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = rows[indexPath.row].title
        content.secondaryText = rows[indexPath.row].detail
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.selectionStyle = .none
        return cell
    }
}
