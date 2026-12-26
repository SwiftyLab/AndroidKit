import UIKit
import AVFoundation
import CoreMedia

/// Openly licensed sample videos the asset demos read over the network.
enum AVFoundationAssetsSamples {
    static let short = "https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4"
    static let long = "https://download.blender.org/peach/bigbuckbunny_movies/BigBuckBunny_320x180.mp4"
}

/// A scrolling column of controls with a URL field, shared by the asset demos.
@available(iOS 18.0, *)
class AVFoundationAssetsScreen: UIViewController {
    let stack = UIStackView()
    let urlField = UITextField()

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
        urlField.borderStyle = .roundedRect
        urlField.text = AVFoundationAssetsSamples.short
        urlField.autocapitalizationType = .none
        urlField.autocorrectionType = .no
        urlField.keyboardType = .URL
        urlField.font = .systemFont(ofSize: 13)
        stack.addArrangedSubview(urlField)
        let samples = UISegmentedControl(items: ["Trailer", "Short film"])
        samples.selectedSegmentIndex = 0
        samples.addAction(UIAction { [weak self] action in
            guard let control = action.sender as? UISegmentedControl else { return }
            self?.urlField.text = control.selectedSegmentIndex == 0 ? AVFoundationAssetsSamples.short : AVFoundationAssetsSamples.long
        }, for: .valueChanged)
        stack.addArrangedSubview(samples)
    }

    var url: URL? { URL(string: urlField.text ?? "") }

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

    static func describe(_ time: CMTime) -> String {
        guard time.isNumeric else { return time.isIndefinite ? "indefinite" : "invalid" }
        return String(format: "%.2f s", time.seconds)
    }
}

// MARK: - Inspector

/// Loads an asset's duration, tracks and metadata with the async property API.
@available(iOS 18.0, *)
final class AVFoundationAssetsInspectorViewController: AVFoundationAssetsScreen {
    private var output: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Asset inspector"
        addButton("Load the asset") { [weak self] in self?.load() }
        output = addLabel("Loads duration, tracks and common metadata.", font: .monospacedSystemFont(ofSize: 12, weight: .regular))
    }

    private func load() {
        guard let url else { return }
        output.text = "Loading…"
        let asset = AVURLAsset(url: url)
        Task { @MainActor in
            do {
                let (duration, tracks, metadata) = try await asset.load(.duration, .tracks, .commonMetadata)
                var lines = ["Duration: \(Self.describe(duration))", "Playable: \(try await asset.load(.isPlayable))", ""]
                for track in tracks {
                    lines.append("Track \(track.trackID): \(track.mediaType.rawValue)")
                    let (range, rate, language) = try await track.load(.timeRange, .estimatedDataRate, .languageCode)
                    lines.append("  range \(Self.describe(range.start)) + \(Self.describe(range.duration))")
                    if rate > 0 { lines.append("  \(Int(rate / 1000)) kbit/s") }
                    if let language { lines.append("  language \(language)") }
                    if track.mediaType == .video {
                        let (size, fps, transform) = try await track.load(.naturalSize, .nominalFrameRate, .preferredTransform)
                        lines.append("  \(Int(size.width))×\(Int(size.height)) at \(String(format: "%.2f", fps)) fps")
                        if !transform.isIdentity { lines.append("  rotated by its transform") }
                    }
                }
                lines.append("")
                lines.append(metadata.isEmpty ? "No common metadata" : "Common metadata:")
                for item in metadata {
                    var value = "-"
                    if let text = try await item.load(.stringValue) {
                        value = text
                    } else if let data = try await item.load(.dataValue) {
                        value = "\(data.count) bytes"
                    }
                    lines.append("  \(item.commonKey?.rawValue ?? "?"): \(value)")
                }
                output.text = lines.joined(separator: "\n")
            } catch {
                output.text = "Couldn't load: \(error.localizedDescription)\nstatus: \(asset.status(of: .duration))"
            }
        }
    }
}

// MARK: - Thumbnails

/// Generates frames at even steps through a video.
@available(iOS 18.0, *)
final class AVFoundationAssetsThumbnailsViewController: AVFoundationAssetsScreen {
    private let grid = UIStackView()
    private var status: UILabel!
    private var exact: UISwitch!
    private var generator: AVAssetImageGenerator?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Thumbnails"
        let row = UIStackView()
        row.spacing = 8
        let label = UILabel()
        label.text = "Exact frames (zero tolerance)"
        exact = UISwitch()
        row.addArrangedSubview(label)
        row.addArrangedSubview(exact)
        stack.addArrangedSubview(row)
        addButton("Make 6 thumbnails") { [weak self] in self?.generate() }
        addButton("Cancel") { [weak self] in self?.generator?.cancelAllCGImageGeneration() }
        status = addLabel()
        grid.axis = .vertical
        grid.spacing = 8
        stack.addArrangedSubview(grid)
    }

    private func generate() {
        guard let url else { return }
        grid.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 320, height: 320)
        generator.appliesPreferredTrackTransform = true
        if exact.isOn {
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
        }
        self.generator = generator
        status.text = "Generating…"
        Task { @MainActor in
            let duration = (try? await asset.load(.duration)) ?? CMTime(value: 30, timescale: 1)
            let seconds = duration.isNumeric ? duration.seconds : 30
            let times = (0..<6).map { CMTime(seconds: seconds * (Double($0) + 0.5) / 6, preferredTimescale: 600) }
            var made = 0
            for await result in generator.images(for: times) {
                let caption = UILabel()
                caption.font = .systemFont(ofSize: 12)
                do {
                    let image = try result.image
                    let view = UIImageView(image: UIImage(cgImage: image))
                    view.contentMode = .scaleAspectFit
                    view.heightAnchor.constraint(equalToConstant: 140).isActive = true
                    grid.addArrangedSubview(view)
                    caption.text = "asked \(Self.describe(result.requestedTime)), got \(Self.describe(try result.actualTime)), \(image.width)×\(image.height)"
                    made += 1
                } catch {
                    caption.text = "\(Self.describe(result.requestedTime)): \(error.localizedDescription)"
                }
                grid.addArrangedSubview(caption)
            }
            status.text = "Made \(made) of \(times.count)"
        }
    }
}

// MARK: - Queue and looper

/// Plays two items in turn, or loops the first seconds of one, with boundary observers marking progress.
@available(iOS 18.0, *)
final class AVFoundationAssetsQueueViewController: AVFoundationAssetsScreen {
    private let player = AVQueuePlayer()
    private let video = AVFoundationAssetsPlayerView()
    private var looper: AVPlayerLooper?
    private var boundary: Any?
    private var periodic: Any?
    private var status: UILabel!
    private var log: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Queue and looper"
        video.backgroundColor = .black
        video.heightAnchor.constraint(equalToConstant: 200).isActive = true
        stack.addArrangedSubview(video)
        video.playerLayer.player = player
        video.playerLayer.videoGravity = .resizeAspect
        status = addLabel("Nothing queued", font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        addButton("Queue this video, then the other sample") { [weak self] in self?.queueBoth() }
        addButton("Skip to the next item") { [weak self] in self?.player.advanceToNextItem() }
        addButton("Loop seconds 2 to 6 of this video") { [weak self] in self?.loop() }
        addButton("Stop looping") { [weak self] in self?.looper?.disableLooping() }
        addButton("Play / pause") { [weak self] in
            guard let player = self?.player else { return }
            if player.rate == 0 { player.play() } else { player.pause() }
        }
        log = addLabel("", font: .systemFont(ofSize: 12))
        periodic = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.update(time) }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        player.pause()
    }

    deinit {
        MainActor.assumeIsolated {
            if let periodic { player.removeTimeObserver(periodic) }
            if let boundary { player.removeTimeObserver(boundary) }
        }
    }

    private func item(_ string: String) -> AVPlayerItem? {
        URL(string: string).map { AVPlayerItem(url: $0) }
    }

    private func queueBoth() {
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        let first = urlField.text ?? AVFoundationAssetsSamples.short
        let second = first == AVFoundationAssetsSamples.short ? AVFoundationAssetsSamples.long : AVFoundationAssetsSamples.short
        for item in [item(first), item(second)].compactMap({ $0 }) {
            player.insert(item, after: nil)
        }
        watchBoundaries(at: [3, 10])
        player.play()
    }

    private func loop() {
        guard let template = item(urlField.text ?? AVFoundationAssetsSamples.short) else { return }
        player.removeAllItems()
        let range = CMTimeRange(start: CMTime(value: 2, timescale: 1), end: CMTime(value: 6, timescale: 1))
        looper = AVPlayerLooper(player: player, templateItem: template, timeRange: range)
        watchBoundaries(at: [4])
        player.play()
    }

    private func watchBoundaries(at seconds: [Double]) {
        if let boundary { player.removeTimeObserver(boundary) }
        let times = seconds.map { NSValue(time: CMTime(seconds: $0, preferredTimescale: 600)) }
        boundary = player.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.log.text = "Crossed a boundary at \(Self.describe(self.player.currentTime()))\n" + (self.log.text ?? "")
            }
        }
    }

    private func update(_ time: CMTime) {
        let items = player.items()
        let index = player.currentItem.flatMap { current in items.firstIndex { $0 === current } }
        var text = "Time \(Self.describe(time)), \(items.count) item(s) queued"
        if let index { text += ", playing #\(index + 1)" }
        if let looper { text += "\nLooper \(looper.status == .ready ? "ready" : "not looping"), loops: \(looper.loopCount)" }
        status.text = text
    }
}

/// A view whose own layer is the player layer, so the video follows the view's size wherever layout puts it.
final class AVFoundationAssetsPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

// MARK: - Export

/// Copies a stretch of a video into a new MP4 file, then reads the copy back.
@available(iOS 18.0, *)
final class AVFoundationAssetsExportViewController: AVFoundationAssetsScreen {
    private var start: UISlider!
    private var length: UISlider!
    private var range: UILabel!
    private var output: UILabel!
    private var progress: UIProgressView!
    private var audioOnly: UISwitch!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Trim and export"
        range = addLabel()
        start = UISlider()
        start.maximumValue = 40
        start.value = 5
        length = UISlider()
        length.minimumValue = 1
        length.maximumValue = 15
        length.value = 4
        for slider in [start!, length!] {
            slider.addAction(UIAction { [weak self] _ in self?.showRange() }, for: .valueChanged)
            stack.addArrangedSubview(slider)
        }
        let row = UIStackView()
        row.spacing = 8
        let label = UILabel()
        label.text = "Audio only (M4A)"
        audioOnly = UISwitch()
        row.addArrangedSubview(label)
        row.addArrangedSubview(audioOnly)
        stack.addArrangedSubview(row)
        addButton("Export") { [weak self] in self?.export() }
        progress = UIProgressView(progressViewStyle: .default)
        stack.addArrangedSubview(progress)
        output = addLabel("", font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        showRange()
    }

    private func showRange() {
        range.text = String(format: "From %.0f s for %.0f s", start.value.rounded(), length.value.rounded())
    }

    private func export() {
        guard let url else { return }
        let asset = AVURLAsset(url: url)
        let preset = audioOnly.isOn ? AVAssetExportPresetAppleM4A : AVAssetExportPresetPassthrough
        let type: AVFileType = audioOnly.isOn ? .m4a : .mp4
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            output.text = "No export session for \(preset)"
            return
        }
        session.timeRange = CMTimeRange(start: CMTime(seconds: Double(start.value.rounded()), preferredTimescale: 600),
                                        duration: CMTime(seconds: Double(length.value.rounded()), preferredTimescale: 600))
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("trimmed-\(UUID().uuidString).\(type == .m4a ? "m4a" : "mp4")")
        output.text = "Exporting…"
        progress.progress = 0
        Task { @MainActor in
            for await state in session.states(updateInterval: 0.25) {
                if case .exporting(let progress) = state { self.progress.progress = Float(progress.fractionCompleted) }
            }
        }
        Task { @MainActor in
            do {
                try await session.export(to: destination, as: type)
                progress.progress = 1
                let copy = AVURLAsset(url: destination)
                let (duration, tracks) = try await copy.load(.duration, .tracks)
                let bytes = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int) ?? 0
                output.text = """
                Wrote \(destination.lastPathComponent)
                \(bytes / 1024) KB, \(Self.describe(duration))
                Tracks: \(tracks.map(\.mediaType.rawValue).joined(separator: ", "))
                """
                try? FileManager.default.removeItem(at: destination)
            } catch {
                output.text = "Export failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Composition

/// Edits a composition of two stretches of a video and lists its tracks' segments after each edit.
@available(iOS 18.0, *)
final class AVFoundationAssetsCompositionViewController: AVFoundationAssetsScreen {
    private let composition = AVMutableComposition()
    private var output: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Composition editor"
        addButton("Insert 0–4 s, then 10–12 s") { [weak self] in self?.build() }
        addButton("Cut 1–2 s") { [weak self] in self?.edit { $0.removeTimeRange(Self.range(1, 2)) } }
        addButton("Play the first second over two") { [weak self] in self?.edit { $0.scaleTimeRange(Self.range(0, 1), toDuration: Self.time(2)) } }
        addButton("Insert a 1 s gap at the start") { [weak self] in self?.edit { $0.insertEmptyTimeRange(Self.range(0, 1)) } }
        addButton("Clear") { [weak self] in
            guard let self else { return }
            for track in composition.tracks { composition.removeTrack(track) }
            show()
        }
        output = addLabel("Insert some media to start.", font: .monospacedSystemFont(ofSize: 12, weight: .regular))
    }

    static func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }
    static func range(_ start: Double, _ end: Double) -> CMTimeRange { CMTimeRange(start: time(start), end: time(end)) }

    private func build() {
        guard let url else { return }
        let asset = AVURLAsset(url: url)
        output.text = "Loading…"
        Task { @MainActor in
            do {
                let end = composition.duration
                try await composition.insertTimeRange(Self.range(0, 4), of: asset, at: end)
                try await composition.insertTimeRange(Self.range(10, 12), of: asset, at: composition.duration)
                show()
            } catch {
                output.text = "Couldn't insert: \(error.localizedDescription)"
            }
        }
    }

    private func edit(_ change: (AVMutableComposition) -> Void) {
        change(composition)
        show()
    }

    private func show() {
        var lines = ["Duration: \(Self.describe(composition.duration))"]
        for track in composition.tracks {
            lines.append("")
            lines.append("Track \(track.trackID) (\(track.mediaType.rawValue)), \(Self.describe(track.timeRange.duration))")
            let segments: [AVCompositionTrackSegment] = track.segments
            for segment in segments {
                let mapping = segment.timeMapping
                let target = "\(Self.describe(mapping.target.start))–\(Self.describe(mapping.target.end))"
                lines.append(segment.isEmpty ? "  \(target): empty"
                    : "  \(target): source \(Self.describe(mapping.source.start))–\(Self.describe(mapping.source.end))")
            }
        }
        output.text = lines.joined(separator: "\n")
    }
}

// MARK: - Metadata identifiers

/// Converts between metadata keys, key spaces and identifiers, and filters items by language.
@available(iOS 18.0, *)
final class AVFoundationAssetsMetadataViewController: UITableViewController {
    private var rows: [(String, String)] = []

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Metadata identifiers"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        let pairs: [(Any, AVMetadataKeySpace)] = [
            (AVMetadataKey.iTunesMetadataKeySongName.rawValue, .iTunes),
            (AVMetadataKey.quickTimeMetadataKeyTitle.rawValue, .quickTimeMetadata),
            (AVMetadataKey.id3MetadataKeyLeadPerformer.rawValue, .id3),
            (AVMetadataKey.commonKeyArtwork.rawValue, .common),
            ("com.example.custom key", .quickTimeMetadata),
        ]
        for (key, space) in pairs {
            let identifier = AVMetadataItem.identifier(forKey: key, keySpace: space)
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            rows.append(("\(space.rawValue) \(key)", "\(identifier?.rawValue ?? "nil") → common \(item.commonKey?.rawValue ?? "none")"))
        }
        let titles = [("en", "Evening"), ("fr", "Soir"), ("de", "Abend")].map { language, text -> AVMetadataItem in
            let item = AVMutableMetadataItem()
            item.identifier = .commonIdentifierTitle
            item.value = text as NSString
            item.extendedLanguageTag = language
            return item
        }
        let preferred = AVMetadataItem.metadataItems(from: titles, filteredAndSortedAccordingToPreferredLanguages: ["fr", "en"])
        rows.append(("Titles in en, fr, de, kept for fr, en", preferred.compactMap(\.extendedLanguageTag).joined(separator: ", ")))
        let location = AVMutableMetadataItem()
        location.identifier = .quickTimeMetadataLocationISO6709
        location.value = "+48.8584+002.2945/" as NSString
        let shared = AVMetadataItem.metadataItems(from: titles + [location], filteredBy: .forSharing())
        rows.append(("Shared of 4 items", "\(shared.count) (the location is dropped)"))
        let error = AVError(.fileAlreadyExists)
        rows.append(("AVError.fileAlreadyExists", "\((error as NSError).domain) \((error as NSError).code)"))
        rows.append(("NSValue(time:)", AVFoundationAssetsScreen.describe(NSValue(time: CMTime(value: 1001, timescale: 30000)).timeValue)))
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        var content = UIListContentConfiguration.subtitleCell()
        content.text = rows[indexPath.row].0
        content.secondaryText = rows[indexPath.row].1
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.selectionStyle = .none
        return cell
    }
}
