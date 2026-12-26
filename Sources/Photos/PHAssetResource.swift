import Foundation
import UIKitPlatform
import UniformTypeIdentifiers

/// A file behind an asset. An Android item is one file: a photo's resource is `.photo`, a video's `.video`. A
/// motion photo also has a `.pairedVideo`: the video stored at the end of its file.
open class PHAssetResource: NSObject, @unchecked Sendable {
    let record: LibraryAsset
    /// The motion photo's video, when this is the paired video resource.
    let motionVideo: _MotionPhotoInfo?

    /// A Live Photo's video file, which is a paired video too.
    let isLivePhotoVideo: Bool

    init(_ record: LibraryAsset, motionVideo: _MotionPhotoInfo? = nil, isLivePhotoVideo: Bool = false) {
        self.record = record
        self.motionVideo = motionVideo
        self.isLivePhotoVideo = isLivePhotoVideo
        super.init()
    }

    var isPairedVideo: Bool { motionVideo != nil }

    open var type: PHAssetResourceType { isPairedVideo || isLivePhotoVideo ? .pairedVideo : record.isVideo ? .video : .photo }
    open var assetLocalIdentifier: String { record.identifier }
    /// The file name (`DISPLAY_NAME`); the paired video's is the photo's with an `mp4` extension.
    open var filename: String? {
        guard isPairedVideo else { return record.name }
        return record.name.map { (($0 as NSString).deletingPathExtension as NSString).appendingPathExtension("mp4") ?? $0 }
    }
    @available(*, deprecated, renamed: "filename")
    open var originalFilename: String { filename ?? "" }
    open var contentType: UTType {
        if isPairedVideo { return .mpeg4Movie }
        return record.mimeType.flatMap { UTType(mimeType: $0) } ?? (record.isVideo ? .movie : .image)
    }
    @available(*, deprecated, renamed: "contentType")
    open var uniformTypeIdentifier: String { contentType.identifier }
    /// The photo's size; the paired video's size isn't known without decoding it, so it's 0.
    open var pixelWidth: Int { isPairedVideo ? 0 : record.pixelWidth }
    open var pixelHeight: Int { isPairedVideo ? 0 : record.pixelHeight }
    /// The file's size in bytes (`SIZE`); for the paired video, its length from the photo's metadata, if given.
    open var dataSize: Int? { isPairedVideo ? motionVideo?.videoLength : record.fileSize }

    /// The asset's file, and for a motion photo its paired video.
    open class func assetResources(for asset: PHAsset) -> [PHAssetResource] {
        let file = PHAssetResource(asset.record)
        guard let motion = asset._motionPhoto else { return [file] }
        return [file, PHAssetResource(asset.record, motionVideo: motion)]
    }

    /// The resources of a Live Photo: its still and its video, as `PHAssetResource`s of no library item.
    open class func assetResources(for livePhoto: PHLivePhoto) -> [PHAssetResource] {
        let still = LibraryAsset(identifier: livePhoto.imageURL.absoluteString, mimeType: UTType(filenameExtension: livePhoto.imageURL.pathExtension)?.preferredMIMEType,
                                 pixelWidth: Int(livePhoto.size.width), pixelHeight: Int(livePhoto.size.height), name: livePhoto.imageURL.lastPathComponent)
        let video = LibraryAsset(identifier: livePhoto.videoURL.absoluteString, isVideo: true, mimeType: "video/mp4", name: livePhoto.videoURL.lastPathComponent)
        return [PHAssetResource(still), PHAssetResource(video, isLivePhotoVideo: true)]
    }

    open override var description: String { "<PHAssetResource \(assetLocalIdentifier) \(filename ?? "") \(contentType.identifier)>" }
}

public typealias PHAssetResourceDataRequestID = Int32
public let PHInvalidAssetResourceDataRequestID: PHAssetResourceDataRequestID = 0
public typealias PHAssetResourceProgressHandler = (Double) -> Void

/// How to read a resource. The files are on the device: network access and progress don't matter.
open class PHAssetResourceRequestOptions: NSObject, @unchecked Sendable {
    open var isNetworkAccessAllowed = false
    /// Called once, with 1, when the file has been read.
    open var progressHandler: PHAssetResourceProgressHandler?
    public override init() { super.init() }
}

/// Reads resources' files as they are stored (copied from MediaStore, not re-encoded).
open class PHAssetResourceManager: NSObject, @unchecked Sendable {
    private static let shared = PHAssetResourceManager()
    private let lock = NSLock()
    private var nextID: PHAssetResourceDataRequestID = 1
    private var cancelled: Set<PHAssetResourceDataRequestID> = []
    private static let queue = DispatchQueue(label: "PHAssetResourceManager", attributes: .concurrent)

    open class func `default`() -> PHAssetResourceManager { shared }

    public override init() { super.init() }

    private func makeID() -> PHAssetResourceDataRequestID {
        lock.withLock {
            let id = nextID
            nextID = nextID == .max ? 1 : nextID + 1
            return id
        }
    }

    private func takeCancelled(_ id: PHAssetResourceDataRequestID) -> Bool { lock.withLock { cancelled.remove(id) != nil } }

    /// Copies the file to a scratch path; the path, or an error.
    static func copy(_ resource: PHAssetResource) -> Result<String, NSError> {
        if let url = URL(string: resource.assetLocalIdentifier), url.isFileURL {
            // A Live Photo's file.
            let path = (NSTemporaryDirectory() as NSString).appendingPathComponent("PHResource-\(UUID().uuidString)")
            do {
                try FileManager.default.copyItem(atPath: url.path, toPath: path)
                return .success(path)
            } catch {
                return .failure(PHPhotosError.make(.missingResource, "Couldn't read \(url.lastPathComponent)"))
            }
        }
        guard let services = MediaPlatform.current else {
            return .failure(PHPhotosError.make(.accessRestricted, "The photo library isn't available"))
        }
        let path = (NSTemporaryDirectory() as NSString).appendingPathComponent("PHResource-\(UUID().uuidString)")
        guard services.copyOriginal(identifier: resource.assetLocalIdentifier, to: path) else {
            return .failure(PHPhotosError.make(.missingResource, "Couldn't read \(resource.assetLocalIdentifier)"))
        }
        if let motion = resource.motionVideo {
            // Keep only the video at the end of the photo's file.
            guard let data = FileManager.default.contents(atPath: path), let range = _MotionPhoto.videoRange(in: data, info: motion),
                  FileManager.default.createFile(atPath: path, contents: data.subdata(in: range)) else {
                try? FileManager.default.removeItem(atPath: path)
                return .failure(PHPhotosError.make(.missingResource, "Couldn't find the video of \(resource.assetLocalIdentifier)"))
            }
        }
        return .success(path)
    }

    /// Hands the file's bytes to `handler` in pieces, off the main thread, then calls `completionHandler` with nil
    /// or the error.
    @discardableResult
    open func requestData(for resource: PHAssetResource, options: PHAssetResourceRequestOptions?,
                          dataReceivedHandler handler: @escaping (Data) -> Void,
                          completionHandler: @escaping ((any Error)?) -> Void) -> PHAssetResourceDataRequestID {
        let id = makeID()
        nonisolated(unsafe) let handler = handler, completion = completionHandler, progress = options?.progressHandler
        Self.queue.async {
            switch Self.copy(resource) {
            case .failure(let error): completion(error)
            case .success(let path):
                defer { try? FileManager.default.removeItem(atPath: path) }
                guard let file = FileHandle(forReadingAtPath: path) else {
                    completion(PHPhotosError.make(.missingResource, "Couldn't read \(resource.assetLocalIdentifier)"))
                    return
                }
                defer { try? file.close() }
                while true {
                    if self.takeCancelled(id) {
                        completion(PHPhotosError.make(.userCancelled, "Cancelled"))
                        return
                    }
                    let chunk = file.readData(ofLength: 1 << 20)
                    if chunk.isEmpty { break }
                    handler(chunk)
                }
                progress?(1)
                completion(nil)
            }
        }
        return id
    }

    /// Writes the file to `fileURL`, which must not exist yet; the completion gets nil or the error.
    open func writeData(for resource: PHAssetResource, toFile fileURL: URL, options: PHAssetResourceRequestOptions?,
                        completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        nonisolated(unsafe) let progress = options?.progressHandler
        Self.queue.async {
            guard !FileManager.default.fileExists(atPath: fileURL.path) else {
                completionHandler(NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileWriteFileExists.rawValue,
                                          userInfo: [NSFilePathErrorKey: fileURL.path]))
                return
            }
            switch Self.copy(resource) {
            case .failure(let error): completionHandler(error)
            case .success(let path):
                do {
                    try FileManager.default.moveItem(atPath: path, toPath: fileURL.path)
                    progress?(1)
                    completionHandler(nil)
                } catch {
                    try? FileManager.default.removeItem(atPath: path)
                    completionHandler(error)
                }
            }
        }
    }

    open func writeData(for resource: PHAssetResource, toFile fileURL: URL, options: PHAssetResourceRequestOptions?) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
            writeData(for: resource, toFile: fileURL, options: options) { error in
                if let error { c.resume(throwing: error) } else { c.resume() }
            }
        }
    }

    /// Stops a `requestData` between pieces; its completion then gets a cancelled error.
    open func cancelDataRequest(_ requestID: PHAssetResourceDataRequestID) {
        _ = lock.withLock { cancelled.insert(requestID) }
    }
}
