import AVKit
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// An embedded player view controller: a video from a URL or the photo library, its speeds, the Picture in
/// Picture answer and where audio plays.
final class MediaUIVideoPlayerDemoViewController: MediaUIDemoBase, PHPickerViewControllerDelegate, AVPictureInPictureControllerDelegate {
    private let playerController = AVPlayerViewController()
    private let urlField = UITextField()
    private let speeds = UISegmentedControl()
    private var stateLabel = UILabel()
    private var pipLabel = UILabel()
    private var routeLabel = UILabel()
    private var pictureInPicture: AVPictureInPictureController?
    private var timeObserver: Any?

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Player")
        addChild(playerController)
        playerController.view.heightAnchor.constraint(equalToConstant: 220).isActive = true
        stack.addArrangedSubview(playerController.view)
        playerController.didMove(toParent: self)
        stateLabel = note("Load a video, then tap it to play or pause.")

        urlField.borderStyle = .roundedRect
        urlField.autocapitalizationType = .none
        urlField.keyboardType = .URL
        urlField.text = "https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4"
        stack.addArrangedSubview(urlField)
        button("Play the URL") { [weak self] in
            guard let self, let url = URL(string: self.urlField.text ?? "") else { return }
            self.load(url)
        }
        button("Pick a video from the library") { [weak self] in self?.pickVideo() }

        header("Speed")
        for (index, speed) in playerController.speeds.enumerated() {
            speeds.insertSegment(withTitle: speed.localizedNumericName, at: index, animated: false)
        }
        speeds.selectedSegmentIndex = playerController.speeds.firstIndex { $0.rate == 1 } ?? 0
        speeds.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let speed = self.playerController.speeds[self.speeds.selectedSegmentIndex]
            self.playerController.selectSpeed(speed)
            self.updateState()
        }, for: .valueChanged)
        stack.addArrangedSubview(speeds)

        header("Picture in Picture")
        let supported = AVPictureInPictureController.isPictureInPictureSupported()
        pipLabel = note("Supported on this device: \(supported ? "yes" : "no").")
        let pipButton = button("Start Picture in Picture") { [weak self] in self?.startPictureInPicture() }
        pipButton.configuration?.image = AVPictureInPictureController.pictureInPictureButtonStartImage

        header("Audio route")
        routeLabel = note()
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        picker.tintColor = .systemBlue
        picker.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(picker)
        button("Prepare the route for playback") { [weak self] in
            AVAudioSession.sharedInstance().prepareRouteSelectionForPlayback { play, route in
                let place: String
                switch route {
                case .local: place = "this device"
                case .external: place = "an external device"
                default: place = "nowhere yet"
                }
                DispatchQueue.main.async { self?.routeLabel.text = "Start playback: \(play ? "yes" : "no"), on \(place)." }
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        playerController.player?.pause()
    }

    private var statusObservation: NSKeyValueObservation?

    private func load(_ url: URL) {
        if let timeObserver, let old = playerController.player { old.removeTimeObserver(timeObserver) }
        let player = AVPlayer(url: url)
        playerController.player = player
        if let speed = playerController.selectedSpeed { playerController.selectSpeed(speed) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateState() }
        }
        statusObservation = player.currentItem?.observe(\.status) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateState() }
        }
        pictureInPicture = nil
        player.play()
        updateState()
    }

    private func updateState() {
        guard let player = playerController.player else { return }
        let now = player.currentTime().seconds
        let total = player.currentItem?.duration.seconds ?? .nan
        let time = total.isFinite ? String(format: "%.1f / %.1f s", now, total) : String(format: "%.1f s", now)
        let speed = playerController.selectedSpeed?.localizedName ?? "?"
        if let item = player.currentItem, item.status == .failed {
            stateLabel.text = "Failed: \(item.error?.localizedDescription ?? "unknown error")"
            return
        }
        stateLabel.text = "\(player.rate > 0 ? "Playing" : "Paused") \(time), speed \(speed), ready: \(playerController.isReadyForDisplay ? "yes" : "no")"
    }

    private func pickVideo() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .videos
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, _ in
            guard let url else { return }
            // The file goes away when the handler returns: keep a copy.
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).\(url.pathExtension)")
            try? FileManager.default.copyItem(at: url, to: copy)
            DispatchQueue.main.async { self?.load(copy) }
        }
    }

    private func startPictureInPicture() {
        let layer = AVPlayerLayer(player: playerController.player)
        guard let controller = AVPictureInPictureController(playerLayer: layer) else {
            pipLabel.text = "No Picture in Picture controller for this layer."
            return
        }
        controller.delegate = self
        pictureInPicture = controller
        pipLabel.text = "Asking…"
        controller.startPictureInPicture()
    }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.pipLabel.text = "Picture in Picture started." }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.pipLabel.text = "Picture in Picture stopped." }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: any Error) {
        let code = (error as NSError).code
        Task { @MainActor in self.pipLabel.text = "Couldn't start (error \(code)): Picture in Picture isn't available here or now." }
    }
}
