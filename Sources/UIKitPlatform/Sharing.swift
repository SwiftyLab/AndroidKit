// The system share sheet, for UIActivityViewController. Additive: a platform that can share conforms to
// `SharingServiceProviding` (NDKPlatform does, through AndroidJNIServices' `JNISharing`).

/// What a share carries.
public enum ShareItem: Equatable, Sendable {
    case text(String)
    /// A URL's absolute string.
    case url(String)
}

public protocol SharingService: AnyObject {
    /// Shows the system share sheet for `items` (Android's chooser over an `ACTION_SEND` intent). Returns
    /// false when it couldn't be shown.
    func share(_ items: [ShareItem], subject: String?, title: String?) -> Bool
}

/// A platform with a share sheet.
public protocol SharingServiceProviding: AnyObject {
    var sharing: (any SharingService)? { get }
}

/// A share service that takes precedence over the platform's, e.g. a fake in tests.
public enum SharingServices {
    nonisolated(unsafe) public static var override: (any SharingService)?
}
