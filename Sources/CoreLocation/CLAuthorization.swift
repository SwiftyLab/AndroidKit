import Foundation

/// Whether the app may use location. On Android it comes from the location runtime permissions.
public enum CLAuthorizationStatus: Int32, Sendable {
    /// Not asked yet.
    case notDetermined = 0
    /// A policy on the device forbids it; the user can't change it.
    case restricted = 1
    /// The user refused, or location is off for the whole device.
    case denied = 2
    /// Allowed in the background too (`ACCESS_BACKGROUND_LOCATION`).
    case authorizedAlways = 3
    /// Allowed while the app is in use.
    case authorizedWhenInUse = 4

    /// The old name for `authorizedAlways`.
    @available(*, deprecated, renamed: "authorizedAlways")
    public static var authorized: CLAuthorizationStatus { .authorizedAlways }
}

/// Whether the app gets precise or only approximate locations (fine or only coarse location on Android).
public enum CLAccuracyAuthorization: Int, Sendable {
    case fullAccuracy = 0
    case reducedAccuracy = 1
}

/// What the app tracks location for. Recorded but unused: Android's providers don't take a hint like it.
public enum CLActivityType: Int, Sendable {
    case other = 1
    case automotiveNavigation = 2
    case fitness = 3
    case otherNavigation = 4
    case airborne = 5
    case maritime = 6
}

/// Whether the device is inside a region.
public enum CLRegionState: Int, Sendable {
    case unknown = 0
    case inside = 1
    case outside = 2
}

/// The device's orientation, for headings.
public enum CLDeviceOrientation: Int32, Sendable {
    case unknown = 0
    case portrait = 1
    case portraitUpsideDown = 2
    case landscapeLeft = 3
    case landscapeRight = 4
    case faceUp = 5
    case faceDown = 6
}

extension CLAuthorizationStatus {
    var isAuthorized: Bool { self == .authorizedAlways || self == .authorizedWhenInUse }
}
