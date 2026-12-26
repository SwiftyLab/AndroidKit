import Foundation
import CoreGraphics

public enum PHAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case restricted = 1
    case denied = 2
    case authorized = 3
    case limited = 4
}

public enum PHAccessLevel: Int, Sendable {
    case addOnly = 1
    case readWrite = 2
}

public enum PHAssetMediaType: Int, Sendable {
    case unknown = 0
    case image = 1
    case video = 2
    case audio = 3
}

public struct PHAssetMediaSubtype: OptionSet, Hashable, Sendable {
    public var rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let photoPanorama = PHAssetMediaSubtype(rawValue: 1 << 0)
    public static let photoHDR = PHAssetMediaSubtype(rawValue: 1 << 1)
    public static let photoScreenshot = PHAssetMediaSubtype(rawValue: 1 << 2)
    public static let photoLive = PHAssetMediaSubtype(rawValue: 1 << 3)
    public static let photoDepthEffect = PHAssetMediaSubtype(rawValue: 1 << 4)
    public static let photoAnimation = PHAssetMediaSubtype(rawValue: 1 << 6)
    public static let spatialMedia = PHAssetMediaSubtype(rawValue: 1 << 10)
    public static let videoScreenRecording = PHAssetMediaSubtype(rawValue: 1 << 15)
    public static let videoStreamed = PHAssetMediaSubtype(rawValue: 1 << 16)
    public static let videoHighFrameRate = PHAssetMediaSubtype(rawValue: 1 << 17)
    public static let videoTimelapse = PHAssetMediaSubtype(rawValue: 1 << 18)
    public static let videoCinematic = PHAssetMediaSubtype(rawValue: 1 << 21)
}

public struct PHAssetSourceType: OptionSet, Hashable, Sendable {
    public var rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let typeUserLibrary = PHAssetSourceType(rawValue: 1 << 0)
    public static let typeCloudShared = PHAssetSourceType(rawValue: 1 << 1)
    public static let typeiTunesSynced = PHAssetSourceType(rawValue: 1 << 2)
}

/// The Objective-C name of `PHAsset.PlaybackStyle`.
public typealias PHAssetPlaybackStyle = PHAsset.PlaybackStyle

/// Which of an asset's burst photos were picked.
public struct PHAssetBurstSelectionType: OptionSet, Hashable, Sendable {
    public var rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let autoPick = PHAssetBurstSelectionType(rawValue: 1 << 0)
    public static let userPick = PHAssetBurstSelectionType(rawValue: 1 << 1)
}

/// What `PHAsset.canPerform(_:)` asks about.
public enum PHAssetEditOperation: Int, Sendable {
    case delete = 1
    case content = 2
    case properties = 3
    case setLivePhotoVideoPlaybackEnabled = 4
}

/// What `PHCollection.canPerform(_:)` asks about.
public enum PHCollectionEditOperation: Int, Sendable {
    case deleteContent = 1
    case removeContent = 2
    case addContent = 3
    case createContent = 4
    case rearrangeContent = 5
    case delete = 6
    case rename = 7
}

/// The kinds of object in the library.
public enum PHObjectType: Int, Sendable {
    case asset = 1
    case assetCollection = 2
    case collectionList = 3
}

public enum PHAssetResourceType: Int, Sendable {
    case photo = 1, video = 2, audio = 3, alternatePhoto = 4, fullSizePhoto = 5, fullSizeVideo = 6, adjustmentData = 7
    case adjustmentBasePhoto = 8, pairedVideo = 9, fullSizePairedVideo = 10, adjustmentBasePairedVideo = 11
    case adjustmentBaseVideo = 12, photoProxy = 19
}

public enum PHImageContentMode: Int, Sendable {
    case aspectFit = 0
    case aspectFill = 1
    public static let `default` = PHImageContentMode.aspectFit
}

public typealias PHImageRequestID = Int32

public let PHInvalidImageRequestID: PHImageRequestID = 0

/// The size that asks for the whole image.
public let PHImageManagerMaximumSize = CGSize(width: -1, height: -1)

public let PHImageResultIsInCloudKey = "PHImageResultIsInCloudKey"
public let PHImageResultIsDegradedKey = "PHImageResultIsDegradedKey"
public let PHImageResultRequestIDKey = "PHImageResultRequestIDKey"
public let PHImageCancelledKey = "PHImageCancelledKey"
public let PHImageErrorKey = "PHImageErrorKey"

public let PHPhotosErrorDomain = "PHPhotosErrorDomain"
public let PHLocalIdentifierNotFound = "Not Found"
/// In an error's user info, the local identifiers it's about.
public let PHLocalIdentifiersErrorKey = "PHLocalIdentifiersErrorKey"

@available(*, deprecated, renamed: "PHPhotosError.Code.internalError")
public let PHPhotosErrorInvalid = PHPhotosError.Code.internalError.rawValue
@available(*, deprecated, renamed: "PHPhotosError.Code.userCancelled")
public let PHPhotosErrorUserCancelled = PHPhotosError.Code.userCancelled.rawValue
@available(*, deprecated, renamed: "PHPhotosError.Code.libraryVolumeOffline")
public let PHPhotosErrorLibraryVolumeOffline = PHPhotosError.Code.libraryVolumeOffline.rawValue
@available(*, deprecated, renamed: "PHPhotosError.Code.relinquishingLibraryBundleToWriter")
public let PHPhotosErrorRelinquishingLibraryBundleToWriter = PHPhotosError.Code.relinquishingLibraryBundleToWriter.rawValue
@available(*, deprecated, renamed: "PHPhotosError.Code.switchingSystemPhotoLibrary")
public let PHPhotosErrorSwitchingSystemPhotoLibrary = PHPhotosError.Code.switchingSystemPhotoLibrary.rawValue

/// The Photos framework's errors.
public struct PHPhotosError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable {
        case internalError = -1
        case userCancelled = 3072
        case libraryVolumeOffline = 3114
        case relinquishingLibraryBundleToWriter = 3142
        case switchingSystemPhotoLibrary = 3143
        case networkAccessRequired = 3164
        case networkError = 3169
        case identifierNotFound = 3201
        case multipleIdentifiersFound = 3202
        case changeNotSupported = 3300
        case operationInterrupted = 3301
        case invalidResource = 3302
        case missingResource = 3303
        case notEnoughSpace = 3305
        case requestNotSupportedForAsset = 3306
        case accessRestricted = 3310
        case accessUserDenied = 3311
        case libraryInFileProviderSyncRoot = 5423
        case persistentChangeTokenExpired = 3105
        case persistentChangeDetailsUnavailable = 3210
        case limitExceeded = 3304
        public static let invalid = Code.internalError
    }

    public static var internalError: Code { .internalError }
    public static var userCancelled: Code { .userCancelled }
    public static var libraryVolumeOffline: Code { .libraryVolumeOffline }
    public static var relinquishingLibraryBundleToWriter: Code { .relinquishingLibraryBundleToWriter }
    public static var switchingSystemPhotoLibrary: Code { .switchingSystemPhotoLibrary }
    public static var networkAccessRequired: Code { .networkAccessRequired }
    public static var networkError: Code { .networkError }
    public static var identifierNotFound: Code { .identifierNotFound }
    public static var multipleIdentifiersFound: Code { .multipleIdentifiersFound }
    public static var changeNotSupported: Code { .changeNotSupported }
    public static var operationInterrupted: Code { .operationInterrupted }
    public static var invalidResource: Code { .invalidResource }
    public static var missingResource: Code { .missingResource }
    public static var notEnoughSpace: Code { .notEnoughSpace }
    public static var requestNotSupportedForAsset: Code { .requestNotSupportedForAsset }
    public static var limitExceeded: Code { .limitExceeded }
    public static var accessRestricted: Code { .accessRestricted }
    public static var accessUserDenied: Code { .accessUserDenied }
    public static var libraryInFileProviderSyncRoot: Code { .libraryInFileProviderSyncRoot }
    public static var persistentChangeTokenExpired: Code { .persistentChangeTokenExpired }
    public static var persistentChangeDetailsUnavailable: Code { .persistentChangeDetailsUnavailable }
    @available(*, deprecated, renamed: "internalError")
    public static var invalid: Code { .internalError }

    public let code: Code
    public let errorUserInfo: [String: Any]
    public static var errorDomain: String { PHPhotosErrorDomain }
    public var errorCode: Int { code.rawValue }

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        errorUserInfo = userInfo
    }

    public static func == (a: PHPhotosError, b: PHPhotosError) -> Bool { a.code == b.code }
    public func hash(into h: inout Hasher) { h.combine(code) }

    static func make(_ code: Code, _ message: String) -> NSError {
        NSError(domain: PHPhotosErrorDomain, code: code.rawValue, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
