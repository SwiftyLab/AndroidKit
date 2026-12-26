import AVKit
import UIKit

/// The view a player layer draws in.
private final class PictureInPicturePlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// `AVPictureInPictureController` for a player layer: whether it's supported and possible, starting and stopping
/// it, starting on its own when the app is left while the video plays, and the delegate's calls as they come.
final class MediaUIPictureInPictureDemoViewController: MediaUIDemoBase, AVPictureInPictureControllerDelegate {
    private let playerView = PictureInPicturePlayerView()
    private let player = AVPlayer(url: URL(string: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4")!)
    private var controller: AVPictureInPictureController?
    private var stateLabel = UILabel()
    private var logLabel = UILabel()
    private var log: [String] = []
    private let automatic = UISwitch()
    private var timer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Player")
        playerView.backgroundColor = .black
        playerView.playerLayer.player = player
        playerView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        stack.addArrangedSubview(playerView)
        button("Play or pause") { [weak self] in
            guard let self else { return }
            if self.player.rate > 0 { self.player.pause() } else { self.player.play() }
        }

        header("Picture in Picture")
        stateLabel = note()
        let start = button("Start Picture in Picture") { [weak self] in self?.controller?.startPictureInPicture() }
        start.configuration?.image = AVPictureInPictureController.pictureInPictureButtonStartImage
        let stop = button("Stop Picture in Picture") { [weak self] in self?.controller?.stopPictureInPicture() }
        stop.configuration?.image = AVPictureInPictureController.pictureInPictureButtonStopImage
        let row = UIStackView()
        row.spacing = 12
        let label = UILabel()
        label.text = "Start on its own when leaving the app"
        label.numberOfLines = 0
        row.addArrangedSubview(label)
        automatic.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.controller?.canStartPictureInPictureAutomaticallyFromInline = self.automatic.isOn
        }, for: .valueChanged)
        row.addArrangedSubview(automatic)
        stack.addArrangedSubview(row)
        note("Android needs android:supportsPictureInPicture=\"true\" on the activity in the manifest.")

        header("Delegate")
        logLabel = note("Nothing yet.")

        controller = AVPictureInPictureController(playerLayer: playerView.playerLayer)
        controller?.delegate = self
        player.play()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateState() }
        }
        updateState()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard controller?.isPictureInPictureActive != true else { return }
        player.pause()
        controller?.canStartPictureInPictureAutomaticallyFromInline = false
        automatic.isOn = false
    }

    deinit {
        timer?.invalidate()
    }

    private func updateState() {
        guard let controller else { return }
        let supported = AVPictureInPictureController.isPictureInPictureSupported()
        stateLabel.text = "Supported: \(supported ? "yes" : "no"), possible: \(controller.isPictureInPicturePossible ? "yes" : "no"), "
            + "active: \(controller.isPictureInPictureActive ? "yes" : "no")"
    }

    private func add(_ entry: String) {
        log.insert(entry, at: 0)
        logLabel.text = log.prefix(8).joined(separator: "\n")
        updateState()
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        add("will start")
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        add("did start")
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error) {
        add("failed to start (error \((error as NSError).code))")
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        add("will stop")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        add("did stop")
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        add("restore the user interface")
        completionHandler(true)
    }
}
