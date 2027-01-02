import Foundation
import UIKitPlatform

/// A removable storage volume (an SD card or USB drive) to record onto, as Android's `StorageManager` lists it.
/// Files go in the app's own folder on the volume, which needs no permission, so access is always authorized.
open class AVExternalStorageDevice: NSObject, @unchecked Sendable {
    private let _lock = NSLock()
    private var _info: StorageVolumeInfo

    init(info: StorageVolumeInfo) {
        _info = info
        super.init()
    }

    func _update(_ info: StorageVolumeInfo) { _lock.withLock { _info = info } }
    var _identifier: String { _lock.withLock { _info.identifier } }

    open var displayName: String? { _lock.withLock { _info.name.isEmpty ? nil : _info.name } }
    open var freeSize: Int { Int(_lock.withLock { _info.freeBytes }) }
    open var totalSize: Int { Int(_lock.withLock { _info.totalBytes }) }

    /// Whether the volume is still listed and mounted.
    open var isConnected: Bool {
        let id = _identifier
        return AVExternalStorageDeviceDiscoverySession._volumes().contains { $0.identifier == id && $0.isMounted }
    }

    /// The volume's file system UUID; a FAT or exFAT serial number such as `1234-ABCD` fills its last digits.
    open var uuid: UUID? {
        let id = _identifier
        if let u = UUID(uuidString: id) { return u }
        let hex = id.replacingOccurrences(of: "-", with: "").uppercased()
        guard !hex.isEmpty, hex.count <= 12, hex.allSatisfy(\.isHexDigit) else { return nil }
        return UUID(uuidString: "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - hex.count) + hex)
    }

    /// Android doesn't measure a volume's writing speed: none.
    open var reasonsNotRecommendedForCaptureUse: Set<AVExternalStorageDevice.ReasonNotRecommendedForCaptureUse> { [] }

    @available(*, deprecated, message: "Use reasonsNotRecommendedForCaptureUse instead")
    open var isNotRecommendedForCaptureUse: Bool { !reasonsNotRecommendedForCaptureUse.isEmpty }

    /// One new file URL per extension in the volume's `DCIM` folder (in the app's folder), sharing the next unused
    /// `IMG_nnnn` name.
    open func nextAvailableURLs(withPathExtensions extensionArray: [String]) throws -> [URL] {
        let (path, mounted) = _lock.withLock { (_info.path, _info.isMounted) }
        guard mounted, isConnected else {
            throw AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The storage device isn't connected"])
        }
        let folder = URL(fileURLWithPath: path).appendingPathComponent("DCIM", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let existing = Set(((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).map {
            ($0 as NSString).deletingPathExtension.uppercased()
        })
        var n = 1
        while existing.contains(String(format: "IMG_%04d", n)) { n += 1 }
        let base = String(format: "IMG_%04d", n)
        return extensionArray.map { folder.appendingPathComponent(base).appendingPathExtension($0) }
    }

    /// The app's folder on a volume needs no permission.
    open class var authorizationStatus: AVAuthorizationStatus { .authorized }

    open class func requestAccess(completionHandler handler: @escaping @Sendable (Bool) -> Void) {
        DispatchQueue.global().async { handler(true) }
    }

    @discardableResult
    open class func requestAccess() async -> Bool { true }

    open override var description: String { "<AVExternalStorageDevice \(displayName ?? _identifier)>" }
}

/// Lists the removable storage volumes.
open class AVExternalStorageDeviceDiscoverySession: NSObject, @unchecked Sendable {
    private static let _shared = AVExternalStorageDeviceDiscoverySession()
    private let _lock = NSLock()
    private var _known: [String: AVExternalStorageDevice] = [:]

    override init() { super.init() }

    /// Android lists removable volumes for every app.
    open class var isSupported: Bool { true }
    open class var shared: AVExternalStorageDeviceDiscoverySession? { _shared }

    static func _volumes() -> [StorageVolumeInfo] { CapturePlatform.current?.storageVolumes() ?? [] }

    /// The volumes connected now; the same volume is the same object each time.
    open var externalStorageDevices: [AVExternalStorageDevice] {
        let volumes = Self._volumes().filter(\.isMounted)
        return _lock.withLock {
            volumes.map { info in
                let key = info.identifier.isEmpty ? info.path : info.identifier
                if let d = _known[key] {
                    d._update(info)
                    return d
                }
                let d = AVExternalStorageDevice(info: info)
                _known[key] = d
                return d
            }
        }
    }
}
