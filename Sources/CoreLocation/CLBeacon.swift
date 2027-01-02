import Foundation

/// An iBeacon's major number.
public typealias CLBeaconMajorValue = UInt16
/// An iBeacon's minor number.
public typealias CLBeaconMinorValue = UInt16

/// How close a beacon seems to be.
public enum CLProximity: Int, Sendable {
    case unknown = 0
    case immediate = 1
    case near = 2
    case far = 3
}

/// Which beacons to range: a UUID, and optionally a major and a minor number.
open class CLBeaconIdentityConstraint: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var uuid: UUID
    open private(set) var major: CLBeaconMajorValue?
    open private(set) var minor: CLBeaconMinorValue?

    public init(uuid: UUID) {
        self.uuid = uuid
    }

    public init(uuid: UUID, major: CLBeaconMajorValue) {
        self.uuid = uuid
        self.major = major
    }

    public init(uuid: UUID, major: CLBeaconMajorValue, minor: CLBeaconMinorValue) {
        self.uuid = uuid
        self.major = major
        self.minor = minor
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CLBeaconIdentityConstraint(uuid: uuid)
        copy.major = major
        copy.minor = minor
        return copy
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CLBeaconIdentityConstraint else { return false }
        return other.uuid == uuid && other.major == major && other.minor == minor
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(uuid)
        hasher.combine(major)
        hasher.combine(minor)
        return hasher.finalize()
    }
}

/// A beacon that ranging found. Android has no beacon ranging here, so the manager never reports one; the type is
/// here so code that handles beacons compiles.
open class CLBeacon: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var timestamp: Date
    open private(set) var uuid: UUID
    @available(*, deprecated, renamed: "uuid")
    open var proximityUUID: UUID { uuid }
    open private(set) var major: NSNumber
    open private(set) var minor: NSNumber
    open private(set) var proximity: CLProximity
    /// Meters, roughly; negative when unknown.
    open private(set) var accuracy: CLLocationAccuracy
    /// Signal strength in decibels.
    open private(set) var rssi: Int

    init(uuid: UUID, major: NSNumber, minor: NSNumber, proximity: CLProximity, accuracy: CLLocationAccuracy, rssi: Int,
         timestamp: Date) {
        self.uuid = uuid
        self.major = major
        self.minor = minor
        self.proximity = proximity
        self.accuracy = accuracy
        self.rssi = rssi
        self.timestamp = timestamp
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        CLBeacon(uuid: uuid, major: major, minor: minor, proximity: proximity, accuracy: accuracy, rssi: rssi,
                 timestamp: timestamp)
    }
}

/// A region of beacons with a UUID, and optionally a major and a minor number. Region monitoring takes only
/// circular regions here, so monitoring one fails with `CLError.regionMonitoringFailure`.
open class CLBeaconRegion: CLRegion, @unchecked Sendable {
    open private(set) var beaconIdentityConstraint: CLBeaconIdentityConstraint
    /// Whether the state is reported when the display turns on. Recorded only.
    open var notifyEntryStateOnDisplay = false

    open var uuid: UUID { beaconIdentityConstraint.uuid }
    @available(*, deprecated, renamed: "uuid")
    open var proximityUUID: UUID { uuid }
    open var major: NSNumber? { beaconIdentityConstraint.major.map { NSNumber(value: $0) } }
    open var minor: NSNumber? { beaconIdentityConstraint.minor.map { NSNumber(value: $0) } }

    public init(beaconIdentityConstraint: CLBeaconIdentityConstraint, identifier: String) {
        self.beaconIdentityConstraint = beaconIdentityConstraint.copy() as! CLBeaconIdentityConstraint
        super.init(identifier: identifier)
    }

    public convenience init(uuid: UUID, identifier: String) {
        self.init(beaconIdentityConstraint: CLBeaconIdentityConstraint(uuid: uuid), identifier: identifier)
    }

    public convenience init(uuid: UUID, major: CLBeaconMajorValue, identifier: String) {
        self.init(beaconIdentityConstraint: CLBeaconIdentityConstraint(uuid: uuid, major: major), identifier: identifier)
    }

    public convenience init(uuid: UUID, major: CLBeaconMajorValue, minor: CLBeaconMinorValue, identifier: String) {
        self.init(beaconIdentityConstraint: CLBeaconIdentityConstraint(uuid: uuid, major: major, minor: minor),
                  identifier: identifier)
    }

    @available(*, deprecated, renamed: "init(uuid:identifier:)")
    public convenience init(proximityUUID: UUID, identifier: String) {
        self.init(uuid: proximityUUID, identifier: identifier)
    }

    @available(*, deprecated, renamed: "init(uuid:major:identifier:)")
    public convenience init(proximityUUID: UUID, major: CLBeaconMajorValue, identifier: String) {
        self.init(uuid: proximityUUID, major: major, identifier: identifier)
    }

    @available(*, deprecated, renamed: "init(uuid:major:minor:identifier:)")
    public convenience init(proximityUUID: UUID, major: CLBeaconMajorValue, minor: CLBeaconMinorValue, identifier: String) {
        self.init(uuid: proximityUUID, major: major, minor: minor, identifier: identifier)
    }

    /// The advertisement data that makes a device a beacon of this region, for a Bluetooth advertiser: under the
    /// `kCBAdvDataAppleBeaconKey` key, the UUID's 16 bytes, the major and minor numbers (0 when absent) big-endian,
    /// and the measured power at one meter (-59 dBm when nil) as a signed byte.
    @discardableResult
    open func peripheralData(withMeasuredPower measuredPower: NSNumber?) -> NSMutableDictionary {
        var bytes = withUnsafeBytes(of: uuid.uuid) { Array($0) }
        let major = beaconIdentityConstraint.major ?? 0, minor = beaconIdentityConstraint.minor ?? 0
        bytes += [UInt8(major >> 8), UInt8(major & 0xff), UInt8(minor >> 8), UInt8(minor & 0xff)]
        let power = Int8(clamping: measuredPower?.intValue ?? -59)
        bytes.append(UInt8(bitPattern: power))
        return NSMutableDictionary(dictionary: ["kCBAdvDataAppleBeaconKey": Data(bytes) as NSData])
    }
}

/// What a heading is measured against (iOS's `headingBody`). Recorded only: headings on Android are always
/// measured against the Earth's poles.
public protocol CLBodyIdentifiable: NSObjectProtocol {}

/// One axis of the raw geomagnetic field, in microteslas.
public typealias CLHeadingComponentValue = Double

/// Whether the target has `CLMonitor` conditions: it has.
public var CL_TARGET_SUPPORTS_CONDITIONS: Int32 { 1 }

/// A visit: a stay at one place. Android has no visit monitoring here, so the manager never reports one; the type
/// is here so code that handles visits compiles.
open class CLVisit: NSObject, NSCopying, @unchecked Sendable {
    /// `Date.distantPast` when the arrival wasn't seen.
    open private(set) var arrivalDate: Date
    /// `Date.distantFuture` while the visit goes on.
    open private(set) var departureDate: Date
    open private(set) var coordinate: CLLocationCoordinate2D
    open private(set) var horizontalAccuracy: CLLocationAccuracy

    init(arrivalDate: Date, departureDate: Date, coordinate: CLLocationCoordinate2D, horizontalAccuracy: CLLocationAccuracy) {
        self.arrivalDate = arrivalDate
        self.departureDate = departureDate
        self.coordinate = coordinate
        self.horizontalAccuracy = horizontalAccuracy
    }

    public required init?(coder: NSCoder) { nil }

    open func copy(with zone: NSZone? = nil) -> Any {
        CLVisit(arrivalDate: arrivalDate, departureDate: departureDate, coordinate: coordinate,
                horizontalAccuracy: horizontalAccuracy)
    }
}

/// The domain of `CLLocationPushServiceError`.
public let CLLocationPushServiceErrorDomain: String = "CLLocationPushServiceErrorDomain"

/// Why location push monitoring couldn't start. Location pushes come from Apple's push service, so Android has none;
/// the error type is here for code that matches it.
public struct CLLocationPushServiceError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Hashable, Sendable {
        case unknown = 0
        case missingPushExtension = 1
        case missingPushServerEnvironment = 2
        case missingEntitlement = 3
        case unsupportedPlatform = 4
    }

    public let code: Code
    public let userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    public static var errorDomain: String { CLLocationPushServiceErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var unknown: Code { .unknown }
    public static var missingPushExtension: Code { .missingPushExtension }
    public static var missingPushServerEnvironment: Code { .missingPushServerEnvironment }
    public static var missingEntitlement: Code { .missingEntitlement }
    public static var unsupportedPlatform: Code { .unsupportedPlatform }
}

extension CLLocationPushServiceError.Code {
    /// Matches any error in the push service's domain with this code.
    public static func ~= (match: Self, error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == CLLocationPushServiceErrorDomain && error.code == match.rawValue
    }
}

/// An app extension that receives location pushes from Apple's push service.
@available(Android, unavailable, message: "Not available on Android: location pushes come from Apple's push service")
public protocol CLLocationPushServiceExtension: NSObjectProtocol {
    func didReceiveLocationPushPayload(_ payload: [String: Any], completion: @escaping @Sendable () -> Void)
    func serviceExtensionWillTerminate()
}

@available(Android, unavailable, message: "Not available on Android: location pushes come from Apple's push service")
extension CLLocationPushServiceExtension {
    public func didReceiveLocationPushPayload(_ payload: [String: Any]) async {
        await withCheckedContinuation { continuation in
            didReceiveLocationPushPayload(payload) { continuation.resume() }
        }
    }

    public func serviceExtensionWillTerminate() {}
}
