import Foundation
import UIKit
import Photos
import UniformTypeIdentifiers
import UIKitPlatform

/// Which kinds of photos and videos the picker offers. Android's photo picker tells only images from videos, so
/// a filter here picks images, videos or both: the image kinds (Live Photos, screenshots, panoramas, ...) count
/// as images and the video kinds as videos.
public struct PHPickerFilter: Hashable, Sendable {
    indirect enum Rule: Hashable, Sendable {
        case kind(Kind)
        case any([Rule])
        case all([Rule])
        case not(Rule)
    }

    enum Kind: String, Hashable, Sendable {
        case images, videos, livePhotos, depthEffectPhotos, bursts, panoramas, screenshots, screenRecordings
        case cinematicVideos, slomoVideos, timelapseVideos, spatialMedia, landscapeAspectRatio, portraitAspectRatio

        var isVideo: Bool {
            switch self {
            case .videos, .screenRecordings, .cinematicVideos, .slomoVideos, .timelapseVideos: return true
            default: return false
            }
        }
    }

    let rule: Rule

    public static let images = PHPickerFilter(rule: .kind(.images))
    public static let videos = PHPickerFilter(rule: .kind(.videos))
    public static let livePhotos = PHPickerFilter(rule: .kind(.livePhotos))
    public static let depthEffectPhotos = PHPickerFilter(rule: .kind(.depthEffectPhotos))
    public static let bursts = PHPickerFilter(rule: .kind(.bursts))
    public static let panoramas = PHPickerFilter(rule: .kind(.panoramas))
    public static let screenshots = PHPickerFilter(rule: .kind(.screenshots))
    public static let screenRecordings = PHPickerFilter(rule: .kind(.screenRecordings))
    public static let cinematicVideos = PHPickerFilter(rule: .kind(.cinematicVideos))
    public static let slomoVideos = PHPickerFilter(rule: .kind(.slomoVideos))
    public static let timelapseVideos = PHPickerFilter(rule: .kind(.timelapseVideos))
    public static let spatialMedia = PHPickerFilter(rule: .kind(.spatialMedia))
    /// Photos wider than they're tall: some images, to Android's picker.
    public static let landscapeAspectRatio = PHPickerFilter(rule: .kind(.landscapeAspectRatio))
    /// Photos taller than they're wide: some images, to Android's picker.
    public static let portraitAspectRatio = PHPickerFilter(rule: .kind(.portraitAspectRatio))

    public static func == (a: PHPickerFilter, b: PHPickerFilter) -> Bool { a.rule == b.rule }
    public func hash(into hasher: inout Hasher) { hasher.combine(rule) }

    public static func any(of subfilters: [PHPickerFilter]) -> PHPickerFilter { PHPickerFilter(rule: .any(subfilters.map(\.rule))) }
    public static func all(of subfilters: [PHPickerFilter]) -> PHPickerFilter { PHPickerFilter(rule: .all(subfilters.map(\.rule))) }
    public static func not(_ filter: PHPickerFilter) -> PHPickerFilter { PHPickerFilter(rule: .not(filter.rule)) }
    public static func playbackStyle(_ playbackStyle: PHAsset.PlaybackStyle) -> PHPickerFilter {
        PHPickerFilter(rule: .kind(playbackStyle == .video || playbackStyle == .videoLooping ? .videos : .images))
    }

    /// Whether some items of this broad kind (images or videos) pass, which is what Android's picker can be told.
    func allows(video: Bool) -> Bool { Self.share(rule, video: video) != .none }

    /// How many of the images (or videos) a rule passes. Only `.images` and `.videos` are whole kinds; the
    /// others (screenshots, Live Photos, ...) are some of one, so `.all(of: [.images, .not(.screenshots)])` still
    /// passes some images.
    private enum Share { case none, some, all }

    private static func share(_ rule: Rule, video: Bool) -> Share {
        switch rule {
        case .kind(let k):
            guard k.isVideo == video else { return .none }
            return k == .images || k == .videos ? .all : .some
        case .any(let rules):
            let shares = rules.map { share($0, video: video) }
            return shares.contains(.all) ? .all : shares.contains(.some) ? .some : .none
        case .all(let rules):
            let shares = rules.map { share($0, video: video) }
            return shares.contains(.none) ? .none : shares.allSatisfy { $0 == .all } ? .all : .some
        case .not(let r):
            switch share(r, video: video) {
            case .none: return .all
            case .some: return .some
            case .all: return .none
            }
        }
    }
}

/// What the picker shows and returns.
public struct PHPickerConfiguration: Hashable, Sendable {
    public enum AssetRepresentationMode: Int, Hashable, Sendable {
        case automatic = 0, current = 1, compatible = 2

        public static func == (a: PHPickerConfiguration.AssetRepresentationMode, b: PHPickerConfiguration.AssetRepresentationMode) -> Bool {
            a.rawValue == b.rawValue
        }
    }

    public enum Selection: Int, Hashable, Sendable {
        case `default` = 0, ordered = 1, continuous = 2, continuousAndOrdered = 3

        public static func == (a: PHPickerConfiguration.Selection, b: PHPickerConfiguration.Selection) -> Bool { a.rawValue == b.rawValue }
    }

    /// Changes to a picker that's showing (`updatePicker(using:)`); nil leaves a setting as it is.
    public struct Update: Hashable, Sendable {
        public var selectionLimit: Int?
        public var minimumSelectionLimit: Int?
        public var edgesWithoutContentMargins: NSDirectionalRectEdge?
        public var searchText: PHPickerSearchText?
        public var prompt: String?
        public var title: String?
        public var primaryButtonType: PHPickerPrimaryButtonType?
        public var secondaryButtonType: PHPickerSecondaryButtonType?
        public var containerIdentifier: String?

        public init() {}

        public static func == (a: PHPickerConfiguration.Update, b: PHPickerConfiguration.Update) -> Bool {
            a.selectionLimit == b.selectionLimit && a.minimumSelectionLimit == b.minimumSelectionLimit
                && a.edgesWithoutContentMargins?.rawValue == b.edgesWithoutContentMargins?.rawValue && a.searchText == b.searchText
                && a.prompt == b.prompt && a.title == b.title && a.primaryButtonType == b.primaryButtonType
                && a.secondaryButtonType == b.secondaryButtonType && a.containerIdentifier == b.containerIdentifier
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(selectionLimit)
            hasher.combine(minimumSelectionLimit)
            hasher.combine(edgesWithoutContentMargins?.rawValue)
            hasher.combine(searchText)
            hasher.combine(prompt)
            hasher.combine(title)
            hasher.combine(primaryButtonType)
            hasher.combine(secondaryButtonType)
            hasher.combine(containerIdentifier)
        }

        /// Applies the settings this update has to a configuration.
        func apply(to configuration: inout PHPickerConfiguration) {
            if let selectionLimit { configuration.selectionLimit = selectionLimit }
            if let minimumSelectionLimit { configuration.minimumSelectionLimit = minimumSelectionLimit }
            if let edgesWithoutContentMargins { configuration.edgesWithoutContentMargins = edgesWithoutContentMargins }
            if let searchText { configuration.searchText = searchText }
            if let prompt { configuration.prompt = prompt }
            if let title { configuration.title = title }
            if let primaryButtonType { configuration.primaryButtonType = primaryButtonType }
            if let secondaryButtonType { configuration.secondaryButtonType = secondaryButtonType }
            if let containerIdentifier { configuration.containerIdentifier = containerIdentifier }
        }
    }

    /// 1 by default; 0 for no limit (Android caps it at its picker's maximum).
    public var selectionLimit = 1
    /// Kept: Android's picker can't require a number of items. Fewer than this may come back.
    public var minimumSelectionLimit: Int?
    /// Nil for images and videos.
    public var filter: PHPickerFilter?
    public var preferredAssetRepresentationMode: AssetRepresentationMode = .automatic
    public var selection: Selection = .default
    /// Kept for the API: Android's picker can't start with items selected.
    public var preselectedAssetIdentifiers: [String] = []
    /// Kept: Android's picker is always full size.
    public var mode: PHPickerMode = .default
    /// Kept for the API: Android's picker has its own capabilities.
    public var disabledCapabilities: PHPickerCapabilities = []
    /// Kept: Android's picker lays itself out.
    public var edgesWithoutContentMargins: NSDirectionalRectEdge = []
    /// Kept: Android's picker removes the location from what it hands over unless the app may read media
    /// locations (`ACCESS_MEDIA_LOCATION`), and keeps the rest.
    public var metadataOptions: PHPickerMetadataOptions = []
    /// Kept: Android's picker has its own search.
    public var searchText: PHPickerSearchText?
    /// Kept: Android's picker has its own buttons.
    public var primaryButtonType: PHPickerPrimaryButtonType = .automatic
    public var secondaryButtonType: PHPickerSecondaryButtonType = .automatic
    /// Kept: Android's picker lays out its own grid.
    public var aspectRatio: PHPickerAspectRatio?
    /// Kept: Android's picker shows the device's albums.
    public var containerIdentifier: String?
    /// Kept: Android's picker shows its own prompt and title.
    public var prompt: String?
    public var title: String?
    let withLibrary: Bool

    /// Results carry no asset identifiers.
    public init() { withLibrary = false }

    /// Results carry the picked items' identifiers: their `content://` URIs from Android's picker.
    public init(photoLibrary: PHPhotoLibrary) { withLibrary = true }

    public static func == (a: PHPickerConfiguration, b: PHPickerConfiguration) -> Bool {
        a.selectionLimit == b.selectionLimit && a.minimumSelectionLimit == b.minimumSelectionLimit && a.filter == b.filter
            && a.preferredAssetRepresentationMode == b.preferredAssetRepresentationMode && a.selection == b.selection
            && a.preselectedAssetIdentifiers == b.preselectedAssetIdentifiers && a.mode == b.mode
            && a.disabledCapabilities == b.disabledCapabilities && a.edgesWithoutContentMargins.rawValue == b.edgesWithoutContentMargins.rawValue
            && a.metadataOptions == b.metadataOptions && a.searchText == b.searchText && a.primaryButtonType == b.primaryButtonType
            && a.secondaryButtonType == b.secondaryButtonType && a.aspectRatio == b.aspectRatio
            && a.containerIdentifier == b.containerIdentifier && a.prompt == b.prompt && a.title == b.title
            && a.withLibrary == b.withLibrary
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(selectionLimit)
        hasher.combine(filter)
        hasher.combine(selection)
        hasher.combine(preselectedAssetIdentifiers)
        hasher.combine(mode)
        hasher.combine(title)
        hasher.combine(withLibrary)
    }
}

/// A picked item: its file, through an item provider, and its identifier when the configuration named the library.
public struct PHPickerResult: Hashable, @unchecked Sendable {
    public let itemProvider: NSItemProvider
    public let assetIdentifier: String?

    public init(itemProvider: NSItemProvider, assetIdentifier: String?) {
        self.itemProvider = itemProvider
        self.assetIdentifier = assetIdentifier
    }

    public static func == (a: PHPickerResult, b: PHPickerResult) -> Bool { a.itemProvider === b.itemProvider && a.assetIdentifier == b.assetIdentifier }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(itemProvider)); h.combine(assetIdentifier) }

    /// A small JPEG (PNG without the system's encoder) of a picked image, written to the temporary folder: at most 120 pixels on its longest side
    /// for `.small` and 360 for `.standard`, never larger than the image. Videos have no thumbnail here and fail
    /// with `CocoaError.featureUnsupported`. The handler runs on the main queue.
    public func requestThumbnailImageURL(preferredSize: PHPickerThumbnailSize, resultHandler: @escaping (Result<URL, any Error>) -> Void) {
        let image = UTType.image.identifier
        guard itemProvider.hasItemConformingToTypeIdentifier(image) else {
            DispatchQueue.main.async { resultHandler(.failure(CocoaError(.featureUnsupported))) }
            return
        }
        let maximum = preferredSize.maximumPixels
        nonisolated(unsafe) let handler = resultHandler
        _ = itemProvider.loadDataRepresentation(forTypeIdentifier: image) { data, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let data, let picture = UIImage(data: data), picture.size.width > 0, picture.size.height > 0 else {
                        handler(.failure(error ?? CocoaError(.fileReadCorruptFile)))
                        return
                    }
                    handler(Result { try PHPickerResult.thumbnail(of: picture, maximum: maximum) })
                }
            }
        }
    }

    @MainActor static func thumbnail(of picture: UIImage, maximum: CGFloat) throws -> URL {
        let pixels = CGSize(width: picture.size.width * picture.scale, height: picture.size.height * picture.scale)
        let factor = min(1, maximum / max(pixels.width, pixels.height))
        let size = CGSize(width: max(1, (pixels.width * factor).rounded()), height: max(1, (pixels.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            picture.draw(in: CGRect(origin: .zero, size: size))
        }
        // JPEG through the system's encoder; PNG where there's none.
        let (data, ext) = image.jpegData(compressionQuality: 0.85).map { ($0, "jpg") } ?? (image.pngData() ?? Data(), "png")
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PhotosUI-thumbnail-\(UUID().uuidString).\(ext)")
        try data.write(to: url)
        return url
    }
}

@preconcurrency @MainActor public protocol PHPickerViewControllerDelegate: AnyObject {
    /// The picked items, or none when the user cancelled. Dismissing the picker is the delegate's job, as on iOS.
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult])
    /// The picker's primary button was tapped. Never called on Android: its picker has its own buttons.
    func pickerDidPerformPrimaryAction(_ picker: PHPickerViewController)
    /// The picker's secondary button was tapped. Never called on Android.
    func pickerDidPerformSecondaryAction(_ picker: PHPickerViewController)
}

extension PHPickerViewControllerDelegate {
    public func pickerDidPerformPrimaryAction(_ picker: PHPickerViewController) {}
    public func pickerDidPerformSecondaryAction(_ picker: PHPickerViewController) {}
}

/// Android's photo picker (`ACTION_PICK_IMAGES`, or `ACTION_GET_CONTENT` where it's missing). Present it; it starts
/// the system picker when it appears and tells the delegate when the user is done, still presented. The picked
/// files are copied into the app's temporary folder, and each result's item provider has the copy (as the type
/// its extension names: `canLoadObject(ofClass: UIImage.self)`, `loadDataRepresentation`, `loadFileRepresentation`).
/// Without AndroidKit's Java helper the delegate gets no results.
@preconcurrency @MainActor open class PHPickerViewController: UIViewController {
    public let configuration: PHPickerConfiguration
    open weak var delegate: (any PHPickerViewControllerDelegate)?
    /// The configuration with the updates made before the system picker opened.
    var _current: PHPickerConfiguration
    private var started = false
    private var ended = false

    public init(configuration: PHPickerConfiguration) {
        self.configuration = configuration
        _current = configuration
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder: NSCoder) {
        configuration = PHPickerConfiguration()
        _current = configuration
        super.init(coder: coder)
    }

    open override func loadView() {
        let v = UIView(frame: UIScreen.main.bounds)
        v.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        view = v
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        ended = false
        if !start() {
            Platforms.current?.log(.warning, "PhotosUI: the photo picker isn't available")
            DispatchQueue.main.async { [weak self] in self?.finish([]) }
        }
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if presentingViewController == nil { started = false }
    }

    private static var documents: (any DocumentServices)? {
        DocumentServicesOverride.documents ?? (Platforms.current as? any DocumentServicesProviding)?.documentServices
    }

    private func start() -> Bool {
        guard let documents = Self.documents else { return false }
        let filter = _current.filter
        var images = filter?.allows(video: false) ?? true
        let videos = filter?.allows(video: true) ?? true
        if !images && !videos { images = true }
        let directory = (NSTemporaryDirectory() as NSString).appendingPathComponent("PhotosUI-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        return documents.pickMedia(images: images, videos: videos, limit: max(0, _current.selectionLimit), copyTo: directory) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch result {
                case .picked(let files): self.finish(files.compactMap(self.result(for:)))
                case .cancelled: self.finish([])
                case .failed(let message):
                    Platforms.current?.log(.warning, "PhotosUI: the photo picker failed: \(message)")
                    self.finish([])
                }
            }
        }
    }

    func result(for file: PickedFile) -> PHPickerResult? {
        let url = URL(fileURLWithPath: file.path)
        guard let provider = NSItemProvider(contentsOf: url) else { return nil }
        if let mime = file.mimeType, let type = UTType(mimeType: mime), UTType(filenameExtension: url.pathExtension) == nil {
            // A copy without an extension: its MIME type says what it is.
            provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { completion in
                completion(url, false, nil)
                return nil
            }
        }
        provider.suggestedName = (file.name as NSString).deletingPathExtension
        return PHPickerResult(itemProvider: provider, assetIdentifier: _current.withLibrary ? file.sourceURI : nil)
    }

    private func finish(_ results: [PHPickerResult]) {
        guard !ended else { return }
        ended = true
        if let delegate {
            delegate.picker(self, didFinishPicking: results)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }

    /// Kept for the API: Android's picker can't be changed while it's open.
    open func deselectAssets(withIdentifiers identifiers: [String]) {}
    open func moveAsset(withIdentifier identifier: String, afterAssetWithIdentifier afterIdentifier: String?) {}

    /// Changes the settings: before the picker appears, the new selection limit is the one Android's picker
    /// gets; once Android's picker is open nothing changes it.
    open func updatePicker(using configuration: PHPickerConfiguration.Update) {
        guard !started else { return }
        configuration.apply(to: &_current)
    }

    /// Kept for the API: Android's picker scrolls and zooms its own grid.
    open func scrollToInitialPosition() {}
    open func zoomIn() {}
    open func zoomOut() {}
}
