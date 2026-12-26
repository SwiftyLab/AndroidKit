import UIKit
import AVFoundation
import CoreMedia

/// An openly licensed HLS test stream the stream demo reads.
enum AVFoundationStreamSamples {
    static let stream = "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
}

// MARK: - Streams and downloads

/// Lists a stream's variants and media selection options, and downloads it for offline playback.
@available(iOS 18.0, *)
final class AVFoundationAssetsStreamViewController: AVFoundationAssetsScreen {
    private var output: UILabel!
    private var progress: UIProgressView!
    private var session: AVAssetDownloadURLSession?
    private var task: AVAssetDownloadTask?
    private var observation: NSKeyValueObservation?
    private var downloaded: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Streams and downloads"
        urlField.text = AVFoundationStreamSamples.stream
        addButton("Load variants and options") { [weak self] in self?.inspect() }
        addButton("Download the smallest variant") { [weak self] in self?.download() }
        addButton("Cancel the download") { [weak self] in self?.task?.cancel() }
        addButton("Play the download") { [weak self] in self?.playOffline() }
        progress = UIProgressView(progressViewStyle: .default)
        stack.addArrangedSubview(progress)
        output = addLabel("Reads the multivariant playlist's variants and renditions.", font: .monospacedSystemFont(ofSize: 12, weight: .regular))
    }

    private func inspect() {
        guard let url else { return }
        output.text = "Loading…"
        let asset = AVURLAsset(url: url)
        Task { @MainActor in
            do {
                var lines: [String] = []
                let variants = try await asset.load(.variants)
                lines.append("\(variants.count) variants")
                for variant in variants {
                    var line = "  \(Int((variant.peakBitRate ?? 0) / 1000)) kbit/s"
                    if let video = variant.videoAttributes {
                        line += ", \(Int(video.presentationSize.width))×\(Int(video.presentationSize.height))"
                        if let rate = video.nominalFrameRate { line += " at \(Int(rate)) fps" }
                    }
                    lines.append(line)
                }
                for characteristic in [AVMediaCharacteristic.audible, .legible] {
                    guard let group = try await asset.loadMediaSelectionGroup(for: characteristic) else { continue }
                    lines.append("")
                    lines.append("\(characteristic.rawValue): \(group.options.count) options")
                    for option in group.options {
                        let mark = option == group.defaultOption ? " (default)" : ""
                        lines.append("  \(option.displayName) [\(option.extendedLanguageTag ?? "und")]\(mark)")
                    }
                }
                let configurations = await AVAssetPlaybackAssistant(asset: asset).playbackConfigurationOptions
                lines.append("")
                lines.append("Playback configurations: \(configurations.isEmpty ? "none" : configurations.map(\.rawValue).joined(separator: ", "))")
                output.text = lines.joined(separator: "\n")
            } catch {
                output.text = "Couldn't load: \(error.localizedDescription)"
            }
        }
    }

    private func download() {
        guard let url else { return }
        #if os(Android)
        let sessionConfiguration = URLSessionConfiguration.default
        #else
        // iOS downloads streams in a background session only.
        let sessionConfiguration = URLSessionConfiguration.background(withIdentifier: "stream-demo-\(UUID().uuidString)")
        #endif
        let session = AVAssetDownloadURLSession(configuration: sessionConfiguration, assetDownloadDelegate: DownloadDelegate(screen: self),
                                                delegateQueue: .main)
        let configuration = AVAssetDownloadConfiguration(asset: AVURLAsset(url: url), title: "Stream demo")
        configuration.primaryContentConfiguration.variantQualifiers = [
            AVAssetVariantQualifier(predicate: AVAssetVariantQualifier.predicate(forPresentationHeight: 400, operatorType: .lessThanOrEqualTo)),
        ]
        let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let fraction = Float(progress.fractionCompleted)
            DispatchQueue.main.async { self?.progress.progress = fraction }
        }
        self.session = session
        self.task = task
        output.text = "Downloading…"
        task.resume()
    }

    fileprivate func finished(_ location: URL?, _ error: (any Error)?) {
        if let error {
            output.text = "Download failed: \(error.localizedDescription)"
        } else if let location {
            downloaded = location
            output.text = "Downloaded to \(location.lastPathComponent)"
        }
    }

    private func playOffline() {
        guard let downloaded else {
            output.text = "Download the stream first."
            return
        }
        let asset = AVURLAsset(url: downloaded)
        output.text = "Offline: \(asset.assetCache?.isPlayableOffline == true ? "playable" : "not playable")"
        let player = AVPlayer(url: downloaded)
        let controller = UIViewController()
        controller.title = "Offline playback"
        let layerView = PlayerLayerView()
        layerView.playerLayer.player = player
        controller.view = layerView
        navigationController?.pushViewController(controller, animated: true)
        player.play()
    }

    private final class DownloadDelegate: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
        weak var screen: AVFoundationAssetsStreamViewController?
        var location: URL?

        init(screen: AVFoundationAssetsStreamViewController) { self.screen = screen }

        func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
            self.location = location
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            let location = self.location, screen = self.screen
            DispatchQueue.main.async { screen?.finished(location, error) }
        }
    }

    private final class PlayerLayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

// MARK: - Video composition

/// Draws frames of a video through a video composition: a zoom and a fade, made by layer instruction ramps.
@available(iOS 18.0, *)
final class AVFoundationAssetsVideoCompositionViewController: AVFoundationAssetsScreen {
    private let row = UIStackView()
    private var status: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Video composition"
        addButton("Draw 4 composed frames") { [weak self] in self?.draw() }
        status = addLabel("A transform ramp zooms in and an opacity ramp fades out over the first seconds.")
        row.axis = .vertical
        row.spacing = 8
        stack.addArrangedSubview(row)
    }

    private func draw() {
        guard let url else { return }
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        status.text = "Drawing…"
        let asset = AVURLAsset(url: url)
        Task { @MainActor in
            do {
                guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                    status.text = "No video track"
                    return
                }
                let size = try await track.load(.naturalSize)
                let ramp = CMTimeRange(start: .zero, duration: CMTime(value: 4, timescale: 1))
                var layer = AVVideoCompositionLayerInstruction.Configuration(assetTrack: track)
                layer.addTransformRamp(.init(timeRange: ramp, start: .identity,
                                             end: CGAffineTransform(translationX: -size.width / 4, y: -size.height / 4).scaledBy(x: 1.5, y: 1.5)))
                layer.addOpacityRamp(.init(timeRange: ramp, start: 1, end: 0.2))
                let instruction = AVVideoCompositionInstruction(configuration: .init(
                    backgroundColor: UIColor.systemIndigo.cgColor, layerInstructions: [AVVideoCompositionLayerInstruction(configuration: layer)],
                    timeRange: CMTimeRange(start: .zero, duration: try await asset.load(.duration))))
                var configuration = try await AVVideoComposition.Configuration(for: asset)
                configuration.instructions = [instruction]
                let composition = AVVideoComposition(configuration: configuration)
                let valid = try await composition.isValid(for: asset, timeRange: CMTimeRange(start: .zero, duration: .positiveInfinity), validationDelegate: nil)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.videoComposition = composition
                generator.maximumSize = CGSize(width: 320, height: 320)
                for second in [0.0, 1.5, 3.0, 4.5] {
                    let (image, _) = try await generator.image(at: CMTime(seconds: second, preferredTimescale: 600))
                    let view = UIImageView(image: UIImage(cgImage: image))
                    view.contentMode = .scaleAspectFit
                    view.heightAnchor.constraint(equalToConstant: 140).isActive = true
                    row.addArrangedSubview(view)
                }
                status.text = "Composition \(valid ? "is valid" : "isn't valid"), \(Int(composition.renderSize.width))×\(Int(composition.renderSize.height))"
            } catch {
                status.text = "Couldn't draw: \(error.localizedDescription)"
            }
        }
    }
}
