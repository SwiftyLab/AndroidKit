import Foundation

/// An area to monitor, named by an identifier. Regions are equal when they're the same kind with the same identifier,
/// so a set of them holds one per identifier.
open class CLRegion: NSObject, @unchecked Sendable {
    open private(set) var identifier: String
    /// Whether entering it is reported. True by default.
    open var notifyOnEntry = true
    /// Whether leaving it is reported. True by default.
    open var notifyOnExit = true

    public override init() {
        identifier = UUID().uuidString
    }

    init(identifier: String) {
        self.identifier = identifier
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CLRegion else { return false }
        return type(of: other) == type(of: self) && other.identifier == identifier
    }

    open override var hash: Int { identifier.hashValue }
}

/// A circle on the earth's surface.
open class CLCircularRegion: CLRegion, @unchecked Sendable {
    open private(set) var center: CLLocationCoordinate2D
    /// In meters.
    open private(set) var radius: CLLocationDistance

    public init(center: CLLocationCoordinate2D, radius: CLLocationDistance, identifier: String) {
        self.center = center
        self.radius = radius
        super.init(identifier: identifier)
    }

    /// Whether a coordinate is inside the circle.
    open func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
        Geodesy.distance(center, coordinate) <= radius
    }

    open override var description: String {
        "CLCircularRegion (identifier:'\(identifier)', center:<\(String(format: "%+.8f,%+.8f", center.latitude, center.longitude))>, radius:\(String(format: "%.2f", radius)))"
    }
}
