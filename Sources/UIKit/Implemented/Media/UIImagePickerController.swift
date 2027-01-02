import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport
import UIKitPlatform

// Photos and the camera: the image picker over Android's photo picker and camera app, the image reader, and
// saving to the shared photos (MediaStore).

/// Picks a photo or video with Android's photo picker (`ACTION_PICK_IMAGES`), or takes one with the camera
/// app (`ACTION_IMAGE_CAPTURE` / `ACTION_VIDEO_CAPTURE`). Present it; it runs the system UI and dismisses
/// itself, then calls the delegate (`delegate` as a `UIImagePickerControllerDelegate`). The camera app has its
/// own controls, so there's no overlay, custom controls or programmatic capture, and the front camera is
/// a hint the camera app may ignore. There's no crop UI: with `allowsEditing` the edited image is the original.
@preconcurrency @MainActor open class UIImagePickerController: UINavigationController {
    private var _sourceType: SourceType = .photoLibrary

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _SystemActivityHost.configure(self)
        isNavigationBarHidden = true
    }

    public convenience init() { self.init(nibName: nil, bundle: nil) }

    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    // MARK: Availability

    private static var _camera: CameraAvailability? { _DocumentPlatform.documents?.cameraAvailability() }

    @discardableResult open class func isSourceTypeAvailable(_ sourceType: SourceType) -> Bool {
        switch sourceType {
        case .camera: return _camera?.hasCamera ?? false
        case .photoLibrary, .savedPhotosAlbum: return _DocumentPlatform.documents != nil
        }
    }

    @discardableResult open class func availableMediaTypes(for sourceType: SourceType) -> [String]? {
        isSourceTypeAvailable(sourceType) ? [UTType.image.identifier, UTType.movie.identifier] : nil
    }

    @discardableResult open class func isCameraDeviceAvailable(_ cameraDevice: CameraDevice) -> Bool {
        guard let camera = _camera else { return false }
        return cameraDevice == .front ? camera.hasFrontCamera : camera.hasRearCamera
    }

    @discardableResult open class func isFlashAvailable(for cameraDevice: CameraDevice) -> Bool {
        isCameraDeviceAvailable(cameraDevice) && cameraDevice == .rear && (_camera?.hasFlash ?? false)
    }

    @discardableResult open class func availableCaptureModes(for cameraDevice: CameraDevice) -> [NSNumber]? {
        isCameraDeviceAvailable(cameraDevice) ? [NSNumber(value: CameraCaptureMode.photo.rawValue), NSNumber(value: CameraCaptureMode.video.rawValue)] : nil
    }

    // MARK: Configuration

    open var sourceType: SourceType {
        get { _sourceType }
        set { _sourceType = newValue }
    }

    open var mediaTypes: [String] = [UTType.image.identifier]
    open var allowsEditing = false
    open var videoMaximumDuration: TimeInterval = 600
    open var videoQuality: QualityType = .typeMedium
    open var videoExportPreset = "AVAssetExportPresetPassthrough"
    open var imageExportPreset: ImageURLExportPreset = .compatible
    /// Kept for the API: the camera app shows its own controls.
    open var showsCameraControls = true
    open var cameraOverlayView: UIView?
    open var cameraViewTransform: CGAffineTransform = .identity
    open var cameraCaptureMode: CameraCaptureMode = .photo
    open var cameraDevice: CameraDevice = .rear
    open var cameraFlashMode: CameraFlashMode = .auto

    /// The camera app takes pictures with its own controls; this does nothing.
    open func takePicture() { _DocumentPlatform.log("UIImagePickerController.takePicture(): the camera app has its own controls") }
    /// False: the camera app records with its own controls.
    @discardableResult open func startVideoCapture() -> Bool { false }
    open func stopVideoCapture() {}

    private var _wantsImages: Bool { mediaTypes.contains { (UTType($0) ?? .data).conforms(to: .image) || $0 == UTType.image.identifier } }
    private var _wantsVideos: Bool { mediaTypes.contains { (UTType($0) ?? .data).conforms(to: .movie) || $0 == UTType.movie.identifier } }

    // MARK: Presentation

    open override func loadView() {
        super.loadView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
    }

    /// The system UI was started for this presentation, and has ended.
    private var _started = false
    private var _ended = false

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        _ended = false
        if !_start() {
            _DocumentPlatform.log("the image picker's source isn't available")
            _finish(.cancelled)
        }
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Dismissed: presenting it again starts the system UI again.
        if presentingViewController == nil { _started = false }
    }

    private func _start() -> Bool {
        guard let service = _DocumentPlatform.documents else { return false }
        let done: (PickerResult) -> Void = { [weak self] result in MainActor.assumeIsolated { self?._finish(result) } }
        switch sourceType {
        case .camera:
            let video = cameraCaptureMode == .video || (!_wantsImages && _wantsVideos)
            let file = _DocumentPlatform.scratchDirectory("Camera").appendingPathComponent(video ? "capture.mp4" : "capture.jpg")
            return service.capture(video: video, front: cameraDevice == .front, maximumDuration: videoMaximumDuration,
                                   outputPath: file.path, completion: done)
        case .photoLibrary, .savedPhotosAlbum:
            let images = _wantsImages || !_wantsVideos
            return service.pickMedia(images: images, videos: _wantsVideos, limit: 1,
                                     copyTo: _DocumentPlatform.scratchDirectory("Photos").path, completion: done)
        }
    }

    /// Tells the delegate while the picker is still presented, as iOS does: dismissing it is then the delegate's
    /// job, and the picker dismisses itself only for a delegate that doesn't implement the method.
    private func _finish(_ result: PickerResult) {
        guard !_ended else { return }
        _ended = true
        let delegate = self.delegate as? any UIImagePickerControllerDelegate
        var handled = false
        if case .picked(let files) = result, let file = files.first, let info = _info(for: file) {
            if let delegate {
                handled = _OptionalRequirement.probe({ delegate.imagePickerController(self, didFinishPickingMediaWithInfo: info) }) != nil
            }
        } else {
            if case .failed(let message) = result { _DocumentPlatform.log("image picker failed: \(message)") }
            if let delegate { handled = _OptionalRequirement.probe({ delegate.imagePickerControllerDidCancel(self) }) != nil }
        }
        if !handled, presentingViewController != nil, !isBeingDismissed { dismiss(animated: true) }
    }

    /// The info dictionary for a picked or captured file.
    func _info(for file: PickedFile) -> [InfoKey: Any]? {
        let url = URL(fileURLWithPath: file.path)
        let type = file.mimeType.flatMap { UTType(mimeType: $0) } ?? UTType(filenameExtension: url.pathExtension) ?? .data
        var info: [InfoKey: Any] = [:]
        if type.conforms(to: .movie) || type.conforms(to: .video) || file.mimeType?.hasPrefix("video/") == true {
            info[.mediaType] = UTType.movie.identifier
            info[.mediaURL] = url
        } else {
            guard let image = UIImage(contentsOfFile: file.path) else { return nil }
            info[.mediaType] = UTType.image.identifier
            info[.originalImage] = image
            if allowsEditing {
                info[.editedImage] = image
                info[.cropRect] = NSValue(cgRect: CGRect(origin: .zero, size: CGSize(width: image.size.width * image.scale,
                                                                                     height: image.size.height * image.scale)))
            }
            if sourceType == .camera {
                info[.mediaMetadata] = [String: Any]()
            } else {
                info[.imageURL] = url
            }
        }
        if let source = file.sourceURI.flatMap(URL.init(string:)), sourceType != .camera { info[.referenceURL] = source }
        return info
    }

    // MARK: @generated stubs begin UIImagePickerController
    // MARK: @generated stubs end
}

// MARK: - Saving to Photos

/// The selector's target gets `perform(selector, with: error)` (there's no Objective-C runtime to pass the
/// image, error and context), the error nil on success.
private func _savedToPhotos(_ target: Any?, _ selector: Selector?, _ error: (any Error)?) {
    guard let selector, let performer = target as? any SelectorPerforming else { return }
    performer.perform(selector, with: error.map { $0 as NSError })
}

/// Runs on the main thread: now if this is it, else soon.
private func _onMain(_ body: @escaping @MainActor () -> Void) {
    if Thread.isMainThread { MainActor.assumeIsolated(body) } else { DispatchQueue.main.async { MainActor.assumeIsolated(body) } }
}

/// Errors from saving to Photos.
private func _photosError(_ message: String) -> NSError {
    NSError(domain: "ALAssetsLibraryErrorDomain", code: -3301, userInfo: [NSLocalizedDescriptionKey: message])
}

/// Adds the image to the shared Pictures (MediaStore, in a folder named after the app) as JPEG, or PNG when it
/// has transparency. Needs no permission. The target, if it adopts `SelectorPerforming`, is called with the
/// error (nil on success) when done.
public func UIImageWriteToSavedPhotosAlbum(_ image: UIImage, _ completionTarget: Any?, _ completionSelector: Selector?,
                                           _ contextInfo: UnsafeMutableRawPointer?) {
    _onMain {
        let opaque = image.cgImage.map { $0.alphaInfo == .none || $0.alphaInfo == .noneSkipFirst || $0.alphaInfo == .noneSkipLast } ?? true
        let data = opaque ? image.jpegData(compressionQuality: 0.92) : image.pngData()
        let name = "IMG_\(Int(Date().timeIntervalSince1970 * 1000)).\(opaque ? "jpg" : "png")"
        let file = _DocumentPlatform.scratchDirectory("SaveToPhotos").appendingPathComponent(name)
        guard let data, (try? data.write(to: file)) != nil else {
            _savedToPhotos(completionTarget, completionSelector, _photosError("Couldn't encode the image"))
            return
        }
        _saveToPhotos(file, mimeType: opaque ? "image/jpeg" : "image/png", isVideo: false, completionTarget, completionSelector)
    }
}

/// Whether a video file is one MediaStore takes: MP4, 3GP, WebM, Matroska or QuickTime.
@discardableResult
public func UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(_ videoPath: String) -> Bool {
    let ext = (videoPath as NSString).pathExtension.lowercased()
    return FileManager.default.isReadableFile(atPath: videoPath) && ["mp4", "m4v", "3gp", "3g2", "webm", "mkv", "mov"].contains(ext)
}

/// Adds the video to the shared Movies (MediaStore); the target is called as for images.
public func UISaveVideoAtPathToSavedPhotosAlbum(_ videoPath: String, _ completionTarget: Any?, _ completionSelector: Selector?,
                                                _ contextInfo: UnsafeMutableRawPointer?) {
    _onMain {
        guard UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(videoPath) else {
            _savedToPhotos(completionTarget, completionSelector, _photosError("The video isn't compatible with the photo library"))
            return
        }
        _saveToPhotos(URL(fileURLWithPath: videoPath), mimeType: _DocumentPlatform.mimeType(forPath: videoPath), isVideo: true,
                      completionTarget, completionSelector)
    }
}

@MainActor private func _saveToPhotos(_ file: URL, mimeType: String, isVideo: Bool, _ target: Any?, _ selector: Selector?) {
    guard let service = _DocumentPlatform.documents else {
        _savedToPhotos(target, selector, _photosError("Saving to Photos isn't available"))
        return
    }
    let started = service.saveToPhotos(path: file.path, mimeType: mimeType, isVideo: isVideo) { error in
        MainActor.assumeIsolated { _savedToPhotos(target, selector, error.map(_photosError)) }
    }
    if !started { _savedToPhotos(target, selector, _photosError("Saving to Photos isn't available")) }
}

// MARK: - Image reader

/// Decodes images, optionally as thumbnails no larger than `preferredThumbnailSize` (in points) and with a
/// scale from `pixelsPerInch` (72 per point).
public struct UIImageReader {
    public let configuration: Configuration

    public init(configuration: Configuration) { self.configuration = configuration }

    public static var `default`: UIImageReader { UIImageReader(configuration: Configuration()) }

    public func image(data: Data) -> UIImage? {
        guard let decoded = UIImage(data: data) else { return nil }
        return _apply(decoded)
    }

    public func image(data: Data) async -> UIImage? {
        let reader = self
        return await Task.detached { reader.image(data: data) }.value
    }

    public func image(contentsOf fileURL: URL) -> UIImage? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return image(data: data)
    }

    public func image(contentsOf fileURL: URL) async -> UIImage? {
        let reader = self
        return await Task.detached { reader.image(contentsOf: fileURL) }.value
    }

    private func _apply(_ decoded: UIImage) -> UIImage? {
        var image = decoded
        if configuration.pixelsPerInch > 0, let cg = image.cgImage {
            image = UIImage(cgImage: cg, scale: CGFloat(configuration.pixelsPerInch / 72), orientation: image.imageOrientation)
        }
        let size = configuration.preferredThumbnailSize
        if size.width > 0, size.height > 0, image.size.width > size.width || image.size.height > size.height {
            let ratio = min(size.width / image.size.width, size.height / image.size.height)
            image = image.preparingThumbnail(of: CGSize(width: (image.size.width * ratio).rounded(), height: (image.size.height * ratio).rounded())) ?? image
        }
        return image
    }
}

extension UIImageReader {
    public struct Configuration: Equatable {
        public init() {}
        /// 0 keeps the image's own scale.
        public var pixelsPerInch: Double = 0
        /// Zero for full size.
        public var preferredThumbnailSize: CGSize = .zero
        /// Kept for the API: images decode to 8-bit sRGB.
        public var prefersHighDynamicRange = false
        /// Images are always decoded up front.
        public var preparesImagesForDisplay = false
    }
}
