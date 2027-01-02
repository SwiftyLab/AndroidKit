import Foundation
import FoundationNetworking
import UIKit

// The small values of WebKit's API: options, states, decisions and the settings objects some calls take.

/// Kinds of data in a page a web view could turn into links.
///
/// Android's web view doesn't detect data in pages, so `WKWebViewConfiguration.dataDetectorTypes` is kept but
/// changes nothing: only real links are links.
public struct WKDataDetectorTypes: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static var phoneNumber: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 0) }
    public static var link: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 1) }
    public static var address: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 2) }
    public static var calendarEvent: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 3) }
    public static var trackingNumber: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 4) }
    public static var flightNumber: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 5) }
    public static var lookupSuggestion: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: 1 << 6) }
    @available(*, deprecated, renamed: "lookupSuggestion")
    public static var spotlightSuggestion: WKDataDetectorTypes { lookupSuggestion }
    public static var all: WKDataDetectorTypes { WKDataDetectorTypes(rawValue: .max) }
}

/// Kinds of a web view's own data `fetchData(of:)` would return.
public struct WKWebViewDataType: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static var sessionStorage: WKWebViewDataType { WKWebViewDataType(rawValue: 1 << 0) }
}

/// How much text a long press selects.
@available(*, deprecated, message: "Selection always follows the text on Android")
public enum WKSelectionGranularity: Int, Sendable {
    case dynamic = 0
    case character = 1
}

/// What the app did with a message WebKit wanted to show.
public enum WKDialogResult: Int, Sendable {
    case showDefault = 1
    case askAgain = 2
    case handled = 3
}

/// The answer to a page's request for a permission.
public enum WKPermissionDecision: Int, Sendable {
    case prompt = 0
    case grant = 1
    case deny = 2
}

/// Which devices a page wants to record from.
public enum WKMediaCaptureType: Int, Sendable {
    case camera = 0
    case microphone = 1
    case cameraAndMicrophone = 2
}

/// Whether a page is recording from a device.
public enum WKMediaCaptureState: Int, Sendable {
    case none = 0
    case active = 1
    case muted = 2
}

/// Whether a page's media plays.
public enum WKMediaPlaybackState: Int, Sendable {
    case none = 0
    case playing = 1
    case paused = 2
    case suspended = 3
}

/// How strictly the pages a navigation loads are restricted. Android's web view has one mode: `.none`.
public enum WKSecurityRestrictionMode: Int, Sendable {
    case none = 0
    case maximizeCompatibility = 1
    case lockdown = 2
}

/// The settings a web view's page search uses.
@preconcurrency @MainActor open class WKFindConfiguration: NSObject, NSCopying {
    open var backwards = false
    open var caseSensitive = false
    open var wraps = true

    public override init() { super.init() }

    nonisolated open func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = WKFindConfiguration()
            copy.backwards = backwards
            copy.caseSensitive = caseSensitive
            copy.wraps = wraps
            return copy
        }
    }
}

/// What a page search found.
@preconcurrency @MainActor open class WKFindResult: NSObject {
    open private(set) var matchFound: Bool

    init(matchFound: Bool) {
        self.matchFound = matchFound
        super.init()
    }
}

/// What part of a web view a snapshot shows, and how wide it's drawn.
@preconcurrency @MainActor open class WKSnapshotConfiguration: NSObject, NSCopying {
    /// The part of the web view's bounds to show; `.null` for all of it.
    open var rect: CGRect = .null
    /// The snapshot's width in points, nil for the rect's own; the height keeps the rect's aspect ratio.
    @NSCopying open var snapshotWidth: NSNumber?
    /// Kept for the API: Android draws the page as it is when the snapshot is taken.
    open var afterScreenUpdates = true

    public override init() { super.init() }

    nonisolated open func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = WKSnapshotConfiguration()
            copy.rect = rect
            copy.snapshotWidth = snapshotWidth
            copy.afterScreenUpdates = afterScreenUpdates
            return copy
        }
    }
}

/// What part of a web view a PDF shows.
@preconcurrency @MainActor open class WKPDFConfiguration: NSObject, NSCopying {
    /// Nil for the visible page. Android draws only the visible part of the page, so a rect can only narrow it.
    @preconcurrency open var rect: CGRect?
    /// Kept for the API: Android draws the page's own background.
    open var allowTransparentBackground = false

    public override init() { super.init() }

    nonisolated open func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = WKPDFConfiguration()
            copy.rect = rect
            copy.allowTransparentBackground = allowTransparentBackground
            return copy
        }
    }
}

/// What a page's file input asks for.
@preconcurrency @MainActor open class WKOpenPanelParameters: NSObject {
    open private(set) var allowsMultipleSelection: Bool
    open private(set) var allowsDirectories: Bool

    init(allowsMultipleSelection: Bool, allowsDirectories: Bool) {
        self.allowsMultipleSelection = allowsMultipleSelection
        self.allowsDirectories = allowsDirectories
        super.init()
    }
}

/// A form a page is about to submit.
@preconcurrency @MainActor open class WKFormInfo: NSObject {
    open private(set) var targetFrame: WKFrameInfo
    open private(set) var sourceFrame: WKFrameInfo
    open private(set) var submissionURL: URL
    open private(set) var httpMethod: String
    open private(set) var formValues: [String: String]

    init(targetFrame: WKFrameInfo, sourceFrame: WKFrameInfo, submissionURL: URL, httpMethod: String, formValues: [String: String]) {
        self.targetFrame = targetFrame
        self.sourceFrame = sourceFrame
        self.submissionURL = submissionURL
        self.httpMethod = httpMethod
        self.formValues = formValues
        super.init()
    }
}

/// The element a context menu is for.
@preconcurrency @MainActor open class WKContextMenuElementInfo: NSObject {
    open private(set) var linkURL: URL?

    init(linkURL: URL?) {
        self.linkURL = linkURL
        super.init()
    }
}

// MARK: Site data types

/// The site data types, for `WKWebsiteDataStore`'s fetch and remove methods.
public let WKWebsiteDataTypeFetchCache = "WKWebsiteDataTypeFetchCache"
public let WKWebsiteDataTypeDiskCache = "WKWebsiteDataTypeDiskCache"
public let WKWebsiteDataTypeMemoryCache = "WKWebsiteDataTypeMemoryCache"
@available(*, deprecated, message: "Web application caches are no longer kept")
public let WKWebsiteDataTypeOfflineWebApplicationCache = "WKWebsiteDataTypeOfflineWebApplicationCache"
public let WKWebsiteDataTypeCookies = "WKWebsiteDataTypeCookies"
public let WKWebsiteDataTypeSessionStorage = "WKWebsiteDataTypeSessionStorage"
public let WKWebsiteDataTypeLocalStorage = "WKWebsiteDataTypeLocalStorage"
public let WKWebsiteDataTypeWebSQLDatabases = "WKWebsiteDataTypeWebSQLDatabases"
public let WKWebsiteDataTypeIndexedDBDatabases = "WKWebsiteDataTypeIndexedDBDatabases"
public let WKWebsiteDataTypeServiceWorkerRegistrations = "WKWebsiteDataTypeServiceWorkerRegistrations"
public let WKWebsiteDataTypeFileSystem = "WKWebsiteDataTypeFileSystem"
public let WKWebsiteDataTypeSearchFieldRecentSearches = "WKWebsiteDataTypeSearchFieldRecentSearches"
public let WKWebsiteDataTypeMediaKeys = "WKWebsiteDataTypeMediaKeys"
public let WKWebsiteDataTypeHashSalt = "WKWebsiteDataTypeHashSalt"
public let WKWebsiteDataTypeScreenTime = "WKWebsiteDataTypeScreenTime"
