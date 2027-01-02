import Foundation
import UIKit

// The picker's option values and PhotosUI's errors. Android's photo picker takes only a kind (images, videos or
// both) and a limit, so most of these are kept on the configuration for the app to read back.

/// The domain of `PHPhotosUIError`.
public let PHPhotosUIErrorDomain = "PHPhotosUIErrorDomain"

/// PhotosUI's errors (about albums, which Android's picker doesn't create or change).
public struct PHPhotosUIError: CustomNSError, Hashable, Error, @unchecked Sendable {
    public enum Code: Int, @unchecked Sendable, Equatable, Hashable {
        case assetCollectionNotFound = 1
        case assetCollectionNotWritable = 2
        case assetCollectionCreationFailed = 3
        case sharedAlbumMigrationInProgress = 100
        case iCloudPhotosNotEnabled = 101
    }

    public let code: Code
    let _userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        _userInfo = userInfo
    }

    public var userInfo: [String: Any] { _userInfo }
    public var errorUserInfo: [String: Any] { _userInfo }
    public static var errorDomain: String { PHPhotosUIErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var assetCollectionNotFound: PHPhotosUIError.Code { .assetCollectionNotFound }
    public static var assetCollectionNotWritable: PHPhotosUIError.Code { .assetCollectionNotWritable }
    public static var assetCollectionCreationFailed: PHPhotosUIError.Code { .assetCollectionCreationFailed }
    public static var sharedAlbumMigrationInProgress: PHPhotosUIError.Code { .sharedAlbumMigrationInProgress }
    public static var iCloudPhotosNotEnabled: PHPhotosUIError.Code { .iCloudPhotosNotEnabled }

    public static func == (lhs: PHPhotosUIError, rhs: PHPhotosUIError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// How large the picker is: full size or compact (one row).
public struct PHPickerMode: Hashable, Sendable {
    let rawValue: Int

    public static let `default` = PHPickerMode(rawValue: 0)
    public static var compact: PHPickerMode { PHPickerMode(rawValue: 1) }

    public static func == (a: PHPickerMode, b: PHPickerMode) -> Bool { a.rawValue == b.rawValue }
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
}

/// Parts of the picker an app can turn off.
public struct PHPickerCapabilities: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var search: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 0) }
    public static var stagingArea: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 1) }
    public static var collectionNavigation: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 2) }
    public static var selectionActions: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 3) }
    public static var sensitivityAnalysisIntervention: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 4) }
    public static var automaticInteractiveDismissal: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 5) }
    public static var automaticPreferredContentSize: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 6) }
    public static var sidebar: PHPickerCapabilities { PHPickerCapabilities(rawValue: 1 << 7) }
}

/// Metadata the picker leaves out of what it hands over.
public struct PHPickerMetadataOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var removeLocation: PHPickerMetadataOptions { PHPickerMetadataOptions(rawValue: 1 << 0) }
    public static var removeCaptions: PHPickerMetadataOptions { PHPickerMetadataOptions(rawValue: 1 << 1) }
    public static var removeAppleReferenceImage: PHPickerMetadataOptions { PHPickerMetadataOptions(rawValue: 1 << 2) }
    public static var removeKeywords: PHPickerMetadataOptions { PHPickerMetadataOptions(rawValue: 1 << 3) }
}

/// The Objective-C form of `PHPickerConfiguration.AssetRepresentationMode`.
public enum PHPickerConfigurationAssetRepresentationMode: Int, @unchecked Sendable {
    case automatic = 0
    case current = 1
    case compatible = 2
}

/// The Objective-C form of `PHPickerConfiguration.Selection`.
public enum PHPickerConfigurationSelection: Int, @unchecked Sendable {
    case `default` = 0
    case ordered = 1
    case continuous = 2
    case continuousAndOrdered = 3
}

/// The picker's confirming button.
public enum PHPickerPrimaryButtonType: Int, @unchecked Sendable {
    case automatic = 0
    case hidden = 1
    case add = 2
    case done = 3
    case edit = 4
    case save = 5
    case next = 6
    case choose = 7
    case `continue` = 8
}

/// The picker's other button.
public enum PHPickerSecondaryButtonType: Int, @unchecked Sendable {
    case automatic = 0
    case hidden = 1
    case cancel = 2
    case back = 3
    case close = 4
    case clear = 5
}

/// The size of a result's thumbnail (`PHPickerResult.requestThumbnailImageURL`).
public enum PHPickerThumbnailSize: Int, @unchecked Sendable {
    case small = 1
    case standard = 2

    /// The longest side, in pixels.
    var maximumPixels: CGFloat {
        switch self {
        case .small: return 120
        case .standard: return 360
        }
    }
}

/// Text the picker starts searching for.
public struct PHPickerSearchText: Hashable, Sendable {
    let text: String
    /// Whether the search field should take focus when the picker shows.
    public var prefersAutomaticFocus = false

    public init(_ string: String) { text = string }

    /// The search a suggestion stands for: its who, what, where and when values.
    public init(photoSearchSuggestion: UIPhotoSearchSuggestion) {
        let s = photoSearchSuggestion
        text = (s.whoValues + s.whatValues + s.whereValues + s.whenValues).joined(separator: " ")
    }

    public static func == (a: PHPickerSearchText, b: PHPickerSearchText) -> Bool {
        a.text == b.text && a.prefersAutomaticFocus == b.prefersAutomaticFocus
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(text)
        hasher.combine(prefersAutomaticFocus)
    }
}

/// The width-to-height ratio of the picker's grid cells.
public struct PHPickerAspectRatio: Hashable, Sendable {
    /// The ratio, or nil for the screen's.
    let ratio: CGFloat?

    public init(_ aspectRatio: CGFloat) { ratio = aspectRatio }
    private init(screen: Void) { ratio = nil }

    /// The device screen's ratio.
    public static let device = PHPickerAspectRatio(screen: ())

    public static func == (a: PHPickerAspectRatio, b: PHPickerAspectRatio) -> Bool { a.ratio == b.ratio }
    public func hash(into hasher: inout Hasher) { hasher.combine(ratio) }
}
